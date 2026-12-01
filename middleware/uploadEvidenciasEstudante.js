/*****************************************************************************
 * Objective  : Middleware responsável por processar e validar o upload multipart de até quatro arquivos de evidência enviados pelo estudante nas denúncias no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import de Bibliotecas |---
const multer = require('multer')

// ---| Import dos Módulos Auxiliares |---
const { enviarResposta } = require('../config/configMessages')

// ---| Configurações de Upload e Validação de Mídia |---

const tiposPermitidos = new Set([
    'image/jpeg',
    'image/png',
    'image/webp',
    'image/gif',
    'application/pdf',
    'video/mp4',
    'audio/mpeg',
    'audio/mp4',
    'audio/wav'
])

const tamanhoMaximo = Number(process.env.UPLOAD_MAX_FILE_MB || 15) * 1024 * 1024

const upload = multer({
    storage    : multer.memoryStorage(),
    limits     : {
        fileSize : tamanhoMaximo,
        files    : 4,
        fields   : 30,
        parts    : 40
    },
    fileFilter : (request, arquivo, callback) => {
        if (!tiposPermitidos.has(String(arquivo.mimetype || '').toLowerCase())) {
            const error = new Error('Formato de evidencia nao permitido.')
            error.code  = 'ARQUIVO_INVALIDO'
            return callback(error)
        }

        return callback(null, true)
    }
})

// ---| Middleware de Recepção de Evidências |---

// Middleware responsável por interceptar o campo 'arquivos' (até 4 anexos) e tratar erros de tamanho ou formato inválido
const receberEvidencias = (request, response, next) => upload.array('arquivos', 4)(request, response, (error) => {
    if (!error) return next()

    if (error.code === 'LIMIT_FILE_SIZE') return enviarResposta(response, 'CORPO_MUITO_GRANDE')

    return enviarResposta(response, 'DADOS_INVALIDOS', {}, error.message)
})

// ---| Export do Middleware |---
module.exports = receberEvidencias