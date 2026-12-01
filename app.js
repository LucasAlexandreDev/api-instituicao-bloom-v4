/*****************************************************************************
 * Objective  : Configurar e iniciar a API de Instituição Bloom V3 (HTTP e Socket.IO)
 * Development: Lucas Alexandre da Silva
 * Version    : 3.2
*****************************************************************************/

// ---| Import de Bibliotecas e Módulos Externos |---
require('dotenv').config()
const express         = require('express')
const http            = require('http')
const cors            = require('cors')
const helmet          = require('helmet')
const swaggerUi       = require('swagger-ui-express')
const yaml            = require('yaml')
const fs              = require('fs')
const path            = require('path')
const { rateLimit }   = require('express-rate-limit')

// ---| Import de Rotas, Services e Módulos Auxiliares |---
const instituicaoRouter                   = require('./routes/instituicao.router')
const { enviarResposta, enviarErroInterno } = require('./config/configMessages')
const conexao                               = require('./model/database_config/knexConfig')
const { configurarChatDenuncia }            = require('./service/chat/chatDenunciaSocket')
const mercadoPagoWebhookController            = require('./controller/webhook/mercadoPagoWebhookController')
const { iniciarWorkerReembolsos, pararWorkerReembolsos } = require('./service/mercadoPago/reembolsoWorker')

// ---| Configuração do Express, CORS e Segurança |---

const app = express()
const porta = Number(process.env.PORT || 8082)
const origens = String(process.env.CORS_ORIGINS || 'http://localhost:3000,http://localhost:5173').split(',').map((origem) => origem.trim()).filter(Boolean)
const corsOptions = {
    origin: origens.includes('*') ? '*' : origens,
    methods: ['GET', 'POST', 'PATCH', 'DELETE', 'OPTIONS'],
    allowedHeaders: ['Content-Type', 'Authorization', 'X-Instituicao-Id', 'X-Bloom-Integration-Key', 'X-Estudante-Id', 'Idempotency-Key'],
    credentials: false,
    maxAge: 600
}

app.disable('x-powered-by')
const saltosProxy = Number(process.env.TRUST_PROXY_HOPS || 0)
if (Number.isSafeInteger(saltosProxy) && saltosProxy >= 0 && saltosProxy <= 5) app.set('trust proxy', saltosProxy)
app.use(helmet())
app.use(cors(corsOptions))
app.use(express.json({ limit: '2mb', strict: true }))

// ---| Rotas de Saúde e Documentação OpenAPI |---

app.get('/', (request, response) => enviarResposta(response, 'API_ATIVA', {
    nome: 'API de Instituicao Bloom V4',
    status: 'online',
    versao: '4.0.0',
    prefixo: '/v1/bloom/instituicao',
    documentacao: '/docs'
}))

// Liveness indica somente que o processo HTTP está ativo
app.get('/health/live', (request, response) => enviarResposta(response, 'API_ATIVA', {
    status: 'online',
    verificacao: 'liveness'
}))

// Readiness valida o banco e as configurações mínimas para receber requisições institucionais
app.get('/health/ready', async (request, response) => {
    const dependencias = {
        mysql: false,
        autenticacao_configurada: Boolean(process.env.AUTH_API_BASE_URL),
        chave_autenticacao_instituicao_configurada: Boolean(process.env.INTEGRACAO_INSTITUICAO_SERVICE_KEY && Buffer.byteLength(process.env.INTEGRACAO_INSTITUICAO_SERVICE_KEY, 'utf8') >= 32),
        azure_configurado: Boolean(process.env.AZURE_STORAGE_CONNECTION_STRING),
        chave_reconciliacao_configurada: Boolean(process.env.FUNCIONARIO_VINCULO_SECRET && process.env.FUNCIONARIO_VINCULO_SECRET.length >= 32),
        gateway_estudante_configurado: Boolean(process.env.INTEGRACAO_ESTUDANTE_SERVICE_KEY && process.env.INTEGRACAO_ESTUDANTE_SERVICE_KEY.length >= 32),
        codigo_turma_configurado: Boolean(process.env.CODIGO_ACESSO_TURMA_SECRET && process.env.CODIGO_ACESSO_TURMA_SECRET.length >= 32),
        api_estudante_configurada: Boolean(process.env.ESTUDANTE_API_BASE_URL && process.env.ESTUDANTE_API_INTEGRATION_TOKEN && process.env.ESTUDANTE_API_INTEGRATION_TOKEN.length >= 32)
    }
    try {
        await conexao.raw('SELECT 1 AS disponibilidade')
        dependencias.mysql = true
    } catch (error) {
        return enviarResposta(response, 'DEPENDENCIAS_INDISPONIVEIS', { dependencias })
    }
    if (!dependencias.autenticacao_configurada || !dependencias.chave_autenticacao_instituicao_configurada || !dependencias.chave_reconciliacao_configurada || !dependencias.gateway_estudante_configurado || !dependencias.codigo_turma_configurado || !dependencias.api_estudante_configurada) {
        return enviarResposta(response, 'DEPENDENCIAS_INDISPONIVEIS', { dependencias })
    }
    return enviarResposta(response, 'SUCESSO', { status: 'ready', dependencias })
})

app.get('/docs/openapi.yaml', (request, response) => response.type('text/yaml').send(fs.readFileSync(path.join(__dirname, 'docs', 'openapi.yaml'), 'utf8')))
const openapi = yaml.parse(fs.readFileSync(path.join(__dirname, 'docs', 'openapi.yaml'), 'utf8'))
app.use('/docs', swaggerUi.serve, swaggerUi.setup(openapi, {
    explorer: true,
    customSiteTitle: 'Bloom | API de Instituicao V4',
    swaggerOptions: { persistAuthorization: false }
}))

// ---| Rate Limit, Rotas da API e Tratamento Global de Erros |---

const limite = rateLimit({
    windowMs: 15 * 60 * 1000,
    limit: Math.min(10000, Math.max(300, Math.floor(Number(process.env.BLOOM_RATE_LIMIT_MAX)) || 2000)),
    standardHeaders: 'draft-7',
    legacyHeaders: false,
    handler: (request, response) => enviarResposta(response, 'LIMITE_TENTATIVAS')
})

const limiteWebhookMercadoPago = rateLimit({ windowMs: 60 * 1000, limit: 120, standardHeaders: 'draft-7', legacyHeaders: false })
app.post('/webhooks/mercado-pago', limiteWebhookMercadoPago, mercadoPagoWebhookController.receber)
app.use('/v1/bloom/instituicao', limite, instituicaoRouter)
app.use((request, response) => enviarResposta(response, 'ROTA_NAO_ENCONTRADA'))


app.use((error, request, response, next) => {
    console.error('[Bloom][API-Instituicao][middleware_global] ERRO ORIGINAL:', {
        message: error?.message,
        code: error?.code,
        errno: error?.errno,
        sqlState: error?.sqlState,
        sqlMessage: error?.sqlMessage,
        method: request.method,
        url: request.originalUrl,
        stack: error?.stack
    })

    if (response.headersSent) return next(error)

    if (error && error.type === 'entity.parse.failed') {
        return enviarResposta(response, 'JSON_INVALIDO')
    }

    if (error && error.type === 'entity.too.large') {
        return enviarResposta(response, 'CORPO_MUITO_GRANDE')
    }

    return enviarErroInterno(response, error, 'middleware_global')
})


// ---| Inicialização do Servidor HTTP e Socket.IO |---

// Função responsável por criar o servidor HTTP, anexar o Socket.IO e iniciar a escuta na porta configurada
const iniciarServidor = () => {
    const { Server } = require('socket.io')
    const servidorHttp = http.createServer(app)
    const io = new Server(servidorHttp, {
        cors: {
            origin: origens.includes('*') ? '*' : origens,
            methods: ['GET', 'POST'],
            credentials: false
        },
        allowRequest: (request, callback) => {
            const origem = request.headers.origin
            const permitida = !origem || origens.includes('*') || origens.includes(origem)
            callback(permitida ? null : 'Origem nao permitida.', permitida)
        },
        maxHttpBufferSize: 1e6,
        connectTimeout: 10000
    })

    app.set('io', io)
    configurarChatDenuncia(io)
    iniciarWorkerReembolsos()
    servidorHttp.listen(porta, () => console.log(`[Bloom] API de Instituicao V4 aguardando requisicoes HTTP e Socket.IO na porta ${porta}.`))

    return { servidorHttp, io }
}

if (require.main === module) {
    const { servidorHttp, io } = iniciarServidor()
    // Função responsável por encerrar sockets, servidor HTTP e conexão com o banco de forma limpa
    const encerrar = async () => {
        pararWorkerReembolsos()
        io.close()
        servidorHttp.close()
        try { await conexao.destroy() } catch (error) {}
        process.exit(0)
    }
    process.on('SIGINT', encerrar)
    process.on('SIGTERM', encerrar)
}

// ---| Export da Aplicação e Inicializador |---
module.exports = app
module.exports.iniciarServidor = iniciarServidor