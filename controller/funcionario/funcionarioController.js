/*****************************************************************************
 * Objective  : Arquivo responsável por controlar a listagem, convite/cadastro, reconciliação de vínculo, desvinculação e gestão de status de funcionários institucionais no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import dos DAOs, Services e Módulos Auxiliares |---
const funcionarioDAO                                                                       = require('../../model/DAO/funcionario/funcionarioDAO')
const autenticacaoService                                                                  = require('../../service/autenticacao/autenticacaoService')
const { validarConfiguracaoToken, criarTokenReconciliacao, validarTokenReconciliacao }     = require('../../utils/tokenReconciliacao')
const { normalizarPaginacao }                                                              = require('../../utils/paginacao')
const { enviarResposta, enviarErroInterno }                                                = require('../../config/configMessages')
const { textoValido, emailValido, inteiroPositivo, urlValida, bitValido, paraBit }         = require('../../utils/validacao')

// ---| Funções Auxiliares |---

// Função auxiliar responsável por extrair o identificador numérico do usuário a partir do payload retornado pela API de Autenticação
const obterIdUsuarioDaResposta = (body) => {
    const dados = body && body.response ? body.response : {}
    const id    = Number(dados.id_usuario || dados.id)

    return Number.isSafeInteger(id) && id > 0 ? id : null
}

// ---| Funções de Controle de Listagem e Cadastro de Funcionários |---

// Função responsável por listar os funcionários vinculados à instituição com suporte a filtro de status e paginação
const listarFuncionarios = async (request, response) => {
    const paginacao = normalizarPaginacao(request.query)
    const status    = String(request.query.status || 'todas').toLowerCase()

    if (!['todas', 'ativos', 'inativos'].includes(status)) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'status')
    if (paginacao.erro) return enviarResposta(response, 'PAGINACAO_INVALIDA', {}, paginacao.erro)

    try {
        const resultado = await funcionarioDAO.listarPorInstituicao(request.idInstituicao, paginacao, status)

        return enviarResposta(response, 'SUCESSO', {
            funcionarios : resultado.registros,
            cards        : resultado.cards,
            paginacao    : resultado.paginacao
        })
    } catch (error) {
        return enviarErroInterno(response, error, 'listar_funcionarios')
    }
}

// Função responsável por criar a conta do funcionário na API de Autenticação e associá-lo à instituição (com fallback de reconciliação)
const cadastrarFuncionario = async (request, response) => {
    const dados = request.body || {}

    if (!textoValido(dados.nome, 150, true)) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'nome')
    if (!emailValido(dados.email))           return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'email')
    if (!inteiroPositivo(dados.id_cargo))    return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id_cargo')
    if (dados.url_foto && !urlValida(dados.url_foto))          return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'url_foto')

    try {
        validarConfiguracaoToken()

        const cargo = await funcionarioDAO.verificarCargo(Number(dados.id_cargo))
        if (!cargo) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id_cargo')

        if (!dados.url_foto) {
            const buffer = require('../../service/armazenamento/avatarFuncionario').gerarAvatar(dados.nome);
            const midia = await require('../../service/armazenamento/armazenamentoService').enviarArquivo(request.idInstituicao,request.usuarioAutenticado.id_usuario,{buffer,size:buffer.length,originalname:'avatar.png'},'avatar_funcionario');
            dados.url_foto = midia.url;
        }
        const cadastro = await autenticacaoService.cadastrarFuncionario({
            nome     : dados.nome.trim(),
            email    : dados.email.trim().toLowerCase(),
            id_cargo : Number(dados.id_cargo),
            url_foto : dados.url_foto.trim()
        }, request.headers.authorization)

        if (cadastro.status < 200 || cadastro.status >= 300) {
            if (cadastro.status === 400) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'A API de Autenticacao recusou os dados enviados.')
            if (cadastro.status === 409) return enviarResposta(response, 'CONFLITO', {}, 'O e-mail informado ja possui cadastro ou existe outro conflito.')
            if (cadastro.status === 429) return enviarResposta(response, 'LIMITE_TENTATIVAS')
            if (cadastro.status === 403) return enviarResposta(response, 'PERFIL_NAO_AUTORIZADO')
            if (cadastro.body?.message) return enviarResposta(response, 'SERVICO_AUTENTICACAO_INDISPONIVEL', {}, cadastro.body.message)

            return enviarResposta(response, 'SERVICO_AUTENTICACAO_INDISPONIVEL')
        }

        let idUsuario = obterIdUsuarioDaResposta(cadastro.body)

        if (!idUsuario) {
            const usuarioEncontrado = await funcionarioDAO.buscarUsuarioFuncionarioPorEmail(dados.email.trim().toLowerCase())
            if (usuarioEncontrado) idUsuario = Number(usuarioEncontrado.id)
        }

        if (!idUsuario) {
            return enviarResposta(response, 'FUNCIONARIO_VINCULO_PENDENTE', {
                motivo: 'A API de Autenticacao confirmou a solicitacao, mas nao retornou id_usuario. Verifique a conta antes de repetir o cadastro.'
            })
        }

        const funcionario = await funcionarioDAO.buscarPorUsuario(idUsuario)

        if (!funcionario) {
            const tokenReconciliacao = criarTokenReconciliacao({
                idUsuario     : idUsuario,
                idInstituicao : request.idInstituicao,
                urlFoto       : dados.url_foto
            })

            return enviarResposta(response, 'FUNCIONARIO_VINCULO_PENDENTE', {
                id_usuario                      : idUsuario,
                token_reconciliacao             : tokenReconciliacao,
                validade_reconciliacao_minutos  : 1440
            })
        }

        try {
            await funcionarioDAO.atualizarFoto(funcionario.id, dados.url_foto)

            const idVinculo           = await funcionarioDAO.vincularFuncionario(request.idInstituicao, funcionario.id)
            const funcionarioCompleto = await funcionarioDAO.buscarDetalhePorInstituicao(
                request.idInstituicao,
                Number(funcionario.id)
            )

            return enviarResposta(response, 'FUNCIONARIO_CADASTRADO', {
                funcionario            : funcionarioCompleto,
                id_vinculo_funcionario : Number(idVinculo),
                convite_enviado        : Boolean(cadastro.body.response && cadastro.body.response.convite_enviado)
            })
        } catch (erroVinculo) {
            const tokenReconciliacao = criarTokenReconciliacao({
                idUsuario     : idUsuario,
                idInstituicao : request.idInstituicao,
                urlFoto       : dados.url_foto
            })

            console.error('[Bloom][API-Instituicao][vincular_funcionario] VINCULO_PENDENTE')

            return enviarResposta(response, 'FUNCIONARIO_VINCULO_PENDENTE', {
                id_usuario                      : idUsuario,
                id_funcionario                  : Number(funcionario.id),
                id_instituicao                  : request.idInstituicao,
                token_reconciliacao             : tokenReconciliacao,
                validade_reconciliacao_minutos  : 1440
            })
        }
    } catch (error) {
        if (error.code === 'SERVICO_AUTENTICACAO_INDISPONIVEL') return enviarResposta(response, 'SERVICO_AUTENTICACAO_INDISPONIVEL')
        if (error.code === 'CONFIGURACAO_AUSENTE')              return enviarResposta(response, 'CONFIGURACAO_AUSENTE', {}, error.message)

        return enviarErroInterno(response, error, 'cadastrar_funcionario')
    }
}

// ---| Funções de Reconciliação, Desvinculação e Manutenção de Funcionários |---

// Função responsável por concluir com segurança um vínculo institucional pendente através do token de reconciliação
const reconciliarVinculo = async (request, response) => {
    const token = request.body && request.body.token_reconciliacao

    try {
        const payload = validarTokenReconciliacao(token)
        if (!payload) return enviarResposta(response, 'TOKEN_RECONCILIACAO_INVALIDO')

        if (Number(payload.id_instituicao) !== Number(request.idInstituicao)) {
            return enviarResposta(response, 'INSTITUICAO_NAO_AUTORIZADA')
        }

        const funcionario = await funcionarioDAO.buscarPorUsuario(payload.id_usuario)
        if (!funcionario) return enviarResposta(response, 'FUNCIONARIO_NAO_ENCONTRADO')

        if (payload.url_foto) {
            await funcionarioDAO.atualizarFoto(funcionario.id, payload.url_foto)
        }

        const idVinculo           = await funcionarioDAO.vincularFuncionario(request.idInstituicao, funcionario.id)
        const funcionarioCompleto = await funcionarioDAO.buscarDetalhePorInstituicao(
            request.idInstituicao,
            Number(funcionario.id)
        )

        return enviarResposta(response, 'VINCULO_RECONCILIADO', {
            funcionario            : funcionarioCompleto,
            id_vinculo_funcionario : Number(idVinculo)
        })
    } catch (error) {
        if (error.code === 'CONFIGURACAO_AUSENTE') return enviarResposta(response, 'CONFIGURACAO_AUSENTE', {}, error.message)

        return enviarErroInterno(response, error, 'reconciliar_vinculo_funcionario')
    }
}

// Função responsável por remover o vínculo de um funcionário com a instituição atual
const desvincularFuncionario = async (request, response) => {
    const idFuncionario = request.params.idFuncionario
    if (!inteiroPositivo(idFuncionario)) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'idFuncionario')

    try {
        const quantidade = await funcionarioDAO.desvincularFuncionario(request.idInstituicao, Number(idFuncionario))
        if (!quantidade) return enviarResposta(response, 'FUNCIONARIO_NAO_ENCONTRADO')

        const funcionario = await funcionarioDAO.buscarDetalhePorInstituicao(request.idInstituicao, Number(idFuncionario))

        return enviarResposta(response, 'SUCESSO', {
            funcionario      : funcionario,
            vinculo_removido : true
        })
    } catch (error) {
        return enviarErroInterno(response, error, 'desvincular_funcionario')
    }
}

// Função responsável por disparar a solicitação de recuperação/redefinição de senha de um funcionário na API de Autenticação
const solicitarRedefinicaoSenha = async (request, response) => {
    const idFuncionario = request.params.idFuncionario
    if (!inteiroPositivo(idFuncionario)) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'idFuncionario')

    try {
        const usuario = await funcionarioDAO.buscarEmailFuncionario(request.idInstituicao, Number(idFuncionario))
        if (!usuario) return enviarResposta(response, 'FUNCIONARIO_NAO_ENCONTRADO')

        const resultado = await autenticacaoService.solicitarRecuperacaoSenha(Number(idFuncionario),request.idInstituicao,request.headers.authorization)
        if (resultado.status < 200 || resultado.status >= 300 || !resultado.body?.response?.codigo_enviado) {
            const chave = resultado.status === 429 ? 'LIMITE_TENTATIVAS' : resultado.status === 409 ? 'CONFLITO' : resultado.status === 403 ? 'PERFIL_NAO_AUTORIZADO' : 'SERVICO_AUTENTICACAO_INDISPONIVEL';
            return enviarResposta(response, chave, {}, resultado.body?.message || 'Envio nao confirmado. Confira o estado antes de gerar outro codigo.');
        }

        const funcionario = await funcionarioDAO.buscarDetalhePorInstituicao(request.idInstituicao, Number(idFuncionario))

        return enviarResposta(response, 'SUCESSO', {
            funcionario       : funcionario,
            redefinicao_senha : {
                email            : usuario.email,
                codigo_enviado   : true,
                validade_minutos : resultado.body.response.validade_minutos
            }
        })
    } catch (error) {
        if (error.code === 'SERVICO_AUTENTICACAO_INDISPONIVEL') {
            return enviarResposta(response, 'SERVICO_AUTENTICACAO_INDISPONIVEL')
        }

        return enviarErroInterno(response, error, 'solicitar_redefinicao_senha_funcionario')
    }
}

// Função responsável por ativar ou inativar o vínculo operacional de um funcionário na instituição
const atualizarStatusFuncionario = async (request, response) => {
    const idFuncionario = request.params.idFuncionario
    const ativo         = request.body && request.body.ativo

    if (!inteiroPositivo(idFuncionario) || !bitValido(ativo)) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'idFuncionario/ativo')
    }

    try {
        const quantidade = await funcionarioDAO.alterarStatusFuncionario(
            request.idInstituicao,
            Number(idFuncionario),
            paraBit(ativo)
        )

        if (!quantidade) return enviarResposta(response, 'FUNCIONARIO_NAO_ENCONTRADO')

        const funcionario = await funcionarioDAO.buscarDetalhePorInstituicao(request.idInstituicao, Number(idFuncionario))

        return enviarResposta(response, 'SUCESSO', {
            funcionario : funcionario,
            atualizado  : true
        })
    } catch (error) {
        return enviarErroInterno(response, error, 'atualizar_status_funcionario')
    }
}

// ---| Export das Funções |---
module.exports = {
    listarFuncionarios,
    cadastrarFuncionario,
    reconciliarVinculo,
    desvincularFuncionario,
    solicitarRedefinicaoSenha,
    atualizarStatusFuncionario
}