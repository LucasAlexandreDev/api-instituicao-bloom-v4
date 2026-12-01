/*****************************************************************************
 * Objective  : Arquivo DAO responsável por executar todas as operações institucionais solicitadas pela API de Estudante (vínculos, matrículas, contexto acadêmico, aulas, eventos, feed, redes de apoio, denúncias e chat anônimo), bem como o gerenciamento institucional de denúncias, interações e locais no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Import de Bibliotecas |---
const crypto = require('crypto')

// ---| Import da Conexão com o Banco de Dados |---
const conexao = require('../../database_config/knexConfig')

// ---| Funções Utilitárias e Helpers de Validação |---

// Função auxiliar responsável por criar uma instância de Error com código semântico
const erro = (codigo, mensagem = codigo) => Object.assign(new Error(mensagem), { code: codigo })

// Função auxiliar responsável por retornar a data/hora atual
const agora = () => new Date()

// Função auxiliar responsável por retornar a data atual no formato ISO (YYYY-MM-DD)
const agenda = require('../../../service/integracao/agendaAcademica')
const dataHoje = () => agenda.agoraLocal().data

// Função auxiliar responsável por validar se um valor é um número inteiro positivo seguro
const inteiro = (valor) => Number.isSafeInteger(Number(valor)) && Number(valor) > 0

// Função auxiliar responsável por converter arrays, JSON strings ou listas separadas por vírgula em inteiros positivos
const normalizarLista = (valor) => {
    if (Array.isArray(valor)) return valor.map(Number).filter(inteiro)
    if (valor === undefined || valor === null || valor === '') return []

    if (typeof valor === 'string') {
        try {
            return normalizarLista(JSON.parse(valor))
        } catch (error) {
            return valor
                .split(',')
                .map((item) => Number(item.trim()))
                .filter(inteiro)
        }
    }

    return []
}

// Função auxiliar responsável por limitar o tamanho de paginação dentro de um intervalo seguro
const limitar = (valor, padrao = 30, maximo = 100) => {
    const numero = Number.isInteger(Number(valor)) ? Number(valor) : padrao
    return Math.min(maximo, Math.max(1, numero))
}

// Função auxiliar responsável por validar o formato e gerar o hash HMAC-SHA256 do código de acesso da turma
const obterHashCodigo = (codigo) => {
    const segredo = String(process.env.CODIGO_ACESSO_TURMA_SECRET || '').trim()

    if (segredo.length < 32) {
        throw erro('CONFIGURACAO_AUSENTE', 'CODIGO_ACESSO_TURMA_SECRET ausente ou invalido')
    }

    const valor = String(codigo || '').trim().toUpperCase().replace(/\s+/g, '')

    if (!/^[A-HJ-NP-Z2-9]{6}$/.test(valor)) {
        throw erro('DADOS_INVALIDOS', 'Codigo de acesso invalido.')
    }

    return crypto
        .createHmac('sha256', segredo)
        .update(valor)
        .digest('hex')
}

// ---| Funções Base de Aluno e Matrícula |---

// Função responsável por consultar os dados básicos do aluno e sua conta de usuário vinculada
const buscarAluno = async (idAluno, transacao = conexao) => {
    return transacao('tbl_aluno as aluno')
        .innerJoin('tbl_usuario as usuario', 'usuario.id', 'aluno.id_usuario')
        .where('aluno.id', idAluno)
        .first(
            'aluno.id as id_aluno',
            'usuario.id as id_usuario',
            'usuario.nome',
            'usuario.email'
        )
}

// Função responsável por listar todas as matrículas ativas de um aluno (opcionalmente filtradas por instituição)
const buscarMatriculasAtivas = async (idAluno, idInstituicao = null, transacao = conexao) => {
    const consulta = transacao('tbl_matricula as matricula')
        .innerJoin('tbl_instituicao as instituicao', 'instituicao.id', 'matricula.id_instituicao')
        .innerJoin('tbl_turma as turma',             'turma.id',       'matricula.id_turma')
        .innerJoin('tbl_curso as curso',             'curso.id',       'turma.id_curso')
        .leftJoin('tbl_turno as turno',              'turno.id',       'matricula.id_turno')
        .where({
            'matricula.id_aluno' : idAluno,
            'matricula.ativa'    : 1
        })

    if (idInstituicao !== null) {
        consulta.andWhere('matricula.id_instituicao', idInstituicao)
    }

    return consulta
        .select(
            'matricula.id as id_matricula',
            'matricula.id_aluno',
            'matricula.id_instituicao',
            'matricula.id_turma',
            'matricula.id_turno',
            'matricula.data_de_entrada',
            'matricula.nivel',
            'matricula.xp_atual',
            'instituicao.nome as nome_instituicao',
            'turma.nome as nome_turma',
            'curso.id as id_curso',
            'curso.nome as nome_curso',
            'turno.nome as nome_turno',
            'turma.horario_inicio_aulas',
            'turma.horario_fim_aulas'
        )
        .orderBy('instituicao.nome', 'asc')
}

// Função responsável por exigir que o estudante possua matrícula ativa na instituição informada
const exigirMatriculaAtiva = async (idAluno, idInstituicao, transacao = conexao) => {
    const matriculas = await buscarMatriculasAtivas(idAluno, idInstituicao, transacao)
    const matricula  = matriculas[0] || null

    if (!matricula) {
        throw erro('VINCULO_NAO_ENCONTRADO', 'O estudante nao possui matricula ativa nesta instituicao.')
    }

    return matricula
}

// ---| Instituições, Vínculos e Controle de Acesso de Mídia |---

// Função responsável por listar todas as instituições nas quais o estudante possui matrícula ativa
const listarInstituicoes = async (idAluno) => {
    const registros = await conexao('tbl_matricula as matricula')
        .innerJoin('tbl_instituicao as instituicao', 'instituicao.id', 'matricula.id_instituicao')
        .innerJoin('tbl_turma as turma',             'turma.id',       'matricula.id_turma')
        .innerJoin('tbl_curso as curso',             'curso.id',       'turma.id_curso')
        .innerJoin('tbl_endereco as endereco',       'endereco.id',    'instituicao.id_endereco')
        .leftJoin('tbl_estado as estado',            'estado.id',      'endereco.id_estado')
        .leftJoin('tbl_cidade as cidade',            'cidade.id',      'endereco.id_cidade')
        .leftJoin('tbl_preferencia_vinculo_institucional as preferencia', function () {
            this.on('preferencia.id_instituicao', 'matricula.id_instituicao')
                .andOn('preferencia.id_aluno', 'matricula.id_aluno')
        })
        .where({
            'matricula.id_aluno' : idAluno,
            'matricula.ativa'    : 1
        })
        .distinct(
            'instituicao.id',
            'instituicao.nome',
            'instituicao.email',
            'instituicao.telefone',
            'instituicao.logo',
            'instituicao.foto_da_unidade as banner_capa_url',
            'instituicao.site',
            'instituicao.verificada',
            'cidade.nome as cidade',
            'estado.sigla as uf',
            'preferencia.notificacoes_ativas'
        )
        .orderBy('instituicao.nome', 'asc')

    return registros.map((item) => ({
        id                  : Number(item.id),
        nome                : item.nome,
        email               : item.email,
        telefone            : item.telefone,
        logo_url            : item.logo,
        banner_capa_url     : item.banner_capa_url,
        site                : item.site,
        verificada          : Boolean(Number(item.verificada)),
        cidade_uf           : [item.cidade, item.uf].filter(Boolean).join('/'),
        notificacoes_ativas : item.notificacoes_ativas === null ? true : Boolean(Number(item.notificacoes_ativas))
    }))
}

// Função responsável por consultar a instituição, curso e turma associados a um código de acesso válido
const buscarInstituicaoPorCodigo = async (codigo) => {
    const codigoHash = obterHashCodigo(codigo)

    const registro = await conexao('tbl_turma_codigo_acesso as acesso')
        .innerJoin('tbl_turma as turma',             'turma.id',       'acesso.id_turma')
        .innerJoin('tbl_curso as curso',             'curso.id',       'turma.id_curso')
        .innerJoin('tbl_instituicao as instituicao', 'instituicao.id', 'acesso.id_instituicao')
        .leftJoin('tbl_endereco as endereco',        'endereco.id',    'instituicao.id_endereco')
        .leftJoin('tbl_estado as estado',            'estado.id',      'endereco.id_estado')
        .leftJoin('tbl_cidade as cidade',            'cidade.id',      'endereco.id_cidade')
        .where({
            'acesso.codigo_hash' : codigoHash,
            'acesso.ativo'       : 1,
            'turma.ativa'        : 1,
            'curso.ativo'        : 1
        })
        .whereNotNull('turma.id_turno')
        .whereNull('acesso.revogado_em')
        .where('acesso.expira_em', '>', agora())
        .where(function () {
            this.whereNull('acesso.max_usos')
                .orWhereRaw('acesso.total_usos < acesso.max_usos')
        })
        .first(
            'acesso.id as id_codigo_acesso',
            'acesso.id_turma',
            'acesso.id_instituicao',
            'acesso.expira_em',
            'turma.nome as turma',
            'turma.id_turno',
            'curso.id as id_curso',
            'curso.nome as curso',
            'instituicao.nome as instituicao',
            'instituicao.logo',
            'instituicao.foto_da_unidade',
            'instituicao.verificada',
            'cidade.nome as cidade',
            'estado.sigla as uf'
        )

    if (!registro) return null

    return {
        codigo_valido : true,
        instituicao   : {
            id               : Number(registro.id_instituicao),
            nome             : registro.instituicao,
            verificada       : Boolean(Number(registro.verificada)),
            tipo_instituicao : 'Instituicao de ensino',
            cidade_uf        : [registro.cidade, registro.uf].filter(Boolean).join('/'),
            logo_url         : registro.logo,
            banner_capa_url  : registro.foto_da_unidade
        },
        curso         : {
            id   : Number(registro.id_curso),
            nome : registro.curso
        },
        turma         : {
            id   : Number(registro.id_turma),
            nome : registro.turma
        },
        expira_em     : registro.expira_em
    }
}

// Função responsável por vincular um estudante à turma e instituição mediante código de acesso de forma idempotente
const vincularEstudante = async (idAluno, codigo) => conexao.transaction(async (transacao) => {
    const aluno = await buscarAluno(idAluno, transacao)
    if (!aluno) throw erro('ALUNO_NAO_ENCONTRADO')

    const codigoHash = obterHashCodigo(codigo)

    const acesso = await transacao('tbl_turma_codigo_acesso as acesso')
        .innerJoin('tbl_turma as turma', 'turma.id', 'acesso.id_turma')
        .innerJoin('tbl_curso as curso', 'curso.id', 'turma.id_curso')
        .where({ 'acesso.codigo_hash': codigoHash })
        .forUpdate()
        .first(
            'acesso.id',
            'acesso.id_turma',
            'acesso.id_instituicao',
            'acesso.total_usos',
            'acesso.max_usos',
            'acesso.ativo as codigo_ativo',
            'acesso.revogado_em',
            'acesso.expira_em',
            'turma.ativa as turma_ativa',
            'turma.id_turno',
            'curso.ativo as curso_ativo'
        )

    if (!acesso) throw erro('CODIGO_INVALIDO', 'O codigo informado nao foi encontrado.')

    const usoAnterior = await transacao('tbl_turma_codigo_acesso_uso')
        .where({
            id_codigo_acesso : acesso.id,
            id_aluno         : idAluno
        })
        .forUpdate()
        .first('id_matricula')

    if (usoAnterior) {
        return {
            id_matricula          : Number(usoAnterior.id_matricula),
            id_instituicao        : Number(acesso.id_instituicao),
            id_turma              : Number(acesso.id_turma),
            repeticao_idempotente : true
        }
    }

    const codigoAtivo = Number(acesso.codigo_ativo) === 1
        && !acesso.revogado_em
        && new Date(acesso.expira_em).getTime() > Date.now()
        && Number(acesso.turma_ativa) === 1
        && Number(acesso.curso_ativo) === 1
        && (acesso.max_usos === null || Number(acesso.total_usos || 0) < Number(acesso.max_usos))

    if (!codigoAtivo) {
        throw erro('CODIGO_INVALIDO', 'O codigo expirou, foi revogado, pertence a uma turma inativa ou atingiu o limite de usos.')
    }

    const jaVinculado = await transacao('tbl_matricula')
        .where({
            id_aluno       : idAluno,
            id_instituicao : acesso.id_instituicao,
            ativa          : 1
        })
        .first('id')

    if (jaVinculado) throw erro('VINCULO_JA_EXISTENTE', 'O estudante ja possui vinculo ativo com esta instituicao.')
    if (!acesso.id_turno) throw erro('TURNO_NAO_CONFIGURADO', 'A turma ainda nao possui turno definido.')

    const [idMatricula] = await transacao('tbl_matricula').insert({
        data_de_entrada : dataHoje(),
        ativa           : 1,
        id_aluno        : idAluno,
        id_turma        : acesso.id_turma,
        id_turno        : acesso.id_turno,
        id_instituicao  : acesso.id_instituicao,
        nivel           : 1,
        xp_atual        : 0
    })

    await transacao('tbl_turma_codigo_acesso_uso').insert({
        id_codigo_acesso : acesso.id,
        id_aluno         : idAluno,
        id_matricula     : idMatricula,
        utilizado_em     : agora()
    })

    const atualizacaoCodigo = { total_usos: Number(acesso.total_usos || 0) + 1 }
    if (Number(acesso.total_usos || 0) === 0) atualizacaoCodigo.utilizado_em = agora()

    await transacao('tbl_turma_codigo_acesso')
        .where({ id: acesso.id })
        .update(atualizacaoCodigo)

    await transacao('tbl_preferencia_vinculo_institucional')
        .insert({
            id_aluno            : idAluno,
            id_instituicao      : acesso.id_instituicao,
            notificacoes_ativas : 1
        })
        .onConflict(['id_aluno', 'id_instituicao'])
        .ignore()

    return {
        id_matricula          : Number(idMatricula),
        id_instituicao        : Number(acesso.id_instituicao),
        id_turma              : Number(acesso.id_turma),
        repeticao_idempotente : false
    }
})

// Função responsável por encerrar o vínculo ativo (matrícula) do estudante por ID da matrícula ou da instituição
const desvincularEstudante = async (idAluno, idRecurso) => conexao.transaction(async (transacao) => {
    const consulta     = transacao('tbl_matricula').where({ id_aluno: idAluno, ativa: 1 })
    const porMatricula = await consulta.clone().where({ id: idRecurso }).first('id', 'id_instituicao')
    const registros    = porMatricula
        ? [porMatricula]
        : await consulta.clone().where({ id_instituicao: idRecurso }).select('id', 'id_instituicao')

    if (!registros.length) return false

    await transacao('tbl_matricula')
        .whereIn('id', registros.map((item) => item.id))
        .update({
            ativa         : 0,
            data_de_saida : agora()
        })

    return {
        id_instituicao        : Number(registros[0].id_instituicao),
        matriculas_encerradas : registros.length
    }
})

// Função responsável por verificar se a mídia institucional solicitada pertence a uma instituição vinculada ao aluno
const obterInstituicaoDaMidiaEstudante = async (idAluno, nomeArquivo) => {
    const nome          = String(nomeArquivo || '')
    const identificador = nome.match(/^inst_(\d+)_/)

    if (
        !identificador                   ||
        nome.includes('_evidencia_')     ||
        nome.includes('..')              ||
        nome.includes('/')               ||
        nome.includes('\\')
    ) {
        return null
    }

    const idInstituicao = Number(identificador[1])
    const matricula     = await conexao('tbl_matricula')
        .where({
            id_aluno       : idAluno,
            id_instituicao : idInstituicao,
            ativa          : 1
        })
        .first('id')

    return matricula ? idInstituicao : null
}

// Função responsável por validar a titularidade do aluno sobre a denúncia e retornar os metadados da evidência
const obterEvidenciaDenunciaEstudante = async (idAluno, idDenuncia, idEvidencia) => {
    const registro = await conexao('tbl_denuncia as denuncia')
        .innerJoin('tbl_denuncia_evidencia as relacao', 'relacao.id_denuncia', 'denuncia.id')
        .innerJoin('tbl_evidencia as evidencia',         'evidencia.id',        'relacao.id_evidencia')
        .where({
            'denuncia.id'       : idDenuncia,
            'denuncia.id_aluno' : idAluno,
            'evidencia.id'      : idEvidencia
        })
        .first('denuncia.id_instituicao', 'evidencia.url_arquivo')

    if (!registro || !registro.url_arquivo) return null

    try {
        const url         = new URL(String(registro.url_arquivo), 'http://localhost')
        const nomeArquivo = decodeURIComponent(url.pathname.split('/').pop() || '')

        if (
            !nomeArquivo.startsWith(`inst_${Number(registro.id_instituicao)}_evidencia_`) ||
            nomeArquivo.includes('..') ||
            nomeArquivo.includes('/')  ||
            nomeArquivo.includes('\\')
        ) {
            return null
        }

        return {
            id_instituicao : Number(registro.id_instituicao),
            nome_arquivo   : nomeArquivo
        }
    } catch (error) {
        return null
    }
}

// Função responsável por consolidar o painel contextual de uma instituição para o estudante vinculado
const obterContextoInstituicao = async (idAluno, idInstituicao) => {
    const matricula   = await exigirMatriculaAtiva(idAluno, idInstituicao)
    const instituicao = await conexao('vw_instituicao_detalhe')
        .where({ id_instituicao: idInstituicao })
        .first()

    if (!instituicao) return null

    const preferencia = await conexao('tbl_preferencia_vinculo_institucional')
        .where({
            id_aluno       : idAluno,
            id_instituicao : idInstituicao
        })
        .first()

    const gamificacao = await conexao('tbl_gamificacao_aluno')
        .where({ id_aluno: idAluno })
        .first()

    const eventos = await conexao('vw_eventos_estudante')
        .where({
            id_aluno       : idAluno,
            id_instituicao : idInstituicao
        })
        .where('data_evento', '>=', dataHoje())
        .orderBy('data_evento', 'asc')
        .limit(5)

    return {
        instituicao      : {
            id               : Number(instituicao.id_instituicao),
            nome             : instituicao.nome,
            email            : instituicao.email,
            telefone         : instituicao.telefone,
            descricao        : instituicao.descricao,
            logo_url         : instituicao.logo,
            banner_capa_url  : instituicao.foto_da_unidade,
            site             : instituicao.site,
            verificada       : Boolean(Number(instituicao.verificada)),
            tipo_instituicao : 'Instituicao de ensino',
            cidade_uf        : [instituicao.cidade, instituicao.sigla_estado].filter(Boolean).join('/')
        },
        participacao     : {
            id_matricula            : Number(matricula.id_matricula),
            data_ingresso           : matricula.data_de_entrada,
            data_ingresso_formatada : matricula.data_de_entrada,
            nivel_atual             : Number(gamificacao?.nivel    || matricula.nivel    || 1),
            pontos_atuais           : Number(gamificacao?.xp_total || matricula.xp_atual || 0),
            pontos_proximo_nivel    : Number(process.env.XP_PROXIMO_NIVEL || 100),
            notificacoes_ativas     : preferencia ? Boolean(Number(preferencia.notificacoes_ativas)) : true
        },
        curso            : {
            id   : Number(matricula.id_curso),
            nome : matricula.nome_curso
        },
        turma            : {
            id   : Number(matricula.id_turma),
            nome : matricula.nome_turma
        },
        turno            : {
            id             : Number(matricula.id_turno),
            nome           : matricula.nome_turno,
            horario_inicio : matricula.horario_inicio_aulas,
            horario_fim    : matricula.horario_fim_aulas
        },
        proximos_eventos : eventos.map((evento) => ({
            id             : Number(evento.id_evento),
            titulo         : evento.nome,
            data           : evento.data_evento,
            horario_inicio : evento.horario_inicio,
            horario_fim    : evento.horario_fim,
            local          : evento.local_do_evento,
            tipo           : evento.tipo_evento
        }))
    }
}

// Função responsável por atualizar as preferências de notificação do vínculo institucional do estudante
const atualizarPreferenciasVinculo = async (idAluno, idInstituicao, dados) => {
    await exigirMatriculaAtiva(idAluno, idInstituicao)

    const valor = dados.notificacoes_ativas
    if (![true, false, 0, 1, '0', '1'].includes(valor)) {
        throw erro('DADOS_INVALIDOS', 'notificacoes_ativas deve ser booleano.')
    }

    await conexao('tbl_preferencia_vinculo_institucional')
        .insert({
            id_aluno            : idAluno,
            id_instituicao      : idInstituicao,
            notificacoes_ativas : Number(Boolean(valor))
        })
        .onConflict(['id_aluno', 'id_instituicao'])
        .merge({
            notificacoes_ativas : Number(Boolean(valor)),
            atualizado_em       : agora()
        })

    return { notificacoes_ativas: Boolean(Number(valor)) }
}

// ---| Contexto Acadêmico: Cursos, Turmas, Grade Horária e Aulas |---

// Função responsável por listar os cursos ativos associados às matrículas do estudante
const listarCursos = async (idAluno) => {
    const matriculas = await buscarMatriculasAtivas(idAluno)
    const ids        = [...new Set(matriculas.map((item) => Number(item.id_curso)))]

    if (!ids.length) return []

    return conexao('tbl_curso as curso')
        .whereIn('curso.id', ids)
        .andWhere('curso.ativo', 1)
        .select('curso.id', 'curso.nome', 'curso.descricao')
        .orderBy('curso.nome', 'asc')
}

// Função responsável por listar as turmas ativas em que o estudante está matriculado
const listarTurmas = async (idAluno) => {
    const matriculas = await buscarMatriculasAtivas(idAluno)

    return matriculas.map((item) => ({
        id             : Number(item.id_turma),
        nome           : item.nome_turma,
        id_curso       : Number(item.id_curso),
        curso          : item.nome_curso,
        id_instituicao : Number(item.id_instituicao),
        instituicao    : item.nome_instituicao,
        data_ingresso  : item.data_de_entrada,
        id_matricula   : Number(item.id_matricula)
    }))
}

// Função responsável por consultar a grade horária semanal consolidada das turmas do estudante
const listarGradeHoraria = async (idAluno, idInstituicao = null) => {
    const matriculas = await buscarMatriculasAtivas(idAluno, idInstituicao)
    const idsTurmas  = [...new Set(matriculas.map((item) => Number(item.id_turma)))]

    if (!idsTurmas.length) return []

    const linhas = await conexao('vw_grade_horaria_turmas as grade')
        .leftJoin('tbl_dia_materia as rel_dia', 'rel_dia.id_materia_turma', 'grade.id_materia_turma')
        .leftJoin('tbl_dia_semana as dia',      'dia.id',                   'rel_dia.id_dia_semana')
        .whereIn('grade.id_turma', idsTurmas)
        .andWhere('grade.ativo', 1)
        .select('grade.*', 'dia.id as id_dia_semana', 'dia.nome as dia_semana')
        .orderBy('grade.horario_inicio', 'asc')

    const intervalos = await conexao('tbl_turma_intervalo as rel')
        .leftJoin('tbl_intervalo as intervalo', 'intervalo.id', 'rel.id_intervalo')
        .whereIn('rel.id_turma', idsTurmas)
        .select('rel.id', 'rel.id_turma', conexao.raw('COALESCE(rel.horario_inicio, intervalo.horario_inicio) as horario_inicio'), conexao.raw('COALESCE(rel.horario_fim, intervalo.horario_fim) as horario_fim'))
        .orderBy('rel.ordem')
    const resultado = new Map()

    for (const item of linhas) {
        const chave = Number(item.id_materia_turma)

        if (!resultado.has(chave)) {
            resultado.set(chave, {
                id               : chave,
                id_materia_turma : chave,
                id_materia       : Number(item.id_materia),
                id_instituicao   : Number(item.id_instituicao),
                intervalos       : intervalos.filter(x=>Number(x.id_turma)===Number(item.id_turma)),
                disciplina       : item.materia,
                sigla            : item.sigla_materia,
                turma            : { id: Number(item.id_turma), nome: item.turma },
                curso            : { id: Number(item.id_curso), nome: item.curso },
                sala             : { id: Number(item.id_sala),  nome: item.sala  },
                horario_inicio   : item.horario_inicio,
                horario_fim      : item.horario_fim,
                dias             : []
            })
        }

        if (item.id_dia_semana) {
            resultado.get(chave).dias.push({
                id   : Number(item.id_dia_semana),
                nome : item.dia_semana
            })
        }
    }

    return [...resultado.values()]
}

// Função responsável por listar as ocorrências de aulas cadastradas no período (máx. 31 dias) com status de avaliação
const listarAulas = async (idAluno, filtros = {}) => {
    const idInstituicao = (filtros.id_instituicao || filtros.instituicao_id) ? Number(filtros.id_instituicao || filtros.instituicao_id) : null
    const matriculas    = await buscarMatriculasAtivas(idAluno, idInstituicao)
    const grade         = await listarGradeHoraria(idAluno, idInstituicao)
    const inicio        = filtros.inicio || filtros.data || dataHoje()
    const fim           = filtros.fim    || inicio

    if (
        !agenda.dataValida(String(inicio)) ||
        !agenda.dataValida(String(fim))    ||
        inicio > fim
    ) {
        throw erro('DADOS_INVALIDOS', 'Informe um periodo de datas valido.')
    }

    const intervalo = Math.ceil((new Date(`${fim}T12:00:00`) - new Date(`${inicio}T12:00:00`)) / 86400000)
    if (intervalo > 31) throw erro('DADOS_INVALIDOS', 'O periodo maximo para consulta de aulas e 31 dias.')
    if (!matriculas.length || !grade.length) return []

    const matriculaPorTurma = new Map()
    for (const matricula of matriculas) {
        const idTurma = Number(matricula.id_turma)
        if (!matriculaPorTurma.has(idTurma)) matriculaPorTurma.set(idTurma, matricula)
    }

    const gradePorMateriaTurma = new Map(grade.map((item) => [Number(item.id_materia_turma), item]))
    const idsMateriaTurma      = [...gradePorMateriaTurma.keys()]
    const idsMatricula         = [...new Set([...matriculaPorTurma.values()].map((item) => Number(item.id_matricula)))]

    if (!idsMateriaTurma.length || !idsMatricula.length) return []

    const consultarOcorrencias = () => conexao('tbl_aula_ocorrencia as ocorrencia')
        .leftJoin('tbl_sala as sala_ocorrencia', 'sala_ocorrencia.id', 'ocorrencia.id_sala')
        .whereIn('ocorrencia.id_materia_turma', idsMateriaTurma)
        .whereBetween('ocorrencia.data_aula', [inicio, fim])
        .select(
            'ocorrencia.id',
            'ocorrencia.id_materia_turma',
            'ocorrencia.data_aula',
            'ocorrencia.status',
            'ocorrencia.horario_inicio',
            'ocorrencia.horario_fim',
            'ocorrencia.id_sala',
            'sala_ocorrencia.nome as sala_ocorrencia'
        )
        .orderBy('ocorrencia.data_aula', 'asc')
        .orderBy('ocorrencia.horario_inicio', 'asc')

    let ocorrencias = await consultarOcorrencias()
    const projetadas = agenda.projetar(grade, matriculas, inicio, fim, ocorrencias)
    const vencidas = projetadas.filter(x=>x.encerrada).map(x=>x.registro)
    if (vencidas.length) {
        // A chave única (grade,data) impede duplicação entre estudantes e preserva cancelamentos concorrentes.
        await conexao('tbl_aula_ocorrencia').insert(vencidas).onConflict(['id_materia_turma','data_aula']).ignore()
        ocorrencias = await consultarOcorrencias()
    }
    const chavesAtuais = new Set(ocorrencias.map(x=>`${x.id_materia_turma}:${String(x.data_aula).slice(0,10)}`))
    ocorrencias = ocorrencias.filter(x=>x.status!=='cancelada').concat(projetadas.filter(x=>!x.encerrada && !chavesAtuais.has(`${x.registro.id_materia_turma}:${x.registro.data_aula}`)).map(x=>({...x.registro, id:null})))

    const avaliacoes = await conexao('tbl_avaliacao_materia')
        .whereIn('id_matricula', idsMatricula)
        .whereIn('id_materia_turma', idsMateriaTurma)
        .whereBetween('data_aula', [inicio, fim])
        .select('id_matricula', 'id_materia_turma', 'data_aula')

    const aulasAvaliadas = new Set(avaliacoes.map((item) => (
        `${Number(item.id_matricula)}:${Number(item.id_materia_turma)}:${String(item.data_aula).slice(0, 10)}`
    )))

    return ocorrencias
        .map((ocorrencia) => {
            const item = gradePorMateriaTurma.get(Number(ocorrencia.id_materia_turma))
            if (!item) return null

            const matricula = matriculaPorTurma.get(Number(item.turma.id))
            if (!matricula) return null

            const dataAula       = String(ocorrencia.data_aula).slice(0, 10)
            if(dataAula < String(matricula.data_de_entrada).slice(0,10)) return null
            const chaveAvaliacao = `${Number(matricula.id_matricula)}:${Number(item.id_materia_turma)}:${dataAula}`
            const id             = ocorrencia.id == null ? null : Number(ocorrencia.id)

            return {
                id                 : id,
                id_aula_ocorrencia : id,
                avaliavel          : id!==null && agenda.terminou(dataAula, ocorrencia.horario_fim || item.horario_fim),
                intervalos         : item.intervalos,
                id_materia_turma   : Number(item.id_materia_turma),
                id_materia         : Number(item.id_materia),
                id_matricula       : Number(matricula.id_matricula),
                id_turma           : Number(item.turma.id),
                id_curso           : Number(item.curso.id),
                id_instituicao     : Number(matricula.id_instituicao),
                data_aula          : dataAula,
                disciplina         : item.disciplina,
                sigla              : item.sigla,
                horario_inicio     : ocorrencia.horario_inicio  || item.horario_inicio,
                horario_fim        : ocorrencia.horario_fim     || item.horario_fim,
                sala               : ocorrencia.sala_ocorrencia || item.sala?.nome || null,
                status             : ocorrencia.status,
                status_avaliacao   : aulasAvaliadas.has(chaveAvaliacao)
                    ? 'avaliada'
                    : (id===null || !agenda.terminou(dataAula, ocorrencia.horario_fim || item.horario_fim) ? 'futura' : 'pendente')
            }
        })
        .filter(Boolean)
        .sort((a,b)=>`${a.data_aula}T${a.horario_inicio}`.localeCompare(`${b.data_aula}T${b.horario_inicio}`))
}

// Função responsável por consultar os detalhes de uma ocorrência específica de aula vinculada ao estudante
const obterAula = async (idAluno, idAula, filtros = {}) => {
    const id = Number(idAula)
    if (!Number.isSafeInteger(id) || id <= 0) return null

    const ocorrencia = await conexao('tbl_aula_ocorrencia as ocorrencia')
        .innerJoin('tbl_materia_turma as materia_turma', 'materia_turma.id', 'ocorrencia.id_materia_turma')
        .innerJoin('tbl_materia as materia',             'materia.id',       'materia_turma.id_materia')
        .innerJoin('tbl_turma as turma',                 'turma.id',         'materia_turma.id_turma')
        .innerJoin('tbl_curso as curso', function () {
            this.on('curso.id', '=', 'turma.id_curso')
                .andOn('curso.id_instituicao', '=', 'materia.id_instituicao')
        })
        .innerJoin('tbl_matricula as matricula', function () {
            this.on('matricula.id_turma', '=', 'turma.id')
                .andOn('matricula.id_instituicao', '=', 'curso.id_instituicao')
        })
        .leftJoin('tbl_sala as sala_ocorrencia', 'sala_ocorrencia.id', 'ocorrencia.id_sala')
        .leftJoin('tbl_sala as sala_grade',      'sala_grade.id',      'materia_turma.id_sala')
        .where({
            'ocorrencia.id'       : id,
            'matricula.id_aluno'  : idAluno,
            'matricula.ativa'     : 1,
            'materia_turma.ativo' : 1
        })
        .whereNot('ocorrencia.status', 'cancelada')
        .whereRaw('ocorrencia.data_aula >= matricula.data_de_entrada')
        .first(
            'ocorrencia.id as id',
            'ocorrencia.id as id_aula_ocorrencia',
            'ocorrencia.id_materia_turma',
            'materia_turma.id_materia',
            'matricula.id as id_matricula',
            'turma.id as id_turma',
            'curso.id as id_curso',
            'curso.id_instituicao',
            'ocorrencia.data_aula',
            'ocorrencia.horario_inicio',
            'ocorrencia.horario_fim',
            'ocorrencia.status',
            'materia.nome as disciplina',
            'materia.sigla',
            'turma.nome as turma',
            conexao.raw('COALESCE(sala_ocorrencia.nome, sala_grade.nome) as sala')
        )

    if (ocorrencia) {
        const avaliacao = await conexao('tbl_avaliacao_materia')
            .where({
                id_matricula     : ocorrencia.id_matricula,
                id_materia_turma : ocorrencia.id_materia_turma,
                data_aula        : ocorrencia.data_aula
            })
            .first('id')

        return {
            ...ocorrencia,
            id                 : Number(ocorrencia.id),
            id_aula_ocorrencia : Number(ocorrencia.id_aula_ocorrencia),
            id_materia_turma   : Number(ocorrencia.id_materia_turma),
            id_materia         : Number(ocorrencia.id_materia),
            id_matricula       : Number(ocorrencia.id_matricula),
            id_turma           : Number(ocorrencia.id_turma),
            id_curso           : Number(ocorrencia.id_curso),
            id_instituicao     : Number(ocorrencia.id_instituicao),
            status_avaliacao   : avaliacao ? 'avaliada' : (!agenda.terminou(String(ocorrencia.data_aula).slice(0,10), ocorrencia.horario_fim) ? 'futura' : 'pendente')
        }
    }

    return null
}

// ---| Eventos do Estudante |---

// Função responsável por listar os eventos disponíveis para as turmas e instituições do estudante
const listarEventos = async (idAluno, filtros = {}) => {
    const consulta = conexao('vw_eventos_estudante as evento')
        .innerJoin('tbl_instituicao as instituicao', 'instituicao.id', 'evento.id_instituicao')
        .where('evento.id_aluno', idAluno)

    if (filtros.id_evento)      consulta.andWhere('evento.id_evento', Number(filtros.id_evento))
    if (filtros.inicio)         consulta.andWhere('evento.data_evento', '>=', filtros.inicio)
    if (filtros.fim)            consulta.andWhere('evento.data_evento', '<=', filtros.fim)
    if (filtros.instituicao_id) consulta.andWhere('evento.id_instituicao', Number(filtros.instituicao_id))

    const registros = await consulta
        .select(
            'evento.*',
            'instituicao.nome as nome_instituicao',
            'instituicao.logo as logo_instituicao',
            'instituicao.verificada as instituicao_verificada'
        )
        .orderBy('evento.data_evento', 'asc')
        .limit(limitar(filtros.limite, 50, 100))

    return registros.map((item) => ({
        id                  : Number(item.id_evento),
        titulo              : item.nome,
        descricao           : item.descricao,
        subtitulo           : item.observacoes,
        data_evento         : item.data_evento,
        horario_inicio      : item.horario_inicio,
        horario_fim         : item.horario_fim,
        local               : item.local_do_evento || item.sala,
        custo               : Number(item.custo || 0),
        tipo_custo           : Number(item.custo || 0) > 0 ? 'pago' : 'gratuito',
        imagem_url          : item.url_imagem,
        tipo                : item.tipo_evento,
        status_participacao : item.status_participacao,
        instituicao         : {
            id         : Number(item.id_instituicao),
            nome       : item.nome_instituicao,
            logo_url   : item.logo_instituicao,
            verificada : Boolean(Number(item.instituicao_verificada))
        }
    }))
}

// Função responsável por obter os detalhes de um evento específico acessível ao estudante
const obterEvento = async (idAluno, idEvento) => {
    const resultado = await listarEventos(idAluno, { id_evento: idEvento, limite: 1 })
    return resultado.find((item) => item.id === Number(idEvento)) || null
}

// Função responsável por confirmar ou reativar a inscrição do estudante em um evento
const participarEvento = async (idAluno, idEvento) => {
    const evento = await conexao('vw_eventos_estudante')
        .where({
            id_aluno  : idAluno,
            id_evento : idEvento
        })
        .first('id_evento')

    if (!evento) return false

    await conexao('tbl_evento_participacao')
        .insert({
            id_evento : idEvento,
            id_aluno  : idAluno,
            status    : 'inscrito'
        })
        .onConflict(['id_evento', 'id_aluno'])
        .merge({
            status        : 'inscrito',
            atualizado_em : agora()
        })

    return {
        id_evento : Number(idEvento),
        status    : 'inscrito'
    }
}

// Função responsável por cancelar a inscrição do estudante em um evento
const cancelarParticipacaoEvento = async (idAluno, idEvento) => conexao.transaction(async (transacao) => {
    const registro = await transacao('tbl_evento_participacao as participacao')
        .innerJoin('tbl_evento as evento', 'evento.id', 'participacao.id_evento')
        .innerJoin('tbl_instituicao as instituicao', 'instituicao.id', 'evento.id_instituicao')
        .where({ 'participacao.id_evento': idEvento, 'participacao.id_aluno': idAluno })
        .first(
            'participacao.status',
            'evento.custo',
            conexao.raw("DATE_FORMAT(evento.data_evento, '%Y-%m-%d') AS data_evento"),
            'evento.horario_inicio',
            'evento.status as status_evento',
            'instituicao.fuso_horario'
        )

    if (!registro || registro.status === 'cancelado') return false

    if (Number(registro.custo || 0) > 0) {
        const fuso = registro.fuso_horario || 'America/Sao_Paulo'
        const partes = new Intl.DateTimeFormat('en-CA', {
            timeZone: fuso, year: 'numeric', month: '2-digit', day: '2-digit',
            hour: '2-digit', minute: '2-digit', second: '2-digit', hourCycle: 'h23'
        }).formatToParts(new Date()).reduce((resultado, parte) => ({ ...resultado, [parte.type]: parte.value }), {})
        const agoraLocal = `${partes.year}-${partes.month}-${partes.day}T${partes.hour}:${partes.minute}:${partes.second}`
        const inicioEvento = `${String(registro.data_evento).slice(0, 10)}T${String(registro.horario_inicio).slice(0, 8)}`
        const antecedencia = Math.max(0, Number(process.env.MERCADO_PAGO_REEMBOLSO_ANTECEDENCIA_MINUTOS || 0))
        const inicioPermitido = new Date(`${inicioEvento.replace('T', ' ')}Z`).getTime() - antecedencia * 60000
        const agoraComparavel = new Date(`${agoraLocal.replace('T', ' ')}Z`).getTime()
        if (agoraComparavel >= inicioPermitido) {
            // Preserva o cancelamento individual legado, mas fora do prazo não solicita reembolso.
            await transacao('tbl_evento_pagamento')
                .where({ id_evento: idEvento, id_aluno: idAluno, status: 'aprovado' })
                .update({ status: 'cancelado_sem_reembolso', atualizado_em: transacao.fn.now() })
        }
    }

    const quantidade = await transacao('tbl_evento_participacao')
        .where({ id_evento: idEvento, id_aluno: idAluno })
        .update({ status: 'cancelado', atualizado_em: agora() })

    return quantidade > 0
})

// ---| Feed Institucional, Comentários, Perguntas e Curtidas |---

// Função responsável por listar as publicações do feed institucional com filtros, contadores de curtidas e leitura
const listarFeed = async (idAluno, filtros = {}) => {
    const consulta = conexao('vw_comunicados_estudante as comunicado')
        .innerJoin('tbl_comunicado as config', 'config.id', 'comunicado.id_comunicado')
        .innerJoin('tbl_instituicao as instituicao', 'instituicao.id', 'comunicado.id_instituicao')
        .where('comunicado.id_aluno', idAluno)

    if (filtros.termo_busca) {
        consulta.andWhere((q) => {
            q.where('comunicado.titulo', 'like', `%${filtros.termo_busca}%`)
             .orWhere('comunicado.conteudo', 'like', `%${filtros.termo_busca}%`)
        })
    }

    const ids = normalizarLista(filtros.instituicoes_selecionadas_ids || filtros.instituicoes_ids)
    if (ids.length) consulta.whereIn('comunicado.id_instituicao', ids)

    const registros = await consulta
        .select(
            'comunicado.*',
            'config.permitir_comentarios as permitir_comentarios',
            'config.permitir_perguntas_anonimas as permitir_perguntas_anonimas',
            'instituicao.nome as nome_instituicao',
            'instituicao.logo as logo_instituicao',
            'instituicao.verificada as instituicao_verificada',
            conexao.raw('(SELECT COUNT(*) FROM tbl_comunicado_curtida c WHERE c.id_comunicado = comunicado.id_comunicado) AS total_curtidas'),
            conexao.raw('EXISTS(SELECT 1 FROM tbl_comunicado_curtida c WHERE c.id_comunicado = comunicado.id_comunicado AND c.id_aluno = ?) AS curtido_pelo_usuario', [idAluno])
        )
        .orderBy('comunicado.publicado_em', 'desc')
        .limit(limitar(filtros.limite, 30, 100))
        .offset(Math.max(0, Number(filtros.offset || 0)))

    const instituicoes = await listarInstituicoes(idAluno)

    return {
        instituicoes : instituicoes.map((item) => ({
            ...item,
            quantidade_novas : registros.filter((post) => Number(post.id_instituicao) === item.id && !post.lido).length
        })),
        publicacoes  : registros.map((item) => ({
            id                    : Number(item.id_comunicado),
            tipo                  : item.tipo_comunicado,
            titulo                : item.titulo,
            subtitulo             : item.subtitulo,
            previa_conteudo       : item.descricao,
            conteudo              : item.conteudo,
            publicado_em          : item.publicado_em || item.data_comunicado,
            data_comunicado       : item.data_comunicado,
            id_evento             : item.id_evento,
            permitir_comentarios : Boolean(Number(item.permitir_comentarios)),
            permitir_perguntas_anonimas : Boolean(Number(item.permitir_perguntas_anonimas)),
            imagem_capa_url       : item.url_banner || item.url_imagem,
            nova                  : !Boolean(Number(item.lido)),
            total_curtidas        : Number(item.total_curtidas || 0),
            curtido_pelo_usuario  : Boolean(Number(item.curtido_pelo_usuario)),
            link_compartilhamento : `${String(process.env.PUBLIC_API_BASE_URL || '').replace(/\/$/, '')}/v1/bloom/instituicao/feed/publicacoes/${item.id_comunicado}`,
            instituicao           : {
                id         : Number(item.id_instituicao),
                nome       : item.nome_instituicao,
                logo_url   : item.logo_instituicao,
                verificada : Boolean(Number(item.instituicao_verificada))
            }
        }))
    }
}

// Função responsável por consultar os detalhes de uma publicação específica, suas tags e eventual evento associado
const obterPublicacao = async (idAluno, idComunicado) => {
    const item = await conexao('vw_comunicados_estudante as comunicado')
        .innerJoin('tbl_instituicao as instituicao', 'instituicao.id', 'comunicado.id_instituicao')
        .where({
            'comunicado.id_aluno'      : idAluno,
            'comunicado.id_comunicado' : idComunicado
        })
        .first(
            'comunicado.*',
            'instituicao.nome as nome_instituicao',
            'instituicao.email as email_instituicao',
            'instituicao.telefone as telefone_instituicao',
            'instituicao.logo as logo_instituicao',
            'instituicao.verificada as instituicao_verificada'
        )

    if (!item) return null

    const permissoes = await conexao('tbl_comunicado').where({id:idComunicado}).first('permitir_comentarios','permitir_perguntas_anonimas');
    const evento = item.id_evento
        ? await conexao('tbl_evento')
            .where({ id: item.id_evento })
            .first('id', 'data_evento', 'horario_inicio', 'horario_fim', 'local_do_evento', 'custo', 'observacoes')
        : null

    const tags = await conexao('tbl_comunicado_tag as rel')
        .innerJoin('tbl_tag as tag', 'tag.id', 'rel.id_tag')
        .where({ id_comunicado: idComunicado })
        .select('tag.id', 'tag.nome')

    return {
        instituicao : {
            id         : Number(item.id_instituicao),
            nome       : item.nome_instituicao,
            email      : item.email_instituicao,
            telefone   : item.telefone_instituicao,
            logo_url   : item.logo_instituicao,
            verificada : Boolean(Number(item.instituicao_verificada))
        },
        publicacao  : {
            id                          : Number(item.id_comunicado),
            tipo                        : item.tipo_comunicado,
            titulo                      : item.titulo,
            subtitulo                   : item.subtitulo,
            descricao                   : item.descricao,
            conteudo                    : item.conteudo,
            observacoes                 : item.observacoes,
            publicado_em                : item.publicado_em || item.data_comunicado,
            data_comunicado             : item.data_comunicado,
            imagem_banner_url           : item.url_banner || item.url_imagem,
            tags                        : tags.map((tag) => tag.nome),
            permitir_perguntas_anonimas : Boolean(Number(permissoes?.permitir_perguntas_anonimas)),
            permitir_comentarios : Boolean(Number(permissoes?.permitir_comentarios))
        },
        evento      : evento
            ? {
                id             : Number(evento.id),
                data_evento    : evento.data_evento,
                horario_inicio : evento.horario_inicio,
                horario_fim    : evento.horario_fim,
                local          : evento.local_do_evento,
                custo          : evento.custo,
                observacoes    : evento.observacoes
            }
            : null
    }
}

// Função responsável por registrar a visualização/leitura de uma publicação pelo estudante
const registrarLeituraPublicacao = async (idAluno, idComunicado) => {
    const disponivel = await conexao('vw_comunicados_estudante')
        .where({
            id_aluno      : idAluno,
            id_comunicado : idComunicado
        })
        .first('id_comunicado')

    if (!disponivel) return false

    await conexao('tbl_comunicado_leitura')
        .insert({
            id_comunicado  : idComunicado,
            id_aluno       : idAluno,
            visualizado_em : agora()
        })
        .onConflict(['id_comunicado', 'id_aluno'])
        .merge({ visualizado_em: agora() })

    return true
}

// Função responsável por listar os comentários e perguntas visíveis de uma publicação no feed
const listarInteracoes = async (idAluno, idComunicado) => {
    const disponivel = await conexao('vw_comunicados_estudante')
        .where({
            id_aluno      : idAluno,
            id_comunicado : idComunicado
        })
        .first('id_comunicado')

    if (!disponivel) return null

    const registros = await conexao('vw_comentarios_feed as comentario')
        .innerJoin('tbl_comentario as registro', 'registro.id', 'comentario.id_comentario')
        .innerJoin('tbl_usuario as usuario',     'usuario.id',  'registro.id_usuario')
        .leftJoin('tbl_aluno as aluno',          'aluno.id_usuario', 'usuario.id')
        .where({ 'comentario.id_comunicado': idComunicado })
        .whereNull('comentario.removido_em')
        .whereNot('comentario.status', 'removida')
        .select(
            'comentario.*',
            'usuario.id as id_usuario',
            'usuario.nome as nome_usuario',
            'aluno.apelido',
            'aluno.foto_de_perfil',
            'usuario.data_de_cadastro',
            'aluno.id as id_aluno',
            conexao.raw('(SELECT COUNT(*) FROM tbl_comentario_favorito favorito WHERE favorito.id_comentario = comentario.id_comentario) AS total_curtidas'),
            conexao.raw('EXISTS(SELECT 1 FROM tbl_comentario_favorito favorito WHERE favorito.id_comentario = comentario.id_comentario AND favorito.id_aluno = ?) AS curtido_pelo_usuario', [idAluno])
        )
        .orderBy('comentario.data_hora', 'asc')

    return {
        total_itens : registros.filter((item) => !item.id_comentario_pai).length,
        itens       : registros.map((item) => ({
            id                   : Number(item.id_comentario),
            id_comentario_pai    : item.id_comentario_pai ? Number(item.id_comentario_pai) : null,
            tipo                 : String(item.tipo_interacao).toLowerCase(),
            criado_em            : item.data_hora,
            conteudo             : item.texto,
            status               : item.status,
            total_curtidas       : Number(item.total_curtidas || 0),
            curtido_pelo_usuario : Boolean(Number(item.curtido_pelo_usuario)),
            anonimo              : Boolean(Number(item.anonimo)),
            autor                : Boolean(Number(item.anonimo))
                ? {
                    nome       : 'Estudante anonimo',
                    avatar_url : null
                }
                : {
                    id                : Number(item.id_aluno || 0),
                    nome              : item.nome_usuario,
                    apelido_ou_titulo : item.apelido,
                    avatar_url        : item.foto_de_perfil,
                    data_registro     : item.data_de_cadastro
                }
        }))
    }
}

// Função responsável por registrar um novo comentário ou pergunta do estudante em uma publicação
const criarInteracao = async (idAluno, idComunicado, dados, tipo) => conexao.transaction(async transacao => {
    const item = await transacao('vw_comunicados_estudante')
        .where({
            id_aluno      : idAluno,
            id_comunicado : idComunicado
        })
        .first('id_comunicado', 'permitir_perguntas_anonimas')

    if (!item) return null

    const permissoes = await transacao('tbl_comunicado').where({id:idComunicado}).forUpdate().first('permitir_comentarios','permitir_perguntas_anonimas');
    if (!permissoes || !Number(tipo === 'PERGUNTA' ? permissoes.permitir_perguntas_anonimas : permissoes.permitir_comentarios)) throw erro('DADOS_INVALIDOS','Interações desativadas nesta publicação.');
    const texto = String(dados.conteudo || '').trim()
    if (!texto || texto.length > 1000) {
        throw erro('DADOS_INVALIDOS', 'O conteudo deve conter de 1 a 1000 caracteres.')
    }

    const anonimo = tipo === 'PERGUNTA' && [true,1,'1','true'].includes(dados.anonima)

    const aluno = await buscarAluno(idAluno,transacao)
    const [id]  = await transacao('tbl_comentario').insert({
        texto             : texto,
        data_hora         : agora(),
        tipo_interacao    : tipo,
        anonimo           : Number(anonimo),
        status            : 'enviada',
        id_usuario        : aluno.id_usuario,
        id_comunicado     : idComunicado,
        id_comentario_pai : null
    })

    return {
        id        : Number(id),
        tipo      : tipo.toLowerCase(),
        conteudo  : texto,
        anonima   : anonimo,
        criada_em : agora()
    }
})

// Função responsável por listar as perguntas enviadas pelo estudante em uma publicação específica
const listarMinhasPerguntas = async (idAluno, idComunicado) => {
    const aluno = await buscarAluno(idAluno)

    const registros = await conexao('tbl_comentario as comentario')
        .innerJoin('tbl_comunicado as comunicado', 'comunicado.id', 'comentario.id_comunicado')
        .where({
            'comentario.id_usuario'     : aluno.id_usuario,
            'comentario.id_comunicado'  : idComunicado,
            'comentario.tipo_interacao' : 'PERGUNTA'
        })
        .whereNull('comentario.id_comentario_pai')
        .whereNull('comentario.removido_em')
        .select(
            'comentario.id',
            'comentario.texto',
            'comentario.data_hora',
            'comentario.anonimo',
            'comentario.status'
        )
        .orderBy('comentario.data_hora', 'desc')

    return registros.map((item) => ({
        id                    : Number(item.id),
        conteudo              : item.texto,
        criada_em             : item.data_hora,
        anonima               : Boolean(Number(item.anonimo)),
        status                : item.status,
        resposta_instituicao : null
    }))
}

// Função responsável por registrar curtida do estudante em uma publicação do feed
const curtirPublicacao = async (idAluno, idComunicado) => {
    const disponivel = await conexao('vw_comunicados_estudante')
        .where({
            id_aluno      : idAluno,
            id_comunicado : idComunicado
        })
        .first('id_comunicado')

    if (!disponivel) return false

    await conexao('tbl_comunicado_curtida')
        .insert({
            id_comunicado : idComunicado,
            id_aluno      : idAluno,
            data_hora     : agora()
        })
        .onConflict(['id_comunicado', 'id_aluno'])
        .ignore()

    return true
}

// Função responsável por remover a curtida do estudante em uma publicação do feed
const descurtirPublicacao = async (idAluno, idComunicado) => {
    const removidos = await conexao('tbl_comunicado_curtida')
        .where({
            id_comunicado : idComunicado,
            id_aluno      : idAluno
        })
        .del()

    return removidos > 0
}

// Função responsável por registrar curtida do estudante em um comentário do feed
const curtirComentario = async (idAluno, idComentario) => {
    const item = await conexao('tbl_comentario as comentario')
        .innerJoin('vw_comunicados_estudante as feed', function () {
            this.on('feed.id_comunicado', 'comentario.id_comunicado')
                .andOn('feed.id_aluno', '=', conexao.raw('?', [idAluno]))
        })
        .where({ 'comentario.id': idComentario })
        .whereNull('comentario.removido_em')
        .first('comentario.id')

    if (!item) return false

    await conexao('tbl_comentario_favorito')
        .insert({
            id_comentario : idComentario,
            id_aluno      : idAluno
        })
        .onConflict(['id_comentario', 'id_aluno'])
        .ignore()

    return true
}

// Função responsável por remover a curtida do estudante em um comentário do feed
const descurtirComentario = async (idAluno, idComentario) => {
    const removidos = await conexao('tbl_comentario_favorito')
        .where({
            id_comentario : idComentario,
            id_aluno      : idAluno
        })
        .del()

    return removidos > 0
}

// Função responsável por registrar a resposta do estudante a um comentário existente
const responderComentario = async (idAluno, idComentario, dados) => conexao.transaction(async transacao => {
    const pai = await transacao('tbl_comentario as comentario')
        .innerJoin('vw_comunicados_estudante as feed', function () {
            this.on('feed.id_comunicado', '=', 'comentario.id_comunicado')
                .andOn('feed.id_aluno', '=', transacao.raw('?', [idAluno]))
        })
        .where({ 'comentario.id': idComentario })
        .whereNull('comentario.removido_em')
        .whereNot('comentario.status', 'removida')
        .first('comentario.id', 'comentario.id_comunicado', 'comentario.tipo_interacao')

    if (!pai) return null
    if (String(pai.tipo_interacao).toUpperCase() !== 'COMENTARIO') throw erro('DADOS_INVALIDOS','Somente comentários aceitam respostas de estudantes.')

    const permissoes = await transacao('tbl_comunicado').where({id:pai.id_comunicado}).forUpdate().first('permitir_comentarios');
    if (!permissoes || !Number(permissoes.permitir_comentarios)) throw erro('DADOS_INVALIDOS','Comentários desativados nesta publicação.');
    const texto = String(dados.conteudo || '').trim()
    if (!texto || texto.length > 1000) {
        throw erro('DADOS_INVALIDOS', 'O conteudo deve conter de 1 a 1000 caracteres.')
    }

    const aluno = await buscarAluno(idAluno,transacao)
    const [id]  = await transacao('tbl_comentario').insert({
        texto             : texto,
        data_hora         : agora(),
        tipo_interacao    : 'COMENTARIO',
        anonimo           : 0,
        status            : 'enviada',
        id_usuario        : aluno.id_usuario,
        id_comunicado     : pai.id_comunicado,
        id_comentario_pai : idComentario
    })

    return {
        id                : Number(id),
        id_comentario_pai : Number(idComentario),
        conteudo          : texto
    }
})

// Função responsável por realizar a exclusão lógica de um comentário pertencente ao estudante
const removerComentario = async (idAluno, idComentario) => {
    const aluno      = await buscarAluno(idAluno)
    const quantidade = await conexao('tbl_comentario')
        .where({
            id         : idComentario,
            id_usuario : aluno.id_usuario
        })
        .whereNull('removido_em')
        .update({
            status      : 'removida',
            removido_em : agora()
        })

    return quantidade > 0
}

// ---| Redes de Apoio e Avaliações |---

// Função responsável por listar as redes de apoio ativas vinculadas às instituições do estudante, ordenadas por distância
const { fotoValida } = require('../../../service/geoapify/commonsService')
const listarRedesApoio = async (idAluno, filtros = {}) => {
    const matriculas      = await buscarMatriculasAtivas(idAluno)
    const idsInstituicoes = [...new Set(matriculas.map((item) => Number(item.id_instituicao)))]

    if (!idsInstituicoes.length) return []

    const consulta = conexao('vw_redes_apoio_instituicao')
        .whereIn('id_instituicao', idsInstituicoes)
        .where('ativa', 1)

    if (filtros.instituicao_id !== undefined) consulta.where('id_instituicao', Number(filtros.instituicao_id));
    if (filtros.idRede !== undefined) consulta.where('id_rede_de_apoio', Number(filtros.idRede));
    if (filtros.termo_busca) {
        consulta.andWhere((q) => {
            q.where('nome', 'like', `%${filtros.termo_busca}%`)
             .orWhere('especialidade', 'like', `%${filtros.termo_busca}%`)
             .orWhere('categoria', 'like', `%${filtros.termo_busca}%`)
        })
    }

    const registros = await consulta
        .select('*')
        .orderBy('nome', 'asc')
        .limit(limitar(filtros.limite, 50, 100))

    const idsRedes = [...new Set(registros.map(r=>r.id_rede_de_apoio))];
    const fotos = idsRedes.length ? await conexao('tbl_rede_de_apoio').whereIn('id',idsRedes).select('id','foto_commons') : [];
    const fotosPorId = new Map(fotos.map(r=>[Number(r.id),fotoValida(r.foto_commons)]));
    const idsMidia = [...new Set(registros.flatMap(r=>[r.id_midia_thumb,r.id_midia_banner]).filter(Boolean))];
    const midias = idsMidia.length ? await conexao('tbl_midia').whereIn('id',idsMidia).where({container:process.env.AZURE_STORAGE_CONTAINER || 'bloom-midias-instituicao',estado:'ativo',finalidade:'arquivo_institucional'}).select('id','blob_name','mime_type') : [];
    const base = String(process.env.PUBLIC_API_BASE_URL || `http://localhost:${process.env.PORT || 8082}`).replace(/\/$/,'');
    const urlMidia = id => { const m=midias.find(m=>Number(m.id)===Number(id)); if(!m || !/^image\//.test(m.mime_type))return null;const nome=String(m.blob_name);const dono=Number(nome.match(/^inst_(\d+)_/)?.[1]);if(!idsInstituicoes.includes(dono)||!/^inst_\d+_[A-Za-z0-9._-]+$/.test(nome)||nome.includes('..')||nome.includes('_evidencia_'))return null;return `${base}/v1/bloom/instituicao/arquivos/${encodeURIComponent(nome)}`;};
    const latitude  = Number(filtros.latitude)
    const longitude = Number(filtros.longitude)

    return [...new Map(registros.map(r=>[Number(r.id_rede_de_apoio),r])).values()]
        .map((item) => {
            let distancia = null

            if (
                Number.isFinite(latitude)  &&
                Number.isFinite(longitude) &&
                item.latitude  !== null    &&
                item.longitude !== null
            ) {
                const rad  = (valor) => valor * Math.PI / 180
                const dLat = rad(Number(item.latitude)  - latitude)
                const dLon = rad(Number(item.longitude) - longitude)
                const a    = Math.sin(dLat / 2) ** 2
                    + Math.cos(rad(latitude))
                    * Math.cos(rad(Number(item.latitude)))
                    * Math.sin(dLon / 2) ** 2

                distancia = Number((6371 * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a))).toFixed(1))
            }

            return {
                id                       : Number(item.id_rede_de_apoio),
                nome                     : item.nome,
                especialidade            : item.especialidade || item.categoria,
                descricao                : item.descricao,
                fonte_dados              : item.fonte_dados,
                osm_tipo                 : item.osm_tipo,
                osm_id                   : item.osm_id,
                foto_commons             : fotosPorId.get(Number(item.id_rede_de_apoio)) || null,
                foto_thumb_url           : urlMidia(item.id_midia_thumb),
                banner_url               : urlMidia(item.id_midia_banner),
                midias                   : {
                    foto_thumb_id : item.id_midia_thumb  ? Number(item.id_midia_thumb)  : null,
                    banner_id     : item.id_midia_banner ? Number(item.id_midia_banner) : null
                },
                avaliacao_media          : Number(item.avaliacao_media  || 0),
                total_avaliacoes         : Number(item.total_avaliacoes || 0),
                distancia_km             : distancia,
                endereco                 : item.endereco,
                cep                      : item.cep,
                telefone                 : item.telefone,
                email                    : item.email,
                latitude                 : item.latitude,
                longitude                : item.longitude,
                whatsapp_numero          : item.whatsapp_numero,
                url_site_ou_rede_social  : item.url_site_ou_rede_social,
                verificada               : Boolean(Number(item.verificada))
            }
        })
        .sort((a, b) => (a.distancia_km ?? Infinity) - (b.distancia_km ?? Infinity))
}

// Função responsável por consultar os detalhes de uma rede de apoio específica acessível ao estudante
const obterRedeApoio = async (idAluno, idRede) => {
    const registros = await listarRedesApoio(idAluno, { limite: 1, idRede })
    return registros.find((item) => item.id === Number(idRede)) || null
}

// Função responsável por buscar a avaliação registrada pelo estudante para uma rede de apoio
const obterMinhaAvaliacaoRede = async (idAluno, idRede) => {
    return conexao('tbl_avaliacao_rede_apoio')
        .where({
            id_aluno         : idAluno,
            id_rede_de_apoio : idRede
        })
        .first('id', 'nota', 'comentario', 'status', 'criada_em', 'atualizada_em')
}

// Função responsável por criar ou atualizar a avaliação (nota e comentário) do estudante sobre uma rede de apoio
const avaliarRedeApoio = async (idAluno, idRede, dados) => {
    if (!await obterRedeApoio(idAluno, idRede)) return null

    const nota       = Number(dados.nota)
    const comentario = dados.comentario === undefined || dados.comentario === null
        ? null
        : String(dados.comentario).trim()

    if (!Number.isInteger(nota) || nota < 1 || nota > 5 || (comentario && comentario.length > 1000)) {
        throw erro('DADOS_INVALIDOS')
    }

    await conexao('tbl_avaliacao_rede_apoio')
        .insert({
            id_rede_de_apoio : idRede,
            id_aluno         : idAluno,
            nota             : nota,
            comentario       : comentario,
            status           : 'publicada'
        })
        .onConflict(['id_rede_de_apoio', 'id_aluno'])
        .merge({
            nota          : nota,
            comentario    : comentario,
            status        : 'publicada',
            atualizada_em : agora()
        })

    return obterMinhaAvaliacaoRede(idAluno, idRede)
}

// ---| Denúncias e Chat Anônimo (Fluxo do Estudante) |---

// Função responsável por listar os catálogos auxiliares para abertura de denúncia na instituição
const listarCatalogosDenuncia = async (idAluno, idInstituicao) => {
    await exigirMatriculaAtiva(idAluno, idInstituicao)

    const [tipos, envolvidos, locais, salas] = await Promise.all([
        conexao('tbl_tipo_denuncia')
            .where({ ativo: 1 })
            .select('id', 'nome', 'codigo')
            .orderBy('nome', 'asc'),
        conexao('tbl_tipo_envolvido')
            .where({ ativo: 1 })
            .select('id', 'tipo as nome', 'codigo')
            .orderBy('tipo', 'asc'),
        conexao('tbl_local_instituicao')
            .where({
                id_instituicao : idInstituicao,
                ativo          : 1
            })
            .select('id', 'nome', 'descricao')
            .orderBy('nome', 'asc'),
        conexao('tbl_sala').where({id_instituicao:idInstituicao}).select('id','nome','descricao','ativa').orderBy('nome','asc')
    ])
    const nomesSalas=new Set(salas.map(x=>x.nome.trim().toLocaleLowerCase('pt-BR')))
    const opcoes=[...salas.filter(x=>Number(x.ativa)===1).map(x=>({...x,id:`sala:${x.id}`,origem:'sala'})),...locais.filter(x=>!nomesSalas.has(x.nome.trim().toLocaleLowerCase('pt-BR')))].sort((a,b)=>a.nome.localeCompare(b.nome,'pt-BR'))

    return {
        tipos_denuncia : tipos,
        envolvidos     : envolvidos,
        locais         : opcoes
    }
}

// Função responsável por listar as denúncias abertas pelo estudante
const listarDenuncias = async (idAluno, filtros = {}) => {
    const consulta = conexao('vw_denuncias_estudante').where({ id_aluno: idAluno })

    if (filtros.instituicao_id) {
        consulta.andWhere('id_instituicao', Number(filtros.instituicao_id))
    }

    const registros = await consulta
        .select('*')
        .orderBy('data_hora', 'desc')
        .limit(limitar(filtros.limite, 50, 100))
        .offset(Math.max(0, Number(filtros.offset || 0)))

    return registros.map((item) => ({
        id                    : Number(item.id_denuncia),
        protocolo             : item.protocolo,
        status                : item.status_atual,
        status_codigo         : item.codigo_status,
        categoria_resumo      : item.tipos_denuncia,
        data_hora             : item.data_hora,
        data_ocorrencia       : item.data_ocorrencia,
        horario_aproximado    : item.horario_aproximado,
        novas_mensagens_count : Number(item.novas_mensagens_count || 0),
        chat_id               : item.id_chat_anonimo ? Number(item.id_chat_anonimo) : null,
        status_chat           : item.status_sala,
        anonima               : Boolean(Number(item.anonima))
    }))
}

// Função responsável por registrar uma nova denúncia, seus vínculos, evidências, histórico inicial e sala de chat
const criarDenuncia = async (idAluno, dados, evidencias = []) => conexao.transaction(async (transacao) => {
    const idInstituicao = Number(dados.instituicao_id || dados.id_instituicao)
    if (!inteiro(idInstituicao)) throw erro('DADOS_INVALIDOS', 'instituicao_id obrigatorio.')

    await exigirMatriculaAtiva(idAluno, idInstituicao, transacao)

    const resolverCatalogo = async (valores, tabela, campoNome) => {
        let itens = valores

        if (typeof itens === 'string') {
            try {
                itens = JSON.parse(itens)
            } catch (error) {
                itens = itens.split(',').map((valor) => valor.trim()).filter(Boolean)
            }
        }

        if (!Array.isArray(itens)) {
            itens = itens === undefined || itens === null || itens === '' ? [] : [itens]
        }

        if (!itens.length) return []

        const ids     = itens.filter((valor) => /^\d+$/.test(String(valor))).map(Number)
        const codigos = itens
            .filter((valor) => !/^\d+$/.test(String(valor)))
            .map((valor) => String(valor).trim().toLowerCase())
            .filter(Boolean)

        const consulta = transacao(tabela).where('ativo', 1)
        consulta.andWhere((qb) => {
            if (ids.length)                  qb.orWhereIn('id', ids)
            if (codigos.length)              qb.orWhereIn('codigo', codigos)
            if (codigos.length && campoNome) codigos.forEach((codigo) => qb.orWhereRaw('LOWER(??) = ?', [campoNome, codigo]))
        })

        const registros   = await consulta.select('id')
        const encontrados = registros.map((item) => Number(item.id))

        if (encontrados.length !== new Set(itens.map(String)).size) {
            const validacao = await transacao(tabela)
                .where('ativo', 1)
                .andWhere((qb) => {
                    if (ids.length)     qb.orWhereIn('id', ids)
                    if (codigos.length) qb.orWhereIn('codigo', codigos)
                })
                .count({ total: '*' })
                .first()

            if (Number(validacao?.total || 0) < new Set(itens.map(String)).size) {
                throw erro('DADOS_INVALIDOS', 'Um dos valores de catalogo informados e invalido.')
            }
        }

        return encontrados
    }

    const tipos      = await resolverCatalogo(dados.tipos_denuncia, 'tbl_tipo_denuncia',    'nome')
    const envolvidos = await resolverCatalogo(dados.envolvidos,     'tbl_tipo_envolvido',   'tipo')

    if (!tipos.length)         throw erro('DADOS_INVALIDOS', 'Selecione ao menos um tipo de denuncia.')
    if (evidencias.length > 4) throw erro('DADOS_INVALIDOS', 'O limite e de quatro evidencias.')

    const descricao = String(dados.conteudo || dados.relato || '').trim()
    if (!descricao || descricao.length > 1000) {
        throw erro('DADOS_INVALIDOS', 'O relato deve conter de 1 a 1000 caracteres.')
    }

    const statusInicial = await transacao('tbl_status_denuncia')
        .where({ codigo: 'enviada', ativo: 1 })
        .first('id', 'nome', 'codigo')

    if (!statusInicial) throw erro('CATALOGO_AUSENTE', 'Status inicial de denuncia ausente.')

    const valorLocal=String(dados.local_id || '')
    let nomeSala=null
    if(valorLocal.startsWith('sala:')){
        const idSala=Number(valorLocal.slice(5))
        if(!inteiro(idSala))throw erro('DADOS_INVALIDOS','Sala invalida.')
        const sala=await transacao('tbl_sala').where({id:idSala,id_instituicao:idInstituicao,ativa:1}).first('nome')
        if(!sala)throw erro('DADOS_INVALIDOS','A sala selecionada nao pertence a instituicao ou esta inativa.')
        nomeSala=String(sala.nome).slice(0,100)
    } else if(valorLocal && !inteiro(Number(valorLocal))) throw erro('DADOS_INVALIDOS','Local invalido.')
    const localId = valorLocal && nomeSala===null ? Number(valorLocal) : null
    if (
        localId &&
        !await transacao('tbl_local_instituicao')
            .where({
                id             : localId,
                id_instituicao : idInstituicao,
                ativo          : 1
            })
            .first('id')
    ) {
        throw erro('DADOS_INVALIDOS', 'O local selecionado nao pertence a instituicao.')
    }

    const identificada = dados.anonima === false || dados.anonima === 'false' || dados.anonima === '0' || dados.anonima === 0
    const aluno        = await buscarAluno(idAluno, transacao)
    const protocolo    = `BL-${Date.now().toString(36).toUpperCase()}-${crypto.randomBytes(3).toString('hex').toUpperCase()}`

    const [idDenuncia] = await transacao('tbl_denuncia').insert({
        protocolo                : protocolo,
        descricao_do_relato      : descricao,
        data_hora                : agora(),
        data_ocorrencia          : dados.data_ocorrencia    || null,
        horario_aproximado       : dados.horario_aproximado || null,
        local                    : nomeSala || dados.local_nome || null,
        anonima                  : Number(!identificada),
        identificada_em          : identificada ? agora()          : null,
        id_usuario_identificacao : identificada ? aluno.id_usuario : null,
        id_local_instituicao     : localId,
        id_status_denuncia       : statusInicial.id,
        id_instituicao           : idInstituicao,
        id_aluno                 : idAluno,
        id_tipo_denuncia         : tipos[0]      || null,
        id_tipo_envolvido        : envolvidos[0] || null
    })

    await transacao('tbl_denuncia_tipo').insert(
        tipos.map((idTipo) => ({
            id_denuncia      : idDenuncia,
            id_tipo_denuncia : idTipo
        }))
    )

    if (envolvidos.length) {
        await transacao('tbl_denuncia_envolvido').insert(
            envolvidos.map((idTipo) => ({
                id_denuncia       : idDenuncia,
                id_tipo_envolvido : idTipo,
                descricao_outro   : dados.descricao_outro || null
            }))
        )
    }

    if (Array.isArray(dados.locais_adicionais)) {
        const nomes = dados.locais_adicionais.map((item) => String(item).trim()).filter(Boolean)

        if (nomes.length) {
            await transacao('tbl_local_ocorrencia').insert(
                nomes.map((nome) => ({
                    nome        : nome.slice(0, 100),
                    id_denuncia : idDenuncia
                }))
            )
        }
    }

    const [idHistorico] = await transacao('tbl_historico_status_denuncia').insert({
        id_denuncia            : idDenuncia,
        nome                   : statusInicial.nome,
        codigo                 : statusInicial.codigo,
        id_status_denuncia     : statusInicial.id,
        observacao             : 'Denuncia recebida pelo sistema.',
        id_usuario_responsavel : null
    })

    const [idChat] = await transacao('tbl_chat_anonimo').insert({
        id_denuncia         : idDenuncia,
        id_historico_status : idHistorico,
        status_sala         : 'aberta',
        data_de_abertura    : agora(),
        ultima_atualizacao  : agora()
    })

    if (evidencias.length) {
        const ids = []

        for (const evidencia of evidencias) {
            const [idEvidencia] = await transacao('tbl_evidencia').insert({
                url_arquivo : evidencia.url,
                id_midia    : evidencia.id_midia || null
            })
            ids.push({
                id_denuncia  : idDenuncia,
                id_evidencia : idEvidencia
            })
        }

        await transacao('tbl_denuncia_evidencia').insert(ids)
    }

    await transacao('tbl_auditoria_denuncia').insert({
        id_denuncia : idDenuncia,
        id_usuario  : aluno.id_usuario,
        acao        : 'IDENTIDADE_COMPARTILHADA',
        detalhe     : JSON.stringify({
            mensagem : 'O estudante solicitou compartilhar sua identidade.'
        }),
        criado_em   : agora()
    })

    return {
        id        : Number(idDenuncia),
        protocolo : protocolo,
        chat_id   : Number(idChat),
        status    : statusInicial.nome,
        anonima   : !identificada
    }
})

// Função responsável por consultar os detalhes, histórico e evidências de uma denúncia do estudante
const obterDenuncia = async (idAluno, idDenuncia) => {
    const denuncia = await conexao('vw_denuncias_estudante')
        .where({
            id_aluno    : idAluno,
            id_denuncia : idDenuncia
        })
        .first()

    if (!denuncia) return null

    const [historico, evidencias] = await Promise.all([
        conexao('vw_historico_denuncia_estudante')
            .where({
                id_denuncia : idDenuncia,
                id_aluno    : idAluno
            })
            .select('*')
            .orderBy('data_hora', 'asc'),
        conexao('vw_evidencias_denuncia_estudante')
            .where({
                id_denuncia : idDenuncia,
                id_aluno    : idAluno
            })
            .select('id_evidencia', 'url_arquivo')
    ])

    return {
        denuncia         : {
            id                 : Number(denuncia.id_denuncia),
            protocolo          : denuncia.protocolo,
            relato_completo    : denuncia.descricao_do_relato,
            data_hora          : denuncia.data_hora,
            data_ocorrencia    : denuncia.data_ocorrencia,
            horario_aproximado : denuncia.horario_aproximado,
            local              : denuncia.local,
            tipos              : denuncia.tipos_denuncia,
            envolvidos         : denuncia.tipos_envolvidos,
            anonima            : Boolean(Number(denuncia.anonima)),
            status             : denuncia.status_atual,
            chat_id            : denuncia.id_chat_anonimo ? Number(denuncia.id_chat_anonimo) : null,
            status_chat        : denuncia.status_sala,
            evidencias         : evidencias.map((item) => ({
                id_evidencia : Number(item.id_evidencia),
                url          : item.url_arquivo
            }))
        },
        historico_status : historico.map((item) => ({
            codigo    : item.codigo,
            titulo    : item.status,
            data_hora : item.data_hora
        }))
    }
}

// Função responsável por revelar a identidade do estudante em uma denúncia originalmente anônima
const identificarDenuncia = async (idAluno, idDenuncia) => conexao.transaction(async (transacao) => {
    const aluno    = await buscarAluno(idAluno, transacao)
    const denuncia = await transacao('tbl_denuncia')
        .where({
            id       : idDenuncia,
            id_aluno : idAluno
        })
        .forUpdate()
        .first('id', 'anonima')

    if (!denuncia) return false
    if (!Number(denuncia.anonima)) return { identificada: true }

    await transacao('tbl_denuncia')
        .where({ id: idDenuncia })
        .update({
            anonima                  : 0,
            identificada_em          : agora(),
            id_usuario_identificacao : aluno.id_usuario
        })

    await transacao('tbl_auditoria_denuncia').insert({
        id_denuncia : idDenuncia,
        id_usuario  : aluno.id_usuario,
        acao        : 'IDENTIDADE_COMPARTILHADA',
        detalhe     : JSON.stringify({ mensagem: 'O estudante solicitou compartilhar sua identidade.' }),
        criado_em   : agora()
    })

    return { identificada: true }
})

// Função responsável por encerrar uma denúncia e fechar sua sala de chat pelo próprio estudante
const encerrarDenuncia = async (idAluno, idDenuncia) => conexao.transaction(async (transacao) => {
    const denuncia = await transacao('tbl_denuncia')
        .where({
            id       : idDenuncia,
            id_aluno : idAluno
        })
        .first('id', 'id_instituicao')

    if (!denuncia) return false

    const status = await transacao('tbl_status_denuncia')
        .where({ codigo: 'encerrada', ativo: 1 })
        .first('id', 'nome', 'codigo', 'terminal')

    if (!status) throw erro('CATALOGO_AUSENTE')

    await transacao('tbl_denuncia')
        .where({ id: idDenuncia })
        .update({ id_status_denuncia: status.id })

    const [idHistorico] = await transacao('tbl_historico_status_denuncia').insert({
        id_denuncia            : idDenuncia,
        nome                   : status.nome,
        codigo                 : status.codigo,
        id_status_denuncia     : status.id,
        observacao             : 'Encerrada pelo estudante.',
        id_usuario_responsavel : null
    })

    await transacao('tbl_chat_anonimo')
        .where({ id_denuncia: idDenuncia })
        .update({
            status_sala         : 'encerrada',
            encerrado_em        : agora(),
            ultima_atualizacao  : agora(),
            id_historico_status : idHistorico
        })

    return {
        id          : Number(idDenuncia),
        status      : status.codigo,
        status_chat : 'encerrada'
    }
})

// Função responsável por listar as mensagens do chat da denúncia e marcar mensagens institucionais como lidas
const listarMensagensDenuncia = async (idAluno, idDenuncia) => conexao.transaction(async (transacao) => {
    const denuncia = await transacao('tbl_denuncia')
        .where({
            id       : idDenuncia,
            id_aluno : idAluno
        })
        .first('id')

    if (!denuncia) return null

    const chat = await transacao('tbl_chat_anonimo')
        .where({ id_denuncia: idDenuncia })
        .first('id', 'status_sala', 'ultima_atualizacao')

    if (!chat) return { mensagens: [], status_sala: 'encerrada' }

    const aluno = await buscarAluno(idAluno, transacao)

    await transacao('tbl_mensagem_chat')
        .where({
            id_chat_anonimo : chat.id,
            remetente_tipo  : 'instituicao'
        })
        .whereNull('lida_em')
        .update({
            lida_em           : agora(),
            id_usuario_leitor : aluno.id_usuario
        })

    const mensagens = await transacao('vw_mensagens_chat_denuncia_estudante')
        .where({
            id_aluno    : idAluno,
            id_denuncia : idDenuncia
        })
        .select('id_mensagem', 'texto', 'data_hora', 'remetente_tipo', 'entregue_em', 'lida_em')
        .orderBy('data_hora', 'asc')

    return {
        chat      : {
            id                 : Number(chat.id),
            status_sala        : chat.status_sala,
            ultima_atualizacao : chat.ultima_atualizacao
        },
        mensagens : mensagens.map((item) => ({
            id             : Number(item.id_mensagem),
            conteudo       : item.texto,
            enviada_em     : item.data_hora,
            remetente_tipo : item.remetente_tipo,
            lida           : Boolean(item.lida_em)
        }))
    }
})

// Função responsável por enviar uma nova mensagem do estudante no chat da denúncia com idempotência
const enviarMensagemDenuncia = async (idAluno, idDenuncia, dados) => conexao.transaction(async (transacao) => {
    const denuncia = await transacao('tbl_denuncia')
        .where({
            id       : idDenuncia,
            id_aluno : idAluno
        })
        .first('id')

    if (!denuncia) return null

    const chat = await transacao('tbl_chat_anonimo')
        .where({ id_denuncia: idDenuncia })
        .forUpdate()
        .first('id', 'status_sala')

    if (!chat) throw erro('CHAT_ENCERRADO')

    const texto = String(dados.conteudo || '').trim()
    if (!texto || texto.length > 1000) {
        throw erro('DADOS_INVALIDOS', 'A mensagem deve conter de 1 a 1000 caracteres.')
    }

    const aluno = await buscarAluno(idAluno, transacao)
    const chave = String(dados.client_message_id || '').trim() || null

    if (chave && chave.length > 100) {
        throw erro('DADOS_INVALIDOS', 'client_message_id deve ter no maximo 100 caracteres.')
    }

    if (chave) {
        const mensagemAnterior = await transacao('tbl_mensagem_chat')
            .where({
                id_chat_anonimo   : chat.id,
                client_message_id : chave
            })
            .forUpdate()
            .first('id', 'texto', 'data_hora', 'remetente_tipo')

        if (mensagemAnterior) {
            return {
                id                    : Number(mensagemAnterior.id),
                conteudo              : mensagemAnterior.texto,
                remetente_tipo        : mensagemAnterior.remetente_tipo || 'estudante',
                enviada_em            : mensagemAnterior.data_hora,
                repeticao_idempotente : true
            }
        }
    }

    if (chat.status_sala !== 'aberta') throw erro('CHAT_ENCERRADO')

    const enviadaEm = agora()
    const [id]      = await transacao('tbl_mensagem_chat').insert({
        texto                    : texto,
        data_hora                : enviadaEm,
        enviada_pela_instituicao : 0,
        remetente_tipo           : 'estudante',
        id_usuario_remetente     : aluno.id_usuario,
        id_chat_anonimo          : chat.id,
        client_message_id        : chave
    })

    await transacao('tbl_chat_anonimo')
        .where({ id: chat.id })
        .update({ ultima_atualizacao: enviadaEm })

    return {
        id                    : Number(id),
        conteudo              : texto,
        remetente_tipo        : 'estudante',
        enviada_em            : enviadaEm,
        repeticao_idempotente : false
    }
})

// ---| Administração Institucional: Denúncias, Interações e Locais |---

// Função responsável por listar as denúncias recebidas pela instituição com filtros por status e termo de busca
const listarDenunciasInstituicao = async (idInstituicao, filtros = {}) => {
    const consulta = conexao('vw_denuncias_instituicao').where({ id_instituicao: idInstituicao })

    if (filtros.status) consulta.andWhere('codigo_status', filtros.status)
    if (filtros.termo_busca) {
        consulta.andWhere((q) => {
            q.where('protocolo', 'like', `%${filtros.termo_busca}%`)
             .orWhere('tipos_denuncia', 'like', `%${filtros.termo_busca}%`)
             .orWhere('descricao_do_relato', 'like', `%${filtros.termo_busca}%`)
        })
    }

    const registros = await consulta
        .select('*')
        .orderBy('data_hora', 'desc')
        .limit(limitar(filtros.limite, 50, 100))
        .offset(Math.max(0, Number(filtros.offset || 0)))

    return registros.map((item) => ({
        id                    : Number(item.id_denuncia),
        protocolo             : item.protocolo,
        categoria             : item.tipos_denuncia,
        previa_relato         : String(item.descricao_do_relato || '').slice(0, 180),
        relato_completo       : item.descricao_do_relato,
        data_recebimento      : item.data_hora,
        data_ocorrencia       : item.data_ocorrencia,
        horario_aproximado    : item.horario_aproximado,
        local                 : item.local,
        envolvidos            : item.tipos_envolvidos,
        anonima               : Boolean(Number(item.anonima)),
        id_aluno_identificado : item.id_aluno_identificado ? Number(item.id_aluno_identificado) : null,
        status                : item.status_atual,
        codigo_status         : item.codigo_status,
        chat_id               : item.id_chat_anonimo ? Number(item.id_chat_anonimo) : null,
        status_chat           : item.status_chat
    }))
}

// Função responsável por consolidar os indicadores quantitativos de denúncias da instituição por estágio
const resumirDenunciasInstituicao = async (idInstituicao) => {
    const registros = await conexao('vw_denuncias_instituicao')
        .where({ id_instituicao: idInstituicao })
        .select('codigo_status')
        .count({ total: '*' })
        .groupBy('codigo_status')

    const resumo = {
        recebidas    : 0,
        em_andamento : 0,
        resolvidas   : 0,
        total        : 0
    }

    for (const item of registros) {
        const quantidade = Number(item.total || 0)
        resumo.total    += quantidade

        if (['enviada', 'recebida', 'lida_pela_equipe'].includes(item.codigo_status)) {
            resumo.recebidas += quantidade
        } else if (item.codigo_status === 'em_andamento') {
            resumo.em_andamento += quantidade
        } else if (['encerrada', 'resolvida', 'concluida'].includes(item.codigo_status)) {
            resumo.resolvidas += quantidade
        }
    }

    return resumo
}

// Função responsável por atualizar o status de uma denúncia pela equipe institucional e registrar histórico
const alterarStatusDenuncia = async (idInstituicao, idDenuncia, codigoStatus, idUsuario, observacao = null) => conexao.transaction(async (transacao) => {
    const denuncia = await transacao('tbl_denuncia')
        .where({
            id             : idDenuncia,
            id_instituicao : idInstituicao
        })
        .first('id')

    if (!denuncia) return false

    const status = await transacao('tbl_status_denuncia')
        .where({ codigo: codigoStatus, ativo: 1 })
        .first('id', 'nome', 'codigo', 'terminal')

    if (!status) throw erro('DADOS_INVALIDOS', 'Status de denuncia inexistente.')

    await transacao('tbl_denuncia')
        .where({ id: idDenuncia })
        .update({ id_status_denuncia: status.id })

    const [idHistorico] = await transacao('tbl_historico_status_denuncia').insert({
        id_denuncia            : idDenuncia,
        nome                   : status.nome,
        codigo                 : status.codigo,
        id_status_denuncia     : status.id,
        observacao             : observacao,
        id_usuario_responsavel : idUsuario
    })

    if (Number(status.terminal)) {
        await transacao('tbl_chat_anonimo')
            .where({ id_denuncia: idDenuncia })
            .update({
                status_sala         : 'encerrada',
                encerrado_em        : agora(),
                ultima_atualizacao  : agora(),
                id_historico_status : idHistorico
            })
    }

    return {
        status         : status.codigo,
        nome           : status.nome,
        chat_encerrado : Boolean(Number(status.terminal))
    }
})

// Função responsável por listar as mensagens do chat de denúncia sob a visão institucional e marcar mensagens do estudante como lidas
const listarMensagensDenunciaInstituicao = async (idInstituicao, idDenuncia, idUsuario) => conexao.transaction(async (transacao) => {
    const denuncia = await transacao('tbl_denuncia')
        .where({
            id             : idDenuncia,
            id_instituicao : idInstituicao
        })
        .first('id')

    if (!denuncia) return null

    const chat = await transacao('tbl_chat_anonimo')
        .where({ id_denuncia: idDenuncia })
        .first('id', 'status_sala', 'ultima_atualizacao')

    if (!chat) return { chat: null, mensagens: [] }

    await transacao('tbl_mensagem_chat')
        .where({ id_chat_anonimo: chat.id })
        .where(function () {
            this.where('remetente_tipo', 'estudante')
                .orWhere(function () {
                    this.whereNull('remetente_tipo')
                        .andWhere('enviada_pela_instituicao', 0)
                })
        })
        .whereNull('lida_em')
        .update({
            lida_em           : agora(),
            id_usuario_leitor : idUsuario
        })

    const mensagens = await transacao('vw_mensagens_chat_denuncia')
        .where({
            id_instituicao : idInstituicao,
            id_denuncia    : idDenuncia
        })
        .select('*')
        .orderBy('data_hora', 'asc')

    return {
        chat      : {
            id                 : Number(chat.id),
            status_sala        : chat.status_sala,
            ultima_atualizacao : chat.ultima_atualizacao
        },
        mensagens : mensagens.map((item) => ({
            id             : Number(item.id_mensagem),
            conteudo       : item.texto,
            enviada_em     : item.data_hora,
            remetente_tipo : item.remetente_tipo,
            lida           : Boolean(item.lida_em)
        }))
    }
})

// Função responsável por enviar uma mensagem da equipe institucional no chat da denúncia com idempotência
const enviarMensagemInstituicao = async (idInstituicao, idDenuncia, idUsuario, idFuncionario, dados) => conexao.transaction(async (transacao) => {
    const denuncia = await transacao('tbl_denuncia')
        .where({
            id             : idDenuncia,
            id_instituicao : idInstituicao
        })
        .first('id')

    if (!denuncia) return null

    const chat = await transacao('tbl_chat_anonimo')
        .where({ id_denuncia: idDenuncia })
        .forUpdate()
        .first('id', 'status_sala')

    if (!chat) throw erro('CHAT_ENCERRADO')

    const texto = String(dados.conteudo || '').trim()
    if (!texto || texto.length > 1000) {
        throw erro('DADOS_INVALIDOS', 'A mensagem deve conter de 1 a 1000 caracteres.')
    }

    const chave = String(dados.client_message_id || '').trim() || null
    if (chave && chave.length > 100) {
        throw erro('DADOS_INVALIDOS', 'client_message_id deve ter no maximo 100 caracteres.')
    }

    if (chave) {
        const mensagemAnterior = await transacao('tbl_mensagem_chat')
            .where({
                id_chat_anonimo   : chat.id,
                client_message_id : chave
            })
            .forUpdate()
            .first('id', 'texto', 'data_hora', 'remetente_tipo')

        if (mensagemAnterior) {
            return {
                id                    : Number(mensagemAnterior.id),
                conteudo              : mensagemAnterior.texto,
                remetente_tipo        : mensagemAnterior.remetente_tipo || 'instituicao',
                enviada_em            : mensagemAnterior.data_hora,
                repeticao_idempotente : true
            }
        }
    }

    if (chat.status_sala !== 'aberta') throw erro('CHAT_ENCERRADO')

    const enviadaEm = agora()
    const [id]      = await transacao('tbl_mensagem_chat').insert({
        texto                    : texto,
        data_hora                : enviadaEm,
        enviada_pela_instituicao : 1,
        remetente_tipo           : 'instituicao',
        id_usuario_remetente     : idUsuario,
        id_funcionario_remetente : idFuncionario || null,
        id_chat_anonimo          : chat.id,
        client_message_id        : chave
    })

    await transacao('tbl_chat_anonimo')
        .where({ id: chat.id })
        .update({ ultima_atualizacao: enviadaEm })

    return {
        id                    : Number(id),
        conteudo              : texto,
        remetente_tipo        : 'instituicao',
        enviada_em            : enviadaEm,
        repeticao_idempotente : false
    }
})

// Função responsável por consultar os detalhes completos, histórico e evidências de uma denúncia na visão institucional
// Identidade somente após identificação explícita e dentro da instituição autorizada.
const obterPerfilIdentificadoDenuncia = async (idInstituicao, idDenuncia) => {
    const vinculo = await conexao('vw_denuncias_instituicao').where({id_instituicao:idInstituicao,id_denuncia:idDenuncia,anonima:0}).first('id_aluno_identificado')
    if (!vinculo || !inteiro(vinculo.id_aluno_identificado)) return null
    return await conexao('tbl_aluno as a').join('tbl_usuario as u','u.id','a.id_usuario')
        .where('a.id',vinculo.id_aluno_identificado).first('a.id','u.nome','a.foto_de_perfil','a.id_midia_foto') || null
}

const obterDenunciaInstituicao = async (idInstituicao, idDenuncia) => {
    const denuncia = await conexao('vw_denuncias_instituicao')
        .where({
            id_instituicao : idInstituicao,
            id_denuncia    : idDenuncia
        })
        .first()

    if (!denuncia) return null
    const perfilIdentificado = Number(denuncia.anonima) === 0 ? await obterPerfilIdentificadoDenuncia(idInstituicao,idDenuncia) : null

    const [historico, evidencias] = await Promise.all([
        conexao('vw_historico_denuncia_instituicao')
            .where({
                id_instituicao : idInstituicao,
                id_denuncia    : idDenuncia
            })
            .select('id_historico_status', 'data_hora', 'status', 'codigo', 'observacao', 'ordem_status')
            .orderBy('data_hora', 'asc'),
        conexao('vw_evidencias_denuncia_instituicao')
            .where({
                id_instituicao : idInstituicao,
                id_denuncia    : idDenuncia
            })
            .select('id_evidencia', 'url_arquivo', 'nome_original', 'mime_type', 'tamanho_bytes')
    ])

    return {
        denuncia         : {
            id                    : Number(denuncia.id_denuncia),
            protocolo             : denuncia.protocolo,
            categoria             : denuncia.tipos_denuncia,
            relato_completo       : denuncia.descricao_do_relato,
            data_recebimento      : denuncia.data_hora,
            data_ocorrencia       : denuncia.data_ocorrencia,
            horario_aproximado    : denuncia.horario_aproximado,
            local                 : denuncia.local,
            envolvidos            : denuncia.tipos_envolvidos,
            anonima               : Boolean(Number(denuncia.anonima)),
            id_aluno_identificado : denuncia.id_aluno_identificado ? Number(denuncia.id_aluno_identificado) : null,
            aluno_identificado : perfilIdentificado ? { id: Number(perfilIdentificado.id), nome: perfilIdentificado.nome, possui_foto: Boolean(perfilIdentificado.foto_de_perfil || perfilIdentificado.id_midia_foto) } : null,
            status                : denuncia.status_atual,
            codigo_status         : denuncia.codigo_status,
            chat_id               : denuncia.id_chat_anonimo ? Number(denuncia.id_chat_anonimo) : null,
            status_chat           : denuncia.status_chat,
            evidencias            : evidencias.map((item) => ({
                id            : Number(item.id_evidencia),
                url           : item.url_arquivo,
                nome          : item.nome_original,
                mime_type     : item.mime_type,
                tamanho_bytes : item.tamanho_bytes
            }))
        },
        historico_status : historico.map((item) => ({
            id         : Number(item.id_historico_status),
            codigo     : item.codigo,
            titulo     : item.status,
            data_hora  : item.data_hora,
            observacao : item.observacao,
            ordem      : item.ordem_status
        }))
    }
}

// Função responsável por listar todas as interações (comentários e perguntas) de um comunicado institucional
const listarInteracoesInstituicao = async (idInstituicao, idComunicado) => {
    const comunicado = await conexao('tbl_comunicado')
        .where({
            id             : idComunicado,
            id_instituicao : idInstituicao
        })
        .first('id')

    if (!comunicado) return null

    const itens = await conexao('vw_comentarios_feed')
        .where({ id_comunicado: idComunicado })
        .whereNull('removido_em')
        .select('*')
        .orderBy('data_hora', 'asc')

    return {
        total : itens.length,
        itens : itens
    }
}

// Função responsável por registrar a resposta oficial da instituição a um comentário ou pergunta no feed
const responderInteracaoInstituicao = async (idInstituicao, idComunicado, idComentario, idUsuario, dados) => conexao.transaction(async (transacao) => {
    const comunicado = await transacao('tbl_comunicado')
        .where({
            id             : idComunicado,
            id_instituicao : idInstituicao
        })
        .first('id')

    if (!comunicado) return null

    const comentario = await transacao('tbl_comentario')
        .where({
            id            : idComentario,
            id_comunicado : idComunicado
        })
        .first('id')

    if (!comentario) return null

    const texto = String(dados.conteudo || '').trim()
    if (!texto || texto.length > 1000) throw erro('DADOS_INVALIDOS')

    const [id] = await transacao('tbl_comentario').insert({
        texto             : texto,
        data_hora         : agora(),
        tipo_interacao    : 'COMENTARIO',
        anonimo           : 0,
        status            : 'respondida',
        id_usuario        : idUsuario,
        id_comunicado     : idComunicado,
        id_comentario_pai : idComentario
    })

    await transacao('tbl_comentario')
        .where({ id: idComentario })
        .update({ status: 'respondida' })

    return {
        id                : Number(id),
        id_comentario_pai : Number(idComentario),
        conteudo          : texto,
        criado_em         : agora()
    }
})

// Função responsável por registrar um reporte institucional encaminhado para a fila de moderação Bloom
const reportarInteracaoInstituicao = async (idInstituicao, idComunicado, idComentario, idUsuario, dados) => conexao.transaction(async (transacao) => {
    const comunicado = await transacao('tbl_comunicado')
        .where({ id: idComunicado, id_instituicao: idInstituicao })
        .first('id')
    if (!comunicado) return null

    const comentario = await transacao('tbl_comentario')
        .where({ id: idComentario, id_comunicado: idComunicado })
        .whereNull('removido_em')
        .first('id')
    if (!comentario) return null

    const motivo = await transacao('tbl_motivo_reporte')
        .where({ id: dados.id_motivo_reporte })
        .first('id')
    if (!motivo) throw erro('DADOS_INVALIDOS', 'id_motivo_reporte')

    const existente = await transacao('tbl_reporte_comentario_instituicao')
        .where({ id_comentario: idComentario, id_instituicao: idInstituicao })
        .first('id', 'status_moderacao')
    if (existente) return { id_reporte: Number(existente.id), status: existente.status_moderacao, ja_reportado: true }

    const [id] = await transacao('tbl_reporte_comentario_instituicao').insert({
        id_comentario: idComentario,
        id_comunicado: idComunicado,
        id_instituicao: idInstituicao,
        id_usuario: idUsuario,
        id_motivo_reporte: dados.id_motivo_reporte,
        detalhes: dados.detalhes || null,
        status_moderacao: 'pendente'
    })

    return { id_reporte: Number(id), status: 'pendente', ja_reportado: false }
})

// Função responsável por ocultar logicamente um comentário do feed e suas respostas, preservando o histórico
const excluirInteracaoInstituicao = async (idInstituicao, idComunicado, idComentario) => conexao.transaction(async (transacao) => {
    const comentario = await transacao('tbl_comentario as comentario')
        .innerJoin('tbl_comunicado as comunicado', 'comunicado.id', 'comentario.id_comunicado')
        .where({ 'comentario.id': idComentario, 'comentario.id_comunicado': idComunicado, 'comunicado.id_instituicao': idInstituicao })
        .whereNull('comentario.removido_em')
        .first('comentario.id')
    if (!comentario) return false

    const removidoEm = agora()
    await transacao('tbl_comentario')
        .where({ id: idComentario })
        .orWhere({ id_comentario_pai: idComentario })
        .update({ status: 'removida', removido_em: removidoEm })

    return true
})

// Função responsável por listar todos os locais físicos cadastrados na instituição
const listarLocaisInstituicao = async (idInstituicao) => {
    return conexao('tbl_local_instituicao')
        .where({ id_instituicao: idInstituicao })
        .select('id', 'id_instituicao', 'nome', 'descricao', 'ativo')
        .orderBy('nome', 'asc')
}

// Função responsável por buscar os detalhes de um local físico específico da instituição
const obterLocalInstituicao = async (idInstituicao, idLocal) => {
    return conexao('tbl_local_instituicao')
        .where({
            id             : idLocal,
            id_instituicao : idInstituicao
        })
        .first('id', 'id_instituicao', 'nome', 'descricao', 'ativo')
}

// Função responsável por cadastrar um novo local físico para ocorrências na instituição
const criarLocalInstituicao = async (idInstituicao, dados) => {
    const nome = String(dados.nome || '').trim()
    if (!nome || nome.length > 100) {
        throw erro('DADOS_INVALIDOS', 'Nome do local deve conter de 1 a 100 caracteres.')
    }

    const [id] = await conexao('tbl_local_instituicao').insert({
        id_instituicao : idInstituicao,
        nome           : nome,
        descricao      : dados.descricao || null,
        ativo          : 1
    })

    return obterLocalInstituicao(idInstituicao, Number(id))
}

// Função responsável por atualizar os dados cadastrais ou status de um local físico da instituição
const atualizarLocalInstituicao = async (idInstituicao, idLocal, dados) => {
    const campos = {}

    if (dados.nome !== undefined) {
        const nome = String(dados.nome || '').trim()
        if (!nome || nome.length > 100) throw erro('DADOS_INVALIDOS')
        campos.nome = nome
    }

    if (dados.descricao !== undefined) campos.descricao = dados.descricao || null
    if (dados.ativo !== undefined)     campos.ativo     = Number(Boolean(dados.ativo))

    const quantidade = await conexao('tbl_local_instituicao')
        .where({
            id             : idLocal,
            id_instituicao : idInstituicao
        })
        .update(campos)

    return quantidade > 0
}

// Função responsável por desativar (exclusão lógica) um local físico da instituição
const excluirLocalInstituicao = async (idInstituicao, idLocal) => {
    const quantidade = await conexao('tbl_local_instituicao')
        .where({
            id             : idLocal,
            id_instituicao : idInstituicao
        })
        .update({ ativo: 0 })

    return quantidade > 0
}

// ---| Export das Funções |---
module.exports = {
    buscarAluno,
    buscarMatriculasAtivas,
    exigirMatriculaAtiva,
    listarInstituicoes,
    buscarInstituicaoPorCodigo,
    vincularEstudante,
    desvincularEstudante,
    obterInstituicaoDaMidiaEstudante,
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
    criarInteracao,
    listarMinhasPerguntas,
    curtirPublicacao,
    descurtirPublicacao,
    curtirComentario,
    descurtirComentario,
    responderComentario,
    removerComentario,
    listarRedesApoio,
    obterRedeApoio,
    obterMinhaAvaliacaoRede,
    avaliarRedeApoio,
    listarCatalogosDenuncia,
    listarDenuncias,
    criarDenuncia,
    obterDenuncia,
    identificarDenuncia,
    encerrarDenuncia,
    listarMensagensDenuncia,
    enviarMensagemDenuncia,
    listarDenunciasInstituicao,
    resumirDenunciasInstituicao,
    obterDenunciaInstituicao,
    obterPerfilIdentificadoDenuncia,
    alterarStatusDenuncia,
    listarMensagensDenunciaInstituicao,
    enviarMensagemInstituicao,
    listarInteracoesInstituicao,
    responderInteracaoInstituicao,
    reportarInteracaoInstituicao,
    excluirInteracaoInstituicao,
    listarLocaisInstituicao,
    obterLocalInstituicao,
    criarLocalInstituicao,
    atualizarLocalInstituicao,
    excluirLocalInstituicao
}