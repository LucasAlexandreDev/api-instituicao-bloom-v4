/*****************************************************************************
 * Objective  : Arquivo responsável por controlar a consulta de catálogos fixos do sistema e localidades oficiais do IBGE no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import dos DAOs, Services e Módulos Auxiliares |---
const catalogoDAO                           = require('../../model/DAO/catalogo/catalogoDAO')
const ibgeService                           = require('../../service/ibge/ibgeService')
const { enviarResposta, enviarErroInterno } = require('../../config/configMessages')
const { inteiroPositivo }                   = require('../../utils/validacao')

// ---| Funções de Controle de Catálogos Fixos |---

// Função responsável por listar os segmentos disponíveis para o cadastro institucional
const listarSegmentosCadastro = async (request, response) => {
    try {
        const dados = await catalogoDAO.listar('segmentos')

        return enviarResposta(response, 'SUCESSO', { segmentos: dados })
    } catch (error) {
        return enviarErroInterno(response, error, 'listar_segmentos_cadastro')
    }
}

// Função responsável por listar dinamicamente os itens de um catálogo fixo pelo seu nome
const listarCatalogo = async (request, response) => {
    try {
        const dados = await catalogoDAO.listar(request.params.nome)

        if (dados === null) {
            return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')
        }

        return enviarResposta(response, 'SUCESSO', {
            [request.params.nome]: dados
        })
    } catch (error) {
        return enviarErroInterno(response, error, 'listar_catalogo')
    }
}

// ---| Funções de Controle de Localidades Oficiais (IBGE) |---

// Função responsável por listar todos os estados brasileiros consultados via integração com o IBGE
const listarEstadosIBGE = async (request, response) => {
    try {
        const estados = await ibgeService.listarEstados()

        return enviarResposta(response, 'SUCESSO', { estados })
    } catch (error) {
        if (error.code === 'SERVICO_IBGE_INDISPONIVEL') {
            return enviarResposta(response, 'SERVICO_IBGE_INDISPONIVEL')
        }

        return enviarErroInterno(response, error, 'listar_estados_ibge')
    }
}

// Função responsável por listar os municípios pertencentes a um código de estado (UF) do IBGE
const listarMunicipiosIBGE = async (request, response) => {
    const codigoEstado = Number(request.params.codigoEstado)

    if (!inteiroPositivo(codigoEstado)) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'codigoEstado')
    }

    try {
        const municipios = await ibgeService.listarMunicipios(codigoEstado)

        return enviarResposta(response, 'SUCESSO', { municipios })
    } catch (error) {
        if (error.code === 'SERVICO_IBGE_INDISPONIVEL') {
            return enviarResposta(response, 'SERVICO_IBGE_INDISPONIVEL')
        }

        return enviarErroInterno(response, error, 'listar_municipios_ibge')
    }
}

// ---| Export das Funções |---
module.exports = {
    listarCatalogo,
    listarSegmentosCadastro,
    listarEstadosIBGE,
    listarMunicipiosIBGE
}