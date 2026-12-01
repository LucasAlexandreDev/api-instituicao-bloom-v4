/*****************************************************************************
 * Objective  : Arquivo responsável por reexportar o controller de gerenciamento de matérias vinculadas a vários cursos a partir de gestaoController no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import do Controller de Gestão |---
const { materias } = require('../gestao/gestaoController')

// ---| Export do Controller de Matérias |---
module.exports = materias