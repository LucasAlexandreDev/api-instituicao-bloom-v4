// Apenas referências explícitas de um arquivo Wikimedia Commons. Nunca busca fotos aleatórias por proximidade.
const normalizarArquivo = valor => {
    if (typeof valor !== 'string') return null
    let texto = valor.trim()
    if (texto.startsWith('https://commons.wikimedia.org/wiki/')) {
        try { texto = decodeURIComponent(new URL(texto).pathname.slice(6)) } catch { return null }
    }
    texto = texto.replace(/_/g, ' ')
    if (!/^File:[^#?<>|\\/\x00-\x1f]{1,230}\.(?:jpe?g|png|webp)$/i.test(texto)) return null
    return 'File:' + texto.slice(5)
}
const arquivoDasTags = tags => normalizarArquivo(tags?.wikimedia_commons) || normalizarArquivo(tags?.image)
const urlSegura = (valor, host) => {
    try { const u = new URL(valor); return u.protocol === 'https:' && u.hostname === host && !u.username && !u.password && !u.port ? u.href : null } catch { return null }
}
const texto = v => String(v || '').replace(/<[^>]*>/g, ' ').replace(/&amp;/g, '&').replace(/&quot;/g, '"').replace(/&#39;/g, "'").replace(/&nbsp;/g, ' ').replace(/\s+/g, ' ').trim().slice(0, 500)
const fotoValida = foto => {
    if (typeof foto === 'string') { try { foto = JSON.parse(foto) } catch { return null } }
    if (!foto || !normalizarArquivo(foto.arquivo) || !urlSegura(foto.url, 'upload.wikimedia.org') || !urlSegura(foto.pagina, 'commons.wikimedia.org') || !urlSegura(foto.licenca_url, 'creativecommons.org') || typeof foto.autor!=='string' || !foto.autor || typeof foto.licenca!=='string' || !foto.licenca) return null
    return foto
}
const consultarFoto = async arquivo => {
    arquivo = normalizarArquivo(arquivo)
    if (!arquivo) return null
    try {
        const params = new URLSearchParams({action:'query', format:'json', formatversion:'2', titles:arquivo, redirects:'1', prop:'imageinfo', iiprop:'url|mime|extmetadata', iiurlwidth:'960'})
        const r = await fetch('https://commons.wikimedia.org/w/api.php?' + params, {headers:{Accept:'application/json','User-Agent':'Bloom-TCC/1.0 (Wikimedia image metadata lookup)'},signal:AbortSignal.timeout(6000),redirect:'error'})
        if (!r.ok) return null
        const pagina = (await r.json()).query?.pages?.[0]
        const info = pagina?.imageinfo?.[0]; const m = info?.extmetadata || {}
        if (!info || !['image/jpeg','image/png','image/webp'].includes(info.mime)) return null
        const licenca_url = urlSegura(String(m.LicenseUrl?.value || '').replace(/^http:/,'https:'),'creativecommons.org')
        // Apenas CC BY, CC BY-SA ou CC0 identificadas; não inventa autor/licença.
        if (!licenca_url || !/^https:\/\/creativecommons\.org\/(?:licenses\/by(?:-sa)?\/|publicdomain\/zero\/)\d+(?:\.\d+)?\//.test(licenca_url)) return null
        const autor = texto(m.Artist?.value || m.Credit?.value)
        const licenca = texto(m.LicenseShortName?.value)
        if (!autor || !licenca) return null
        return fotoValida({arquivo:normalizarArquivo(pagina.title)||arquivo,url:urlSegura(info.thumburl || info.url,'upload.wikimedia.org'),pagina:urlSegura(info.descriptionurl,'commons.wikimedia.org'),autor,licenca,licenca_url})
    } catch { return null }
}
// Geoapify nem sempre inclui todos os atributos OSM; consulte somente o elemento selecionado.
const consultarArquivoOsm = async (tipo,id) => {
    if (!['node','way','relation'].includes(tipo) || !Number.isSafeInteger(Number(id)) || Number(id)<=0) return null
    try {
        const r=await fetch(`https://api.openstreetmap.org/api/0.6/${tipo}/${Number(id)}.json`,{headers:{Accept:'application/json','User-Agent':'Bloom-TCC/1.0 (selected place metadata)'},signal:AbortSignal.timeout(5000),redirect:'error'})
        if(!r.ok)return null
        const elemento=(await r.json()).elements?.find(e=>e.type===tipo&&Number(e.id)===Number(id))
        return arquivoDasTags(elemento?.tags)
    } catch { return null }
}
module.exports = {normalizarArquivo, arquivoDasTags, consultarFoto, fotoValida, consultarArquivoOsm}
