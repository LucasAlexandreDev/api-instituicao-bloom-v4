const QRCode = require('qrcode')

// Gera uma imagem PNG em Data URL contendo exatamente o código já utilizado pela turma.
const gerarDataUrl = async (codigo) => {
    const valor = String(codigo || '').trim()
    if (!/^[A-Z0-9]{6}$/.test(valor)) {
        throw Object.assign(new Error('O código de acesso da turma é inválido.'), { code: 'CODIGO_TURMA_NAO_GERADO' })
    }

    return QRCode.toDataURL(valor, {
        errorCorrectionLevel: 'M',
        type: 'image/png',
        margin: 2,
        scale: 7
    })
}

module.exports = { gerarDataUrl }
