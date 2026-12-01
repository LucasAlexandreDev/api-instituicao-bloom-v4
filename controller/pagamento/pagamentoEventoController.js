const service = require('../../service/mercadoPago/pagamentoEventoService')
const { enviarResposta, enviarErroInterno } = require('../../config/configMessages')

const responderErro = (response, error, contexto) => {
    if (['EVENTO_NAO_ENCONTRADO', 'PAGAMENTO_NAO_ENCONTRADO'].includes(error.code)) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')
    if (error.code === 'CHAVE_IDEMPOTENCIA_OBRIGATORIA') return enviarResposta(response, 'DADOS_INVALIDOS', {}, error.message)
    if (['EVENTO_GRATUITO', 'EVENTO_INDISPONIVEL', 'EMAIL_ESTUDANTE_AUSENTE'].includes(error.code)) return enviarResposta(response, 'DADOS_INVALIDOS', {}, error.message)
    if (error.code === 'CONFIGURACAO_AUSENTE') return enviarResposta(response, 'CONFIGURACAO_AUSENTE', {}, error.message)
    if (error.code === 'MERCADO_PAGO_ERRO' || error.code === 'MERCADO_PAGO_TIMEOUT') return enviarResposta(response, 'SERVICO_EXTERNO_INDISPONIVEL', {}, error.message)
    return enviarErroInterno(response, error, contexto)
}

const criarPagamento = async (request, response) => {
    const idEvento = Number(request.params.id)
    if (!Number.isSafeInteger(idEvento) || idEvento <= 0) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id')

    try {
        const resultado = await service.criarPagamentoEvento(request.idAluno, idEvento, request.headers['idempotency-key'])
        return enviarResposta(response, 'SUCESSO', { pagamento: resultado })
    } catch (error) {
        return responderErro(response, error, 'integracao_criar_pagamento_evento')
    }
}

const obterPagamento = async (request, response) => {
    const idEvento = Number(request.params.id)
    const idPagamento = Number(request.params.idPagamento)
    if (!Number.isSafeInteger(idEvento) || idEvento <= 0 || !Number.isSafeInteger(idPagamento) || idPagamento <= 0) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id')

    try {
        const pagamento = await service.obterPagamentoAluno(request.idAluno, idEvento, idPagamento)
        if (!pagamento) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')
        return enviarResposta(response, 'SUCESSO', { pagamento })
    } catch (error) {
        return responderErro(response, error, 'integracao_obter_pagamento_evento')
    }
}

module.exports = { criarPagamento, obterPagamento }
