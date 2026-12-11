// Uso: node verificar.js [YYYYMM]
// Verifica integridad de los Excel generados por /rfallos y /rcalidad en $RAIZ\YYYYMM
// y devuelve un JSON corto con el resultado.
const fs = require('fs');
const path = require('path');
const XLSX = require('xlsx');

const RAIZ = process.env.RINDICADORES_RAIZ || 'C:/Users/jorge/Dropbox/MTTO/Reportes Mensuales/Indicadores';
const pad = n => String(n).padStart(2, '0');
const round2 = n => Math.round(n * 100) / 100;

function mesAnterior(ref = new Date()) {
  const d = new Date(ref.getFullYear(), ref.getMonth() - 1, 1);
  return `${d.getFullYear()}${pad(d.getMonth() + 1)}`;
}

function clasificar(pct, [exc, bue, reg]) {
  if (pct === null) return 'N/A';
  if (pct >= exc) return 'EXCELENTE';
  if (pct >= bue) return 'BUENO';
  if (pct >= reg) return 'REGULAR';
  return 'NO ACEPTABLE';
}

function leerHoja(ruta) {
  const wb = XLSX.readFile(ruta);
  const ws = wb.Sheets[wb.SheetNames[0]];
  return XLSX.utils.sheet_to_json(ws, { header: 1, raw: true, defval: null });
}

try {
  const clave = process.argv[2] || mesAnterior();
  if (!/^\d{4}(0[1-9]|1[0-2])$/.test(clave)) throw new Error(`Clave inválida "${clave}". Usa YYYYMM.`);
  const mmyyyy = `${clave.slice(4)}${clave.slice(0, 4)}`;
  const carpeta = path.join(RAIZ, clave);
  if (!fs.existsSync(carpeta)) throw new Error(`No existe la carpeta ${carpeta}`);

  const errores = [];
  const archivos = [];

  // Ind. 1: RelacionFallosAtendidos
  const f1 = path.join(carpeta, `${mmyyyy}_RelacionFallosAtendidos.xlsx`);
  if (!fs.existsSync(f1)) {
    errores.push(`Falta ${path.basename(f1)}`);
  } else {
    const rows = leerHoja(f1);
    let evals = 0, cumplen = 0, cancelados = 0, enCancelados = false;
    let totalRow = null, clasifRow = null;
    for (let i = 1; i < rows.length; i++) {
      const r = rows[i];
      if (!enCancelados && r[0] === 'Casos no evaluables (cancelados)') { enCancelados = true; continue; }
      if (enCancelados) { if (r[0]) cancelados++; continue; }
      if (r[0] === 'Total') totalRow = r;
      if (r[3] === 'Clasificación') clasifRow = r;
      if (r[0] && r[3] !== 'Promedio' && r[0] !== 'Criticidad' && !/^P[1-4]$/.test(String(r[0])) && r[0] !== 'Total' && !totalRow) {
        evals++;
        if (String(r[6] || '').trim() === 'Sí') cumplen++;
      }
    }
    const pct = evals ? round2((cumplen / evals) * 100) : null;
    const clasifEsp = clasificar(pct, [97, 93, 85]);
    if (totalRow && (totalRow[2] !== evals || totalRow[3] !== cumplen)) {
      errores.push(`Ind. 1: Total (${totalRow[2]}/${totalRow[3]}) no coincide con detalle (${evals}/${cumplen}).`);
    }
    if (clasifRow && clasifRow[4] !== clasifEsp) {
      errores.push(`Ind. 1: Clasificación "${clasifRow[4]}" != esperada "${clasifEsp}".`);
    }
    archivos.push({ n: 1, archivo: path.basename(f1), evaluables: evals, cumplen, cancelados, porcentaje: pct, clasificacion: clasifEsp });
  }

  // Ind. 2: TasaExitoCambios
  const f2 = path.join(carpeta, `${mmyyyy}_TasaExitoCambios.xlsx`);
  if (!fs.existsSync(f2)) {
    errores.push(`Falta ${path.basename(f2)}`);
  } else {
    const rows = leerHoja(f2);
    let evals = 0, sinFallo = 0, resEval = null, resSin = null, resClasif = null;
    for (let i = 1; i < rows.length; i++) {
      const r = rows[i];
      if (r[2] === 'Cambios evaluables') resEval = r[3];
      else if (r[2] === 'Sin fallo atribuible') resSin = r[3];
      else if (r[2] === 'Clasificación') resClasif = r[3];
      else if (r[0] && !/Sin cambios/i.test(String(r[0])) && resEval === null) {
        evals++;
        if (String(r[7] || '').trim() === 'Sí') sinFallo++;
      }
    }
    const pct = evals ? round2((sinFallo / evals) * 100) : null;
    const clasifEsp = clasificar(pct, [98, 95, 90]);
    if (resEval !== null && resEval !== evals) errores.push(`Ind. 2: resumen evaluables (${resEval}) != detalle (${evals}).`);
    if (resSin !== null && resSin !== sinFallo) errores.push(`Ind. 2: resumen sin fallo (${resSin}) != detalle (${sinFallo}).`);
    if (resClasif !== null && resClasif !== clasifEsp) errores.push(`Ind. 2: clasificación "${resClasif}" != "${clasifEsp}".`);
    archivos.push({ n: 2, archivo: path.basename(f2), evaluables: evals, sinFallo, porcentaje: pct, clasificacion: clasifEsp });
  }

  // Ind. 3: ResolucionDefinitivaFallos
  const f3 = path.join(carpeta, `${mmyyyy}_ResolucionDefinitivaFallos.xlsx`);
  if (!fs.existsSync(f3)) {
    errores.push(`Falta ${path.basename(f3)}`);
  } else {
    const rows = leerHoja(f3);
    let cerrados = 0, sinReap = 0, totalRow = null, clasifRow = null;
    for (let i = 1; i < rows.length; i++) {
      const r = rows[i];
      if (r[0] === 'Total') totalRow = r;
      else if (r[2] === 'Clasificación') clasifRow = r;
      else if (r[0] && r[0] !== 'Criticidad' && !/^P[1-4]$/.test(String(r[0])) && !totalRow) {
        cerrados++;
        if (String(r[6] || '').trim() === 'Sí') sinReap++;
      }
    }
    const pct = cerrados ? round2((sinReap / cerrados) * 100) : null;
    const clasifEsp = clasificar(pct, [97, 93, 85]);
    if (totalRow && (totalRow[1] !== cerrados || totalRow[2] !== sinReap)) {
      errores.push(`Ind. 3: Total (${totalRow[1]}/${totalRow[2]}) != detalle (${cerrados}/${sinReap}).`);
    }
    if (clasifRow && clasifRow[3] !== clasifEsp) {
      errores.push(`Ind. 3: clasificación "${clasifRow[3]}" != "${clasifEsp}".`);
    }
    archivos.push({ n: 3, archivo: path.basename(f3), cerrados, sinReapertura: sinReap, porcentaje: pct, clasificacion: clasifEsp });
  }

  const reportes = fs.readdirSync(carpeta).filter(f => !f.startsWith('~$') && /\.(xlsx|docx)$/i.test(f));
  const pdfDir = path.join(carpeta, 'PDF');
  const pdfs = fs.existsSync(pdfDir) ? fs.readdirSync(pdfDir).filter(f => /\.pdf$/i.test(f)) : [];

  console.log(JSON.stringify({
    clave,
    ok: errores.length === 0,
    reportes: reportes.length,
    pdfs: pdfs.length,
    archivos,
    errores
  }, null, 2));
} catch (e) {
  console.error('ERROR: ' + e.message);
  process.exit(1);
}
