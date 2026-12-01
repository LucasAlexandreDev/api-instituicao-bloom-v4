/*****************************************************************************
 * Objective  : Middleware responsável por processar e validar o upload em memória de uma imagem para envio posterior ao Azure Blob Storage no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import de Bibliotecas |---
const path = require('path')

// ---| Import dos Módulos Auxiliares |---
const { enviarResposta } = require('../config/configMessages')

// ---| Configurações de Extensões, Tipos MIME e Instância Lazy |---

const extensoesPermitidas = new Set([
    '.jpg',
    '.jpeg',
    '.png',
    '.webp',
    '.gif'
])

const tiposPermitidos = new Set([
    'image/jpeg',
    'image/jpg',
    'image/png',
    'image/webp',
    'image/gif',
    'application/octet-stream'
])

let middlewareUpload = null

// Função auxiliar responsável por inicializar o parser multipart (multer) sob demanda na primeira requisição de upload
const obterMiddleware = () => {
    if (middlewareUpload) return middlewareUpload

    const multer        = require('multer')
    const limiteArquivo = Number(process.env.UPLOAD_MAX_FILE_MB || 15) * 1024 * 1024

    const upload = multer({
        storage    : multer.memoryStorage(),
        limits     : {
            fileSize : limiteArquivo,
            files    : 1,
            fields   : 40,
            parts    : 41
        },
        fileFilter : (request, arquivo, callback) => {
            const extensao = path.extname(arquivo.originalname || '').toLowerCase()
            const mime     = String(arquivo.mimetype || '').toLowerCase()

            if (!extensoesPermitidas.has(extensao) || !tiposPermitidos.has(mime)) {
                const error = new Error('Formato de imagem nao permitido')
                error.code  = 'ARQUIVO_INVALIDO'
                return callback(error)
            }

            return callback(null, true)
        }
    })

    middlewareUpload = upload.single('file')
    return middlewareUpload
}

// ---| Middleware de Recepção de Imagem |---

// Middleware responsável por interceptar o campo 'file', validar limites de tamanho e formato e delegar erros padronizados
const uploadImagem = (request, response, next) => obterMiddleware()(request, response, (error) => {
    if (!error) {
        request.body = request.body || {}
        const camposArray = ['ids_cursos', 'ids_tags', 'ids_intervalos', 'intervalos', 'materias']
        for (const campo of camposArray) {
            if (typeof request.body[campo] === 'string') {
                try {
                    request.body[campo] = JSON.parse(request.body[campo])
                } catch (erroParse) {
                    return enviarResposta(response, 'DADOS_INVALIDOS', {}, campo)
                }
            }
        }

        for (const campo of ['ativa', 'permitir_perguntas_anonimas']) {
            if (request.body[campo] === '1' || request.body[campo] === 'true') request.body[campo] = 1
            if (request.body[campo] === '0' || request.body[campo] === 'false') request.body[campo] = 0
        }

        return next()
    }

    if (error.code === 'LIMIT_FILE_SIZE') {
        return enviarResposta(
            response,
            'CORPO_MUITO_GRANDE',
            {},
            `Cada imagem pode ter no maximo ${process.env.UPLOAD_MAX_FILE_MB || 15} MB.`
        )
    }

    if (
        error.code === 'LIMIT_UNEXPECTED_FILE' ||
        error.code === 'LIMIT_FILE_COUNT'      ||
        error.code === 'ARQUIVO_INVALIDO'      ||
        error.name === 'MulterError'
    ) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, error.message)
    }

    return next(error)
})

// ---| Export do Middleware |---
module.exports = uploadImagem