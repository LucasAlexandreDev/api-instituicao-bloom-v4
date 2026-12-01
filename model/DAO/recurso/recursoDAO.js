/*****************************************************************************
 * Objective  : Arquivo DAO genérico responsável por concentrar as operações CRUD (listar, obter, criar, atualizar e excluir) com escopo institucional para cursos, matérias, turmas, salas, eventos e comunicados no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import da Conexão e Módulos Auxiliares |---
const conexao                      = require('../../database_config/knexConfig')
const { montarMetadadosPaginacao } = require('../../../utils/paginacao')
const { horariosEmOrdem }          = require('../../../utils/validacao')
const armazenamentoService          = require('../../../service/armazenamento/armazenamentoService')

// ---| Mapa de Configuração dos Recursos Institucionais |---
const RECURSOS = {
    cursos      : {
        tabela : 'tbl_curso',
        view   : 'vw_cursos_instituicao',
        chave  : 'id_curso',
        campos : ['nome', 'descricao', 'id_tipo_curso', 'id_midia_icone'],
        escopo : 'direto'
    },
    materias    : {
        tabela : 'tbl_materia',
        view   : 'vw_materias_instituicao',
        chave  : 'id_materia',
        campos : ['sigla', 'nome', 'descricao', 'ativa', 'id_curso', 'id_midia_icone'],
        escopo : 'curso'
    },
    turmas      : {
        tabela : 'tbl_turma',
        view   : 'vw_turmas_instituicao',
        chave  : 'id_turma',
        campos : ['nome', 'descricao', 'ativa', 'horario_inicio_aulas', 'horario_fim_aulas', 'id_curso', 'id_midia_icone'],
        escopo : 'curso'
    },
    salas       : {
        tabela : 'tbl_sala',
        view   : 'vw_salas_instituicao',
        chave  : 'id_sala',
        campos : ['nome', 'capacidade', 'descricao', 'id_midia_icone', 'id_tipo_sala'],
        escopo : 'direto'
    },
    eventos     : {
        tabela : 'tbl_evento',
        view   : 'vw_eventos_instituicao',
        chave  : 'id_evento',
        campos : ['nome', 'descricao', 'observacoes', 'custo', 'data_evento', 'horario_inicio', 'horario_fim', 'local_do_evento', 'id_sala', 'id_tipo_evento'],
        escopo : 'direto',
        tags   : true
    },
    comunicados : {
        tabela      : 'tbl_comunicado',
        view        : 'vw_comunicados_instituicao',
        chave       : 'id_comunicado',
        campos      : ['nome', 'titulo', 'descricao', 'observacoes', 'url_banner', 'permitir_perguntas_anonimas', 'id_evento'],
        escopo      : 'direto',
        comunicados : true
    }
}

// ---| Funções de Verificação de Escopo e Pertencimento Institucional |---

// Função auxiliar responsável por verificar se um curso pertence à instituição
const buscarCursoDaInstituicao = async (idCurso, idInstituicao, transacao = conexao) => {
    return transacao('tbl_curso')
        .where({
            id             : idCurso,
            id_instituicao : idInstituicao
        })
        .first('id')
}

// Função auxiliar responsável por verificar se uma sala pertence à instituição
const buscarSalaDaInstituicao = async (idSala, idInstituicao, transacao = conexao) => {
    return transacao('tbl_sala')
        .where({
            id             : idSala,
            id_instituicao : idInstituicao
        })
        .first('id')
}

// Função auxiliar responsável por verificar se um funcionário possui vínculo com a instituição
const buscarFuncionarioDaInstituicao = async (idFuncionario, idInstituicao, transacao = conexao) => {
    return transacao('tbl_funcionario_instituicao')
        .where({
            id_funcionario : idFuncionario,
            id_instituicao : idInstituicao
        })
        .first('id')
}

// Função auxiliar responsável por verificar se um evento pertence à instituição
const buscarEventoDaInstituicao = async (idEvento, idInstituicao, transacao = conexao) => {
    return transacao('tbl_evento')
        .where({
            id             : idEvento,
            id_instituicao : idInstituicao
        })
        .first('id')
}

// Função responsável por consultar um registro pela view institucional garantindo o escopo da instituição
const verificarEscopoDoItem = async (recurso, id, idInstituicao, transacao = conexao) => {
    const configuracao = RECURSOS[recurso]
    if (!configuracao) return null

    const consulta = transacao(configuracao.view).where({
        [configuracao.chave] : id,
        id_instituicao       : idInstituicao
    })

    return consulta.first()
}

// ---| Funções Auxiliares de Relacionamentos, Validação e Mapeamento |---

// Função auxiliar responsável por anexar intervalos de turmas e tags de eventos usando as views institucionais
const anexarRelacionamentos = async (recurso, registros, idInstituicao) => {
    if (!registros.length) return registros

    if (recurso === 'turmas') {
        const ids        = registros.map((registro) => Number(registro.id_turma))
        const intervalos = await conexao('vw_intervalos_turma_instituicao')
            .where({ id_instituicao: idInstituicao })
            .whereIn('id_turma', ids)
            .select('id_turma_intervalo', 'id_turma', 'id_intervalo', 'horario_inicio', 'horario_fim')

        return registros.map((registro) => ({
            ...registro,
            intervalos : intervalos.filter((item) => Number(item.id_turma) === Number(registro.id_turma))
        }))
    }

    if (recurso === 'eventos') {
        const ids  = registros.map((registro) => Number(registro.id_evento))
        const tags = await conexao('vw_tags_eventos_instituicao')
            .where({ id_instituicao: idInstituicao })
            .whereIn('id_evento', ids)
            .select('id_tag_evento', 'id_evento', 'id_tag', 'tag')

        return registros.map((registro) => ({
            ...registro,
            tags : tags.filter((item) => Number(item.id_evento) === Number(registro.id_evento))
        }))
    }

    return registros
}

// Função auxiliar responsável por validar horários e o pertencimento institucional de todos os relacionamentos do recurso
const validarDadosRelacionados = async (recurso, dados, idInstituicao, transacao = conexao) => {
    if (
        recurso === 'turmas' &&
        dados.horario_inicio_aulas &&
        dados.horario_fim_aulas &&
        !horariosEmOrdem(dados.horario_inicio_aulas, dados.horario_fim_aulas)
    ) {
        const error = new Error('O horario de inicio deve ser anterior ao horario de fim.')
        error.code  = 'DADOS_INVALIDOS'
        throw error
    }

    if (
        recurso === 'eventos' &&
        dados.horario_inicio &&
        dados.horario_fim &&
        !horariosEmOrdem(dados.horario_inicio, dados.horario_fim)
    ) {
        const error = new Error('O horario de inicio deve ser anterior ao horario de fim.')
        error.code  = 'DADOS_INVALIDOS'
        throw error
    }

    if (['materias', 'turmas'].includes(recurso)) {
        const curso = await buscarCursoDaInstituicao(Number(dados.id_curso), idInstituicao, transacao)
        if (!curso) return false
    }

    if (recurso === 'eventos' && dados.id_sala !== undefined && dados.id_sala !== null) {
        const sala = await buscarSalaDaInstituicao(Number(dados.id_sala), idInstituicao, transacao)
        if (!sala) return false
    }

    if (recurso === 'turmas' && dados.ids_intervalos) {
        const total = await transacao('tbl_intervalo')
            .whereIn('id', dados.ids_intervalos)
            .count({ total: '*' })
            .first()

        if (Number(total.total) !== dados.ids_intervalos.length) return false
    }

    if (recurso === 'eventos' && dados.ids_tags) {
        const total = await transacao('tbl_tag')
            .whereIn('id', dados.ids_tags)
            .count({ total: '*' })
            .first()

        if (Number(total.total) !== dados.ids_tags.length) return false
    }

    if (recurso === 'comunicados' && dados.id_evento !== undefined && dados.id_evento !== null) {
        const evento = await buscarEventoDaInstituicao(Number(dados.id_evento), idInstituicao, transacao)
        if (!evento) return false
    }

    if (['cursos', 'materias', 'turmas', 'salas'].includes(recurso) && dados.id_midia_icone !== undefined && dados.id_midia_icone !== null) {
        const midia = await armazenamentoService.buscarMidiaIcone(dados.id_midia_icone, idInstituicao, recurso.slice(0, -1), transacao)
        if (!midia) return false
    }

    if (recurso === 'comunicados' && dados.id_funcionario !== undefined && dados.id_funcionario !== null) {
        const funcionario = await buscarFuncionarioDaInstituicao(Number(dados.id_funcionario), idInstituicao, transacao)
        if (!funcionario) return false
    }

    return true
}

// Função auxiliar responsável por filtrar apenas os campos permitidos na configuração do recurso
const montarCampos = (configuracao, dados) => {
    const registro = {}

    for (const campo of configuracao.campos) {
        if (dados[campo] !== undefined) {
            registro[campo] = dados[campo]
        }
    }

    return registro
}

// ---| Operações CRUD Genéricas com Escopo Institucional |---

// Função responsável por listar os registros de um recurso institucional com filtros específicos e paginação
const listar = async (recurso, idInstituicao, filtros = {}, paginacao = { page: 1, limit: 50, offset: 0 }) => {
    const configuracao = RECURSOS[recurso]
    if (!configuracao) return null

    const consulta = conexao(configuracao.view).where({ id_instituicao: idInstituicao })

    if (recurso === 'materias'    && filtros.id_curso)    consulta.andWhere({ id_curso: Number(filtros.id_curso) })
    if (recurso === 'turmas'      && filtros.id_curso)    consulta.andWhere({ id_curso: Number(filtros.id_curso) })
    if (recurso === 'eventos'     && filtros.data_inicio) consulta.andWhere('data_evento', '>=', filtros.data_inicio)
    if (recurso === 'eventos'     && filtros.data_fim)    consulta.andWhere('data_evento', '<=', filtros.data_fim)
    if (recurso === 'comunicados' && filtros.id_evento)   consulta.andWhere({ id_evento: Number(filtros.id_evento) })

    const total = await consulta
        .clone()
        .clearSelect()
        .clearOrder()
        .count({ total: '*' })
        .first()

    const registros = await consulta
        .clone()
        .orderBy(configuracao.chave, 'desc')
        .limit(paginacao.limit)
        .offset(paginacao.offset)

    const itensRelacionados = await anexarRelacionamentos(recurso, registros, idInstituicao)
    const itens = ['cursos', 'materias', 'turmas', 'salas'].includes(recurso)
        ? await armazenamentoService.anexarMidiasIcone(itensRelacionados, idInstituicao, recurso.slice(0, -1))
        : itensRelacionados

    return {
        registros : itens,
        paginacao : montarMetadadosPaginacao(paginacao.page, paginacao.limit, total.total)
    }
}

// Função responsável por consultar um registro específico de um recurso institucional com seus relacionamentos
const obter = async (recurso, id, idInstituicao) => {
    const configuracao = RECURSOS[recurso]
    if (!configuracao) return null

    const registro = await conexao(configuracao.view)
        .where({
            [configuracao.chave] : id,
            id_instituicao       : idInstituicao
        })
        .first()

    if (!registro) return null

    const [resultado] = await anexarRelacionamentos(recurso, [registro], idInstituicao)
    if (['cursos', 'materias', 'turmas', 'salas'].includes(recurso)) {
        const [comMidia] = await armazenamentoService.anexarMidiasIcone([resultado], idInstituicao, recurso.slice(0, -1))
        return comMidia
    }
    return resultado
}

// Função responsável por cadastrar um novo registro de recurso institucional e seus vínculos auxiliares
const criar = async (recurso, dados, idInstituicao) => {
    const configuracao = RECURSOS[recurso]
    if (!configuracao) return null

    return conexao.transaction(async (transacao) => {
        if (!await validarDadosRelacionados(recurso, dados, idInstituicao, transacao)) {
            const error = new Error('Relacionamento nao pertence a instituicao')
            error.code  = 'RELACIONAMENTO_NAO_AUTORIZADO'
            throw error
        }

        const registro = montarCampos(configuracao, dados)

        if (configuracao.escopo === 'direto') registro.id_instituicao = idInstituicao
        if (recurso === 'comunicados')        registro.id_funcionario = Number(dados.id_funcionario)

        const [id] = await transacao(configuracao.tabela).insert(registro)

        if (recurso === 'turmas' && Array.isArray(dados.ids_intervalos) && dados.ids_intervalos.length) {
            await transacao('tbl_turma_intervalo').insert(
                dados.ids_intervalos.map((idIntervalo) => ({
                    id_turma     : id,
                    id_intervalo : Number(idIntervalo)
                }))
            )
        }

        if (configuracao.tags && Array.isArray(dados.ids_tags) && dados.ids_tags.length) {
            await transacao('tbl_tag_evento').insert(
                dados.ids_tags.map((idTag) => ({
                    id_evento : id,
                    id_tag    : Number(idTag)
                }))
            )
        }

        return id
    })
}

// Função responsável por atualizar um registro existente de recurso institucional e sincronizar seus vínculos
const atualizar = async (recurso, id, dados, idInstituicao) => {
    const configuracao = RECURSOS[recurso]
    if (!configuracao) return null

    return conexao.transaction(async (transacao) => {
        const existente = await transacao(configuracao.view)
            .where({
                [configuracao.chave] : id,
                id_instituicao       : idInstituicao
            })
            .first()

        if (!existente) return false

        if (!await validarDadosRelacionados(recurso, { ...existente, ...dados }, idInstituicao, transacao)) {
            const error = new Error('Relacionamento nao pertence a instituicao')
            error.code  = 'RELACIONAMENTO_NAO_AUTORIZADO'
            throw error
        }

        const registro = montarCampos(configuracao, dados)

        if (Object.keys(registro).length) {
            await transacao(configuracao.tabela)
                .where({ id })
                .update(registro)
        }

        if (recurso === 'turmas' && dados.ids_intervalos !== undefined) {
            await transacao('tbl_turma_intervalo')
                .where({ id_turma: id })
                .del()

            if (dados.ids_intervalos.length) {
                await transacao('tbl_turma_intervalo').insert(
                    dados.ids_intervalos.map((idIntervalo) => ({
                        id_turma     : id,
                        id_intervalo : Number(idIntervalo)
                    }))
                )
            }
        }

        if (configuracao.tags && dados.ids_tags !== undefined) {
            await transacao('tbl_tag_evento')
                .where({ id_evento: id })
                .del()

            if (dados.ids_tags.length) {
                await transacao('tbl_tag_evento').insert(
                    dados.ids_tags.map((idTag) => ({
                        id_evento : id,
                        id_tag    : Number(idTag)
                    }))
                )
            }
        }

        return true
    })
}

// Função responsável por excluir um registro de recurso institucional e seus relacionamentos dependentes
const excluir = async (recurso, id, idInstituicao) => {
    const configuracao = RECURSOS[recurso]
    if (!configuracao) return null

    return conexao.transaction(async (transacao) => {
        const existente = await transacao(configuracao.view)
            .where({
                [configuracao.chave] : id,
                id_instituicao       : idInstituicao
            })
            .first(configuracao.chave)

        if (!existente) return false

        if (configuracao.tags) {
            await transacao('tbl_tag_evento')
                .where({ id_evento: id })
                .del()
        }

        if (recurso === 'turmas') {
            await transacao('tbl_turma_intervalo')
                .where({ id_turma: id })
                .del()
        }

        await transacao(configuracao.tabela)
            .where({ id })
            .del()

        return true
    })
}

// ---| Export das Constantes e Funções |---
module.exports = {
    RECURSOS,
    buscarCursoDaInstituicao,
    buscarSalaDaInstituicao,
    buscarFuncionarioDaInstituicao,
    buscarEventoDaInstituicao,
    verificarEscopoDoItem,
    anexarRelacionamentos,
    listar,
    obter,
    criar,
    atualizar,
    excluir
}