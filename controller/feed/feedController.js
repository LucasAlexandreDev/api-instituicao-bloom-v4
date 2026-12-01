/*****************************************************************************
 * Objective  : Arquivo responsável por controlar a listagem de perguntas, comentários e o envio de respostas institucionais no Feed no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import dos DAOs e Módulos Auxiliares |---
const dao                                   = require('../../model/DAO/integracao/estudanteIntegracaoDAO')
const { enviarResposta, enviarErroInterno } = require('../../config/configMessages')
const { inteiroPositivo }                   = require('../../utils/validacao')

// ---| Funções de Controle de Interações do Feed |---

// Função responsável por listar as perguntas e comentários vinculados a um comunicado institucional no Feed
const listarInteracoes = async (request, response) => {
    const id = Number(request.params.id)
    if (!inteiroPositivo(id)) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id_comunicado')

    try {
        const resultado = await dao.listarInteracoesInstituicao(request.idInstituicao, id)
        if (!resultado) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

        return enviarResposta(response, 'SUCESSO', { interacoes: resultado })
    } catch (error) {
        return enviarErroInterno(response, error, 'listar_interacoes_feed')
    }
}

// Função responsável por registrar a resposta institucional a uma pergunta ou comentário do Feed
const responderInteracao = async (request, response) => {
    const idComunicado = Number(request.params.id)
    const idComentario = Number(request.params.idComentario)
    const conteudo     = String(request.body?.conteudo || '').trim()

    if (!inteiroPositivo(idComunicado) || !inteiroPositivo(idComentario) || !conteudo || conteudo.length > 1000) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id/conteudo')
    }

    try {
        const resposta = await dao.responderInteracaoInstituicao(
            request.idInstituicao,
            idComunicado,
            idComentario,
            Number(request.usuarioAutenticado?.id_usuario),
            { conteudo }
        )

        if (!resposta) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

        return enviarResposta(response, 'RECURSO_CRIADO', { resposta })
    } catch (error) {
        return enviarErroInterno(response, error, 'responder_interacao_feed')
    }
}

// Função responsável por reportar um comentário para análise da moderação Bloom
const reportarInteracao = async (request, response) => {
    const idComunicado = Number(request.params.id)
    const idComentario = Number(request.params.idComentario)
    const idMotivo = Number(request.body?.id_motivo_reporte)
    const detalhes = request.body?.detalhes === undefined ? null : String(request.body.detalhes).trim()

    if (!inteiroPositivo(idComunicado) || !inteiroPositivo(idComentario) || !inteiroPositivo(idMotivo) || (detalhes !== null && detalhes.length > 1500)) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id_motivo_reporte/detalhes')
    }

    try {
        const resultado = await dao.reportarInteracaoInstituicao(request.idInstituicao, idComunicado, idComentario, Number(request.usuarioAutenticado?.id_usuario), { id_motivo_reporte: idMotivo, detalhes })
        if (!resultado) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')
        return enviarResposta(response, 'RECURSO_CRIADO', { reporte: resultado })
    } catch (error) {
        if (error.code === 'DADOS_INVALIDOS') return enviarResposta(response, 'DADOS_INVALIDOS', {}, error.message)
        return enviarErroInterno(response, error, 'reportar_interacao_feed')
    }
}

// Função responsável por excluir logicamente um comentário do feed institucional
const excluirInteracao = async (request, response) => {
    const idComunicado = Number(request.params.id)
    const idComentario = Number(request.params.idComentario)
    if (!inteiroPositivo(idComunicado) || !inteiroPositivo(idComentario)) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id')

    try {
        const excluido = await dao.excluirInteracaoInstituicao(request.idInstituicao, idComunicado, idComentario)
        if (!excluido) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')
        return enviarResposta(response, 'SUCESSO', { excluido: true, exclusao_logica: true })
    } catch (error) {
        return enviarErroInterno(response, error, 'excluir_interacao_feed')
    }
}

// ---| Export das Funções |---
module.exports = {
    listarInteracoes,
    responderInteracao,
    reportarInteracao,
    excluirInteracao
}