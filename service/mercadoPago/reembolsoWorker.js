const dao = require('../../model/DAO/pagamento/pagamentoEventoDAO')
const mercadoPago = require('./mercadoPagoService')

let temporizador = null
let executando = false

const processarLote = async () => {
    if (executando || !process.env.MERCADO_PAGO_ACCESS_TOKEN) return
    executando = true
    try {
        const jobs = await dao.reservarReembolsos(5)
        for (const job of jobs) {
            try {
                let order
                if (job.status === 'aguardando') {
                    order = await mercadoPago.obterOrder(job.id_order_mercado_pago)
                } else {
                    const chave = job.chave_idempotencia_reembolso || `bloom-refund-${job.id_pagamento}`
                    order = await mercadoPago.reembolsarOrder(job.id_order_mercado_pago, chave)
                }
                const status = String(order.status || '').toLowerCase()
                const detalhe = String(order.status_detail || '').toLowerCase()
                const reembolsos = order.transactions?.refunds || order.refunds || []
                const todosReembolsados = reembolsos.length > 0 && reembolsos.every((item) => String(item.status || '').toLowerCase() === 'processed')
                if (status === 'refunded' || detalhe === 'refunded' || todosReembolsados) {
                    await dao.registrarResultadoReembolso(job, 'reembolsado')
                } else {
                    await dao.registrarResultadoReembolso(job, 'aguardando', `Status recebido do Mercado Pago: ${status || 'indefinido'} / ${detalhe || 'sem detalhe'}`)
                }
            } catch (error) {
                try {
                    const orderAtualizada = await mercadoPago.obterOrder(job.id_order_mercado_pago)
                    if (String(orderAtualizada.status_detail || '').toLowerCase() === 'refunded' || String(orderAtualizada.status || '').toLowerCase() === 'refunded') {
                        await dao.registrarResultadoReembolso(job, 'reembolsado')
                        continue
                    }
                } catch (erroConsulta) {
                    console.error('[Bloom][MercadoPago][CONSULTA_REEMBOLSO_FALHOU]', { pagamento: job.id_pagamento, code: erroConsulta.code || 'ERRO' })
                }
                await dao.registrarResultadoReembolso(job, 'falha', error.message)
                console.error('[Bloom][MercadoPago][REEMBOLSO_FALHOU]', { pagamento: job.id_pagamento, code: error.code || 'ERRO', message: error.message })
            }
        }
    } catch (error) {
        console.error('[Bloom][MercadoPago][FILA_REEMBOLSO_FALHOU]', { code: error.code || 'ERRO', message: error.message })
    } finally {
        executando = false
    }
}

const iniciarWorkerReembolsos = () => {
    if (String(process.env.MERCADO_PAGO_REEMBOLSO_WORKER_ENABLED || 'true').toLowerCase() === 'false') return
    if (temporizador) return
    const intervalo = Math.max(3000, Number(process.env.MERCADO_PAGO_REEMBOLSO_INTERVAL_MS || 5000))
    temporizador = setInterval(processarLote, intervalo)
    if (typeof temporizador.unref === 'function') temporizador.unref()
    processarLote()
}

const pararWorkerReembolsos = () => {
    if (temporizador) clearInterval(temporizador)
    temporizador = null
}

module.exports = { iniciarWorkerReembolsos, pararWorkerReembolsos, processarLote }
