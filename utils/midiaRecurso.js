// Funções auxiliares para tratar imagens enviadas diretamente nos CRUDs institucionais.
const armazenamentoService = require('../service/armazenamento/armazenamentoService')

const RECURSOS_COM_ICONE = new Set(['curso', 'materia', 'turma', 'sala'])

// Recebe um arquivo multipart ou um id_midia_icone já existente e prepara os dados do CRUD.
const prepararMidiaRecurso = async (request, recurso, dados) => {
    if (!RECURSOS_COM_ICONE.has(recurso)) return { dados, idMidiaCriada: null }

    const resultado = { ...dados }
    if (request.file) {
        if (resultado.id_midia_icone !== undefined && resultado.id_midia_icone !== null && resultado.id_midia_icone !== '') {
            const error = new Error('Envie o arquivo no campo file ou informe id_midia_icone, nao os dois.')
            error.code = 'DADOS_INVALIDOS'
            throw error
        }

        const midia = await armazenamentoService.enviarArquivo(
            request.idInstituicao,
            request.usuarioAutenticado && request.usuarioAutenticado.id_usuario,
            request.file,
            `icone_${recurso}`
        )

        resultado.id_midia_icone = midia.id_midia
        return { dados: resultado, idMidiaCriada: midia.id_midia }
    }

    if (resultado.id_midia_icone === '') resultado.id_midia_icone = null
    if (resultado.id_midia_icone !== undefined && resultado.id_midia_icone !== null) {
        const id = Number(resultado.id_midia_icone)
        if (!Number.isInteger(id) || id <= 0) {
            const error = new Error('id_midia_icone deve ser um inteiro positivo ou nulo.')
            error.code = 'DADOS_INVALIDOS'
            throw error
        }
        resultado.id_midia_icone = id
    }

    return { dados: resultado, idMidiaCriada: null }
}

// Remove um upload novo quando o CRUD falha antes de vinculá-lo.
const descartarMidiaCriada = async (idMidia) => {
    if (!idMidia) return
    try {
        await armazenamentoService.removerMidiaSeNaoVinculada(idMidia)
    } catch (error) {
        console.error('[Bloom][API-Instituicao][limpar_midia]', error.code || 'FALHA_AO_LIMPAR_MIDIA')
    }
}

// Remove a imagem anterior somente quando ela deixou de ser utilizada por todos os recursos.
const limparMidiaAnterior = async (idAnterior, idAtual) => {
    if (!idAnterior || Number(idAnterior) === Number(idAtual)) return
    try {
        await armazenamentoService.removerMidiaSeNaoVinculada(idAnterior)
    } catch (error) {
        console.error('[Bloom][API-Instituicao][limpar_midia_anterior]', error.code || 'FALHA_AO_LIMPAR_MIDIA')
    }
}

module.exports = { prepararMidiaRecurso, descartarMidiaCriada, limparMidiaAnterior }
