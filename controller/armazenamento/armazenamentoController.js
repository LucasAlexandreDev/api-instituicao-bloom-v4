/*****************************************************************************
 * Objective  : Arquivo responsável por controlar upload, consulta/download e exclusão de mídias institucionais no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import dos Services e Módulos Auxiliares |---
const armazenamentoService = require('../../service/armazenamento/armazenamentoService')
const { enviarResposta }   = require('../../config/configMessages')

// ---| Funções de Controle de Mídias Institucionais |---

// Função responsável por validar o arquivo recebido e realizar o upload da mídia institucional
const enviar = async (request, response) => {
    if (!request.file) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'Envie uma imagem no campo file.')
    }

    try {
        const arquivo = await armazenamentoService.enviarArquivo(
            request.idInstituicao,
            request.usuarioAutenticado && request.usuarioAutenticado.id_usuario,
            request.file,
            'arquivo_institucional'
        )

        return enviarResposta(response, 'RECURSO_CRIADO', { arquivo })
    } catch (error) {
        if (error.code === 'CONFIGURACAO_AUSENTE') return enviarResposta(response, 'CONFIGURACAO_AUSENTE')
        if (error.code === 'ARQUIVO_INVALIDO')     return enviarResposta(response, 'DADOS_INVALIDOS', {}, error.message)
        if (error.code === 'LIMITE_ARQUIVO')       return enviarResposta(response, 'CORPO_MUITO_GRANDE', {}, error.message)

        console.error('[Bloom][API-Instituicao][upload_imagem]', error.code || 'FALHA_AZURE')
        return enviarResposta(response, 'SERVICO_ARMAZENAMENTO_INDISPONIVEL')
    }
}

// Função responsável por consultar a mídia institucional e transmitir seu stream na resposta HTTP
const baixar = async (request, response) => {
    try {
        const resultado = await armazenamentoService.obterArquivo(request.idInstituicao, request.params.nomeArquivo)

        response.setHeader('Content-Type',   resultado.propriedades.contentType || 'application/octet-stream')
        response.setHeader('Content-Length', resultado.propriedades.contentLength)
        response.setHeader('Cache-Control',  'private, max-age=300')

        resultado.stream.on('error', (erroStream) => {
            console.error('[Bloom][API-Instituicao][download_imagem] FALHA_NO_STREAM')

            if (!response.headersSent) {
                return enviarResposta(response, 'SERVICO_ARMAZENAMENTO_INDISPONIVEL')
            }

            response.destroy(erroStream)
        })

        resultado.stream.pipe(response)
    } catch (error) {
        if (error.code === 'ARQUIVO_NAO_ENCONTRADO' || error.statusCode === 404) {
            return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')
        }

        return enviarResposta(response, 'SERVICO_ARMAZENAMENTO_INDISPONIVEL')
    }
}

// Função responsável por verificar os metadados e remover uma mídia institucional do armazenamento
const excluir = async (request, response) => {
    try {
        const arquivo = await armazenamentoService.obterMetadadosArquivo(request.idInstituicao, request.params.nomeArquivo)

        if (!arquivo) {
            return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')
        }

        if (!arquivo.id_midia) {
            return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'Este arquivo foi enviado por uma versao anterior e ainda nao possui metadados em tbl_midia; o download permanece disponivel, mas a exclusao pelo endpoint V4 esta bloqueada.')
        }

        const removido = await armazenamentoService.removerArquivo(request.idInstituicao, request.params.nomeArquivo)

        if (!removido) {
            return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'A imagem esta vinculada a um recurso e nao pode ser removida diretamente.')
        }

        return enviarResposta(response, 'SUCESSO', {
            arquivo  : arquivo,
            removido : true
        })
    } catch (error) {
        if (error.code === 'CONFIGURACAO_AUSENTE') return enviarResposta(response, 'CONFIGURACAO_AUSENTE')

        console.error('[Bloom][API-Instituicao][excluir_imagem]', error.code || 'FALHA_AZURE')
        return enviarResposta(response, 'SERVICO_ARMAZENAMENTO_INDISPONIVEL')
    }
}

// ---| Export das Funções |---
module.exports = {
    enviar,
    baixar,
    excluir
}