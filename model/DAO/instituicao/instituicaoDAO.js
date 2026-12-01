/*****************************************************************************
 * Objective  : Arquivo DAO responsável por consultar, cadastrar e atualizar os dados cadastrais, localidades (IBGE), segmentos educacionais e vínculos administrativos das instituições no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.1
*****************************************************************************/

// ---| Import da Conexão com o Banco de Dados |---
const conexao = require('../../database_config/knexConfig')

// ---| Funções de Consulta Institucional |---

// Função responsável por buscar os dados cadastrais completos de uma instituição na view detalhada
const buscarDetalhePorId = async (idInstituicao, transacao = conexao) => {
    return transacao('vw_instituicao_detalhe')
        .where({ id_instituicao: idInstituicao })
        .first()
}

// Função responsável por listar os segmentos educacionais vinculados à instituição
const buscarSegmentosPorInstituicao = async (idInstituicao, transacao = conexao) => {
    return transacao('vw_instituicao_segmentos')
        .where({ id_instituicao: idInstituicao })
        .select(
            'id_instituicao_segmento',
            'id_segmento_educacional',
            'segmento'
        )
        .orderBy('id_segmento_educacional', 'asc')
}

// Função responsável por localizar o vínculo administrativo de um usuário
const buscarVinculoAdministrador = async (idUsuario, transacao = conexao) => {
    return transacao('tbl_administrador_instituicao')
        .where({ id_usuario: idUsuario })
        .first(
            'id',
            'id_usuario',
            'id_instituicao'
        )
}

// ---| Funções Auxiliares de Localidade e Validação |---

// Função responsável por garantir que o estado e o município (IBGE) existam e sejam consistentes no banco de dados
const garantirLocalidade = async (transacao, localidade) => {
    if (!localidade || !localidade.estado || !localidade.municipio) {
        const error = new Error('Dados de localidade invalidos.')
        error.code  = 'LOCALIDADE_INVALIDA'
        throw error
    }

    let estado = await transacao('tbl_estado')
        .where({ codigo_ibge: localidade.estado.codigo_ibge })
        .first('id')

    if (!estado) {
        await transacao('tbl_estado')
            .insert({
                codigo_ibge : localidade.estado.codigo_ibge,
                nome        : localidade.estado.nome,
                sigla       : localidade.estado.sigla
            })
            .onConflict('codigo_ibge')
            .ignore()

        estado = await transacao('tbl_estado')
            .where({ codigo_ibge: localidade.estado.codigo_ibge })
            .first('id')
    }

    if (!estado) {
        const error = new Error('Nao foi possivel registrar o estado informado.')
        error.code  = 'LOCALIDADE_INVALIDA'
        throw error
    }

    let cidade = await transacao('tbl_cidade')
        .where({ codigo_ibge: localidade.municipio.codigo_ibge })
        .first('id', 'id_estado')

    if (!cidade) {
        await transacao('tbl_cidade')
            .insert({
                codigo_ibge : localidade.municipio.codigo_ibge,
                nome        : localidade.municipio.nome,
                id_estado   : estado.id
            })
            .onConflict('codigo_ibge')
            .ignore()

        cidade = await transacao('tbl_cidade')
            .where({ codigo_ibge: localidade.municipio.codigo_ibge })
            .first('id', 'id_estado')
    }

    if (!cidade || Number(cidade.id_estado) !== Number(estado.id)) {
        const error = new Error('A cidade nao pertence ao estado informado.')
        error.code  = 'LOCALIDADE_INVALIDA'
        throw error
    }

    return {
        id_estado : estado.id,
        id_cidade : cidade.id
    }
}

// Função responsável por verificar se todos os IDs de segmentos educacionais informados existem no catálogo
const verificarSegmentos = async (ids, transacao = conexao) => {
    if (!Array.isArray(ids)) return false
    if (!ids.length)         return true

    const encontrados = await transacao('tbl_segmento_educacional')
        .whereIn('id', ids)
        .count({ total: '*' })
        .first()

    return Number(encontrados.total) === ids.length
}

// ---| Funções de Persistência e Atualização Institucional |---

// Função responsável por cadastrar a instituição, endereço, segmentos e o vínculo do administrador principal
const cadastrarInstituicaoDoAdministrador = async ({ idUsuario, dados, localidade }) => {
    return conexao.transaction(async (transacao) => {
        const vinculoExistente = await buscarVinculoAdministrador(idUsuario, transacao)

        if (vinculoExistente) {
            const error = new Error('Administrador ja possui instituicao.')
            error.code  = 'ADMINISTRADOR_JA_VINCULADO'
            throw error
        }

        const enderecoIds  = await garantirLocalidade(transacao, localidade)
        const [idEndereco] = await transacao('tbl_endereco').insert(enderecoIds)

        const [idInstituicao] = await transacao('tbl_instituicao').insert({
            nome            : dados.nome.trim(),
            email           : dados.email.trim().toLowerCase(),
            telefone        : dados.telefone        || null,
            descricao       : dados.descricao       || null,
            logo            : dados.logo            || null,
            foto_da_unidade : dados.foto_da_unidade || null,
            site            : dados.site            || null,
            id_endereco     : idEndereco
        })

        const segmentos = dados.ids_segmentos || []

        if (segmentos.length) {
            await transacao('tbl_instituicao_segmento').insert(
                segmentos.map((id) => ({
                    id_instituicao          : idInstituicao,
                    id_segmento_educacional : Number(id)
                }))
            )
        }

        const cargoAdministrador = await transacao('tbl_cargo')
            .where({
                codigo    : 'coordenador',
                categoria : 'administrativo',
                ativo     : 1
            })
            .first('id', 'nome')

        if (!cargoAdministrador) {
            const error = new Error('O catalogo de cargos administrativos nao possui o cargo Coordenador.')
            error.code  = 'CATALOGO_AUSENTE'
            throw error
        }

        await transacao('tbl_administrador_instituicao').insert({
            id_usuario              : idUsuario,
            id_instituicao          : idInstituicao,
            id_cargo                : cargoAdministrador.id,
            administrador_principal : 1,
            ativo                   : 1
        })

        return {
            id_instituicao          : Number(idInstituicao),
            id_endereco             : Number(idEndereco),
            id_cargo_administrativo : Number(cargoAdministrador.id),
            cargo_administrativo    : cargoAdministrador.nome
        }
    })
}

// Função responsável por atualizar os dados cadastrais, endereço e segmentos educacionais da instituição
const atualizarInstituicao = async (idInstituicao, dados, localidade = null) => {
    return conexao.transaction(async (transacao) => {
        const instituicao = await transacao('tbl_instituicao')
            .where({ id: idInstituicao })
            .first('id', 'id_endereco')

        if (!instituicao) return null

        const atualizacao = {}

        for (const campo of [
            'nome',
            'email',
            'telefone',
            'descricao',
            'logo',
            'foto_da_unidade',
            'site'
        ]) {
            if (dados[campo] !== undefined) {
                atualizacao[campo] = dados[campo]
            }
        }

        if (Object.keys(atualizacao).length) {
            await transacao('tbl_instituicao')
                .where({ id: idInstituicao })
                .update(atualizacao)
        }

        if (localidade) {
            const enderecoIds = await garantirLocalidade(transacao, localidade)

            await transacao('tbl_endereco')
                .where({ id: instituicao.id_endereco })
                .update(enderecoIds)
        }

        if (dados.ids_segmentos !== undefined) {
            await transacao('tbl_instituicao_segmento')
                .where({ id_instituicao: idInstituicao })
                .del()

            if (dados.ids_segmentos.length) {
                await transacao('tbl_instituicao_segmento').insert(
                    dados.ids_segmentos.map((id) => ({
                        id_instituicao          : idInstituicao,
                        id_segmento_educacional : Number(id)
                    }))
                )
            }
        }

        return buscarDetalhePorId(idInstituicao, transacao)
    })
}

// ---| Export das Funções |---
module.exports = {
    buscarDetalhePorId,
    buscarSegmentosPorInstituicao,
    buscarVinculoAdministrador,
    garantirLocalidade,
    cadastrarInstituicaoDoAdministrador,
    atualizarInstituicao,
    verificarSegmentos
}