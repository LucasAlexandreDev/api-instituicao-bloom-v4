/*****************************************************************************
 * Objective  : Arquivo responsável por controlar a triagem de denúncias, atualização de status e as conversas de acolhimento via Socket.IO no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import dos DAOs, Services e Módulos Auxiliares |---
const dao                                   = require('../../model/DAO/integracao/estudanteIntegracaoDAO')
const { enviarResposta, enviarErroInterno } = require('../../config/configMessages')
const { inteiroPositivo }                   = require('../../utils/validacao')
const { nomeSalaDenuncia, emitirEventoSeguro }                  = require('../../service/chat/chatDenunciaSocket')

// ---| Constantes de Configuração |---
const STATUS_PERMITIDOS = [
    'enviada',
    'lida_pela_equipe',
    'em_andamento',
    'encerrada'
]

// ---| Funções Auxiliares de Comunicação em Tempo Real (Socket.IO) |---

// Função responsável por emitir eventos em tempo real na sala vinculada à denúncia
const emitirEventoDenuncia = (request, idDenuncia, evento, dados) => {
    const io = request.app.get('io')

    if (io) {
        return emitirEventoSeguro(io,idDenuncia,evento,dados)
    }
}

// ---| Funções de Controle de Triagem e Listagem de Denúncias |---

// Função responsável por listar as denúncias da instituição juntamente com os contadores globais por status
const listar = async (request, response) => {
    try {
        const filtros = { ...request.query }

        const [itens, contadores] = await Promise.all([
            dao.listarDenunciasInstituicao(request.idInstituicao, filtros),
            dao.resumirDenunciasInstituicao(request.idInstituicao)
        ])

        return enviarResposta(response, 'SUCESSO', {
            resumo_denuncias : { contadores },
            lista_denuncias  : {
                filtro_status_ativo : filtros.status      || 'todas',
                termo_busca         : filtros.termo_busca || '',
                itens               : itens
            }
        })
    } catch (error) {
        return enviarErroInterno(response, error, 'listar_denuncias_instituicao')
    }
}

// Função responsável por obter os detalhes completos de uma denúncia institucional pelo seu ID
const obter = async (request, response) => {
    const id = Number(request.params.id)
    if (!inteiroPositivo(id)) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id')

    try {
        const dados = await dao.obterDenunciaInstituicao(request.idInstituicao, id)
        if (!dados) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

        return enviarResposta(response, 'SUCESSO', dados)
    } catch (error) {
        return enviarErroInterno(response, error, 'obter_denuncia_instituicao')
    }
}

// Função responsável por atualizar o status de triagem de uma denúncia e notificar a sala em tempo real
const atualizarStatus = async (request, response) => {
    const id     = Number(request.params.id)
    const codigo = String(request.body?.codigo_status || request.body?.status || '').trim().toLowerCase()

    if (!inteiroPositivo(id) || !STATUS_PERMITIDOS.includes(codigo)) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'codigo_status')
    }

    const idUsuario = Number(request.usuarioAutenticado?.id_usuario)

    try {
        const resultado = await dao.alterarStatusDenuncia(
            request.idInstituicao,
            id,
            codigo,
            idUsuario,
            request.body?.observacao || null
        )

        if (!resultado) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

        const denuncia = await dao.obterDenunciaInstituicao(request.idInstituicao, id)

        emitirEventoDenuncia(request, id, 'denuncia:status:atualizado', {
            id_denuncia: id,
            ...resultado
        })

        return enviarResposta(response, 'SUCESSO', {
            denuncia          : denuncia,
            status_atualizado : resultado
        })
    } catch (error) {
        return enviarErroInterno(response, error, 'atualizar_status_denuncia')
    }
}

// ---| Funções de Controle das Mensagens de Acolhimento |---

// Função responsável por listar as mensagens da conversa da denúncia e sinalizar leitura pela instituição
const listarMensagens = async (request, response) => {
    const id = Number(request.params.id)
    if (!inteiroPositivo(id)) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id')

    try {
        const dados = await dao.listarMensagensDenunciaInstituicao(
            request.idInstituicao,
            id,
            Number(request.usuarioAutenticado?.id_usuario)
        )

        if (!dados) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

        emitirEventoDenuncia(request, id, 'denuncia:mensagens:lidas', {
            id_denuncia : id,
            por         : 'instituicao'
        })

        return enviarResposta(response, 'SUCESSO', {
            chat      : dados.chat,
            mensagens : dados.mensagens
        })
    } catch (error) {
        return enviarErroInterno(response, error, 'listar_mensagens_denuncia')
    }
}

// Função responsável por enviar uma nova mensagem da equipe institucional na conversa da denúncia
const enviarMensagem = async (request, response) => {
    const id       = Number(request.params.id)
    const conteudo = String(request.body?.conteudo || '').trim()

    if (!inteiroPositivo(id) || !conteudo || conteudo.length > 1000) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'conteudo')
    }

    const idUsuario     = Number(request.usuarioAutenticado?.id_usuario)
    const idFuncionario = Number(request.usuarioAutenticado?.id_funcionario || request.vinculoInstitucional?.id_funcionario || 0) || null

    try {
        const resultado = await dao.enviarMensagemInstituicao(
            request.idInstituicao,
            id,
            idUsuario,
            idFuncionario,
            {
                ...request.body,
                conteudo
            }
        )

        if (!resultado) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

        const denuncia = await dao.obterDenunciaInstituicao(request.idInstituicao, id)

        if (!resultado.repeticao_idempotente) {
            emitirEventoDenuncia(request, id, 'denuncia:mensagem:nova', {
                id_denuncia : id,
                mensagem    : resultado
            })
        }

        return enviarResposta(response, 'RECURSO_CRIADO', {
            denuncia : denuncia,
            mensagem : resultado
        })
    } catch (error) {
        if (error.code === 'CHAT_ENCERRADO') {
            return enviarResposta(response, 'CHAT_ENCERRADO')
        }

        return enviarErroInterno(response, error, 'enviar_mensagem_denuncia')
    }
}

// Foto de perfil privada: não aceitar caminho de arquivo vindo do cliente.
const obterFotoIdentificada = async (request, response) => {
    const id = Number(request.params.id)
    if (!inteiroPositivo(id)) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id')
    try {
        const perfil = await dao.obterPerfilIdentificadoDenuncia(request.idInstituicao,id)
        if (!perfil) return enviarResposta(response,'RECURSO_NAO_ENCONTRADO')
        let nome = ''
        try { nome = decodeURIComponent(new URL(perfil.foto_de_perfil).pathname.match(/^\/v1\/bloom\/estudante\/arquivos\/([^/]+)$/)?.[1] || '') } catch {}
        const padrao = new RegExp(`^${Number(perfil.id)}_[a-f0-9-]{36}\\.(jpg|jpeg|png|webp|gif)$`, 'i')
        if (!padrao.test(nome)) return enviarResposta(response,'RECURSO_NAO_ENCONTRADO')
        const { BlobServiceClient } = require('@azure/storage-blob')
        const conexao = process.env.AZURE_STORAGE_ESTUDANTE_CONNECTION_STRING || process.env.AZURE_STORAGE_CONNECTION_STRING
        if (!conexao) return enviarResposta(response,'RECURSO_NAO_ENCONTRADO')
        const blob = BlobServiceClient.fromConnectionString(conexao).getContainerClient(process.env.AZURE_STORAGE_ESTUDANTE_CONTAINER || 'bloom-estudante').getBlobClient(nome)
        const dados = await blob.download(0,undefined,{abortSignal:AbortSignal.timeout(10000)})
        if (!/^image\/(jpeg|png|webp|gif)$/.test(dados.contentType || '') || !dados.contentLength || dados.contentLength > 15*1024*1024) { dados.readableStreamBody?.destroy(); return enviarResposta(response,'RECURSO_NAO_ENCONTRADO') }
        response.set({'Content-Type':dados.contentType,'Cache-Control':'private, no-store','X-Content-Type-Options':'nosniff'})
        await require('stream/promises').pipeline(dados.readableStreamBody,response)
    } catch (error) {
        if (response.headersSent || response.destroyed) return
        if (error.statusCode === 404) return enviarResposta(response,'RECURSO_NAO_ENCONTRADO')
        return enviarErroInterno(response,error,'foto_identificada_denuncia')
    }
}

// ---| Export das Funções |---
module.exports = {
    listar,
    obter,
    obterFotoIdentificada,
    atualizarStatus,
    listarMensagens,
    enviarMensagem
}