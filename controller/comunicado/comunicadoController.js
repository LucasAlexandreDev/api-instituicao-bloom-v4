/*****************************************************************************
 * Objective  : Arquivo responsável por reexportar o controller de gerenciamento de comunicados e salas participantes a partir de gestaoController no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import do Controller de Gestão |---
const { comunicados } = require('../gestao/gestaoController')

// ---| Export do Controller de Comunicados |---
module.exports = comunicados