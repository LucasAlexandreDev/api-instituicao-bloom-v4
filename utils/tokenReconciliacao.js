/*****************************************************************************
 * Objective  : Assinar e validar tokens temporários para reconciliar vínculos funcionais pendentes no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import dos Módulos Auxiliares |---
const crypto      = require('crypto')
const { criarErro } = require('./validacao')

// ---| Funções Auxiliares de Assinatura e Configuração |---

// Função responsável por recuperar e validar o segredo HMAC configurado no ambiente
const obterSegredo = () => {
    const segredo = process.env.FUNCIONARIO_VINCULO_SECRET
    if (!segredo || segredo.length < 32) throw criarErro('CONFIGURACAO_AUSENTE', 'FUNCIONARIO_VINCULO_SECRET deve possuir pelo menos 32 caracteres')
    return segredo
}

// Função responsável por gerar a assinatura HMAC-SHA256 em base64url para o conteúdo informado
const assinar = (conteudo, segredo) => crypto.createHmac('sha256', segredo).update(conteudo).digest('base64url')

// Função responsável por validar se a configuração do segredo de tokens está disponível e válida
const validarConfiguracaoToken = () => {
    obterSegredo()
    return true
}

// ---| Funções de Criação e Validação de Token |---

// Função responsável por montar e assinar um token temporário com validade e nonce para reconciliação
const criarTokenReconciliacao = ({ idUsuario, idInstituicao, urlFoto = null }, validadeMinutos = 1440) => {
    const agora = Date.now()
    const payload = {
        id_usuario: Number(idUsuario),
        id_instituicao: Number(idInstituicao),
        url_foto: urlFoto,
        criado_em: agora,
        expira_em: agora + validadeMinutos * 60 * 1000,
        nonce: crypto.randomBytes(16).toString('hex')
    }
    if (!Number.isSafeInteger(payload.id_usuario) || payload.id_usuario <= 0 || !Number.isSafeInteger(payload.id_instituicao) || payload.id_instituicao <= 0) {
        throw criarErro('DADOS_INVALIDOS', 'Identificadores invalidos para reconciliacao')
    }
    const conteudo = Buffer.from(JSON.stringify(payload)).toString('base64url')
    return `${conteudo}.${assinar(conteudo, obterSegredo())}`
}

// Função responsável por verificar assinatura, integridade e expiração de um token de reconciliação
const validarTokenReconciliacao = (token) => {
    if (typeof token !== 'string' || token.length > 4096) return null
    const partes = token.split('.')
    if (partes.length !== 2) return null
    let segredo
    try { segredo = obterSegredo() } catch (error) { throw error }
    const assinaturaEsperada = Buffer.from(assinar(partes[0], segredo))
    const assinaturaRecebida = Buffer.from(partes[1])
    if (assinaturaEsperada.length !== assinaturaRecebida.length || !crypto.timingSafeEqual(assinaturaEsperada, assinaturaRecebida)) return null
    try {
        const payload = JSON.parse(Buffer.from(partes[0], 'base64url').toString('utf8'))
        if (!Number.isSafeInteger(payload.id_usuario) || payload.id_usuario <= 0) return null
        if (!Number.isSafeInteger(payload.id_instituicao) || payload.id_instituicao <= 0) return null
        if (!Number.isSafeInteger(payload.expira_em) || payload.expira_em <= Date.now()) return null
        return payload
    } catch (error) {
        return null
    }
}

// ---| Export das Funções |---
module.exports = {
    validarConfiguracaoToken,
    criarTokenReconciliacao,
    validarTokenReconciliacao
}