// Caché compartida de los correos de casos TT (Outlook). Se actualiza con correos.ps1 (ver correos.md).
//   node correos.js estado <dd/mm/aaaa> [dd/mm/aaaa] -> estado por caso, cambios de ID, CEC, anomalías de ID y pedidos de soporte en ese periodo
// Correo: { id, fecha "AAAA-MM-DD HH:MM", carpeta, de, deNombre, para[], asunto, respuesta, tipo, tt, relaciones[{tt,tipo,evidencia}], extracto }
const fs = require('fs');
const F = require('./fechas');
const E = require('./equipo');

const RUTA = process.env.MTTO_CORREOS || 'C:/Users/jorge/Dropbox/MTTO/ReportesMTTO/datos/correos_mtto.json';
const JORGE = ['jorgegalvez@igas.com.mx', 'jorgegalvez@imagensoft.com.mx'];
const CORREOS_EQUIPO = E.DATOS.equipo.map(p => p.correo.toLowerCase());
const esEquipo = c => CORREOS_EQUIPO.includes(c.de);
const esJorge = c => JORGE.includes(c.de);

const leer = () => {
  if (!fs.existsSync(RUTA)) throw new Error(`No existe la caché de correos (${RUTA}). Actualízala primero (correos.md).`);
  return JSON.parse(fs.readFileSync(RUTA, 'utf8').replace(/^\uFEFF/, ''));
};
const dia = c => F.deIso(c.fecha.slice(0, 10));
const resumen = c => ({ fecha: c.fecha, tipo: c.tipo, de: c.de, asunto: c.asunto });
const sinAcentos = s => String(s || '').normalize('NFD').replace(/\p{Mn}/gu, '').toLowerCase();
const RX_CANCELAR = /\b(cancelar|cancelen|cancele|cancelacion)\b[^.]{0,30}\b(caso|reporte|solicitud|fallo|cambio|ticket)\b/;
const RX_CERRAR = /\b(cerrar|cierren|cierre|dar por (cerrado|terminado))\b[^.]{0,20}\b(caso|reporte|ticket)\b/;

// Respuestas de soporte o del cliente (fuera del equipo y de Jorge) que piden cancelar o cerrar el caso.
// El TT va con su ID definitivo aunque el correo venga en el hilo del ID de soporte.
function pedidos(lista, todos = lista) {
  const definitivo = new Map(todos.flatMap(c => (c.relaciones || []).filter(r => r.tipo === 'soporte').map(r => [r.tt, c.tt])));
  const asignado = new Map(todos.filter(c => c.tipo === 'asignacion' && !c.respuesta).map(c => [c.tt, c.para || []]));
  return lista.filter(c => c.respuesta && !esEquipo(c) && !esJorge(c)).flatMap(c => {
    const x = sinAcentos(c.extracto);
    const pide = RX_CANCELAR.test(x) ? 'cancelar' : RX_CERRAR.test(x) ? 'cerrar' : null;
    if (!pide) return [];
    const tt = definitivo.get(c.tt) || c.tt;
    const dev = (asignado.get(tt) || []).find(p => CORREOS_EQUIPO.includes(p)) || null;
    // Atendido: correo CEC o RSP propio del caso (con cualquiera de sus dos ID) posterior al pedido
    const cierre = todos.find(x => !x.respuesta && ['cec', 'rsp'].includes(x.tipo) && [tt, c.tt].includes(x.tt) && x.fecha >= c.fecha);
    return [{ tt, soporte: tt !== c.tt ? c.tt : null, pide, fecha: c.fecha, de: c.de, deNombre: c.deNombre, asunto: c.asunto,
      texto: c.extracto, desarrollador: dev, alDesarrollador: !!dev && (c.para || []).includes(dev), atendido: cierre ? resumen(cierre) : null }];
  });
}

// Correos de los TT con actividad entre desde y hasta (Date; hasta opcional)
function estado(desde, hasta) {
  const cache = leer();
  const enRango = cache.correos.filter(c => dia(c) >= desde && (!hasta || dia(c) <= hasta));
  const casos = {}, cambiosId = [], atiendeCon = [], anomalias = [];
  for (const c of enRango) {
    const k = casos[c.tt] = casos[c.tt] || { responsable: null, soporte: null, atiendeCon: null, correos: [], ultimo: null, sinRespuesta: false };
    k.correos.push({ ...resumen(c), respuesta: c.respuesta });
    for (const r of c.relaciones) {
      const base = { fecha: c.fecha, asunto: c.asunto };
      if (r.tipo === 'soporte') { k.soporte = r.tt; cambiosId.push({ antes: r.tt, nuevo: c.tt, ...base, fuente: 'correo' }); }
      else if (r.tipo === 'atiende-con') { k.atiendeCon = r.tt; atiendeCon.push({ tt: c.tt, con: r.tt, ...base, evidencia: r.evidencia }); }
      else if (r.tipo === 'anomalia') anomalias.push({ tt: c.tt, otro: r.tt, ...base, evidencia: r.evidencia });
    }
    // Responsable: el colaborador que recibe la asignación o el que entrega
    const dueno = c.tipo === 'asignacion' && !c.respuesta ? c.para.map(p => E.DATOS.equipo.find(e => e.correo.toLowerCase() === p)).find(Boolean)
      : c.tipo === 'entrega' && esEquipo(c) ? E.DATOS.equipo.find(e => e.correo.toLowerCase() === c.de) : null;
    if (dueno) k.responsable = dueno.nombre;
    if (!c.respuesta && (esEquipo(c) || esJorge(c))) k.ultimo = resumen(c);
  }
  // Sin respuesta: tras el último entrega/estatus del equipo no hay un correo de alguien ajeno al equipo y a Jorge
  // ni un rsp/cec/ldp propio (no respuesta) del equipo o de Jorge
  for (const [tt, k] of Object.entries(casos)) {
    const propios = enRango.filter(c => c.tt === tt);
    const i = propios.map((c, j) => ['entrega', 'estatus'].includes(c.tipo) && esEquipo(c) ? j : -1).reduce((a, b) => Math.max(a, b), -1);
    k.sinRespuesta = i >= 0 && !propios.slice(i + 1).some(c => (!esEquipo(c) && !esJorge(c)) || (!c.respuesta && ['rsp', 'cec', 'ldp'].includes(c.tipo)));
  }
  return { rango: { desde: F.iso(desde), hasta: F.iso(hasta || F.hoy()), cache: { desde: cache.desde, actualizado: cache.actualizado } },
    casos, cambiosId, atiendeCon, anomalias, pedidos: pedidos(enRango, cache.correos) };
}

module.exports = { RUTA, leer, estado, pedidos };

if (require.main === module) {
  try {
    const [cmd, ...args] = process.argv.slice(2);
    if (cmd !== 'estado' || !args[0]) throw new Error('Uso: node correos.js estado <desde dd/mm/aaaa> [hasta dd/mm/aaaa]');
    const fechaArg = v => v ? F.leerFecha(v).dia : null;
    console.log(JSON.stringify(estado(fechaArg(args[0]), fechaArg(args[1])), null, 1));
  } catch (e) {
    console.error('ERROR: ' + e.message);
    process.exit(1);
  }
}
