/*****************************************************************************
 * Objective  : Arquivo factory responsável por reutilizar o fluxo CRUD (listar, obter, criar, atualizar e excluir) mantendo validações, normalizações e escopo por instituição no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import dos DAOs e Módulos Auxiliares |---
const recursoDAO                            = require('../model/DAO/recurso/recursoDAO')
const funcionarioDAO                        = require('../model/DAO/funcionario/funcionarioDAO')
const midiaRecurso                            = require('../utils/midiaRecurso')
const { enviarResposta, enviarErroInterno } = require('../config/configMessages')
const { normalizarPaginacao }               = require('../utils/paginacao')

const {
    textoValido,
    inteiroPositivo,
    numeroFinito,
    urlValida,
    bitValido,
    paraBit,
    dataValida,
    horaValida,
    horariosEmOrdem,
    listaIdsValida
} = require('../utils/validacao')

// ---| Funções Auxiliares de Validação e Normalização |---

// Função auxiliar responsável por validar os campos obrigatórios e opcionais de acordo com cada recurso institucional
const validar = (recurso, dados, parcial = false) => {
    const exige = (campo, condicao) => (dados[campo] === undefined && parcial) || condicao

    if (recurso === 'cursos') {
        if (!exige('nome',          textoValido(dados.nome, 100, true)))       return 'nome'
        if (!exige('id_tipo_curso', inteiroPositivo(dados.id_tipo_curso)))     return 'id_tipo_curso'

        if (dados.id_midia_icone !== undefined && dados.id_midia_icone !== null && !inteiroPositivo(dados.id_midia_icone)) return 'id_midia_icone'
        if (dados.descricao !== undefined && dados.descricao !== null && !textoValido(dados.descricao, 3000)) {
            return 'descricao'
        }
    }

    if (recurso === 'materias') {
        if (!exige('sigla',    textoValido(dados.sigla, 10, true)))   return 'sigla'
        if (!exige('nome',     textoValido(dados.nome, 100, true)))   return 'nome'
        if (!exige('id_curso', inteiroPositivo(dados.id_curso)))      return 'id_curso'
        if (dados.ativa !== undefined && !bitValido(dados.ativa))     return 'ativa'
        if (dados.id_midia_icone !== undefined && dados.id_midia_icone !== null && !inteiroPositivo(dados.id_midia_icone)) return 'id_midia_icone'
    }

    if (recurso === 'turmas') {
        if (!exige('nome',                 textoValido(dados.nome, 50, true)))         return 'nome'
        if (!exige('horario_inicio_aulas', horaValida(dados.horario_inicio_aulas)))    return 'horario_inicio_aulas'
        if (!exige('horario_fim_aulas',    horaValida(dados.horario_fim_aulas)))       return 'horario_fim_aulas'
        if (!exige('id_curso',             inteiroPositivo(dados.id_curso)))           return 'id_curso'
        if (dados.ativa !== undefined && !bitValido(dados.ativa))                      return 'ativa'
        if (dados.id_midia_icone !== undefined && dados.id_midia_icone !== null && !inteiroPositivo(dados.id_midia_icone)) return 'id_midia_icone'
        if (dados.ids_intervalos !== undefined && !listaIdsValida(dados.ids_intervalos)) return 'ids_intervalos'

        const inicio = dados.horario_inicio_aulas
        const fim    = dados.horario_fim_aulas

        if (inicio && fim && !horariosEmOrdem(inicio, fim)) return 'horario_fim_aulas'
    }

    if (recurso === 'salas') {
        if (!exige('nome',         textoValido(dados.nome, 150, true)))      return 'nome'
        if (!exige('capacidade',   inteiroPositivo(dados.capacidade)))       return 'capacidade'
        if (!exige('id_tipo_sala', inteiroPositivo(dados.id_tipo_sala)))     return 'id_tipo_sala'

        if (dados.id_midia_icone !== undefined && dados.id_midia_icone !== null && !inteiroPositivo(dados.id_midia_icone)) {
            return 'id_midia_icone'
        }
    }

    if (recurso === 'eventos') {
        if (!exige('nome',           textoValido(dados.nome, 150, true)))       return 'nome'
        if (!exige('data_evento',    dataValida(dados.data_evento)))            return 'data_evento'
        if (!exige('horario_inicio', horaValida(dados.horario_inicio)))         return 'horario_inicio'
        if (!exige('horario_fim',    horaValida(dados.horario_fim)))            return 'horario_fim'
        if (!exige('id_tipo_evento', inteiroPositivo(dados.id_tipo_evento)))    return 'id_tipo_evento'

        if (dados.id_sala !== undefined && dados.id_sala !== null && !inteiroPositivo(dados.id_sala)) {
            return 'id_sala'
        }

        if (
            dados.custo !== undefined &&
            (
                !numeroFinito(dados.custo) ||
                Number(dados.custo) < 0 ||
                Number(dados.custo) > 999999.99 ||
                !/^\d+(?:\.\d{1,2})?$/.test(String(dados.custo))
            )
        ) {
            return 'custo'
        }

        if (dados.ids_tags !== undefined && !listaIdsValida(dados.ids_tags)) return 'ids_tags'

        if (dados.horario_inicio && dados.horario_fim && !horariosEmOrdem(dados.horario_inicio, dados.horario_fim)) {
            return 'horario_fim'
        }

        if (dados.local_do_evento !== undefined && !textoValido(dados.local_do_evento, 150)) {
            return 'local_do_evento'
        }
    }

    if (recurso === 'comunicados') {
        if (!exige('nome', textoValido(dados.nome, 150, true))) return 'nome'

        if (dados.titulo !== undefined && !textoValido(dados.titulo, 100)) return 'titulo'
        if (dados.url_banner !== undefined && !urlValida(dados.url_banner)) return 'url_banner'

        if (dados.permitir_perguntas_anonimas !== undefined && !bitValido(dados.permitir_perguntas_anonimas)) {
            return 'permitir_perguntas_anonimas'
        }

        if (dados.id_evento !== undefined && dados.id_evento !== null && !inteiroPositivo(dados.id_evento)) {
            return 'id_evento'
        }
    }

    return null
}

// Função auxiliar responsável por converter flags booleanas em bit e tipos numéricos antes da persistência
const normalizarDados = (recurso, dados) => {
    const resultado = { ...dados }

    if (['materias'].includes(recurso) && resultado.ativa !== undefined) {
        resultado.ativa = paraBit(resultado.ativa)
    }

    if (recurso === 'turmas' && resultado.ativa !== undefined) {
        resultado.ativa = paraBit(resultado.ativa)
    }

    if (recurso === 'eventos' && resultado.custo !== undefined) {
        resultado.custo = Number(resultado.custo)
    }

    if (recurso === 'comunicados' && resultado.permitir_perguntas_anonimas !== undefined) {
        resultado.permitir_perguntas_anonimas = paraBit(resultado.permitir_perguntas_anonimas)
    }

    return resultado
}

// Função auxiliar responsável por validar os parâmetros de filtro de consulta enviados via query string
const validarFiltros = (recurso, filtros = {}) => {
    if (['materias', 'turmas'].includes(recurso) && filtros.id_curso !== undefined && !inteiroPositivo(filtros.id_curso)) {
        return 'id_curso'
    }

    if (recurso === 'comunicados' && filtros.id_evento !== undefined && !inteiroPositivo(filtros.id_evento)) {
        return 'id_evento'
    }

    if (recurso === 'eventos') {
        if (filtros.data_inicio !== undefined && !dataValida(filtros.data_inicio)) return 'data_inicio'
        if (filtros.data_fim    !== undefined && !dataValida(filtros.data_fim))    return 'data_fim'

        if (filtros.data_inicio && filtros.data_fim && filtros.data_inicio > filtros.data_fim) {
            return 'data_inicio deve ser anterior ou igual a data_fim'
        }
    }

    return null
}

// ---| Factory de Controllers CRUD por Recurso |---

// Função factory responsável por gerar os handlers padrão (listar, obter, criar, atualizar e excluir) para um recurso institucional
const criarCrudController = (recurso) => {

    // Handler responsável por listar registros paginados do recurso filtrados pela instituição
    const listar = async (request, response) => {
        const paginacao = normalizarPaginacao(request.query)
        if (paginacao.erro) return enviarResposta(response, 'PAGINACAO_INVALIDA', {}, paginacao.erro)

        const erroFiltros = validarFiltros(recurso, request.query)
        if (erroFiltros) return enviarResposta(response, 'DADOS_INVALIDOS', {}, erroFiltros)

        try {
            const resultado = await recursoDAO.listar(recurso, request.idInstituicao, request.query, paginacao)

            return enviarResposta(response, 'SUCESSO', {
                [recurso] : resultado.registros,
                paginacao : resultado.paginacao
            })
        } catch (error) {
            return enviarErroInterno(response, error, `listar_${recurso}`)
        }
    }

    // Handler responsável por consultar um registro específico do recurso pelo seu ID dentro da instituição
    const obter = async (request, response) => {
        const id = Number(request.params.id)
        if (!inteiroPositivo(id)) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id')

        try {
            const registro = await recursoDAO.obter(recurso, id, request.idInstituicao)
            if (!registro) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

            return enviarResposta(response, 'SUCESSO', {
                [recurso.slice(0, -1)]: registro
            })
        } catch (error) {
            return enviarErroInterno(response, error, `obter_${recurso}`)
        }
    }

    // Handler responsável por validar os dados e criar um novo registro do recurso na instituição
    const criar = async (request, response) => {
        const dados = request.body || {}
        if (dados.id_midia_icone === '') dados.id_midia_icone = null

        if (recurso === 'comunicados') {
            const idFuncionario = request.perfilInstitucional === 'administrador'
                ? Number(dados.id_funcionario_responsavel)
                : Number(request.usuarioAutenticado.id_funcionario)

            if (!inteiroPositivo(idFuncionario)) {
                return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id_funcionario_responsavel')
            }

            dados.id_funcionario = idFuncionario
        }

        const erro = validar(recurso, dados)
        if (erro) return enviarResposta(response, 'DADOS_INVALIDOS', {}, erro)

        let idMidiaCriada = null
        try {
            const preparado = await midiaRecurso.prepararMidiaRecurso(request, recurso.slice(0, -1), dados)
            idMidiaCriada = preparado.idMidiaCriada
            const dadosPersistidos = normalizarDados(recurso, preparado.dados)
            const id = await recursoDAO.criar(recurso, dadosPersistidos, request.idInstituicao)
            const registro = await recursoDAO.obter(recurso, Number(id), request.idInstituicao)

            return enviarResposta(response, 'RECURSO_CRIADO', {
                [recurso.slice(0, -1)]: registro
            })
        } catch (error) {
            await midiaRecurso.descartarMidiaCriada(idMidiaCriada)
            if (error.code === 'RELACIONAMENTO_NAO_AUTORIZADO') return enviarResposta(response, 'INSTITUICAO_NAO_AUTORIZADA')
            if (error.code === 'DADOS_INVALIDOS' || error.code === 'ARQUIVO_INVALIDO') return enviarResposta(response, 'DADOS_INVALIDOS', {}, error.message)
            if (error.code === 'LIMITE_ARQUIVO') return enviarResposta(response, 'CORPO_MUITO_GRANDE', {}, error.message)

            return enviarErroInterno(response, error, `criar_${recurso}`)
        }
    }

    // Handler responsável por validar alterações parciais e atualizar um registro existente do recurso
    const atualizar = async (request, response) => {
        const id    = Number(request.params.id)
        const dados = request.body || {}
        if (dados.id_midia_icone === '') dados.id_midia_icone = null

        if (!inteiroPositivo(id)) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id')

        const erro = validar(recurso, dados, true)
        if (erro) return enviarResposta(response, 'DADOS_INVALIDOS', {}, erro)

        let idMidiaCriada = null
        try {
            const registroAnterior = await recursoDAO.obter(recurso, id, request.idInstituicao)
            if (!registroAnterior) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

            const preparado = await midiaRecurso.prepararMidiaRecurso(request, recurso.slice(0, -1), dados)
            idMidiaCriada = preparado.idMidiaCriada
            const dadosPersistidos = normalizarDados(recurso, preparado.dados)
            const atualizada = await recursoDAO.atualizar(recurso, id, dadosPersistidos, request.idInstituicao)
            if (!atualizada) {
                await midiaRecurso.descartarMidiaCriada(idMidiaCriada)
                return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')
            }

            const registro = await recursoDAO.obter(recurso, id, request.idInstituicao)
            if (dadosPersistidos.id_midia_icone !== undefined) {
                await midiaRecurso.limparMidiaAnterior(registroAnterior.id_midia_icone, registro.id_midia_icone)
            }

            return enviarResposta(response, 'SUCESSO', {
                [recurso.slice(0, -1)]: registro
            })
        } catch (error) {
            await midiaRecurso.descartarMidiaCriada(idMidiaCriada)
            if (error.code === 'RELACIONAMENTO_NAO_AUTORIZADO') return enviarResposta(response, 'INSTITUICAO_NAO_AUTORIZADA')
            if (error.code === 'DADOS_INVALIDOS' || error.code === 'ARQUIVO_INVALIDO') return enviarResposta(response, 'DADOS_INVALIDOS', {}, error.message)
            if (error.code === 'LIMITE_ARQUIVO') return enviarResposta(response, 'CORPO_MUITO_GRANDE', {}, error.message)
            return enviarErroInterno(response, error, `atualizar_${recurso}`)
        }
    }

    // Handler responsável por excluir um registro do recurso vinculado à instituição
    const excluir = async (request, response) => {
        const id = Number(request.params.id)
        if (!inteiroPositivo(id)) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id')

        try {
            const registro = await recursoDAO.obter(recurso, id, request.idInstituicao)
            if (!registro) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

            const excluida = await recursoDAO.excluir(recurso, id, request.idInstituicao)
            if (!excluida) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')
            await midiaRecurso.limparMidiaAnterior(registro.id_midia_icone, null)

            return enviarResposta(response, 'SUCESSO', {
                [recurso.slice(0, -1)] : registro,
                excluido               : true
            })
        } catch (error) {
            return enviarErroInterno(response, error, `excluir_${recurso}`)
        }
    }

    return {
        listar,
        obter,
        criar,
        atualizar,
        excluir
    }
}

// ---| Export da Factory |---
module.exports = criarCrudController