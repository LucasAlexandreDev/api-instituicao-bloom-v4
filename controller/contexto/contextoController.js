/*****************************************************************************
 * Objective  : Arquivo responsável por retornar o contexto institucional ativo e listar as instituições vinculadas ao usuário autenticado no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import dos DAOs e Módulos Auxiliares |---
const contextoDAO                           = require('../../model/DAO/contexto/contextoDAO')
const { enviarResposta, enviarErroInterno } = require('../../config/configMessages')

// ---| Funções de Controle de Contexto e Vínculos Institucionais |---

// Função responsável por retornar o resumo operacional da instituição ativa já validada pelo middleware
const obterContexto = async (request, response) => {
    try {
        const instituicao = request.instituicaoCompleta
        if (!instituicao) {
            return enviarResposta(response, 'INSTITUICAO_NAO_ENCONTRADA')
        }

        const resumo = request.resumoInstitucional ||
            await contextoDAO.buscarResumoInstituicao(request.idInstituicao)

        return enviarResposta(response, 'SUCESSO', {
            resumo_operacional: resumo
        })
    } catch (error) {
        return enviarErroInterno(response, error, 'obter_contexto_institucional')
    }
}

// Função responsável por listar todas as instituições vinculadas ao usuário autenticado e indicar se há ambiguidade
const listarInstituicoesVinculadas = async (request, response) => {
    try {
        const instituicoes = await contextoDAO.listarInstituicoesVinculadas(request.usuarioAutenticado)

        return enviarResposta(response, 'SUCESSO', {
            instituicoes       : instituicoes,
            quantidade         : instituicoes.length,
            selecao_necessaria : instituicoes.length > 1
        })
    } catch (error) {
        return enviarErroInterno(response, error, 'listar_instituicoes_vinculadas')
    }
}

// ---| Export das Funções |---
module.exports = {
    obterContexto,
    listarInstituicoesVinculadas
}