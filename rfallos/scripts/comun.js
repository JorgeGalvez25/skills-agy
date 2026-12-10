// Utilidades compartidas por extraer.js y generar.js
const fs = require('fs');
const path = require('path');
const XLSX = require('xlsx');
const { fallosAtendidos } = require(path.join(__dirname, '..', '..', 'mtto-comun', 'vtiger'));

// RFALLOS_RAIZ permite apuntar a otra carpeta (pruebas)
const RAIZ = process.env.RFALLOS_RAIZ || 'C:/Users/jorge/Dropbox/MTTO/Reportes Mensuales/Indicadores';
const OBJETIVOS = { P1: 2, P2: 4, P3: 8, P4: 12 };

// Mes anterior al actual en formato YYYYMM
function mesAnterior(hoy = new Date()) {
  const d = new Date(hoy.getFullYear(), hoy.getMonth() - 1, 1);
  return `${d.getFullYear()}${String(d.getMonth() + 1).padStart(2, '0')}`;
}

// Valida YYYYMM (si se omite, toma el mes anterior) y arma rutas de la carpeta del mes
function rutasMes(clave) {
  const c = clave || mesAnterior();
  if (!/^\d{6}$/.test(c)) throw new Error(`Clave inválida "${c}". Formato esperado: YYYYMM (ej. 202609).`);
  const anio = c.slice(0, 4), mes = c.slice(4);
  if (+mes < 1 || +mes > 12) throw new Error(`Mes inválido en "${c}".`);
  const carpeta = path.join(RAIZ, c);
  if (!fs.existsSync(carpeta)) throw new Error(`No existe la carpeta ${carpeta}.`);
  const prefijo = mes + anio;
  const salida = path.join(carpeta, `${prefijo}_RelacionFallosAtendidos.xlsx`);
  return { clave: c, anio: +anio, mes: +mes, carpeta, prefijo, salida };
}

// Separa argumentos posicionales y banderas (--sobrescribir, --archivo [ruta])
function parsearArgs(argv) {
  const pos = [];
  let sobrescribir = false, archivo;
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === '--sobrescribir') sobrescribir = true;
    else if (argv[i] === '--archivo') {
      archivo = (argv[i + 1] && !argv[i + 1].startsWith('--')) ? argv[++i] : '';
    } else pos.push(argv[i]);
  }
  return { pos, sobrescribir, archivo };
}

// Fecha VTiger "dd-mm-aaaa[ hh:mm:ss]" o serial de Excel → Date UTC a medianoche
function fecha(v) {
  if (v === null || v === undefined || v === '') return null;
  if (typeof v === 'number') { const d = XLSX.SSF.parse_date_code(v); return new Date(Date.UTC(d.y, d.m - 1, d.d)); }
  const m = String(v).trim().match(/^(\d{1,2})[-/](\d{1,2})[-/](\d{4})/);
  if (!m) throw new Error(`Fecha no reconocida: "${v}"`);
  return new Date(Date.UTC(+m[3], +m[2] - 1, +m[1]));
}

const NOMBRES = {
  id: 'Id Caso', titulo: 'Título', tipo: 'Tipo', estatus: 'Estatus fallo',
  asignacion: 'Asignación de caso', respuesta: 'Fecha real de respuesta'
};

function normalizarFilas(filas, origen) {
  if (!filas.length) throw new Error(`${origen} no tiene casos para ese mes.`);
  const faltan = Object.values(NOMBRES).filter(n => !(n in filas[0]));
  if (faltan.length) throw new Error(`Faltan columnas en ${origen}: ${faltan.join(', ')}`);
  return filas.filter(f => f[NOMBRES.id]).map(f => ({
    id: String(f[NOMBRES.id]).trim(),
    titulo: String(f[NOMBRES.titulo] || '').trim(),
    tipo: f[NOMBRES.tipo],
    estatus: f[NOMBRES.estatus],
    asignacion: fecha(f[NOMBRES.asignacion]),
    respuesta: fecha(f[NOMBRES.respuesta])
  }));
}

function buscarArchivoManual(r, rutaExplicita) {
  if (rutaExplicita) {
    if (!fs.existsSync(rutaExplicita)) throw new Error(`No existe el archivo ${rutaExplicita}.`);
    return rutaExplicita;
  }
  const candidatos = fs.readdirSync(r.carpeta).filter(f =>
    /RelacionFallosAtendidos/i.test(f) && /\.(xls|xlsx|csv)$/i.test(f) && !f.startsWith('~$') &&
    path.join(r.carpeta, f) !== r.salida);
  const preferido = candidatos.find(f => f.toLowerCase() === `${r.prefijo}_relacionfallosatendidos.xls`);
  const entrada = preferido || (candidatos.length === 1 ? candidatos[0] : null);
  if (!entrada) throw new Error(candidatos.length
    ? `Hay varios archivos de casos en ${r.carpeta}: ${candidatos.join(', ')}. Indica cuál usar.`
    : `No se encontró una exportación de VTiger (*RelacionFallosAtendidos*.xls) en ${r.carpeta}.`);
  return path.join(r.carpeta, entrada);
}

// Obtiene los casos directo de VTiger por omisión, o desde archivo si se indicó --archivo
async function obtenerCasos(r, opcionArchivo) {
  if (opcionArchivo !== undefined) {
    const archivo = buscarArchivoManual(r, opcionArchivo || null);
    const wb = XLSX.readFile(archivo);
    const filas = XLSX.utils.sheet_to_json(wb.Sheets[wb.SheetNames[0]], { raw: true, defval: null });
    return { fuente: archivo, casos: normalizarFilas(filas, 'La exportación') };
  }
  const filas = await fallosAtendidos(r.clave);
  return { fuente: 'vtiger', casos: normalizarFilas(filas, 'VTiger') };
}

// Días de descanso obligatorio en México (LFT art. 74): los mismos para todas las skills (mtto-comun/fechas.js)
const { feriadosEntre } = require(path.join(__dirname, '..', '..', 'mtto-comun', 'fechas'));

// Equivalente a NETWORKDAYS (inclusivo en ambos extremos)
function diasHabiles(a, b, fer) {
  const set = new Set(fer.map(f => f.getTime()));
  let n = 0;
  for (let t = a.getTime(); t <= b.getTime(); t += 864e5) {
    const w = new Date(t).getUTCDay();
    if (w !== 0 && w !== 6 && !set.has(t)) n++;
  }
  return n;
}

const dmy = d => d ? `${String(d.getUTCDate()).padStart(2, '0')}/${String(d.getUTCMonth() + 1).padStart(2, '0')}/${d.getUTCFullYear()}` : null;
const esCancelado = c => String(c.estatus || '').trim().toLowerCase() === 'cancelado';

module.exports = { RAIZ, OBJETIVOS, mesAnterior, rutasMes, parsearArgs, obtenerCasos, feriadosEntre, diasHabiles, dmy, esCancelado };
