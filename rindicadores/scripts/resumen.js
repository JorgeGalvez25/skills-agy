// Uso: node resumen.js [YYYYMM]
// Lee los 6 reportes del mes en $RAIZ\YYYYMM (solo lectura) e imprime un JSON
// con resultados, clasificaciones, avisos y total ponderado (reparto proporcional).
const fs = require('fs');
const path = require('path');
const XLSX = require('xlsx');
const AdmZip = require('adm-zip');

const RAIZ = process.env.RINDICADORES_RAIZ || 'C:/Users/jorge/Dropbox/MTTO/Reportes Mensuales/Indicadores';
const pad = n => String(n).padStart(2, '0');
const round2 = n => Math.round(n * 100) / 100;
const utc = (a, m, d) => new Date(Date.UTC(a, m - 1, d));
const sumarDias = (d, n) => new Date(d.getTime() + n * 864e5);
const dmy = d => `${pad(d.getUTCDate())}/${pad(d.getUTCMonth() + 1)}/${d.getUTCFullYear()}`;

function mesAnterior(ref = new Date()) {
  const d = new Date(ref.getFullYear(), ref.getMonth() - 1, 1);
  return `${d.getFullYear()}${pad(d.getMonth() + 1)}`;
}

function restarMeses(clave, n) {
  const a = +clave.slice(0, 4), m = +clave.slice(4);
  const d = new Date(Date.UTC(a, m - 1 - n, 1));
  return `${d.getUTCFullYear()}${pad(d.getUTCMonth() + 1)}`;
}

function hoyUtc() {
  if (process.env.RCALIDAD_HOY) {
    const m = String(process.env.RCALIDAD_HOY).trim().match(/^(\d{1,2})[-/](\d{1,2})[-/](\d{4})$/);
    if (m) return utc(+m[3], +m[2], +m[1]);
  }
  const n = new Date();
  return utc(n.getFullYear(), n.getMonth() + 1, n.getDate());
}

function clasificar(pct, [exc, bue, reg], estrictoExc = false) {
  if (pct === null || pct === undefined || Number.isNaN(pct)) return 'N/A';
  if (estrictoExc ? pct > exc : pct >= exc) return 'EXCELENTE';
  if (pct >= bue) return 'BUENO';
  if (pct >= reg) return 'REGULAR';
  return 'NO ACEPTABLE';
}

function buscarArchivo(carpeta, regexes) {
  if (!fs.existsSync(carpeta)) return null;
  const archivos = fs.readdirSync(carpeta).filter(f => !f.startsWith('~$') && /\.(xlsx|xls|docx|pdf)$/i.test(f));
  for (const rx of regexes) {
    const hit = archivos.find(f => rx.test(f));
    if (hit) return path.join(carpeta, hit);
  }
  return null;
}

function leerTextoDocx(ruta) {
  const zip = new AdmZip(ruta);
  const entry = zip.getEntry('word/document.xml');
  if (!entry) return '';
  return entry.getData().toString('utf8')
    .replace(/<w:p[^>]*>/g, '\n')
    .replace(/<[^>]+>/g, '')
    .replace(/&amp;/g, '&').replace(/&lt;/g, '<').replace(/&gt;/g, '>')
    .replace(/&quot;/g, '"').replace(/&apos;/g, "'")
    .replace(/\u00a0/g, ' ')
    .replace(/[ \t]+/g, ' ')
    .replace(/\n+/g, '\n')
    .trim();
}

function leerEncuestaExcel(ruta) {
  const wb = XLSX.readFile(ruta);
  const ws = wb.Sheets[wb.SheetNames.find(n => /^resumen$/i.test(n)) || wb.SheetNames[0]];
  const rows = XLSX.utils.sheet_to_json(ws, { header: 1, raw: true, defval: null });
  let cerrados = null, enviadas = null, respuestas = null;
  let puntos = 0, maximo = 0, secciones = 0;

  for (const r of rows) {
    for (let i = 0; i < r.length; i++) {
      const s = typeof r[i] === 'string' ? r[i].trim() : '';
      if (/^Total de Casos cerrados/i.test(s)) cerrados = r.slice(i + 1).find(v => typeof v === 'number') ?? cerrados;
      else if (/^Encuestas enviadas/i.test(s)) enviadas = r.slice(i + 1).find(v => typeof v === 'number') ?? enviadas;
      else if (/^Respuestas recibidas/i.test(s)) respuestas = r.slice(i + 1).find(v => typeof v === 'number') ?? respuestas;
    }
    const idxTotal = r.findIndex(v => typeof v === 'string' && /^Total$/i.test(v.trim()));
    if (idxTotal >= 0 && typeof r[idxTotal + 1] === 'number' && typeof r[idxTotal + 3] === 'number') {
      const respSec = r[idxTotal + 1];
      const puntSec = r[idxTotal + 3];
      if (respSec > 0 || puntSec > 0) {
        puntos += puntSec;
        maximo += respSec * 10;
        secciones++;
      }
    }
  }
  return { cerrados, enviadas, respuestas, puntos, maximo, secciones };
}

function leerInd1(ruta) {
  if (!ruta) return { n: 1, peso: 30, aplica: null, resultado: null, clasificacion: 'FALTANTE', archivo: null, nota: 'Archivo no encontrado' };
  const wb = XLSX.readFile(ruta);
  const ws = wb.Sheets[wb.SheetNames[0]];
  const rows = XLSX.utils.sheet_to_json(ws, { header: 1, raw: true, defval: null });
  let evaluables = 0, cumplen = 0;
  for (let i = 1; i < rows.length; i++) {
    const r = rows[i];
    if (!r[0] || r[3] === 'Promedio' || r[0] === 'Criticidad') break;
    evaluables++;
    if (String(r[6] || '').trim().toLowerCase() === 'sí' || String(r[6] || '').trim().toLowerCase() === 'si') cumplen++;
  }
  if (evaluables === 0) {
    return { n: 1, peso: 30, aplica: false, resultado: null, clasificacion: 'N/A', archivo: path.basename(ruta), nota: 'Sin fallos evaluables' };
  }
  const resultado = round2((cumplen / evaluables) * 100);
  return {
    n: 1, peso: 30, aplica: true, resultado,
    clasificacion: clasificar(resultado, [97, 93, 85]),
    archivo: path.basename(ruta),
    nota: `${cumplen} de ${evaluables}`
  };
}

function leerInd2(ruta, seg) {
  if (!ruta) return { n: 2, peso: 15, aplica: null, resultado: null, clasificacion: 'FALTANTE', archivo: null, nota: 'Archivo no encontrado' };
  const wb = XLSX.readFile(ruta);
  const ws = wb.Sheets[wb.SheetNames[0]];
  const rows = XLSX.utils.sheet_to_json(ws, { header: 1, raw: true, defval: null });
  let evaluables = 0, sinFallo = 0;
  for (let i = 1; i < rows.length; i++) {
    const r = rows[i];
    const col0 = String(r[0] || '').trim();
    if (!col0 || /Sin cambios/i.test(col0)) break;
    evaluables++;
    if (String(r[7] || '').trim().toLowerCase() === 'sí' || String(r[7] || '').trim().toLowerCase() === 'si') sinFallo++;
  }
  if (evaluables === 0) {
    return { n: 2, peso: 15, aplica: false, resultado: null, clasificacion: 'N/A', archivo: path.basename(ruta), provisional: !seg.completo, nota: 'Sin cambios evaluables' };
  }
  const resultado = round2((sinFallo / evaluables) * 100);
  return {
    n: 2, peso: 15, aplica: true, resultado,
    clasificacion: clasificar(resultado, [98, 95, 90]),
    archivo: path.basename(ruta),
    provisional: !seg.completo,
    nota: `${sinFallo} de ${evaluables}` + (!seg.completo ? ` (provisional al ${seg.corte})` : '')
  };
}

function leerInd3(ruta, seg) {
  if (!ruta) return { n: 3, peso: 25, aplica: null, resultado: null, clasificacion: 'FALTANTE', archivo: null, nota: 'Archivo no encontrado' };
  const wb = XLSX.readFile(ruta);
  const ws = wb.Sheets[wb.SheetNames[0]];
  const rows = XLSX.utils.sheet_to_json(ws, { header: 1, raw: true, defval: null });
  let cerrados = 0, sinReapertura = 0;
  for (let i = 1; i < rows.length; i++) {
    const r = rows[i];
    if (!r[0] || r[0] === 'Criticidad') break;
    cerrados++;
    if (String(r[6] || '').trim().toLowerCase() === 'sí' || String(r[6] || '').trim().toLowerCase() === 'si') sinReapertura++;
  }
  if (cerrados === 0) {
    return { n: 3, peso: 25, aplica: false, resultado: null, clasificacion: 'N/A', archivo: path.basename(ruta), provisional: !seg.completo, nota: 'Sin fallos cerrados' };
  }
  const resultado = round2((sinReapertura / cerrados) * 100);
  return {
    n: 3, peso: 25, aplica: true, resultado,
    clasificacion: clasificar(resultado, [97, 93, 85]),
    archivo: path.basename(ruta),
    provisional: !seg.completo,
    nota: `${sinReapertura} de ${cerrados}` + (!seg.completo ? ` (provisional al ${seg.corte})` : '')
  };
}

function leerInd4(ruta, avisos) {
  if (!ruta) return { n: 4, peso: 10, aplica: null, resultado: null, clasificacion: 'FALTANTE', archivo: null, nota: 'Archivo no encontrado' };
  const ext = path.extname(ruta).toLowerCase();
  if (ext === '.docx') {
    const txt = leerTextoDocx(ruta);
    if (/no\s+se\s+(presentaron|realizaron|efectuaron)\s+auditor|sin\s+auditor|no\s+hubo\s+auditor/i.test(txt)) {
      return { n: 4, peso: 10, aplica: false, resultado: null, clasificacion: 'N/A', archivo: path.basename(ruta), nota: 'Sin auditorías en el mes' };
    }
    const matches = [...txt.matchAll(/(\d{1,3}(?:[.,]\d{1,2})?)\s*%/g)].map(m => parseFloat(m[1].replace(',', '.')));
    const unicos = [...new Set(matches.filter(v => v >= 0 && v <= 100))];
    if (unicos.length === 1) {
      const resultado = round2(unicos[0]);
      return {
        n: 4, peso: 10, aplica: true, resultado,
        clasificacion: clasificar(resultado, [95, 85, 70], true),
        archivo: path.basename(ruta),
        nota: `${resultado}% reportado por Procesos`
      };
    }
    avisos.push(`Ind. 4 (${path.basename(ruta)}): revisar manualmente (${unicos.length === 0 ? 'sin porcentaje en texto, posible tabla en imagen' : 'múltiples porcentajes: ' + unicos.join(', ')}).`);
    return { n: 4, peso: 10, aplica: null, resultado: null, clasificacion: 'REVISAR', archivo: path.basename(ruta), nota: 'Revisar manualmente' };
  }
  avisos.push(`Ind. 4 (${path.basename(ruta)}): formato ${ext}, revisar manualmente.`);
  return { n: 4, peso: 10, aplica: null, resultado: null, clasificacion: 'REVISAR', archivo: path.basename(ruta), nota: 'Revisar manualmente' };
}

function leerEncuestaIndicador(n, clave, ruta, patronesMesPrevio, avisos) {
  if (!ruta) return { n, peso: 10, aplica: null, resultado: null, clasificacion: 'FALTANTE', archivo: null, nota: 'Archivo no encontrado' };
  const ext = path.extname(ruta).toLowerCase();
  if (ext === '.docx') {
    const txt = leerTextoDocx(ruta);
    if (/no\s+(recib[ií]|se\s+recibi|hubo|se\s+realizaron|se\s+presentaron)[\s\S]{0,60}entreg|sin\s+entreg/i.test(txt)) {
      return { n, peso: 10, aplica: false, resultado: null, clasificacion: 'N/A', archivo: path.basename(ruta), nota: 'Sin entregas en el mes' };
    }
    avisos.push(`Ind. ${n} (${path.basename(ruta)}): documento Word sin texto claro de "sin entregas", revisar manualmente.`);
    return { n, peso: 10, aplica: null, resultado: null, clasificacion: 'REVISAR', archivo: path.basename(ruta), nota: 'Revisar manualmente' };
  }
  if (ext !== '.xlsx' && ext !== '.xls') {
    avisos.push(`Ind. ${n} (${path.basename(ruta)}): formato ${ext}, revisar manualmente.`);
    return { n, peso: 10, aplica: null, resultado: null, clasificacion: 'REVISAR', archivo: path.basename(ruta), nota: 'Revisar manualmente' };
  }

  const d = leerEncuestaExcel(ruta);
  if (d.maximo === 0) {
    avisos.push(`Ind. ${n} (${path.basename(ruta)}): no se encontraron secciones Total/Puntuación en Resumen.`);
    return { n, peso: 10, aplica: null, resultado: null, clasificacion: 'REVISAR', archivo: path.basename(ruta), nota: 'Revisar manualmente' };
  }

  let puntos = d.puntos, maximo = d.maximo;
  let muestraBaja = false;
  const mesesUsados = [clave];

  if (d.respuestas !== null && d.respuestas < 5) {
    muestraBaja = true;
    for (const offset of [1, 2]) {
      const cPrev = restarMeses(clave, offset);
      const rPrev = buscarArchivo(path.join(RAIZ, cPrev), patronesMesPrevio);
      if (rPrev && /\.(xlsx|xls)$/i.test(rPrev)) {
        const dp = leerEncuestaExcel(rPrev);
        if (dp.maximo > 0) {
          puntos += dp.puntos;
          maximo += dp.maximo;
          mesesUsados.push(cPrev);
        }
      }
    }
    avisos.push(`Ind. ${n}: muestra baja (${d.respuestas} respuestas < 5); se usó promedio móvil con ${mesesUsados.join(', ')}.`);
  }

  const resultado = round2((puntos / maximo) * 100);
  const tasa = d.enviadas ? round2((d.respuestas / d.enviadas) * 100) : null;
  const notaBase = `${d.respuestas ?? '?'}/${d.enviadas ?? '?'} resp.` + (tasa !== null ? ` (${tasa}%)` : '') + `, ${puntos}/${maximo} pts`;
  return {
    n, peso: 10, aplica: true, resultado,
    clasificacion: clasificar(resultado, [100, 90, 80]),
    archivo: path.basename(ruta),
    enviadas: d.enviadas,
    respuestas: d.respuestas,
    tasaRespuesta: tasa,
    muestraBaja,
    nota: muestraBaja ? `${notaBase} [promedio móvil 3 meses]` : notaBase
  };
}

try {
  const clave = process.argv[2] || mesAnterior();
  if (!/^\d{4}(0[1-9]|1[0-2])$/.test(clave)) throw new Error(`Clave inválida "${clave}". Usa YYYYMM.`);
  const a = +clave.slice(0, 4), m = +clave.slice(4);
  const mmyyyy = `${pad(m)}${a}`;
  const carpeta = path.join(RAIZ, clave);
  if (!fs.existsSync(carpeta)) throw new Error(`No existe la carpeta ${carpeta}`);

  const finMes = sumarDias(m === 12 ? utc(a + 1, 1, 1) : utc(a, m + 1, 1), -1);
  const finSegCambiosDate = sumarDias(finMes, 10);
  const finSegDate = sumarDias(finMes, 30);
  const ctrlPath = path.join(carpeta, '.rindicadores.json');
  const ctrl = fs.existsSync(ctrlPath) ? JSON.parse(fs.readFileSync(ctrlPath, 'utf8')) : null;
  const hoy = hoyUtc();
  const segCambios = {
    corte: dmy(hoy < finSegCambiosDate ? hoy : finSegCambiosDate),
    finSeguimiento: dmy(finSegCambiosDate),
    completo: hoy >= finSegCambiosDate
  };
  const seg = {
    corte: ctrl?.corte || dmy(hoy < finSegDate ? hoy : finSegDate),
    finSeguimientoCambios: dmy(finSegCambiosDate),
    cambiosCompleto: segCambios.completo,
    finSeguimiento: ctrl?.finSeguimiento || dmy(finSegDate),
    completo: hoy >= finSegDate
  };

  const avisos = [];
  const pat5 = [/Casos\s+Fallos.*\.xlsx?$/i, /Casos\s+Fallos.*\.docx$/i];
  const pat6 = [/Encuesta.*Cambios.*\.xlsx?$/i, /Encuesta.*Cambios.*\.docx$/i];

  const r1 = buscarArchivo(carpeta, [new RegExp(`^${mmyyyy}_RelacionFallosAtendidos\\.xlsx$`, 'i')]);
  const r2 = buscarArchivo(carpeta, [new RegExp(`^${mmyyyy}_TasaExitoCambios\\.xlsx$`, 'i')]);
  const r3 = buscarArchivo(carpeta, [new RegExp(`^${mmyyyy}_ResolucionDefinitivaFallos\\.xlsx$`, 'i')]);
  const r4 = buscarArchivo(carpeta, [/CumplimientoPoliticasyProcesos/i]);
  const r5 = buscarArchivo(carpeta, pat5);
  const r6 = buscarArchivo(carpeta, pat6);

  const indicadores = [
    leerInd1(r1),
    leerInd2(r2, segCambios),
    leerInd3(r3, seg),
    leerInd4(r4, avisos),
    leerEncuestaIndicador(5, clave, r5, pat5, avisos),
    leerEncuestaIndicador(6, clave, r6, pat6, avisos)
  ];

  let sumaPond = 0, pesoAplicable = 0;
  for (const ind of indicadores) {
    if (ind.aplica === true && typeof ind.resultado === 'number') {
      sumaPond += ind.resultado * ind.peso;
      pesoAplicable += ind.peso;
    }
  }
  const pendientes = indicadores.filter(i => i.aplica === null).map(i => `Ind. ${i.n}`);
  if (pendientes.length) avisos.push(`Total ponderado calculado sin ${pendientes.join(', ')} (pendiente de revisión/faltante).`);

  const global = {
    puntos: round2(sumaPond / 100),
    pesoAplicable,
    resultado: pesoAplicable > 0 ? round2(sumaPond / pesoAplicable) : null
  };

  console.log(JSON.stringify({ clave, seguimiento: seg, indicadores, global, avisos }, null, 2));
} catch (e) {
  console.error('ERROR: ' + e.message);
  process.exit(1);
}
