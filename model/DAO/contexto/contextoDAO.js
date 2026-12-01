/*****************************************************************************
 * Objective  : Arquivo DAO responsável por localizar vínculos institucionais, listar instituições associadas ao usuário autenticado (administrador ou funcionário) e consultar o resumo operacional da instituição no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import da Conexão e Módulos Auxiliares |---
const conexao              = require('../../database_config/knexConfig')
const { normalizarPerfil } = require('../../../utils/validacao')

// ---| Funções de Consulta de Vínculos e Contexto Institucional |---

// Função responsável por buscar o vínculo ativo de um administrador com sua instituição e cargo correspondente
const buscarVinculoAdministrador = async (idUsuario) => {
    return conexao('tbl_administrador_instituicao as vinculo')
        .innerJoin('tbl_cargo as cargo', 'cargo.id', 'vinculo.id_cargo')
        .where({
            'vinculo.id_usuario' : idUsuario,
            'vinculo.ativo'      : 1
        })
        .first(
            'vinculo.id',
            'vinculo.id_usuario',
            'vinculo.id_instituicao',
            'vinculo.id_cargo',
            'cargo.nome as cargo',
            'vinculo.administrador_principal'
        )
}

// Função responsável por listar todos os vínculos ativos de um funcionário across instituições
const buscarVinculosFuncionario = async (idFuncionario) => {
    return conexao('vw_funcionarios_instituicao as vinculo')
        .innerJoin('tbl_instituicao as instituicao', 'instituicao.id', 'vinculo.id_instituicao')
        .where({
            'vinculo.id_funcionario' : idFuncionario,
            'vinculo.ativo'          : 1
        })
        .select(
            'vinculo.id_vinculo_funcionario',
            'vinculo.id_instituicao',
            'instituicao.nome as nome_instituicao',
            'vinculo.id_funcionario',
            'vinculo.id_usuario',
            'vinculo.id_cargo',
            'vinculo.cargo',
            'vinculo.url_foto'
        )
        .orderBy('instituicao.nome', 'asc')
}

// Função responsável por listar as instituições vinculadas ao usuário autenticado de acordo com seu perfil institucional
const listarInstituicoesVinculadas = async (usuario) => {
    const perfil = normalizarPerfil(usuario.tipo_perfil)

    if (perfil === 'administrador') {
        return conexao('vw_administrador_instituicao')
            .where({ id_usuario: usuario.id_usuario })
            .select(
                'id_instituicao',
                'nome_instituicao',
                'email_instituicao',
                'nome_cidade as cidade',
                'nome_estado as estado',
                'sigla_estado'
            )
            .orderBy('nome_instituicao', 'asc')
    }

    if (perfil === 'funcionario') {
        return conexao('vw_funcionarios_instituicao as vinculo')
            .innerJoin('tbl_instituicao as instituicao', 'instituicao.id', 'vinculo.id_instituicao')
            .innerJoin('tbl_endereco as endereco',       'endereco.id',    'instituicao.id_endereco')
            .leftJoin('tbl_estado as estado',            'estado.id',      'endereco.id_estado')
            .leftJoin('tbl_cidade as cidade',            'cidade.id',      'endereco.id_cidade')
            .where({
                'vinculo.id_funcionario' : usuario.id_funcionario,
                'vinculo.ativo'          : 1
            })
            .distinct(
                'instituicao.id as id_instituicao',
                'instituicao.nome as nome_instituicao',
                'instituicao.email as email_instituicao',
                'cidade.nome as cidade',
                'estado.nome as estado',
                'estado.sigla as sigla_estado'
            )
            .orderBy('instituicao.nome', 'asc')
    }

    return []
}

// Função responsável por consultar os indicadores consolidados do resumo operacional da instituição
const buscarResumoInstituicao = async (idInstituicao) => {
    return conexao('vw_resumo_operacional_instituicao')
        .where({ id_instituicao: idInstituicao })
        .first()
}

// ---| Export das Funções |---
module.exports = {
    buscarVinculoAdministrador,
    buscarVinculosFuncionario,
    listarInstituicoesVinculadas,
    buscarResumoInstituicao
}