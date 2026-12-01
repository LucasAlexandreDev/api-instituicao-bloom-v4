/*****************************************************************************
 * Objective  : Middleware responsável por restringir o acesso de uma operação exclusivamente ao perfil de Administrador no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import dos Módulos Auxiliares |---
const { normalizarPerfil } = require('../utils/validacao')
const { enviarResposta }   = require('../config/configMessages')

// ---| Middleware de Autorização de Perfil |---

// Middleware responsável por verificar se o usuário autenticado possui o perfil 'administrador' antes de prosseguir
const exigirAdministrador = (request, response, next) => {
    const perfilUsuario = normalizarPerfil(request.usuarioAutenticado && request.usuarioAutenticado.tipo_perfil)

    if (perfilUsuario !== 'administrador') {
        return enviarResposta(response, 'PERFIL_NAO_AUTORIZADO')
    }

    return next()
}

// ---| Export do Middleware |---
module.exports = exigirAdministrador