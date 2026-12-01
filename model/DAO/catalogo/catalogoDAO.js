/*****************************************************************************
 * Objective  : Arquivo DAO responsável por consultar os catálogos fixos e tabelas auxiliares (segmentos, cargos, tipos, turnos, intervalos, dias, tags e localidades IBGE) utilizados pelas telas institucionais no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import da Conexão com o Banco de Dados |---
const conexao = require('../../database_config/knexConfig')

// ---| Mapa de Configuração dos Catálogos |---
const CATALOGOS = {
    segmentos             : { tabela: 'tbl_segmento_educacional', campos: ['id', 'segmento'],                         ordenacao: 'segmento'       },
    cargos                : { tabela: 'tbl_cargo',                campos: ['id', 'nome'],                             ordenacao: 'nome'           },
    tipos_curso           : { tabela: 'tbl_tipo_curso',           campos: ['id', 'nome'],                             ordenacao: 'nome'           },
    turnos                : { tabela: 'tbl_turno',                campos: ['id', 'nome', 'horario_inicio', 'horario_fim'], ordenacao: 'nome'      },
    tipos_sala            : { tabela: 'tbl_tipo_sala',            campos: ['id', 'tipo'],                             ordenacao: 'tipo'           },
    tipos_evento          : { tabela: 'tbl_tipo_evento',          campos: ['id', 'nome'],                             ordenacao: 'nome'           },
    categorias_rede_apoio : { tabela: 'tbl_categoria_rede_apoio', campos: ['nome'],                                   ordenacao: 'nome'           },
    intervalos            : { tabela: 'tbl_intervalo',            campos: ['id', 'horario_inicio', 'horario_fim'],    ordenacao: 'horario_inicio' },
    dias_semana           : { tabela: 'tbl_dia_semana',           campos: ['id', 'nome'],                             ordenacao: 'id'             },
    tags                  : { tabela: 'tbl_tag',                  campos: ['id', 'nome'],                             ordenacao: 'nome'           }
}

// ---| Funções de Consulta aos Catálogos e Views IBGE |---

// Função responsável por consultar dinamicamente os registros de um catálogo fixo pelo seu identificador
const listar = async (nome) => {
    const configuracao = CATALOGOS[nome]
    if (!configuracao) return null

    return conexao(configuracao.tabela)
        .select(configuracao.campos)
        .orderBy(configuracao.ordenacao, 'asc')
}

// Função responsável por listar todos os estados cadastrados na view local do IBGE
const listarEstadosLocais = async () => {
    return conexao('vw_estados_ibge')
        .select('*')
        .orderBy('estado', 'asc')
}

// Função responsável por listar as cidades de um estado específico a partir do código IBGE
const listarCidadesLocais = async (codigoEstado) => {
    return conexao('vw_cidades_ibge')
        .where({ codigo_ibge_estado: codigoEstado })
        .select('*')
        .orderBy('cidade', 'asc')
}

// ---| Export das Constantes e Funções |---
module.exports = {
    CATALOGOS,
    listar,
    listarEstadosLocais,
    listarCidadesLocais
}