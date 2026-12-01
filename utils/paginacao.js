/*****************************************************************************
 * Objective  : Padronizar a paginação das listagens institucionais no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Funções de Paginação |---

// Função responsável por validar e normalizar parâmetros de página, limite e offset da consulta
const normalizarPaginacao = (consulta = {}) => {
    const lerInteiro = (valor, padrao, campo, minimo, maximo = Number.MAX_SAFE_INTEGER) => {
        if (valor === undefined || valor === null || valor === '') return { valor: padrao }
        if (typeof valor !== 'string' && typeof valor !== 'number') return { erro: campo }
        if (typeof valor === 'string' && !/^\d+$/.test(valor.trim())) return { erro: campo }
        const numero = Number(valor)
        if (!Number.isSafeInteger(numero) || numero < minimo || numero > maximo) return { erro: campo }
        return { valor: numero }
    }

    const pagina = lerInteiro(consulta.page, 1, 'page', 1, 1000000)
    if (pagina.erro) return { erro: pagina.erro }
    const limite = lerInteiro(consulta.limit, 50, 'limit', 1, 100)
    if (limite.erro) return { erro: limite.erro }
    const offset = (pagina.valor - 1) * limite.valor
    if (!Number.isSafeInteger(offset)) return { erro: 'page' }
    return { page: pagina.valor, limit: limite.valor, offset }
}

// Função responsável por montar os metadados de paginação com total de páginas e indicadores de navegação
const montarMetadadosPaginacao = (page, limit, total) => ({
    page,
    limit,
    total: Number(total) || 0,
    total_pages: Math.ceil((Number(total) || 0) / limit),
    has_next: page * limit < (Number(total) || 0),
    has_previous: page > 1
})

// ---| Export das Funções |---
module.exports = {
    normalizarPaginacao,
    montarMetadadosPaginacao
}