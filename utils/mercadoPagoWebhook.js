const crypto = require('crypto')

// Valida o HMAC-SHA256 conforme o manifesto de assinatura de notificações do Mercado Pago.
const validarAssinatura = ({ dataId, requestId, signature, secret }) => {
    if (!dataId || !requestId || !signature || !secret) return false

    const partes = Object.fromEntries(String(signature).split(',').map((parte) => {
        const indice = parte.indexOf('=')
        return indice > -1 ? [parte.slice(0, indice).trim(), parte.slice(indice + 1).trim()] : ['', '']
    }).filter(([chave, valor]) => chave && valor))

    if (!partes.ts || !partes.v1) return false

    const manifesto = `id:${String(dataId).toLowerCase()};request-id:${requestId};ts:${partes.ts};`
    const esperado = crypto.createHmac('sha256', secret).update(manifesto).digest('hex')
    const recebidoBuffer = Buffer.from(partes.v1, 'hex')
    const esperadoBuffer = Buffer.from(esperado, 'hex')

    return recebidoBuffer.length === esperadoBuffer.length && crypto.timingSafeEqual(recebidoBuffer, esperadoBuffer)
}

module.exports = { validarAssinatura }
