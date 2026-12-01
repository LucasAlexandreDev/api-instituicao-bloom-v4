/*****************************************************************************
 * Objective  : Middleware responsável por autenticar chamadas internas provenientes da API de Estudante validando a chave de serviço em tempo constante e a conta ativa do aluno no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import de Bibliotecas |---
const crypto = require('crypto')

// ---| Import da Conexão e Módulos Auxiliares |---
const conexao                               = require('../model/database_config/knexConfig')
const { enviarResposta, enviarErroInterno } = require('../config/configMessages')

// ---| Middleware de Autenticação Interna |---

// Middleware responsável por validar o header 'x-bloom-integration-key' e identificar o estudante ativo via 'x-estudante-id'
const autenticarIntegracaoEstudante = async (request, response, next) => {
    const esperado = String(process.env.INTEGRACAO_ESTUDANTE_SERVICE_KEY || '').trim()
    const recebido = String(request.headers['x-bloom-integration-key']        || '').trim()

    // Diferencia falha de configuração do servidor, ausência do header e chave inválida
    if (Buffer.byteLength(esperado, 'utf8') < 32) {
        return enviarResposta(
            response,
            'CONFIGURACAO_AUSENTE',
            {},
            'INTEGRACAO_ESTUDANTE_SERVICE_KEY deve possuir pelo menos 32 bytes.'
        )
    }

    if (!recebido) {
        return enviarResposta(response, 'CHAVE_INTEGRACAO_AUSENTE')
    }

    const esperadoBuffer = Buffer.from(esperado, 'utf8')
    const recebidoBuffer = Buffer.from(recebido, 'utf8')

    if (
        recebidoBuffer.length !== esperadoBuffer.length ||
        !crypto.timingSafeEqual(esperadoBuffer, recebidoBuffer)
    ) {
        return enviarResposta(response, 'CHAVE_INTEGRACAO_INVALIDA')
    }

    const idAluno = Number(request.headers['x-estudante-id'])
    if (!Number.isSafeInteger(idAluno) || idAluno <= 0) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'X-Estudante-Id obrigatorio.')
    }

    try {
        const aluno = await conexao('tbl_aluno as aluno')
            .innerJoin('tbl_usuario as usuario', 'usuario.id', 'aluno.id_usuario')
            .where('aluno.id', idAluno)
            .first('aluno.id', 'usuario.id as id_usuario', 'usuario.status_conta')

        // status_conta no esquema final é numérico: 1 = ativo e 0 = inativo
        if (!aluno || Number(aluno.status_conta) !== 1) {
            return enviarResposta(response, 'PERFIL_NAO_AUTORIZADO')
        }

        request.idAluno                    = Number(aluno.id)
        request.idUsuarioAluno             = Number(aluno.id_usuario)
        request.chamadaIntegracaoEstudante = true

        return next()
    } catch (error) {
        return enviarErroInterno(response, error, 'autenticar_integracao_estudante')
    }
}

// ---| Export do Middleware |---
module.exports = autenticarIntegracaoEstudante