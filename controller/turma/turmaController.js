/*****************************************************************************
 * Objective  : Arquivo responsável por reexportar o controller de gerenciamento de turmas, intervalos, matérias e código de acesso a partir de gestaoController no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import do Controller de Gestão |---
const { turmas } = require('../gestao/gestaoController')

// ---| Export do Controller de Turmas |---
module.exports = turmas