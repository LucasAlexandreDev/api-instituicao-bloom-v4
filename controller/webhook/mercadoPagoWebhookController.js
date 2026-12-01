const { validarAssinatura } = require('../../utils/mercadoPagoWebhook')
const pagamentoService = require('../../service/mercadoPago/pagamentoEventoService')

const receber = async (request, response) => {
    const dataId = String(request.query['data.id'] || request.body?.data?.id || '').trim()
    const requestId = String(request.headers['x-request-id'] || '').trim()
    const assinatura = String(request.headers['x-signature'] || '').trim()
    const segredo = String(process.env.MERCADO_PAGO_WEBHOOK_SECRET || '').trim()

    const valida = validarAssinatura({ dataId, requestId, signature: assinatura, secret: segredo })
    if (!valida) return response.status(401).json({ status: false, message: 'Assinatura de webhook inválida.' })

    try {
        const identificador = request.body?.id ? String(request.body.id) : `${request.body?.action || 'order'}:${dataId}`
        await pagamentoService.processarNotificacaoOrder(dataId, identificador, request.body || {})
        return response.status(200).json({ status: true, message: 'Notificação processada.' })
    } catch (error) {
        console.error('[Bloom][MercadoPago][WEBHOOK_FALHA]', { code: error.code || 'ERRO', message: error.message })
        return response.status(500).json({ status: false, message: 'Não foi possível processar a notificação.' })
    }
}

module.exports = { receber }
