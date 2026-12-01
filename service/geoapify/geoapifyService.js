/*****************************************************************************
 * Objective  : Pesquisar redes de apoio próximas usando a API Geoapify no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 2.0
*****************************************************************************/

// ---| Constantes e Grupos de Consulta Geoapify |---

const RAIO_MAXIMO_METROS = 15000
const RAIO_CONSULTA_METROS = RAIO_MAXIMO_METROS + 150

const LIMITE_RESULTADOS = 150
const LIMITE_ENTRADAS_CACHE = 200

const TEMPO_CACHE_PADRAO_MS = 15 * 60 * 1000
const TEMPO_BLOQUEIO_PADRAO_MS = 30 * 1000

const URL_API_PADRAO = 'https://api.geoapify.com/v2/places'

// Cada grupo é pesquisado separadamente para evitar que uma categoria ocupe todos os resultados de uma consulta combinada
const GRUPOS_CONSULTA = Object.freeze([
    Object.freeze({
        nome: 'saude_mental',
        categorias: Object.freeze([
            'healthcare.clinic_or_praxis.psychiatry'
        ])
    }),

    Object.freeze({
        nome: 'saude',
        categorias: Object.freeze([
            'healthcare'
        ])
    }),

    Object.freeze({
        nome: 'assistencia_social',
        categorias: Object.freeze([
            'service.social_facility',
            'office.government.social_services',
            'office.charity',
            'office.non_profit'
        ])
    }),

    Object.freeze({
        nome: 'protecao',
        categorias: Object.freeze([
            'service.police',
            'office.government.prosecutor',
            'office.government',
            'office.lawyer'
        ])
    })
])

const CATEGORIAS_GEOAPIFY = Object.freeze(
    [...new Set(
        GRUPOS_CONSULTA.flatMap((grupo) => grupo.categorias)
    )]
)

const CATEGORIAS = Object.freeze({
    SAUDE_MENTAL: 'saude_mental',
    SAUDE: 'saude',
    ASSISTENCIA_SOCIAL: 'assistencia_social',
    PROTECAO: 'protecao'
})

const CATEGORIAS_VALIDAS = Object.freeze([
    'todas',
    ...Object.values(CATEGORIAS)
])

// ---| Estado Interno, Cache e Controle de Fila |---

const overpass = require('./overpassService')
const cache = new Map()
const fs = require('node:fs')
const path = require('node:path')
const crypto = require('node:crypto')
// Apenas dados publicos de locais; nenhum token, chave ou identificador de aluno.
const cacheArquivo = () => process.env.MAPAS_CACHE_PERSISTENTE === 'true' ? path.resolve(process.env.MAPAS_CACHE_DIR || path.join(__dirname,'../../.cache/mapas'), 'pesquisas-v1.json') : null
const lerCacheDisco = chave => {
    const arquivo=cacheArquivo()
    if (!arquivo) return null
    try {
        if (fs.statSync(arquivo).size > 20*1024*1024) return null
        const dados=JSON.parse(fs.readFileSync(arquivo,'utf8'))
        const entrada=dados[crypto.createHash('sha256').update(chave).digest('hex')]
        if (!entrada || !Number.isFinite(entrada.salvoEm) || Date.now()-entrada.salvoEm> CACHE_ANTIGO_MAX_MS || entrada.salvoEm>Date.now() || !Array.isArray(entrada.resultado?.elementos)) return null
        return {...entrada,promessa:Promise.resolve(entrada.resultado)}
    } catch {return null}
}
const gravarCacheDisco = (chave,entrada) => {
    const arquivo=cacheArquivo()
    if (!arquivo) return
    try {
        fs.mkdirSync(path.dirname(arquivo),{recursive:true})
        let dados={}
        try {if(fs.statSync(arquivo).size<=20*1024*1024) dados=JSON.parse(fs.readFileSync(arquivo,'utf8'))} catch {}
        dados[crypto.createHash('sha256').update(chave).digest('hex')]={resultado:entrada.resultado,salvoEm:entrada.salvoEm,expiraEm:entrada.expiraEm}
        const itens=Object.entries(dados).filter(([,v])=>v?.salvoEm && Date.now()-v.salvoEm<=CACHE_ANTIGO_MAX_MS).sort((a,b)=>b[1].salvoEm-a[1].salvoEm).slice(0,30)
        let texto=JSON.stringify(Object.fromEntries(itens))
        while(Buffer.byteLength(texto)>20*1024*1024 && itens.length){itens.pop();texto=JSON.stringify(Object.fromEntries(itens))}
        const temp=arquivo+'.'+process.pid+'.tmp'
        fs.writeFileSync(temp,texto,{mode:0o600});fs.renameSync(temp,arquivo)
    } catch(e){console.warn('[Bloom][Mapas][CACHE_DISCO_FALHA]',{codigo:e.code})}
}
const CACHE_ANTIGO_MAX_MS = 24 * 60 * 60 * 1000
const filaConsultas = []

let consultasAtivas = 0
let servicoIndisponivelAte = 0
let motivoIndisponibilidade = null

// ---| Funções de Configuração e Tratamento de Erro |---

// Função responsável por criar erros padronizados com código e status HTTP opcional
const criarErro = (codigo, mensagem = codigo, statusCode = undefined) => {
    const error = new Error(mensagem)

    error.code = codigo

    if (Number.isInteger(statusCode)) {
        error.statusCode = statusCode
    }

    return error
}

// Função responsável por validar e obter configurações numéricas do ambiente dentro de limites seguros
const obterNumeroConfigurado = (nome, padrao, minimo, maximo) => {
    const valorAmbiente = process.env[nome]

    const valor = valorAmbiente === undefined ||
        String(valorAmbiente).trim() === ''
        ? padrao
        : Number(valorAmbiente)

    if (
        !Number.isSafeInteger(valor) ||
        valor < minimo ||
        valor > maximo
    ) {
        throw criarErro(
            'CONFIGURACAO_MAPAS_INVALIDA',
            `${nome} deve estar entre ${minimo} e ${maximo}`
        )
    }

    return valor
}

// Função responsável por obter e validar todas as configurações da API Geoapify
const obterConfiguracao = () => {
    const chave = String(
        process.env.GEOAPIFY_API_KEY || ''
    ).trim()

    const somenteOverpass = process.env.MAPAS_PROVEDOR === 'overpass'
    if (!chave && !somenteOverpass) {
        throw criarErro(
            'CONFIGURACAO_MAPAS_INVALIDA',
            'Configure a variavel GEOAPIFY_API_KEY no arquivo de ambiente.'
        )
    }

    const endpoint = String(
        process.env.GEOAPIFY_API_URL || URL_API_PADRAO
    ).trim()

    let url

    try {
        url = new URL(endpoint)
    } catch (error) {
        throw criarErro(
            'CONFIGURACAO_MAPAS_INVALIDA',
            'A URL da Geoapify Places API e invalida.'
        )
    }

    if (
        url.protocol !== 'https:' ||
        url.hostname !== 'api.geoapify.com' ||
        url.pathname !== '/v2/places'
    ) {
        throw criarErro(
            'CONFIGURACAO_MAPAS_INVALIDA',
            'Utilize a URL HTTPS oficial https://api.geoapify.com/v2/places.'
        )
    }

    return {
        somenteOverpass,
        endpoint: url.toString(),
        chave,

        timeout: obterNumeroConfigurado(
            'GEOAPIFY_TIMEOUT_MS',
            15000,
            5000,
            60000
        ),

        tempoCache: obterNumeroConfigurado(
            'GEOAPIFY_CACHE_TTL_MS',
            TEMPO_CACHE_PADRAO_MS,
            60000,
            24 * 60 * 60 * 1000
        ),

        raio: obterNumeroConfigurado(
            'GEOAPIFY_DEFAULT_RADIUS_METERS',
            RAIO_MAXIMO_METROS,
            100,
            50000
        ),

        limiteConsulta: obterNumeroConfigurado(
            'GEOAPIFY_RESULT_LIMIT',
            LIMITE_RESULTADOS,
            1,
            500
        ),

        limiteConcorrencia: obterNumeroConfigurado(
            'GEOAPIFY_MAX_CONCURRENT',
            2,
            1,
            10
        ),

        limiteFila: obterNumeroConfigurado(
            'GEOAPIFY_MAX_QUEUE',
            20,
            0,
            100
        ),

        tempoBloqueio: obterNumeroConfigurado(
            'GEOAPIFY_FAILURE_COOLDOWN_MS',
            TEMPO_BLOQUEIO_PADRAO_MS,
            1000,
            30 * 60 * 1000
        ),

        idioma: String(
            process.env.GEOAPIFY_LANGUAGE || 'pt'
        ).trim() || 'pt'
    }
}

// ---| Funções de Normalização, Classificação e Geometria |---

// Função responsável por normalizar textos removendo acentos e caixa alta para comparação
const textoNormalizado = (valor) => String(valor || '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .trim()

// Função responsável por retornar o primeiro valor não vazio ou numérico válido de uma lista
const primeiroValor = (...valores) => {
    for (const valor of valores) {
        if (typeof valor === 'string' && valor.trim()) {
            return valor.trim()
        }

        if (
            typeof valor === 'number' &&
            Number.isFinite(valor)
        ) {
            return String(valor)
        }
    }

    return null
}

// Função responsável por extrair e normalizar as categorias originais retornadas pelo Geoapify
const obterCategorias = (propriedades = {}) => (
    Array.isArray(propriedades.categories)
        ? propriedades.categories.map((categoria) => textoNormalizado(categoria))
        : []
)

// Função responsável por verificar se a lista de categorias contém uma categoria exata ou subcategoria
const possuiCategoria = (categorias, categoria) => categorias.some(
    (item) => (
        item === categoria ||
        item.startsWith(`${categoria}.`)
    )
)

// Função responsável por classificar os estabelecimentos nas categorias internas do Bloom
const classificarCategoria = (tags = {}, categoriasInformadas = []) => {
    const categorias = Array.isArray(categoriasInformadas)
        ? categoriasInformadas.map((categoria) => textoNormalizado(categoria))
        : []

    const nome = textoNormalizado(
        tags.name ||
        tags['name:pt'] ||
        tags.operator
    )

    const healthcare = textoNormalizado(tags.healthcare)

    const especialidade = textoNormalizado(
        tags['healthcare:speciality'] ||
        tags['healthcare:specialty'] ||
        tags.speciality
    )

    const amenity = textoNormalizado(tags.amenity)

    const social = textoNormalizado(tags.social_facility)

    const socialFor = textoNormalizado(
        tags['social_facility:for']
    )

    const office = textoNormalizado(tags.office)

    const government = textoNormalizado(tags.government)

    const conjunto = [
        nome,
        healthcare,
        especialidade,
        amenity,
        social,
        socialFor,
        office,
        government
    ].filter(Boolean).join(' ')

    // --- Saúde Mental ---

    const categoriaPsiquiatria = possuiCategoria(
        categorias,
        'healthcare.clinic_or_praxis.psychiatry'
    )

    // Verifica se existe especialidade ou serviço específico relacionado à saúde mental
    const evidenciasSaudeMental = [
        nome,
        healthcare,
        especialidade
    ].filter(Boolean).join(' ')

    const palavrasSaudeMental =
        /mental_health|mental health|psychiatr|psycholog|psychotherap|counselling|counseling|psiquiatr|psicolog|psicoterap/.test(
            evidenciasSaudeMental
        )

    // Identifica instituições e serviços conhecidos de saúde mental
    const nomeServicoSaudeMental =
        /\bcaps\b|centro de atencao psicossocial|centro de saude mental|saude mental|atendimento psicologico|apoio psicologico|clinica psiquiatrica|clinica psicologica/.test(
            nome
        )

    const healthcareEspecializado = [
        'psychiatrist',
        'psychotherapist',
        'psychologist',
        'mental_health',
        'counselling',
        'counseling'
    ].includes(healthcare)

    if (
        categoriaPsiquiatria ||
        palavrasSaudeMental ||
        nomeServicoSaudeMental ||
        healthcareEspecializado
    ) {
        return CATEGORIAS.SAUDE_MENTAL
    }

    // --- Proteção ---

    const categoriaPolicia = possuiCategoria(
        categorias,
        'service.police'
    )

    const categoriaMinisterioPublico = possuiCategoria(
        categorias,
        'office.government.prosecutor'
    )

    const categoriaAcolhimento = possuiCategoria(
        categorias,
        'service.social_facility.shelter'
    )

    const nomeProtecao =
        /conselho tutelar|defensoria|delegacia|policia|guarda civil|guarda municipal|ministerio publico|promotoria|protecao|violencia|casa da mulher|acolhimento institucional|centro de defesa|delegacia da mulher|direitos da crianca|direitos da mulher|direitos humanos|assistencia juridica gratuita/.test(conjunto)

    const protecaoVitimas =
        /victims of violence|victim support|women protection|child protection/.test(socialFor)

    if (
        categoriaPolicia ||
        categoriaMinisterioPublico ||
        categoriaAcolhimento ||
        amenity === 'police' ||
        government === 'police' ||
        nomeProtecao ||
        protecaoVitimas
    ) {
        return CATEGORIAS.PROTECAO
    }

    // --- Assistência Social ---

    const categoriaAssistenciaSocial =
        possuiCategoria(categorias, 'service.social_facility') ||
        possuiCategoria(categorias, 'office.government.social_services') ||
        possuiCategoria(categorias, 'office.charity') ||
        possuiCategoria(categorias, 'office.non_profit')

    if (
        categoriaAssistenciaSocial ||
        social !== '' ||
        office === 'social_worker' ||
        /\bcras\b|\bcreas\b|assistencia social|centro de referencia de assistencia social|centro de referencia especializado de assistencia social|centro de apoio familiar|servico social|apoio a familia/.test(conjunto)
    ) {
        return CATEGORIAS.ASSISTENCIA_SOCIAL
    }

    // --- Saúde ---

    const categoriaSaude = possuiCategoria(
        categorias,
        'healthcare'
    )

    if (
        categoriaSaude ||
        [
            'hospital',
            'clinic',
            'doctors',
            'dentist',
            'pharmacy'
        ].includes(amenity) ||
        [
            'hospital',
            'clinic',
            'doctor',
            'health_post',
            'health_centre',
            'centre',
            'dentist',
            'pharmacy'
        ].includes(healthcare) ||
        healthcare !== ''
    ) {
        return CATEGORIAS.SAUDE
    }

    return null
}

// Função responsável por calcular a distância em metros entre duas coordenadas usando Haversine
const calcularDistanciaMetros = (
    latitudeA,
    longitudeA,
    latitudeB,
    longitudeB
) => {
    const radianos = (graus) => graus * Math.PI / 180

    const diferencaLatitude = radianos(latitudeB - latitudeA)
    const diferencaLongitude = radianos(longitudeB - longitudeA)

    const valor = Math.sin(diferencaLatitude / 2) ** 2 +
        Math.cos(radianos(latitudeA)) *
        Math.cos(radianos(latitudeB)) *
        Math.sin(diferencaLongitude / 2) ** 2

    return Math.round(
        6371000 * 2 * Math.atan2(
            Math.sqrt(valor),
            Math.sqrt(1 - valor)
        )
    )
}

// Função responsável por normalizar o CEP para o formato XXXXX-XXX quando válido
const normalizarCep = (valor) => {
    if (valor === undefined || valor === null) {
        return null
    }

    const numeros = String(valor).replace(/\D/g, '')

    if (numeros.length !== 8) {
        return null
    }

    return `${numeros.slice(0, 5)}-${numeros.slice(5)}`
}

// Função responsável por validar e normalizar URLs de sites ou redes sociais
const normalizarSite = (valor) => {
    if (typeof valor !== 'string' || !valor.trim()) {
        return null
    }

    let endereco = valor.trim()

    if (!/^https?:\/\//i.test(endereco)) {
        if (!/^[a-z0-9.-]+\.[a-z]{2,}(?:[/:?#].*)?$/i.test(endereco)) {
            return null
        }

        endereco = `https://${endereco}`
    }

    try {
        const url = new URL(endereco)

        return ['http:', 'https:'].includes(url.protocol)
            ? url.toString()
            : null
    } catch (error) {
        return null
    }
}

// Função responsável por montar o endereço formatado a partir das propriedades e tags disponíveis
const montarEndereco = (propriedades = {}, tags = {}) => {
    const dados = {
        ...tags,
        ...propriedades
    }

    const enderecoCompleto = primeiroValor(
        dados.address_line2,
        dados.formatted,
        dados['addr:full'],
        dados['contact:address']
    )

    if (enderecoCompleto) {
        return enderecoCompleto
    }

    const rua = primeiroValor(
        dados.street,
        dados['addr:street'],
        dados['addr:place']
    )

    const numero = primeiroValor(
        dados.housenumber,
        dados['addr:housenumber']
    )

    const bairro = primeiroValor(
        dados.suburb,
        dados.district,
        dados['addr:suburb'],
        dados['addr:neighbourhood'],
        dados['addr:district']
    )

    const municipio = primeiroValor(
        dados.city,
        dados['addr:city'],
        dados['addr:municipality'],
        dados['addr:town'],
        dados['addr:village']
    )

    const estado = primeiroValor(
        dados.state,
        dados['addr:state']
    )

    const partes = []

    if (rua) {
        partes.push(numero ? `${rua}, ${numero}` : rua)
    }

    if (bairro) {
        partes.push(bairro)
    }

    if (municipio) {
        partes.push(municipio)
    }

    if (estado) {
        partes.push(estado)
    }

    return partes.length ? partes.join(' - ') : null
}

// Função responsável por normalizar os tipos de identificadores do OpenStreetMap
const normalizarTipoOsm = (valor) => {
    const tipo = textoNormalizado(valor)

    if (tipo === 'n' || tipo === 'node') {
        return 'node'
    }

    if (tipo === 'w' || tipo === 'way') {
        return 'way'
    }

    if (tipo === 'r' || tipo === 'relation') {
        return 'relation'
    }

    return null
}

// Função responsável por extrair latitude e longitude numéricas do elemento Geoapify
const obterCoordenadas = (elemento = {}) => {
    const propriedades = elemento.properties || elemento

    const coordenadasGeoJson = elemento.geometry?.coordinates

    const latitude = Number(
        propriedades.lat ??
        elemento.lat ??
        (
            Array.isArray(coordenadasGeoJson)
                ? coordenadasGeoJson[1]
                : undefined
        )
    )

    const longitude = Number(
        propriedades.lon ??
        elemento.lon ??
        (
            Array.isArray(coordenadasGeoJson)
                ? coordenadasGeoJson[0]
                : undefined
        )
    )

    return {
        latitude,
        longitude
    }
}

// Função responsável por normalizar e validar um estabelecimento retornado pelo Geoapify para o padrão do Bloom
const normalizarElemento = (
    elemento,
    latitudeUsuario,
    longitudeUsuario,
    raioMaximo = RAIO_MAXIMO_METROS
) => {
    const propriedades = elemento?.properties || {}

    const fonteDados = propriedades.datasource || {}

    const tags = (
        fonteDados.raw &&
        typeof fonteDados.raw === 'object'
    )
        ? fonteDados.raw
        : {}

    const categoriasGeoapify = obterCategorias(propriedades)

    const dadosClassificacao = {
        ...tags,

        name: primeiroValor(
            propriedades.name,
            tags.name,
            tags['name:pt']
        ),

        operator: primeiroValor(
            propriedades.operator,
            tags.operator
        ),

        healthcare: primeiroValor(tags.healthcare),

        amenity: primeiroValor(tags.amenity),

        office: primeiroValor(tags.office)
    }

    const categoria = classificarCategoria(
        dadosClassificacao,
        categoriasGeoapify
    )

    const coordenadas = obterCoordenadas(elemento)

    // Não utilizar address_line1 como nome, pois pode representar uma rua
    const nome = primeiroValor(
        propriedades.name,
        tags.name,
        tags['name:pt'],
        propriedades.operator,
        tags.operator
    )

    if (
        !categoria ||
        !nome ||
        !Number.isFinite(coordenadas.latitude) ||
        !Number.isFinite(coordenadas.longitude)
    ) {
        return null
    }

    const distancia = calcularDistanciaMetros(
        latitudeUsuario,
        longitudeUsuario,
        coordenadas.latitude,
        coordenadas.longitude
    )

    if (distancia > raioMaximo) {
        return null
    }

    const osmTipo = normalizarTipoOsm(tags.osm_type)

    const osmId = Number(tags.osm_id)

    // Sem identificador OSM confiável, não é possível manter a verificação de duplicidade atual
    if (
        !osmTipo ||
        !Number.isSafeInteger(osmId) ||
        osmId <= 0
    ) {
        return null
    }

    const rede = {
        foto_commons_arquivo: require('./commonsService').arquivoDasTags(tags),
        osm_tipo: osmTipo,

        osm_id: osmId,

        nome,

        descricao: primeiroValor(
            propriedades.description,
            tags.description,
            tags['description:pt'],
            tags['description:en']
        ),

        telefone: primeiroValor(
            propriedades.contact?.phone,
            propriedades.contact?.mobile,
            tags['contact:phone'],
            tags.phone,
            tags['phone:BR'],
            tags['contact:mobile']
        ),

        email: primeiroValor(
            propriedades.contact?.email,
            tags['contact:email'],
            tags.email
        ),

        url_site_ou_rede_social: normalizarSite(
            primeiroValor(
                propriedades.website,
                propriedades.contact?.website,
                tags['contact:website'],
                tags.website,
                tags.url,
                tags['contact:facebook']
            )
        ),

        endereco: montarEndereco(propriedades, tags),

        cep: normalizarCep(
            primeiroValor(
                propriedades.postcode,
                tags['addr:postcode'],
                tags.postal_code,
                tags['contact:postcode']
            )
        ),

        latitude: coordenadas.latitude,

        longitude: coordenadas.longitude,

        municipio: primeiroValor(
            propriedades.city,
            propriedades.town,
            tags['addr:city'],
            tags['addr:municipality'],
            tags['addr:town'],
            tags['addr:village']
        ),

        categoria,

        distancia_metros: distancia,

        url_openstreetmap: `https://www.openstreetmap.org/${osmTipo}/${osmId}`
    }

    rede.campos_obrigatorios_pendentes = [
        'descricao',
        'telefone',
        'endereco',
        'cep'
    ].filter((campo) => (
        !rede[campo] ||
        !String(rede[campo]).trim()
    ))

    rede.pronto_para_cadastro =
        rede.campos_obrigatorios_pendentes.length === 0

    return rede
}

// ---| Funções de Consulta, Fila e Resiliência do Geoapify |---

// Função responsável por montar o payload de busca por raio e proximidade no Geoapify
const montarConsulta = (
    latitude,
    longitude,
    raio = RAIO_CONSULTA_METROS,
    limite = LIMITE_RESULTADOS,
    categorias = CATEGORIAS_GEOAPIFY
) => ({
    categories: [...categorias],

    filter: {
        type: 'circle',
        lon: Number(longitude),
        lat: Number(latitude),
        radius: Number(raio)
    },

    bias: {
        type: 'proximity',
        lon: Number(longitude),
        lat: Number(latitude)
    },

    limit: Number(limite),

    lang: 'pt'
})

// Função responsável por controlar a concorrência e a fila de requisições ao Geoapify
const adquirirLimiteConcorrencia = async (
    limite,
    tamanhoMaximoFila
) => {
    if (consultasAtivas < limite) {
        consultasAtivas += 1
        return
    }

    if (filaConsultas.length >= tamanhoMaximoFila) {
        throw criarErro(
            'SERVICO_MAPAS_INDISPONIVEL',
            'Fila de consultas Geoapify temporariamente cheia.',
            503
        )
    }

    await new Promise((resolve) => {
        filaConsultas.push(resolve)
    })
}

// Função responsável por liberar uma vaga ativa ou acionar a próxima consulta na fila
const liberarLimiteConcorrencia = () => {
    const proximaConsulta = filaConsultas.shift()

    if (proximaConsulta) {
        proximaConsulta()
        return
    }

    consultasAtivas = Math.max(0, consultasAtivas - 1)
}

// Função responsável por converter o cabeçalho Retry-After em milissegundos de espera
const obterTempoRetryAfter = (valor) => {
    if (!valor) {
        return 0
    }

    const segundos = Number(valor)

    if (Number.isFinite(segundos) && segundos >= 0) {
        return segundos * 1000
    }

    const data = Date.parse(valor)

    return Number.isFinite(data)
        ? Math.max(0, data - Date.now())
        : 0
}

// Função responsável por registrar o bloqueio temporário do serviço após falhas críticas
const marcarServicoIndisponivel = (
    error,
    headers,
    tempoBloqueio
) => {
    const retryAfter = obterTempoRetryAfter(
        headers?.get?.('retry-after')
    )

    const espera = Math.min(
        30 * 60 * 1000,
        Math.max(tempoBloqueio, retryAfter)
    )

    servicoIndisponivelAte = Date.now() + espera

    motivoIndisponibilidade = {
        motivo: error.message,
        statusCode: error.statusCode || null,
        indisponivelAte: new Date(
            servicoIndisponivelAte
        ).toISOString()
    }
}

// Função responsável por consultar um grupo de categorias na API Geoapify e validar a FeatureCollection
const consultarGeoapify = async (
    latitude,
    longitude,
    configuracao,
    categorias,
    nomeGrupo
) => {
    if (servicoIndisponivelAte > Date.now()) {
        throw criarErro(
            'SERVICO_MAPAS_INDISPONIVEL',
            'Geoapify esta temporariamente em espera apos uma falha anterior.',
            503
        )
    }

    await adquirirLimiteConcorrencia(
        configuracao.limiteConcorrencia,
        configuracao.limiteFila
    )

    try {
        const corpo = montarConsulta(
            latitude,
            longitude,
            configuracao.raio + 150,
            configuracao.limiteConsulta,
            categorias
        )

        corpo.lang = configuracao.idioma

        let resposta

        try {
            resposta = await fetch(configuracao.endpoint, {
                method: 'POST',

                headers: {
                    Accept: 'application/json',
                    'Content-Type': 'application/json',
                    'x-api-key': configuracao.chave
                },

                body: JSON.stringify(corpo),

                signal: AbortSignal.timeout(
                    configuracao.timeout
                )
            })

        } catch (error) {
            const codigoOriginal =
                error.cause?.code ||
                error.code ||
                null

            const mensagemOriginal =
                error.cause?.message ||
                error.message

            console.error('[Bloom][Geoapify][ERRO_COMUNICACAO]', {
                grupo: nomeGrupo,
                nome: error.name,
                mensagem: mensagemOriginal,
                codigo: codigoOriginal
            })

            const falha = criarErro(
                'SERVICO_MAPAS_INDISPONIVEL',
                `Falha de comunicacao com Geoapify: ${mensagemOriginal}`,
                0
            )

            falha.causaOriginal = {
                nome: error.name,
                codigo: codigoOriginal
            }

            marcarServicoIndisponivel(
                falha,
                null,
                configuracao.tempoBloqueio
            )

            throw falha
        }

        // --- Verificar respostas HTTP ---

        if (!resposta.ok) {
            const corpoResposta = await resposta.text().catch(() => '')

            const statusConfiguracao = [
                400,
                401,
                403,
                404,
                422
            ].includes(resposta.status)

            const codigo = statusConfiguracao
                ? 'CONFIGURACAO_MAPAS_INVALIDA'
                : 'SERVICO_MAPAS_INDISPONIVEL'

            const mensagem = resposta.status === 401
                ? 'Geoapify recusou a chave informada. Verifique GEOAPIFY_API_KEY.'
                : resposta.status === 403
                    ? 'Geoapify recusou a requisicao. Verifique as restricoes e permissoes da chave.'
                    : statusConfiguracao
                        ? `Geoapify rejeitou a consulta do grupo ${nomeGrupo} (HTTP ${resposta.status}).`
                        : `Geoapify respondeu HTTP ${resposta.status}.`

            const falha = criarErro(
                codigo,
                mensagem,
                resposta.status
            )

            console.error('[Bloom][Geoapify][HTTP_ERROR]', {
                grupo: nomeGrupo,
                categorias,
                statusCode: resposta.status,
                statusText: resposta.statusText,
                resposta: '[corpo omitido para proteger credenciais]'
            })

            if (!statusConfiguracao) {
                marcarServicoIndisponivel(
                    falha,
                    resposta.headers,
                    configuracao.tempoBloqueio
                )
            }

            throw falha
        }

        // --- Interpretar resposta JSON ---

        let resultado

        try {
            resultado = await resposta.json()

        } catch (error) {
            const falha = criarErro(
                'SERVICO_MAPAS_INDISPONIVEL',
                'Geoapify retornou uma resposta JSON invalida.',
                502
            )

            console.error('[Bloom][Geoapify][RESPOSTA_INVALIDA]', {
                grupo: nomeGrupo,
                mensagem: error.message
            })

            marcarServicoIndisponivel(
                falha,
                resposta.headers,
                configuracao.tempoBloqueio
            )

            throw falha
        }

        if (
            !resultado ||
            resultado.type !== 'FeatureCollection' ||
            !Array.isArray(resultado.features)
        ) {
            const falha = criarErro(
                'SERVICO_MAPAS_INDISPONIVEL',
                `Geoapify nao retornou uma FeatureCollection valida para ${nomeGrupo}.`,
                502
            )

            marcarServicoIndisponivel(
                falha,
                resposta.headers,
                configuracao.tempoBloqueio
            )

            throw falha
        }

        return resultado.features

    } finally {
        liberarLimiteConcorrencia()
    }
}

// Função responsável por mesclar dois objetos preenchendo campos vazios sem sobrescrever dados válidos
const mesclarObjetos = (objetoBase = {}, objetoNovo = {}) => {
    const resultado = { ...objetoBase }

    for (const [campo, valor] of Object.entries(objetoNovo)) {
        if (
            valor !== undefined &&
            valor !== null &&
            String(valor).trim() !== '' &&
            (
                resultado[campo] === undefined ||
                resultado[campo] === null ||
                String(resultado[campo]).trim() === ''
            )
        ) {
            resultado[campo] = valor
        }
    }

    return resultado
}

// ---| Funções de Deduplicação, Cache e Consulta Principal |---

// Função responsável por gerar uma chave de identificação estável para um elemento retornado pelo Geoapify
const obterChaveElemento = (elemento, indice) => {
    const propriedades = elemento?.properties || {}

    const tags = propriedades.datasource?.raw || {}

    const osmTipo = normalizarTipoOsm(tags.osm_type)

    const osmId = Number(tags.osm_id)

    if (
        osmTipo &&
        Number.isSafeInteger(osmId) &&
        osmId > 0
    ) {
        return `${osmTipo}:${osmId}`
    }

    if (propriedades.place_id) {
        return `place:${propriedades.place_id}`
    }

    return `sem_identificador:${indice}`
}

// Função responsável por combinar propriedades, categorias, contatos e dados brutos de estabelecimentos duplicados
const mesclarElementos = (elementoBase, elementoNovo) => {
    const propriedadesBase = elementoBase.properties || {}
    const propriedadesNovas = elementoNovo.properties || {}

    const propriedades = mesclarObjetos(
        propriedadesBase,
        propriedadesNovas
    )

    propriedades.categories = [
        ...new Set([
            ...(propriedadesBase.categories || []),
            ...(propriedadesNovas.categories || [])
        ])
    ]

    propriedades.details = [
        ...new Set([
            ...(propriedadesBase.details || []),
            ...(propriedadesNovas.details || [])
        ])
    ]

    const fonteBase = propriedadesBase.datasource || {}
    const fonteNova = propriedadesNovas.datasource || {}

    propriedades.datasource = mesclarObjetos(
        fonteBase,
        fonteNova
    )

    propriedades.datasource.raw = mesclarObjetos(
        fonteBase.raw || {},
        fonteNova.raw || {}
    )

    propriedades.contact = mesclarObjetos(
        propriedadesBase.contact || {},
        propriedadesNovas.contact || {}
    )

    return {
        ...elementoBase,
        ...elementoNovo,

        properties: propriedades,

        geometry: elementoBase.geometry || elementoNovo.geometry
    }
}

// Função responsável por eliminar duplicidades entre resultados de diferentes grupos de consulta
const deduplicarElementos = (elementos = []) => {
    const elementosPorIdentificador = new Map()

    elementos.forEach((elemento, indice) => {
        const chave = obterChaveElemento(elemento, indice)

        const existente = elementosPorIdentificador.get(chave)

        if (existente) {
            elementosPorIdentificador.set(
                chave,
                mesclarElementos(existente, elemento)
            )
        } else {
            elementosPorIdentificador.set(chave, elemento)
        }
    })

    return [...elementosPorIdentificador.values()]
}

// Função responsável por executar todas as consultas separadas por grupo e consolidar os resultados
const consultarElementos = async (
    latitude,
    longitude,
    configuracao
) => {
    const resultados = []

    const resultadosLimitadosPorCategoria = {}

    let totalBruto = 0

    const prazoGeoapify = Date.now() + Math.min(configuracao.timeout, 15000)
    let falhaPrincipal = configuracao.somenteOverpass ? criarErro('SERVICO_MAPAS_INDISPONIVEL', 'Modo Overpass direto.', 503) : null
    let fonte = 'Geoapify'
    let servidorOverpass = null
    let parcial = false

    // As consultas são executadas separadamente para evitar que uma categoria ocupe os resultados das outras
    for (const grupo of (configuracao.somenteOverpass ? [] : GRUPOS_CONSULTA)) {
        let elementos
        try {
            const restante = prazoGeoapify - Date.now()
            if (restante <= 0) throw criarErro('SERVICO_MAPAS_INDISPONIVEL', 'Tempo total Geoapify excedido.', 503)
            elementos = await consultarGeoapify(latitude, longitude, {...configuracao, timeout: restante, limiteFila: 0}, grupo.categorias, grupo.nome)
        } catch (error) {
            if (error.code !== 'SERVICO_MAPAS_INDISPONIVEL') throw error
            falhaPrincipal = error
            break
        }

        totalBruto += elementos.length

        // Registra separadamente se a consulta desta categoria atingiu o limite configurado no Geoapify
        resultadosLimitadosPorCategoria[grupo.nome] =
            elementos.length >= configuracao.limiteConsulta

        resultados.push(...elementos)
    }

    if (falhaPrincipal && configuracao.semOverpass) {
        if (!resultados.length) throw falhaPrincipal
        parcial = true
    }
    if (falhaPrincipal && !configuracao.semOverpass) {
        const haviaResultados = resultados.length > 0
        try {
            console.info('[Bloom][Mapas][OVERPASS_INICIO]', { categoria: configuracao.categoria, raio: configuracao.raio })
            const alternativa = await overpass.consultar(latitude, longitude, Math.min(50000, configuracao.raio + 150), configuracao.categoria)
            servidorOverpass = alternativa.servidor
            resultados.push(...alternativa.elementos)
            totalBruto += alternativa.elementos.length
            fonte = haviaResultados ? 'Geoapify + OpenStreetMap (Overpass)' : 'OpenStreetMap (Overpass)'
            parcial = alternativa.limitado
        } catch (error) {
            console.warn('[Bloom][Mapas][OVERPASS_FALHA]', { mensagem: error.message, status: error.statusCode })
            if (!haviaResultados) {
                if (configuracao.somenteOverpass && process.env.MAPAS_GEOAPIFY_FALLBACK === 'true' && configuracao.chave) {
                    console.info('[Bloom][Mapas][GEOAPIFY_ALTERNATIVO]')
                    try {return await consultarElementos(latitude, longitude, {...configuracao, somenteOverpass:false, semOverpass:true})}
                    catch (falha) {throw criarErro('SERVICO_MAPAS_INDISPONIVEL', `Overpass: ${error.message}; Geoapify: ${falha.message}`,503)}
                }
                throw criarErro('SERVICO_MAPAS_INDISPONIVEL', `Geoapify: ${falhaPrincipal.message}; Overpass: ${error.message}`, 503)
            }
            parcial = true
        }
        if (parcial) for (const grupo of GRUPOS_CONSULTA) resultadosLimitadosPorCategoria[grupo.nome] = true
        console.info('[Bloom][Mapas][FALLBACK]', {fonte, parcial})
    }

    // Verifica se pelo menos uma categoria atingiu o limite
    const consultaAtingiuLimite = Object.values(
        resultadosLimitadosPorCategoria
    ).some((atingiuLimite) => atingiuLimite)

    return {
        elementos: deduplicarElementos(resultados),
        consultaAtingiuLimite,
        resultadosLimitadosPorCategoria,
        totalBruto, fonte, parcial, servidorOverpass
    }
}

// Função responsável por obter resultados do cache LRU ou disparar novas consultas ao Geoapify
const obterElementosComCache = async (
    latitude,
    longitude,
    configuracao
) => {
    const latitudeCache = Number(latitude.toFixed(3))
    const longitudeCache = Number(longitude.toFixed(3))

    const chaveCache = [
        latitudeCache,
        longitudeCache,
        configuracao.raio,
        configuracao.limiteConsulta,
        configuracao.idioma,
        configuracao.categoria,
        configuracao.somenteOverpass, process.env.MAPAS_GEOAPIFY_FALLBACK || '', process.env.OVERPASS_API_URL || '', process.env.OVERPASS_FALLBACK_URLS || ''
    ].join(':')

    const guardado = cache.get(chaveCache) || lerCacheDisco(chaveCache)

    if (
        guardado &&
        guardado.expiraEm > Date.now()
    ) {
        cache.delete(chaveCache)
        cache.set(chaveCache, guardado)

        return {
            ...await guardado.promessa,
            cacheAtivo: true
        }
    }

    const antigo = guardado?.resultado && Date.now() - guardado.salvoEm <= CACHE_ANTIGO_MAX_MS ? guardado : null
    if (guardado) cache.delete(chaveCache)

    const promessa = consultarElementos(
        latitudeCache,
        longitudeCache,
        configuracao
    )

    const entradaCache = {
        promessa,
        expiraEm: Date.now() + configuracao.tempoCache
    }

    cache.set(chaveCache, entradaCache)

    while (cache.size > LIMITE_ENTRADAS_CACHE) {
        const primeiraChave = cache.keys().next().value
        cache.delete(primeiraChave)
    }

    try {
        const resultado = await promessa

        cache.set(chaveCache, {
            promessa: Promise.resolve(resultado), resultado, salvoEm: Date.now(),
            expiraEm: Date.now() + (resultado.parcial ? Math.min(30000, configuracao.tempoCache) : configuracao.tempoCache)
        })

        gravarCacheDisco(chaveCache, cache.get(chaveCache))
        return {
            ...resultado,
            cacheAtivo: false
        }

    } catch (error) {
        cache.delete(chaveCache)
        if (antigo && error.code === 'SERVICO_MAPAS_INDISPONIVEL') {
            const resultado = {...antigo.resultado, cacheDesatualizado:true}
            cache.set(chaveCache, {...antigo, promessa:Promise.resolve(resultado), expiraEm:Date.now()+30000})
            return {...resultado, cacheAtivo:true}
        }
        throw error
    }
}

// Função responsável por validar parâmetros, consultar e retornar redes de apoio próximas ordenadas por distância
const pesquisarProximas = async ({
    latitude,
    longitude,
    categoria = 'todas'
}) => {
    const lat = Number(latitude)
    const lon = Number(longitude)

    // --- Validar coordenadas ---

    if (
        !Number.isFinite(lat) ||
        lat < -90 ||
        lat > 90
    ) {
        throw criarErro(
            'LOCALIZACAO_INVALIDA',
            'Latitude invalida.'
        )
    }

    if (
        !Number.isFinite(lon) ||
        lon < -180 ||
        lon > 180
    ) {
        throw criarErro(
            'LOCALIZACAO_INVALIDA',
            'Longitude invalida.'
        )
    }

    // --- Validar categoria ---

    if (!CATEGORIAS_VALIDAS.includes(categoria)) {
        throw criarErro(
            'CATEGORIA_INVALIDA',
            'Categoria de rede de apoio invalida.'
        )
    }

    // --- Obter configurações e consultar Geoapify ---

    const configuracao = {...obterConfiguracao(), categoria}

    const consulta = await obterElementosComCache(
        lat,
        lon,
        configuracao
    )

    // --- Normalizar e classificar os resultados ---

    const vistos = new Set()
    const redes = []

    for (const elemento of consulta.elementos) {
        const rede = normalizarElemento(
            elemento,
            lat,
            lon,
            configuracao.raio
        )

        if (!rede) {
            continue
        }

        if (
            categoria !== 'todas' &&
            rede.categoria !== categoria
        ) {
            continue
        }

        const chave = `${rede.osm_tipo}:${rede.osm_id}`

        if (vistos.has(chave)) {
            continue
        }

        vistos.add(chave)
        redes.push(rede)
    }

    // --- Ordenar resultados pela distância ---

    redes.sort((a, b) => (
        a.distancia_metros - b.distancia_metros
    ))

    const totalEncontrado = redes.length

    const resultados = redes.slice(
        0,
        LIMITE_RESULTADOS
    )

    // --- Montar resposta padronizada do Bloom ---

    return {
        redes: resultados,

        filtros: {
            categoria,
            latitude: lat,
            longitude: lon,
            raio_metros: configuracao.raio
        },

        total: resultados.length,

        total_encontrado: totalEncontrado,

        resultados_limitados:
    totalEncontrado > LIMITE_RESULTADOS ||
        (
            categoria === 'todas'
                ? consulta.consultaAtingiuLimite
                : Boolean(
                    consulta.resultadosLimitadosPorCategoria?.[categoria]
                )
        ),

        fonte: consulta.fonte || 'Geoapify',
        servidor_overpass: consulta.servidorOverpass || null,
        resultados_parciais: Boolean(consulta.parcial),
        cache_desatualizado: Boolean(consulta.cacheDesatualizado),

        atribuicao: '© OpenStreetMap contributors',

        dados_temporarios: true,

        cache: consulta.cacheAtivo
    }
}

// ---| Export das Funções |---
module.exports = {
    RAIO_MAXIMO_METROS,

    CATEGORIAS,

    CATEGORIAS_VALIDAS,

    CATEGORIAS_GEOAPIFY,

    GRUPOS_CONSULTA,

    montarConsulta,

    calcularDistanciaMetros,

    classificarCategoria,

    normalizarCep,

    normalizarSite,

    montarEndereco,

    normalizarTipoOsm,

    obterCoordenadas,

    normalizarElemento,

    obterConfiguracao,

    pesquisarProximas,

    limparCache: () => cache.clear(),

    limparEstadoProvedor: () => {
        servicoIndisponivelAte = 0
        motivoIndisponibilidade = null
        overpass.limparEstado()
    },

    obterEstadoProvedor: () => motivoIndisponibilidade,

    obterEstadoConcorrencia: () => ({
        consultasAtivas,
        consultasNaFila: filaConsultas.length
    })
}