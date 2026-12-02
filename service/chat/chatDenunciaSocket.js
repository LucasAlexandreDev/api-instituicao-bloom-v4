/*****************************************************************************
 * Objective  : Disponibilizar o chat das denúncias em tempo real via Socket.IO no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.1
*****************************************************************************/

// ---| Import dos Services, DAOs e Módulos Auxiliares |---
const autenticacaoService                = require('../autenticacao/autenticacaoService')
const contextoDAO                        = require('../../model/DAO/contexto/contextoDAO')
const denunciaDAO                        = require('../../model/DAO/integracao/estudanteIntegracaoDAO')
const conexao                            = require('../../model/database_config/knexConfig')
const { normalizarPerfil, inteiroPositivo } = require('../../utils/validacao')

// ---| Funções Auxiliares de Conexão e Autorização |---

// Função responsável por extrair o token Bearer do handshake auth ou dos headers do socket
const obterToken = (socket) => {
    const tokenAuth = socket.handshake.auth && socket.handshake.auth.token
    if (typeof tokenAuth === 'string' && tokenAuth.trim()) return tokenAuth.trim()

    const authorization = socket.handshake.headers && socket.handshake.headers.authorization
    if (typeof authorization === 'string' && /^Bearer\s+\S+$/i.test(authorization)) {
        return authorization.replace(/^Bearer\s+/i, '').trim()
    }

    return null
}

// Função responsável por padronizar o identificador da sala Socket.IO de uma denúncia
const nomeSalaDenuncia = (idDenuncia) => `denuncia:${Number(idDenuncia)}`

// Função responsável por autenticar o token e resolver perfil e permissões iniciais na conexão
const autenticarConexao = async (socket, next) => {
    try {
        const token = obterToken(socket)
        if (!token) {
            const error = new Error('TOKEN_AUSENTE')
            error.data = { codigo: 'TOKEN_AUSENTE' }
            return next(error)
        }

        const usuario = await autenticacaoService.validarSessao(token)
        const perfil = normalizarPerfil(usuario.tipo_perfil)
        socket.data.token = token

        if (perfil === 'administrador') {
            const vinculo = await contextoDAO.buscarVinculoAdministrador(usuario.id_usuario)
            if (!vinculo) throw Object.assign(new Error('INSTITUICAO_NAO_CADASTRADA'), { code: 'PERFIL_NAO_AUTORIZADO' })
            socket.data.usuario = usuario
            socket.data.perfil = perfil
            socket.data.instituicoesPermitidas = [Number(vinculo.id_instituicao)]
        } else if (perfil === 'funcionario') {
            if (!inteiroPositivo(usuario.id_funcionario)) throw Object.assign(new Error('FUNCIONARIO_SEM_VINCULO'), { code: 'PERFIL_NAO_AUTORIZADO' })
            const vinculos = await contextoDAO.buscarVinculosFuncionario(usuario.id_funcionario)
            socket.data.usuario = usuario
            socket.data.perfil = perfil
            socket.data.instituicoesPermitidas = [...new Set(vinculos.map((item) => Number(item.id_instituicao)))]
            if (!socket.data.instituicoesPermitidas.length) throw Object.assign(new Error('FUNCIONARIO_SEM_VINCULO'), { code: 'PERFIL_NAO_AUTORIZADO' })
        } else if (perfil.includes('estudante') || perfil.includes('aluno')) {
            const aluno = await conexao('tbl_aluno').where({ id_usuario: usuario.id_usuario }).first('id')
            if (!aluno) throw Object.assign(new Error('ALUNO_NAO_ENCONTRADO'), { code: 'PERFIL_NAO_AUTORIZADO' })
            socket.data.usuario = usuario
            socket.data.perfil = 'estudante'
            socket.data.idAluno = Number(aluno.id)
        } else {
            throw Object.assign(new Error('PERFIL_NAO_AUTORIZADO'), { code: 'PERFIL_NAO_AUTORIZADO' })
        }

        return next()
    } catch (error) {
        const codigo = error.code === 'TOKEN_INVALIDO'
            ? 'TOKEN_INVALIDO'
            : error.code === 'CONFIGURACAO_AUSENTE'
                ? 'CONFIGURACAO_AUSENTE'
                : error.code === 'PERFIL_AUTENTICACAO_INDISPONIVEL'
                    ? 'PERFIL_AUTENTICACAO_INDISPONIVEL'
                    : error.code === 'SERVICO_AUTENTICACAO_INDISPONIVEL'
                        ? 'SERVICO_AUTENTICACAO_INDISPONIVEL'
                        : error.code === 'PERFIL_NAO_AUTORIZADO'
                            ? 'PERFIL_NAO_AUTORIZADO'
                            : 'SERVICO_INDISPONIVEL'
        const falha = new Error(codigo)
        falha.data = { codigo }
        return next(falha)
    }
}

// Função responsável por revalidar a sessão ativa e a consistência do usuário ao longo da conexão
const validarSessaoAtual = async (socket) => {
    const usuarioAtual = await autenticacaoService.validarSessao(socket.data.token)
    const perfilAtual = normalizarPerfil(usuarioAtual.tipo_perfil)
    if (Number(usuarioAtual.id_usuario) !== Number(socket.data.usuario.id_usuario) || perfilAtual !== socket.data.perfil) {
        throw Object.assign(new Error('TOKEN_INVALIDO'), { code: 'TOKEN_INVALIDO' })
    }
    socket.data.usuario = usuarioAtual
    return usuarioAtual
}

// Função responsável por verificar se o usuário autenticado tem acesso à denúncia e ao chat anônimo
const buscarAcessoDenuncia = async (socket, idDenuncia) => {
    if (!inteiroPositivo(idDenuncia)) return null
    await validarSessaoAtual(socket)

    const denuncia = await conexao('tbl_denuncia')
        .where({ id: Number(idDenuncia) })
        .first('id', 'id_instituicao', 'id_aluno')

    if (!denuncia) return null

    if (socket.data.perfil === 'estudante') {
        if (Number(denuncia.id_aluno) !== Number(socket.data.idAluno)) return null
    } else if (socket.data.perfil === 'administrador') {
        const vinculo = await contextoDAO.buscarVinculoAdministrador(socket.data.usuario.id_usuario)
        if (!vinculo || Number(vinculo.id_instituicao) !== Number(denuncia.id_instituicao)) return null
    } else if (socket.data.perfil === 'funcionario') {
        const vinculos = await contextoDAO.buscarVinculosFuncionario(socket.data.usuario.id_funcionario)
        const idsPermitidos = vinculos.map((item) => Number(item.id_instituicao))
        if (!idsPermitidos.includes(Number(denuncia.id_instituicao))) return null
    } else {
        return null
    }

    const chat = await conexao('tbl_chat_anonimo')
        .where({ id_denuncia: Number(idDenuncia) })
        .first('id', 'status_sala', 'ultima_atualizacao')

    if (!chat) return null
    return {
        id_denuncia: Number(denuncia.id),
        id_instituicao: Number(denuncia.id_instituicao),
        id_chat: Number(chat.id),
        status_sala: chat.status_sala,
        ultima_atualizacao: chat.ultima_atualizacao
    }
}

// Revalida funcionários antes de entregar eventos privados em conexões já abertas.
const emitirEventoSeguro = async (io,idDenuncia,evento,dados) => {
    try {
        const sockets = await io.in(nomeSalaDenuncia(idDenuncia)).fetchSockets();
        await Promise.all(sockets.map(async s => {
            if (s.data.perfil === 'funcionario') {
                try { if (!await buscarAcessoDenuncia(s,idDenuncia)) { s.disconnect(true); return; } }
                catch (_) { s.disconnect(true); return; }
            }
            s.emit(evento,dados);
        }));
    } catch (_) { console.warn('[Bloom][Chat] Notificacao em tempo real indisponivel.'); }
};

// Função responsável por invocar o callback de ACK do Socket.IO quando fornecido
const responder = (callback, dados) => {
    if (typeof callback === 'function') callback(dados)
}

// Função responsável por mapear erros internos para códigos padronizados de resposta do socket
const codigoErroSocket = (error) => {
    if (error.code === 'TOKEN_INVALIDO') return 'TOKEN_INVALIDO'
    if (error.code === 'CONFIGURACAO_AUSENTE') return 'CONFIGURACAO_AUSENTE'
    if (error.code === 'SERVICO_AUTENTICACAO_INDISPONIVEL') return 'SERVICO_AUTENTICACAO_INDISPONIVEL'
    return 'SERVICO_INDISPONIVEL'
}

// ---| Configuração de Eventos do Socket.IO |---

// Função responsável por registrar middlewares e eventos de entrada, saída e envio de mensagens no chat
const configurarChatDenuncia = (io) => {
    io.use((socket, next) => autenticarConexao(socket, next))

    io.on('connection', (socket) => {
        socket.on('denuncia:entrar', async (dados = {}, callback) => {
            try {
                const idDenuncia = Number(dados.id_denuncia)
                const acesso = await buscarAcessoDenuncia(socket, idDenuncia)
                if (!acesso) return responder(callback, { sucesso: false, codigo: 'DENUNCIA_NAO_ENCONTRADA' })

                await socket.join(nomeSalaDenuncia(idDenuncia))
                return responder(callback, {
                    sucesso: true,
                    evento: 'denuncia:entrada_confirmada',
                    denuncia: { id: acesso.id_denuncia, status_chat: acesso.status_sala }
                })
            } catch (error) {
                return responder(callback, { sucesso: false, codigo: codigoErroSocket(error) })
            }
        })

        socket.on('denuncia:sair', async (dados = {}, callback) => {
            const idDenuncia = Number(dados.id_denuncia)
            if (!inteiroPositivo(idDenuncia)) return responder(callback, { sucesso: false, codigo: 'DADOS_INVALIDOS' })
            await socket.leave(nomeSalaDenuncia(idDenuncia))
            return responder(callback, { sucesso: true })
        })

        socket.on('denuncia:mensagem:enviar', async (dados = {}, callback) => {
            try {
                const idDenuncia = Number(dados.id_denuncia)
                const sala = nomeSalaDenuncia(idDenuncia)
                if (!inteiroPositivo(idDenuncia) || !socket.rooms.has(sala)) {
                    return responder(callback, { sucesso: false, codigo: 'DENUNCIA_NAO_AUTORIZADA' })
                }

                const acesso = await buscarAcessoDenuncia(socket, idDenuncia)
                if (!acesso) return responder(callback, { sucesso: false, codigo: 'DENUNCIA_NAO_AUTORIZADA' })

                const conteudo = typeof dados.conteudo === 'string' ? dados.conteudo.trim() : ''
                const clientMessageId = dados.client_message_id === undefined || dados.client_message_id === null
                    ? null
                    : String(dados.client_message_id).trim()
                if (!conteudo || conteudo.length > 1000 || (clientMessageId && clientMessageId.length > 100)) {
                    return responder(callback, { sucesso: false, codigo: 'DADOS_INVALIDOS' })
                }

                const payload = { conteudo, client_message_id: clientMessageId }
                let mensagem
                if (socket.data.perfil === 'estudante') {
                    mensagem = await denunciaDAO.enviarMensagemDenuncia(socket.data.idAluno, idDenuncia, payload)
                } else {
                    mensagem = await denunciaDAO.enviarMensagemInstituicao(
                        acesso.id_instituicao,
                        idDenuncia,
                        socket.data.usuario.id_usuario,
                        socket.data.perfil === 'funcionario' ? socket.data.usuario.id_funcionario : null,
                        payload
                    )
                }

                if (!mensagem) return responder(callback, { sucesso: false, codigo: 'DENUNCIA_NAO_ENCONTRADA' })

                if (!mensagem.repeticao_idempotente) {
                    await emitirEventoSeguro(io,idDenuncia,'denuncia:mensagem:nova', {
                        id_denuncia: idDenuncia,
                        mensagem
                    })
                }
                return responder(callback, { sucesso: true, mensagem })
            } catch (error) {
                const codigo = error.code === 'CHAT_ENCERRADO'
                    ? 'CHAT_ENCERRADO'
                    : error.code === 'DADOS_INVALIDOS'
                        ? 'DADOS_INVALIDOS'
                        : error.code === 'TOKEN_INVALIDO'
                            ? 'TOKEN_INVALIDO'
                            : error.code === 'SERVICO_AUTENTICACAO_INDISPONIVEL'
                                ? 'SERVICO_AUTENTICACAO_INDISPONIVEL'
                                : 'ERRO_AO_ENVIAR_MENSAGEM'
                return responder(callback, { sucesso: false, codigo })
            }
        })
    })

    return io
}

// ---| Export das Funções |---
module.exports = {
    configurarChatDenuncia,
    emitirEventoSeguro,
    nomeSalaDenuncia
}