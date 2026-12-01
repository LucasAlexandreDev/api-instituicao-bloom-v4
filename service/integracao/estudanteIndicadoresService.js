/*****************************************************************************
 * Objective  : Consultar indicadores coletivos na API de Estudante e consolidar resultados da instituição no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import dos DAOs e Módulos Auxiliares |---
const painelDAO = require('../../model/DAO/painel/painelDAO')

// ---| Funções de Configuração, Consulta e Normalização |---

// Função responsável por validar e obter a configuração de integração com a API de Estudante
const obterConfiguracao = () => {
    const base = String(process.env.ESTUDANTE_API_BASE_URL || '').trim().replace(/\/$/, '')
    const prefixo = String(process.env.ESTUDANTE_API_PREFIX || '/v1/bloom/estudante').replace(/\/$/, '')
    const token = String(process.env.ESTUDANTE_API_INTEGRATION_TOKEN || '').trim()
    if (!base || token.length < 32) {
        const error = new Error('Configure ESTUDANTE_API_BASE_URL e ESTUDANTE_API_INTEGRATION_TOKEN com pelo menos 32 caracteres.')
        error.code = 'CONFIGURACAO_AUSENTE'
        throw error
    }
    return { base, prefixo, token }
}

// Função responsável por consultar os indicadores coletivos de uma turma na API de Estudante para o período informado
const requisitarIndicadoresTurma = async (idTurma, periodo) => {
    const config = obterConfiguracao()
    const url = new URL(`${config.prefixo}/integracao-instituicao/indicadores/turmas/${idTurma}`, config.base)
    url.searchParams.set('inicio', periodo.inicio)
    url.searchParams.set('fim', periodo.fim)
    let resposta
    try {
        resposta = await fetch(url, {
            method: 'GET',
            headers: { Accept: 'application/json', 'X-Bloom-Integration-Key': config.token },
            signal: AbortSignal.timeout(Number(process.env.ESTUDANTE_API_TIMEOUT_MS || 12000))
        })
    } catch (error) {
        const falha = new Error('A API de Estudante nao respondeu a consulta de indicadores.')
        falha.code = 'SERVICO_ESTUDANTE_INDISPONIVEL'
        throw falha
    }
    let corpo
    try { corpo = await resposta.json() } catch (error) {
        const falha = new Error('A API de Estudante retornou uma resposta invalida.')
        falha.code = 'RESPOSTA_ESTUDANTE_INVALIDA'
        throw falha
    }
    if (!resposta.ok || !corpo || corpo.status !== true) {
        const falha = new Error('A API de Estudante nao conseguiu calcular os indicadores solicitados.')
        falha.code = resposta.status === 401 || resposta.status === 403 ? 'TOKEN_INTEGRACAO_ESTUDANTE_INVALIDO' : 'SERVICO_ESTUDANTE_INDISPONIVEL'
        throw falha
    }
    return corpo.response || {}
}

// Função responsável por executar operações assíncronas em lotes respeitando o limite de concorrência
const processarEmLotes = async (itens, limite, callback) => {
    const resultados = []
    for (let inicio = 0; inicio < itens.length; inicio += limite) {
        const lote = itens.slice(inicio, inicio + limite)
        resultados.push(...await Promise.all(lote.map(callback)))
    }
    return resultados
}

// Função responsável por validar e normalizar o intervalo de datas e o tipo de período da consulta
const normalizarPeriodo = (filtros = {}) => {
    const fim = filtros.fim || new Date().toISOString().slice(0, 10)
    const padrao = new Date(Date.now() - 29 * 86400000).toISOString().slice(0, 10)
    const inicio = filtros.inicio || padrao
    if (!/^\d{4}-\d{2}-\d{2}$/.test(inicio) || !/^\d{4}-\d{2}-\d{2}$/.test(fim) || inicio > fim) {
        const error = new Error('Informe inicio e fim no formato AAAA-MM-DD.')
        error.code = 'DADOS_INVALIDOS'
        throw error
    }
    const dias = Math.floor((new Date(`${fim}T12:00:00`) - new Date(`${inicio}T12:00:00`)) / 86400000)
    if (dias > 365) {
        const error = new Error('O periodo maximo para os indicadores e de 365 dias.')
        error.code = 'DADOS_INVALIDOS'
        throw error
    }
    return { inicio, fim, tipo: dias <= 7 ? 'semana' : (dias <= 35 ? 'mes' : 'mes') }
}

// ---| Funções de Persistência, Consolidação e Visões do Painel |---

// Função responsável por persistir os snapshots de participação, bem-estar e indicadores de uma turma com amostra suficiente
const salvarSnapshotsTurma = async (idInstituicao, turma, periodo, resultado) => {
    if (!resultado.amostra_suficiente || !resultado.participacao || !resultado.bem_estar?.distribuicao) return
    const codigos = ['bem', 'atencao', 'regular', 'alerta', 'participacao', 'estresse_academico', 'sobrecarga_academica', 'qualidade_sono', 'ansiedade_estudos', 'organizacao', 'pertencimento']
    const tipos = await painelDAO.buscarIndicadoresTipos(codigos)
    const porCodigo = new Map(tipos.map((item) => [item.codigo, Number(item.id)]))
    const respondentes = Number(resultado.participacao.estudantes_respondentes || 0)
    const matriculados = Number(resultado.participacao.estudantes_matriculados || 0)
    const distribuir = resultado.bem_estar.distribuicao
    const snapshots = []
    // A participacao fica registrada como metrica consolidada para permitir comparativos futuros.
    if (porCodigo.has('participacao')) snapshots.push({
        id_instituicao: idInstituicao, id_indicador: porCodigo.get('participacao'), id_curso: turma.id_curso,
        id_turma: turma.id_turma, periodo_tipo: periodo.tipo, periodo_inicio: periodo.inicio,
        periodo_fim: periodo.fim, valor: matriculados ? Number(((respondentes / matriculados) * 100).toFixed(2)) : 0,
        numerador: respondentes, denominador: matriculados, tamanho_amostra: respondentes
    })
    for (const codigo of ['bem', 'atencao', 'regular', 'alerta']) {
        if (porCodigo.has(codigo)) snapshots.push({
            id_instituicao: idInstituicao, id_indicador: porCodigo.get(codigo), id_curso: turma.id_curso,
            id_turma: turma.id_turma, periodo_tipo: periodo.tipo, periodo_inicio: periodo.inicio,
            periodo_fim: periodo.fim, valor: Number(distribuir[codigo] || 0),
            numerador: (Number(distribuir[codigo] || 0) / 100) * respondentes,
            denominador: respondentes, tamanho_amostra: respondentes
        })
    }
    const indicadores = Array.isArray(resultado.indicadores) ? resultado.indicadores : []
    const mapa = {
        estresse_academico: ['estresse_academico', 'sobrecarga_academica'],
        sobrecarga_academica: ['sobrecarga_academica', 'estresse_academico'],
        qualidade_sono: ['qualidade_sono'],
        ansiedade_estudos: ['ansiedade_estudos'],
        organizacao: ['organizacao'],
        pertencimento: ['pertencimento']
    }
    for (const indicador of indicadores) {
        const codigoPainel = indicador.mapeamento_painel?.panorama || indicador.codigo
        const codigosDestino = mapa[codigoPainel] || mapa[indicador.codigo] || []
        const valor = Number(indicador.percentual_da_turma ?? indicador.percentual_normalizado ?? 0)
        for (const codigo of codigosDestino) {
            if (!porCodigo.has(codigo)) continue
            snapshots.push({
                id_instituicao: idInstituicao, id_indicador: porCodigo.get(codigo), id_curso: turma.id_curso,
                id_turma: turma.id_turma, periodo_tipo: periodo.tipo, periodo_inicio: periodo.inicio,
                periodo_fim: periodo.fim, valor, numerador: (valor / 100) * matriculados,
                denominador: matriculados, tamanho_amostra: respondentes
            })
        }
    }
    for (const item of snapshots) await painelDAO.salvarSnapshot(item)
}

// Função responsável por consultar indicadores de todas as turmas filtradas da instituição e salvar seus snapshots
const consultarTurmas = async (idInstituicao, filtros = {}) => {
    const periodo = normalizarPeriodo(filtros)
    const idsCursos = Array.isArray(filtros.cursos_ids) ? filtros.cursos_ids.map(Number) : []
    const idsTurmas = Array.isArray(filtros.turmas_ids) ? filtros.turmas_ids.map(Number) : []
    const turmas = await painelDAO.listarTurmas(idInstituicao, { ids_cursos: idsCursos, ids_turmas: idsTurmas })
    const resultados = await processarEmLotes(turmas, Number(process.env.ESTUDANTE_API_CONCURRENCY || 4), async (turma) => {
        const resultado = await requisitarIndicadoresTurma(turma.id_turma, periodo)
        await salvarSnapshotsTurma(idInstituicao, turma, periodo, resultado)
        return { turma, resultado }
    })
    return { periodo, resultados, total_turmas: turmas.length, turmas_com_amostra: resultados.filter((item) => item.resultado.amostra_suficiente).length }
}

// Função responsável por consolidar ponderadamente participação, distribuição de bem-estar e indicadores entre turmas válidas
const consolidar = (resultados) => {
    const validos = resultados.filter((item) => item.resultado?.amostra_suficiente && item.resultado?.participacao)
    const totalMatriculados = validos.reduce((soma, item) => soma + Number(item.resultado.participacao.estudantes_matriculados || 0), 0)
    const totalRespondentes = validos.reduce((soma, item) => soma + Number(item.resultado.participacao.estudantes_respondentes || 0), 0)
    const categorias = { bem: 0, atencao: 0, regular: 0, alerta: 0 }
    for (const item of validos) {
        const peso = Number(item.resultado.participacao.estudantes_respondentes || 0)
        const distribuicao = item.resultado.bem_estar?.distribuicao || {}
        for (const codigo of Object.keys(categorias)) categorias[codigo] += (Number(distribuicao[codigo] || 0) / 100) * peso
    }
    for (const codigo of Object.keys(categorias)) categorias[codigo] = totalRespondentes ? Number((categorias[codigo] / totalRespondentes * 100).toFixed(2)) : null

    const codigosIndicadores = ['estresse_academico', 'sobrecarga_academica', 'qualidade_sono', 'ansiedade_estudos', 'organizacao', 'pertencimento']
    const indicadores = codigosIndicadores.map((codigo) => {
        let total = 0
        let pesoTotal = 0
        for (const item of validos) {
            const indicador = (item.resultado.indicadores || []).find((dado) => {
                return dado.codigo === codigo || dado.mapeamento_painel?.panorama === codigo || dado.mapeamento_painel?.turmas === codigo
            })
            if (!indicador) continue
            const peso = Number(item.resultado.participacao.estudantes_matriculados || 0)
            const valor = Number(indicador.percentual_da_turma ?? indicador.percentual_normalizado ?? 0)
            total += valor * peso
            pesoTotal += peso
        }
        if (!pesoTotal) return { codigo, percentual: null, disponivel: false }
        return { codigo, percentual: Number((total / pesoTotal).toFixed(2)), disponivel: true }
    })
    return {
        amostra_suficiente: validos.length > 0,
        turmas_com_amostra: validos.length,
        total_turmas_consultadas: resultados.length,
        estudantes_matriculados: totalMatriculados,
        estudantes_respondentes: totalRespondentes,
        participacao: totalMatriculados ? Number((totalRespondentes / totalMatriculados * 100).toFixed(2)) : null,
        distribuicao_bem_estar: categorias,
        indice_bem_estar: categorias.bem,
        indicadores
    }
}

// Função responsável por montar a visão panorâmica institucional com séries históricas, métricas e filtros
const obterPanorama = async (idInstituicao, filtros = {}) => {
    const atual = await consultarTurmas(idInstituicao, filtros)
    const consolidado = consolidar(atual.resultados)
    const [cursos, historico] = await Promise.all([
        painelDAO.listarCursosComTurmas(idInstituicao),
        painelDAO.listarSnapshots(idInstituicao, { inicio: filtros.historico_inicio || new Date(Date.now() - 180 * 86400000).toISOString().slice(0, 10) })
    ])
    const seriePorPeriodo = new Map()
    for (const item of historico) {
        const chave = String(item.periodo_fim).slice(0, 10)
        if (!seriePorPeriodo.has(chave)) seriePorPeriodo.set(chave, { data: chave })
        const linha = seriePorPeriodo.get(chave)
        const codigo = item.codigo_indicador
        if (['bem', 'atencao', 'regular', 'alerta'].includes(codigo)) linha[codigo] = Number(item.valor)
    }
    const series = [...seriePorPeriodo.values()].sort((a, b) => a.data.localeCompare(b.data))
    if (consolidado.amostra_suficiente) series.push({ data: atual.periodo.fim, ...consolidado.distribuicao_bem_estar })
    const statusBem = consolidado.indice_bem_estar === null ? 'indisponivel' : (consolidado.indice_bem_estar > 50 ? 'bom' : (consolidado.indice_bem_estar === 50 ? 'cuidado' : 'ruim'))
    const metricas = consolidado.indicadores.map((item) => ({
        id: item.codigo,
        titulo: ({ estresse_academico: 'Estresse academico', sobrecarga_academica: 'Sobrecarga academica', qualidade_sono: 'Uso noturno do aplicativo', ansiedade_estudos: 'Ansiedade aos estudos', organizacao: 'Organizacao', pertencimento: 'Pertencimento' })[item.codigo] || item.codigo,
        subtitulo: ({ estresse_academico: 'Frequencia proporcional de registros associados a sobrecarga.', sobrecarga_academica: 'Indicador de sobrecarga nas avaliacoes das aulas.', qualidade_sono: 'Percentual com ao menos um acesso entre 22h e 6h.', ansiedade_estudos: 'Frequencia proporcional de registros associados a ansiedade.', organizacao: 'Organizacao e conclusao de tarefas e cronogramas.', pertencimento: 'Integracao e percepcao de pertencimento.' })[item.codigo] || '',
        percentual: item.percentual, variacao_percentual: null, tendencia: 'sem_historico',
        polaridade_positiva: ['organizacao', 'pertencimento'].includes(item.codigo)
    })).filter((item) => ['estresse_academico', 'qualidade_sono', 'ansiedade_estudos', 'organizacao', 'pertencimento'].includes(item.id))
    return {
        filtros_panorama: { categoria_filtro: filtros.categoria || 'geral', periodo_filtro: filtros.periodo || 'ultimos_30_dias' },
        bem_estar_geral: { percentual_atual: consolidado.indice_bem_estar, variacao_percentual: null, tendencia: 'sem_historico', status: statusBem },
        distribuicao_bem_estar: consolidado.distribuicao_bem_estar,
        visao_geral: { series },
        indicadores_detalhados: metricas,
        painel_filtros: { cursos: cursos.map((curso) => ({ ...curso, selecionado: false, turmas: curso.turmas.map((turma) => ({ ...turma, selecionado: false })) })) },
        cobertura: { turmas_consultadas: consolidado.total_turmas_consultadas, turmas_com_amostra: consolidado.turmas_com_amostra, dados_suprimidos: consolidado.total_turmas_consultadas - consolidado.turmas_com_amostra }
    }
}

// Função responsável por montar o detalhamento de uma métrica específica por turma e curso
const obterDetalheTurmas = async (idInstituicao, filtros = {}) => {
    const consulta = await consultarTurmas(idInstituicao, filtros)
    const consolidado = consolidar(consulta.resultados)
    const codigos = ['sobrecarga_academica', 'qualidade_sono', 'ansiedade', 'organizacao', 'pertencimento']
    const metrica = String(filtros.metrica || 'sobrecarga_academica')
    if (!codigos.includes(metrica)) {
        const error = new Error('Metrica solicitada inexistente.')
        error.code = 'DADOS_INVALIDOS'
        throw error
    }
    const nomeMetrica = ({ sobrecarga_academica: 'Sobrecarga academica', qualidade_sono: 'Qualidade do sono - indicador de acesso noturno', ansiedade: 'Ansiedade aos estudos', organizacao: 'Organizacao', pertencimento: 'Pertencimento' })[metrica]
    const indicadoresMap = { ansiedade: 'ansiedade_estudos', sobrecarga_academica: 'sobrecarga_academica', qualidade_sono: 'qualidade_sono', organizacao: 'organizacao', pertencimento: 'pertencimento' }
    const itemMetrica = consolidado.indicadores.find((item) => item.codigo === indicadoresMap[metrica])
    const porTurma = consulta.resultados.map((item) => {
        const indicador = (item.resultado.indicadores || []).find((dado) => dado.codigo === metrica || dado.mapeamento_painel?.turmas === metrica || dado.mapeamento_painel?.panorama === metrica || (metrica === 'ansiedade' && dado.codigo === 'ansiedade'))
        return {
            turma: { id: Number(item.turma.id_turma), nome: item.turma.turma },
            curso: { id: Number(item.turma.id_curso), nome: item.turma.curso },
            amostra_suficiente: Boolean(item.resultado.amostra_suficiente),
            percentual: item.resultado.amostra_suficiente && indicador ? Number(indicador.percentual_da_turma ?? indicador.percentual_normalizado ?? 0) : null
        }
    })
    return {
        filtros_metrica: { metrica_selecionada: metrica, periodo_filtro: filtros.periodo || 'ultimos_30_dias' },
        detalhe_metrica: {
            titulo: nomeMetrica,
            descricao: metrica === 'qualidade_sono' ? 'Indicador comportamental calculado a partir de acessos ao aplicativo entre 22h e 6h; nao representa diagnostico clinico ou medicao direta do sono.' : 'Indicador coletivo calculado a partir de avaliacoes dos estudantes, sem exposicao de respostas individuais.',
            percentual_atual: itemMetrica?.percentual ?? null,
            variacao_percentual: null,
            tendencia: 'sem_historico',
            status: itemMetrica?.percentual === undefined ? 'indisponivel' : (['sobrecarga_academica','qualidade_sono','ansiedade'].includes(metrica) ? (itemMetrica.percentual < 50 ? 'bom' : (itemMetrica.percentual === 50 ? 'cuidado' : 'ruim')) : (itemMetrica.percentual > 50 ? 'bom' : (itemMetrica.percentual === 50 ? 'cuidado' : 'ruim'))),
            series: [{ data: consulta.periodo.fim, valor: itemMetrica?.percentual ?? null }]
        },
        painel_filtros: { cursos: await painelDAO.listarCursosComTurmas(idInstituicao), turmas_selecionadas_ids: filtros.turmas_ids || [], cursos_selecionados_ids: filtros.cursos_ids || [] },
        resultados_turmas: porTurma,
        cobertura: { turmas_consultadas: consolidado.total_turmas_consultadas, turmas_com_amostra: consolidado.turmas_com_amostra }
    }
}

// ---| Export das Funções |---
module.exports = {
    requisitarIndicadoresTurma,
    normalizarPeriodo,
    consultarTurmas,
    consolidar,
    obterPanorama,
    obterDetalheTurmas
}