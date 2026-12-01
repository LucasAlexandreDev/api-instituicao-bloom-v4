/*****************************************************************************
 * Objective  : Arquivo DAO responsável por consultar, cadastrar, atualizar e excluir redes de apoio vinculadas à instituição no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import da Conexão e Módulos Auxiliares |---
const { fotoValida } = require('../../../service/geoapify/commonsService')
const conexao                      = require('../../database_config/knexConfig')
const { montarMetadadosPaginacao } = require('../../../utils/paginacao')

// ---| Constantes e Campos Públicos |---
const CAMPOS_REDE_PUBLICOS = [
    'id_rede_de_apoio',
    'nome',
    'categoria',
    'descricao',
    'telefone',
    'email',
    'url_site_ou_rede_social',
    'endereco',
    'cep',
    'latitude',
    'longitude', 'osm_tipo', 'osm_id', 'fonte_dados', 'avaliacao_media', 'total_avaliacoes'
]

// ---| Funções Auxiliares de Normalização |---

// Função auxiliar responsável por remover acentos e padronizar strings para comparação
const normalizarTexto = (valor) => String(valor || '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .trim()

// Função auxiliar responsável por formatar o CEP no padrão 00000-000
const normalizarCep = (cep) => {
    const numeros = String(cep || '').replace(/\D/g, '')
    return numeros.length === 8 ? `${numeros.slice(0, 5)}-${numeros.slice(5)}` : null
}

const erroMidia = mensagem => Object.assign(new Error(mensagem),{code:'DADOS_INVALIDOS'})
const validarMidias = async (dados,idInstituicao,tr) => {for(const campo of ['id_midia_thumb','id_midia_banner']){if(dados[campo]==null)continue;const m=await tr('tbl_midia').where({id:Number(dados[campo]),container:process.env.AZURE_STORAGE_CONTAINER || 'bloom-midias-instituicao',estado:'ativo',finalidade:'arquivo_institucional'}).first('blob_name','mime_type');if(!m||!/^image\//.test(m.mime_type)||!String(m.blob_name).startsWith(`inst_${idInstituicao}_`)||!/^[A-Za-z0-9._-]+$/.test(m.blob_name)||m.blob_name.includes('..')||m.blob_name.includes('_evidencia_'))throw erroMidia('Mídia inválida ou de outra instituição.');}}
const anexarMidias = async (r,idInstituicao,tr=conexao) => {if(!r)return r;const m=await tr('tbl_rede_de_apoio').where({id:r.id_rede_de_apoio}).first('id_midia_thumb','id_midia_banner','foto_commons');const base=String(process.env.PUBLIC_API_BASE_URL||`http://localhost:${process.env.PORT||8082}`).replace(/\/$/,'');const url=async id=>{if(!id)return null;const m=await tr('tbl_midia').where({id,container:process.env.AZURE_STORAGE_CONTAINER||'bloom-midias-instituicao',estado:'ativo',finalidade:'arquivo_institucional'}).first('blob_name','mime_type');if(!m||!/^image\//.test(m.mime_type)||!String(m.blob_name).startsWith(`inst_${idInstituicao}_`)||!/^[A-Za-z0-9._-]+$/.test(m.blob_name)||m.blob_name.includes('..')||m.blob_name.includes('_evidencia_'))return null;return `${base}/v1/bloom/instituicao/arquivos/${encodeURIComponent(m.blob_name)}`;};return {...r,...m,foto_commons:fotoValida(m?.foto_commons),foto_thumb_url:await url(m?.id_midia_thumb),banner_url:await url(m?.id_midia_banner)};}

// ---| Funções de Consulta de Categorias e Redes de Apoio |---

// Função responsável por listar todas as categorias de redes de apoio cadastradas
const listarCategorias = async (transacao = conexao) => {
    return transacao('tbl_categoria_rede_apoio')
        .select('id', 'nome')
        .orderBy('nome', 'asc')
}

// Função responsável por localizar uma categoria de rede de apoio a partir do seu nome normalizado
const buscarCategoriaPorNome = async (nomeCategoria, transacao = conexao) => {
    const categorias         = await listarCategorias(transacao)
    const categoriaInformada = normalizarTexto(nomeCategoria).replace(/_/g, ' ')

    return categorias.find((item) => normalizarTexto(item.nome) === categoriaInformada) || null
}

// Função responsável por listar as redes de apoio da instituição com filtro opcional por categoria e paginação
const listar = async (idInstituicao, paginacao = { page: 1, limit: 50, offset: 0 }, nomeCategoria = null) => {
    const consulta = conexao('vw_catalogo_redes_apoio')
        .where({ id_instituicao: idInstituicao })
        .select(CAMPOS_REDE_PUBLICOS)

    if (nomeCategoria !== null) consulta.andWhere({ categoria: nomeCategoria })

    const total = await consulta
        .clone()
        .clearSelect()
        .clearOrder()
        .count({ total: '*' })
        .first()

    const registros = await consulta
        .clone()
        .orderBy('id_rede_de_apoio', 'desc')
        .limit(paginacao.limit)
        .offset(paginacao.offset)

    return {
        registros : await Promise.all(registros.map(r=>anexarMidias(r,idInstituicao))),
        paginacao : montarMetadadosPaginacao(paginacao.page, paginacao.limit, total.total)
    }
}

// Função responsável por consultar os detalhes públicos de uma rede de apoio específica da instituição
const obter = async (idRede, idInstituicao, transacao = conexao) => {
    const rede = await transacao('vw_catalogo_redes_apoio')
        .where({
            id_rede_de_apoio : idRede,
            id_instituicao   : idInstituicao
        })
        .select(CAMPOS_REDE_PUBLICOS)
        .first()
    return anexarMidias(rede,idInstituicao,transacao)
}

// ---| Funções de Persistência, Atualização e Exclusão |---

// Função responsável por cadastrar uma nova rede de apoio (manual ou OpenStreetMap) e vinculá-la à instituição
const criar = async (dados, idInstituicao, idCategoria) => conexao.transaction(async (transacao) => {
    await validarMidias(dados,idInstituicao,transacao);
    const possuiOrigemOsm = Boolean(dados.osm_tipo && dados.osm_id)

    if (possuiOrigemOsm) {
        const existente = await transacao('tbl_rede_de_apoio')
            .where({
                osm_tipo : dados.osm_tipo,
                osm_id   : dados.osm_id
            })
            .first('id')

        if (existente) {
            const erro = new Error('Este estabelecimento do OpenStreetMap ja foi cadastrado.')
            erro.code  = 'ER_DUP_ENTRY'
            throw erro
        }
    }

    const [idRede] = await transacao('tbl_rede_de_apoio').insert({
        id_midia_thumb          : dados.id_midia_thumb ?? null,
        id_midia_banner         : dados.id_midia_banner ?? null,
        nome                    : dados.nome.trim(),
        descricao               : String(dados.descricao || '').trim(),
        telefone                : String(dados.telefone || '').trim(),
        email                   : dados.email || null,
        latitude                : dados.latitude  === undefined || dados.latitude  === null || dados.latitude  === '' ? null : Number(dados.latitude),
        longitude               : dados.longitude === undefined || dados.longitude === null || dados.longitude === '' ? null : Number(dados.longitude),
        osm_tipo                : possuiOrigemOsm ? dados.osm_tipo         : null,
        osm_id                  : possuiOrigemOsm ? Number(dados.osm_id)   : null,
        fonte_dados             : possuiOrigemOsm ? 'openstreetmap'        : 'manual',
        url_site_ou_rede_social : dados.url_site_ou_rede_social || null,
        endereco                : dados.endereco.trim(),
        cep                     : normalizarCep(dados.cep) || '',
        foto_commons            : dados.foto_commons ? JSON.stringify(dados.foto_commons) : null,
        id_categoria_rede_apoio : Number(idCategoria)
    })

    await transacao('tbl_instituicao_rede_apoio').insert({
        id_instituicao   : idInstituicao,
        id_rede_de_apoio : idRede
    })

    return idRede
})

// Função responsável por atualizar os dados cadastrais, categoria ou referência OpenStreetMap de uma rede de apoio
const atualizar = async (idRede, dados, idInstituicao, idCategoria = undefined) => conexao.transaction(async (transacao) => {
    const vinculo = await transacao('tbl_instituicao_rede_apoio')
        .where({
            id_rede_de_apoio : idRede,
            id_instituicao   : idInstituicao
        })
        .first('id')

    if (!vinculo) return false
    if (dados.id_midia_thumb !== undefined || dados.id_midia_banner !== undefined) {const links=await transacao('tbl_instituicao_rede_apoio').where({id_rede_de_apoio:idRede}).count({total:'*'}).first();if(Number(links.total)>1)throw erroMidia('Rede compartilhada; edição de mídias indisponível.');await validarMidias(dados,idInstituicao,transacao);}

    const campos = {}
    for (const campo of [
        'id_midia_thumb',
        'id_midia_banner',
        'nome',
        'descricao',
        'telefone',
        'email',
        'latitude',
        'longitude',
        'url_site_ou_rede_social',
        'endereco',
        'cep'
    ]) {
        if (dados[campo] !== undefined) campos[campo] = dados[campo]
    }

    if (campos.nome      !== undefined) campos.nome      = campos.nome.trim()
    if (campos.descricao !== undefined) campos.descricao = String(campos.descricao || '').trim()
    if (campos.telefone  !== undefined) campos.telefone  = String(campos.telefone || '').trim()
    if (campos.endereco  !== undefined) campos.endereco  = campos.endereco.trim()
    if (campos.cep       !== undefined) campos.cep       = normalizarCep(campos.cep) || ''
    if (campos.latitude  !== undefined) campos.latitude  = campos.latitude  === null || campos.latitude  === '' ? null : Number(campos.latitude)
    if (campos.longitude !== undefined) campos.longitude = campos.longitude === null || campos.longitude === '' ? null : Number(campos.longitude)
    if (campos.email     !== undefined && campos.email === '')                                       campos.email                   = null
    if (campos.url_site_ou_rede_social !== undefined && campos.url_site_ou_rede_social === '')       campos.url_site_ou_rede_social = null
    if (idCategoria      !== undefined) campos.id_categoria_rede_apoio = Number(idCategoria)

    const alterouIdentificadorOsm = dados.osm_tipo !== undefined || dados.osm_id !== undefined
    if (alterouIdentificadorOsm) {
        const osmTipo = dados.osm_tipo || null
        const osmId   = dados.osm_id === undefined || dados.osm_id === null ? null : Number(dados.osm_id)

        if (osmTipo && osmId) {
            const duplicado = await transacao('tbl_rede_de_apoio')
                .where({
                    osm_tipo : osmTipo,
                    osm_id   : osmId
                })
                .whereNot({ id: idRede })
                .first('id')

            if (duplicado) {
                const erro = new Error('Este estabelecimento do OpenStreetMap ja foi cadastrado.')
                erro.code  = 'ER_DUP_ENTRY'
                throw erro
            }
        }

        campos.osm_tipo    = osmTipo
        campos.osm_id      = osmId
        campos.fonte_dados = osmTipo && osmId ? 'openstreetmap' : 'manual'
    }

    if (dados.foto_commons !== undefined) campos.foto_commons = dados.foto_commons ? JSON.stringify(dados.foto_commons) : null
    if (Object.keys(campos).length) {
        await transacao('tbl_rede_de_apoio')
            .where({ id: idRede })
            .update(campos)
    }

    return true
})

// Função responsável por remover o vínculo institucional e excluir o cadastro da rede de apoio
const excluir = async (idRede, idInstituicao) => conexao.transaction(async (transacao) => {
    const vinculo = await transacao('tbl_instituicao_rede_apoio')
        .where({
            id_rede_de_apoio : idRede,
            id_instituicao   : idInstituicao
        })
        .first('id')

    if (!vinculo) return false

    await transacao('tbl_instituicao_rede_apoio')
        .where({ id: vinculo.id })
        .del()

    await transacao('tbl_rede_de_apoio')
        .where({ id: idRede })
        .del()

    return true
})

// ---| Export das Funções |---
module.exports = {
    listarCategorias,
    buscarCategoriaPorNome,
    listar,
    obter,
    criar,
    atualizar,
    excluir
}