const conexao = require('../../database_config/knexConfig')

const obterEventoDoAluno = async (idAluno, idEvento, transacao = conexao) => transacao('vw_eventos_estudante')
    .where({ id_aluno: idAluno, id_evento: idEvento })
    .first('id_evento', 'id_instituicao', 'nome', 'descricao', 'custo', 'status', 'data_evento')

const obterEmailAluno = async (idAluno, transacao = conexao) => transacao('tbl_aluno as aluno')
    .innerJoin('tbl_usuario as usuario', 'usuario.id', 'aluno.id_usuario')
    .where('aluno.id', idAluno)
    .first('usuario.email', 'usuario.nome')

const obterPorIdempotencia = async (idAluno, idEvento, chave, transacao = conexao) => transacao('tbl_evento_pagamento')
    .where({ id_aluno: idAluno, id_evento: idEvento, chave_idempotencia: chave })
    .first()

const obterTentativaAtiva = async (idAluno, idEvento, transacao = conexao) => transacao('tbl_evento_pagamento')
    .where({ id_aluno: idAluno, id_evento: idEvento })
    .whereIn('status', ['criando', 'aguardando_pagamento', 'aprovado', 'reembolso_pendente', 'reembolso_falhou', 'cancelado_sem_reembolso'])
    .orderBy('id', 'desc')
    .first()

const criarRegistroPagamento = async (dados) => {
    const [id] = await conexao('tbl_evento_pagamento').insert(dados)
    return Number(id)
}

const atualizarOrderCriada = async (idPagamento, dados) => conexao('tbl_evento_pagamento')
    .where({ id: idPagamento })
    .update(dados)

const obterPagamentoDoAluno = async (idAluno, idEvento, idPagamento) => conexao('tbl_evento_pagamento')
    .where({ id: idPagamento, id_aluno: idAluno, id_evento: idEvento })
    .first('id', 'id_evento', 'valor', 'status', 'status_provedor', 'ticket_url', 'pix_qr_code', 'pix_qr_code_base64', 'criado_em', 'reembolsado_em')

const obterPagamentoPorOrder = async (idOrder, transacao = conexao) => transacao('tbl_evento_pagamento')
    .where({ id_order_mercado_pago: String(idOrder) })
    .first()

const registrarWebhook = async (dados) => {
    const [id] = await conexao('tbl_evento_pagamento_webhook').insert(dados).onConflict('id_notificacao').ignore()
    return Number(id || 0)
}

const concluirWebhook = async (idNotificacao, status, erro = null) => conexao('tbl_evento_pagamento_webhook')
    .where({ id_notificacao: idNotificacao })
    .update({ status_processamento: status, erro_processamento: erro, processado_em: status === 'processado' ? conexao.fn.now() : null })

const atualizarStatusOrder = async (idOrder, statusPagamento, statusProvedor, dados = {}) => conexao.transaction(async (transacao) => {
    const pagamento = await transacao('tbl_evento_pagamento')
        .where({ id_order_mercado_pago: String(idOrder) })
        .forUpdate()
        .first()
    if (!pagamento) return null
    if (pagamento.status === 'reembolsado') return { id_pagamento: Number(pagamento.id), status: 'reembolsado', id_evento: Number(pagamento.id_evento), id_aluno: Number(pagamento.id_aluno) }
    if (pagamento.status === 'cancelado_sem_reembolso' && statusPagamento !== 'reembolsado') return { id_pagamento: Number(pagamento.id), status: 'cancelado_sem_reembolso', id_evento: Number(pagamento.id_evento), id_aluno: Number(pagamento.id_aluno) }
    if (['reembolso_pendente', 'reembolso_falhou'].includes(pagamento.status) && statusPagamento !== 'reembolsado') {
        return { id_pagamento: Number(pagamento.id), status: pagamento.status, id_evento: Number(pagamento.id_evento), id_aluno: Number(pagamento.id_aluno) }
    }
    if (pagamento.status === 'aprovado' && !['aprovado', 'reembolsado'].includes(statusPagamento)) {
        return { id_pagamento: Number(pagamento.id), status: 'aprovado', id_evento: Number(pagamento.id_evento), id_aluno: Number(pagamento.id_aluno) }
    }

    const evento = await transacao('tbl_evento')
        .where({ id: pagamento.id_evento })
        .first('id', 'status', 'custo')

    const statusFinal = statusPagamento === 'aprovado' && evento?.status === 'cancelado' ? 'reembolso_pendente' : statusPagamento
    const campos = { status: statusFinal, status_provedor: statusProvedor, atualizado_em: transacao.fn.now() }
    if (statusFinal === 'reembolsado') campos.reembolsado_em = transacao.fn.now()
    if (dados.id_pagamento_mercado_pago) campos.id_pagamento_mercado_pago = String(dados.id_pagamento_mercado_pago)
    await transacao('tbl_evento_pagamento').where({ id: pagamento.id }).update(campos)

    // A aprovação é persistida antes da inscrição para que o gatilho de integridade financeira a reconheça.
    if (statusPagamento === 'aprovado' && evento?.status === 'publicado') {
        await transacao('tbl_evento_participacao')
            .insert({ id_evento: pagamento.id_evento, id_aluno: pagamento.id_aluno, status: 'inscrito' })
            .onConflict(['id_evento', 'id_aluno'])
            .merge({ status: 'inscrito', atualizado_em: transacao.fn.now() })
    }

    if (statusFinal === 'reembolso_pendente') {
        await transacao('tbl_evento_pagamento_outbox')
            .insert({ id_evento_pagamento: pagamento.id, status: 'pendente', tentativas: 0 })
            .onConflict('id_evento_pagamento').ignore()
    }

    return { id_pagamento: Number(pagamento.id), status: statusFinal, id_evento: Number(pagamento.id_evento), id_aluno: Number(pagamento.id_aluno) }
})

const listarPagamentosAprovadosEvento = async (idEvento, transacao = conexao) => transacao('tbl_evento_pagamento')
    .where({ id_evento: idEvento, status: 'aprovado' })
    .select('id', 'id_order_mercado_pago')

const reservarReembolsos = async (limite = 5) => conexao.transaction(async (transacao) => {
    const limiteBloqueio = new Date(Date.now() - 5 * 60 * 1000)
    await transacao('tbl_evento_pagamento_outbox')
        .where({ status: 'processando' })
        .andWhere('atualizado_em', '<=', limiteBloqueio)
        .update({ status: 'falha', proxima_tentativa_em: new Date(), atualizado_em: transacao.fn.now() })

    const jobs = await transacao('tbl_evento_pagamento_outbox as fila')
        .innerJoin('tbl_evento_pagamento as pagamento', 'pagamento.id', 'fila.id_evento_pagamento')
        .whereIn('fila.status', ['pendente', 'falha', 'aguardando'])
        .andWhere((consulta) => consulta.whereNull('fila.proxima_tentativa_em').orWhere('fila.proxima_tentativa_em', '<=', transacao.fn.now()))
        .orderBy('fila.id', 'asc')
        .limit(limite)
        .forUpdate()
        .skipLocked()
        .select('fila.id as id_fila', 'fila.status', 'fila.tentativas', 'pagamento.id as id_pagamento', 'pagamento.id_order_mercado_pago', 'pagamento.chave_idempotencia_reembolso')

    for (const job of jobs) {
        await transacao('tbl_evento_pagamento_outbox').where({ id: job.id_fila }).update({ status: 'processando', tentativas: Number(job.tentativas || 0) + 1, atualizado_em: transacao.fn.now() })
    }
    return jobs
})

const registrarResultadoReembolso = async (job, resultado, erro = null) => conexao.transaction(async (transacao) => {
    const statusFila = resultado === 'reembolsado' ? 'concluido' : resultado === 'aguardando' ? 'aguardando' : 'falha'
    const minutos = statusFila === 'falha' ? 5 : statusFila === 'aguardando' ? 2 : 0
    const proximaTentativa = minutos ? new Date(Date.now() + minutos * 60 * 1000) : null
    await transacao('tbl_evento_pagamento_outbox').where({ id: job.id_fila }).update({
        status: statusFila,
        ultimo_erro: erro ? String(erro).slice(0, 1000) : null,
        proxima_tentativa_em: proximaTentativa,
        atualizado_em: transacao.fn.now()
    })
    if (resultado === 'reembolsado') {
        await transacao('tbl_evento_pagamento').where({ id: job.id_pagamento }).update({ status: 'reembolsado', reembolsado_em: transacao.fn.now(), atualizado_em: transacao.fn.now() })
    } else {
        await transacao('tbl_evento_pagamento').where({ id: job.id_pagamento }).update({ status: 'reembolso_falhou', atualizado_em: transacao.fn.now() })
    }
})

const obterResumoReembolsoEvento = async (idEvento) => {
    const total = await conexao('tbl_evento_pagamento').where({ id_evento: idEvento }).count({ total: '*' }).first()
    const reembolsados = await conexao('tbl_evento_pagamento').where({ id_evento: idEvento, status: 'reembolsado' }).count({ total: '*' }).first()
    const pendentes = await conexao('tbl_evento_pagamento').where({ id_evento: idEvento, status: 'reembolso_pendente' }).count({ total: '*' }).first()
    const falhas = await conexao('tbl_evento_pagamento').where({ id_evento: idEvento, status: 'reembolso_falhou' }).count({ total: '*' }).first()
    return { total: Number(total.total || 0), reembolsados: Number(reembolsados.total || 0), pendentes: Number(pendentes.total || 0), falhas: Number(falhas.total || 0) }
}

module.exports = {
    obterEventoDoAluno,
    obterEmailAluno,
    obterPorIdempotencia,
    obterTentativaAtiva,
    criarRegistroPagamento,
    atualizarOrderCriada,
    obterPagamentoDoAluno,
    obterPagamentoPorOrder,
    registrarWebhook,
    concluirWebhook,
    atualizarStatusOrder,
    listarPagamentosAprovadosEvento,
    reservarReembolsos,
    registrarResultadoReembolso,
    obterResumoReembolsoEvento
}
