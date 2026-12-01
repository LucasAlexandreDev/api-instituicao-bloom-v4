/*****************************************************************************
 * Objective  : Arquivo responsável por controlar a listagem, consulta, criação, atualização e exclusão da grade horária da instituição no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import dos DAOs e Módulos Auxiliares |---
const gradeHorariaDAO                                                      = require('../../model/DAO/recurso/gradeHorariaDAO')
const { enviarResposta, enviarErroInterno }                                = require('../../config/configMessages')
const { inteiroPositivo, horaValida, horariosEmOrdem, listaIdsValida }     = require('../../utils/validacao')
const { normalizarPaginacao }                                                = require('../../utils/paginacao')

// ---| Funções Auxiliares de Validação |---

// Função responsável por validar os dados de vínculo, horários e dias da semana para criação ou atualização da grade horária
const validar = (dados, parcial = false) => {
    for (const campo of ['id_materia', 'id_turma', 'id_sala']) {
        if (dados[campo] === undefined && parcial) continue
        if (!inteiroPositivo(dados[campo])) return campo
    }

    for (const campo of ['horario_inicio', 'horario_fim']) {
        if (dados[campo] === undefined && parcial) continue
        if (!horaValida(dados[campo])) return campo
    }

    if (dados.horario_inicio && dados.horario_fim && !horariosEmOrdem(dados.horario_inicio, dados.horario_fim)) {
        return 'horario_fim'
    }

    if (dados.ids_dias !== undefined && !listaIdsValida(dados.ids_dias)) return 'ids_dias'
    if (!parcial && (!Array.isArray(dados.ids_dias) || !dados.ids_dias.length)) return 'ids_dias'

    return null
}

// ---| Funções de Controle da Grade Horária |---

// Função responsável por listar os itens da grade horária da instituição com suporte a filtros por turma/curso e paginação
const listar = async (request, response) => {
    const paginacao = normalizarPaginacao(request.query)
    if (paginacao.erro) return enviarResposta(response, 'PAGINACAO_INVALIDA', {}, paginacao.erro)

    if (request.query.id_turma !== undefined && !inteiroPositivo(request.query.id_turma)) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id_turma')
    }

    if (request.query.id_curso !== undefined && !inteiroPositivo(request.query.id_curso)) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id_curso')
    }

    try {
        const resultado = await gradeHorariaDAO.listar(request.idInstituicao, request.query, paginacao)

        return enviarResposta(response, 'SUCESSO', {
            grade_horaria : resultado.registros,
            paginacao     : resultado.paginacao
        })
    } catch (error) {
        return enviarErroInterno(response, error, 'listar_grade_horaria')
    }
}

// Função responsável por obter os detalhes de um registro específico da grade horária pelo seu ID
const obter = async (request, response) => {
    const id = Number(request.params.id)
    if (!inteiroPositivo(id)) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id')

    try {
        const item = await gradeHorariaDAO.obter(id, request.idInstituicao)
        if (!item) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

        return enviarResposta(response, 'SUCESSO', { item_grade: item })
    } catch (error) {
        return enviarErroInterno(response, error, 'obter_grade_horaria')
    }
}

// Função responsável por validar os dados e cadastrar um novo horário na grade da instituição
const criar = async (request, response) => {
    const dados = request.body || {}

    const erro = validar(dados)
    if (erro) return enviarResposta(response, 'DADOS_INVALIDOS', {}, erro)

    try {
        const id   = await gradeHorariaDAO.criar(dados, request.idInstituicao)
        const item = await gradeHorariaDAO.obter(Number(id), request.idInstituicao)

        return enviarResposta(response, 'RECURSO_CRIADO', {
            item_grade     : item,
            id_instituicao : request.idInstituicao
        })
    } catch (error) {
        if (error.code === 'RELACIONAMENTO_NAO_AUTORIZADO') return enviarResposta(response, 'INSTITUICAO_NAO_AUTORIZADA')
        if (error.code === 'DADOS_INVALIDOS')               return enviarResposta(response, 'DADOS_INVALIDOS', {}, error.message)

        return enviarErroInterno(response, error, 'criar_grade_horaria')
    }
}

// Função responsável por validar os dados parciais e atualizar um registro existente da grade horária
const atualizar = async (request, response) => {
    const id    = Number(request.params.id)
    const dados = request.body || {}

    if (!inteiroPositivo(id)) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id')

    const erro = validar(dados, true)
    if (erro) return enviarResposta(response, 'DADOS_INVALIDOS', {}, erro)

    try {
        const atualizado = await gradeHorariaDAO.atualizar(id, dados, request.idInstituicao)
        if (!atualizado) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

        const item = await gradeHorariaDAO.obter(id, request.idInstituicao)

        return enviarResposta(response, 'SUCESSO', {
            item_grade : item,
            atualizado : true
        })
    } catch (error) {
        if (error.code === 'RELACIONAMENTO_NAO_AUTORIZADO') return enviarResposta(response, 'INSTITUICAO_NAO_AUTORIZADA')
        if (error.code === 'DADOS_INVALIDOS')               return enviarResposta(response, 'DADOS_INVALIDOS', {}, error.message)

        return enviarErroInterno(response, error, 'atualizar_grade_horaria')
    }
}

// Função responsável por excluir um registro da grade horária da instituição
const excluir = async (request, response) => {
    const id = Number(request.params.id)
    if (!inteiroPositivo(id)) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id')

    try {
        const item = await gradeHorariaDAO.obter(id, request.idInstituicao)
        if (!item) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

        const excluido = await gradeHorariaDAO.excluir(id, request.idInstituicao)
        if (!excluido) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

        return enviarResposta(response, 'SUCESSO', {
            item_grade : item,
            excluido   : true
        })
    } catch (error) {
        return enviarErroInterno(response, error, 'excluir_grade_horaria')
    }
}

// ---| Export das Funções |---
module.exports = {
    listar,
    obter,
    criar,
    atualizar,
    excluir
}