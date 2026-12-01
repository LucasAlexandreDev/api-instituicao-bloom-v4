/*****************************************************************************
 * Objective  : Armazenar e consultar mídias institucionais no Azure Blob Storage e registrar seus metadados em tbl_midia no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 4.0
*****************************************************************************/

// ---| Import de Bibliotecas e Módulos Auxiliares |---
const crypto = require('crypto')
const path   = require('path')
const conexao = require('../../model/database_config/knexConfig')

// ---| Estado do Container e Funções Internas de Validação |---
let containerPromise = null

// Função responsável por inicializar e reutilizar a conexão com o container institucional do Azure Blob Storage
const obterContainer = async () => {
    const connectionString = process.env.AZURE_STORAGE_CONNECTION_STRING
    if (!connectionString) {
        const error = new Error('Armazenamento Azure nao configurado')
        error.code = 'CONFIGURACAO_AUSENTE'
        throw error
    }

    if (!containerPromise) {
        const { BlobServiceClient } = require('@azure/storage-blob')
        const client = BlobServiceClient.fromConnectionString(connectionString)
        const nomeContainer = process.env.AZURE_STORAGE_CONTAINER || 'bloom-midias-instituicao'
        const container = client.getContainerClient(nomeContainer)
        containerPromise = container.createIfNotExists().then(() => container).catch((error) => {
            containerPromise = null
            throw error
        })
    }

    return containerPromise
}

// Função responsável por conferir a assinatura binária do arquivo sem confiar apenas na extensão ou no MIME informado
const identificarTipoArquivo = (arquivo) => {
    const extensao = path.extname(arquivo.originalname || '').toLowerCase()
    const buffer = arquivo.buffer
    if (!buffer || !Buffer.isBuffer(buffer) || buffer.length === 0) return null

    const assinaturas = {
        '.jpg': buffer.length >= 3 && buffer[0] === 0xff && buffer[1] === 0xd8 && buffer[2] === 0xff,
        '.jpeg': buffer.length >= 3 && buffer[0] === 0xff && buffer[1] === 0xd8 && buffer[2] === 0xff,
        '.png': buffer.length >= 8 && buffer.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a])),
        '.webp': buffer.length >= 12 && buffer.toString('ascii', 0, 4) === 'RIFF' && buffer.toString('ascii', 8, 12) === 'WEBP',
        '.gif': buffer.length >= 6 && ['GIF87a', 'GIF89a'].includes(buffer.toString('ascii', 0, 6))
    }

    if (!Object.prototype.hasOwnProperty.call(assinaturas, extensao) || !assinaturas[extensao]) return null
    return { '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.png': 'image/png', '.webp': 'image/webp', '.gif': 'image/gif' }[extensao]
}

// Função responsável por validar o conteúdo real da imagem e o limite máximo configurado
const validarArquivo = (arquivo) => {
    const tipo = identificarTipoArquivo(arquivo)
    if (!tipo) {
        const error = new Error('O conteudo do arquivo nao corresponde a uma imagem permitida')
        error.code = 'ARQUIVO_INVALIDO'
        throw error
    }

    const limite = Number(process.env.UPLOAD_MAX_FILE_MB || 15) * 1024 * 1024
    if (arquivo.size > limite) {
        const error = new Error('O arquivo excede o tamanho permitido')
        error.code = 'LIMITE_ARQUIVO'
        throw error
    }

    return tipo
}

// Função responsável por garantir que o nome do arquivo pertence à instituição e não contém path traversal
const nomePertenceAInstituicao = (idInstituicao, nomeArquivo) => {
    const nome = String(nomeArquivo || '')
    return nome.startsWith(`inst_${idInstituicao}_`) && nome === path.basename(nome) && !nome.includes('..') && !nome.includes('/') && !nome.includes('\\')
}

// Função responsável por validar se uma mídia pertence à instituição e foi criada para o tipo de ícone solicitado
const buscarMidiaIcone = async (idMidia, idInstituicao, recurso, transacao = conexao) => {
    if (!Number.isInteger(Number(idMidia)) || Number(idMidia) <= 0) return null

    const nomeContainer = process.env.AZURE_STORAGE_CONTAINER || 'bloom-midias-instituicao'
    const midia = await transacao('tbl_midia')
        .where({
            id          : Number(idMidia),
            container   : nomeContainer,
            finalidade  : `icone_${recurso}`,
            estado      : 'ativo'
        })
        .first('id', 'blob_name', 'nome_original', 'mime_type', 'tamanho_bytes', 'visibilidade', 'estado')

    return midia && nomePertenceAInstituicao(idInstituicao, midia.blob_name) ? midia : null
}

// Função responsável por registrar o arquivo no Azure e seus metadados em tbl_midia
const enviarArquivo = async (idInstituicao, idUsuario, arquivo, finalidade = 'arquivo_institucional') => {
    const tipo = validarArquivo(arquivo)
    const container = await obterContainer()
    const nomeContainer = container.containerName || process.env.AZURE_STORAGE_CONTAINER || 'bloom-midias-instituicao'
    const extensao = path.extname(arquivo.originalname || '').toLowerCase()
    const nomeArquivo = `inst_${idInstituicao}_${crypto.randomUUID()}${extensao}`
    const blob = container.getBlockBlobClient(nomeArquivo)

    await blob.uploadData(arquivo.buffer, { blobHTTPHeaders: { blobContentType: tipo } })

    try {
        const [idMidia] = await conexao('tbl_midia').insert({
            provedor      : 'azure_blob',
            container     : nomeContainer,
            blob_name     : nomeArquivo,
            nome_original : String(arquivo.originalname || 'imagem').slice(0, 255),
            mime_type     : tipo,
            tamanho_bytes : Number(arquivo.size || arquivo.buffer.length),
            hash_sha256   : crypto.createHash('sha256').update(arquivo.buffer).digest('hex'),
            finalidade    : String(finalidade).slice(0, 50),
            visibilidade  : 'privada',
            estado        : 'ativo',
            criado_por    : Number(idUsuario) || null
        })

        const base = String(process.env.PUBLIC_API_BASE_URL || `http://localhost:${process.env.PORT || 8082}`).replace(/\/$/, '')
        return {
            id_midia      : Number(idMidia),
            nome_arquivo  : nomeArquivo,
            nome_original : String(arquivo.originalname || 'imagem').slice(0, 255),
            url           : `${base}/v1/bloom/instituicao/arquivos/${encodeURIComponent(nomeArquivo)}`,
            tipo,
            tamanho       : Number(arquivo.size || arquivo.buffer.length)
        }
    } catch (error) {
        await blob.deleteIfExists().catch(() => null)
        throw error
    }
}

// Função responsável por anexar às respostas os dados básicos e a URL autenticada da imagem relacionada
const anexarMidiasIcone = async (registros, idInstituicao, recurso) => {
    if (!Array.isArray(registros) || !registros.length) return registros

    const ids = [...new Set(registros.map((item) => Number(item.id_midia_icone)).filter((id) => Number.isInteger(id) && id > 0))]
    if (!ids.length) return registros.map((item) => ({ ...item, url_midia_icone: null, midia_icone: null }))

    const finalidade = recurso ? `icone_${recurso}` : null
    const consulta = conexao('tbl_midia')
        .whereIn('id', ids)
        .where({
            container : process.env.AZURE_STORAGE_CONTAINER || 'bloom-midias-instituicao',
            estado    : 'ativo'
        })
    if (finalidade) consulta.andWhere({ finalidade })

    const midias = await consulta.select('id', 'blob_name', 'nome_original', 'mime_type', 'tamanho_bytes')
    const base = String(process.env.PUBLIC_API_BASE_URL || `http://localhost:${process.env.PORT || 8082}`).replace(/\/$/, '')
    const porId = new Map(midias
        .filter((midia) => nomePertenceAInstituicao(idInstituicao, midia.blob_name))
        .map((midia) => [Number(midia.id), {
            id_midia      : Number(midia.id),
            nome_original : midia.nome_original,
            mime_type     : midia.mime_type,
            tamanho_bytes : Number(midia.tamanho_bytes),
            url           : `${base}/v1/bloom/instituicao/arquivos/${encodeURIComponent(midia.blob_name)}`
        }]))

    return registros.map((item) => {
        const midia = porId.get(Number(item.id_midia_icone)) || null
        return {
            ...item,
            url_midia_icone : midia ? midia.url : null,
            midia_icone     : midia
        }
    })
}

// Função responsável por verificar se a mídia ainda está vinculada antes de remover o blob e seus metadados
const removerMidiaSeNaoVinculada = async (idMidia) => {
    return conexao.transaction(async (transacao) => {
        const midia = await transacao('tbl_midia').where({ id: Number(idMidia) }).first('id', 'container', 'blob_name')
        if (!midia) return false

        // Consulta as FKs registradas no próprio MySQL para evitar apagar uma mídia ainda usada
        // por qualquer módulo (curso, sala, denúncia, evento, notificação, chatbot etc.).
        const referencias = await transacao('information_schema.KEY_COLUMN_USAGE')
            .select('TABLE_NAME as tabela', 'COLUMN_NAME as coluna')
            .where({
                TABLE_SCHEMA           : process.env.DB_NAME || 'db_senai_bloom',
                REFERENCED_TABLE_NAME  : 'tbl_midia',
                REFERENCED_COLUMN_NAME : 'id'
            })

        for (const referencia of referencias) {
            if (!/^[A-Za-z0-9_]+$/.test(referencia.tabela) || !/^[A-Za-z0-9_]+$/.test(referencia.coluna)) continue
            const vinculada = await transacao(referencia.tabela)
                .where(referencia.coluna, Number(idMidia))
                .first()
            if (vinculada) return false
        }

        const container = await obterContainer()
        await container.getBlockBlobClient(midia.blob_name).deleteIfExists()
        await transacao('tbl_midia').where({ id: Number(idMidia) }).del()
        return true
    })
}

// Função responsável por consultar os metadados de um arquivo institucional já registrado em tbl_midia
const obterMetadadosArquivo = async (idInstituicao, nomeArquivo) => {
    if (!nomePertenceAInstituicao(idInstituicao, nomeArquivo)) return null

    const nomeContainer = process.env.AZURE_STORAGE_CONTAINER || 'bloom-midias-instituicao'
    const midia = await conexao('tbl_midia')
        .where({ container: nomeContainer, blob_name: nomeArquivo, estado: 'ativo' })
        .first('id', 'nome_original', 'mime_type', 'tamanho_bytes', 'finalidade', 'criado_em')

    const container = await obterContainer()
    const blob = container.getBlockBlobClient(nomeArquivo)

    try {
        const propriedades = await blob.getProperties()
        return {
            id_midia      : midia ? Number(midia.id) : null,
            nome_arquivo  : nomeArquivo,
            nome_original : midia ? midia.nome_original : path.basename(nomeArquivo),
            tipo          : propriedades.contentType || (midia && midia.mime_type) || 'application/octet-stream',
            tamanho_bytes : Number(propriedades.contentLength || (midia && midia.tamanho_bytes) || 0),
            finalidade    : midia ? midia.finalidade : 'arquivo_legado_sem_metadados',
            criado_em     : midia ? midia.criado_em || null : null,
            atualizado_em : propriedades.lastModified || null
        }
    } catch (error) {
        if (error.statusCode === 404 || error.code === 'BlobNotFound') return null
        throw error
    }
}

// Função responsável por remover um arquivo apenas quando ele não estiver vinculado a nenhum recurso
const removerArquivo = async (idInstituicao, nomeArquivo) => {
    const midia = await conexao('tbl_midia')
        .where({
            container : process.env.AZURE_STORAGE_CONTAINER || 'bloom-midias-instituicao',
            blob_name : nomeArquivo
        })
        .first('id')

    if (!midia || !nomePertenceAInstituicao(idInstituicao, nomeArquivo)) return false
    return removerMidiaSeNaoVinculada(midia.id)
}

// Função responsável por obter as propriedades e o stream de leitura de um arquivo institucional registrado
const obterArquivo = async (idInstituicao, nomeArquivo) => {
    if (!nomePertenceAInstituicao(idInstituicao, nomeArquivo)) {
        const error = new Error('Arquivo nao pertence a instituicao')
        error.code = 'ARQUIVO_NAO_ENCONTRADO'
        throw error
    }

    const metadados = await obterMetadadosArquivo(idInstituicao, nomeArquivo)
    if (!metadados) {
        const error = new Error('Arquivo nao encontrado')
        error.code = 'ARQUIVO_NAO_ENCONTRADO'
        throw error
    }

    const container = await obterContainer()
    const blob = container.getBlockBlobClient(nomeArquivo)
    const propriedades = await blob.getProperties()
    const download = await blob.download()
    return { propriedades, stream: download.readableStreamBody }
}

// ---| Export das Funções |---
module.exports = {
    obterContainer,
    identificarTipoArquivo,
    validarArquivo,
    nomePertenceAInstituicao,
    buscarMidiaIcone,
    enviarArquivo,
    anexarMidiasIcone,
    removerMidiaSeNaoVinculada,
    obterMetadadosArquivo,
    removerArquivo,
    obterArquivo
}
