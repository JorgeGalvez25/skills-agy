// Uso: node extraer.js [YYYYMM] [--archivo [ruta]]
// Obtiene los casos del mes (por omisión el mes anterior, directo de VTiger) en JSON para asignarles criticidad.
const fs = require('fs');
const { rutasMes, parsearArgs, obtenerCasos, dmy, esCancelado } = require('./comun');

(async () => {
  const { pos, archivo } = parsearArgs(process.argv.slice(2));
  const r = rutasMes(pos[0]);
  const { fuente, casos } = await obtenerCasos(r, archivo);
  const enMes = d => d && d.getUTCFullYear() === r.anio && d.getUTCMonth() + 1 === r.mes;
  const avisos = [];
  for (const c of casos) {
    if (!c.asignacion) avisos.push(`${c.id}: sin fecha de asignación`);
    if (!c.respuesta) avisos.push(`${c.id}: sin fecha real de respuesta`);
    else if (!enMes(c.respuesta)) avisos.push(`${c.id}: fecha real de respuesta ${dmy(c.respuesta)} fuera del mes`);
    if (c.asignacion && c.respuesta && c.respuesta < c.asignacion) avisos.push(`${c.id}: respuesta anterior a la asignación`);
  }
  const ids = casos.map(c => c.id);
  ids.filter((x, i) => ids.indexOf(x) !== i).forEach(x => avisos.push(`${x}: caso duplicado`));
  console.log(JSON.stringify({
    clave: r.clave,
    fuente,
    salida: r.salida,
    salidaExiste: fs.existsSync(r.salida),
    evaluables: casos.filter(c => !esCancelado(c)).map(c => ({ id: c.id, tipo: c.tipo, estatus: c.estatus, asignacion: dmy(c.asignacion), respuesta: dmy(c.respuesta), titulo: c.titulo })),
    cancelados: casos.filter(esCancelado).map(c => ({ id: c.id, titulo: c.titulo })),
    avisos
  }, null, 2));
})().catch(e => {
  console.error('ERROR: ' + e.message);
  process.exit(1);
});
