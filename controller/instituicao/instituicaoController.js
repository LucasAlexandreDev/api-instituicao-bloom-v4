/*****************************************************************************
 * Objective  : Arquivo responsável por controlar o cadastro integrado (conta administrativa + instituição), consulta de status, consulta cadastral e atualização institucional no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.2
*****************************************************************************/

// ---| Import dos DAOs, Services e Módulos Auxiliares |---
const instituicaoDAO                                                       = require('../../model/DAO/instituicao/instituicaoDAO')
const contextoDAO                                                          = require('../../model/DAO/contexto/contextoDAO')
const cadastroInstituicaoService                                           = require('../../service/instituicao/cadastroInstituicaoService')
const ibgeService                                                          = require('../../service/ibge/ibgeService')
const { enviarResposta, enviarErroInterno }                                = require('../../config/configMessages')
const { textoValido, emailValido, urlValida, listaIdsValida, inteiroPositivo } = require('../../utils/validacao')

// ---| Funções Auxiliares de Tradução e Validação |---

// Função auxiliar responsável por traduzir os códigos/campos de erro de validação do serviço em mensagens amigáveis ao cliente
const obterMensagemValidacaoCadastro = (campo) => {
    const mensagens = {
        dados_invalidos      : 'Os dados enviados para o cadastro institucional sao invalidos.',
        dados_usuario        : 'Informe os dados do responsavel pela instituicao.',
        dados_instituicao    : 'Informe os dados da instituicao.',
        definicao_senha      : 'Informe a senha e sua confirmacao.',
        nome_completo        : 'Informe o nome completo do responsavel.',
        email                : 'Informe um endereco de e-mail valido.',
        cargo                : 'Informe um cargo administrativo valido.',
        nome_instituicao     : 'Informe o nome da instituicao.',
        telefone             : 'Informe um telefone valido para a instituicao.',
        email_instituicao    : 'O e-mail da instituicao e invalido.',
        estado               : 'Selecione um estado valido.',
        cidade               : 'Selecione um municipio pertencente ao estado informado.',
        segmento_educacional : 'Selecione pelo menos um segmento educacional valido.',
        senha                : 'A senha deve conter no minimo 8 caracteres, uma letra, um numero, uma letra maiuscula e um simbolo especial.',
        confirmar_senha      : 'A confirmacao da senha nao corresponde a senha informada.',
        codigo_ibge_estado   : 'Informe um codigo IBGE de estado valido.',
        codigo_ibge_cidade   : 'Informe um codigo IBGE de municipio valido.'
    }

    return mensagens[campo] || campo || 'Verifique os dados enviados.'
}

// ---| Funções de Controle de Cadastro Institucional Integrado |---

// Função responsável por receber o formulário público e orquestrar a criação da conta administrativa e da instituição entre as APIs
const cadastrarContaInstitucional = async (request, response) => {
    try {
        const dados     = request.body || {}
        const resultado = await cadastroInstituicaoService.cadastrarContaInstitucional(dados)

        return enviarResposta(
            response,
            'CADASTRO_REALIZADO',
            {
                administrador   : resultado.administrador,
                instituicao     : resultado.instituicao,
                status_cadastro : resultado.status_cadastro
            },
            'Conta administrativa e instituicao cadastradas com sucesso.'
        )
    } catch (error) {
        if (error.code === 'DADOS_INVALIDOS') {
            return enviarResposta(
                response,
                'DADOS_INVALIDOS',
                {},
                obterMensagemValidacaoCadastro(error.message)
            )
        }

        if (error.code === 'LOCALIDADE_INVALIDA') {
            return enviarResposta(
                response,
                'DADOS_INVALIDOS',
                {},
                'O municipio informado nao pertence ao estado selecionado.'
            )
        }

        if (error.code === 'SERVICO_IBGE_INDISPONIVEL')         return enviarResposta(response, 'SERVICO_IBGE_INDISPONIVEL')
        if (error.code === 'SERVICO_AUTENTICACAO_INDISPONIVEL') return enviarResposta(response, 'SERVICO_AUTENTICACAO_INDISPONIVEL')
        if (error.code === 'CONFIGURACAO_AUSENTE')              return enviarResposta(response, 'CONFIGURACAO_AUSENTE')

        if (error.code === 'EMAIL_DUPLICADO') {
            return enviarResposta(
                response,
                'CONFLITO',
                {},
                'Ja existe uma conta cadastrada com esse endereco de e-mail.'
            )
        }

        if (error.code === 'ADMINISTRADOR_JA_VINCULADO' || error.code === 'CADASTRO_JA_REALIZADO') {
            return enviarResposta(response, 'CADASTRO_JA_REALIZADO')
        }

        if (error.code === 'CADASTRO_INSTITUICAO_PENDENTE') {
            return enviarResposta(
                response,
                'CADASTRO_PENDENTE',
                {
                    id_usuario              : error.id_usuario || null,
                    status_cadastro         : 'pendente',
                    necessita_reconciliacao : true
                },
                'A conta foi criada, mas a instituicao nao foi cadastrada. O cadastro precisa ser reconciliado antes de uma nova tentativa.'
            )
        }

        if (error.code === 'ADMINISTRADOR_AGUARDANDO_ATIVACAO') {
            return enviarResposta(
                response,
                'CADASTRO_PENDENTE',
                {
                    id_usuario              : error.id_usuario     || null,
                    id_instituicao          : error.id_instituicao || null,
                    status_cadastro         : 'aguardando_ativacao',
                    necessita_reconciliacao : true
                },
                'A instituicao foi cadastrada, mas a conta do administrador ainda aguarda ativacao. Nao repita o cadastro.'
            )
        }

        if (error.code === 'CATALOGO_AUSENTE') {
            return enviarResposta(
                response,
                'CONFIGURACAO_AUSENTE',
                {},
                'Um catalogo obrigatorio do banco de dados nao esta configurado.'
            )
        }

        return enviarErroInterno(response, error, 'cadastrar_conta_institucional')
    }
}

// ---| Funções de Fluxo Autenticado de Cadastro Institucional |---

// Função responsável por verificar e informar se o administrador autenticado já concluiu o vínculo institucional
const obterStatusCadastro = async (request, response) => {
    try {
        const vinculo = await contextoDAO.buscarVinculoAdministrador(request.usuarioAutenticado.id_usuario)

        if (vinculo) {
            const [detalhe, segmentos] = await Promise.all([
                instituicaoDAO.buscarDetalhePorId(Number(vinculo.id_instituicao)),
                instituicaoDAO.buscarSegmentosPorInstituicao(Number(vinculo.id_instituicao))
            ])

            if (detalhe) {
                response.locals.instituicaoResposta = {
                    ...detalhe,
                    segmentos
                }

                response.locals.usuarioResposta = {
                    ...(response.locals.usuarioResposta || {}),
                    id_cargo                : Number(vinculo.id_cargo),
                    cargo                   : vinculo.cargo,
                    administrador_principal : Boolean(Number(vinculo.administrador_principal))
                }

                response.locals.permissoesResposta = {
                    podeGerenciarRecursos      : true,
                    podeCadastrarFuncionario : true
                }
            }
        }

        return enviarResposta(response, 'SUCESSO', {
            cadastro_concluido : Boolean(vinculo),
            id_instituicao     : vinculo ? Number(vinculo.id_instituicao) : null
        })
    } catch (error) {
        return enviarErroInterno(response, error, 'obter_status_cadastro_instituicao')
    }
}

// Função responsável por cadastrar uma instituição associando-a a um administrador já autenticado
const cadastrarInstituicao = async (request, response) => {
    try {
        const resultado   = await cadastroInstituicaoService.cadastrar(request.usuarioAutenticado.id_usuario, request.body || {})
        const instituicao = await instituicaoDAO.buscarDetalhePorId(resultado.id_instituicao)
        const segmentos   = await instituicaoDAO.buscarSegmentosPorInstituicao(resultado.id_instituicao)

        return enviarResposta(response, 'CADASTRO_REALIZADO', {
            ...instituicao,
            segmentos
        })
    } catch (error) {
        if (error.code === 'ADMINISTRADOR_JA_VINCULADO') {
            return enviarResposta(response, 'CADASTRO_JA_REALIZADO')
        }

        if (error.code === 'ER_DUP_ENTRY' || error.errno === 1062) {
            if (String(error.message || '').includes('uq_administrador_instituicao_usuario')) {
                return enviarResposta(response, 'CADASTRO_JA_REALIZADO')
            }
        }

        if (error.code === 'DADOS_INVALIDOS')            return enviarResposta(response, 'DADOS_INVALIDOS', {}, error.message)
        if (error.code === 'LOCALIDADE_INVALIDA')        return enviarResposta(response, 'DADOS_INVALIDOS', {}, error.message)
        if (error.code === 'SERVICO_IBGE_INDISPONIVEL')  return enviarResposta(response, 'SERVICO_IBGE_INDISPONIVEL')

        return enviarErroInterno(response, error, 'cadastrar_instituicao')
    }
}

// ---| Funções de Consulta e Atualização Cadastral da Instituição |---

// Função responsável por retornar os dados cadastrais completos e segmentos da instituição autorizada
const obterInstituicao = async (request, response) => {
    try {
        const instituicao = await instituicaoDAO.buscarDetalhePorId(request.idInstituicao)
        if (!instituicao) return enviarResposta(response, 'INSTITUICAO_NAO_ENCONTRADA')

        const segmentos = await instituicaoDAO.buscarSegmentosPorInstituicao(request.idInstituicao)

        return enviarResposta(response, 'SUCESSO', {
            ...instituicao,
            segmentos
        })
    } catch (error) {
        return enviarErroInterno(response, error, 'obter_instituicao')
    }
}

// Função responsável por validar e atualizar os dados cadastrais, endereço IBGE e segmentos da instituição
const atualizarInstituicao = async (request, response) => {
    const dados = request.body || {}

    const camposTexto = {
        nome      : 150,
        telefone  : 15,
        descricao : 65535
    }

    for (const [campo, limite] of Object.entries(camposTexto)) {
        if (dados[campo] !== undefined && !textoValido(dados[campo], limite, campo === 'nome')) {
            return enviarResposta(response, 'DADOS_INVALIDOS', {}, campo)
        }
    }

    if (dados.email !== undefined && !emailValido(dados.email)) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'email')
    }

    for (const campo of ['logo', 'foto_da_unidade', 'site']) {
        if (dados[campo] !== undefined && !urlValida(dados[campo])) {
            return enviarResposta(response, 'DADOS_INVALIDOS', {}, campo)
        }
    }

    if ((dados.codigo_ibge_estado === undefined) !== (dados.codigo_ibge_cidade === undefined)) {
        return enviarResposta(
            response,
            'DADOS_INVALIDOS',
            {},
            'codigo_ibge_estado e codigo_ibge_cidade devem ser enviados juntos'
        )
    }

    if (
        dados.codigo_ibge_estado !== undefined &&
        (!inteiroPositivo(dados.codigo_ibge_estado) || !inteiroPositivo(dados.codigo_ibge_cidade))
    ) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'codigo_ibge_estado/codigo_ibge_cidade')
    }

    if (dados.ids_segmentos !== undefined && !listaIdsValida(dados.ids_segmentos)) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'ids_segmentos')
    }

    try {
        if (dados.ids_segmentos !== undefined && !await instituicaoDAO.verificarSegmentos(dados.ids_segmentos)) {
            return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'ids_segmentos')
        }

        let localidade = null

        if (dados.codigo_ibge_estado !== undefined) {
            localidade = await ibgeService.obterLocalidade(
                dados.codigo_ibge_estado,
                dados.codigo_ibge_cidade
            )

            if (!localidade) {
                return enviarResposta(
                    response,
                    'DADOS_INVALIDOS',
                    {},
                    'O municipio nao pertence ao estado informado'
                )
            }
        }

        const atualizada = await instituicaoDAO.atualizarInstituicao(request.idInstituicao, dados, localidade)
        if (!atualizada) return enviarResposta(response, 'INSTITUICAO_NAO_ENCONTRADA')

        const segmentos = await instituicaoDAO.buscarSegmentosPorInstituicao(request.idInstituicao)

        return enviarResposta(response, 'SUCESSO', {
            ...atualizada,
            segmentos
        })
    } catch (error) {
        if (error.code === 'SERVICO_IBGE_INDISPONIVEL') {
            return enviarResposta(response, 'SERVICO_IBGE_INDISPONIVEL')
        }

        return enviarErroInterno(response, error, 'atualizar_instituicao')
    }
}

// ---| Export das Funções |---
module.exports = {
    cadastrarContaInstitucional,
    obterStatusCadastro,
    cadastrarInstituicao,
    obterInstituicao,
    atualizarInstituicao
}