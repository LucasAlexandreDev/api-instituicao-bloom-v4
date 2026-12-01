/*****************************************************************************
 * Objective  : Armazenar e remover evidências de denúncias no Azure Blob Storage no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import dos Services e Módulos Auxiliares |---
const crypto               = require('crypto')
const path                 = require('path')
const armazenamentoService = require('./armazenamentoService')
const conexao               = require('../../model/database_config/knexConfig')

// ---| Constantes e Funções de Evidências |---

const TIPOS = {
    '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.png': 'image/png', '.webp': 'image/webp',
    '.gif': 'image/gif', '.pdf': 'application/pdf', '.mp4': 'video/mp4', '.mp3': 'audio/mpeg',
    '.m4a': 'audio/mp4', '.wav': 'audio/wav'
}

// Função responsável por validar extensão, MIME e assinatura binária antes de gravar a evidência
const validar = (arquivo) => {
    const extensao = path.extname(arquivo.originalname || '').toLowerCase()
    const tipo = TIPOS[extensao]
    if (!tipo || String(arquivo.mimetype || '').toLowerCase() !== tipo) {
        const error = new Error('Formato de evidencia nao permitido.')
        error.code = 'ARQUIVO_INVALIDO'
        throw error
    }
    const limite = Number(process.env.UPLOAD_MAX_FILE_MB || 15) * 1024 * 1024
    if (!arquivo.buffer || arquivo.buffer.length === 0 || arquivo.size > limite) {
        const error = new Error('Evidencia vazia ou acima do tamanho permitido.')
        error.code = 'LIMITE_ARQUIVO'
        throw error
    }
    const buffer = arquivo.buffer
    const assinaturaValida = {
        '.jpg': buffer.length >= 3 && buffer[0] === 0xff && buffer[1] === 0xd8 && buffer[2] === 0xff,
        '.jpeg': buffer.length >= 3 && buffer[0] === 0xff && buffer[1] === 0xd8 && buffer[2] === 0xff,
        '.png': buffer.length >= 8 && buffer.subarray(0, 8).equals(Buffer.from([0x89,0x50,0x4e,0x47,0x0d,0x0a,0x1a,0x0a])),
        '.webp': buffer.length >= 12 && buffer.toString('ascii', 0, 4) === 'RIFF' && buffer.toString('ascii', 8, 12) === 'WEBP',
        '.gif': buffer.length >= 6 && ['GIF87a', 'GIF89a'].includes(buffer.toString('ascii', 0, 6)),
        '.pdf': buffer.length >= 5 && buffer.toString('ascii', 0, 5) === '%PDF-',
        '.mp4': buffer.length >= 12 && buffer.toString('ascii', 4, 8) === 'ftyp',
        '.mp3': buffer.length >= 3 && (buffer.toString('ascii', 0, 3) === 'ID3' || (buffer[0] === 0xff && (buffer[1] & 0xe0) === 0xe0)),
        '.m4a': buffer.length >= 12 && buffer.toString('ascii', 4, 8) === 'ftyp',
        '.wav': buffer.length >= 12 && buffer.toString('ascii', 0, 4) === 'RIFF' && buffer.toString('ascii', 8, 12) === 'WAVE'
    }[extensao]
    if (!assinaturaValida) {
        const error = new Error('A assinatura do arquivo nao corresponde ao formato informado.')
        error.code = 'ARQUIVO_INVALIDO'
        throw error
    }
    return { extensao, tipo }
}

// Função responsável por validar, gerar nome único e enviar a evidência de denúncia para o Azure
const enviar = async (idInstituicao, arquivo) => {
    const { extensao, tipo } = validar(arquivo)
    const container = await armazenamentoService.obterContainer()
    const nomeArquivo = `inst_${idInstituicao}_evidencia_${crypto.randomUUID()}${extensao}`
    const blob = container.getBlockBlobClient(nomeArquivo)
    await blob.uploadData(arquivo.buffer, { blobHTTPHeaders: { blobContentType: tipo, blobCacheControl: 'private, max-age=0' } })

    try {
        const [idMidia] = await conexao('tbl_midia').insert({
            provedor      : 'azure_blob',
            container     : container.containerName || process.env.AZURE_STORAGE_CONTAINER || 'bloom-midias-instituicao',
            blob_name     : nomeArquivo,
            nome_original : String(arquivo.originalname || 'evidencia').slice(0, 255),
            mime_type     : tipo,
            tamanho_bytes : Number(arquivo.size || arquivo.buffer.length),
            hash_sha256   : crypto.createHash('sha256').update(arquivo.buffer).digest('hex'),
            finalidade    : 'evidencia_denuncia',
            visibilidade  : 'privada',
            estado        : 'ativo',
            criado_por    : null
        })

        const base = String(process.env.PUBLIC_API_BASE_URL || `http://localhost:${process.env.PORT || 8082}`).replace(/\/$/, '')
        return {
            id_midia     : Number(idMidia),
            nome_arquivo : nomeArquivo,
            url          : `${base}/v1/bloom/instituicao/arquivos/${encodeURIComponent(nomeArquivo)}`,
            tipo,
            tamanho      : arquivo.size
        }
    } catch (error) {
        await blob.deleteIfExists().catch(() => null)
        throw error
    }
}

// Função responsável por remover uma evidência da instituição do armazenamento
const remover = async (idInstituicao, arquivo) => armazenamentoService.removerArquivo(idInstituicao, arquivo.nome_arquivo)

// ---| Export das Funções |---
module.exports = {
    validar,
    enviar,
    remover
}