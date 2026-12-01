/*****************************************************************************
 * Objective  : Arquivo responsável por controlar e atender às requisições autenticadas provenientes da API de Estudante (vínculos, acadêmico, eventos, feed, redes de apoio, mídias e denúncias) no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import dos DAOs, Services e Módulos Auxiliares |---
const dao                                   = require('../../model/DAO/integracao/estudanteIntegracaoDAO')
const evidenciaService                      = require('../../service/armazenamento/evidenciaService')
const armazenamentoService                  = require('../../service/armazenamento/armazenamentoService')
const { enviarResposta, enviarErroInterno } = require('../../config/configMessages')
const { nomeSalaDenuncia }                  = require('../../service/chat/chatDenunciaSocket')

// ---| Funções Auxiliares de Execução, Parsing e Socket |---

// Função auxiliar responsável por mapear códigos de erro de integração e delegar falhas internas ao tratamento padrão
const responderErro = (response, error, contexto) => {
    if (['DADOS_INVALIDOS', 'CODIGO_INVALIDO', 'VINCULO_JA_EXISTENTE', 'PERGUNTA_ANONIMA_NAO_PERMITIDA', 'CHAT_ENCERRADO', 'TURNO_NAO_CONFIGURADO', 'REEMBOLSO_FORA_DO_PRAZO', 'PAGAMENTO_PENDENTE_EVENTO_PAGO'].includes(error.code)) {
        return enviarResposta(
            response,
            ['VINCULO_JA_EXISTENTE', 'PAGAMENTO_PENDENTE_EVENTO_PAGO'].includes(error.code) ? 'CONFLITO' : 'DADOS_INVALIDOS',
            {},
            error.message
        )
    }

    if (error.code === 'VINCULO_NAO_ENCONTRADO' || error.code === 'ALUNO_NAO_ENCONTRADO') {
        return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO', {}, error.message)
    }

    if (error.code === 'CATALOGO_AUSENTE' || error.code === 'CONFIGURACAO_AUSENTE') {
        return enviarResposta(response, 'CONFIGURACAO_AUSENTE', {}, error.message)
    }

    if (error.code === 'ER_DUP_ENTRY' || error.errno === 1062) {
        return enviarResposta(response, 'CONFLITO')
    }

    return enviarErroInterno(response, error, contexto)
}

// Função factory auxiliar responsável por encapsular execução assíncrona, validação de existência, callback pós-sucesso e resposta padronizada
const executar = (contexto, operacao, montarDados = (resultado) => resultado, chave = 'SUCESSO', aposSucesso = null) => async (request, response) => {
    try {
        const resultado = await operacao(request)
        if (resultado === null || resultado === false) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

        if (typeof aposSucesso === 'function') await aposSucesso(request, resultado)

        return enviarResposta(response, chave, montarDados(resultado))
    } catch (error) {
        return responderErro(response, error, contexto)
    }
}

// Função auxiliar responsável por emitir eventos em tempo real via Socket.IO para a sala da denúncia
const emitirEventoDenuncia = (request, idDenuncia, evento, dados) => {
    const io = request.app.get('io')
    if (io) io.to(nomeSalaDenuncia(idDenuncia)).emit(evento, dados)
}

// Função auxiliar responsável por extrair o payload JSON do corpo da requisição (suportando multipart com campo textual 'dados')
const obterDados = (request) => {
    if (request.body && typeof request.body.dados === 'string') {
        try {
            return JSON.parse(request.body.dados)
        } catch (error) {
            throw Object.assign(new Error('O campo dados contem JSON invalido.'), { code: 'DADOS_INVALIDOS' })
        }
    }

    return request.body || {}
}

// ---| Funções de Streaming e Download Seguro de Arquivos Privados |---

// Função auxiliar responsável por realizar o streaming de arquivos privados armazenados no container da instituição
const transmitirArquivoPrivado = async (response, idInstituicao, nomeArquivo) => {
    try {
        const resultado = await armazenamentoService.obterArquivo(idInstituicao, nomeArquivo)

        response.setHeader('Content-Type',           resultado.propriedades.contentType || 'application/octet-stream')
        response.setHeader('Content-Length',         resultado.propriedades.contentLength)
        response.setHeader('Cache-Control',          'private, no-store')
        response.setHeader('X-Content-Type-Options', 'nosniff')

        resultado.stream.on('error', (erroStream) => {
            console.error('[Bloom][API-Instituicao][integracao_arquivo] FALHA_NO_STREAM')
            if (!response.headersSent) return enviarResposta(response, 'SERVICO_ARMAZENAMENTO_INDISPONIVEL')
            response.destroy(erroStream)
        })

        resultado.stream.pipe(response)
    } catch (error) {
        if (error.code === 'ARQUIVO_NAO_ENCONTRADO' || error.statusCode === 404) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')
        if (error.code === 'CONFIGURACAO_AUSENTE')                              return enviarResposta(response, 'CONFIGURACAO_AUSENTE')

        return enviarResposta(response, 'SERVICO_ARMAZENAMENTO_INDISPONIVEL')
    }
}

// Função responsável por validar o acesso do estudante e transmitir uma mídia institucional privada
const obterArquivoInstitucionalEstudante = async (request, response) => {
    try {
        const idInstituicao = await dao.obterInstituicaoDaMidiaEstudante(request.idAluno, request.params.nomeArquivo)
        if (!idInstituicao) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

        return transmitirArquivoPrivado(response, idInstituicao, request.params.nomeArquivo)
    } catch (error) {
        return enviarErroInterno(response, error, 'integracao_obter_arquivo_institucional')
    }
}

// Função responsável por validar a titularidade da denúncia e transmitir um arquivo de evidência anexado
const obterEvidenciaDenunciaEstudante = async (request, response) => {
    const idDenuncia  = Number(request.params.id)
    const idEvidencia = Number(request.params.idEvidencia)

    if (!Number.isSafeInteger(idDenuncia) || idDenuncia <= 0 || !Number.isSafeInteger(idEvidencia) || idEvidencia <= 0) {
        return enviarResposta(response, 'DADOS_INVALIDOS')
    }

    try {
        const arquivo = await dao.obterEvidenciaDenunciaEstudante(request.idAluno, idDenuncia, idEvidencia)
        if (!arquivo) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

        return transmitirArquivoPrivado(response, arquivo.id_instituicao, arquivo.nome_arquivo)
    } catch (error) {
        return enviarErroInterno(response, error, 'integracao_obter_evidencia_denuncia')
    }
}

// ---| Handlers de Vínculo Institucional e Preferências do Estudante |---

const listarInstituicoes = executar(
    'integracao_listar_instituicoes',
    (request) => dao.listarInstituicoes(request.idAluno),
    (instituicoes) => ({ instituicoes })
)

const buscarInstituicaoPorCodigo = executar(
    'integracao_buscar_codigo',
    async (request) => {
        const resultado = await dao.buscarInstituicaoPorCodigo(request.params.codigo)
        return resultado || { codigo_valido: false, encontrada: false }
    },
    (resultado) => ({ encontrada: Boolean(resultado.codigo_valido), ...resultado })
)

const vincularEstudante = executar(
    'integracao_vincular_estudante',
    async (request) => {
        const dados = obterDados(request)
        return dao.vincularEstudante(request.idAluno, dados.codigo || dados.codigo_utilizado)
    },
    (vinculo) => ({ vinculo }),
    'RECURSO_CRIADO'
)

const desvincularEstudante = executar(
    'integracao_desvincular_estudante',
    (request) => dao.desvincularEstudante(request.idAluno, Number(request.params.id)),
    (vinculo) => ({ vinculo })
)

const obterContextoInstituicao = executar(
    'integracao_contexto_instituicao',
    (request) => dao.obterContextoInstituicao(request.idAluno, Number(request.params.id)),
    (dados) => dados
)

const atualizarPreferenciasVinculo = executar(
    'integracao_preferencias_vinculo',
    (request) => dao.atualizarPreferenciasVinculo(request.idAluno, Number(request.params.id), obterDados(request)),
    (preferencias) => ({ preferencias })
)

// ---| Handlers Acadêmicos (Cursos, Turmas, Grade Horária e Aulas) |---

const listarCursos = executar(
    'integracao_listar_cursos',
    (request) => dao.listarCursos(request.idAluno),
    (cursos) => ({ cursos })
)

const listarTurmas = executar(
    'integracao_listar_turmas',
    (request) => dao.listarTurmas(request.idAluno),
    (turmas) => ({ turmas })
)

const listarGradeHoraria = executar(
    'integracao_grade_horaria',
    (request) => dao.listarGradeHoraria(request.idAluno, request.query.instituicao_id),
    (grade_horaria) => ({ grade_horaria })
)

const listarAulas = executar(
    'integracao_listar_aulas',
    (request) => dao.listarAulas(request.idAluno, request.query),
    (aulas) => ({ aulas })
)

const obterAula = executar(
    'integracao_obter_aula',
    (request) => dao.obterAula(request.idAluno, Number(request.params.id), request.query),
    (aula) => ({ aula })
)

// ---| Handlers de Eventos Institucionais |---

const listarEventos = executar(
    'integracao_listar_eventos',
    (request) => dao.listarEventos(request.idAluno, request.query),
    (eventos) => ({ eventos })
)

const obterEvento = executar(
    'integracao_obter_evento',
    (request) => dao.obterEvento(request.idAluno, Number(request.params.id)),
    (evento) => ({ evento })
)

const participarEvento = executar(
    'integracao_participar_evento',
    (request) => dao.participarEvento(request.idAluno, Number(request.params.id)),
    (participacao) => ({ participacao }),
    'RECURSO_CRIADO'
)

const cancelarParticipacaoEvento = executar(
    'integracao_cancelar_participacao',
    (request) => dao.cancelarParticipacaoEvento(request.idAluno, Number(request.params.id)),
    (resultado) => ({ cancelada: Boolean(resultado) })
)

// ---| Handlers de Feed, Publicações e Interações |---

const listarFeed = executar(
    'integracao_listar_feed',
    (request) => dao.listarFeed(request.idAluno, request.query),
    (dados) => dados
)

const obterPublicacao = executar(
    'integracao_obter_publicacao',
    (request) => dao.obterPublicacao(request.idAluno, Number(request.params.id)),
    (dados) => dados
)

const registrarLeituraPublicacao = executar(
    'integracao_registrar_leitura',
    (request) => dao.registrarLeituraPublicacao(request.idAluno, Number(request.params.id)),
    () => ({ leitura_registrada: true })
)

const listarInteracoes = executar(
    'integracao_listar_interacoes',
    (request) => dao.listarInteracoes(request.idAluno, Number(request.params.id)),
    (interacoes) => ({ interacoes })
)

const curtirPublicacao = executar(
    'integracao_curtir_publicacao',
    (request) => dao.curtirPublicacao(request.idAluno, Number(request.params.id)),
    () => ({ curtida: true })
)

const descurtirPublicacao = executar(
    'integracao_descurtir_publicacao',
    async (request) => ({ removida: await dao.descurtirPublicacao(request.idAluno, Number(request.params.id)) }),
    (resultado) => resultado
)

const criarComentario = executar(
    'integracao_criar_comentario',
    (request) => dao.criarInteracao(request.idAluno, Number(request.params.id), obterDados(request), 'COMENTARIO'),
    (comentario) => ({ comentario }),
    'RECURSO_CRIADO'
)

const criarPergunta = executar(
    'integracao_criar_pergunta',
    (request) => dao.criarInteracao(request.idAluno, Number(request.params.id), obterDados(request), 'PERGUNTA'),
    (pergunta) => ({ pergunta }),
    'RECURSO_CRIADO'
)

const listarMinhasPerguntas = executar(
    'integracao_minhas_perguntas',
    (request) => dao.listarMinhasPerguntas(request.idAluno, Number(request.params.id)),
    (perguntas) => ({ minhas_perguntas: perguntas })
)

const curtirComentario = executar(
    'integracao_curtir_comentario',
    (request) => dao.curtirComentario(request.idAluno, Number(request.params.id)),
    () => ({ curtida: true })
)

const descurtirComentario = executar(
    'integracao_descurtir_comentario',
    async (request) => ({ removida: await dao.descurtirComentario(request.idAluno, Number(request.params.id)) }),
    (resultado) => resultado
)

const responderComentario = executar(
    'integracao_responder_comentario',
    (request) => dao.responderComentario(request.idAluno, Number(request.params.id), obterDados(request)),
    (resposta) => ({ resposta }),
    'RECURSO_CRIADO'
)

const removerComentario = executar(
    'integracao_remover_comentario',
    async (request) => ({ removido: await dao.removerComentario(request.idAluno, Number(request.params.id)) }),
    (resultado) => resultado
)

// ---| Handlers de Redes de Apoio e Avaliações |---

const listarRedesApoio = executar(
    'integracao_listar_redes_apoio',
    (request) => dao.listarRedesApoio(request.idAluno, request.query),
    (redes_apoio) => ({ redes_apoio })
)

const obterRedeApoio = executar(
    'integracao_obter_rede_apoio',
    (request) => dao.obterRedeApoio(request.idAluno, Number(request.params.id)),
    (rede_apoio) => ({ rede_apoio })
)

const obterMinhaAvaliacaoRede = executar(
    'integracao_minha_avaliacao_rede',
    (request) => dao.obterMinhaAvaliacaoRede(request.idAluno, Number(request.params.id)),
    (avaliacao) => ({ avaliacao })
)

const avaliarRedeApoio = executar(
    'integracao_avaliar_rede_apoio',
    (request) => dao.avaliarRedeApoio(request.idAluno, Number(request.params.id), obterDados(request)),
    (avaliacao) => ({ avaliacao }),
    'RECURSO_CRIADO'
)

// ---| Handlers de Denúncias, Chat em Tempo Real e Envio de Evidências |---

const listarCatalogosDenuncia = executar(
    'integracao_catalogos_denuncia',
    (request) => dao.listarCatalogosDenuncia(request.idAluno, Number(request.query.instituicao_id)),
    (catalogos) => ({ catalogos })
)

const listarDenuncias = executar(
    'integracao_listar_denuncias',
    (request) => dao.listarDenuncias(request.idAluno, request.query),
    (denuncias) => ({ denuncias })
)

const obterDenuncia = executar(
    'integracao_obter_denuncia',
    (request) => dao.obterDenuncia(request.idAluno, Number(request.params.id)),
    (dados) => dados
)

const identificarDenuncia = executar(
    'integracao_identificar_denuncia',
    (request) => dao.identificarDenuncia(request.idAluno, Number(request.params.id)),
    (resultado) => ({ identificacao: resultado })
)

const encerrarDenuncia = executar(
    'integracao_encerrar_denuncia',
    (request) => dao.encerrarDenuncia(request.idAluno, Number(request.params.id)),
    (resultado) => ({ encerramento: resultado }),
    'SUCESSO',
    (request, resultado) => emitirEventoDenuncia(
        request,
        Number(request.params.id),
        'denuncia:status:atualizado',
        {
            id_denuncia    : Number(request.params.id),
            status         : resultado.status,
            chat_encerrado : true
        }
    )
)

const listarMensagensDenuncia = executar(
    'integracao_listar_mensagens_denuncia',
    (request) => dao.listarMensagensDenuncia(request.idAluno, Number(request.params.id)),
    (dados) => dados,
    'SUCESSO',
    (request) => emitirEventoDenuncia(
        request,
        Number(request.params.id),
        'denuncia:mensagens:lidas',
        {
            id_denuncia : Number(request.params.id),
            por         : 'estudante'
        }
    )
)

const enviarMensagemDenuncia = executar(
    'integracao_enviar_mensagem_denuncia',
    (request) => dao.enviarMensagemDenuncia(request.idAluno, Number(request.params.id), obterDados(request)),
    (mensagem) => ({ mensagem }),
    'RECURSO_CRIADO',
    (request, mensagem) => {
        if (!mensagem.repeticao_idempotente) {
            emitirEventoDenuncia(
                request,
                Number(request.params.id),
                'denuncia:mensagem:nova',
                {
                    id_denuncia : Number(request.params.id),
                    mensagem    : mensagem
                }
            )
        }
    }
)

// Função responsável por criar uma nova denúncia estudantil com upload e rollback automático de evidências
const criarDenuncia = async (request, response) => {
    const enviados = []

    try {
        const dados         = obterDados(request)
        const idInstituicao = Number(dados.instituicao_id || dados.id_instituicao)

        for (const arquivo of request.files || []) {
            enviados.push(await evidenciaService.enviar(idInstituicao, arquivo))
        }

        const resultado = await dao.criarDenuncia(request.idAluno, dados, enviados)

        return enviarResposta(response, 'RECURSO_CRIADO', { denuncia: resultado })
    } catch (error) {
        const idInstituicaoRollback = Number(obterDados(request).instituicao_id || obterDados(request).id_instituicao)

        await Promise.all(
            enviados.map((arquivo) => evidenciaService.remover(idInstituicaoRollback, arquivo).catch(() => false))
        )

        return responderErro(response, error, 'integracao_criar_denuncia')
    }
}

// ---| Export das Funções |---
module.exports = {
    listarInstituicoes,
    buscarInstituicaoPorCodigo,
    vincularEstudante,
    desvincularEstudante,
    obterArquivoInstitucionalEstudante,
    obterEvidenciaDenunciaEstudante,
    obterContextoInstituicao,
    atualizarPreferenciasVinculo,
    listarCursos,
    listarTurmas,
    listarGradeHoraria,
    listarAulas,
    obterAula,
    listarEventos,
    obterEvento,
    participarEvento,
    cancelarParticipacaoEvento,
    listarFeed,
    obterPublicacao,
    registrarLeituraPublicacao,
    listarInteracoes,
    curtirPublicacao,
    descurtirPublicacao,
    criarComentario,
    criarPergunta,
    listarMinhasPerguntas,
    curtirComentario,
    descurtirComentario,
    responderComentario,
    removerComentario,
    listarRedesApoio,
    obterRedeApoio,
    avaliarRedeApoio,
    obterMinhaAvaliacaoRede,
    listarCatalogosDenuncia,
    criarDenuncia,
    listarDenuncias,
    obterDenuncia,
    identificarDenuncia,
    encerrarDenuncia,
    listarMensagensDenuncia,
    enviarMensagemDenuncia
}