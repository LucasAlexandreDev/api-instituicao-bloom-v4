/*****************************************************************************
 * Objective  : Arquivo DAO responsável por consultar funcionários e gerenciar seus vínculos, status, cargos e dados cadastrais junto às instituições no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import da Conexão e Módulos Auxiliares |---
const conexao                      = require('../../database_config/knexConfig')
const { montarMetadadosPaginacao } = require('../../../utils/paginacao')

// ---| Funções Auxiliares de Construção de Query |---

// Função auxiliar responsável por montar a consulta base de funcionários vinculados à instituição com filtro de status
const montarConsulta = (idInstituicao, status = 'todas') => {
    const consulta = conexao('tbl_funcionario_instituicao as vinculo')
        .innerJoin('tbl_funcionario as funcionario', 'funcionario.id', 'vinculo.id_funcionario')
        .innerJoin('tbl_usuario as usuario',         'usuario.id',     'funcionario.id_usuario')
        .innerJoin('tbl_cargo as cargo',             'cargo.id',       'funcionario.id_cargo')
        .where({ 'vinculo.id_instituicao': idInstituicao })

    if (status === 'ativos'   || status === 'ativas')   consulta.andWhere('vinculo.ativo', 1)
    if (status === 'inativos' || status === 'inativas') consulta.andWhere('vinculo.ativo', 0)

    return consulta
}

const estadoCredencial = () => conexao.raw(`CASE WHEN usuario.status_conta = 1 THEN 'senha_definida' WHEN EXISTS (SELECT 1 FROM tbl_recuperacao_senha r WHERE r.id_usuario=usuario.id AND r.finalidade='primeiro_acesso' AND r.usado_em IS NULL AND r.expira_em > NOW() AND r.canal='email' AND LEFT(r.codigo_hash,7)='sha256:') THEN 'troca_pendente' WHEN EXISTS (SELECT 1 FROM tbl_recuperacao_senha r WHERE r.id_usuario=usuario.id AND r.finalidade='primeiro_acesso' AND r.usado_em IS NULL AND r.expira_em > NOW() AND r.canal='email') THEN 'codigo_pendente' ELSE 'sem_codigo_valido' END AS estado_credencial`);
// ---| Funções de Consulta de Funcionários |---

// Função responsável por listar funcionários paginados de uma instituição acompanhados dos contadores de cards por status
const listarPorInstituicao = async (idInstituicao, paginacao = { page: 1, limit: 50, offset: 0 }, status = 'todas') => {
    const consulta = montarConsulta(idInstituicao, status)
    const total    = await consulta.clone().clearSelect().clearOrder().count({ total: '*' }).first()

    const registros = await consulta
        .clone()
        .select(
            'vinculo.id as id_vinculo_funcionario',
            'vinculo.id_instituicao',
            'vinculo.ativo',
            'funcionario.id as id_funcionario',
            'usuario.id as id_usuario',
            'usuario.nome',
            'usuario.email',
            'usuario.status_conta',
            estadoCredencial(),
            'funcionario.id_cargo',
            'cargo.nome as cargo',
            'funcionario.url_foto'
        )
        .orderBy('usuario.nome', 'asc')
        .limit(paginacao.limit)
        .offset(paginacao.offset)

    const cards = await conexao('tbl_funcionario_instituicao')
        .where({ id_instituicao: idInstituicao })
        .select(
            conexao.raw('COUNT(*) AS todas'),
            conexao.raw('SUM(CASE WHEN ativo = 1 THEN 1 ELSE 0 END) AS ativos'),
            conexao.raw('SUM(CASE WHEN ativo = 0 THEN 1 ELSE 0 END) AS inativos')
        )
        .first()

    return {
        registros : registros,
        cards     : {
            todas    : Number(cards.todas    || 0),
            ativos   : Number(cards.ativos   || 0),
            inativos : Number(cards.inativos || 0)
        },
        paginacao : montarMetadadosPaginacao(paginacao.page, paginacao.limit, total.total)
    }
}

// Função responsável por buscar os detalhes completos do vínculo de um funcionário específico na instituição
const buscarDetalhePorInstituicao = async (idInstituicao, idFuncionario, transacao = conexao) => {
    return transacao('tbl_funcionario_instituicao as vinculo')
        .innerJoin('tbl_funcionario as funcionario', 'funcionario.id', 'vinculo.id_funcionario')
        .innerJoin('tbl_usuario as usuario',         'usuario.id',     'funcionario.id_usuario')
        .innerJoin('tbl_cargo as cargo',             'cargo.id',       'funcionario.id_cargo')
        .where({
            'vinculo.id_instituicao' : idInstituicao,
            'vinculo.id_funcionario' : idFuncionario
        })
        .first(
            'vinculo.id as id_vinculo_funcionario',
            'vinculo.id_instituicao',
            'vinculo.ativo',
            'vinculo.criado_em',
            'vinculo.desativado_em',
            'funcionario.id as id_funcionario',
            'usuario.id as id_usuario',
            'usuario.nome',
            'usuario.email',
            'usuario.status_conta',
            estadoCredencial(),
            'funcionario.id_cargo',
            'cargo.nome as cargo',
            'funcionario.url_foto'
        )
}

// Função responsável por localizar uma conta de usuário com perfil Funcionário pelo seu e-mail
const buscarUsuarioFuncionarioPorEmail = async (email, transacao = conexao) => {
    return transacao('tbl_usuario as usuario')
        .innerJoin('tbl_tipo_perfil as perfil', 'perfil.id', 'usuario.id_tipo_perfil')
        .where({
            'usuario.email' : email,
            'perfil.nome'   : 'Funcionario'
        })
        .first('usuario.id', 'usuario.nome', 'usuario.email')
}

// Função responsável por consultar o registro funcional a partir do ID do usuário autenticado
const buscarPorUsuario = async (idUsuario, transacao = conexao) => {
    return transacao('tbl_funcionario as funcionario')
        .innerJoin('tbl_usuario as usuario',    'usuario.id', 'funcionario.id_usuario')
        .innerJoin('tbl_tipo_perfil as perfil', 'perfil.id',  'usuario.id_tipo_perfil')
        .where({
            'usuario.id'  : idUsuario,
            'perfil.nome' : 'Funcionario'
        })
        .first(
            'funcionario.id',
            'funcionario.id_usuario',
            'funcionario.id_cargo',
            'funcionario.url_foto',
            'usuario.nome',
            'usuario.email'
        )
}

// Função responsável por verificar a existência e retornar os dados de um cargo pelo ID
const verificarCargo = async (idCargo) => {
    return conexao('tbl_cargo')
        .where({ id: idCargo })
        .first('id', 'nome')
}

// Função responsável por verificar se já existe registro de vínculo entre o funcionário e a instituição
const verificarVinculo = async (idInstituicao, idFuncionario, transacao = conexao) => {
    return transacao('tbl_funcionario_instituicao')
        .where({
            id_instituicao : idInstituicao,
            id_funcionario : idFuncionario
        })
        .first('id', 'ativo')
}

// Função responsável por buscar o e-mail e o nome de um funcionário ativo na instituição para notificações
const buscarEmailFuncionario = async (idInstituicao, idFuncionario) => {
    return conexao('tbl_funcionario_instituicao as vinculo')
        .innerJoin('tbl_funcionario as funcionario', 'funcionario.id', 'vinculo.id_funcionario')
        .innerJoin('tbl_usuario as usuario',         'usuario.id',     'funcionario.id_usuario')
        .where({
            'vinculo.id_instituicao' : idInstituicao,
            'vinculo.id_funcionario' : idFuncionario,
            'vinculo.ativo'          : 1
        })
        .first('usuario.email', 'usuario.nome')
}

// ---| Funções de Persistência e Gerenciamento de Vínculos |---

// Função responsável por criar ou reativar o vínculo de um funcionário com a instituição em transação
const vincularFuncionario = async (idInstituicao, idFuncionario) => {
    return conexao.transaction(async (transacao) => {
        const existente = await verificarVinculo(idInstituicao, idFuncionario, transacao)

        if (existente) {
            await transacao('tbl_funcionario_instituicao')
                .where({ id: existente.id })
                .update({ ativo: 1 })

            return Number(existente.id)
        }

        const [id] = await transacao('tbl_funcionario_instituicao').insert({
            id_instituicao : idInstituicao,
            id_funcionario : idFuncionario,
            ativo          : 1
        })

        return Number(id)
    })
}

// Função responsável por atualizar a URL da foto de perfil de um funcionário
const atualizarFoto = async (idFuncionario, urlFoto) => {
    return conexao('tbl_funcionario')
        .where({ id: idFuncionario })
        .update({ url_foto: urlFoto })
}

// Função responsável por ativar ou desativar o vínculo institucional de um funcionário
const alterarStatusFuncionario = async (idInstituicao, idFuncionario, ativo) => {
    return conexao('tbl_funcionario_instituicao')
        .where({
            id_instituicao : idInstituicao,
            id_funcionario : idFuncionario
        })
        .update({ ativo })
}

// Função responsável por desativar (desvincular) o vínculo de um funcionário com a instituição
const desvincularFuncionario = async (idInstituicao, idFuncionario) => {
    return alterarStatusFuncionario(idInstituicao, idFuncionario, 0)
}

// ---| Export das Funções |---
module.exports = {
    listarPorInstituicao,
    buscarDetalhePorInstituicao,
    buscarPorUsuario,
    buscarUsuarioFuncionarioPorEmail,
    verificarCargo,
    verificarVinculo,
    vincularFuncionario,
    desvincularFuncionario,
    atualizarFoto,
    buscarEmailFuncionario,
    alterarStatusFuncionario
}