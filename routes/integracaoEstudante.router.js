/*****************************************************************************
 * Objective  : Publicar o gateway privado consumido pela API de Estudante no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import dos Controllers, Middlewares e Módulos Auxiliares |---
const express                         = require('express')
const controller                      = require('../controller/integracaoEstudante/integracaoEstudanteController')
const autenticarIntegracaoEstudante = require('../middleware/autenticarIntegracaoEstudante')
const uploadEvidenciasEstudante       = require('../middleware/uploadEvidenciasEstudante')
const pagamentoEventoController       = require('../controller/pagamento/pagamentoEventoController')
const router                          = express.Router()

// ---| Middlewares Globais do Gateway |---

// Aplica autenticação em todas as rotas privadas do gateway do estudante
router.use(autenticarIntegracaoEstudante)

// ---| Rotas de Arquivos Privados |---

// Estudante acessa somente mídias da sua instituição e evidências da própria denúncia
router.get('/arquivos/:nomeArquivo', controller.obterArquivoInstitucionalEstudante)
router.get('/denuncias/:id/evidencias/:idEvidencia', controller.obterEvidenciaDenunciaEstudante)

// ---| Rotas de Instituições e Vínculos |---

router.get('/instituicoes', controller.listarInstituicoes)
router.get('/instituicoes/codigo/:codigo', controller.buscarInstituicaoPorCodigo)
router.post('/vinculos', controller.vincularEstudante)
router.delete('/vinculos/:id', controller.desvincularEstudante)
router.get('/instituicoes/:id/contexto', controller.obterContextoInstituicao)
router.patch('/instituicoes/:id/preferencias', controller.atualizarPreferenciasVinculo)

// ---| Rotas Acadêmicas (Cursos, Turmas e Aulas) |---

router.get('/cursos', controller.listarCursos)
router.get('/turmas', controller.listarTurmas)
router.get('/grade-horaria', controller.listarGradeHoraria)
router.get('/aulas', controller.listarAulas)
router.get('/aulas/:id', controller.obterAula)

// ---| Rotas de Eventos |---

router.get('/eventos', controller.listarEventos)
router.get('/eventos/:id', controller.obterEvento)
router.post('/eventos/:id/participacao', controller.participarEvento)
router.delete('/eventos/:id/participacao', controller.cancelarParticipacaoEvento)
router.post('/eventos/:id/pagamentos', pagamentoEventoController.criarPagamento)
router.get('/eventos/:id/pagamentos/:idPagamento', pagamentoEventoController.obterPagamento)

// ---| Rotas do Feed e Interações |---

router.get('/feed', controller.listarFeed)
router.get('/feed/publicacoes/:id', controller.obterPublicacao)
router.post('/feed/publicacoes/:id/visualizacao', controller.registrarLeituraPublicacao)
router.get('/feed/publicacoes/:id/interacoes', controller.listarInteracoes)
router.post('/feed/publicacoes/:id/curtida', controller.curtirPublicacao)
router.delete('/feed/publicacoes/:id/curtida', controller.descurtirPublicacao)
router.post('/feed/publicacoes/:id/comentarios', controller.criarComentario)
router.post('/feed/publicacoes/:id/perguntas', controller.criarPergunta)
router.get('/feed/publicacoes/:id/minhas-perguntas', controller.listarMinhasPerguntas)
router.post('/feed/comentarios/:id/curtida', controller.curtirComentario)
router.delete('/feed/comentarios/:id/curtida', controller.descurtirComentario)
router.post('/feed/comentarios/:id/respostas', controller.responderComentario)
router.delete('/feed/comentarios/:id', controller.removerComentario)

// ---| Rotas de Redes de Apoio |---

router.get('/redes-apoio', controller.listarRedesApoio)
router.get('/redes-apoio/:id', controller.obterRedeApoio)
router.post('/redes-apoio/:id/avaliacoes', controller.avaliarRedeApoio)
router.get('/redes-apoio/:id/minha-avaliacao', controller.obterMinhaAvaliacaoRede)

// ---| Rotas de Denúncias |---

router.get('/denuncias/catalogos', controller.listarCatalogosDenuncia)
router.post('/denuncias', uploadEvidenciasEstudante, controller.criarDenuncia)
router.get('/denuncias', controller.listarDenuncias)
router.get('/denuncias/:id', controller.obterDenuncia)
router.patch('/denuncias/:id/identificar', controller.identificarDenuncia)
router.patch('/denuncias/:id/encerrar', controller.encerrarDenuncia)
router.get('/denuncias/:id/mensagens', controller.listarMensagensDenuncia)
router.post('/denuncias/:id/mensagens', controller.enviarMensagemDenuncia)

// ---| Export do Router |---
module.exports = router