/*****************************************************************************
 * Objective  : Arquivo responsável por controlar a pesquisa externa via Geoapify e o gerenciamento cadastral (CRUD) das redes de apoio da instituição no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.1
*****************************************************************************/

// ---| Import dos DAOs, Services e Módulos Auxiliares |---
const { normalizarArquivo, consultarFoto, consultarArquivoOsm } = require('../../service/geoapify/commonsService')
const redeApoioDAO                                                        = require('../../model/DAO/recurso/redeApoioDAO')
const geoapifyService                                                     = require('../../service/geoapify/geoapifyService')
const { enviarResposta, enviarErroInterno }                               = require('../../config/configMessages')
const { textoValido, emailValido, inteiroPositivo, numeroFinito, urlValida } = require('../../utils/validacao')
const { normalizarPaginacao }                                               = require('../../utils/paginacao')

// ---| Constantes de Configuração |---
const CATEGORIAS_POR_CODIGO = Object.freeze({
    saude_mental       : 'Saúde mental',
    saude              : 'Saúde',
    assistencia_social : 'Assistência social',
    protecao           : 'Proteção'
})

// ---| Funções Auxiliares de Normalização e Validação |---

// Função auxiliar responsável por remover acentos e padronizar strings em minúsculas
const normalizarTexto = (valor) => String(valor || '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .trim()

// Função auxiliar responsável por validar o formato de CEP brasileiro (00000-000 ou 00000000)
const cepValido = (valor) => (
    typeof valor === 'string' &&
    /^\d{5}-?\d{3}$/.test(valor.trim())
)

// Função auxiliar responsável por verificar se um valor foi efetivamente informado (não undefined, null ou string vazia)
const valorPresente = (valor) => (
    valor !== undefined &&
    valor !== null &&
    valor !== ''
)

// Função auxiliar responsável por converter nomes de categorias em códigos normalizados com underscore
const normalizarCategoriaCodigo = (categoria) => (
    normalizarTexto(categoria).replace(/\s+/g, '_')
)

// Função responsável por validar os campos obrigatórios, opcionais, coordenadas e metadados OSM de uma rede de apoio
const validar = (dados, parcial = false) => {
    const validaCampo = (campo, condicao) => (
        parcial && dados[campo] === undefined ? true : condicao
    )

    const externo = ['node','way','relation'].includes(dados.osm_tipo) && inteiroPositivo(dados.osm_id)
    if (dados.foto_commons !== undefined) return 'foto_commons e definida pela API'
    if (dados.foto_commons_arquivo !== undefined && dados.foto_commons_arquivo !== null && (!externo || !normalizarArquivo(dados.foto_commons_arquivo))) return 'foto_commons_arquivo'
    for (const campo of ['id_midia_thumb','id_midia_banner']) { if (dados[campo] !== undefined && dados[campo] !== null && !inteiroPositivo(dados[campo])) return campo }
    if (!validaCampo('nome',      textoValido(dados.nome, 150, true)))       return 'nome'
    if (!validaCampo('categoria', textoValido(dados.categoria, 60, true)))   return 'categoria'
    if (!validaCampo('descricao', textoValido(dados.descricao, 65535, !externo))) return 'descricao'
    if (!validaCampo('telefone',  textoValido(dados.telefone, 20, !externo)))    return 'telefone'
    if (!validaCampo('endereco',  textoValido(dados.endereco, 256, true)))   return 'endereco'
    if (!validaCampo('cep',       (externo && !valorPresente(dados.cep)) || cepValido(dados.cep)))                     return 'cep'

    if (
        dados.email !== undefined &&
        dados.email !== null &&
        dados.email !== '' &&
        !emailValido(dados.email)
    ) {
        return 'email'
    }

    if (
        dados.url_site_ou_rede_social !== undefined &&
        !urlValida(dados.url_site_ou_rede_social)
    ) {
        return 'url_site_ou_rede_social'
    }

    const latitudeInformada  = dados.latitude  !== undefined
    const longitudeInformada = dados.longitude !== undefined

    if (latitudeInformada !== longitudeInformada) {
        return 'latitude e longitude devem ser enviadas juntas'
    }

    const latitudeEnviada  = valorPresente(dados.latitude)
    const longitudeEnviada = valorPresente(dados.longitude)

    if (latitudeEnviada !== longitudeEnviada) {
        return 'latitude e longitude devem ser preenchidas juntas'
    }

    if (
        latitudeEnviada &&
        (
            !numeroFinito(dados.latitude) ||
            Number(dados.latitude) < -90 ||
            Number(dados.latitude) > 90
        )
    ) {
        return 'latitude'
    }

    if (
        longitudeEnviada &&
        (
            !numeroFinito(dados.longitude) ||
            Number(dados.longitude) < -180 ||
            Number(dados.longitude) > 180
        )
    ) {
        return 'longitude'
    }

    const osmTipoEnviado = valorPresente(dados.osm_tipo)
    const osmIdEnviado   = valorPresente(dados.osm_id)

    if (osmTipoEnviado !== osmIdEnviado) {
        return 'osm_tipo e osm_id devem ser enviados juntos'
    }

    if (osmTipoEnviado && !['node', 'way', 'relation'].includes(dados.osm_tipo)) {
        return 'osm_tipo'
    }

    if (osmIdEnviado && !inteiroPositivo(dados.osm_id)) {
        return 'osm_id'
    }

    if (dados.fonte_dados !== undefined) {
        return 'fonte_dados e definido automaticamente pela API'
    }

    if (dados.id_categoria_rede_apoio !== undefined) {
        return 'Envie categoria com o nome, nao o identificador'
    }

    if (dados.place_id_maps !== undefined) {
        return 'place_id_maps foi removido da API'
    }

    return null
}

// Função auxiliar responsável por buscar o registro da categoria no banco a partir do nome informado
const obterCategoriaDoBanco = async (categoriaInformada) => {
    const categoria = await redeApoioDAO.buscarCategoriaPorNome(categoriaInformada)

    return categoria || null
}

// Função auxiliar responsável por mapear as categorias cadastradas no banco pelos seus respectivos códigos internos
const mapearCategoriaBancoPorCodigo = (categoriasBanco) => {
    const categoriasPorNome = new Map(
        categoriasBanco.map((item) => [
            normalizarTexto(item.nome),
            item.nome
        ])
    )

    const resultado = {}

    for (const [codigo, nomePadrao] of Object.entries(CATEGORIAS_POR_CODIGO)) {
        resultado[codigo] = categoriasPorNome.get(normalizarTexto(nomePadrao)) || null
    }

    return resultado
}

// Função responsável por identificar quais campos obrigatórios de cadastro ainda não foram preenchidos em uma rede externa
const camposObrigatoriosPendentes = (rede) => {
    const externo = ['node','way','relation'].includes(rede.osm_tipo) && inteiroPositivo(rede.osm_id)
    const campos = externo ? ['nome','categoria','endereco'] : [
        'nome',
        'categoria',
        'descricao',
        'telefone',
        'endereco',
        'cep'
    ]

    return campos.filter((campo) => (
        !valorPresente(rede[campo]) ||
        String(rede[campo]).trim() === ''
    ))
}

// ---| Funções de Pesquisa Externa via Geoapify |---

// Função responsável por consultar redes de apoio próximas via Geoapify e indicar pendências para cadastro institucional
const pesquisarProximas = async (request, response) => {
    const dados = request.body || {}

    if (
        !numeroFinito(dados.latitude) ||
        Number(dados.latitude) < -90 ||
        Number(dados.latitude) > 90
    ) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'latitude')
    }

    if (
        !numeroFinito(dados.longitude) ||
        Number(dados.longitude) < -180 ||
        Number(dados.longitude) > 180
    ) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'longitude')
    }

    const categoria = dados.categoria === undefined
        ? 'todas'
        : String(dados.categoria)

    const categoriaNormalizada = normalizarCategoriaCodigo(categoria)

    if (!geoapifyService.CATEGORIAS_VALIDAS.includes(categoriaNormalizada)) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'categoria')
    }

    try {
        const resultado = await geoapifyService.pesquisarProximas({
            latitude  : Number(dados.latitude),
            longitude : Number(dados.longitude),
            categoria : categoriaNormalizada
        })

        const categoriasBanco     = await redeApoioDAO.listarCategorias()
        const categoriasPorCodigo = mapearCategoriaBancoPorCodigo(categoriasBanco)

        for (const [codigo, nome] of Object.entries(categoriasPorCodigo)) {
            if (!nome && resultado.redes.some((rede) => rede.categoria === codigo)) {
                return enviarResposta(
                    response,
                    'CONFIGURACAO_AUSENTE',
                    {},
                    'Cadastre as quatro categorias de redes de apoio no banco de dados.'
                )
            }
        }

        resultado.redes = resultado.redes.map((rede) => {
            const registro = {
                ...rede,
                categoria               : categoriasPorCodigo[rede.categoria] || null,
                descricao               : rede.descricao                      || null,
                telefone                : rede.telefone                       || null,
                email                   : rede.email                          || null,
                url_site_ou_rede_social : rede.url_site_ou_rede_social        || null,
                endereco                : rede.endereco                       || null,
                cep                     : rede.cep                            || null
            }

            const pendencias = camposObrigatoriosPendentes(registro)

            return {
                ...registro,
                campos_obrigatorios_pendentes : pendencias,
                pronto_para_cadastro          : pendencias.length === 0
            }
        })

        return enviarResposta(response, 'SUCESSO', resultado)
    } catch (error) {
        console.error('[Bloom][RedeApoio][ERRO_GEOAPIFY]', {
            codigo     : error.code,
            mensagem   : error.message,
            statusCode : error.statusCode,
            stack      : error.stack
        })

        if (error.code === 'CONFIGURACAO_MAPAS_INVALIDA') {
            return enviarResposta(response, 'CONFIGURACAO_AUSENTE', {}, error.message)
        }

        if (error.code === 'SERVICO_MAPAS_INDISPONIVEL') {
            return enviarResposta(response, 'SERVICO_MAPAS_INDISPONIVEL')
        }

        if (error.code === 'LOCALIZACAO_INVALIDA' || error.code === 'CATEGORIA_INVALIDA') {
            return enviarResposta(response, 'DADOS_INVALIDOS', {}, error.message)
        }

        return enviarErroInterno(response, error, 'pesquisar_redes_apoio_geoapify')
    }
}

// ---| Funções de Controle CRUD das Redes de Apoio |---

// Função responsável por listar as redes de apoio cadastradas pela instituição com filtro opcional por categoria e paginação
const listar = async (request, response) => {
    const paginacao = normalizarPaginacao(request.query)

    if (paginacao.erro) {
        return enviarResposta(response, 'PAGINACAO_INVALIDA', {}, paginacao.erro)
    }

    const categoriaInformada = request.query.categoria === undefined
        ? 'todas'
        : String(request.query.categoria)

    const codigoCategoria = normalizarCategoriaCodigo(categoriaInformada)

    if (codigoCategoria !== 'todas' && !geoapifyService.CATEGORIAS_VALIDAS.includes(codigoCategoria)) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'categoria')
    }

    try {
        let nomeCategoria = null

        if (codigoCategoria !== 'todas') {
            const categoria = await obterCategoriaDoBanco(
                CATEGORIAS_POR_CODIGO[codigoCategoria] || categoriaInformada
            )

            if (!categoria) {
                return enviarResposta(
                    response,
                    'CONFIGURACAO_AUSENTE',
                    {},
                    'Categoria de rede de apoio nao encontrada no banco.'
                )
            }

            nomeCategoria = categoria.nome
        }

        const resultado = await redeApoioDAO.listar(
            request.idInstituicao,
            paginacao,
            nomeCategoria
        )

        return enviarResposta(response, 'SUCESSO', {
            redes_apoio : resultado.registros,
            categoria   : nomeCategoria || 'todas',
            paginacao   : resultado.paginacao
        })
    } catch (error) {
        return enviarErroInterno(response, error, 'listar_redes_apoio')
    }
}

// Função responsável por consultar uma rede de apoio específica vinculada à instituição pelo seu ID
const obter = async (request, response) => {
    const id = Number(request.params.id)

    if (!inteiroPositivo(id)) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id')
    }

    try {
        const rede = await redeApoioDAO.obter(id, request.idInstituicao)

        if (!rede) {
            return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')
        }

        return enviarResposta(response, 'SUCESSO', {
            rede_apoio: rede
        })
    } catch (error) {
        return enviarErroInterno(response, error, 'obter_rede_apoio')
    }
}

// Função responsável por validar os dados e cadastrar uma nova rede de apoio na instituição
const criar = async (request, response) => {
    const dados = request.body || {}
    const erro  = validar(dados)

    if (erro) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, erro)
    }

    try {
        const categoria = await obterCategoriaDoBanco(dados.categoria)

        if (!categoria) {
            return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'categoria')
        }

        if (dados.osm_tipo && dados.osm_id) {
            const arquivo = dados.foto_commons_arquivo || await consultarArquivoOsm(dados.osm_tipo,dados.osm_id)
            if (arquivo) dados.foto_commons = await consultarFoto(arquivo)
        }
        const id   = await redeApoioDAO.criar(dados, request.idInstituicao, categoria.id)
        const rede = await redeApoioDAO.obter(id, request.idInstituicao)

        return enviarResposta(response, 'RECURSO_CRIADO', {
            id_rede_de_apoio : id,
            rede_apoio       : rede
        })
    } catch (error) {
        if(error.code==='DADOS_INVALIDOS')return enviarResposta(response,'DADOS_INVALIDOS',{},error.message);
        return enviarErroInterno(response, error, 'criar_rede_apoio')
    }
}

// Função responsável por validar os dados parciais e atualizar uma rede de apoio existente
const atualizar = async (request, response) => {
    const id    = Number(request.params.id)
    const dados = request.body || {}

    if (!inteiroPositivo(id)) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id')
    }

    const erro = validar(dados, true)

    if (erro) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, erro)
    }

    try {
        let idCategoria = undefined

        if (dados.categoria !== undefined) {
            const categoria = await obterCategoriaDoBanco(dados.categoria)

            if (!categoria) {
                return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'categoria')
            }

            idCategoria = categoria.id
        }

        if (Object.hasOwn(dados,'foto_commons_arquivo')) {
            dados.foto_commons = dados.foto_commons_arquivo ? await consultarFoto(dados.foto_commons_arquivo) : null
        }
        const atualizada = await redeApoioDAO.atualizar(
            id,
            dados,
            request.idInstituicao,
            idCategoria
        )

        if (!atualizada) {
            return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')
        }

        const rede = await redeApoioDAO.obter(id, request.idInstituicao)

        return enviarResposta(response, 'SUCESSO', {
            rede_apoio: rede
        })
    } catch (error) {
        if(error.code==='DADOS_INVALIDOS')return enviarResposta(response,'DADOS_INVALIDOS',{},error.message);
        return enviarErroInterno(response, error, 'atualizar_rede_apoio')
    }
}

// Função responsável por excluir uma rede de apoio cadastrada na instituição
const excluir = async (request, response) => {
    const id = Number(request.params.id)

    if (!inteiroPositivo(id)) {
        return enviarResposta(response, 'DADOS_INVALIDOS', {}, 'id')
    }

    try {
        const rede = await redeApoioDAO.obter(id, request.idInstituicao)

        if (!rede) {
            return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')
        }

        const excluida = await redeApoioDAO.excluir(id, request.idInstituicao)

        if (!excluida) {
            return enviarResposta(response, 'RECURSO_NAO_ENCONTRADO')
        }

        return enviarResposta(response, 'SUCESSO', {
            rede_apoio : rede,
            excluida   : true
        })
    } catch (error) {
        return enviarErroInterno(response, error, 'excluir_rede_apoio')
    }
}

// ---| Export das Funções |---
module.exports = {
    pesquisarProximas,
    listar,
    obter,
    criar,
    atualizar,
    excluir,
    validar,
    camposObrigatoriosPendentes
}