/*****************************************************************************
 * Objective  : Arquivo DAO responsável por consultar, validar e gerenciar as alocações de matéria, turma, sala, horários e dias da semana na grade horária institucional do Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import da Conexão e Módulos Auxiliares |---
const conexao                      = require('../../database_config/knexConfig')
const { montarMetadadosPaginacao } = require('../../../utils/paginacao')
const { horariosEmOrdem }          = require('../../../utils/validacao')

// ---| Funções de Consulta da Grade Horária |---

// Função responsável por listar as alocações da grade horária da instituição com filtros por turma/curso, paginação e dias vinculados
const listar = async (idInstituicao, filtros = {}, paginacao = { page: 1, limit: 50, offset: 0 }) => {
    const consulta = conexao('vw_grade_horaria_turmas')
        .where({ id_instituicao: idInstituicao })
        .modify((consulta) => {
            if (filtros.id_turma) consulta.andWhere({ id_turma: Number(filtros.id_turma) })
            if (filtros.id_curso) consulta.andWhere({ id_curso: Number(filtros.id_curso) })
        })

    const total = await consulta
        .clone()
        .clearSelect()
        .clearOrder()
        .count({ total: '*' })
        .first()

    const itens = await consulta
        .clone()
        .orderBy('id_turma', 'asc')
        .orderBy('horario_inicio', 'asc')
        .limit(paginacao.limit)
        .offset(paginacao.offset)

    if (!itens.length) {
        return {
            registros : [],
            paginacao : montarMetadadosPaginacao(paginacao.page, paginacao.limit, total.total)
        }
    }

    const ids = itens.map((item) => Number(item.id_materia_turma))

    const dias = await conexao('vw_dias_grade_horaria_turmas')
        .where({ id_instituicao: idInstituicao })
        .whereIn('id_materia_turma', ids)

    const registros = itens.map((item) => ({
        ...item,
        dias : dias.filter((dia) => Number(dia.id_materia_turma) === Number(item.id_materia_turma))
    }))

    return {
        registros : registros,
        paginacao : montarMetadadosPaginacao(paginacao.page, paginacao.limit, total.total)
    }
}

// Função responsável por consultar os detalhes e os dias da semana de uma alocação específica da grade horária
const obter = async (idMateriaTurma, idInstituicao) => {
    const item = await conexao('vw_grade_horaria_turmas')
        .where({
            id_materia_turma : idMateriaTurma,
            id_instituicao   : idInstituicao
        })
        .first()

    if (!item) return null

    item.dias = await conexao('vw_dias_grade_horaria_turmas')
        .where({
            id_materia_turma : idMateriaTurma,
            id_instituicao   : idInstituicao
        })

    return item
}

// ---| Funções Auxiliares de Validação de Relacionamentos |---

// Função auxiliar responsável por validar horários, pertencimento à instituição e existência de turma, matéria, sala e dias
const validarRelacionamentos = async (dados, idInstituicao, transacao) => {
    if (dados.horario_inicio && dados.horario_fim && !horariosEmOrdem(dados.horario_inicio, dados.horario_fim)) {
        const error = new Error('O horario de inicio deve ser anterior ao horario de fim.')
        error.code  = 'DADOS_INVALIDOS'
        throw error
    }

    const turma = await transacao('vw_turmas_instituicao')
        .where({
            id_turma       : dados.id_turma,
            id_instituicao : idInstituicao
        })
        .first('id_turma', 'id_curso')

    if (!turma) return false

    const materia = await transacao('tbl_materia_curso as rel')
        .innerJoin('tbl_materia as materia', 'materia.id', 'rel.id_materia')
        .innerJoin('tbl_curso as curso',     'curso.id',   'rel.id_curso')
        .where({
            'rel.id_materia'       : dados.id_materia,
            'rel.id_curso'         : turma.id_curso,
            'curso.id_instituicao' : idInstituicao,
            'materia.ativa'        : 1
        })
        .first('materia.id')

    const sala = await transacao('tbl_sala')
        .where({
            id             : dados.id_sala,
            id_instituicao : idInstituicao,
            ativa          : 1
        })
        .first('id')

    if (!materia || !sala) return false
    if (!Array.isArray(dados.ids_dias) || !dados.ids_dias.length) return false

    const totalDias = await transacao('tbl_dia_semana')
        .whereIn('id', dados.ids_dias)
        .count({ total: '*' })
        .first()

    return Number(totalDias.total) === dados.ids_dias.length
}

// ---| Funções de Persistência, Atualização e Exclusão |---

// Função responsável por cadastrar uma nova alocação de matéria/turma/sala e vincular seus dias da semana
const criar = async (dados, idInstituicao) => conexao.transaction(async (transacao) => {
    if (!await validarRelacionamentos(dados, idInstituicao, transacao)) {
        const error = new Error('Materia, turma, sala ou dia nao pertence a instituicao')
        error.code  = 'RELACIONAMENTO_NAO_AUTORIZADO'
        throw error
    }

    const [id] = await transacao('tbl_materia_turma').insert({
        id_materia     : Number(dados.id_materia),
        id_turma       : Number(dados.id_turma),
        horario_inicio : dados.horario_inicio,
        horario_fim    : dados.horario_fim,
        id_sala        : Number(dados.id_sala)
    })

    await transacao('tbl_dia_materia').insert(
        dados.ids_dias.map((idDia) => ({
            id_dia_semana    : Number(idDia),
            id_materia_turma : id
        }))
    )

    return id
})

// Função responsável por atualizar uma alocação existente na grade horária e sincronizar seus dias da semana
const atualizar = async (idMateriaTurma, dados, idInstituicao) => conexao.transaction(async (transacao) => {
    const existente = await transacao('vw_grade_horaria_turmas')
        .where({
            id_materia_turma : idMateriaTurma,
            id_instituicao   : idInstituicao
        })
        .first()

    if (!existente) return false

    const completo = {
        id_materia     : dados.id_materia     ?? existente.id_materia,
        id_turma       : dados.id_turma       ?? existente.id_turma,
        id_sala        : dados.id_sala        ?? existente.id_sala,
        horario_inicio : dados.horario_inicio ?? existente.horario_inicio,
        horario_fim    : dados.horario_fim    ?? existente.horario_fim,
        ids_dias       : dados.ids_dias       ?? (
            await transacao('vw_dias_grade_horaria_turmas')
                .where({
                    id_materia_turma : idMateriaTurma,
                    id_instituicao   : idInstituicao
                })
                .pluck('id_dia_semana')
        )
    }

    if (!await validarRelacionamentos(completo, idInstituicao, transacao)) {
        const error = new Error('Relacionamento fora da instituicao')
        error.code  = 'RELACIONAMENTO_NAO_AUTORIZADO'
        throw error
    }

    const campos = {}
    for (const campo of ['id_materia', 'id_turma', 'id_sala', 'horario_inicio', 'horario_fim']) {
        if (dados[campo] !== undefined) campos[campo] = dados[campo]
    }

    if (Object.keys(campos).length) {
        await transacao('tbl_materia_turma')
            .where({ id: idMateriaTurma })
            .update(campos)
    }

    if (dados.ids_dias !== undefined) {
        await transacao('tbl_dia_materia')
            .where({ id_materia_turma: idMateriaTurma })
            .del()

        await transacao('tbl_dia_materia').insert(
            dados.ids_dias.map((idDia) => ({
                id_dia_semana    : Number(idDia),
                id_materia_turma : Number(idMateriaTurma)
            }))
        )
    }

    return true
})

// Função responsável por excluir uma alocação da grade horária e seus respectivos vínculos de dias da semana
const excluir = async (idMateriaTurma, idInstituicao) => conexao.transaction(async (transacao) => {
    const item = await transacao('vw_grade_horaria_turmas')
        .where({
            id_materia_turma : idMateriaTurma,
            id_instituicao   : idInstituicao
        })
        .first('id_materia_turma')

    if (!item) return false

    await transacao('tbl_dia_materia')
        .where({ id_materia_turma: idMateriaTurma })
        .del()

    await transacao('tbl_materia_turma')
        .where({ id: idMateriaTurma })
        .del()

    return true
})

// ---| Export das Funções |---
module.exports = {
    listar,
    obter,
    criar,
    atualizar,
    excluir
}