/*****************************************************************************
 * Objective  : Arquivo responsável por reexportar o controller de gerenciamento de eventos institucionais e turmas participantes a partir de gestaoController no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import do Controller de Gestão |---
const { eventos } = require('../gestao/gestaoController')

// ---| Export do Controller de Eventos |---
module.exports = eventos