/*****************************************************************************
 * Objective  : Arquivo responsável por centralizar metadados, dicionário de mensagens, códigos HTTP e construtores padronizados de respostas da API de Instituição Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Metadados da API |---
const API_DESCRIPTION = 'API para gerenciar os recursos institucionais do Bloom'
const API_VERSION     = '4.0.0'
const API_DEVELOPMENT = 'Equipe Bloom - SENAI'

// ---| Dicionário de Códigos HTTP e Mensagens Padronizadas |---
const RESPOSTAS = {
    API_ATIVA                          : { status_code: 200, message: 'API de Instituicao Bloom ativa.' },
    SUCESSO                            : { status_code: 200, message: 'Requisicao realizada com sucesso.' },
    VINCULO_RECONCILIADO               : { status_code: 200, message: 'O vinculo do funcionario foi concluido ou ja estava registrado.' },

    CADASTRO_REALIZADO                 : { status_code: 201, message: 'Instituicao cadastrada e associada ao Administrador autenticado.' },
    RECURSO_CRIADO                     : { status_code: 201, message: 'Registro criado com sucesso.' },
    FUNCIONARIO_CADASTRADO             : { status_code: 201, message: 'Funcionario cadastrado na Autenticacao e associado a instituicao.' },

    CODIGO_INVALIDO                    : { status_code: 400, message: 'O codigo de acesso e invalido, expirou ou foi revogado.' },
    DADOS_INVALIDOS                    : { status_code: 400, message: 'Os dados enviados sao invalidos.' },
    JSON_INVALIDO                      : { status_code: 400, message: 'O corpo da requisicao contem JSON invalido.' },
    TOKEN_RECONCILIACAO_INVALIDO       : { status_code: 400, message: 'Token de reconciliacao invalido ou expirado.' },
    PAGINACAO_INVALIDA                 : { status_code: 400, message: 'Os parametros page e limit devem ser inteiros positivos; limit aceita no maximo 100.' },

    TOKEN_AUSENTE                      : { status_code: 401, message: 'Informe um token Bearer no cabecalho Authorization.' },
    TOKEN_INVALIDO                     : { status_code: 401, message: 'O token de acesso e invalido ou expirou.' },
    CHAVE_INTEGRACAO_AUSENTE           : { status_code: 401, message: 'A chamada interna nao enviou a chave de integracao obrigatoria.' },
    CHAVE_INTEGRACAO_INVALIDA          : { status_code: 401, message: 'A chave de integracao da API consumidora e invalida.' },

    INSTITUICAO_NAO_CADASTRADA         : { status_code: 403, message: 'Cadastre uma instituicao antes de acessar os recursos institucionais.' },
    INSTITUICAO_NAO_AUTORIZADA         : { status_code: 403, message: 'O usuario autenticado nao possui acesso a esta instituicao.' },
    FUNCIONARIO_SEM_VINCULO            : { status_code: 403, message: 'O funcionario nao possui vinculo com uma instituicao.' },
    PERFIL_NAO_AUTORIZADO              : { status_code: 403, message: 'Este perfil nao possui permissao para acessar os recursos institucionais.' },
    PERGUNTA_ANONIMA_NAO_PERMITIDA     : { status_code: 403, message: 'Esta publicacao nao permite perguntas anonimas.' },

    INSTITUICAO_NAO_ENCONTRADA         : { status_code: 404, message: 'A instituicao vinculada nao foi encontrada.' },
    RECURSO_NAO_ENCONTRADO             : { status_code: 404, message: 'O recurso solicitado nao foi encontrado nesta instituicao.' },
    ROTA_NAO_ENCONTRADA                : { status_code: 404, message: 'A rota solicitada nao foi encontrada.' },
    FUNCIONARIO_NAO_ENCONTRADO         : { status_code: 404, message: 'O funcionario nao pertence a instituicao atual.' },
    ALUNO_NAO_ENCONTRADO               : { status_code: 404, message: 'O estudante informado nao foi encontrado.' },
    VINCULO_NAO_ENCONTRADO             : { status_code: 404, message: 'O vinculo ativo do estudante nao foi encontrado.' },

    CADASTRO_JA_REALIZADO              : { status_code: 409, message: 'Este Administrador ja possui uma instituicao associada.' },
    CADASTRO_PENDENTE                  : { status_code: 409, message: 'A conta foi criada na Autenticacao, mas o vinculo institucional ainda nao foi concluido. Consulte o suporte antes de repetir o cadastro.' },
    INSTITUICAO_AMBIGUA                : { status_code: 409, message: 'O funcionario possui mais de uma instituicao. Informe X-Instituicao-Id com um vinculo valido.' },
    CHAT_ENCERRADO                     : { status_code: 409, message: 'A conversa desta denuncia foi encerrada.' },
    CONFLITO                           : { status_code: 409, message: 'A operacao conflita com um registro existente.' },
    EVENTO_PAGO_REQUER_PAGAMENTO       : { status_code: 409, message: 'Este evento exige pagamento confirmado antes da inscricao.' },
    VINCULO_JA_EXISTENTE               : { status_code: 409, message: 'O estudante ja possui vinculo ativo com esta instituicao.' },
    TURNO_NAO_CONFIGURADO              : { status_code: 409, message: 'A turma nao possui turno configurado.' },

    CORPO_MUITO_GRANDE                 : { status_code: 413, message: 'O corpo da requisicao excede o limite permitido.' },
    FORMATO_NAO_SUPORTADO              : { status_code: 415, message: 'Envie os dados utilizando o formato JSON.' },
    LIMITE_TENTATIVAS                  : { status_code: 429, message: 'Limite de requisicoes excedido. Aguarde antes de tentar novamente.' },

    ERRO_INTERNO                       : { status_code: 500, message: 'Nao foi possivel concluir a operacao devido a um erro interno.' },
    FUNCIONARIO_VINCULO_PENDENTE       : { status_code: 502, message: 'A conta foi criada na Autenticacao, mas o vinculo institucional ficou pendente. Utilize o token de reconciliacao para concluir a operacao sem repetir o cadastro.' },
    RESPOSTA_ESTUDANTE_INVALIDA        : { status_code: 502, message: 'A API de Estudante retornou um formato de resposta inesperado.' },

    PERFIL_AUTENTICACAO_INDISPONIVEL   : { status_code: 503, message: 'A API de Autenticacao retornou uma sessao incompleta.' },
    SERVICO_AUTENTICACAO_INDISPONIVEL  : { status_code: 503, message: 'A API de Autenticacao Bloom esta indisponivel.' },
    CONFIGURACAO_AUSENTE               : { status_code: 503, message: 'A API nao possui uma configuracao obrigatoria.' },
    DEPENDENCIAS_INDISPONIVEIS         : { status_code: 503, message: 'Uma ou mais dependencias obrigatorias nao estao prontas.' },
    SERVICO_MAPAS_INDISPONIVEL         : { status_code: 503, message: 'O servico de pesquisa de mapas esta indisponivel no momento. Tente novamente mais tarde.' },
    SERVICO_IBGE_INDISPONIVEL          : { status_code: 503, message: 'O servico de localidades do IBGE esta indisponivel.' },
    SERVICO_ARMAZENAMENTO_INDISPONIVEL : { status_code: 503, message: 'O armazenamento de midias institucionais esta indisponivel ou nao foi configurado.' },
    SERVICO_ESTUDANTE_INDISPONIVEL     : { status_code: 503, message: 'A API de Estudante Bloom esta indisponivel para calcular os indicadores coletivos.' },
    SERVICO_EXTERNO_INDISPONIVEL       : { status_code: 503, message: 'O servico externo de pagamentos esta indisponivel no momento.' },
    TOKEN_INTEGRACAO_ESTUDANTE_INVALIDO: { status_code: 503, message: 'A credencial de integracao com a API de Estudante nao foi aceita.' }
}

// ---| Listas de Mapeamento de Erros de Banco e Negócio |---
const CODIGOS_ERRO_NEGOCIO = [
    'SERVICO_ESTUDANTE_INDISPONIVEL',
    'TOKEN_INTEGRACAO_ESTUDANTE_INVALIDO',
    'RESPOSTA_ESTUDANTE_INVALIDA',
    'PERGUNTA_ANONIMA_NAO_PERMITIDA',
    'ALUNO_NAO_ENCONTRADO',
    'VINCULO_NAO_ENCONTRADO',
    'VINCULO_JA_EXISTENTE',
    'TURNO_NAO_CONFIGURADO',
    'CODIGO_INVALIDO',
    'CHAT_ENCERRADO',
    'CONFIGURACAO_AUSENTE'
]

const CODIGOS_ERRO_VALIDACAO_BANCO = [
    'ER_NO_REFERENCED_ROW_2',
    'ER_NO_REFERENCED_ROW',
    'ER_BAD_NULL_ERROR',
    'ER_DATA_TOO_LONG',
    'ER_TRUNCATED_WRONG_VALUE'
]

// ---| Funções de Construção e Envio de Respostas HTTP |---

// Função responsável por montar o envelope padrão de resposta da API
const criarResposta = (chave, dados = {}, mensagemPersonalizada = undefined) => {
    const configuracao = RESPOSTAS[chave] || RESPOSTAS.ERRO_INTERNO

    return {
        api_description      : API_DESCRIPTION,
        development          : API_DEVELOPMENT,
        version              : API_VERSION,
        status               : configuracao.status_code >= 200 && configuracao.status_code < 400,
        status_code          : configuracao.status_code,
        data_hora_requisicao : new Date().toISOString(),
        message              : mensagemPersonalizada || configuracao.message,
        response             : dados === undefined || dados === null ? {} : dados
    }
}

// Função responsável por anexar o contexto autenticado (usuário, instituição e permissões) nas respostas bem-sucedidas das rotas privadas
const incluirContextoInstitucional = (response, dados, statusCode) => {
    if (statusCode >= 400) return dados

    const locais      = response.locals || {}
    const usuario     = locais.usuarioResposta
    const instituicao = locais.instituicaoResposta
    const permissoes  = locais.permissoesResposta

    if (!usuario && !instituicao && !permissoes) return dados

    const resposta = dados && typeof dados === 'object' && !Array.isArray(dados)
        ? { ...dados }
        : { resultado: dados }

    if (usuario)     resposta.usuario     = usuario
    if (instituicao) resposta.instituicao = instituicao
    if (permissoes)  resposta.permissoes  = permissoes

    return resposta
}

// Função responsável por enriquecer o payload com o contexto institucional e enviar a resposta HTTP formatada
const enviarResposta = (response, chave, dados = {}, mensagemPersonalizada = undefined) => {
    const configuracao     = RESPOSTAS[chave] || RESPOSTAS.ERRO_INTERNO
    const dadosComContexto = incluirContextoInstitucional(response, dados, configuracao.status_code)
    const resultado        = criarResposta(chave, dadosComContexto, mensagemPersonalizada)

    return response.status(resultado.status_code).json(resultado)
}

// Função responsável por classificar exceções de banco ou domínio e retornar a resposta HTTP apropriada
const enviarErroInterno = (response, error, contexto = 'operacao') => {
    const codigo = error && error.code

    if (codigo === 'ER_DUP_ENTRY' || (error && error.errno === 1062)) {
        return enviarResposta(response, 'CONFLITO')
    }

    if (['ER_ROW_IS_REFERENCED_2', 'ER_ROW_IS_REFERENCED'].includes(codigo)) {
        return enviarResposta(response, 'CONFLITO')
    }

    if (codigo === 'DADOS_INVALIDOS') {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, error.message)
    }

    if (codigo === 'CATALOGO_AUSENTE') {
        return enviarResposta(response, 'CONFIGURACAO_AUSENTE')
    }

    if (CODIGOS_ERRO_NEGOCIO.includes(codigo)) {
        return enviarResposta(response, codigo, {}, error.message)
    }

    if (CODIGOS_ERRO_VALIDACAO_BANCO.includes(codigo)) {
        return enviarResposta(response, 'DADOS_INVALIDOS')
    }

    console.error(`[Bloom][API-Instituicao][${contexto}]`, codigo || 'ERRO_NAO_CLASSIFICADO')
    return enviarResposta(response, 'ERRO_INTERNO')
}

// ---| Export das Constantes e Funções |---
module.exports = {
    API_DESCRIPTION,
    API_VERSION,
    API_DEVELOPMENT,
    RESPOSTAS,
    criarResposta,
    incluirContextoInstitucional,
    enviarResposta,
    enviarErroInterno
}