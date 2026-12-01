/*****************************************************************************
 * Objective  : Arquivo responsável por cadastrar funcionário, provisionar seu perfil funcional via procedure e enviar o convite de primeiro acesso por e-mail no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 1.1
*****************************************************************************/

// ---| Import de Bibliotecas |---
const bcrypt = require('bcryptjs')

// ---| Import dos DAOs e Módulos Auxiliares |---
const conexao                                                                                                              = require('../../model/database_config/knexConfig')
const usuarioDAO                                                                                                           = require('../../model/DAO/usuario/usuario')
const credencialDAO                                                                                                        = require('../../model/DAO/credencial/credencial')
const funcionarioDAO                                                                                                       = require('../../model/DAO/funcionario/funcionario')
const recuperacaoDAO                                                                                                       = require('../../model/DAO/recuperacao_senha/recuperacao_senha')
const perfilDAO                                                                                                            = require('../../model/DAO/tipo_perfil/tipo_perfil')
const cargoDAO                                                                                                             = require('../../model/DAO/cargo/cargo')
const { validarDadosFuncionario, normalizarEmail, dataCadastro }                                                           = require('../modulo/validacao')
const { enviarConviteFuncionario }                                                                                         = require('../modulo/emailUtils')
const { criarResposta, criarErroValidacao }                                                                                = require('../modulo/configMessages')
const { PERFIL_FUNCIONARIO, TEMPO_CODIGO_MINUTOS, gerarCodigoNumerico, criarErro, dadosPublicosUsuario, responderErroCadastro } = require('./cadastroUtils')

// ---| Funções Auxiliares |---

// Função auxiliar responsável por remover todos os registros vinculados em transação caso o convite não possa ser concluído
const removerCadastroFuncionario = async (idUsuario) => {
    await conexao.transaction(async (transacao) => {
        await recuperacaoDAO.excluirPorUsuario(idUsuario, transacao)
        await credencialDAO.excluirPorUsuario(idUsuario, transacao)
        await funcionarioDAO.excluirPorUsuario(idUsuario, transacao)
        await usuarioDAO.excluirPorId(idUsuario, transacao)
    })
}

// ---| Cadastro de Funcionário |---

// Função responsável por validar os dados, criar a conta pendente, provisionar o vínculo funcional e disparar o convite de primeiro acesso
const cadastrarFuncionario = async (request) => {
    const dados         = request.body || {}
    const erroValidacao = validarDadosFuncionario(dados)

    if (erroValidacao) return criarErroValidacao(erroValidacao)

    const email      = normalizarEmail(dados.email)
    const idCargo    = Number(dados.id_cargo)
    const codigo     = gerarCodigoNumerico()
    const codigoHash = await bcrypt.hash(codigo, 12)
    const agora      = new Date()
    const expiracao  = new Date(agora.getTime() + TEMPO_CODIGO_MINUTOS * 60 * 1000)

    let idUsuario = null

    try {
        // Impede que um Administrador sem instituição utilize diretamente esta rota da Autenticação
        const idAdministrador      = Number(request.usuarioAutenticado && request.usuarioAutenticado.id)
        const vinculoInstitucional = await conexao('tbl_administrador_instituicao')
            .where({ id_usuario: idAdministrador })
            .first('id', 'id_instituicao')

        if (!vinculoInstitucional) return criarResposta('NAO_AUTORIZADO')

        // Verifica duplicidade de e-mail e existência de perfil e cargo antes de criar a conta
        const contaExistente = await usuarioDAO.buscarPorEmail(email)
        if (contaExistente) throw criarErro('EMAIL_DUPLICADO', 'E-mail já cadastrado.')

        const perfil = await perfilDAO.buscarIdPorNome(PERFIL_FUNCIONARIO)
        if (!perfil) throw criarErro('CONFIGURACAO_AUSENTE', 'O perfil Funcionário não está cadastrado.')

        const cargo = await cargoDAO.buscarPorId(idCargo)
        if (!cargo) return criarResposta('DADOS_INVALIDOS', {}, 'id_cargo')

        // Cria o usuário pendente; a Procedure provisiona a credencial sem senha e o perfil funcional
        idUsuario = await usuarioDAO.inserirUsuario({
            nome             : dados.nome.trim(),
            email            : email,
            data_de_cadastro : dataCadastro(),
            status_conta     : 0,
            id_tipo_perfil   : perfil.id
        })

        // Executa a Procedure de primeiro acesso vinculando o usuário ao cargo informado
        await funcionarioDAO.executarPrimeiroAcesso(idUsuario, null, idCargo)

        // Registra o código de convite com validade temporária após o provisionamento do perfil
        await conexao.transaction(async (transacao) => {
            await recuperacaoDAO.invalidarPendentes(idUsuario, transacao, agora)
            await recuperacaoDAO.inserirRecuperacao({
                codigo_hash : codigoHash,
                criado_em   : agora,
                expira_em   : expiracao,
                usado_em    : null,
                id_usuario  : idUsuario
            }, transacao)
        })

        // Dispara o e-mail de convite somente após a persistência completa dos registros no banco
        await enviarConviteFuncionario({
            email  : email,
            nome   : dados.nome.trim(),
            codigo : codigo
        })

        const usuario = await usuarioDAO.buscarPorId(idUsuario)

        return criarResposta('CADASTRO_FUNCIONARIO', {
            ...dadosPublicosUsuario(usuario),
            convite_enviado         : true,
            validade_codigo_minutos : TEMPO_CODIGO_MINUTOS
        }, undefined)
    } catch (error) {
        // Realiza o rollback manual removendo a conta parcialmente criada em caso de falha
        if (idUsuario) {
            try {
                await removerCadastroFuncionario(idUsuario)
            } catch (erroLimpeza) {
                console.error('[Bloom][limpeza_cadastro_funcionario] FALHA_AO_REMOVER_REGISTROS')
            }
        }

        return responderErroCadastro(error, 'cadastro_funcionario')
    }
}

// ---| Export das Funções |---
module.exports = {
    cadastrarFuncionario
}