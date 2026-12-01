const fuso = () => process.env.BLOOM_TIMEZONE || 'America/Sao_Paulo'
const agoraLocal = (agora = new Date()) => {
    const p = Object.fromEntries(new Intl.DateTimeFormat('en-CA', { timeZone: fuso(), year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', second: '2-digit', hourCycle: 'h23' }).formatToParts(agora).map(x => [x.type, x.value]))
    return { data: `${p.year}-${p.month}-${p.day}`, hora: `${p.hour}:${p.minute}:${p.second}` }
}
const dias = ['domingo', 'segunda', 'terca', 'quarta', 'quinta', 'sexta', 'sabado']
const normal = x => String(x || '').normalize('NFD').replace(/\p{M}/gu, '').toLowerCase().split('-')[0].trim()
const dia = d => dias[new Date(d + 'T12:00:00Z').getUTCDay()]
const somar = (d, n) => { const x = new Date(d + 'T12:00:00Z'); x.setUTCDate(x.getUTCDate() + n); return x.toISOString().slice(0, 10) }
const dataValida = d => /^\d{4}-\d{2}-\d{2}$/.test(d) && !Number.isNaN(Date.parse(d + 'T12:00:00Z')) && new Date(d + 'T12:00:00Z').toISOString().slice(0, 10) === d
const terminou = (data, hora, agora = agoraLocal()) => data < agora.data || (data === agora.data && String(hora).slice(0, 5) <= agora.hora.slice(0, 5))

const semanaAtual = hoje => somar(hoje, -((new Date(hoje + 'T12:00:00Z').getUTCDay() + 6) % 7))
function projetar(grade, matriculas, inicio, fim, existentes, agora = agoraLocal()) {
    const chaves = new Set(existentes.map(x => `${x.id_materia_turma}:${String(x.data_aula).slice(0, 10)}`))
    const porTurma = new Map(matriculas.map(x => [Number(x.id_turma), x])); const saida = []
    for (let d = inicio; d <= fim; d = somar(d, 1)) for (const g of grade) {
        const m = porTurma.get(Number(g.turma.id)); if (!m || d < String(m.data_de_entrada).slice(0, 10) || d < semanaAtual(agora.data)) continue
        if (!g.dias.some(x => normal(x.nome) === dia(d)) || chaves.has(`${g.id_materia_turma}:${d}`)) continue
        const registro = { id_materia_turma: g.id_materia_turma, data_aula: d, horario_inicio: g.horario_inicio, horario_fim: g.horario_fim, id_sala: g.sala.id, status: 'prevista' }
        saida.push({ registro, encerrada: terminou(d, g.horario_fim, agora) })
    }
    return saida
}
module.exports = { agoraLocal, dia, somar, dataValida, terminou, projetar }
