/*****************************************************************************
 * Objective  : Middleware responsável por validar o token Bearer de acesso junto à API de Autenticação e anexar os dados seguros do usuário autenticado à requisição no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import dos Services e Módulos Auxiliares |---
const autenticacaoService = require('../service/autenticacao/autenticacaoService')
const { enviarResposta }  = require('../config/configMessages')

// ---| Middleware de Autenticação de Usuário |---

// Middleware responsável por extrair o token Bearer do header Authorization, validar a sessão e popular response.locals.usuarioResposta
const autenticarUsuario = async (request, response, next) => {
    const cabecalho = request.headers.authorization

    if (typeof cabecalho !== 'string' || !/^Bearer\s+\S+$/i.test(cabecalho)) {
        return enviarResposta(response, 'TOKEN_AUSENTE')
    }

    const token = cabecalho.replace(/^Bearer\s+/i, '').trim()

    try {
        request.usuarioAutenticado = await autenticacaoService.validarSessao(token)
        request.tokenAcesso        = token

        // Disponibiliza somente dados cadastrais seguros nas respostas JSON (o JWT nunca é devolvido ao cliente)
        response.locals.usuarioResposta = {
            id_usuario     : request.usuarioAutenticado.id_usuario,
            nome           : request.usuarioAutenticado.nome,
            email          : request.usuarioAutenticado.email,
            tipo_perfil    : request.usuarioAutenticado.tipo_perfil,
            id_funcionario : request.usuarioAutenticado.id_funcionario,
            cargo          : request.usuarioAutenticado.cargo,
            foto           : request.usuarioAutenticado.foto
        }

        return next()
    } catch (error) {
        if (error.code === 'TOKEN_INVALIDO')                     return enviarResposta(response, 'TOKEN_INVALIDO')
        if (error.code === 'CONFIGURACAO_AUSENTE')               return enviarResposta(response, 'CONFIGURACAO_AUSENTE')
        if (error.code === 'PERFIL_AUTENTICACAO_INDISPONIVEL') return enviarResposta(response, 'PERFIL_AUTENTICACAO_INDISPONIVEL')

        return enviarResposta(response, 'SERVICO_AUTENTICACAO_INDISPONIVEL')
    }
}

// ---| Export do Middleware |---
module.exports = autenticarUsuario