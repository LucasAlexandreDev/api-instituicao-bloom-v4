/*****************************************************************************
 * Objective  : Arquivo responsável por reexportar o controller de gerenciamento de salas com exclusão lógica e filtros de status a partir de gestaoController no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import do Controller de Gestão |---
const { salas } = require('../gestao/gestaoController')

// ---| Export do Controller de Salas |---
module.exports = salas