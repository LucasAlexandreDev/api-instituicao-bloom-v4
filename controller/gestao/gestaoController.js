/*****************************************************************************
 * Objective  : Arquivo responsável por validar e controlar eventos, comunicados, salas, turmas e matérias institucionais no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import dos DAOs e Módulos Auxiliares |---
const gestaoDAO                                                                                                                    = require('../../model/DAO/gestao/gestaoDAO')
const midiaRecurso                                                                                                                 = require('../../utils/midiaRecurso')
const { enviarResposta, enviarErroInterno }                                                                                        = require('../../config/configMessages')
const { normalizarPaginacao }                                                                                                      = require('../../utils/paginacao')
const { textoValido, inteiroPositivo, dataValida, horaValida, horariosEmOrdem, urlValida, bitValido, paraBit, normalizarPerfil }   = require('../../utils/validacao')

// ---| Constantes de Configuração |---
const RECORRENCIAS     = ['nao_se_repete', 'se_repete']
const TIPOS_COMUNICADO = gestaoDAO.TIPOS_COMUNICADO
const TIPOS_EVENTO     = ['Palestras', 'Oficinas', 'Campanhas', 'Festas', 'Reuniões']

// ---| Funções Auxiliares de Normalização e Validação |---

// Função auxiliar responsável por validar se uma URL obrigatória respeita o formato e tamanho máximo de 255 caracteres
const urlObrigatoriaValida = (valor) => textoValido(valor, 255, true) && urlValida(valor)

// Função auxiliar responsável por normalizar strings de tipo removendo acentos e convertendo para minúsculas
const normalizarTipo = (tipo) => String(tipo || '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .trim()

// Função auxiliar responsável por converter os rótulos de recorrência para o padrão aceito no banco
const normalizarRecorrencia = (valor) => valor === 'Não se repete'
    ? 'nao_se_repete'
    : valor === 'Se repete'
        ? 'se_repete'
        : valor

// Função auxiliar responsável por validar o campo opcional de recorrência
const recorrenciaValida = (valor) => valor === undefined || RECORRENCIAS.includes(normalizarRecorrencia(valor))

// Função auxiliar responsável por validar o filtro de status nas listagens de recursos
const statusValido = (valor) => valor === undefined || ['todas', 'ativos', 'inativos', 'ativas', 'inativas'].includes(String(valor).toLowerCase())

// Função auxiliar responsável por validar listas de identificadores inteiros positivos sem duplicidade
const idsArrayValido = (valor, obrigatorio = false) => {
    if (valor === undefined && !obrigatorio) return true
    if (!Array.isArray(valor) || (obrigatorio && valor.length === 0)) return false

    return valor.every((id) => inteiroPositivo(id)) && new Set(valor.map(Number)).size === valor.length
}

// Função auxiliar responsável por mapear exceções de domínio e delegar falhas genéricas ao tratamento padrão
const erroInterno = (response, error, nome) => {
    if (error.code === 'EVENTO_JA_VINCULADO_A_COMUNICADO') return enviarResposta(response, 'CONFLITO', {}, error.message)
    if (error.code === 'RELACIONAMENTO_NAO_AUTORIZADO') return enviarResposta(response, 'INSTITUICAO_NAO_AUTORIZADA', {}, error.message)
    if (error.code === 'DADOS_INVALIDOS')               return enviarResposta(response, 'DADOS_INVALIDOS', {}, error.message)
    if (error.code === 'CODIGO_TURMA_NAO_GERADO')       return enviarResposta(response, 'ERRO_INTERNO', {}, 'Nao foi possivel gerar o codigo da turma. Tente novamente.')
    if (error.code === 'EVENTO_COM_HISTORICO_FINANCEIRO') return enviarResposta(response, 'DADOS_INVALIDOS', {}, error.message)

    return enviarErroInterno(response, error, nome)
}

// ---| Funções de Validação por Recurso Institucional |---

// Função responsável por validar os dados de criação ou atualização de um evento institucional
const validarEvento = (dados, parcial = false) => {
    const exige = (campo, valido) => (parcial && dados[campo] === undefined) || valido

    if (!exige('nome',           textoValido(dados.nome, 150, true)))       return 'nome'
    if (!exige('tipo',           textoValido(dados.tipo, 100, true)))       return 'tipo'
    if (!exige('descricao',      textoValido(dados.descricao, 5000, true))) return 'descricao'
    if (!exige('data_evento',    dataValida(dados.data_evento)))            return 'data_evento'
    if (!exige('horario_inicio', horaValida(dados.horario_inicio)))         return 'horario_inicio'
    if (!exige('horario_fim',    horaValida(dados.horario_fim)))            return 'horario_fim'
    if (!exige('url_imagem',     urlObrigatoriaValida(dados.url_imagem)))   return 'url_imagem'

    if (dados.local_do_evento !== undefined && dados.local_do_evento !== null && !textoValido(dados.local_do_evento,150)) return 'local_do_evento'
    if (!recorrenciaValida(dados.recorrencia)) return 'recorrencia'
    if (!idsArrayValido(dados.ids_turmas))     return 'ids_turmas'

    if (dados.custo !== undefined && (!Number.isFinite(Number(dados.custo)) || Number(dados.custo) < 0 || Number(dados.custo) > 999999.99)) return 'custo'
    if (dados.tipo_custo !== undefined && !['gratuito', 'pago'].includes(String(dados.tipo_custo).toLowerCase())) return 'tipo_custo'
    if (String(dados.tipo_custo || '').toLowerCase() === 'pago' && ((!parcial && dados.custo === undefined) || (dados.custo !== undefined && Number(dados.custo) <= 0))) return 'custo'
    if (String(dados.tipo_custo || '').toLowerCase() === 'gratuito' && dados.custo !== undefined && Number(dados.custo) !== 0) return 'custo'

    if (dados.horario_inicio && dados.horario_fim && !horariosEmOrdem(dados.horario_inicio, dados.horario_fim)) {
        return 'horario_fim'
    }

    if (dados.observacoes !== undefined && dados.observacoes !== null && !textoValido(dados.observacoes, 5000)) {
        return 'observacoes'
    }

    return null
}

// Função responsável por validar os dados de criação ou atualização de um comunicado institucional
const validarComunicado = (dados, parcial = false) => {
    const exige = (campo, valido) => (parcial && dados[campo] === undefined) || valido

    if (Object.prototype.hasOwnProperty.call(dados, 'permitir_perguntas')) return 'permitir_perguntas_anonimas'
    for (const campo of ['permitir_comentarios','permitir_perguntas_anonimas']) { if (dados[campo] !== undefined && typeof dados[campo] !== 'boolean') return campo }
    if (!exige('nome',            textoValido(dados.nome, 150, true)))       return 'nome'
    if (!exige('tipo',            TIPOS_COMUNICADO.includes(dados.tipo)))    return 'tipo'
    if (!exige('descricao',       textoValido(dados.descricao, 5000, true))) return 'descricao'
    if (!exige('data_comunicado', dataValida(dados.data_comunicado)))        return 'data_comunicado'
    if (!exige('horario_inicio',  horaValida(dados.horario_inicio)))         return 'horario_inicio'
    if (!exige('horario_fim',     horaValida(dados.horario_fim)))            return 'horario_fim'
    if (!exige('url_imagem',      urlObrigatoriaValida(dados.url_imagem)))   return 'url_imagem'
    if (!exige('conteudo',        textoValido(dados.conteudo, 30000, true))) return 'conteudo'
    if (dados.id_evento !== undefined && dados.id_evento !== null && !inteiroPositivo(dados.id_evento)) return 'id_evento'

    if (!recorrenciaValida(dados.recorrencia))        return 'recorrencia'
    if (!idsArrayValido(dados.ids_salas, !parcial))   return 'ids_salas'
    if (!idsArrayValido(dados.ids_tags))              return 'ids_tags'

    if (dados.horario_inicio && dados.horario_fim && !horariosEmOrdem(dados.horario_inicio, dados.horario_fim)) {
        return 'horario_fim'
    }

    if (dados.observacoes !== undefined && dados.observacoes !== null && !textoValido(dados.observacoes, 5000)) {
        return 'observacoes'
    }

    return null
}

// Função responsável por validar os dados de criação ou atualização de uma sala institucional
const validarSala = (dados, parcial = false) => {
    const exige = (campo, valido) => (parcial && dados[campo] === undefined) || valido

    if (!exige('nome',             textoValido(dados.nome, 150, true)))             return 'nome'
    if (!exige('capacidade',       inteiroPositivo(dados.capacidade)))              return 'capacidade'
    if (!exige('id_tipo_sala',     inteiroPositivo(dados.id_tipo_sala)))            return 'id_tipo_sala'
    if (dados.id_midia_icone !== undefined && dados.id_midia_icone !== null && !inteiroPositivo(dados.id_midia_icone)) return 'id_midia_icone'

    if (dados.ativa !== undefined && !bitValido(dados.ativa)) return 'ativa'

    if (dados.descricao !== undefined && dados.descricao !== null && !textoValido(dados.descricao, 3000)) {
        return 'descricao'
    }

    return null
}

// Função responsável por validar os dados de criação ou atualização de uma matéria institucional
const validarMateria = (dados, parcial = false) => {
    const exige = (campo, valido) => (parcial && dados[campo] === undefined) || valido

    if (!exige('nome',       textoValido(dados.nome, 100, true)))          return 'nome'
    if (!exige('sigla',      textoValido(dados.sigla, 10, true)))          return 'sigla'
    if (!exige('ids_cursos', idsArrayValido(dados.ids_cursos, true)))      return 'ids_cursos'
    if (!exige('ativa',      bitValido(dados.ativa)))                      return 'ativa'
    if (dados.id_midia_icone !== undefined && dados.id_midia_icone !== null && !inteiroPositivo(dados.id_midia_icone)) return 'id_midia_icone'

    if (dados.descricao !== undefined && dados.descricao !== null && !textoValido(dados.descricao, 3000)) {
        return 'descricao'
    }

    return null
}

// Função responsável por validar os dados, intervalos e grade de matérias de uma turma institucional
const validarTurma = (dados, parcial = false) => {
    const exige = (campo, valido) => (parcial && dados[campo] === undefined) || valido

    if (!exige('nome',                 textoValido(dados.nome, 50, true)))        return 'nome'
    if (!exige('id_curso',             inteiroPositivo(dados.id_curso)))          return 'id_curso'
    if (!exige('id_turno',             inteiroPositivo(dados.id_turno)))          return 'id_turno'
    if (!exige('horario_inicio_aulas', horaValida(dados.horario_inicio_aulas)))   return 'horario_inicio_aulas'
    if (!exige('horario_fim_aulas',    horaValida(dados.horario_fim_aulas)))      return 'horario_fim_aulas'

    if (dados.horario_inicio_aulas && dados.horario_fim_aulas && !horariosEmOrdem(dados.horario_inicio_aulas, dados.horario_fim_aulas)) {
        return 'horario_fim_aulas'
    }

    if (!exige('ativa', bitValido(dados.ativa))) return 'ativa'
    if (dados.id_midia_icone !== undefined && dados.id_midia_icone !== null && !inteiroPositivo(dados.id_midia_icone)) return 'id_midia_icone'

    if (dados.intervalos !== undefined && (
        !Array.isArray(dados.intervalos) ||
        dados.intervalos.some((item) => !item || !horaValida(item.horario_inicio) || !horaValida(item.horario_fim) || !horariosEmOrdem(item.horario_inicio, item.horario_fim))
    )) {
        return 'intervalos'
    }

    if (dados.materias !== undefined) {
        if (!Array.isArray(dados.materias)) return 'materias'

        for (const materia of dados.materias) {
            if (!inteiroPositivo(materia.id_materia)) return 'materias.id_materia'
            if (!inteiroPositivo(materia.id_sala))    return 'materias.id_sala'
            if (!horaValida(materia.horario_inicio) || !horaValida(materia.horario_fim) || !horariosEmOrdem(materia.horario_inicio, materia.horario_fim)) {
                return 'materias.horario'
            }
            if (!idsArrayValido(materia.ids_dias, true)) return 'materias.ids_dias'
        }
    }

    if (dados.descricao !== undefined && dados.descricao !== null && !textoValido(dados.descricao, 3000)) {
        return 'descricao'
    }

    return null
}

// ---| Factory de Controladores de Gestão Institucional |---

// Função factory responsável por construir os handlers CRUD completos (listar, obter, criar, atualizar e excluir) para o recurso informado
const criarControlador = (recurso) => {
    const configuracoes = {
        eventos     : { chave: 'eventos',     idCampo: 'id_evento',     validar: validarEvento,     listar: gestaoDAO.listarEventos,     obter: gestaoDAO.obterEvento,     criar: gestaoDAO.criarEvento,     atualizar: gestaoDAO.atualizarEvento     },
        comunicados : { chave: 'comunicados', idCampo: 'id_comunicado', validar: validarComunicado, listar: gestaoDAO.listarComunicados, obter: gestaoDAO.obterComunicado, criar: gestaoDAO.criarComunicado, atualizar: gestaoDAO.atualizarComunicado },
        salas       : { chave: 'salas',       idCampo: 'id_sala',       validar: validarSala,       listar: gestaoDAO.listarSalas,       obter: gestaoDAO.obterSala,       criar: gestaoDAO.criarSala,       atualizar: gestaoDAO.atualizarSala       },
        turmas      : { chave: 'turmas',      idCampo: 'id_turma',      validar: validarTurma,      listar: gestaoDAO.listarTurmas,      obter: gestaoDAO.obterTurma,      criar: gestaoDAO.criarTurma,      atualizar: gestaoDAO.atualizarTurma      },
        materias    : { chave: 'materias',    idCampo: 'id_materia',    validar: validarMateria,    listar: gestaoDAO.listarMaterias,    obter: gestaoDAO.obterMateria,    criar: gestaoDAO.criarMateria,    atualizar: gestaoDAO.atualizarMateria    }
    }

    const config = configuracoes[recurso]

    // Função responsável por listar os registros do recurso com filtros específicos e paginação
    const listar = async (request, response) => {
        const paginacao = normalizarPaginacao(request.query)
        if (paginacao.erro) return enviarResposta(response, 'PAGINACAO_INVALIDA', {}, paginacao.erro)

        if (['salas', 'turmas', 'materias'].includes(recurso) && !statusValido(request.query.status)) {
            return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'status')
        }

        if (recurso === 'materias' && request.query.id_curso !== undefined && !inteiroPositivo(request.query.id_curso)) {
            return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id_curso')
        }

        if (recurso === 'eventos' && request.query.tipo && !['todos', 'palestras', 'oficinas', 'campanhas', 'festas', 'reunioes', 'palestra', 'oficina', 'campanha', 'festa', 'reuniao'].includes(normalizarTipo(request.query.tipo))) {
            return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'tipo')
        }

        if (recurso === 'eventos' && request.query.data_inicio && !dataValida(request.query.data_inicio)) {
            return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'data_inicio')
        }

        if (recurso === 'eventos' && request.query.data_fim && !dataValida(request.query.data_fim)) {
            return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'data_fim')
        }

        if (recurso === 'comunicados' && request.query.tipo && normalizarTipo(request.query.tipo) !== 'todos' && !TIPOS_COMUNICADO.some((tipo) => normalizarTipo(tipo) === normalizarTipo(request.query.tipo))) {
            return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'tipo')
        }

        try {
            const resultado = await config.listar(request.idInstituicao, request.query, paginacao)

            return enviarResposta(response, 'SUCESSO', {
                [config.chave] : resultado.registros,
                cards          : resultado.cards,
                paginacao      : resultado.paginacao
            })
        } catch (error) {
            return erroInterno(response, error, `listar_${recurso}`)
        }
    }

    // Função responsável por consultar um registro específico do recurso pelo seu ID
    const obter = async (request, response) => {
        const id = Number(request.params.id)
        if (!inteiroPositivo(id)) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id')

        try {
            const item = await config.obter(id, request.idInstituicao)
            if (!item) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

            return enviarResposta(response, 'SUCESSO', {
                [recurso.slice(0, -1)]: item
            })
        } catch (error) {
            return erroInterno(response, error, `obter_${recurso}`)
        }
    }

    // Função responsável por validar os dados e criar um novo registro do recurso na instituição
    const criar = async (request, response) => {
        const dados         = request.body || {}
        if (dados.id_midia_icone === '') dados.id_midia_icone = null
        const erroValidacao = config.validar(dados)

        if (erroValidacao) return enviarResposta(response, 'DADOS_INVALIDOS', {}, erroValidacao)

        if (recurso === 'comunicados') {
            const perfil        = normalizarPerfil(request.usuarioAutenticado && request.usuarioAutenticado.tipo_perfil)
            const idFuncionario = perfil === 'funcionario' ? Number(request.usuarioAutenticado.id_funcionario) : null

            if (perfil === 'funcionario' && !inteiroPositivo(idFuncionario)) {
                return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id_funcionario')
            }

            try {
                const id = await config.criar(
                    { ...dados, recorrencia: normalizarRecorrencia(dados.recorrencia) },
                    request.idInstituicao,
                    idFuncionario
                )

                const item = await config.obter(Number(id), request.idInstituicao)

                return enviarResposta(response, 'RECURSO_CRIADO', {
                    comunicado     : item,
                    id_instituicao : request.idInstituicao
                })
            } catch (error) {
                return erroInterno(response, error, `criar_${recurso}`)
            }
        }

        let idMidiaCriada = null
        try {
            const preparado = await midiaRecurso.prepararMidiaRecurso(request, recurso.slice(0, -1), dados)
            idMidiaCriada = preparado.idMidiaCriada
            const dadosNormalizados = {
                ...preparado.dados,
                recorrencia: normalizarRecorrencia(dados.recorrencia)
            }
            if (recurso === 'eventos' && String(dados.tipo_custo || '').toLowerCase() === 'gratuito') dadosNormalizados.custo = 0

            const resultado = await config.criar(dadosNormalizados, request.idInstituicao, request.usuarioAutenticado?.id_usuario)
            const id        = resultado && typeof resultado === 'object' ? Number(resultado.id) : Number(resultado)
            const item      = await config.obter(id, request.idInstituicao)

            if (recurso === 'turmas') {
                const qrCodeDataUrl = resultado.codigo_acesso
                    ? await require('../../service/qrCode/qrCodeService').gerarDataUrl(resultado.codigo_acesso)
                    : null

                return enviarResposta(response, 'RECURSO_CRIADO', {
                    turma         : item,
                    codigo_acesso : {
                        codigo           : resultado.codigo_acesso,
                        qr_code_data_url : qrCodeDataUrl,
                        expira_em        : resultado.expira_em,
                        validade_minutos : resultado.validade_minutos,
                        utilizacao       : resultado.utilizacao,
                        limite_usos      : resultado.limite_usos
                    },
                    id_instituicao: request.idInstituicao
                })
            }

            return enviarResposta(response, 'RECURSO_CRIADO', {
                [recurso.slice(0, -1)] : item,
                id_instituicao         : request.idInstituicao
            })
        } catch (error) {
            await midiaRecurso.descartarMidiaCriada(idMidiaCriada)
            if (error.code === 'RELACIONAMENTO_NAO_AUTORIZADO') return enviarResposta(response, 'DADOS_INVALIDOS', {}, error.message)
            if (error.code === 'DADOS_INVALIDOS' || error.code === 'ARQUIVO_INVALIDO') return enviarResposta(response, 'DADOS_INVALIDOS', {}, error.message)
            if (error.code === 'LIMITE_ARQUIVO') return enviarResposta(response, 'CORPO_MUITO_GRANDE', {}, error.message)
            return erroInterno(response, error, `criar_${recurso}`)
        }
    }

    // Função responsável por validar os dados parciais e atualizar um registro existente do recurso
    const atualizar = async (request, response) => {
        const id    = Number(request.params.id)
        const dados = request.body || {}
        if (dados.id_midia_icone === '') dados.id_midia_icone = null

        if (!inteiroPositivo(id)) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id')

        const erroValidacao = config.validar(dados, true)
        if (erroValidacao) return enviarResposta(response, 'DADOS_INVALIDOS', {}, erroValidacao)

        let idMidiaCriada = null
        try {
            const itemAnterior = await config.obter(id, request.idInstituicao)
            if (!itemAnterior) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

            const preparado = await midiaRecurso.prepararMidiaRecurso(request, recurso.slice(0, -1), dados)
            idMidiaCriada = preparado.idMidiaCriada
            const dadosAtualizados = { ...preparado.dados, recorrencia: normalizarRecorrencia(dados.recorrencia) }
            if (recurso === 'eventos' && String(dados.tipo_custo || '').toLowerCase() === 'gratuito') dadosAtualizados.custo = 0

            const atualizado = await config.atualizar(id, dadosAtualizados, request.idInstituicao)
            if (!atualizado) {
                await midiaRecurso.descartarMidiaCriada(idMidiaCriada)
                return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')
            }

            const item = await config.obter(id, request.idInstituicao)
            if (dadosAtualizados.id_midia_icone !== undefined) {
                await midiaRecurso.limparMidiaAnterior(itemAnterior.id_midia_icone, item.id_midia_icone)
            }

            return enviarResposta(response, 'SUCESSO', {
                [recurso.slice(0, -1)] : item,
                atualizado             : true
            })
        } catch (error) {
            await midiaRecurso.descartarMidiaCriada(idMidiaCriada)
            if (error.code === 'RELACIONAMENTO_NAO_AUTORIZADO') return enviarResposta(response, 'DADOS_INVALIDOS', {}, error.message)
            if (error.code === 'DADOS_INVALIDOS' || error.code === 'ARQUIVO_INVALIDO') return enviarResposta(response, 'DADOS_INVALIDOS', {}, error.message)
            if (error.code === 'LIMITE_ARQUIVO') return enviarResposta(response, 'CORPO_MUITO_GRANDE', {}, error.message)
            return erroInterno(response, error, `atualizar_${recurso}`)
        }
    }

    // Função responsável por excluir (física ou logicamente) um registro do recurso na instituição
    const excluir = async (request, response) => {
        const id = Number(request.params.id)
        if (!inteiroPositivo(id)) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id')

        try {
            const itemAnterior = await config.obter(id, request.idInstituicao)
            if (!itemAnterior) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

            const excluido = await gestaoDAO.excluir(recurso, id, request.idInstituicao)
            if (!excluido) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

            const exclusaoLogica = ['materias', 'salas', 'turmas'].includes(recurso)
            const itemFinal      = exclusaoLogica
                ? await config.obter(id, request.idInstituicao)
                : itemAnterior

            return enviarResposta(response, 'SUCESSO', {
                [recurso.slice(0, -1)] : itemFinal || itemAnterior,
                excluido               : true,
                exclusao_logica        : exclusaoLogica
            })
        } catch (error) {
            return erroInterno(response, error, `excluir_${recurso}`)
        }
    }

    return {
        listar,
        obter,
        criar,
        atualizar,
        excluir
    }
}

// ---| Instâncias dos Controladores por Recurso |---
const eventos     = criarControlador('eventos')
const comunicados = criarControlador('comunicados')
const salas       = criarControlador('salas')
const turmas      = criarControlador('turmas')
const materias    = criarControlador('materias')

// ---| Funções Específicas de Salas, Turmas e Catálogos de Tipos |---

// Função responsável por ativar ou inativar o status operacional de uma sala institucional
const atualizarStatusSala = async (request, response) => {
    const id = Number(request.params.id)

    if (!inteiroPositivo(id) || !bitValido(request.body && request.body.ativa)) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'ativa')
    }

    try {
        const alterado = await gestaoDAO.alterarStatusSala(id, request.idInstituicao, paraBit(request.body.ativa))
        if (!alterado) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

        const sala = await gestaoDAO.obterSala(id, request.idInstituicao)

        return enviarResposta(response, 'SUCESSO', {
            sala       : sala,
            atualizado : true
        })
    } catch (error) {
        return erroInterno(response, error, 'atualizar_status_sala')
    }
}

// Função responsável por gerar e renovar o código temporário de acesso para ingresso de estudantes na turma
const renovarCodigoTurma = async (request, response) => {
    const id = Number(request.params.id)
    if (!inteiroPositivo(id)) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id')

    try {
        const codigo = await gestaoDAO.renovarCodigoTurma(id, request.idInstituicao, request.usuarioAutenticado?.id_usuario)
        if (!codigo) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')

        const turma = await gestaoDAO.obterTurma(id, request.idInstituicao)
        const qrCodeDataUrl = await require('../../service/qrCode/qrCodeService').gerarDataUrl(codigo.codigo)

        return enviarResposta(response, 'SUCESSO', {
            turma         : turma,
            codigo_acesso : {
                codigo           : codigo.codigo,
                qr_code_data_url : qrCodeDataUrl,
                criado_em        : codigo.criado_em,
                expira_em        : codigo.expira_em,
                validade_minutos : 15,
                utilizacao       : 'MULTIPLOS_ESTUDANTES',
                limite_usos      : null
            }
        })
    } catch (error) {
        if (error.code === 'TURNO_NAO_CONFIGURADO') {
            return enviarResposta(response, 'DADOS_INVALIDOS', {}, error.message)
        }

        return erroInterno(response, error, 'renovar_codigo_turma')
    }
}

// Função responsável por cancelar o evento e iniciar o fluxo automático de reembolso dos pagamentos aprovados
const cancelarEvento = async (request, response) => {
    const id = Number(request.params.id)
    if (!inteiroPositivo(id)) return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id')

    try {
        const resultado = await gestaoDAO.cancelarEvento(id, request.idInstituicao)
        if (!resultado) return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')
        return enviarResposta(response, 'SUCESSO', { cancelamento: resultado })
    } catch (error) {
        return erroInterno(response, error, 'cancelar_evento')
    }
}

// Função responsável por retornar os tipos de comunicados disponíveis para filtro e cadastro
const listarTiposComunicado = async (request, response) => enviarResposta(response, 'SUCESSO', {
    tipos_comunicado: ['Todos', ...TIPOS_COMUNICADO]
})

// Função responsável por retornar os tipos de eventos disponíveis para filtro e cadastro
const listarTiposEvento = async (request, response) => enviarResposta(response, 'SUCESSO', {
    tipos_evento: ['Todos', ...TIPOS_EVENTO]
})

// ---| Export das Funções e Subcontrollers |---
module.exports = {
    eventos,
    comunicados,
    salas,
    turmas,
    materias,
    atualizarStatusSala,
    renovarCodigoTurma,
    cancelarEvento,
    listarTiposComunicado,
    listarTiposEvento
}