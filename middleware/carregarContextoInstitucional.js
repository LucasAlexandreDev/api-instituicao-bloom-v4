/*****************************************************************************
 * Objective  : Middleware responsável por resolver e validar o contexto institucional do usuário autenticado (administrador ou funcionário) e injetar os dados da instituição na requisição no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import dos DAOs e Módulos Auxiliares |---
const contextoDAO                           = require('../model/DAO/contexto/contextoDAO')
const instituicaoDAO                        = require('../model/DAO/instituicao/instituicaoDAO')
const { enviarResposta, enviarErroInterno } = require('../config/configMessages')
const { normalizarPerfil, inteiroPositivo } = require('../utils/validacao')

// ---| Middleware de Contexto Institucional |---

// Middleware responsável por identificar a instituição ativa pelo perfil ou header 'x-instituicao-id', validar permissões e popular response.locals
const carregarContextoInstitucional = async (request, response, next) => {
    const usuario           = request.usuarioAutenticado || {}
    const perfil            = normalizarPerfil(usuario.tipo_perfil)
    const idSolicitadoBruto = request.headers['x-instituicao-id']
    const idSolicitado      = idSolicitadoBruto === undefined ? null : idSolicitadoBruto

    try {
        let idInstituicao = null
        let vinculo       = null

        if (perfil === 'administrador') {
            vinculo = await contextoDAO.buscarVinculoAdministrador(usuario.id_usuario)
            if (!vinculo) return enviarResposta(response, 'INSTITUICAO_NAO_CADASTRADA')

            idInstituicao = Number(vinculo.id_instituicao)

            if (idSolicitado !== null && (!inteiroPositivo(idSolicitado) || Number(idSolicitado) !== idInstituicao)) {
                return enviarResposta(response, 'INSTITUICAO_NAO_AUTORIZADA')
            }
        } else if (perfil === 'funcionario') {
            if (!inteiroPositivo(usuario.id_funcionario)) {
                return enviarResposta(response, 'PERFIL_AUTENTICACAO_INDISPONIVEL')
            }

            const vinculos = await contextoDAO.buscarVinculosFuncionario(usuario.id_funcionario)
            if (!vinculos.length) return enviarResposta(response, 'FUNCIONARIO_SEM_VINCULO')

            const ids = [...new Set(vinculos.map((item) => Number(item.id_instituicao)))]

            if (idSolicitado !== null) {
                if (!inteiroPositivo(idSolicitado) || !ids.includes(Number(idSolicitado))) {
                    return enviarResposta(response, 'INSTITUICAO_NAO_AUTORIZADA')
                }

                idInstituicao = Number(idSolicitado)
            } else if (ids.length === 1) {
                idInstituicao = ids[0]
            } else {
                return enviarResposta(response, 'INSTITUICAO_AMBIGUA', {
                    instituicoes_disponiveis: vinculos.map((item) => ({
                        id_instituicao   : Number(item.id_instituicao),
                        nome_instituicao : item.nome_instituicao
                    }))
                })
            }

            vinculo = vinculos.find((item) => Number(item.id_instituicao) === idInstituicao)
        } else {
            return enviarResposta(response, 'PERFIL_NAO_AUTORIZADO')
        }

        const [resumo, detalheInstituicao, segmentos] = await Promise.all([
            contextoDAO.buscarResumoInstituicao(idInstituicao),
            instituicaoDAO.buscarDetalhePorId(idInstituicao),
            instituicaoDAO.buscarSegmentosPorInstituicao(idInstituicao)
        ])

        if (!resumo || !detalheInstituicao) {
            return enviarResposta(response, 'INSTITUICAO_NAO_ENCONTRADA')
        }

        const instituicaoCompleta = { ...detalheInstituicao, segmentos }
        const permissoes          = {
            podeGerenciarRecursos    : true,
            podeCadastrarFuncionario : perfil === 'administrador'
        }

        request.idInstituicao            = idInstituicao
        request.vinculoInstitucional     = vinculo
        request.resumoInstitucional      = resumo
        request.permissoesInstitucionais = permissoes
        request.instituicaoCompleta      = instituicaoCompleta

        // Todas as respostas JSON bem-sucedidas das rotas privadas recebem o usuário autenticado e os dados cadastrais completos da instituição
        response.locals.usuarioResposta = {
            ...(response.locals.usuarioResposta || {}),
            id_cargo                : vinculo && vinculo.id_cargo ? Number(vinculo.id_cargo) : null,
            cargo                   : vinculo && vinculo.cargo
                ? vinculo.cargo
                : (response.locals.usuarioResposta || {}).cargo || null,
            administrador_principal : perfil === 'administrador'
                ? Boolean(vinculo && Number(vinculo.administrador_principal))
                : undefined
        }

        response.locals.instituicaoResposta = instituicaoCompleta
        response.locals.permissoesResposta  = permissoes

        return next()
    } catch (error) {
        return enviarErroInterno(response, error, 'carregar_contexto_institucional')
    }
}

// ---| Export do Middleware |---
module.exports = carregarContextoInstitucional