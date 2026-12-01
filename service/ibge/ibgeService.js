/*****************************************************************************
 * Objective  : Consultar estados e municípios na API oficial de localidades do IBGE no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Estado Interno de Cache |---

const cache = new Map()

// ---| Funções de Consulta e Localidades do IBGE |---

// Função responsável por montar a URL completa da API de localidades do IBGE
const montarUrl = (caminho) => {
    const base = process.env.IBGE_API_BASE_URL || 'https://servicodados.ibge.gov.br/api/v1/localidades'
    return new URL(caminho.replace(/^\//, ''), `${base.replace(/\/$/, '')}/`).toString()
}

// Função responsável por consultar o endpoint do IBGE com controle de TTL e deduplicação de requisições em andamento
const consultar = async (caminho) => {
    const ttl = Number(process.env.IBGE_CACHE_TTL_MS || 21600000)
    const chave = caminho
    const guardado = cache.get(chave)
    // Primeiro verifica uma consulta em andamento: o cache ainda nao possui valor nesse caso.
    if (guardado && guardado.promessa) return guardado.promessa
    if (guardado && guardado.valor !== undefined && guardado.expiraEm > Date.now()) return guardado.valor

    const promessa = (async () => {
        try {
            const resposta = await fetch(montarUrl(caminho), {
                headers: { Accept: 'application/json' },
                signal: AbortSignal.timeout(Number(process.env.IBGE_API_TIMEOUT_MS || 8000))
            })
            if (!resposta.ok) {
                const error = new Error('IBGE indisponivel')
                error.code = 'SERVICO_IBGE_INDISPONIVEL'
                throw error
            }
            const valor = await resposta.json()
            if (Number.isSafeInteger(ttl) && ttl > 0) cache.set(chave, { valor, expiraEm: Date.now() + ttl })
            else cache.delete(chave)
            return valor
        } catch (error) {
            cache.delete(chave)
            if (error.code === 'SERVICO_IBGE_INDISPONIVEL') throw error
            const falha = new Error('Falha ao consultar o IBGE')
            falha.code = 'SERVICO_IBGE_INDISPONIVEL'
            throw falha
        }
    })()
    cache.set(chave, { promessa, expiraEm: Date.now() + Math.max(ttl, 0) })
    return promessa
}

// Função responsável por listar os estados ordenados por nome no formato do Bloom
const listarEstados = async () => {
    const estados = await consultar('/estados?orderBy=nome')
    return estados.map((estado) => ({ codigo_ibge: Number(estado.id), sigla: estado.sigla, nome: estado.nome }))
}

// Função responsável por listar os municípios de um estado ordenados por nome no formato do Bloom
const listarMunicipios = async (codigoEstado) => {
    const municipios = await consultar(`/estados/${Number(codigoEstado)}/municipios?orderBy=nome`)
    return municipios.map((municipio) => ({ codigo_ibge: Number(municipio.id), nome: municipio.nome }))
}

// Função responsável por validar e retornar o par estado e município pelos códigos do IBGE
const obterLocalidade = async (codigoEstado, codigoMunicipio) => {
    const estados = await listarEstados()
    const estado = estados.find((item) => item.codigo_ibge === Number(codigoEstado))
    if (!estado) return null
    const municipios = await listarMunicipios(codigoEstado)
    const municipio = municipios.find((item) => item.codigo_ibge === Number(codigoMunicipio))
    if (!municipio) return null
    return { estado, municipio }
}

// ---| Export das Funções |---
module.exports = {
    montarUrl,
    consultar,
    listarEstados,
    listarMunicipios,
    obterLocalidade,
    limparCache: () => cache.clear()
}