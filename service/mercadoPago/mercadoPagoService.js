
const BASE_URL = 'https://api.mercadopago.com'

// Função responsável por validar e retornar as configurações de acesso ao Mercado Pago
const obterConfiguracao = () => {
    const token = String(process.env.MERCADO_PAGO_ACCESS_TOKEN || '').trim()
    const ambiente = String(process.env.MERCADO_PAGO_AMBIENTE || 'teste').trim().toLowerCase()

    if (!token) {
        throw Object.assign(
            new Error('MERCADO_PAGO_ACCESS_TOKEN não configurado.'),
            { code: 'CONFIGURACAO_AUSENTE' }
        )
    }

    if (!['teste', 'producao'].includes(ambiente)) {
        throw Object.assign(
            new Error('MERCADO_PAGO_AMBIENTE deve ser teste ou producao.'),
            { code: 'CONFIGURACAO_AUSENTE' }
        )
    }

    if (
        ambiente === 'producao' &&
        String(process.env.MERCADO_PAGO_PRODUCAO_HABILITADA || '').toLowerCase() !== 'true'
    ) {
        throw Object.assign(
            new Error('Produção do Mercado Pago está bloqueada. Defina MERCADO_PAGO_PRODUCAO_HABILITADA=true somente após autorização institucional.'),
            { code: 'CONFIGURACAO_AUSENTE' }
        )
    }

    return {
        token,
        timeout: Math.max(3000, Number(process.env.MERCADO_PAGO_API_TIMEOUT_MS || 15000)),
        ambiente
    }
}

// Função responsável por realizar as requisições HTTP ao Mercado Pago
const requisitar = async (metodo, caminho, dados, chaveIdempotencia, cabecalhosExtras = {}) => {
    const { token, timeout } = obterConfiguracao()

    const controlador = new AbortController()
    const temporizador = setTimeout(() => controlador.abort(), timeout)

    try {
        const cabecalhos = {
            Authorization: `Bearer ${token}`,
            Accept: 'application/json'
        }

        if (dados !== undefined) {
            cabecalhos['Content-Type'] = 'application/json'
        }

        if (chaveIdempotencia) {
            cabecalhos['X-Idempotency-Key'] = chaveIdempotencia
        }

        Object.assign(cabecalhos, cabecalhosExtras)

        const resposta = await fetch(`${BASE_URL}${caminho}`, {
            method: metodo,
            headers: cabecalhos,
            body: dados === undefined ? undefined : JSON.stringify(dados),
            signal: controlador.signal
        })

        const texto = await resposta.text()

        let corpo = {}

        try {
            corpo = texto ? JSON.parse(texto) : {}
        } catch (error) {
            corpo = { mensagem: texto }
        }

        if (!resposta.ok) {
            const erro = new Error(
                corpo.message ||
                corpo.error ||
                `Mercado Pago respondeu HTTP ${resposta.status}.`
            )

            erro.code = 'MERCADO_PAGO_ERRO'
            erro.statusCode = resposta.status
            erro.dadosProvedor = corpo

            throw erro
        }

        return corpo
    } catch (error) {
        if (error.name === 'AbortError') {
            throw Object.assign(
                new Error('Tempo limite de comunicação com o Mercado Pago excedido.'),
                { code: 'MERCADO_PAGO_TIMEOUT' }
            )
        }

        throw error
    } finally {
        clearTimeout(temporizador)
    }
}

// Função responsável por criar uma Order Pix no Mercado Pago
const criarOrderPix = (dados, chaveIdempotencia) => {
    const configuracao = obterConfiguracao()

    const valor = Number(dados.valor)
    const valorFormatado = valor.toFixed(2)

    // Ativa o cenário oficial de aprovação automática somente em ambiente de teste,
    // quando a variável estiver habilitada e o valor da cobrança for R$ 50,00.
    const testePixAprovacao =
        configuracao.ambiente === 'teste' &&
        String(process.env.MERCADO_PAGO_TESTE_PIX_APRO || 'false').trim().toLowerCase() === 'true' &&
        valor === 50

    const pagador = testePixAprovacao
        ? {
            email: 'test_payer@example.com',
            first_name: 'APRO'
        }
        : {
            email: dados.email_pagador
        }

    const order = {
        type: 'online',
        total_amount: valorFormatado,
        external_reference: dados.external_reference,
        description: dados.descricao,
        processing_mode: 'automatic',
        payer: pagador,
        transactions: {
            payments: [{
                amount: valorFormatado,
                payment_method: {
                    id: 'pix',
                    type: 'bank_transfer'
                }
            }]
        }
    }

    return requisitar('POST', '/v1/orders', order, chaveIdempotencia)
}

// Função responsável por consultar uma Order existente no Mercado Pago
const obterOrder = (idOrder) => {
    return requisitar(
        'GET',
        `/v1/orders/${encodeURIComponent(idOrder)}`
    )
}

// Função responsável por solicitar o reembolso de uma Order no Mercado Pago
const reembolsarOrder = (idOrder, chaveIdempotencia) => {
    return requisitar(
        'POST',
        `/v1/orders/${encodeURIComponent(idOrder)}/refund`,
        undefined,
        chaveIdempotencia,
        { 'X-Render-In-Process-Refunds': 'true' }
    )
}

// ---| Export dos Serviços |---
module.exports = {
    criarOrderPix,
    obterOrder,
    reembolsarOrder,
    obterConfiguracao
}
