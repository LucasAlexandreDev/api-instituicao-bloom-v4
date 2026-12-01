/*****************************************************************************
 * Objective  : Arquivo responsável por montar os dados consolidados da Home e dos painéis de bem-estar coletivo (panorama e detalhamento por turmas) sem expor dados individuais de estudantes no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
 * Nota de Privacidade: Os dados emocionais não são consultados diretamente neste módulo.
                        A API solicita somente resultados agregados à API de Estudante e nunca recebe
                        linhas de avaliação, diário ou identificadores de estudantes.
*****************************************************************************/

// ---| Import dos DAOs, Services e Módulos Auxiliares |---
const painelDAO                             = require('../../model/DAO/painel/painelDAO')
const indicadoresService                    = require('../../service/integracao/estudanteIndicadoresService')
const { enviarResposta, enviarErroInterno } = require('../../config/configMessages')

// ---| Funções Auxiliares de Data e Normalização |---

// Função auxiliar responsável por retornar a data atual no formato YYYY-MM-DD
const dataHoje = () => new Date().toISOString().slice(0, 10)

// Função auxiliar responsável por calcular uma data retroativa em N dias no formato YYYY-MM-DD
const dataAnterior = (dias) => new Date(Date.now() - dias * 86400000).toISOString().slice(0, 10)

// Função auxiliar responsável por converter e validar parâmetros de lista de IDs inteiros positivos sem duplicidade
const normalizarListaIds = (valor) => {
    if (valor === undefined || valor === null || valor === '') return []

    const itens = Array.isArray(valor) ? valor : String(valor).split(',')
    const ids   = itens.map(Number)

    if (ids.some((id) => !Number.isSafeInteger(id) || id <= 0)) return null

    return [...new Set(ids)]
}

// Função auxiliar responsável por extrair a abreviação do mês em português a partir de uma data ISO
const obterNomeMes = (data) => new Date(`${String(data).slice(0, 10)}T12:00:00`)
    .toLocaleDateString('pt-BR', { month: 'short', timeZone: 'America/Sao_Paulo' })
    .replace('.', '')

// ---| Funções Auxiliares de Cálculo e Agregação de Indicadores |---

// Função auxiliar responsável por classificar o status qualitativo ('bom', 'cuidado', 'ruim') de um indicador percentual
const calcularStatusPercentual = (valor, polaridadePositiva = true) => {
    if (valor === null || valor === undefined || !Number.isFinite(Number(valor))) return 'indisponivel'

    const numero = Number(valor)
    if (numero === 50) return 'cuidado'

    const acima = numero > 50
    return (acima === polaridadePositiva) ? 'bom' : 'ruim'
}

// Função auxiliar responsável por calcular a diferença percentual entre o valor atual e o período anterior
const variacao = (atual, anterior) => {
    if (atual === null || atual === undefined || anterior === null || anterior === undefined) return null

    return Number((Number(atual) - Number(anterior)).toFixed(2))
}

// Função auxiliar responsável por agrupar snapshots históricos por período e calcular médias ponderadas por amostra
const agruparHistorico = (historico) => {
    const periodos = new Map()

    for (const item of historico) {
        const data = String(item.periodo_fim).slice(0, 10)
        if (!periodos.has(data)) periodos.set(data, { data, valores: {} })

        const grupo  = periodos.get(data)
        const codigo = item.codigo_indicador
        if (!grupo.valores[codigo]) grupo.valores[codigo] = { soma: 0, peso: 0 }

        const peso = Number(item.tamanho_amostra || item.denominador || 0)
        if (peso <= 0) continue

        grupo.valores[codigo].soma += Number(item.valor || 0) * peso
        grupo.valores[codigo].peso += peso
    }

    return [...periodos.values()]
        .sort((a, b) => a.data.localeCompare(b.data))
        .map((item) => {
            const obter = (codigo) => item.valores[codigo]?.peso
                ? Number((item.valores[codigo].soma / item.valores[codigo].peso).toFixed(2))
                : null

            return {
                data         : item.data,
                bem          : obter('bem'),
                atencao      : obter('atencao'),
                regular      : obter('regular'),
                alerta       : obter('alerta'),
                participacao : obter('participacao')
            }
        })
}

// Função auxiliar responsável por obter o valor consolidado imediatamente anterior ao início do período atual
const obterAnterior = (historico, codigo, inicioAtual) => {
    const registros = historico.filter(
        (item) => item.codigo_indicador === codigo && String(item.periodo_fim).slice(0, 10) < inicioAtual
    )

    if (!registros.length) return null

    const datas      = [...new Set(registros.map((item) => String(item.periodo_fim).slice(0, 10)))].sort()
    const ultimaData = datas[datas.length - 1]
    const anteriores = registros.filter((item) => String(item.periodo_fim).slice(0, 10) === ultimaData)

    let soma      = 0
    let pesoTotal = 0

    for (const item of anteriores) {
        const peso = Number(item.tamanho_amostra || item.denominador || 0)
        if (peso <= 0) continue

        soma      += Number(item.valor || 0) * peso
        pesoTotal += peso
    }

    return pesoTotal ? Number((soma / pesoTotal).toFixed(2)) : null
}

// Função auxiliar responsável por estruturar o objeto padronizado de indicador com variação, tendência e status
const montarIndicador = (valor, anterior, polaridadePositiva = true) => {
    const diferenca = variacao(valor, anterior)

    return {
        valor               : valor === null || valor === undefined ? null : Number(valor),
        variacao_percentual : diferenca,
        tendencia           : diferenca === null || diferenca === 0 ? 'sem_historico' : (diferenca > 0 ? 'aumento' : 'queda'),
        status              : calcularStatusPercentual(valor, polaridadePositiva)
    }
}

// Função auxiliar responsável por contabilizar quantas turmas atingem os limiares configurados de atenção ou alerta
const contarTurmasEmAtencao = (resultados) => {
    const limiteAlerta    = Number(process.env.TURMA_ATENCAO_ALERTA_PERCENTUAL    || 20)
    const limiteCombinado = Number(process.env.TURMA_ATENCAO_COMBINADO_PERCENTUAL || 50)

    return resultados.filter((item) => {
        if (!item.resultado?.amostra_suficiente) return false

        const distribuicao = item.resultado.bem_estar?.distribuicao || {}
        const alerta       = Number(distribuicao.alerta  || 0)
        const atencao      = Number(distribuicao.atencao || 0)

        return alerta >= limiteAlerta || (alerta + atencao) >= limiteCombinado
    }).length
}

// Função auxiliar responsável por formatar os próximos eventos institucionais e suas turmas participantes para a Home
const montarEventos = (eventos, turmasPorEvento) => eventos.map((evento) => {
    const data = String(evento.data_evento).slice(0, 10)

    return {
        id                   : Number(evento.id_evento),
        dia                  : data.slice(8, 10),
        mes                  : obterNomeMes(data),
        titulo               : evento.nome,
        horario_inicio       : evento.horario_inicio,
        horario_termino      : evento.horario_fim,
        turmas_participantes : turmasPorEvento[Number(evento.id_evento)] || [],
        local                : evento.local_do_evento || null
    }
})

// ---| Funções de Controle dos Painéis de Bem-Estar |---

// Função responsável por consolidar indicadores, série histórica, eventos e atalhos para a tela inicial (Home) da instituição
const obterHome = async (request, response) => {
    try {
        const idInstituicao = request.idInstituicao
        const periodo       = {
            inicio : dataAnterior(29),
            fim    : dataHoje()
        }

        const [resumo, turmasAtivas, eventos, turmasPorEvento, consulta] = await Promise.all([
            painelDAO.buscarResumoOperacional(idInstituicao),
            painelDAO.listarTurmas(idInstituicao),
            painelDAO.listarEventosHome(idInstituicao, 3),
            painelDAO.listarTurmasDosEventosHome(idInstituicao, 3),
            indicadoresService.consultarTurmas(idInstituicao, periodo)
        ])

        const consolidado    = indicadoresService.consolidar(consulta.resultados)
        const historico      = await painelDAO.listarSnapshots(idInstituicao, { inicio: dataAnterior(180) })
        const serieHistorica = agruparHistorico(historico)

        const atual = {
            data         : periodo.fim,
            bem          : consolidado.distribuicao_bem_estar.bem,
            atencao      : consolidado.distribuicao_bem_estar.atencao,
            regular      : consolidado.distribuicao_bem_estar.regular,
            alerta       : consolidado.distribuicao_bem_estar.alerta,
            participacao : consolidado.participacao
        }

        if (consolidado.amostra_suficiente) {
            const ultima = serieHistorica[serieHistorica.length - 1]
            if (!ultima || ultima.data !== periodo.fim) serieHistorica.push(atual)
            else serieHistorica[serieHistorica.length - 1] = atual
        }

        const anteriorInicio       = dataAnterior(59)
        const anteriorBem          = obterAnterior(historico, 'bem', periodo.inicio)
        const anteriorParticipacao = obterAnterior(historico, 'participacao', periodo.inicio)
        const turmasEmAtencao      = contarTurmasEmAtencao(consulta.resultados)
        const totalTurmas          = turmasAtivas.length
        const metadeTurmas         = totalTurmas / 2
        const statusTurmas         = turmasEmAtencao < metadeTurmas ? 'bom' : (turmasEmAtencao === metadeTurmas ? 'cuidado' : 'ruim')
        const nomeUsuario          = request.usuarioAutenticado?.nome || request.usuarioAutenticado?.nome_usuario || 'Administrador'
        const cargo                = request.usuarioAutenticado?.cargo || request.vinculoInstitucional?.cargo || null

        return enviarResposta(response, 'SUCESSO', {
            usuario     : { nome: nomeUsuario, cargo },
            indicadores : {
                indice_bem_estar  : montarIndicador(consolidado.indice_bem_estar, anteriorBem, true),
                participacao      : montarIndicador(consolidado.participacao, anteriorParticipacao, true),
                turmas_em_atencao : {
                    valor               : turmasEmAtencao,
                    total_turmas        : totalTurmas,
                    variacao_percentual : null,
                    tendencia           : 'sem_historico',
                    status              : totalTurmas ? statusTurmas : 'indisponivel'
                }
            },
            visao_geral : {
                filtro_periodo : 'ultimos_30_dias',
                series         : serieHistorica
            },
            eventos        : montarEventos(eventos, turmasPorEvento),
            dados_recentes : {
                total_alunos          : Number(resumo?.total_alunos          || 0),
                avaliacoes_realizadas : Number(resumo?.avaliacoes_realizadas || 0),
                eventos_mes_atual     : Number(resumo?.eventos_mes_atual     || 0),
                mensagens_pendentes   : Number(resumo?.mensagens_pendentes   || 0)
            },
            cobertura_indicadores : {
                turmas_consultadas : consulta.total_turmas,
                turmas_com_amostra : consulta.turmas_com_amostra,
                dados_suprimidos   : consulta.total_turmas - consulta.turmas_com_amostra,
                periodo            : periodo
            },
            acoes_rapidas : [
                { identificador: 'avaliacoes_do_dia',    rotulo: 'Avaliações do dia'    },
                { identificador: 'enviar_mensagem',      rotulo: 'Enviar mensagem'      },
                { identificador: 'locais_de_acolhimento', rotulo: 'Locais de acolhimento' },
                { identificador: 'criar_evento',         rotulo: 'Criar evento'         },
                { identificador: 'criar_turma',          rotulo: 'Criar turma'          }
            ]
        })
    } catch (error) {
        if (
            error.code === 'SERVICO_ESTUDANTE_INDISPONIVEL' ||
            error.code === 'TOKEN_INTEGRACAO_ESTUDANTE_INVALIDO' ||
            error.code === 'RESPOSTA_ESTUDANTE_INVALIDA'
        ) {
            return enviarResposta(response, error.code, {})
        }

        return enviarErroInterno(response, error, 'painel_home')
    }
}

// Função responsável por consultar o panorama geral de bem-estar coletivo filtrado por período, categoria, cursos e turmas
const obterPanorama = async (request, response) => {
    const cursos = normalizarListaIds(request.query.cursos_ids || request.query.cursos_selecionados_ids)
    const turmas = normalizarListaIds(request.query.turmas_ids || request.query.turmas_selecionadas_ids)

    if (cursos === null || turmas === null) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'cursos_ids/turmas_ids')
    }

    try {
        const dados = await indicadoresService.obterPanorama(request.idInstituicao, {
            inicio     : request.query.inicio,
            fim        : request.query.fim,
            periodo    : request.query.periodo   || 'ultimos_30_dias',
            categoria  : request.query.categoria || 'geral',
            cursos_ids : cursos,
            turmas_ids : turmas
        })

        return enviarResposta(response, 'SUCESSO', dados)
    } catch (error) {
        if (
            error.code === 'SERVICO_ESTUDANTE_INDISPONIVEL' ||
            error.code === 'TOKEN_INTEGRACAO_ESTUDANTE_INVALIDO' ||
            error.code === 'RESPOSTA_ESTUDANTE_INVALIDA'
        ) {
            return enviarResposta(response, error.code)
        }

        if (error.code === 'DADOS_INVALIDOS' || error.code === 'CONFIGURACAO_AUSENTE') {
            return enviarResposta(response, error.code, {}, error.message)
        }

        return enviarErroInterno(response, error, 'painel_bem_estar_panorama')
    }
}

// Função responsável por consultar o detalhamento comparativo das métricas de bem-estar entre as turmas selecionadas
const obterTurmas = async (request, response) => {
    const cursos = normalizarListaIds(request.query.cursos_ids || request.query.cursos_selecionados_ids)
    const turmas = normalizarListaIds(request.query.turmas_ids || request.query.turmas_selecionadas_ids)

    if (cursos === null || turmas === null) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'cursos_ids/turmas_ids')
    }

    try {
        const dados = await indicadoresService.obterDetalheTurmas(request.idInstituicao, {
            inicio     : request.query.inicio,
            fim        : request.query.fim,
            periodo    : request.query.periodo || 'ultimos_30_dias',
            metrica    : request.query.metrica || 'sobrecarga_academica',
            cursos_ids : cursos,
            turmas_ids : turmas
        })

        return enviarResposta(response, 'SUCESSO', dados)
    } catch (error) {
        if (
            error.code === 'SERVICO_ESTUDANTE_INDISPONIVEL' ||
            error.code === 'TOKEN_INTEGRACAO_ESTUDANTE_INVALIDO' ||
            error.code === 'RESPOSTA_ESTUDANTE_INVALIDA'
        ) {
            return enviarResposta(response, error.code)
        }

        if (error.code === 'DADOS_INVALIDOS' || error.code === 'CONFIGURACAO_AUSENTE') {
            return enviarResposta(response, error.code, {}, error.message)
        }

        return enviarErroInterno(response, error, 'painel_bem_estar_turmas')
    }
}

// ---| Export das Funções |---
module.exports = {
    obterHome,
    obterPanorama,
    obterTurmas
}