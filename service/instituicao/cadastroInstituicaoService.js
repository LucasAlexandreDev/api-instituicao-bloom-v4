/*****************************************************************************
 * Objective  : Validar localidade e coordenar o cadastro institucional no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.2
*****************************************************************************/

// ---| Import dos Services, DAOs e Módulos Auxiliares |---
const ibgeService    = require('../ibge/ibgeService')
const instituicaoDAO = require('../../model/DAO/instituicao/instituicaoDAO')
const catalogoDAO    = require('../../model/DAO/catalogo/catalogoDAO')

const {
    inteiroPositivo,
    textoValido,
    emailValido,
    urlValida,
    listaIdsValida,
    criarErro
} = require('../../utils/validacao')

// ---| Funções de Integração com a API de Autenticação |---

// Função responsável por montar a URL da API de Autenticação a partir das variáveis de ambiente
const montarUrlAutenticacao = (caminho) => {
    const base = process.env.AUTH_API_BASE_URL
    const prefixo = process.env.AUTH_API_PREFIX || '/v1/bloom/autenticacao'

    if (!base) {
        throw criarErro(
            'CONFIGURACAO_AUSENTE',
            'AUTH_API_BASE_URL nao configurada.'
        )
    }

    return new URL(
        `${prefixo.replace(/\/$/, '')}/${caminho.replace(/^\//, '')}`,
        base
    ).toString()
}

// Função responsável por realizar requisições autenticadas entre a API Instituição e a API Autenticação
const requisitarAutenticacao = async (caminho, metodo = 'GET', corpo = undefined) => {
    const chaveServico = process.env.INTEGRACAO_INSTITUICAO_SERVICE_KEY

    if (
        typeof chaveServico !== 'string' ||
        Buffer.byteLength(chaveServico, 'utf8') < 32
    ) {
        throw criarErro(
            'CONFIGURACAO_AUSENTE',
            'INTEGRACAO_INSTITUICAO_SERVICE_KEY ausente ou invalida.'
        )
    }

    let resposta

    try {
        const headers = {
            Accept: 'application/json',
            'X-Bloom-Service-Key': chaveServico
        }

        if (corpo !== undefined) {
            headers['Content-Type'] = 'application/json'
        }

        resposta = await fetch(montarUrlAutenticacao(caminho), {
            method: metodo,
            headers,
            body: corpo === undefined ? undefined : JSON.stringify(corpo),
            signal: AbortSignal.timeout(
                Number(process.env.AUTH_API_TIMEOUT_MS || 5000)
            )
        })
    } catch (error) {
        if (error.code === 'CONFIGURACAO_AUSENTE') throw error

        throw criarErro(
            'SERVICO_AUTENTICACAO_INDISPONIVEL',
            'Falha de comunicacao com a API de Autenticacao.'
        )
    }

    let body

    try {
        body = await resposta.json()
    } catch (error) {
        throw criarErro(
            'SERVICO_AUTENTICACAO_INDISPONIVEL',
            'A API de Autenticacao retornou uma resposta invalida.'
        )
    }

    return {
        status: resposta.status,
        body
    }
}

// Função responsável por validar o status HTTP e traduzir erros de resposta da API de Autenticação
const validarRespostaAutenticacao = (resultado, operacao) => {
    if (
        !resultado ||
        resultado.status < 200 ||
        resultado.status >= 300
    ) {
        const status = resultado ? resultado.status : 503

        const corpo = resultado && resultado.body
            ? resultado.body
            : {}

        if (status === 409) {
            throw criarErro(
                'EMAIL_DUPLICADO',
                'Ja existe uma conta cadastrada com esse endereco de e-mail.'
            )
        }

        if (status === 400 || status === 422) {
            throw criarErro(
                'DADOS_INVALIDOS',
                corpo.message || `Dados invalidos na operacao: ${operacao}.`
            )
        }

        if (status === 401 || status === 403) {
            throw criarErro(
                'INTEGRACAO_NAO_AUTORIZADA',
                'A API de Autenticacao recusou a chave de integracao.'
            )
        }

        throw criarErro(
            'SERVICO_AUTENTICACAO_INDISPONIVEL',
            `A API de Autenticacao nao concluiu a operacao: ${operacao}.`
        )
    }

    return resultado.body
}

// ---| Funções de Normalização e Validação |---

// Função responsável por normalizar textos para comparar nomes sem diferenciar acentos e maiúsculas
const normalizarTexto = (valor) => String(valor || '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .trim()
    .toLowerCase()

// Função responsável por extrair o valor escalar de opções enviadas como objeto ou primitivo
const obterValorOpcao = (valor) => {
    if (valor && typeof valor === 'object' && !Array.isArray(valor)) {
        return (
            valor.codigo_ibge ||
            valor.id ||
            valor.nome ||
            valor.segmento ||
            valor.value ||
            null
        )
    }

    return valor
}

// Função responsável por converter um valor em identificador numérico positivo quando válido
const obterCodigoNumerico = (valor) => {
    const valorNormalizado = obterValorOpcao(valor)

    if (!inteiroPositivo(valorNormalizado)) return null

    return Number(valorNormalizado)
}

// Função responsável por validar a política de senha exigida pela API de Autenticação V3
const validarSenha = (senha) => {
    if (typeof senha !== 'string') return false

    if (senha.length < 8) return false

    // Limite compatível com o bcrypt utilizado pela API de Autenticação
    if (Buffer.byteLength(senha, 'utf8') > 72) return false

    if (!/[A-Za-z]/.test(senha)) return false
    if (!/[A-Z]/.test(senha)) return false
    if (!/[0-9]/.test(senha)) return false
    if (!/[^A-Za-z0-9]/.test(senha)) return false

    return true
}

// Função responsável por validar os dados do cadastro institucional legado
const validarDados = (dados) => {
    if (!dados || typeof dados !== 'object' || Array.isArray(dados)) {
        return 'dados'
    }

    if (!textoValido(dados.nome, 150, true)) return 'nome'
    if (!emailValido(dados.email)) return 'email'
    if (!textoValido(dados.telefone, 20)) return 'telefone'
    if (!textoValido(dados.descricao, 65535)) return 'descricao'
    if (!urlValida(dados.logo)) return 'logo'
    if (!urlValida(dados.foto_da_unidade)) return 'foto_da_unidade'
    if (!urlValida(dados.site)) return 'site'

    if (!inteiroPositivo(dados.codigo_ibge_estado)) {
        return 'codigo_ibge_estado'
    }

    if (!inteiroPositivo(dados.codigo_ibge_cidade)) {
        return 'codigo_ibge_cidade'
    }

    if (
        dados.ids_segmentos !== undefined &&
        !listaIdsValida(dados.ids_segmentos)
    ) {
        return 'ids_segmentos'
    }

    return null
}

// Função responsável por validar os dados recebidos nas três etapas do cadastro institucional público
const validarDadosCadastroInstitucional = (dados) => {
    if (!dados || typeof dados !== 'object' || Array.isArray(dados)) {
        return 'dados_invalidos'
    }

    const dadosUsuario = dados.dados_usuario
    const dadosInstituicao = dados.dados_instituicao
    const definicaoSenha = dados.definicao_senha

    if (!dadosUsuario || typeof dadosUsuario !== 'object') {
        return 'dados_usuario'
    }

    if (!dadosInstituicao || typeof dadosInstituicao !== 'object') {
        return 'dados_instituicao'
    }

    if (!definicaoSenha || typeof definicaoSenha !== 'object') {
        return 'definicao_senha'
    }

    const nomeResponsavel = dadosUsuario.nome_completo || dadosUsuario.nome

    if (!textoValido(nomeResponsavel, 150, true)) {
        return 'nome_completo'
    }

    if (!emailValido(dadosUsuario.email)) {
        return 'email'
    }

    if (!textoValido(dadosUsuario.cargo, 80, true)) {
        return 'cargo'
    }

    const nomeInstituicao = dadosInstituicao.nome_instituicao || dadosInstituicao.nome

    if (!textoValido(nomeInstituicao, 150, true)) {
        return 'nome_instituicao'
    }

    if (!textoValido(dadosInstituicao.telefone, 20, true)) {
        return 'telefone'
    }

    if (
        dadosInstituicao.email !== undefined &&
        dadosInstituicao.email !== null &&
        dadosInstituicao.email !== '' &&
        !emailValido(dadosInstituicao.email)
    ) {
        return 'email_instituicao'
    }

    if (!dadosInstituicao.estado && !dadosInstituicao.codigo_ibge_estado) {
        return 'estado'
    }

    if (!dadosInstituicao.cidade && !dadosInstituicao.codigo_ibge_cidade) {
        return 'cidade'
    }

    if (
        dadosInstituicao.segmento_educacional === undefined &&
        dadosInstituicao.ids_segmentos === undefined
    ) {
        return 'segmento_educacional'
    }

    if (!validarSenha(definicaoSenha.senha)) {
        return 'senha'
    }

    if (
        typeof definicaoSenha.confirmar_senha !== 'string' ||
        definicaoSenha.confirmar_senha !== definicaoSenha.senha
    ) {
        return 'confirmar_senha'
    }

    return null
}

// ---| Funções de Resolução de Segmentos e Localidade |---

// Função responsável por converter os segmentos informados em IDs válidos existentes no catálogo e no banco
const resolverIdsSegmentos = async (dadosInstituicao) => {
    let segmentosRecebidos = dadosInstituicao.ids_segmentos

    if (segmentosRecebidos === undefined) {
        segmentosRecebidos = dadosInstituicao.segmento_educacional
    }

    if (!Array.isArray(segmentosRecebidos)) {
        segmentosRecebidos = [segmentosRecebidos]
    }

    if (!segmentosRecebidos.length) {
        throw criarErro('DADOS_INVALIDOS', 'segmento_educacional')
    }

    const segmentosBanco = await catalogoDAO.listar('segmentos')

    if (!segmentosBanco) {
        throw criarErro('CATALOGO_AUSENTE', 'Catalogo de segmentos nao encontrado.')
    }

    const idsSegmentos = segmentosRecebidos.map((segmentoRecebido) => {
        const valor = obterValorOpcao(segmentoRecebido)
        const codigo = obterCodigoNumerico(valor)

        if (codigo) {
            const encontrado = segmentosBanco.find(
                (segmento) => Number(segmento.id) === codigo
            )

            return encontrado ? Number(encontrado.id) : null
        }

        const nomeNormalizado = normalizarTexto(valor)

        const encontrado = segmentosBanco.find(
            (segmento) => normalizarTexto(segmento.segmento) === nomeNormalizado
        )

        return encontrado ? Number(encontrado.id) : null
    })

    if (idsSegmentos.some((id) => !id)) {
        throw criarErro('DADOS_INVALIDOS', 'segmento_educacional')
    }

    if (new Set(idsSegmentos).size !== idsSegmentos.length) {
        throw criarErro('DADOS_INVALIDOS', 'segmento_educacional')
    }

    if (!await instituicaoDAO.verificarSegmentos(idsSegmentos)) {
        throw criarErro('DADOS_INVALIDOS', 'segmento_educacional')
    }

    return idsSegmentos
}

// Função responsável por recuperar os nomes dos segmentos a partir dos IDs resolvidos
const obterNomesSegmentos = async (idsSegmentos) => {
    const segmentosBanco = await catalogoDAO.listar('segmentos')

    if (!segmentosBanco) {
        throw criarErro(
            'CATALOGO_AUSENTE',
            'Catalogo de segmentos nao encontrado.'
        )
    }

    return idsSegmentos.map((id) => {
        const segmento = segmentosBanco.find(
            (item) => Number(item.id) === Number(id)
        )

        return segmento ? segmento.segmento : null
    })
}

// Função responsável por localizar o estado pelo nome, sigla ou código IBGE
const resolverEstado = async (estadoRecebido) => {
    const valor = obterValorOpcao(estadoRecebido)
    const codigo = obterCodigoNumerico(valor)

    const estados = await ibgeService.listarEstados()

    if (codigo) {
        return estados.find(
            (estado) => Number(estado.codigo_ibge) === codigo
        ) || null
    }

    const nomeNormalizado = normalizarTexto(valor)

    return estados.find((estado) =>
        normalizarTexto(estado.nome) === nomeNormalizado ||
        normalizarTexto(estado.sigla) === nomeNormalizado
    ) || null
}

// Função responsável por localizar o município dentro do estado selecionado pelo nome ou código IBGE
const resolverCidade = async (estado, cidadeRecebida) => {
    const valor = obterValorOpcao(cidadeRecebida)
    const codigo = obterCodigoNumerico(valor)

    const municipios = await ibgeService.listarMunicipios(
        estado.codigo_ibge
    )

    if (codigo) {
        return municipios.find(
            (municipio) => Number(municipio.codigo_ibge) === codigo
        ) || null
    }

    const nomeNormalizado = normalizarTexto(valor)

    return municipios.find(
        (municipio) => normalizarTexto(municipio.nome) === nomeNormalizado
    ) || null
}

// Função responsável por validar a relação estado-município e retornar a localidade confirmada pelo IBGE
const resolverLocalidade = async (dadosInstituicao) => {
    const estadoRecebido =
        dadosInstituicao.codigo_ibge_estado ||
        dadosInstituicao.estado

    const cidadeRecebida =
        dadosInstituicao.codigo_ibge_cidade ||
        dadosInstituicao.cidade

    const estado = await resolverEstado(estadoRecebido)

    if (!estado) {
        throw criarErro('LOCALIDADE_INVALIDA', 'Estado informado invalido.')
    }

    const municipio = await resolverCidade(estado, cidadeRecebida)

    if (!municipio) {
        throw criarErro(
            'LOCALIDADE_INVALIDA',
            'O municipio nao pertence ao estado informado.'
        )
    }

    const localidade = await ibgeService.obterLocalidade(
        estado.codigo_ibge,
        municipio.codigo_ibge
    )

    if (!localidade) {
        throw criarErro(
            'LOCALIDADE_INVALIDA',
            'Nao foi possivel confirmar a localidade informada.'
        )
    }

    return {
        localidade,
        codigo_ibge_estado: Number(estado.codigo_ibge),
        codigo_ibge_cidade: Number(municipio.codigo_ibge)
    }
}

// ---| Funções de Orquestração e Cadastro Institucional |---

// Função responsável por cadastrar o administrador institucional com conta inicialmente pendente
const cadastrarAdministradorPendente = async (dadosUsuario, definicaoSenha) => {
    const resultado = await requisitarAutenticacao(
        '/integracao/instituicao/administradores',
        'POST',
        {
            nome: (dadosUsuario.nome_completo || dadosUsuario.nome).trim(),
            email: dadosUsuario.email.trim().toLowerCase(),
            senha: definicaoSenha.senha,
            confirmar_senha: definicaoSenha.confirmar_senha
        }
    )

    const resposta = validarRespostaAutenticacao(
        resultado,
        'cadastro do administrador institucional'
    )

    const idUsuario = Number(
        resposta &&
        resposta.response &&
        resposta.response.id_usuario
    )

    if (!Number.isSafeInteger(idUsuario) || idUsuario <= 0) {
        throw criarErro(
            'SERVICO_AUTENTICACAO_INDISPONIVEL',
            'A API de Autenticacao nao retornou um ID de usuario valido.'
        )
    }

    return idUsuario
}

// Função responsável por ativar a conta do administrador após a confirmação do vínculo institucional
const ativarAdministrador = async (idUsuario) => {
    const resultado = await requisitarAutenticacao(
        `/integracao/instituicao/administradores/${idUsuario}/ativar`,
        'PATCH'
    )

    validarRespostaAutenticacao(
        resultado,
        'ativacao do administrador institucional'
    )
}

// Função responsável por cancelar a conta pendente na Autenticação caso o cadastro institucional falhe
const cancelarAdministradorPendente = async (idUsuario) => {
    const resultado = await requisitarAutenticacao(
        `/integracao/instituicao/administradores/${idUsuario}/pendente`,
        'DELETE'
    )

    validarRespostaAutenticacao(
        resultado,
        'cancelamento do administrador institucional'
    )
}

// Função responsável por coordenar criação da conta, registro institucional e ativação do administrador
const cadastrarContaInstitucional = async (dados) => {
    const erroValidacao = validarDadosCadastroInstitucional(dados)

    if (erroValidacao) {
        throw criarErro('DADOS_INVALIDOS', erroValidacao)
    }

    const dadosUsuario = dados.dados_usuario
    const dadosInstituicao = dados.dados_instituicao
    const definicaoSenha = dados.definicao_senha

    // Resolve os catálogos e a localidade antes de criar a conta
    const [idsSegmentos, localidadeResolvida] = await Promise.all([
        resolverIdsSegmentos(dadosInstituicao),
        resolverLocalidade(dadosInstituicao)
    ])

    // Recupera os nomes dos segmentos para a resposta
    const nomesSegmentos = await obterNomesSegmentos(idsSegmentos)

    // Prepara os dados no formato esperado pelo DAO
    const dadosParaDAO = {
        nome: (
            dadosInstituicao.nome_instituicao ||
            dadosInstituicao.nome
        ).trim(),

        email: (
            dadosInstituicao.email ||
            dadosUsuario.email
        ).trim().toLowerCase(),

        telefone: dadosInstituicao.telefone.trim(),
        descricao: dadosInstituicao.descricao || null,
        logo: dadosInstituicao.logo || null,
        foto_da_unidade: dadosInstituicao.foto_da_unidade || null,
        site: dadosInstituicao.site || null,

        codigo_ibge_estado: localidadeResolvida.codigo_ibge_estado,
        codigo_ibge_cidade: localidadeResolvida.codigo_ibge_cidade,

        ids_segmentos: idsSegmentos
    }

    // Primeira etapa: cria a conta pendente na API de Autenticação
    const idUsuario = await cadastrarAdministradorPendente(
        dadosUsuario,
        definicaoSenha
    )

    let resultadoInstituicao

    // Segunda etapa: cria a instituição e o vínculo principal na transação local
    try {
        resultadoInstituicao = await instituicaoDAO.cadastrarInstituicaoDoAdministrador({
            idUsuario,
            dados: dadosParaDAO,
            localidade: localidadeResolvida.localidade
        })
    } catch (error) {
        // A transação institucional falhou; tenta cancelar a conta pendente na Autenticação
        try {
            await cancelarAdministradorPendente(idUsuario)
        } catch (erroCancelamento) {
            const erroPendente = criarErro(
                'CADASTRO_INSTITUICAO_PENDENTE',
                'A instituicao nao foi criada e nao foi possivel cancelar a conta pendente na API de Autenticacao.'
            )

            erroPendente.id_usuario = idUsuario
            erroPendente.codigo_falha_original = error.code || 'ERRO_BANCO'
            erroPendente.codigo_falha_cancelamento = erroCancelamento.code || 'ERRO_CANCELAMENTO'

            throw erroPendente
        }

        throw error
    }

    // Terceira etapa: ativa a conta somente após o commit institucional
    try {
        await ativarAdministrador(idUsuario)
    } catch (error) {
        const erroAtivacao = criarErro(
            'ADMINISTRADOR_AGUARDANDO_ATIVACAO',
            'A instituicao foi criada, mas a conta do administrador ainda aguarda ativacao.'
        )

        erroAtivacao.id_usuario = idUsuario
        erroAtivacao.id_instituicao = Number(resultadoInstituicao.id_instituicao)
        erroAtivacao.id_endereco = Number(resultadoInstituicao.id_endereco)
        erroAtivacao.codigo_falha_ativacao = error.code || 'ERRO_ATIVACAO'

        throw erroAtivacao
    }

    // Organiza os dados do administrador
    const administrador = {
        id_usuario: idUsuario,
        nome_completo: (dadosUsuario.nome_completo || dadosUsuario.nome).trim(),
        email: dadosUsuario.email.trim().toLowerCase(),
        cargo: resultadoInstituicao.cargo_administrativo,
        cargo_informado: dadosUsuario.cargo.trim(),
        id_cargo: Number(resultadoInstituicao.id_cargo_administrativo),
        administrador_principal: true,
        administrador_ativado: true
    }

    // Organiza os dados da instituição
    const instituicao = {
        id_instituicao: Number(resultadoInstituicao.id_instituicao),
        id_endereco: Number(resultadoInstituicao.id_endereco),
        nome_instituicao: dadosParaDAO.nome,
        segmentos_educacionais: nomesSegmentos,
        telefone: dadosParaDAO.telefone,
        estado: localidadeResolvida.localidade.estado.nome,
        cidade: localidadeResolvida.localidade.municipio.nome
    }

    return {
        administrador,
        instituicao,
        status_cadastro: 'concluido'
    }
}

// Função responsável por manter compatibilidade com o fluxo de cadastro institucional autenticado anterior
const cadastrar = async (idUsuario, dados) => {
    const erro = validarDados(dados)

    if (erro) {
        throw criarErro('DADOS_INVALIDOS', erro)
    }

    if (!await instituicaoDAO.verificarSegmentos(dados.ids_segmentos || [])) {
        throw criarErro('DADOS_INVALIDOS', 'ids_segmentos')
    }

    const localidade = await ibgeService.obterLocalidade(
        dados.codigo_ibge_estado,
        dados.codigo_ibge_cidade
    )

    if (!localidade) {
        throw criarErro(
            'LOCALIDADE_INVALIDA',
            'O municipio nao pertence ao estado informado.'
        )
    }

    return instituicaoDAO.cadastrarInstituicaoDoAdministrador({
        idUsuario,
        dados,
        localidade
    })
}

// ---| Export das Funções |---
module.exports = {
    montarUrlAutenticacao,
    requisitarAutenticacao,
    validarDados,
    validarSenha,
    validarDadosCadastroInstitucional,
    resolverIdsSegmentos,
    resolverLocalidade,
    cadastrar,
    cadastrarContaInstitucional
}