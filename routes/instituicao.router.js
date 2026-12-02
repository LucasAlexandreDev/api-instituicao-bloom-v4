/*****************************************************************************
 * Objective  : Arquivo de rotas responsável por declarar os endpoints de onboarding, integração, contexto institucional, painéis, arquivos, funcionários, catálogos, CRUDs acadêmicos/comunicacionais, denúncias, feed, locais e redes de apoio no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.1
*****************************************************************************/

// ---| Import de Bibliotecas e Módulos Principais |---
const express      = require('express')
const { rateLimit } = require('express-rate-limit')

// ---| Import de Middlewares |---
const autenticarUsuario             = require('../middleware/autenticarUsuario')
const exigirPerfilInstitucional     = require('../middleware/exigirPerfilInstitucional')
const exigirAdministrador           = require('../middleware/exigirAdministrador')
const carregarContextoInstitucional = require('../middleware/carregarContextoInstitucional')
const uploadImagem                  = require('../middleware/uploadImagem')

// ---| Import de Controllers |---
const instituicaoController      = require('../controller/instituicao/instituicaoController')
const contextoController         = require('../controller/contexto/contextoController')
const funcionarioController      = require('../controller/funcionario/funcionarioController')
const catalogoController         = require('../controller/catalogo/catalogoController')
const gradeHorariaController     = require('../controller/gradeHoraria/gradeHorariaController')
const redeApoioController        = require('../controller/redeApoio/redeApoioController')
const armazenamentoController    = require('../controller/armazenamento/armazenamentoController')
const cursoController            = require('../controller/curso/cursoController')
const materiaController          = require('../controller/materia/materiaController')
const turmaController            = require('../controller/turma/turmaController')
const salaController             = require('../controller/sala/salaController')
const eventoController           = require('../controller/evento/eventoController')
const comunicadoController       = require('../controller/comunicado/comunicadoController')
const gestaoController           = require('../controller/gestao/gestaoController')
const painelController           = require('../controller/painel/painelController')
const denunciaController         = require('../controller/denuncia/denunciaController')
const feedController             = require('../controller/feed/feedController')
const localInstituicaoController = require('../controller/localInstituicao/localInstituicaoController')
const aulaController             = require('../controller/aula/aulaController')

// ---| Import de Sub-Routers e Utilitários |---
const integracaoEstudanteRouter = require('./integracaoEstudante.router')
const { enviarResposta }        = require('../config/configMessages')

// ---| Inicialização do Router |---
const router = express.Router()

// ---| Limites de Requisições (Rate Limit) |---

// Limita tentativas de cadastro institucional para evitar abuso do endpoint público
const limiteCadastroInstituicao = rateLimit({
    windowMs        : 60 * 60 * 1000,
    limit           : 5,
    standardHeaders : 'draft-7',
    legacyHeaders   : false,
    handler         : (request, response) => enviarResposta(response, 'LIMITE_TENTATIVAS')
})

// Limita o envio de arquivos institucionais
const limiteUpload = rateLimit({
    windowMs        : 10 * 60 * 1000,
    limit           : 12,
    standardHeaders : 'draft-7',
    legacyHeaders   : false,
    handler         : (request, response) => enviarResposta(response, 'LIMITE_TENTATIVAS')
})

// Limita pesquisas de estabelecimentos próximos
const limitePesquisaRedesApoio = rateLimit({
    windowMs        : 60 * 1000,
    limit           : Math.min(120, Math.max(5, Number(process.env.BLOOM_MAPAS_RATE_LIMIT_MAX) || 30)),
    standardHeaders : 'draft-7',
    legacyHeaders   : false,
    handler         : (request, response) => enviarResposta(response, 'LIMITE_TENTATIVAS')
})

// ---| Rotas Públicas e Integrações por Chave de Serviço |---

// Gateway privado consumido somente pela API de Estudante (usa autenticação própria por chave de integração)
router.use('/integracao/estudante', integracaoEstudanteRouter)

// Catálogos públicos necessários para o formulário de cadastro institucional
router.get('/catalogos/segmentos',                          catalogoController.listarSegmentosCadastro)
router.get('/catalogos/ibge/estados',                       catalogoController.listarEstadosIBGE)
router.get('/catalogos/ibge/estados/:codigoEstado/municipios', catalogoController.listarMunicipiosIBGE)

// Cadastro institucional completo coordenado com a API de Autenticação
router.post(
    '/cadastro-conta',
    limiteCadastroInstituicao,
    instituicaoController.cadastrarContaInstitucional
)

// ---| Rotas de Onboarding com Usuário Autenticado |---

// Consulta o estado do cadastro de um Administrador já autenticado
router.get(
    '/cadastro/status',
    autenticarUsuario,
    exigirAdministrador,
    instituicaoController.obterStatusCadastro
)

// Lista instituições que o usuário pode selecionar antes de carregar um contexto específico
router.get(
    '/instituicoes/vinculadas',
    autenticarUsuario,
    exigirPerfilInstitucional,
    contextoController.listarInstituicoesVinculadas
)

// ---| Proteção Global das Rotas Institucionais |---

// Exige usuário autenticado, perfil institucional válido e contexto institucional carregado
router.use(
    autenticarUsuario,
    exigirPerfilInstitucional,
    carregarContextoInstitucional
)

// ---| Contexto e Painéis Institucionais |---

router.get('/contexto',           contextoController.obterContexto)
router.get('/painel/home',        painelController.obterHome)
router.get('/bem-estar/panorama', painelController.obterPanorama)
router.get('/bem-estar/turmas',   painelController.obterTurmas)

// ---| Arquivos e Armazenamento |---

router.post(
    '/arquivos/upload',
    limiteUpload,
    uploadImagem,
    armazenamentoController.enviar
)

router.get(   '/arquivos/:nomeArquivo', armazenamentoController.baixar)
router.delete('/arquivos/:nomeArquivo', armazenamentoController.excluir)

// ---| Instituição |---

router.get('/instituicao', instituicaoController.obterInstituicao)

router.patch(
    '/instituicao',
    exigirAdministrador,
    instituicaoController.atualizarInstituicao
)

// ---| Funcionários |---

router.get('/funcionarios', exigirAdministrador, funcionarioController.listarFuncionarios)

router.post(
    '/funcionarios',
    exigirAdministrador,
    funcionarioController.cadastrarFuncionario
)

router.post(
    '/funcionarios/vinculos/reconciliar',
    exigirAdministrador,
    funcionarioController.reconciliarVinculo
)

router.patch(
    '/funcionarios/:idFuncionario/status',
    exigirAdministrador,
    funcionarioController.atualizarStatusFuncionario
)

router.post(
    '/funcionarios/:idFuncionario/redefinir-senha',
    exigirAdministrador,
    funcionarioController.solicitarRedefinicaoSenha
)

router.delete(
    '/funcionarios/:idFuncionario/vinculo',
    exigirAdministrador,
    funcionarioController.desvincularFuncionario
)

// ---| Catálogos Institucionais |---

router.get('/catalogos/tipos_comunicado', gestaoController.listarTiposComunicado)
router.get('/catalogos/tipos_evento',     gestaoController.listarTiposEvento)
router.get('/catalogos/:nome',            catalogoController.listarCatalogo)

// ---| CRUD de Recursos Institucionais e Grade Horária |---

// Função auxiliar responsável por registrar as operações padrão REST de um recurso institucional
const registrarCRUD = (caminho, controller, permiteImagem = false) => {
    router.get(caminho, controller.listar)
    router.post(caminho, ...(permiteImagem ? [limiteUpload, uploadImagem] : []), controller.criar)
    router.get(`${caminho}/:id`, controller.obter)
    router.patch(`${caminho}/:id`, ...(permiteImagem ? [limiteUpload, uploadImagem] : []), controller.atualizar)
    router.delete(`${caminho}/:id`, controller.excluir)
}

registrarCRUD('/cursos',      cursoController, true)
registrarCRUD('/materias',    materiaController, true)
registrarCRUD('/turmas',      turmaController, true)
registrarCRUD('/salas',       salaController, true)
registrarCRUD('/aulas',       aulaController)
registrarCRUD('/eventos',     eventoController)
registrarCRUD('/comunicados', comunicadoController)

router.patch('/salas/:id/status',           gestaoController.atualizarStatusSala)
router.post( '/turmas/:id/codigo-acesso/renovar', gestaoController.renovarCodigoTurma)
router.post( '/eventos/:id/cancelar', gestaoController.cancelarEvento)

router.get(   '/grade-horaria',     gradeHorariaController.listar)
router.post(  '/grade-horaria',     gradeHorariaController.criar)
router.get(   '/grade-horaria/:id', gradeHorariaController.obter)
router.patch( '/grade-horaria/:id', gradeHorariaController.atualizar)
router.delete('/grade-horaria/:id', gradeHorariaController.excluir)

// ---| Denúncias, Feed Institucional e Locais |---

router.get(  '/denuncias',               denunciaController.listar)
router.get(  '/denuncias/:id',           denunciaController.obter)
router.get(  '/denuncias/:id/foto-identificada', denunciaController.obterFotoIdentificada)
router.patch('/denuncias/:id/status',    denunciaController.atualizarStatus)
router.get(  '/denuncias/:id/mensagens', denunciaController.listarMensagens)
router.post( '/denuncias/:id/mensagens', denunciaController.enviarMensagem)

router.get(
    '/feed/comunicados/:id/interacoes',
    feedController.listarInteracoes
)

router.post(
    '/feed/comunicados/:id/interacoes/:idComentario/respostas',
    feedController.responderInteracao
)

router.post(
    '/feed/comunicados/:id/interacoes/:idComentario/reportes',
    feedController.reportarInteracao
)

router.delete(
    '/feed/comunicados/:id/interacoes/:idComentario',
    feedController.excluirInteracao
)

router.get('/locais', localInstituicaoController.listar)

router.post(
    '/locais',
    exigirAdministrador,
    localInstituicaoController.criar
)

router.patch(
    '/locais/:id',
    exigirAdministrador,
    localInstituicaoController.atualizar
)

router.delete(
    '/locais/:id',
    exigirAdministrador,
    localInstituicaoController.excluir
)

// ---| Redes de Apoio |---

router.post(
    '/redes-apoio/proximas',
    limitePesquisaRedesApoio,
    redeApoioController.pesquisarProximas
)

router.get('/redes-apoio', redeApoioController.listar)

router.post(
    '/redes-apoio',
    exigirAdministrador,
    redeApoioController.criar
)

router.get('/redes-apoio/:id', redeApoioController.obter)

router.patch(
    '/redes-apoio/:id',
    exigirAdministrador,
    redeApoioController.atualizar
)

router.delete(
    '/redes-apoio/:id',
    exigirAdministrador,
    redeApoioController.excluir
)

// ---| Export do Router |---
module.exports = router