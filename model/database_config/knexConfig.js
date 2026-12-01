/*****************************************************************************
 * Objective  : Arquivo de configuração responsável por estabelecer a conexão da API de Instituição com o banco de dados MySQL do Bloom utilizando o query builder Knex
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import de Bibliotecas |---
const knex = require('knex')

// ---| Configuração da Instância de Conexão |---

// Instância responsável por gerenciar o pool de conexões e parâmetros do MySQL
const conexao = knex({
    client                   : 'mysql2',
    connection               : {
        host        : process.env.DB_HOST     || '127.0.0.1',
        port        : Number(process.env.DB_PORT || 3306),
        user        : process.env.DB_USER     || 'root',
        password    : process.env.DB_PASSWORD || '',
        database    : process.env.DB_NAME     || 'db_senai_bloom',
        charset     : 'utf8mb4',
        timezone    : 'Z',
        dateStrings : true
    },
    pool                     : {
        min                  : Number(process.env.DB_POOL_MIN || 0),
        max                  : Number(process.env.DB_POOL_MAX || 10),
        acquireTimeoutMillis : 10000,
        idleTimeoutMillis    : 30000
    },
    acquireConnectionTimeout : 10000
})

// ---| Export da Conexão |---
module.exports = conexao