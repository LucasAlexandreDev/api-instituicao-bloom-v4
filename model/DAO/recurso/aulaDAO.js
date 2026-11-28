/*****************************************************************************
 * Objective  : Arquivo DAO responsável por consultar, cadastrar, atualizar e excluir (de forma física ou lógica) as ocorrências de aulas da instituição no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import da Conexão e Módulos Auxiliares |---
const conexao                      = require('../../database_config/knexConfig')
const { montarMetadadosPaginacao } = require('../../../utils/paginacao')
const { horariosEmOrdem }          = require('../../../utils/validacao')

// ---| Constantes e Tabelas de Referência |---
const STATUS_AULA = ['prevista', 'realizada', 'cancelada', 'reposta']

// ---| Funções Auxiliares de Consulta e Validação |---

// Função auxiliar responsável por montar a query base de ocorrências de aulas vinculadas à instituição
const montarConsulta = (idInstituicao, transacao = conexao) => {
    return transacao('tbl_aula_ocorrencia as ocorrencia')
        .innerJoin('tbl_materia_turma as materia_turma', 'materia_turma.id', 'ocorrencia.id_materia_turma')
        .innerJoin('tbl_materia as materia',             'materia.id',       'materia_turma.id_materia')
        .innerJoin('tbl_turma as turma',                 'turma.id',         'materia_turma.id_turma')
        .innerJoin('tbl_curso as curso', function () {
            this.on('curso.id', '=', 'turma.id_curso')
                .andOn('curso.id_instituicao', '=', 'materia.id_instituicao')
        })
        .leftJoin('tbl_sala as sala_ocorrencia', 'sala_ocorrencia.id', 'ocorrencia.id_sala')
        .leftJoin('tbl_sala as sala_grade',      'sala_grade.id',      'materia_turma.id_sala')
        .where('curso.id_instituicao', idInstituicao)
        .select(
            'ocorrencia.id',
            'ocorrencia.id as id_aula_ocorrencia',
            'ocorrencia.id_materia_turma',
            'materia_turma.id_materia',
            'materia_turma.id_turma',
            'curso.id as id_curso',
            'curso.id_instituicao',
            'ocorrencia.data_aula',
            'ocorrencia.horario_inicio',
            'ocorrencia.horario_fim',
            conexao.raw('COALESCE(ocorrencia.id_sala, materia_turma.id_sala) as id_sala'),
            conexao.raw('COALESCE(sala_ocorrencia.nome, sala_grade.nome) as sala'),
            'ocorrencia.status',
            'ocorrencia.criada_em',
            'ocorrencia.atualizada_em',
            'materia.nome as disciplina',
            'materia.sigla',
            'turma.nome as turma',
            'curso.nome as curso'
        )
}

// Função auxiliar responsável por buscar o vínculo ativo de matéria/turma na grade horária da instituição
const buscarGradeDaInstituicao = async (idMateriaTurma, idInstituicao, transacao) => {
    return transacao('tbl_materia_turma as materia_turma')
        .innerJoin('tbl_materia as materia', 'materia.id', 'materia_turma.id_materia')
        .innerJoin('tbl_turma as turma',     'turma.id',   'materia_turma.id_turma')
        .innerJoin('tbl_curso as curso', function () {
            this.on('curso.id', '=', 'turma.id_curso')
                .andOn('curso.id_instituicao', '=', 'materia.id_instituicao')
        })
        .where({
            'materia_turma.id'     : idMateriaTurma,
            'materia_turma.ativo'  : 1,
            'materia.ativa'        : 1,
            'turma.ativa'          : 1,
            'curso.id_instituicao' : idInstituicao
        })
        .first(
            'materia_turma.id as id_materia_turma',
            'materia_turma.id_materia',
            'materia_turma.id_turma',
            'materia_turma.id_sala',
            'materia_turma.horario_inicio',
            'materia_turma.horario_fim'
        )
}

// Função auxiliar responsável por verificar se a sala informada está ativa e pertence à instituição
const validarSala = async (idSala, idInstituicao, transacao) => {
    return transacao('tbl_sala')
        .where({
            id             : idSala,
            id_instituicao : idInstituicao,
            ativa          : 1
        })
        .first('id')
}

// Função auxiliar responsável por validar e normalizar os dados da ocorrência de aula com fallback para a grade
const resolverDados = async (dados, idInstituicao, transacao, existente = null) => {
    const idMateriaTurma = Number(dados.id_materia_turma ?? existente?.id_materia_turma)
    const grade          = await buscarGradeDaInstituicao(idMateriaTurma, idInstituicao, transacao)

    if (!grade) {
        const error = new Error('A materia/turma informada nao pertence a uma grade ativa desta instituicao.')
        error.code  = 'RELACIONAMENTO_NAO_AUTORIZADO'
        throw error
    }

    const mesmaGrade      = existente && idMateriaTurma === Number(existente.id_materia_turma)
    const dataAula        = dados.data_aula      ?? existente?.data_aula
    const horarioInicio   = dados.horario_inicio ?? (mesmaGrade ? existente.horario_inicio : grade.horario_inicio)
    const horarioFim      = dados.horario_fim    ?? (mesmaGrade ? existente.horario_fim    : grade.horario_fim)
    const idSalaInformado = dados.id_sala === undefined
        ? (mesmaGrade ? existente.id_sala : grade.id_sala)
        : dados.id_sala
    const idSala          = idSalaInformado === null || idSalaInformado === '' ? null : Number(idSalaInformado)
    const status          = dados.status ?? existente?.status ?? 'prevista'

    if (typeof dataAula !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(dataAula)) {
        const error = new Error('data_aula deve estar no formato AAAA-MM-DD.')
        error.code  = 'DADOS_INVALIDOS'
        throw error
    }

    const [ano, mes, dia] = dataAula.split('-').map(Number)
    const dataValidada    = new Date(Date.UTC(ano, mes - 1, dia))

    if (
        dataValidada.getUTCFullYear() !== ano     ||
        dataValidada.getUTCMonth()    !== mes - 1 ||
        dataValidada.getUTCDate()     !== dia
    ) {
        const error = new Error('data_aula nao representa uma data valida.')
        error.code  = 'DADOS_INVALIDOS'
        throw error
    }

    if (!horariosEmOrdem(horarioInicio, horarioFim)) {
        const error = new Error('O horario de inicio deve ser anterior ao horario de fim.')
        error.code  = 'DADOS_INVALIDOS'
        throw error
    }

    if (!STATUS_AULA.includes(status)) {
        const error = new Error(`status deve ser um de: ${STATUS_AULA.join(', ')}.`)
        error.code  = 'DADOS_INVALIDOS'
        throw error
    }

    if (
        idSala !== null &&
        (!Number.isSafeInteger(idSala) || idSala <= 0 || !await validarSala(idSala, idInstituicao, transacao))
    ) {
        const error = new Error('A sala informada nao pertence a instituicao ou esta inativa.')
        error.code  = 'RELACIONAMENTO_NAO_AUTORIZADO'
        throw error
    }

    return {
        id_materia_turma : idMateriaTurma,
        data_aula        : dataAula,
        horario_inicio   : horarioInicio,
        horario_fim      : horarioFim,
        id_sala          : idSala,
        status           : status
    }
}

// ---| Funções de Consulta de Ocorrências de Aulas |---

// Função responsável por listar as ocorrências de aulas da instituição com filtros e paginação
const listar = async (idInstituicao, filtros = {}, paginacao = { page: 1, limit: 50, offset: 0 }) => {
    const consulta = montarConsulta(idInstituicao)

    if (filtros.id_materia_turma) consulta.andWhere('ocorrencia.id_materia_turma', Number(filtros.id_materia_turma))
    if (filtros.id_materia)       consulta.andWhere('materia_turma.id_materia',    Number(filtros.id_materia))
    if (filtros.id_turma)         consulta.andWhere('materia_turma.id_turma',      Number(filtros.id_turma))
    if (filtros.data_inicio)      consulta.andWhere('ocorrencia.data_aula',        '>=', filtros.data_inicio)
    if (filtros.data_fim)         consulta.andWhere('ocorrencia.data_aula',        '<=', filtros.data_fim)
    if (filtros.status)           consulta.andWhere('ocorrencia.status',           filtros.status)

    const total = await consulta
        .clone()
        .clearSelect()
        .clearOrder()
        .count({ total: '*' })
        .first()

    const registros = await consulta
        .clone()
        .orderBy('ocorrencia.data_aula', 'desc')
        .orderBy('ocorrencia.horario_inicio', 'asc')
        .orderBy('ocorrencia.id', 'desc')
        .limit(paginacao.limit)
        .offset(paginacao.offset)

    return {
        registros : registros.map((item) => ({
            ...item,
            id                 : Number(item.id),
            id_aula_ocorrencia : Number(item.id_aula_ocorrencia),
            id_materia_turma   : Number(item.id_materia_turma),
            id_materia         : Number(item.id_materia),
            id_turma           : Number(item.id_turma),
            id_curso           : Number(item.id_curso),
            id_instituicao     : Number(item.id_instituicao),
            id_sala            : item.id_sala === null ? null : Number(item.id_sala)
        })),
        paginacao : montarMetadadosPaginacao(paginacao.page, paginacao.limit, total.total)
    }
}

// Função responsável por consultar os detalhes de uma ocorrência de aula específica da instituição
const obter = async (idAula, idInstituicao, transacao = conexao) => {
    const item = await montarConsulta(idInstituicao, transacao)
        .where('ocorrencia.id', idAula)
        .first()

    if (!item) return null

    return {
        ...item,
        id                 : Number(item.id),
        id_aula_ocorrencia : Number(item.id_aula_ocorrencia),
        id_materia_turma   : Number(item.id_materia_turma),
        id_materia         : Number(item.id_materia),
        id_turma           : Number(item.id_turma),
        id_curso           : Number(item.id_curso),
        id_instituicao     : Number(item.id_instituicao),
        id_sala            : item.id_sala === null ? null : Number(item.id_sala)
    }
}

// ---| Funções de Persistência, Atualização e Exclusão |---

// Função responsável por cadastrar uma nova ocorrência de aula vinculada à grade horária da instituição
const criar = async (dados, idInstituicao) => conexao.transaction(async (transacao) => {
    const registro = await resolverDados(dados, idInstituicao, transacao)
    const [id]     = await transacao('tbl_aula_ocorrencia').insert(registro)

    return Number(id)
})

// Função responsável por atualizar uma ocorrência de aula, protegendo vínculo e data caso já existam avaliações
const atualizar = async (idAula, dados, idInstituicao) => conexao.transaction(async (transacao) => {
    const atual = await obter(idAula, idInstituicao, transacao)
    if (!atual) return false

    const alterouVinculo = dados.id_materia_turma !== undefined && Number(dados.id_materia_turma) !== Number(atual.id_materia_turma)
    const alterouData    = dados.data_aula        !== undefined && String(dados.data_aula)        !== String(atual.data_aula).slice(0, 10)

    if (alterouVinculo || alterouData) {
        const avaliacao = await transacao('tbl_avaliacao_materia')
            .where((consulta) => {
                consulta
                    .where({ id_aula_ocorrencia: idAula })
                    .orWhere({
                        id_materia_turma : atual.id_materia_turma,
                        data_aula        : atual.data_aula
                    })
            })
            .first('id')

        if (avaliacao) {
            const error = new Error('Nao e permitido alterar a turma/materia ou a data de uma aula que ja possui avaliacao.')
            error.code  = 'AULA_COM_AVALIACOES'
            throw error
        }
    }

    const registro = await resolverDados(dados, idInstituicao, transacao, atual)

    await transacao('tbl_aula_ocorrencia')
        .where({ id: idAula })
        .update(registro)

    return true
})

// Função responsável por remover fisicamente uma ocorrência sem avaliações ou cancelá-la logicamente caso já avaliada
const excluir = async (idAula, idInstituicao) => conexao.transaction(async (transacao) => {
    const atual = await obter(idAula, idInstituicao, transacao)
    if (!atual) return null

    const avaliacao = await transacao('tbl_avaliacao_materia')
        .where((consulta) => {
            consulta
                .where({ id_aula_ocorrencia: idAula })
                .orWhere({
                    id_materia_turma : atual.id_materia_turma,
                    data_aula        : atual.data_aula
                })
        })
        .first('id')

    if (avaliacao) {
        await transacao('tbl_aula_ocorrencia')
            .where({ id: idAula })
            .update({ status: 'cancelada' })

        return {
            aula            : { ...atual, status: 'cancelada' },
            exclusao_logica : true
        }
    }

    await transacao('tbl_aula_ocorrencia')
        .where({ id: idAula })
        .del()

    return {
        aula            : atual,
        exclusao_logica : false
    }
})

// ---| Export das Constantes e Funções |---
module.exports = {
    STATUS_AULA,
    listar,
    obter,
    criar,
    atualizar,
    excluir
}