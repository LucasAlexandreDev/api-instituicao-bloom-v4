/*****************************************************************************
 * Objective  : Reunir validações e conversões reutilizadas pelos controllers institucionais no Bloom
 * Development: Lucas Alexandre da Silva
 * Version    : 3.0
*****************************************************************************/

// ---| Funções de Validação de Texto, Números e Identificadores |---

// Função responsável por validar strings verificando obrigatoriedade, tipo e tamanho máximo após trim
const textoValido = (valor, maximo, obrigatorio = false) => {
    if (valor === undefined || valor === null) return !obrigatorio
    if (typeof valor !== 'string') return false
    const texto = valor.trim()
    return (!obrigatorio || texto.length > 0) && texto.length <= maximo
}

// Função responsável por validar inteiros positivos numéricos ou strings decimais rejeitando tipos compostos ou booleanos
const inteiroPositivo = (valor) => {
    if (typeof valor === 'boolean' || valor === null || valor === undefined || typeof valor === 'object') return false
    if (typeof valor === 'string' && !/^\d+$/.test(valor.trim())) return false
    const numero = Number(valor)
    return Number.isSafeInteger(numero) && numero > 0
}

// Função responsável por verificar se o valor representa um número finito válido
const numeroFinito = (valor) => typeof valor !== 'boolean' && valor !== null && valor !== undefined && valor !== '' && Number.isFinite(Number(valor))

// Função responsável por validar o formato e o tamanho máximo de um endereço de e-mail
const emailValido = (valor) => typeof valor === 'string' && valor.length <= 254 && /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(valor.trim())

// Função responsável por validar URLs HTTP/HTTPS opcionais dentro do limite de caracteres
const urlValida = (valor) => valor === undefined || valor === null || valor === '' || (typeof valor === 'string' && valor.length <= 255 && /^https?:\/\//i.test(valor))

// Função responsável por validar listas de identificadores inteiros positivos sem duplicidade
const listaIdsValida = (valor) => Array.isArray(valor) && valor.every(inteiroPositivo) && new Set(valor.map(Number)).size === valor.length

// ---| Funções de Flags, Datas, Horários e Normalização |---

// Função responsável por verificar se o valor representa um flag booleano ou binário válido
const bitValido = (valor) => [0, 1, true, false].includes(valor)

// Função responsável por converter valores verdadeiros ou numéricos em flag binária (0 ou 1)
const paraBit = (valor) => valor === true || valor === 1 || valor === '1' ? 1 : 0

// Função responsável por validar datas no formato AAAA-MM-DD garantindo existência real no calendário
const dataValida = (valor) => {
    if (typeof valor !== 'string' || !/^\d{4}-\d{2}-\d{2}$/.test(valor)) return false
    const [ano, mes, dia] = valor.split('-').map(Number)
    const data = new Date(Date.UTC(ano, mes - 1, dia))
    return data.getUTCFullYear() === ano && data.getUTCMonth() === mes - 1 && data.getUTCDate() === dia
}

// Função responsável por validar horários nos formatos HH:MM ou HH:MM:SS em relógio de 24 horas
const horaValida = (valor) => typeof valor === 'string' && /^([01]\d|2[0-3]):[0-5]\d(:[0-5]\d)?$/.test(valor)

// Função responsável por converter um horário válido em segundos desde a meia-noite
const horaEmSegundos = (valor) => {
    if (!horaValida(valor)) return null
    const [hora, minuto, segundo = '0'] = valor.split(':')
    return Number(hora) * 3600 + Number(minuto) * 60 + Number(segundo)
}

// Função responsável por verificar se o horário inicial é estritamente anterior ao horário final
const horariosEmOrdem = (inicio, fim) => {
    const inicioSegundos = horaEmSegundos(inicio)
    const fimSegundos = horaEmSegundos(fim)
    return inicioSegundos !== null && fimSegundos !== null && inicioSegundos < fimSegundos
}

// Função responsável por normalizar nomes de perfil removendo acentos e padronizando caixa baixa
const normalizarPerfil = (valor) => String(valor || '').trim().toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '')

// Função responsável por instanciar um erro padronizado com código associado
const criarErro = (codigo, mensagem = codigo) => {
    const error = new Error(mensagem)
    error.code = codigo
    return error
}

// ---| Export das Funções |---
module.exports = {
    textoValido,
    inteiroPositivo,
    numeroFinito,
    emailValido,
    urlValida,
    listaIdsValida,
    bitValido,
    paraBit,
    dataValida,
    horaValida,
    horaEmSegundos,
    horariosEmOrdem,
    normalizarPerfil,
    criarErro
}