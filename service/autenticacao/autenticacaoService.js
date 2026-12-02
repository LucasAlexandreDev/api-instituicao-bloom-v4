/*****************************************************************************
 * Objective  : Validar a sessão e solicitar cadastros e recuperação de senha à API de Autenticação no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Funções de Integração com a API de Autenticação |---

// Função responsável por montar a URL da API de Autenticação utilizando a configuração do servidor
const montarUrl = (caminho) => {
    const base = process.env.AUTH_API_BASE_URL
    const prefixo = process.env.AUTH_API_PREFIX || '/v1/bloom/autenticacao'
    if (!base) {
        const error = new Error('AUTH_API_BASE_URL nao configurada')
        error.code = 'CONFIGURACAO_AUSENTE'
        throw error
    }
    return new URL(`${prefixo.replace(/\/$/, '')}/${caminho.replace(/^\//, '')}`, base).toString()
}

// Função responsável por realizar requisições HTTP e preservar o status e o corpo retornados pela Autenticação
const requisitarAutenticacao = async (caminho, metodo = 'GET', corpo = undefined, authorization = undefined) => {
    let resposta
    try {
        const headers = { Accept: 'application/json' }
        if (authorization) headers.Authorization = authorization
        if (corpo !== undefined) headers['Content-Type'] = 'application/json'
        resposta = await fetch(montarUrl(caminho), {
            method: metodo,
            headers,
            body: corpo === undefined ? undefined : JSON.stringify(corpo),
            signal: AbortSignal.timeout(Number(caminho.startsWith('/cadastro/adm/funcionario') ? (process.env.AUTH_FUNCIONARIO_TIMEOUT_MS || 45000) : (process.env.AUTH_API_TIMEOUT_MS || 5000)))
        })
    } catch (error) {
        const falha = new Error('Falha de comunicacao com a API de Autenticacao')
        falha.code = 'SERVICO_AUTENTICACAO_INDISPONIVEL'
        throw falha
    }

    let body
    try { body = await resposta.json() } catch (error) {
        const falha = new Error('Resposta invalida da API de Autenticacao')
        falha.code = 'SERVICO_AUTENTICACAO_INDISPONIVEL'
        throw falha
    }
    return { status: resposta.status, body }
}

// Função responsável por consultar /me e normalizar as variações de resposta dos perfis Administrador e Funcionário
const validarSessao = async (token) => {
    const resultado = await requisitarAutenticacao('/me', 'GET', undefined, `Bearer ${token}`)
    if ([401, 403].includes(resultado.status)) {
        const error = new Error('Token invalido ou expirado')
        error.code = 'TOKEN_INVALIDO'
        throw error
    }
    if (resultado.status < 200 || resultado.status >= 300) {
        const error = new Error('A Autenticacao nao confirmou a sessao')
        error.code = 'SERVICO_AUTENTICACAO_INDISPONIVEL'
        throw error
    }

    const usuario = resultado.body && resultado.body.response && resultado.body.response.usuario
    const idUsuario = Number(usuario && (usuario.id_usuario || usuario.id))
    const perfil = String(usuario && (usuario.nome_perfil || usuario.tipo_perfil) || '').trim()
    if (!usuario || !Number.isSafeInteger(idUsuario) || idUsuario <= 0 || !perfil) {
        const error = new Error('O endpoint /me nao retornou os dados minimos da sessao')
        error.code = 'PERFIL_AUTENTICACAO_INDISPONIVEL'
        throw error
    }

    const idFuncionario = usuario.id_funcionario === undefined || usuario.id_funcionario === null ? null : Number(usuario.id_funcionario)
    return {
        id_usuario: idUsuario,
        nome: usuario.nome_usuario || usuario.nome || null,
        email: usuario.email || null,
        tipo_perfil: perfil,
        id_funcionario: Number.isSafeInteger(idFuncionario) && idFuncionario > 0 ? idFuncionario : null,
        cargo: usuario.cargo_funcionario || null,
        foto: usuario.foto_funcionario || null
    }
}

// Função responsável por solicitar a criação de um funcionário à rota protegida da Autenticação
const cadastrarFuncionario = async (dados, authorization) => requisitarAutenticacao('/cadastro/adm/funcionario', 'POST', dados, authorization)

// Função responsável por solicitar à API de Autenticação o envio do link de recuperação para o e-mail do funcionário
const solicitarRecuperacaoSenha = async (idFuncionario,idInstituicao,authorization) => requisitarAutenticacao(`/cadastro/adm/funcionario/${idFuncionario}/codigo`, 'POST', {id_instituicao:idInstituicao},authorization)

// ---| Export das Funções |---
module.exports = {
    montarUrl,
    requisitarAutenticacao,
    validarSessao,
    cadastrarFuncionario,
    solicitarRecuperacaoSenha
}