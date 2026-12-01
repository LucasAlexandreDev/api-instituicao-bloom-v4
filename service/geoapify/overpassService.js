// Alternativa OSM para indisponibilidade técnica do Geoapify.
const ENDPOINTS = [
    'https://maps.mail.ru/osm/tools/overpass/api/interpreter',
    'https://overpass.private.coffee/api/interpreter',
    'https://overpass-api.de/api/interpreter'
]
const emEsperaAte = new Map()
const numero = (nome, padrao, min, max) => {
    const n = Number(process.env[nome] || padrao)
    if (!Number.isSafeInteger(n) || n < min || n > max) throw erro(`Configuracao invalida: ${nome}`, 400)
    return n
}
const endpoints = () => {
    const urls = [process.env.OVERPASS_API_URL || ENDPOINTS[0], ...(process.env.OVERPASS_FALLBACK_URLS ?? ENDPOINTS.slice(1).join(',')).split(',')].map(x=>x.trim()).filter(Boolean)
    if (urls.some(x=>!ENDPOINTS.includes(x))) throw erro('Servidor Overpass nao autorizado na configuracao',400)
    return [...new Set(urls)]
}
let ativo = false
const erro = (mensagem, statusCode = 503) => Object.assign(new Error(mensagem), {code:'SERVICO_MAPAS_INDISPONIVEL',statusCode})

const montarConsulta = (lat, lon, raio, categoria = "todas", timeout = 15) => {
    if (![lat,lon,raio].every(Number.isFinite) || Math.abs(lat)>90 || Math.abs(lon)>180 || raio<100 || raio>50000) throw erro('Localizacao invalida',400)
    const area = `(around:${Math.min(raio,15000)},${lat},${lon})`
    let filtros = [
        '["healthcare"]',
        '["amenity"~"^(hospital|clinic|doctors|dentist|pharmacy|police|social_facility)$"]',
        '["social_facility"]',
        '["office"~"^(social_worker|charity|ngo|government|lawyer)$"]["name"~"CAPS|CRAS|CREAS|conselho tutelar|defensoria|delegacia|pol[ií]cia|assist[eê]ncia social|psicolog|psiquiatr|sa[uú]de mental|promotoria|minist[eé]rio p[uú]blico",i]',
        '["name"~"^(CAPS|CRAS|CREAS)( |$)|centro de aten[cç][aã]o psicossocial|conselho tutelar|centro de refer[eê]ncia de assist[eê]ncia social",i]'
    ]
    if (categoria === 'saude_mental') filtros = [
        '["healthcare"~"^(mental_health|psychotherapist|psychologist|psychiatrist|counselling)$"]',
        '["healthcare:speciality"~"psychiatr|psycholog|psychotherap|mental_health",i]',
        '["healthcare:specialty"~"psychiatr|psycholog|psychotherap|mental_health",i]',
        '["name"~"CAPS|centro de aten[cç][aã]o psicossocial|psicolog|psiquiatr|sa[uú]de mental|psicoterap",i]'
    ]
    if (categoria === 'saude') filtros = ['["healthcare"]','["amenity"~"^(hospital|clinic|doctors|dentist|pharmacy)$"]']
    if (categoria === 'protecao') filtros = ['["amenity"="police"]','["name"~"conselho tutelar|defensoria|delegacia|pol[ií]cia|guarda municipal|promotoria|minist[eé]rio p[uú]blico",i]']
    if (categoria === 'assistencia_social') filtros = ['["social_facility"]','["office"="social_worker"]','["name"~"CRAS|CREAS|assist[eê]ncia social",i]']
    return `[out:json][timeout:${timeout}][maxsize:33554432];(${filtros.map(f=>`nwr${f}${area};`).join('')});out center 501;`
}
const converter = elemento => {
    const tags = elemento?.tags || {}
    const lat = elemento?.lat ?? elemento?.center?.lat
    const lon = elemento?.lon ?? elemento?.center?.lon
    if (!['node','way','relation'].includes(elemento?.type) || !Number.isSafeInteger(elemento.id) || elemento.id<=0 || !Number.isFinite(lat) || !Number.isFinite(lon) || Math.abs(lat)>90 || Math.abs(lon)>180) return null
    return {type:'Feature',geometry:{type:'Point',coordinates:[lon,lat]},properties:{name:tags.name || tags['name:pt'],lat,lon,datasource:{raw:{...tags,osm_type:elemento.type,osm_id:elemento.id}},categories:[]}}
}
const consultar = async (lat,lon,raio,categoria) => {
    const urls = endpoints()
    const timeout = numero('OVERPASS_TIMEOUT_MS',20000,5000,60000)
    const total = numero('OVERPASS_TOTAL_TIMEOUT_MS',45000,5000,120000)
    const consulta = montarConsulta(lat,lon,raio,categoria,Math.max(1,Math.min(15,Math.floor(timeout/1000)-2)))
    if (ativo) throw erro('Overpass ja possui consulta em andamento.')
    ativo=true
    const prazo=Date.now()+total
    const falhas=[]
    try {
        for (const endpoint of urls) {
            const restante=prazo-Date.now()
            if (restante<=0) break
            if (Date.now()<(emEsperaAte.get(endpoint)||0)) {falhas.push(`${new URL(endpoint).hostname}: em espera`);continue}
            const servidor=new URL(endpoint).hostname
            console.info('[Bloom][Overpass][TENTATIVA]',{servidor,categoria})
            try {
                // GET reproduz o teste bem-sucedido no navegador; nenhuma chave e enviada.
                const url=new URL(endpoint)
                url.searchParams.set('data',consulta)
                const r=await fetch(url,{method:'GET',headers:{Accept:'application/json','User-Agent':'Bloom-TCC/1.0 (pesquisa de redes de apoio)'},redirect:'error',signal:AbortSignal.timeout(Math.min(timeout,restante))})
                if (!r.ok) throw erro(`HTTP ${r.status}`,r.status)
                const dados=await r.json()
                if (!Array.isArray(dados?.elements) || dados.remark) throw erro('resposta incompleta ou invalida')
                emEsperaAte.delete(endpoint)
                console.info('[Bloom][Overpass][SUCESSO]',{servidor,total:dados.elements.length})
                return {elementos:dados.elements.slice(0,500).map(converter).filter(Boolean),limitado:dados.elements.length>=501 || raio>15000,servidor}
            } catch(e) {
                emEsperaAte.set(endpoint,Date.now()+30000)
                const motivo=['TimeoutError','AbortError'].includes(e.name)?'tempo limite excedido':e.statusCode?e.message:(e.cause?.code||e.name||'falha de rede')
                falhas.push(`${servidor}: ${motivo}`)
                console.warn('[Bloom][Overpass][FALHA]',{servidor,motivo})
            }
        }
        throw erro(`Consulta alternativa OpenStreetMap indisponivel: ${falhas.join('; ') || 'prazo total excedido'}`)
    } finally {ativo=false}
}
module.exports={consultar,montarConsulta,converter,limparEstado:()=>emEsperaAte.clear()}
