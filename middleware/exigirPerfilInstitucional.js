/*****************************************************************************
 * Objective  : Middleware responsável por restringir o acesso das rotas institucionais exclusivamente aos perfis de Administrador e Funcionário no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import dos Módulos Auxiliares |---
const { normalizarPerfil } = require('../utils/validacao')
const { enviarResposta }   = require('../config/configMessages')

// ---| Middleware de Autorização Institucional |---

// Middleware responsável por validar se o perfil do usuário autenticado é 'administrador' ou 'funcionario' e anexá-lo à requisição
const exigirPerfilInstitucional = (request, response, next) => {
    const perfil = normalizarPerfil(request.usuarioAutenticado && request.usuarioAutenticado.tipo_perfil)

    if (!['administrador', 'funcionario'].includes(perfil)) {
        return enviarResposta(response, 'PERFIL_NAO_AUTORIZADO')
    }

    request.perfilInstitucional = perfil

    return next()
}

// ---| Export do Middleware e Utilitários |---
module.exports                  = exigirPerfilInstitucional
module.exports.normalizarPerfil = normalizarPerfil