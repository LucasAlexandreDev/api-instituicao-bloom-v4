/*****************************************************************************
 * Objective  : Arquivo responsável por instanciar e exportar o controller CRUD do módulo de cursos institucionais no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import da Factory de Controllers CRUD |---
const criarCrudController = require('../recursoControllerFactory')

// ---| Instância e Export do Controller de Cursos |---
module.exports = criarCrudController('cursos')