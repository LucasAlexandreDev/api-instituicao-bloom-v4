/*****************************************************************************
 * Objective  : Arquivo responsável por controlar o cadastro, consulta, atualização e exclusão de ocorrências de aulas institucionais no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import dos DAOs e Módulos Auxiliares |---
const aulaDAO                                                    = require('../../model/DAO/recurso/aulaDAO')
const { enviarResposta, enviarErroInterno }                      = require('../../config/configMessages')
const { inteiroPositivo, dataValida, horaValida, horariosEmOrdem } = require('../../utils/validacao')
const { normalizarPaginacao }                                      = require('../../utils/paginacao')

// ---| Constantes de Configuração |---
const CAMPOS_PERMITIDOS = [
    'id_materia_turma',
    'data_aula',
    'horario_inicio',
    'horario_fim',
    'id_sala',
    'status'
]

// ---| Funções Auxiliares de Validação e Tratamento de Erros |---

// Função responsável por validar os campos enviados no corpo da requisição para criação ou atualização de aula
const validar = (dados, parcial = false) => {
    if (Object.keys(dados).some((campo) => !CAMPOS_PERMITIDOS.includes(campo))) return 'campo_nao_permitido'

    if (dados.id_materia_turma === undefined && !parcial) return 'id_materia_turma'
    if (dados.id_materia_turma !== undefined && !inteiroPositivo(dados.id_materia_turma)) return 'id_materia_turma'

    if (dados.data_aula === undefined && !parcial) return 'data_aula'
    if (dados.data_aula !== undefined && !dataValida(dados.data_aula)) return 'data_aula'

    for (const campo of ['horario_inicio', 'horario_fim']) {
        if (dados[campo] !== undefined && !horaValida(dados[campo])) return campo
    }

    if (dados.horario_inicio && dados.horario_fim && !horariosEmOrdem(dados.horario_inicio, dados.horario_fim)) {
        return 'horario_fim'
    }

    if (dados.id_sala !== undefined && dados.id_sala !== null && dados.id_sala !== '' && !inteiroPositivo(dados.id_sala)) {
        return 'id_sala'
    }

    if (dados.status !== undefined && !aulaDAO.STATUS_AULA.includes(dados.status)) {
        return 'status'
    }

    return null
}

// Função responsável por validar os parâmetros de filtro recebidos na query string de listagem
const validarFiltros = (filtros = {}) => {
    for (const campo of ['id_materia_turma', 'id_materia', 'id_turma']) {
        if (filtros[campo] !== undefined && !inteiroPositivo(filtros[campo])) return campo
    }

    for (const campo of ['data_inicio', 'data_fim']) {
        if (filtros[campo] !== undefined && !dataValida(filtros[campo])) return campo
    }

    if (filtros.data_inicio && filtros.data_fim && filtros.data_inicio > filtros.data_fim) {
        return 'data_inicio deve ser anterior ou igual a data_fim'
    }

    if (filtros.status !== undefined && !aulaDAO.STATUS_AULA.includes(filtros.status)) {
        return 'status'
    }

    return null
}

// Função responsável por mapear erros de domínio ou banco de dados nas respostas HTTP apropriadas
const tratarErro = (response, error, contexto) => {
    if (error.code === 'RELACIONAMENTO_NAO_AUTORIZADO') return enviarResposta(response, 'INSTITUICAO_NAO_AUTORIZADA', {}, error.message)
    if (error.code === 'DADOS_INVALIDOS')               return enviarResposta(response, 'DADOS_INVALIDOS', {}, error.message)
    if (error.code === 'AULA_COM_AVALIACOES')           return enviarResposta(response, 'CONFLITO', {}, error.message)
    if (error.code === 'ER_DUP_ENTRY' || error.errno === 1062) {
        return enviarResposta(response, 'CONFLITO', {}, 'Ja existe uma aula cadastrada para esta materia/turma nesta data.')
    }

    return enviarErroInterno(response, error, contexto)
}

// ---| Funções de Controle de Ocorrências de Aulas |---

// Função responsável por listar as ocorrências de aulas da instituição com suporte a filtros e paginação
const listar = async (request, response) => {
    const paginacao = normalizarPaginacao(request.query)
    if (paginacao.erro) return enviarResposta(response, 'PAGINACAO_INVALIDA', {}, paginacao.erro)

    const erroFiltros = validarFiltros(request.query)
    if (erroFiltros) return enviarResposta(response, 'DADOS_INVALIDOS', {}, erroFiltros)

    try {
        const resultado = await aulaDAO.listar(request.idInstituicao, request.query, paginacao)

        return enviarResposta(response, 'SUCESSO', {
            aulas     : resultado.registros,
            paginacao : resultado.paginacao
        })
    } catch (error) {
        return tratarErro(response, error, 'listar_aulas_instituicao')
    }
}

// Função responsável por obter os detalhes de uma ocorrência de aula específica pelo seu ID
const obter = async (request, response) => {
    const id = Number(request.params.id)
    if (!inteiroPositivo(id)) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id')

    try {
        const aula = await aulaDAO.obter(id, request.idInstituicao)
        if (!aula) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

        return enviarResposta(response, 'SUCESSO', { aula })
    } catch (error) {
        return tratarErro(response, error, 'obter_aula_instituicao')
    }
}

// Função responsável por validar os dados e criar uma nova ocorrência de aula na instituição
const criar = async (request, response) => {
    const dados = request.body || {}

    const erro = validar(dados)
    if (erro) return enviarResposta(response, 'DADOS_INVALIDOS', {}, erro)

    try {
        const id   = await aulaDAO.criar(dados, request.idInstituicao)
        const aula = await aulaDAO.obter(id, request.idInstituicao)

        return enviarResposta(response, 'RECURSO_CRIADO', {
            aula           : aula,
            id_instituicao : request.idInstituicao
        })
    } catch (error) {
        return tratarErro(response, error, 'criar_aula_instituicao')
    }
}

// Função responsável por validar os dados parciais e atualizar uma ocorrência de aula existente
const atualizar = async (request, response) => {
    const id    = Number(request.params.id)
    const dados = request.body || {}

    if (!inteiroPositivo(id)) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id')

    const erro = validar(dados, true)
    if (erro) return enviarResposta(response, 'DADOS_INVALIDOS', {}, erro)

    try {
        const atualizado = await aulaDAO.atualizar(id, dados, request.idInstituicao)
        if (!atualizado) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

        const aula = await aulaDAO.obter(id, request.idInstituicao)

        return enviarResposta(response, 'SUCESSO', {
            aula       : aula,
            atualizado : true
        })
    } catch (error) {
        return tratarErro(response, error, 'atualizar_aula_instituicao')
    }
}

// Função responsável por excluir (física ou logicamente) uma ocorrência de aula da instituição
const excluir = async (request, response) => {
    const id = Number(request.params.id)
    if (!inteiroPositivo(id)) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id')

    try {
        const resultado = await aulaDAO.excluir(id, request.idInstituicao)
        if (!resultado) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

        return enviarResposta(response, 'SUCESSO', {
            aula             : resultado.aula,
            excluido         : true,
            exclusao_logica  : resultado.exclusao_logica
        })
    } catch (error) {
        return tratarErro(response, error, 'excluir_aula_instituicao')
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