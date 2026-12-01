/*****************************************************************************
 * Objective  : Arquivo responsável por controlar a listagem, criação, atualização e exclusão lógica dos locais institucionais utilizados no registro de denúncias no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import dos DAOs e Módulos Auxiliares |---
const dao                                   = require('../../model/DAO/integracao/estudanteIntegracaoDAO')
const { enviarResposta, enviarErroInterno } = require('../../config/configMessages')
const { inteiroPositivo, textoValido }      = require('../../utils/validacao')

// ---| Funções de Controle de Locais Institucionais |---

// Função responsável por listar todos os locais cadastrados na instituição para seleção em denúncias
const listar = async (request, response) => {
    try {
        const locais = await dao.listarLocaisInstituicao(request.idInstituicao)

        return enviarResposta(response, 'SUCESSO', { locais })
    } catch (error) {
        return enviarErroInterno(response, error, 'listar_locais_instituicao')
    }
}

// Função responsável por validar os dados e cadastrar um novo local institucional
const criar = async (request, response) => {
    const dados = request.body || {}

    if (!textoValido(dados.nome, 100, true) || (dados.descricao !== undefined && !textoValido(dados.descricao, 255))) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'nome/descricao')
    }

    try {
        const local = await dao.criarLocalInstituicao(request.idInstituicao, dados)

        return enviarResposta(response, 'RECURSO_CRIADO', { local })
    } catch (error) {
        return enviarErroInterno(response, error, 'criar_local_instituicao')
    }
}

// Função responsável por atualizar os dados de um local institucional existente
const atualizar = async (request, response) => {
    const id = Number(request.params.id)
    if (!inteiroPositivo(id)) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id')

    try {
        const atualizado = await dao.atualizarLocalInstituicao(request.idInstituicao, id, request.body || {})
        if (!atualizado) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

        const local = await dao.obterLocalInstituicao(request.idInstituicao, id)

        return enviarResposta(response, 'SUCESSO', {
            local      : local,
            atualizado : true
        })
    } catch (error) {
        return enviarErroInterno(response, error, 'atualizar_local_instituicao')
    }
}

// Função responsável por realizar a exclusão lógica de um local institucional
const excluir = async (request, response) => {
    const id = Number(request.params.id)
    if (!inteiroPositivo(id)) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id')

    try {
        const excluido = await dao.excluirLocalInstituicao(request.idInstituicao, id)
        if (!excluido) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

        const local = await dao.obterLocalInstituicao(request.idInstituicao, id)

        return enviarResposta(response, 'SUCESSO', {
            local           : local,
            excluido        : true,
            exclusao_logica : true
        })
    } catch (error) {
        return enviarErroInterno(response, error, 'excluir_local_instituicao')
    }
}

// ---| Export das Funções |---
module.exports = {
    listar,
    criar,
    atualizar,
    excluir
}