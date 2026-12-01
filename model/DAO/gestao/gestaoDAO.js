/*****************************************************************************
 * Objective  : Arquivo DAO responsável por gerenciar eventos, comunicados, salas, matérias, turmas, grade horária, códigos de acesso e exclusão de recursos institucionais no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.1
*****************************************************************************/

// ---| Import de Bibliotecas |---
const crypto = require('crypto')

// ---| Import da Conexão e Módulos Auxiliares |---
const conexao                      = require('../../database_config/knexConfig')
const { montarMetadadosPaginacao } = require('../../../utils/paginacao')
const armazenamentoService = require('../../../service/armazenamento/armazenamentoService')

// ---| Constantes e Tabelas de Referência |---
const TIPOS_COMUNICADO = ['Avisos', 'Informativos', 'Orientações', 'Eventos']
const RECORRENCIAS     = ['nao_se_repete', 'se_repete']
const DIAS             = ['Segunda', 'Terca', 'Quarta', 'Quinta', 'Sexta']

// ---| Funções Utilitárias Internas |---

// Função auxiliar responsável por remover acentos e padronizar strings para comparação
const normalizar = (valor) => String(valor || '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .trim()
    .toLowerCase()

// Função auxiliar responsável por normalizar variações singular/plural dos tipos de evento
const normalizarTipoEvento = (valor) => {
    const aliases = {
        palestra  : 'palestra',
        palestras : 'palestra',
        oficina   : 'oficina',
        oficinas  : 'oficina',
        campanha  : 'campanha',
        campanhas : 'campanha',
        festa     : 'festa',
        festas    : 'festa',
        reuniao   : 'reuniao',
        reunioes  : 'reuniao'
    }

    const chave = normalizar(valor)
    return aliases[chave] || chave
}

// Função auxiliar responsável por formatar o nome do tipo de evento no padrão de exibição
const formatarTipoEvento = (valor) => ({
    palestra : 'Palestras',
    oficina  : 'Oficinas',
    campanha : 'Campanhas',
    festa    : 'Festas',
    reuniao  : 'Reuniões'
})[normalizarTipoEvento(valor)] || valor

// Função auxiliar responsável por extrair o ID numérico do retorno de inserção do Knex
const obterId = (resultado) => Number(Array.isArray(resultado) ? resultado[0] : resultado)

// Função auxiliar responsável por criar uma instância de Error com código semântico
const erro = (codigo, mensagem) => Object.assign(new Error(mensagem), { code: codigo })

// Função auxiliar responsável por lançar erro padronizado quando um relacionamento não pertence à instituição
const validarRelacionamento = (mensagem) => {
    throw erro(
        'RELACIONAMENTO_NAO_AUTORIZADO',
        mensagem || 'O relacionamento informado nao pertence a instituicao.'
    )
}

// ---| Validação de Relacionamentos e Catálogos Internos |---

// Função responsável por verificar se todas as turmas informadas pertencem à instituição
const buscarIdsTurmas = async (transacao, idInstituicao, ids) => {
    if (!ids || !ids.length) return true

    const resultado = await transacao('tbl_turma as turma')
        .innerJoin('tbl_curso as curso', 'curso.id', 'turma.id_curso')
        .where('curso.id_instituicao', idInstituicao)
        .whereIn('turma.id', ids)
        .count({ total: '*' })
        .first()

    return Number(resultado.total) === ids.length
}

// Função responsável por verificar se todas as salas informadas pertencem à instituição
const buscarIdsSalas = async (transacao, idInstituicao, ids) => {
    if (!ids || !ids.length) return true

    const resultado = await transacao('tbl_sala')
        .where({ id_instituicao: idInstituicao })
        .whereIn('id', ids)
        .count({ total: '*' })
        .first()

    return Number(resultado.total) === ids.length
}

// Função responsável por verificar se todos os cursos informados pertencem à instituição
const buscarIdsCursos = async (transacao, idInstituicao, ids) => {
    const resultado = await transacao('tbl_curso')
        .where({ id_instituicao: idInstituicao })
        .whereIn('id', ids)
        .count({ total: '*' })
        .first()

    return Number(resultado.total) === ids.length
}

// Função responsável por localizar o registro de tipo de evento correspondente ao nome informado
const buscarTipoEvento = async (transacao, tipo) => {
    const tipos = await transacao('tbl_tipo_evento').select('id', 'nome')
    const chave = normalizarTipoEvento(tipo)

    return tipos.find((item) => normalizarTipoEvento(item.nome) === chave) || null
}

// Função responsável por localizar o registro de tipo de comunicado ativo pelo nome ou código
const buscarTipoComunicado = async (transacao, tipo) => {
    const tipos = await transacao('tbl_tipo_comunicado')
        .where({ ativo: 1 })
        .select('id', 'nome', 'codigo')

    const chave = normalizar(tipo)

    return tipos.find((item) =>
        normalizar(item.nome) === chave || normalizar(item.codigo) === chave
    ) || null
}

// Função auxiliar responsável por executar paginação padrão sobre uma consulta base
const listarComPaginacao = async (consulta, paginacao) => {
    const total = await consulta
        .clone()
        .clearSelect()
        .clearOrder()
        .countDistinct({ total: 'id' })
        .first()

    const registros = await consulta
        .clone()
        .orderBy('id', 'desc')
        .limit(paginacao.limit)
        .offset(paginacao.offset)

    return {
        registros : registros,
        paginacao : montarMetadadosPaginacao(
            paginacao.page,
            paginacao.limit,
            total.total
        )
    }
}

// ---| Gerenciamento de Eventos |---

// Função responsável por consultar os totais de inscritos ativos e cancelados dos eventos informados
const obterTotaisPagamentosEventos = async (idsEventos) => {
    if (!idsEventos.length) return new Map()

    const registros = await conexao('tbl_evento_pagamento')
        .whereIn('id_evento', idsEventos)
        .select('id_evento', 'status')
        .count({ total: '*' })
        .groupBy('id_evento', 'status')

    const totais = new Map()
    for (const registro of registros) {
        const idEvento = Number(registro.id_evento)
        if (!totais.has(idEvento)) totais.set(idEvento, {
            total: 0,
            aguardando_pagamento: 0,
            aprovados: 0,
            reembolso_pendente: 0,
            reembolsados: 0,
            reembolso_falhou: 0,
            recusados: 0
        })
        const item = totais.get(idEvento)
        const quantidade = Number(registro.total || 0)
        item.total += quantidade
        if (registro.status === 'aguardando_pagamento') item.aguardando_pagamento += quantidade
        if (registro.status === 'aprovado') item.aprovados += quantidade
        if (registro.status === 'reembolso_pendente') item.reembolso_pendente += quantidade
        if (registro.status === 'reembolsado') item.reembolsados += quantidade
        if (registro.status === 'reembolso_falhou') item.reembolso_falhou += quantidade
        if (registro.status === 'recusado') item.recusados += quantidade
    }
    return totais
}

const obterTotaisParticipacaoEventos = async (idsEventos) => {
    if (!idsEventos.length) return new Map()

    const registros = await conexao('tbl_evento_participacao')
        .whereIn('id_evento', idsEventos)
        .select('id_evento')
        .select(
            conexao.raw(`
                COUNT(
                    CASE
                        WHEN LOWER(COALESCE(status, '')) <> 'cancelado'
                        THEN 1
                    END
                ) AS total_inscritos
            `),
            conexao.raw(`
                COUNT(
                    CASE
                        WHEN LOWER(COALESCE(status, '')) = 'cancelado'
                        THEN 1
                    END
                ) AS total_cancelados
            `)
        )
        .groupBy('id_evento')

    return new Map(
        registros.map((item) => [
            Number(item.id_evento),
            {
                total_inscritos  : Number(item.total_inscritos  || 0),
                total_cancelados : Number(item.total_cancelados || 0)
            }
        ])
    )
}

// Função responsável por listar os eventos da instituição com filtros, paginação, turmas vinculadas e totais de participação
const listarEventos = async (idInstituicao, filtros, paginacao) => {
    const consulta = conexao('tbl_evento as evento')
        .innerJoin('tbl_tipo_evento as tipo', 'tipo.id', 'evento.id_tipo_evento')
        .where('evento.id_instituicao', idInstituicao)
        .select(
            'evento.id as id_evento',
            'evento.nome',
            'evento.descricao',
            'evento.observacoes',
            'evento.local_do_evento',
            'evento.custo',
            'evento.status',
            'evento.data_evento',
            'evento.horario_inicio',
            'evento.horario_fim',
            'evento.recorrencia',
            'evento.url_imagem',
            'tipo.nome as tipo',
            'evento.id_tipo_evento'
        )

    if (filtros.tipo && normalizar(filtros.tipo) !== 'todos') {
        const tipo = await buscarTipoEvento(conexao, filtros.tipo)

        if (tipo) {
            consulta.where('evento.id_tipo_evento', tipo.id)
        } else {
            consulta.whereRaw('1 = 0')
        }
    }

    if (filtros.data_inicio) {
        consulta.where('evento.data_evento', '>=', filtros.data_inicio)
    }

    if (filtros.data_fim) {
        consulta.where('evento.data_evento', '<=', filtros.data_fim)
    }

    const total = await consulta
        .clone()
        .clearSelect()
        .clearOrder()
        .count({ total: 'evento.id' })
        .first()

    const registros = await consulta
        .clone()
        .orderBy('evento.data_evento', 'desc')
        .orderBy('evento.horario_inicio', 'asc')
        .limit(paginacao.limit)
        .offset(paginacao.offset)

    const ids = registros.map((item) => Number(item.id_evento))

    const participantes = ids.length
        ? await conexao('tbl_evento_turma as rel')
            .innerJoin('tbl_turma as turma', 'turma.id', 'rel.id_turma')
            .innerJoin('tbl_curso as curso', 'curso.id', 'turma.id_curso')
            .where('curso.id_instituicao', idInstituicao)
            .whereIn('rel.id_evento', ids)
            .select(
                'rel.id_evento',
                'turma.id as id_turma',
                'turma.nome as turma'
            )
        : []

    const totaisParticipacao = await obterTotaisParticipacaoEventos(ids)
    const totaisPagamentos = await obterTotaisPagamentosEventos(ids)

    return {
        registros : registros.map((item) => ({
            ...item,
            tipo_custo   : Number(item.custo || 0) > 0 ? 'pago' : 'gratuito',
            tipo         : formatarTipoEvento(item.tipo),
            turmas       : participantes.filter(
                (participante) => Number(participante.id_evento) === Number(item.id_evento)
            ),
            participacao : totaisParticipacao.get(Number(item.id_evento)) || {
                total_inscritos  : 0,
                total_cancelados : 0
            },
            pagamentos: totaisPagamentos.get(Number(item.id_evento)) || { total: 0, aguardando_pagamento: 0, aprovados: 0, reembolso_pendente: 0, reembolsados: 0, reembolso_falhou: 0, recusados: 0 }
        })),
        paginacao : montarMetadadosPaginacao(
            paginacao.page,
            paginacao.limit,
            total.total
        )
    }
}

// Função responsável por consultar os detalhes de um evento específico da instituição
const obterEvento = async (id, idInstituicao) => {
    const item = await conexao('tbl_evento as evento')
        .innerJoin('tbl_tipo_evento as tipo', 'tipo.id', 'evento.id_tipo_evento')
        .where({
            'evento.id'             : id,
            'evento.id_instituicao' : idInstituicao
        })
        .first(
            'evento.id as id_evento',
            'evento.nome',
            'evento.descricao',
            'evento.observacoes',
            'evento.local_do_evento',
            'evento.custo',
            'evento.status',
            'evento.data_evento',
            'evento.horario_inicio',
            'evento.horario_fim',
            'evento.recorrencia',
            'evento.url_imagem',
            'tipo.nome as tipo',
            'evento.id_tipo_evento'
        )

    if (!item) return null

    const turmas = await conexao('tbl_evento_turma as rel')
        .innerJoin('tbl_turma as turma', 'turma.id', 'rel.id_turma')
        .innerJoin('tbl_curso as curso', 'curso.id', 'turma.id_curso')
        .where({
            'curso.id_instituicao' : idInstituicao,
            'rel.id_evento'        : id
        })
        .select(
            'turma.id as id_turma',
            'turma.nome as turma'
        )

    const totaisParticipacao = await obterTotaisParticipacaoEventos([Number(id)])
    const totaisPagamentos = await obterTotaisPagamentosEventos([Number(id)])

    return {
        ...item,
        tipo_custo   : Number(item.custo || 0) > 0 ? 'pago' : 'gratuito',
        tipo         : formatarTipoEvento(item.tipo),
        turmas       : turmas,
        participacao : totaisParticipacao.get(Number(id)) || {
            total_inscritos  : 0,
            total_cancelados : 0
        },
        pagamentos: totaisPagamentos.get(Number(id)) || { total: 0, aguardando_pagamento: 0, aprovados: 0, reembolso_pendente: 0, reembolsados: 0, reembolso_falhou: 0, recusados: 0 }
    }
}

// Função auxiliar responsável por sincronizar as turmas participantes de um evento
const salvarParticipantesEvento = async (transacao, idEvento, idsTurmas) => {
    await transacao('tbl_evento_turma')
        .where({ id_evento: idEvento })
        .del()

    if (idsTurmas && idsTurmas.length) {
        await transacao('tbl_evento_turma').insert(
            idsTurmas.map((idTurma) => ({
                id_evento : idEvento,
                id_turma  : idTurma
            }))
        )
    }
}

// Função responsável por cadastrar um novo evento e vincular suas turmas participantes
const criarEvento = async (dados, idInstituicao) => conexao.transaction(async (transacao) => {
    const tipo = await buscarTipoEvento(transacao, dados.tipo)

    if (!tipo) {
        throw erro('DADOS_INVALIDOS', 'tipo')
    }

    const idsTurmas = dados.ids_turmas || []

    if (!await buscarIdsTurmas(transacao, idInstituicao, idsTurmas)) {
        validarRelacionamento('Uma ou mais turmas nao pertencem a instituicao.')
    }

    const id = obterId(await transacao('tbl_evento').insert({
        nome            : dados.nome.trim(),
        id_tipo_evento  : tipo.id,
        descricao       : dados.descricao.trim(),
        observacoes     : dados.observacoes || null,
        data_evento     : dados.data_evento,
        horario_inicio  : dados.horario_inicio,
        horario_fim     : dados.horario_fim,
        recorrencia     : dados.recorrencia || 'nao_se_repete',
        url_imagem      : dados.url_imagem,
        custo           : dados.custo === undefined ? 0 : Number(dados.custo),
        id_instituicao  : idInstituicao,
        id_sala         : null,
        local_do_evento : dados.local_do_evento || null
    }))

    await salvarParticipantesEvento(transacao, id, idsTurmas)

    return Number(id)
})

// Função responsável por atualizar os dados e as turmas vinculadas de um evento existente
const atualizarEvento = async (id, dados, idInstituicao) => conexao.transaction(async (transacao) => {
    const existente = await transacao('tbl_evento')
        .where({ id, id_instituicao: idInstituicao })
        .first()

    if (!existente) return false

    const campos = {}

    for (const campo of [
        'nome',
        'descricao',
        'observacoes',
        'data_evento',
        'local_do_evento',
        'horario_inicio',
        'horario_fim',
        'recorrencia',
        'url_imagem'
    ]) {
        if (dados[campo] !== undefined) {
            campos[campo] = dados[campo]
        }
    }

    if (dados.tipo !== undefined) {
        const tipo = await buscarTipoEvento(transacao, dados.tipo)

        if (!tipo) {
            throw erro('DADOS_INVALIDOS', 'tipo')
        }

        campos.id_tipo_evento = tipo.id
    }

    if (String(dados.tipo_custo || '').toLowerCase() === 'pago' && dados.custo === undefined && Number(existente.custo || 0) <= 0) {
        throw erro('DADOS_INVALIDOS', 'Informe um custo maior que zero para tornar o evento pago.')
    }

    if (dados.custo !== undefined) {
        const possuiPagamentos = await transacao('tbl_evento_pagamento')
            .where({ id_evento: id })
            .first('id')

        if (possuiPagamentos) {
            throw erro('EVENTO_COM_HISTORICO_FINANCEIRO', 'O custo nao pode ser alterado depois da primeira tentativa de pagamento.')
        }

        campos.custo = Number(dados.custo)
    }

    if (Object.keys(campos).length) {
        await transacao('tbl_evento')
            .where({ id, id_instituicao: idInstituicao })
            .update(campos)
    }

    if (dados.ids_turmas !== undefined) {
        if (!await buscarIdsTurmas(transacao, idInstituicao, dados.ids_turmas)) {
            validarRelacionamento('Uma ou mais turmas nao pertencem a instituicao.')
        }

        await salvarParticipantesEvento(transacao, id, dados.ids_turmas)
    }

    return true
})

// ---| Gerenciamento de Comunicados |---

// Função auxiliar responsável por anexar salas e tags vinculadas aos comunicados listados
const anexarSalasETagsComunicado = async (registros, idInstituicao) => {
    if (!registros.length) return registros

    const ids = registros.map((item) => Number(item.id_comunicado))

    const salas = await conexao('tbl_comunicado_sala as rel')
        .innerJoin('tbl_sala as sala', 'sala.id', 'rel.id_sala')
        .where('sala.id_instituicao', idInstituicao)
        .whereIn('rel.id_comunicado', ids)
        .select(
            'rel.id_comunicado',
            'sala.id as id_sala',
            'sala.nome as sala'
        )

    const tags = await conexao('tbl_comunicado_tag as rel')
        .innerJoin('tbl_tag as tag', 'tag.id', 'rel.id_tag')
        .whereIn('rel.id_comunicado', ids)
        .select(
            'rel.id_comunicado',
            'tag.id as id_tag',
            'tag.nome as tag'
        )

    return registros.map((item) => ({
        ...item,
        salas : salas.filter(
            (sala) => Number(sala.id_comunicado) === Number(item.id_comunicado)
        ),
        tags  : tags.filter(
            (tag) => Number(tag.id_comunicado) === Number(item.id_comunicado)
        )
    }))
}

// Função responsável por listar os comunicados da instituição com filtro de tipo e paginação
const listarComunicados = async (idInstituicao, filtros, paginacao) => {
    const consulta = conexao('tbl_comunicado as comunicado')
        .leftJoin('tbl_evento as evento', 'evento.id', 'comunicado.id_evento')
        .where('comunicado.id_instituicao', idInstituicao)
        .select(
            'comunicado.id as id_comunicado',
            'comunicado.id_evento',
            'evento.nome as evento_nome',
            'comunicado.nome',
            'comunicado.tipo',
            'comunicado.descricao',
            'comunicado.observacoes',
            'comunicado.data_comunicado',
            'comunicado.horario_inicio',
            'comunicado.horario_fim',
            'comunicado.recorrencia',
            'comunicado.url_imagem',
            'comunicado.conteudo',
            'comunicado.id_funcionario',
            'comunicado.permitir_comentarios',
            'comunicado.permitir_perguntas_anonimas'
        )
        .modify((q) => {
            if (filtros.tipo && normalizar(filtros.tipo) !== 'todos') {
                q.where('comunicado.tipo', filtros.tipo)
            }
        })

    const total = await consulta
        .clone()
        .clearSelect()
        .clearOrder()
        .count({ total: '*' })
        .first()

    const registros = await consulta
        .clone()
        .orderBy('data_comunicado', 'desc')
        .orderBy('horario_inicio', 'asc')
        .limit(paginacao.limit)
        .offset(paginacao.offset)

    return {
        registros : await anexarSalasETagsComunicado(registros, idInstituicao),
        paginacao : montarMetadadosPaginacao(
            paginacao.page,
            paginacao.limit,
            total.total
        )
    }
}

// Função responsável por consultar os detalhes de um comunicado específico da instituição
const obterComunicado = async (id, idInstituicao) => {
    const item = await conexao('tbl_comunicado as comunicado')
        .leftJoin('tbl_evento as evento', 'evento.id', 'comunicado.id_evento')
        .where({ 'comunicado.id': id, 'comunicado.id_instituicao': idInstituicao })
        .first(
            'comunicado.id as id_comunicado',
            'comunicado.id_evento',
            'evento.nome as evento_nome',
            'comunicado.nome',
            'comunicado.tipo',
            'comunicado.descricao',
            'comunicado.observacoes',
            'comunicado.data_comunicado',
            'comunicado.horario_inicio',
            'comunicado.horario_fim',
            'comunicado.recorrencia',
            'comunicado.url_imagem',
            'comunicado.conteudo',
            'comunicado.id_funcionario',
            'comunicado.permitir_comentarios',
            'comunicado.permitir_perguntas_anonimas'
        )

    if (!item) return null

    const [resultado] = await anexarSalasETagsComunicado(
        [item],
        idInstituicao
    )

    return resultado
}

// Função auxiliar responsável por sincronizar as salas e tags vinculadas a um comunicado
const salvarRelacoesComunicado = async (transacao, id, idsSalas, idsTags) => {
    if (idsSalas !== undefined) {
        await transacao('tbl_comunicado_sala')
            .where({ id_comunicado: id })
            .del()

        if (idsSalas.length) {
            await transacao('tbl_comunicado_sala').insert(
                idsSalas.map((idSala) => ({
                    id_comunicado : id,
                    id_sala       : idSala
                }))
            )
        }
    }

    if (idsTags !== undefined) {
        await transacao('tbl_comunicado_tag')
            .where({ id_comunicado: id })
            .del()

        if (idsTags.length) {
            await transacao('tbl_comunicado_tag').insert(
                idsTags.map((idTag) => ({
                    id_comunicado : id,
                    id_tag        : idTag
                }))
            )
        }
    }
}

// Função responsável por cadastrar um novo comunicado institucional com suas salas e tags
const criarComunicado = async (dados, idInstituicao, idFuncionario) => conexao.transaction(async (transacao) => {
    if (!await buscarIdsSalas(transacao, idInstituicao, dados.ids_salas)) {
        validarRelacionamento('Uma ou mais salas nao pertencem a instituicao.')
    }

    if (dados.ids_tags && dados.ids_tags.length) {
        const total = await transacao('tbl_tag')
            .whereIn('id', dados.ids_tags)
            .count({ total: '*' })
            .first()

        if (Number(total.total) !== dados.ids_tags.length) {
            throw erro('DADOS_INVALIDOS', 'ids_tags')
        }
    }

    if (idFuncionario !== null && idFuncionario !== undefined) {
        const funcionarioVinculado = await transacao('tbl_funcionario_instituicao')
            .where({
                id_instituicao : idInstituicao,
                id_funcionario : idFuncionario,
                ativo          : 1
            })
            .first('id')

        if (!funcionarioVinculado) {
            validarRelacionamento('O funcionario responsavel nao pertence a instituicao ou esta inativo.')
        }
    }

    const tipoComunicado = await buscarTipoComunicado(transacao, dados.tipo)

    if (!tipoComunicado) {
        throw erro('DADOS_INVALIDOS', 'tipo')
    }

    if (dados.id_evento !== undefined && dados.id_evento !== null) {
        const eventoVinculado = await transacao('tbl_evento')
            .where({ id: dados.id_evento, id_instituicao: idInstituicao })
            .first('id')
        if (!eventoVinculado) validarRelacionamento('O evento informado nao pertence a instituicao.')

        const comunicadoExistente = await transacao('tbl_comunicado')
            .where({ id_evento: Number(dados.id_evento) })
            .first('id')
        if (comunicadoExistente) {
            throw erro('EVENTO_JA_VINCULADO_A_COMUNICADO', 'Este evento ja possui um comunicado vinculado.')
        }
    }

    const id = obterId(await transacao('tbl_comunicado').insert({
        nome                        : dados.nome.trim(),
        tipo                        : tipoComunicado.nome,
        id_tipo_comunicado          : tipoComunicado.id,
        descricao                   : dados.descricao.trim(),
        observacoes                 : dados.observacoes || null,
        data_comunicado             : dados.data_comunicado,
        horario_inicio              : dados.horario_inicio,
        horario_fim                 : dados.horario_fim,
        recorrencia                 : dados.recorrencia || 'nao_se_repete',
        url_imagem                  : dados.url_imagem,
        conteudo                    : dados.conteudo.trim(),
        id_instituicao              : idInstituicao,
        id_funcionario              : idFuncionario,
        titulo                      : dados.nome.trim(),
        url_banner                  : dados.url_imagem,
        permitir_perguntas_anonimas : Number(dados.permitir_perguntas_anonimas ?? false),
        permitir_comentarios        : Number(dados.permitir_comentarios ?? true),
        publicado_em                : new Date(),
        id_evento                   : dados.id_evento || null
    }))

    await salvarRelacoesComunicado(
        transacao,
        id,
        dados.ids_salas,
        dados.ids_tags || []
    )

    return Number(id)
})

// Função responsável por atualizar os dados, salas e tags de um comunicado existente
const atualizarComunicado = async (id, dados, idInstituicao) => conexao.transaction(async (transacao) => {
    const existente = await transacao('tbl_comunicado')
        .where({ id, id_instituicao: idInstituicao })
        .first('id')

    if (!existente) return false

    const campos = {}

    for (const campo of [
        'nome',
        'tipo',
        'descricao',
        'observacoes',
        'data_comunicado',
        'horario_inicio',
        'horario_fim',
        'recorrencia',
        'url_imagem',
        'conteudo',
        'permitir_comentarios',
        'permitir_perguntas_anonimas'
    ]) {
        if (dados[campo] !== undefined) {
            campos[campo] = dados[campo]
        }
    }

    if (dados.tipo !== undefined) {
        const tipoComunicado = await buscarTipoComunicado(transacao, dados.tipo)

        if (!tipoComunicado) {
            throw erro('DADOS_INVALIDOS', 'tipo')
        }

        campos.tipo               = tipoComunicado.nome
        campos.id_tipo_comunicado = tipoComunicado.id
    }

    if (campos.nome !== undefined) {
        campos.titulo = campos.nome
    }

    if (campos.url_imagem !== undefined) {
        campos.url_banner = campos.url_imagem
    }

    if (Object.prototype.hasOwnProperty.call(dados, 'id_evento')) {
        if (dados.id_evento === null) {
            campos.id_evento = null
        } else {
            const eventoVinculado = await transacao('tbl_evento')
                .where({ id: dados.id_evento, id_instituicao: idInstituicao })
                .first('id')
            if (!eventoVinculado) validarRelacionamento('O evento informado nao pertence a instituicao.')

            const comunicadoExistente = await transacao('tbl_comunicado')
                .where({ id_evento: Number(dados.id_evento) })
                .whereNot({ id })
                .first('id')
            if (comunicadoExistente) {
                throw erro('EVENTO_JA_VINCULADO_A_COMUNICADO', 'Este evento ja possui outro comunicado vinculado.')
            }
            campos.id_evento = dados.id_evento
        }
    }

    if (Object.keys(campos).length) {
        await transacao('tbl_comunicado')
            .where({ id, id_instituicao: idInstituicao })
            .update(campos)
    }

    if (
        dados.ids_salas !== undefined &&
        !await buscarIdsSalas(transacao, idInstituicao, dados.ids_salas)
    ) {
        validarRelacionamento('Uma ou mais salas nao pertencem a instituicao.')
    }

    if (dados.ids_tags !== undefined && dados.ids_tags.length) {
        const total = await transacao('tbl_tag')
            .whereIn('id', dados.ids_tags)
            .count({ total: '*' })
            .first()

        if (Number(total.total) !== dados.ids_tags.length) {
            throw erro('DADOS_INVALIDOS', 'ids_tags')
        }
    }

    await salvarRelacoesComunicado(
        transacao,
        id,
        dados.ids_salas,
        dados.ids_tags
    )

    return true
})

// ---| Gerenciamento de Salas |---

// Função responsável por listar as salas da instituição com filtro de status, paginação e contadores de cards
const listarSalas = async (idInstituicao, filtros = {}, paginacao) => {
    const consulta = conexao('tbl_sala as sala')
        .innerJoin('tbl_tipo_sala as tipo', 'tipo.id', 'sala.id_tipo_sala')
        .where('sala.id_instituicao', idInstituicao)
        .select(
            'sala.id as id_sala',
            'sala.nome',
            'sala.capacidade',
            'sala.descricao',
            'sala.id_tipo_sala',
            'tipo.tipo as tipo',
            'sala.id_midia_icone',
            'sala.ativa'
        )
        .modify((q) => {
            if (['ativas', 'ativos'].includes(filtros.status)) {
                q.where('sala.ativa', 1)
            }
            if (['inativas', 'inativos'].includes(filtros.status)) {
                q.where('sala.ativa', 0)
            }
        })

    const total = await consulta
        .clone()
        .clearSelect()
        .clearOrder()
        .count({ total: '*' })
        .first()

    const registros = await consulta
        .clone()
        .orderBy('sala.nome', 'asc')
        .limit(paginacao.limit)
        .offset(paginacao.offset)

    const totais = await conexao('tbl_sala')
        .where({ id_instituicao: idInstituicao })
        .select(
            conexao.raw('COUNT(*) AS todas'),
            conexao.raw('SUM(CASE WHEN ativa = 1 THEN 1 ELSE 0 END) AS ativas'),
            conexao.raw('SUM(CASE WHEN ativa = 0 THEN 1 ELSE 0 END) AS inativas')
        )
        .first()

    return {
        registros : await armazenamentoService.anexarMidiasIcone(registros, idInstituicao, 'sala'),
        cards     : {
            todas    : Number(totais.todas    || 0),
            ativas   : Number(totais.ativas   || 0),
            inativas : Number(totais.inativas || 0)
        },
        paginacao : montarMetadadosPaginacao(
            paginacao.page,
            paginacao.limit,
            total.total
        )
    }
}

// Função responsável por consultar os detalhes de uma sala específica da instituição
const obterSala = async (id, idInstituicao) => {
    const registro = await conexao('tbl_sala as sala')
        .innerJoin('tbl_tipo_sala as tipo', 'tipo.id', 'sala.id_tipo_sala')
        .where({
            'sala.id'             : id,
            'sala.id_instituicao' : idInstituicao
        })
        .first(
            'sala.id as id_sala',
            'sala.nome',
            'sala.capacidade',
            'sala.descricao',
            'sala.id_tipo_sala',
            'tipo.tipo as tipo',
            'sala.id_midia_icone',
            'sala.ativa'
        )
    if (!registro) return null
    const [comMidia] = await armazenamentoService.anexarMidiasIcone([registro], idInstituicao, 'sala')
    return comMidia
}

// Função responsável por cadastrar uma nova sala vinculada à instituição
const criarSala = async (dados, idInstituicao) => conexao.transaction(async (transacao) => {
    const tipo = await transacao('tbl_tipo_sala')
        .where({ id: dados.id_tipo_sala })
        .first('id')

    if (!tipo) throw erro('DADOS_INVALIDOS', 'id_tipo_sala')

    if (dados.id_midia_icone !== undefined && dados.id_midia_icone !== null) {
        const midia = await armazenamentoService.buscarMidiaIcone(dados.id_midia_icone, idInstituicao, 'sala', transacao)
        if (!midia) validarRelacionamento('A imagem informada nao pertence a instituicao ou nao e um icone de sala valido.')
    }

    const id = obterId(await transacao('tbl_sala').insert({
        nome             : dados.nome.trim(),
        capacidade       : Number(dados.capacidade),
        descricao        : dados.descricao || null,
        id_tipo_sala     : Number(dados.id_tipo_sala),
        id_midia_icone   : dados.id_midia_icone || null,
        id_instituicao   : idInstituicao,
        ativa            : 1
    }))

    return Number(id)
})

// Função responsável por atualizar os dados cadastrais de uma sala existente
const atualizarSala = async (id, dados, idInstituicao) => conexao.transaction(async (transacao) => {
    const existente = await transacao('tbl_sala')
        .where({ id, id_instituicao: idInstituicao })
        .first('id')

    if (!existente) return false

    if (dados.id_midia_icone !== undefined && dados.id_midia_icone !== null) {
        const midia = await armazenamentoService.buscarMidiaIcone(dados.id_midia_icone, idInstituicao, 'sala', transacao)
        if (!midia) validarRelacionamento('A imagem informada nao pertence a instituicao ou nao e um icone de sala valido.')
    }

    const campos = {}
    for (const campo of ['nome', 'capacidade', 'descricao', 'id_tipo_sala', 'id_midia_icone', 'ativa']) {
        if (dados[campo] !== undefined) campos[campo] = dados[campo]
    }

    if (Object.keys(campos).length) {
        await transacao('tbl_sala').where({ id, id_instituicao: idInstituicao }).update(campos)
    }

    return true
})

// Função responsável por ativar ou desativar o status operacional de uma sala
const alterarStatusSala = async (id, idInstituicao, ativa) => {
    const existente = await conexao('tbl_sala')
        .where({ id, id_instituicao: idInstituicao })
        .first('id')

    if (!existente) return false

    await conexao('tbl_sala')
        .where({ id, id_instituicao: idInstituicao })
        .update({ ativa })

    return true
}

// ---| Gerenciamento de Matérias |---

// Função auxiliar responsável por anexar os cursos vinculados às matérias listadas
const anexarCursosMateria = async (registros, idInstituicao) => {
    if (!registros.length) return registros

    const ids = registros.map((item) => Number(item.id_materia))

    const cursos = await conexao('tbl_materia_curso as rel')
        .innerJoin('tbl_curso as curso', 'curso.id', 'rel.id_curso')
        .whereIn('rel.id_materia', ids)
        .where('curso.id_instituicao', idInstituicao)
        .select(
            'rel.id_materia',
            'curso.id as id_curso',
            'curso.nome as curso'
        )

    return registros.map((item) => ({
        ...item,
        cursos : cursos.filter(
            (curso) => Number(curso.id_materia) === Number(item.id_materia)
        )
    }))
}

// Função responsável por listar as matérias da instituição com filtros por status ou curso e paginação
const listarMaterias = async (idInstituicao, filtros, paginacao) => {
    const consulta = conexao('tbl_materia as materia')
        .innerJoin('tbl_curso as curso_base', 'curso_base.id', 'materia.id_curso')
        .where('curso_base.id_instituicao', idInstituicao)
        .select(
            'materia.id as id_materia',
            'materia.nome',
            'materia.sigla',
            'materia.descricao',
            'materia.ativa',
            'materia.id_midia_icone'
        )
        .modify((q) => {
            if (['ativas', 'ativos'].includes(filtros.status)) {
                q.where('materia.ativa', 1)
            }
            if (['inativas', 'inativos'].includes(filtros.status)) {
                q.where('materia.ativa', 0)
            }
            if (filtros.id_curso) {
                q.whereExists(function () {
                    this.select('rel.id')
                        .from('tbl_materia_curso as rel')
                        .whereRaw('rel.id_materia = materia.id')
                        .where('rel.id_curso', Number(filtros.id_curso))
                })
            }
        })

    const total = await consulta
        .clone()
        .clearSelect()
        .clearOrder()
        .countDistinct({ total: 'materia.id' })
        .first()

    const registros = await consulta
        .clone()
        .distinct()
        .orderBy('materia.nome', 'asc')
        .limit(paginacao.limit)
        .offset(paginacao.offset)

    return {
        registros : await armazenamentoService.anexarMidiasIcone(await anexarCursosMateria(registros, idInstituicao), idInstituicao, 'materia'),
        paginacao : montarMetadadosPaginacao(
            paginacao.page,
            paginacao.limit,
            total.total
        )
    }
}

// Função responsável por consultar os detalhes de uma matéria específica da instituição
const obterMateria = async (id, idInstituicao) => {
    const consulta = await conexao('tbl_materia as materia')
        .innerJoin('tbl_curso as curso', 'curso.id', 'materia.id_curso')
        .where({
            'materia.id'           : id,
            'curso.id_instituicao' : idInstituicao
        })
        .first(
            'materia.id as id_materia',
            'materia.nome',
            'materia.sigla',
            'materia.descricao',
            'materia.ativa',
            'materia.id_midia_icone'
        )

    if (!consulta) return null

    const [resultado] = await anexarCursosMateria([consulta], idInstituicao)
    const [comMidia] = await armazenamentoService.anexarMidiasIcone([resultado], idInstituicao, 'materia')
    return comMidia
}

// Função responsável por cadastrar uma matéria e registrar seus relacionamentos com os cursos da instituição
const criarMateria = async (dados, idInstituicao) => conexao.transaction(async (transacao) => {
    if (!await buscarIdsCursos(transacao, idInstituicao, dados.ids_cursos)) {
        validarRelacionamento('Um ou mais cursos nao pertencem a instituicao.')
    }
    if (dados.id_midia_icone !== undefined && dados.id_midia_icone !== null) {
        const midia = await armazenamentoService.buscarMidiaIcone(dados.id_midia_icone, idInstituicao, 'materia', transacao)
        if (!midia) validarRelacionamento('A imagem informada nao pertence a instituicao ou nao e um icone de materia valido.')
    }

    const id = obterId(await transacao('tbl_materia').insert({
        nome           : dados.nome.trim(),
        sigla          : dados.sigla.trim(),
        descricao      : dados.descricao || null,
        ativa          : dados.ativa === undefined ? 1 : Number(Boolean(dados.ativa)),
        id_instituicao : idInstituicao,
        id_curso       : Number(dados.ids_cursos[0]),
        id_midia_icone : dados.id_midia_icone || null
    }))

    await transacao('tbl_materia_curso').insert(
        dados.ids_cursos.map((idCurso) => ({
            id_materia : id,
            id_curso   : Number(idCurso)
        }))
    )

    return Number(id)
})

// Função responsável por atualizar os dados e os cursos vinculados de uma matéria existente
const atualizarMateria = async (id, dados, idInstituicao) => conexao.transaction(async (transacao) => {
    const existente = await transacao('tbl_materia as materia')
        .innerJoin('tbl_curso as curso', 'curso.id', 'materia.id_curso')
        .where({
            'materia.id'           : id,
            'curso.id_instituicao' : idInstituicao
        })
        .first('materia.id')

    if (!existente) return false

    if (dados.id_midia_icone !== undefined && dados.id_midia_icone !== null) {
        const midia = await armazenamentoService.buscarMidiaIcone(dados.id_midia_icone, idInstituicao, 'materia', transacao)
        if (!midia) validarRelacionamento('A imagem informada nao pertence a instituicao ou nao e um icone de materia valido.')
    }

    const campos = {}

    for (const campo of ['nome', 'sigla', 'descricao', 'ativa', 'id_midia_icone']) {
        if (dados[campo] !== undefined) {
            campos[campo] = dados[campo]
        }
    }

    if (dados.ativa !== undefined) {
        campos.ativa = Number(Boolean(dados.ativa))
    }

    if (dados.ids_cursos !== undefined) {
        if (!await buscarIdsCursos(transacao, idInstituicao, dados.ids_cursos)) {
            validarRelacionamento('Um ou mais cursos nao pertencem a instituicao.')
        }

        campos.id_curso = Number(dados.ids_cursos[0])

        await transacao('tbl_materia_curso')
            .where({ id_materia: id })
            .del()

        await transacao('tbl_materia_curso').insert(
            dados.ids_cursos.map((idCurso) => ({
                id_materia : id,
                id_curso   : Number(idCurso)
            }))
        )
    }

    if (Object.keys(campos).length) {
        await transacao('tbl_materia')
            .where({ id })
            .update(campos)
    }

    return true
})

// ---| Gerenciamento de Turmas, Grade Horária e Códigos de Acesso |---

// Função auxiliar responsável por gerar um código alfanumérico aleatório de 6 caracteres sem ambiguidade visual
const gerarCodigoAcesso = () => {
    const caracteres = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789'
    let codigo       = ''

    for (let i = 0; i < 6; i++) {
        codigo += caracteres[crypto.randomInt(0, caracteres.length)]
    }

    return codigo
}

// Função auxiliar responsável por calcular o hash HMAC-SHA256 do código de acesso para armazenamento seguro
const gerarHashCodigoAcesso = (codigo) => {
    const segredo = String(process.env.CODIGO_ACESSO_TURMA_SECRET || '').trim()

    if (segredo.length < 32) {
        throw erro(
            'CONFIGURACAO_AUSENTE',
            'CODIGO_ACESSO_TURMA_SECRET ausente ou invalido.'
        )
    }

    return crypto
        .createHmac('sha256', segredo)
        .update(String(codigo).trim().toUpperCase())
        .digest('hex')
}

// Função auxiliar responsável por gerar, persistir o hash e retornar o código de acesso temporário da turma
const criarCodigoAcesso = async (transacao, idTurma, idInstituicao, idUsuario) => {
    const agora    = new Date()
    const expiraEm = new Date(agora.getTime() + 15 * 60 * 1000)

    for (let tentativa = 0; tentativa < 10; tentativa++) {
        const codigo     = gerarCodigoAcesso()
        const codigoHash = gerarHashCodigoAcesso(codigo)

        try {
            await transacao('tbl_turma_codigo_acesso').insert({
                id_turma       : idTurma,
                id_instituicao : idInstituicao,
                codigo_hash    : codigoHash,
                criado_em      : agora,
                expira_em      : expiraEm,
                utilizado_em   : null,
                total_usos     : 0,
                max_usos       : null,
                ativo          : 1,
                criado_por     : idUsuario || null
            })

            return {
                codigo    : codigo,
                criado_em : agora,
                expira_em : expiraEm
            }
        } catch (error) {
            if (!(error.code === 'ER_DUP_ENTRY' || error.errno === 1062)) {
                throw error
            }
        }
    }

    throw erro(
        'CODIGO_TURMA_NAO_GERADO',
        'Nao foi possivel gerar um codigo exclusivo para a turma.'
    )
}

// Função auxiliar responsável por validar se matérias, salas e dias da grade horária pertencem à instituição e estão ativos
const validarGradeTurma = async (transacao, idInstituicao, idCurso, materias) => {
    for (const item of materias || []) {
        const materia = await transacao('tbl_materia_curso as rel')
            .innerJoin('tbl_materia as materia', 'materia.id', 'rel.id_materia')
            .where({
                'rel.id_materia' : item.id_materia,
                'rel.id_curso'   : idCurso,
                'materia.ativa'  : 1
            })
            .first('materia.id')

        const sala = await transacao('tbl_sala')
            .where({
                id             : item.id_sala,
                id_instituicao : idInstituicao,
                ativa          : 1
            })
            .first('id')

        if (!materia || !sala) return false

        const dias = [...new Set(item.ids_dias || [])]

        if (!dias.length) return false

        const totalDias = await transacao('tbl_dia_semana')
            .whereIn('id', dias)
            .count({ total: '*' })
            .first()

        if (Number(totalDias.total) !== dias.length) return false
    }

    return true
}

// Função auxiliar responsável por gravar os horários de matérias e dias da semana de uma turma
const salvarGradeTurma = async (transacao, idTurma, materias) => {
    const anteriores=await transacao('tbl_materia_turma').where({id_turma:idTurma,ativo:1}).forUpdate()
    const diasAnteriores=anteriores.length?await transacao('tbl_dia_materia').whereIn('id_materia_turma',anteriores.map(x=>x.id)):[]
    const chave=(x,dias)=>[Number(x.id_materia),Number(x.id_sala),String(x.horario_inicio).slice(0,5),String(x.horario_fim).slice(0,5),[...new Set(dias.map(Number))].sort((a,b)=>a-b).join(',')].join('|')
    const usados=new Set()
    for(const item of materias||[]){
        const dias=[...new Set((item.ids_dias||[]).map(Number))]
        const igual=anteriores.find(x=>!usados.has(x.id)&&chave(x,diasAnteriores.filter(d=>d.id_materia_turma===x.id).map(d=>d.id_dia_semana))===chave(item,dias))
        if(igual){usados.add(igual.id);continue}
        const idMateriaTurma=obterId(await transacao('tbl_materia_turma').insert({id_materia:Number(item.id_materia),id_turma:idTurma,horario_inicio:item.horario_inicio,horario_fim:item.horario_fim,id_sala:Number(item.id_sala)}))
        if(dias.length)await transacao('tbl_dia_materia').insert(dias.map(id_dia_semana=>({id_dia_semana,id_materia_turma:Number(idMateriaTurma)})))
    }
    const removidos=anteriores.filter(x=>!usados.has(x.id)).map(x=>x.id)
    if(removidos.length)await transacao('tbl_materia_turma').whereIn('id',removidos).update({ativo:0})
}

// Função responsável por cadastrar uma nova turma, seus intervalos, grade horária e código de acesso inicial
const criarTurma = async (dados, idInstituicao, idUsuario) => conexao.transaction(async (transacao) => {
    const curso = await transacao('tbl_curso')
        .where({
            id             : dados.id_curso,
            id_instituicao : idInstituicao
        })
        .first('id')

    if (!curso) {
        validarRelacionamento('O curso informado nao pertence a instituicao.')
    }
    if (dados.id_midia_icone !== undefined && dados.id_midia_icone !== null) {
        const midia = await armazenamentoService.buscarMidiaIcone(dados.id_midia_icone, idInstituicao, 'turma', transacao)
        if (!midia) validarRelacionamento('A imagem informada nao pertence a instituicao ou nao e um icone de turma valido.')
    }

    const turno = await transacao('tbl_turno')
        .where({ id: dados.id_turno })
        .first('id')

    if (!turno) {
        validarRelacionamento('O turno informado nao existe.')
    }

    if (!await validarGradeTurma(transacao, idInstituicao, dados.id_curso, dados.materias || [])) {
        validarRelacionamento('Materia, sala ou dia da semana nao pertence a instituicao ou esta invalido.')
    }

    const id = obterId(await transacao('tbl_turma').insert({
        nome                 : dados.nome.trim(),
        descricao            : dados.descricao || null,
        ativa                : dados.ativa === undefined ? 1 : Number(Boolean(dados.ativa)),
        horario_inicio_aulas : dados.horario_inicio_aulas,
        horario_fim_aulas    : dados.horario_fim_aulas,
        id_turno             : Number(dados.id_turno),
        id_curso             : Number(dados.id_curso),
        id_midia_icone       : dados.id_midia_icone || null
    }))

    for (const [ordem, intervalo] of (dados.intervalos || []).entries()) {
        await transacao('tbl_turma_intervalo').insert({
            id_turma       : id,
            ordem          : ordem + 1,
            id_intervalo   : null,
            horario_inicio : intervalo.horario_inicio,
            horario_fim    : intervalo.horario_fim
        })
    }

    await salvarGradeTurma(transacao, id, dados.materias || [])

    const codigo = Number(dados.ativa === undefined ? 1 : Boolean(dados.ativa))
        ? await criarCodigoAcesso(transacao, id, idInstituicao, idUsuario)
        : null

    return {
        id               : Number(id),
        codigo_acesso    : codigo ? codigo.codigo    : null,
        expira_em        : codigo ? codigo.expira_em : null,
        validade_minutos : codigo ? 15               : null,
        utilizacao       : 'MULTIPLOS_ESTUDANTES',
        limite_usos      : null
    }
})

// Função auxiliar responsável por anexar intervalos, grade de matérias/dias e metadados do código ativo às turmas
const anexarDadosTurmas = async (registros, idInstituicao) => {
    if (!registros.length) return registros

    const ids = registros.map((item) => Number(item.id_turma))

    const intervalos = await conexao('tbl_turma_intervalo as rel')
        .leftJoin('tbl_intervalo as intervalo', 'intervalo.id', 'rel.id_intervalo')
        .whereIn('rel.id_turma', ids)
        .select(
            'rel.id',
            'rel.id_turma',
            conexao.raw('COALESCE(rel.horario_inicio, intervalo.horario_inicio) AS horario_inicio'),
            conexao.raw('COALESCE(rel.horario_fim, intervalo.horario_fim) AS horario_fim')
        )

    const horarios = await conexao('tbl_materia_turma as mt')
        .innerJoin('tbl_materia as materia', 'materia.id', 'mt.id_materia')
        .innerJoin('tbl_sala as sala',       'sala.id',    'mt.id_sala')
        .whereIn('mt.id_turma', ids)
        .where('mt.ativo',1)
        .select(
            'mt.id as id_materia_turma',
            'mt.id_turma',
            'mt.id_materia',
            'materia.nome as materia',
            'mt.horario_inicio',
            'mt.horario_fim',
            'mt.id_sala',
            'sala.nome as sala'
        )

    const horarioIds = horarios.map((item) => Number(item.id_materia_turma))

    const dias = horarioIds.length
        ? await conexao('tbl_dia_materia as dm')
            .innerJoin('tbl_dia_semana as dia', 'dia.id', 'dm.id_dia_semana')
            .whereIn('dm.id_materia_turma', horarioIds)
            .select(
                'dm.id_materia_turma',
                'dia.id as id_dia_semana',
                'dia.nome as dia'
            )
        : []

    const codigos = await conexao('tbl_turma_codigo_acesso')
        .whereIn('id_turma', ids)
        .where('ativo', 1)
        .whereNull('revogado_em')
        .where('expira_em', '>', new Date())
        .orderBy('criado_em', 'desc')
        .select(
            'id',
            'id_turma',
            'criado_em',
            'expira_em',
            'total_usos',
            'max_usos'
        )

    return registros.map((item) => ({
        ...item,
        intervalos    : intervalos.filter(
            (intervalo) => Number(intervalo.id_turma) === Number(item.id_turma)
        ),
        materias      : horarios
            .filter((horario) => Number(horario.id_turma) === Number(item.id_turma))
            .map((horario) => ({
                ...horario,
                dias : dias.filter(
                    (dia) => Number(dia.id_materia_turma) === Number(horario.id_materia_turma)
                )
            })),
        codigo_acesso : (() => {
            const codigo = codigos.find(
                (itemCodigo) => Number(itemCodigo.id_turma) === Number(item.id_turma)
            )

            return codigo
                ? {
                    id                               : Number(codigo.id),
                    criado_em                        : codigo.criado_em,
                    expira_em                        : codigo.expira_em,
                    total_usos                       : Number(codigo.total_usos || 0),
                    max_usos                         : codigo.max_usos === null ? null : Number(codigo.max_usos),
                    utilizacao_multiplos_estudantes  : true,
                    limite_usos                      : null
                }
                : null
        })()
    }))
}

// Função responsável por listar as turmas da instituição com filtro de status, paginação e grade horária
const listarTurmas = async (idInstituicao, filtros, paginacao) => {
    const consulta = conexao('tbl_turma as turma')
        .innerJoin('tbl_curso as curso', 'curso.id', 'turma.id_curso')
        .where('curso.id_instituicao', idInstituicao)
        .select(
            'turma.id as id_turma',
            'turma.nome',
            'turma.descricao',
            'turma.ativa',
            'turma.horario_inicio_aulas',
            'turma.horario_fim_aulas',
            'turma.id_turno',
            'turma.id_curso',
            'turma.id_midia_icone',
            'curso.nome as curso'
        )
        .modify((q) => {
            if (['ativas', 'ativos'].includes(filtros.status)) {
                q.where('turma.ativa', 1)
            }
            if (['inativas', 'inativos'].includes(filtros.status)) {
                q.where('turma.ativa', 0)
            }
        })

    const total = await consulta
        .clone()
        .clearSelect()
        .clearOrder()
        .countDistinct({ total: 'turma.id' })
        .first()

    const registros = await consulta
        .clone()
        .orderBy('turma.nome', 'asc')
        .limit(paginacao.limit)
        .offset(paginacao.offset)

    return {
        registros : await armazenamentoService.anexarMidiasIcone(await anexarDadosTurmas(registros, idInstituicao), idInstituicao, 'turma'),
        paginacao : montarMetadadosPaginacao(
            paginacao.page,
            paginacao.limit,
            total.total
        )
    }
}

// Função responsável por consultar os detalhes completos de uma turma específica da instituição
const obterTurma = async (id, idInstituicao) => {
    const item = await conexao('tbl_turma as turma')
        .innerJoin('tbl_curso as curso', 'curso.id', 'turma.id_curso')
        .where({
            'turma.id'             : id,
            'curso.id_instituicao' : idInstituicao
        })
        .first(
            'turma.id as id_turma',
            'turma.nome',
            'turma.descricao',
            'turma.ativa',
            'turma.horario_inicio_aulas',
            'turma.horario_fim_aulas',
            'turma.id_turno',
            'turma.id_curso',
            'turma.id_midia_icone',
            'curso.nome as curso'
        )

    if (!item) return null

    const [resultado] = await anexarDadosTurmas([item], idInstituicao)
    const [comMidia] = await armazenamentoService.anexarMidiasIcone([resultado], idInstituicao, 'turma')
    return comMidia
}

// Função responsável por atualizar dados, turno das matrículas, intervalos e grade horária de uma turma
const atualizarTurma = async (id, dados, idInstituicao) => conexao.transaction(async (transacao) => {
    const existente = await transacao('tbl_turma as turma')
        .innerJoin('tbl_curso as curso', 'curso.id', 'turma.id_curso')
        .where({
            'turma.id'             : id,
            'curso.id_instituicao' : idInstituicao
        })
        .first(
            'turma.id',
            'turma.id_curso',
            'turma.id_turno',
            'turma.id_midia_icone'
        )

    if (!existente) return false

    if (dados.id_midia_icone !== undefined && dados.id_midia_icone !== null) {
        const midia = await armazenamentoService.buscarMidiaIcone(dados.id_midia_icone, idInstituicao, 'turma', transacao)
        if (!midia) validarRelacionamento('A imagem informada nao pertence a instituicao ou nao e um icone de turma valido.')
    }

    const idCurso = dados.id_curso === undefined
        ? Number(existente.id_curso)
        : Number(dados.id_curso)

    if (
        dados.id_curso !== undefined &&
        !await transacao('tbl_curso')
            .where({ id: idCurso, id_instituicao: idInstituicao })
            .first('id')
    ) {
        validarRelacionamento('O curso informado nao pertence a instituicao.')
    }

    if (
        dados.id_turno !== undefined &&
        !await transacao('tbl_turno').where({ id: dados.id_turno }).first('id')
    ) {
        validarRelacionamento('O turno informado nao existe.')
    }

    if (
        dados.materias !== undefined &&
        !await validarGradeTurma(transacao, idInstituicao, idCurso, dados.materias)
    ) {
        validarRelacionamento('Materia, sala ou dia da semana nao pertence a instituicao ou esta invalido.')
    }

    const campos = {}

    for (const campo of [
        'nome',
        'descricao',
        'ativa',
        'horario_inicio_aulas',
        'horario_fim_aulas',
        'id_midia_icone'
    ]) {
        if (dados[campo] !== undefined) {
            campos[campo] = dados[campo]
        }
    }

    if (dados.id_curso !== undefined) {
        campos.id_curso = idCurso
    }

    if (dados.id_turno !== undefined) {
        campos.id_turno = Number(dados.id_turno)
    }

    if (Object.keys(campos).length) {
        await transacao('tbl_turma')
            .where({ id })
            .update(campos)
    }

    if (
        dados.id_turno !== undefined &&
        Number(dados.id_turno) !== Number(existente.id_turno)
    ) {
        await transacao('tbl_matricula')
            .where({ id_turma: id, ativa: 1 })
            .update({ id_turno: Number(dados.id_turno) })
    }

    if (dados.ativa !== undefined && !Number(Boolean(dados.ativa))) {
        await transacao('tbl_turma_codigo_acesso')
            .where({ id_turma: id, ativo: 1 })
            .update({ ativo: 0 })
    }

    if (dados.intervalos !== undefined) {
        await transacao('tbl_turma_intervalo')
            .where({ id_turma: id })
            .del()

        for (const [ordem, intervalo] of dados.intervalos.entries()) {
            await transacao('tbl_turma_intervalo').insert({
                id_turma       : id,
                ordem          : ordem + 1,
                id_intervalo   : null,
                horario_inicio : intervalo.horario_inicio,
                horario_fim    : intervalo.horario_fim
            })
        }
    }

    if (dados.materias !== undefined) {
        await salvarGradeTurma(transacao, id, dados.materias)
    }

    return true
})

// Função responsável por revogar códigos ativos anteriores e gerar um novo código de acesso para a turma
const renovarCodigoTurma = async (id, idInstituicao, idUsuario) => conexao.transaction(async (transacao) => {
    const turma = await transacao('tbl_turma as turma')
        .innerJoin('tbl_curso as curso', 'curso.id', 'turma.id_curso')
        .where({
            'turma.id'             : id,
            'curso.id_instituicao' : idInstituicao,
            'turma.ativa'          : 1,
            'curso.ativo'          : 1
        })
        .first(
            'turma.id',
            'turma.id_turno'
        )

    if (!turma) return null

    if (!turma.id_turno) {
        throw erro(
            'TURNO_NAO_CONFIGURADO',
            'Defina o turno da turma antes de gerar um codigo de acesso.'
        )
    }

    await transacao('tbl_turma_codigo_acesso')
        .where({ id_turma: id, ativo: 1 })
        .update({ ativo: 0 })

    return criarCodigoAcesso(transacao, id, idInstituicao, idUsuario)
})

// Função responsável por cancelar um evento sem apagar seu histórico e acionar os gatilhos de reembolso do V4
const cancelarEvento = async (id, idInstituicao) => conexao.transaction(async (transacao) => {
    const evento = await transacao('tbl_evento')
        .where({ id, id_instituicao: idInstituicao })
        .first('id', 'status')

    if (!evento) return null
    if (evento.status === 'cancelado') return { id_evento: Number(id), ja_cancelado: true }

    await transacao('tbl_evento')
        .where({ id, id_instituicao: idInstituicao })
        .update({ status: 'cancelado' })

    // O gatilho V4 enfileira todos os pagamentos aprovados. As participações
    // também são marcadas como canceladas, sem apagar o histórico acadêmico.
    await transacao('tbl_evento_participacao')
        .where({ id_evento: id })
        .whereIn('status', ['inscrito', 'confirmado'])
        .update({ status: 'cancelado', atualizado_em: transacao.fn.now() })

    const pagamentos = await transacao('tbl_evento_pagamento')
        .where({ id_evento: id })
        .whereIn('status', ['reembolso_pendente', 'reembolso_falhou', 'reembolsado'])
        .count({ total: '*' })
        .first()
    const fila = await transacao('tbl_evento_pagamento_outbox as fila')
        .innerJoin('tbl_evento_pagamento as pagamento', 'pagamento.id', 'fila.id_evento_pagamento')
        .where('pagamento.id_evento', id)
        .whereIn('fila.status', ['pendente', 'processando', 'aguardando', 'falha'])
        .count({ total: '*' })
        .first()

    return {
        id_evento: Number(id),
        ja_cancelado: false,
        pagamentos_com_reembolso: Number(pagamentos.total || 0),
        reembolsos_enfileirados: Number(fila.total || 0)
    }
})

// ---| Exclusão e Desativação de Recursos Institucionais |---

// Função responsável por inativar recursos acadêmicos (salas, matérias, turmas) ou excluir registros e vínculos (eventos, comunicados)
const excluir = async (recurso, id, idInstituicao) => {
    if (recurso === 'salas') {
        const existente = await conexao('tbl_sala')
            .where({ id, id_instituicao: idInstituicao })
            .first('id')

        if (!existente) return false

        await alterarStatusSala(id, idInstituicao, 0)

        return true
    }

    if (recurso === 'materias') {
        const existente = await conexao('tbl_materia')
            .where({ id, id_instituicao: idInstituicao })
            .first('id')

        if (!existente) return false

        await conexao('tbl_materia')
            .where({ id, id_instituicao: idInstituicao })
            .update({ ativa: 0 })

        return true
    }

    if (recurso === 'turmas') {
        const existente = await conexao('tbl_turma as turma')
            .innerJoin('tbl_curso as curso', 'curso.id', 'turma.id_curso')
            .where({
                'turma.id'             : id,
                'curso.id_instituicao' : idInstituicao
            })
            .first('turma.id')

        if (!existente) return false

        await conexao('tbl_turma')
            .where({ id })
            .update({ ativa: 0 })

        await conexao('tbl_turma_codigo_acesso')
            .where({ id_turma: id, ativo: 1 })
            .update({ ativo: 0 })

        return true
    }

    const tabela = {
        eventos     : 'tbl_evento',
        comunicados : 'tbl_comunicado'
    }[recurso]

    if (!tabela) return false

    return conexao.transaction(async (transacao) => {
        const existe = await transacao(tabela)
            .where({ id, id_instituicao: idInstituicao })
            .first('id')

        if (!existe) return false

        if (recurso === 'eventos') {
            const possuiPagamentos = await transacao('tbl_evento_pagamento')
                .where({ id_evento: id })
                .first('id')
            if (possuiPagamentos) throw erro('EVENTO_COM_HISTORICO_FINANCEIRO', 'Eventos com historico financeiro devem ser cancelados, nao excluidos.')

            await transacao('tbl_evento_turma')
                .where({ id_evento: id })
                .del()

            await transacao('tbl_tag_evento')
                .where({ id_evento: id })
                .del()
        }

        if (recurso === 'comunicados') {
            await transacao('tbl_comunicado_sala')
                .where({ id_comunicado: id })
                .del()

            await transacao('tbl_comunicado_tag')
                .where({ id_comunicado: id })
                .del()
        }

        await transacao(tabela)
            .where({ id })
            .del()

        return true
    })
}

// ---| Export das Constantes e Funções |---
module.exports = {
    TIPOS_COMUNICADO,
    RECORRENCIAS,
    DIAS,
    listarEventos,
    obterEvento,
    criarEvento,
    atualizarEvento,
    cancelarEvento,

    listarComunicados,
    obterComunicado,
    criarComunicado,
    atualizarComunicado,
    
    listarSalas,
    obterSala,
    criarSala,
    atualizarSala,
    alterarStatusSala,
    
    listarMaterias,
    obterMateria,
    criarMateria,
    atualizarMateria,
    
    listarTurmas,
    obterTurma,
    criarTurma,
    atualizarTurma,
    renovarCodigoTurma,
    
    excluir
}