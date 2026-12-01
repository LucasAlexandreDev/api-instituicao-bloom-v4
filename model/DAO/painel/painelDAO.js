/*****************************************************************************
 * Objective  : Arquivo DAO responsável por consultar dados operacionais, cursos, turmas, eventos da tela inicial e gerenciar snapshots históricos de indicadores institucionais no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import da Conexão com o Banco de Dados |---
const conexao = require('../../database_config/knexConfig')

// ---| Funções de Consulta Operacional e Estrutura Acadêmica |---

// Função responsável por consultar os indicadores consolidados do resumo operacional da instituição
const buscarResumoOperacional = async (idInstituicao) => {
    return conexao('vw_resumo_operacional_instituicao')
        .where({ id_instituicao: idInstituicao })
        .first()
}

// Função responsável por listar as turmas ativas da instituição com filtros opcionais por curso e turma
const listarTurmas = async (idInstituicao, filtros = {}) => {
    const consulta = conexao('tbl_turma as turma')
        .innerJoin('tbl_curso as curso', 'curso.id', 'turma.id_curso')
        .where({
            'curso.id_instituicao' : idInstituicao,
            'turma.ativa'          : 1
        })

    if (Array.isArray(filtros.ids_cursos) && filtros.ids_cursos.length) {
        consulta.whereIn('curso.id', filtros.ids_cursos.map(Number))
    }

    if (Array.isArray(filtros.ids_turmas) && filtros.ids_turmas.length) {
        consulta.whereIn('turma.id', filtros.ids_turmas.map(Number))
    }

    return consulta
        .select(
            'turma.id as id_turma',
            'turma.nome as turma',
            'turma.id_curso',
            'curso.nome as curso',
            'curso.id_instituicao'
        )
        .orderBy('curso.nome', 'asc')
        .orderBy('turma.nome', 'asc')
}

// Função responsável por listar os cursos ativos da instituição acompanhados de suas respectivas turmas
const listarCursosComTurmas = async (idInstituicao) => {
    const cursos = await conexao('tbl_curso')
        .where({
            id_instituicao : idInstituicao,
            ativo          : 1
        })
        .select('id', 'nome', 'descricao')
        .orderBy('nome', 'asc')

    const turmas = await conexao('tbl_turma as turma')
        .innerJoin('tbl_curso as curso', 'curso.id', 'turma.id_curso')
        .where({
            'curso.id_instituicao' : idInstituicao,
            'turma.ativa'          : 1
        })
        .select('turma.id', 'turma.nome', 'turma.id_curso')
        .orderBy('turma.nome', 'asc')

    return cursos.map((curso) => ({
        id                : Number(curso.id),
        nome              : curso.nome,
        descricao         : curso.descricao,
        quantidade_turmas : turmas.filter((turma) => Number(turma.id_curso) === Number(curso.id)).length,
        turmas            : turmas
            .filter((turma) => Number(turma.id_curso) === Number(curso.id))
            .map((turma) => ({
                id   : Number(turma.id),
                nome : turma.nome
            }))
    }))
}

// Função responsável por validar se o usuário autenticado possui vínculo ativo como funcionário da instituição
const buscarFuncionarioAtual = async (requestUsuario, idInstituicao) => {
    if (!requestUsuario?.id_funcionario) return null

    return conexao('tbl_funcionario_instituicao')
        .where({
            id_funcionario : requestUsuario.id_funcionario,
            id_instituicao : idInstituicao,
            ativo          : 1
        })
        .first('id_funcionario')
}

// ---| Funções de Consulta de Eventos da Home |---

// Função responsável por listar os próximos eventos publicados ou concluídos para exibição na home institucional
const listarEventosHome = async (idInstituicao, limite = 3) => {
    return conexao('vw_eventos_instituicao')
        .where({ id_instituicao: idInstituicao })
        .whereIn('status', ['publicado', 'concluido'])
        .where('data_evento', '>=', new Date().toISOString().slice(0, 10))
        .select(
            'id_evento',
            'nome',
            'data_evento',
            'horario_inicio',
            'horario_fim',
            'local_do_evento',
            'total_participantes'
        )
        .orderBy('data_evento', 'asc')
        .orderBy('horario_inicio', 'asc')
        .limit(limite)
}

// Função responsável por mapear os nomes das turmas vinculadas aos eventos exibidos na home institucional
const listarTurmasDosEventosHome = async (idInstituicao, limite = 3) => {
    const eventos = await listarEventosHome(idInstituicao, limite)
    const ids     = eventos.map((item) => Number(item.id_evento))

    if (!ids.length) return {}

    const vinculados = await conexao('tbl_evento_turma as relacao')
        .innerJoin('tbl_turma as turma', 'turma.id', 'relacao.id_turma')
        .innerJoin('tbl_curso as curso', 'curso.id', 'turma.id_curso')
        .whereIn('relacao.id_evento', ids)
        .andWhere('curso.id_instituicao', idInstituicao)
        .select('relacao.id_evento', 'turma.nome')
        .orderBy('turma.nome', 'asc')

    const resultado = {}

    for (const id of ids) resultado[id] = []
    for (const item of vinculados) resultado[Number(item.id_evento)].push(item.nome)
    for (const id of ids) if (!resultado[id].length) resultado[id] = ['Todas as salas']

    return resultado
}

// ---| Funções de Consulta e Persistência de Snapshots de Indicadores |---

// Função responsável por consultar o histórico de snapshots de indicadores institucionais com filtros opcionais
const listarSnapshots = async (idInstituicao, filtros = {}) => {
    const consulta = conexao('vw_historico_indicadores_instituicao')
        .where({ id_instituicao: idInstituicao })

    if (filtros.codigo)   consulta.andWhere('codigo_indicador', filtros.codigo)
    if (filtros.id_curso) consulta.andWhere('id_curso',         filtros.id_curso)
    if (filtros.id_turma) consulta.andWhere('id_turma',         filtros.id_turma)
    if (filtros.inicio)   consulta.andWhere('periodo_inicio',   '>=', filtros.inicio)

    return consulta
        .select('*')
        .orderBy('periodo_inicio', 'asc')
}

// Função responsável por buscar os metadados e a polaridade dos tipos de indicadores ativos pelos seus códigos
const buscarIndicadoresTipos = async (codigos) => {
    return conexao('tbl_indicador_tipo')
        .whereIn('codigo', codigos)
        .andWhere('ativo', 1)
        .select('id', 'codigo', 'nome', 'polaridade_positiva')
}

// Função responsável por inserir ou atualizar (upsert) um snapshot de indicador institucional por período
const salvarSnapshot = async (dados) => {
    const existente = await conexao('tbl_indicador_instituicao_snapshot')
        .where({
            id_instituicao : dados.id_instituicao,
            id_indicador   : dados.id_indicador,
            id_curso       : dados.id_curso || null,
            id_turma       : dados.id_turma || null,
            periodo_tipo   : dados.periodo_tipo,
            periodo_inicio : dados.periodo_inicio,
            periodo_fim    : dados.periodo_fim
        })
        .first('id')

    const valores = {
        valor           : dados.valor,
        numerador       : dados.numerador       ?? null,
        denominador     : dados.denominador     ?? null,
        tamanho_amostra : Number(dados.tamanho_amostra || 0),
        gerado_em       : new Date()
    }

    if (existente) {
        await conexao('tbl_indicador_instituicao_snapshot')
            .where({ id: existente.id })
            .update(valores)

        return Number(existente.id)
    }

    const [id] = await conexao('tbl_indicador_instituicao_snapshot').insert({
        id_instituicao : dados.id_instituicao,
        id_indicador   : dados.id_indicador,
        id_curso       : dados.id_curso || null,
        id_turma       : dados.id_turma || null,
        periodo_tipo   : dados.periodo_tipo,
        periodo_inicio : dados.periodo_inicio,
        periodo_fim    : dados.periodo_fim,
        ...valores
    })

    return Number(id)
}

// ---| Export das Funções |---
module.exports = {
    buscarResumoOperacional,
    listarTurmas,
    listarCursosComTurmas,
    listarEventosHome,
    listarTurmasDosEventosHome,
    listarSnapshots,
    buscarIndicadoresTipos,
    salvarSnapshot,
    buscarFuncionarioAtual
}