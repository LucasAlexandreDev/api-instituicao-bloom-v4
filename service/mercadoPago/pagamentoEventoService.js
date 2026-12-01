const crypto = require('crypto')
const dao = require('../../model/DAO/pagamento/pagamentoEventoDAO')
const mercadoPago = require('./mercadoPagoService')

const criarErro = (codigo, mensagem) => Object.assign(new Error(mensagem || codigo), { code: codigo })

const obterPagamentoPix = (order) => {
    const pagamentos = order?.transactions?.payments || []
    const pagamento = pagamentos[0] || {}
    const metodo = pagamento.payment_method || {}
    return {
        idPagamento: pagamento.id ? String(pagamento.id) : null,
        qrCode: metodo.qr_code || null,
        qrCodeBase64: metodo.qr_code_base64 || null,
        ticketUrl: metodo.ticket_url || null,
        status: pagamento.status || order.status || 'action_required'
    }
}

const criarPagamentoEvento = async (idAluno, idEvento, chaveInformada) => {
    mercadoPago.obterConfiguracao()
    const evento = await dao.obterEventoDoAluno(idAluno, idEvento)
    if (!evento) throw criarErro('EVENTO_NAO_ENCONTRADO', 'Evento não encontrado ou indisponível para este estudante.')
    if (evento.status !== 'publicado') throw criarErro('EVENTO_INDISPONIVEL', 'O evento não está disponível para inscrições.')
    const valor = Number(evento.custo || 0)
    if (valor <= 0) throw criarErro('EVENTO_GRATUITO', 'Eventos gratuitos não precisam de pagamento.')

    const idempotencia = String(chaveInformada || '').trim().slice(0, 120)
    if (!idempotencia) throw criarErro('CHAVE_IDEMPOTENCIA_OBRIGATORIA', 'Envie o header Idempotency-Key com um identificador único da tentativa.')

    const existente = await dao.obterPorIdempotencia(idAluno, idEvento, idempotencia)
    if (existente?.id_order_mercado_pago) {
        return {
            id_pagamento: Number(existente.id),
            id_order_mercado_pago: existente.id_order_mercado_pago,
            status: existente.status,
            pix: { qr_code: existente.pix_qr_code, qr_code_base64: existente.pix_qr_code_base64, ticket_url: existente.ticket_url },
            ja_existente: true
        }
    }
    if (existente && existente.status !== 'criando') {
        return { id_pagamento: Number(existente.id), status: existente.status, external_reference: existente.external_reference, ja_existente: true }
    }

    const tentativaAtiva = await dao.obterTentativaAtiva(idAluno, idEvento)
    if (!existente && tentativaAtiva?.status === 'aprovado') {
        return { id_pagamento: Number(tentativaAtiva.id), status: 'aprovado', ja_pago: true }
    }
    if (!existente && tentativaAtiva && ['aguardando_pagamento', 'reembolso_pendente', 'reembolso_falhou', 'criando'].includes(tentativaAtiva.status)) {
        return {
            id_pagamento: Number(tentativaAtiva.id),
            status: tentativaAtiva.status,
            pix: { qr_code: tentativaAtiva.pix_qr_code, qr_code_base64: tentativaAtiva.pix_qr_code_base64, ticket_url: tentativaAtiva.ticket_url },
            ja_existente: true
        }
    }

    const aluno = await dao.obterEmailAluno(idAluno)
    if (!aluno?.email) throw criarErro('EMAIL_ESTUDANTE_AUSENTE', 'O cadastro do estudante não possui e-mail para criar o pagamento.')

    // Se houve timeout depois de o Mercado Pago receber a criação, a mesma chave e
    // referência externa são reutilizadas para consultar/repetir com idempotência.
    const referencia = existente?.external_reference || `BLOOM-EVENTO-${idEvento}-${crypto.randomUUID()}`
    const idPagamento = existente ? Number(existente.id) : await dao.criarRegistroPagamento({
        id_evento: idEvento,
        id_aluno: idAluno,
        valor,
        external_reference: referencia,
        status: 'criando',
        status_provedor: 'criando',
        chave_idempotencia: idempotencia,
        chave_idempotencia_reembolso: `bloom-refund-${crypto.randomUUID()}`
    })

    try {
        const order = await mercadoPago.criarOrderPix({
            valor,
            external_reference: referencia,
            descricao: String(evento.nome || 'Evento Bloom').slice(0, 150),
            email_pagador: aluno.email
        }, idempotencia)
        const pix = obterPagamentoPix(order)
        const status = order.status === 'processed' || pix.status === 'processed' ? 'aprovado' : 'aguardando_pagamento'

        await dao.atualizarOrderCriada(idPagamento, {
            id_order_mercado_pago: String(order.id),
            id_pagamento_mercado_pago: pix.idPagamento,
            ticket_url: pix.ticketUrl,
            pix_qr_code: pix.qrCode,
            pix_qr_code_base64: pix.qrCodeBase64,
            status,
            status_provedor: String(order.status || pix.status),
            atualizado_em: new Date()
        })

        if (status === 'aprovado') await dao.atualizarStatusOrder(order.id, 'aprovado', order.status, { id_pagamento_mercado_pago: pix.idPagamento })

        return {
            id_pagamento: idPagamento,
            id_order_mercado_pago: String(order.id),
            external_reference: referencia,
            status,
            valor,
            pix: { qr_code: pix.qrCode, qr_code_base64: pix.qrCodeBase64, ticket_url: pix.ticketUrl },
            ambiente: String(process.env.MERCADO_PAGO_AMBIENTE || 'teste')
        }
    } catch (error) {
        // Erros 4xx são recusas definitivas; timeout/rede mantém 'criando' para
        // que a mesma chave Idempotency-Key possa ser reenviada com segurança.
        if (error.statusCode >= 400 && error.statusCode < 500) {
            await dao.atualizarOrderCriada(idPagamento, { status: 'recusado', status_provedor: error.code || 'erro_criacao', atualizado_em: new Date() })
        }
        throw error
    }
}

const obterPagamentoAluno = async (idAluno, idEvento, idPagamento) => {
    const pagamento = await dao.obterPagamentoDoAluno(idAluno, idEvento, idPagamento)
    if (!pagamento) return null
    return {
        ...pagamento,
        id: Number(pagamento.id),
        id_evento: Number(pagamento.id_evento),
        valor: Number(pagamento.valor),
        pix: { qr_code: pagamento.pix_qr_code, qr_code_base64: pagamento.pix_qr_code_base64, ticket_url: pagamento.ticket_url }
    }
}

const processarNotificacaoOrder = async (idOrder, identificadorNotificacao, dadosNotificacao = {}) => {
    const idNotificacao = String(identificadorNotificacao || `order:${idOrder}`).slice(0, 190)
    await dao.registrarWebhook({
        id_notificacao: idNotificacao,
        data_id: String(idOrder),
        tipo: String(dadosNotificacao.type || 'order'),
        acao: String(dadosNotificacao.action || 'updated'),
        payload: JSON.stringify(dadosNotificacao),
        assinatura_validada: 1,
        status_processamento: 'recebido'
    })

    try {
        const order = await mercadoPago.obterOrder(idOrder)
        const pagamentoMercadoPago = obterPagamentoPix(order)
        let status = 'aguardando_pagamento'
        if (order.status === 'refunded' || order.status_detail === 'refunded') status = 'reembolsado'
        else if (order.status === 'processed' || pagamentoMercadoPago.status === 'processed') status = 'aprovado'
        else if (['failed', 'cancelled'].includes(order.status)) status = order.status === 'failed' ? 'recusado' : 'cancelado'
        const resultado = await dao.atualizarStatusOrder(idOrder, status, order.status, { id_pagamento_mercado_pago: pagamentoMercadoPago.idPagamento })
        await dao.concluirWebhook(idNotificacao, 'processado')
        return resultado
    } catch (error) {
        await dao.concluirWebhook(idNotificacao, 'falha', error.message)
        throw error
    }
}

module.exports = { criarPagamentoEvento, obterPagamentoAluno, processarNotificacaoOrder }
