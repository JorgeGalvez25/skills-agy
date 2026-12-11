---
name: rcalidad
description: 'Genera los reportes mensuales de los indicadores 2 y 3 del Departamento de Mantenimiento — "Tasa de éxito de cambios liberados" y "Resolución definitiva de fallos" — a partir de los eventos LDP (antes LIBERADO) / REABIERTO / ORIGEN del canal de Slack #mtto y de la relación de fallos de /rfallos. Por omisión reporta el mes anterior, o cualquier mes YYYYMM indicado (los casos de ese mes, con 30 días de seguimiento), y se ejecuta al mes siguiente. Crea MMYYYY_TasaExitoCambios.xlsx y MMYYYY_ResolucionDefinitivaFallos.xlsx. Usar cuando digan "/rcalidad", "/rcalidad YYYYMM", "indicadores 2 y 3", "tasa de éxito de cambios", "resolución definitiva de fallos" o "reaperturas del mes".'
argument-hint: [YYYYMM]
---

# Indicadores 2 y 3 — Calidad de entregas (/rcalidad [YYYYMM])

Generas la evidencia mensual de dos indicadores del jefe de Mantenimiento (Jorge Gálvez):

| # | Indicador | Peso | Fórmula | Matriz |
|---|---|---|---|---|
| 2 | Tasa de éxito de cambios liberados | 15% | Cambios sin fallo atribuible ÷ cambios entregados en el mes × 100 | EXCELENTE ≥ 98% · BUENO 95–97.99% · REGULAR 90–94.99% · NO ACEPTABLE < 90% |
| 3 | Resolución definitiva de fallos | 25% | Fallos sin reapertura ni recurrencia ÷ fallos cerrados × 100 | EXCELENTE ≥ 97% · BUENO 93–96.99% · REGULAR 85–92.99% · NO ACEPTABLE < 85% |

Los Excel los crea **siempre** `scripts/generar.js`. Tu trabajo es: leer el canal, convertir los mensajes en eventos con `scripts/eventos.js`,
resolver dudas con el usuario, ejecutar el generador, verificar y reportar.

**Carpeta de la skill** (`$SK`): `C:\Users\jorge\.gemini\config\skills\rcalidad`. Scripts en `$SK\scripts` con sus dependencias (`xlsx`, `exceljs`).
**Carpeta raíz** (`$RAIZ`): `C:\Users\jorge\Dropbox\MTTO\Reportes Mensuales\Indicadores`.
Los scripts se ejecutan con `node` desde la herramienta `run_command` con rutas absolutas. Los JSON de trabajo van en el scratchpad, nunca en la carpeta del mes.

## Reglas que no se negocian

1. **Argumento:** `YYYYMM` opcional = mes que se reporta y se evalúa (misma carpeta que `/rfallos`). Si no se indica, toma el **mes anterior al actual** (p. ej. en octubre, `/rcalidad` evalúa septiembre `202609`). Solo pregunta si se dio un valor con formato distinto a `YYYYMM`.
2. **Ventana de seguimiento:** **10 días naturales** para cambios desde su fecha de entrega a soporte/cliente (sin esperar a LDP; el principal evaluador es el cliente) y **30 días naturales** para fallos desde su fecha real de respuesta, inclusive, cortadas a la fecha de ejecución. Si algún seguimiento está parcial, la fecha de corte se informa solo en el chat, no en el Excel.
3. **Fuente:** los eventos del canal #mtto (formato de `GUIA_CANAL.md`) y la relación de `/rfallos` del mismo mes. Nunca inventes un evento. Lo que no está registrado no cuenta, salvo que el usuario lo confirme en el chat.
4. **Sin reacciones de validación:** todo evento bien escrito cuenta. Las dudas (ver paso 4) se resuelven preguntando al usuario antes de generar.
5. **No crees carpetas ni sobrescribas.** Si la carpeta del mes no existe o las salidas ya existen, pregunta. Usa `--sobrescribir` solo con autorización explícita.
6. **Integridad:** no quites eventos para mejorar el resultado. Un evento se descarta solo si el usuario lo decide (p. ej. es una solicitud nueva y no un defecto) y debe mencionarse en la entrega.
7. No modifiques los scripts para un mes en particular. Español con acentos; fechas `dd/mm/aaaa`.

## Definiciones

- **Cambio evaluable (ind. 2):** un TT de tipo CAMBIO o MEJORA del equipo de Mantenimiento **entregado a soporte/cliente en el mes** (no se espera hasta la LDP; el principal evaluador es el cliente). Fecha base = fecha de entrega (la más temprana verificada entre correo de entrega, `cf_1104` de VTiger o primer `ENT` en standup de `#mtto`). Un TT = un cambio; si hay varias entregas se usa la primera del mes.
- **LDP de fallos y cambios** (`LDP TT##### | ...`): `eventos.js` los sigue leyendo para cruce y trazabilidad, pero el universo del ind. 2 ya no depende de `LDP` (ni el del ind. 3, que sale de `/rfallos`).
- **Fallo evaluable (ind. 3):** cada caso del detalle de `$RAIZ\YYYYMM\MMYYYY_RelacionFallosAtendidos.xlsx` (salida de `/rfallos`, ya sin cancelados). Fecha base = "Fecha real de respuesta".
- **Incidencia:** con una basta para que el caso quede en "No".
  - **Cambios (10 días naturales desde la entrega):** si dentro de los 10 días naturales posteriores a la fecha de entrega no se recibe ningún reporte de fallo, reapertura ni se atiende en los standups alguna situación de fallo de ese cambio (`REABIERTO`, `ORIGEN` o regreso a revisión/desarrollo por fallo), el cambio se considera **limpio ("Sí")**.
  - **Fallos (30 días naturales desde la fecha real de respuesta):** un `REABIERTO` del mismo TT o un `ORIGEN TT_nuevo <- TT_evaluado` dentro de los 30 días posteriores.
- `ORIGEN` sirve para ambos indicadores: si el TT anterior es un cambio, cuenta en el 2; si es un fallo, en el 3.

## Paso 1 — Preparar

```powershell
node "C:\Users\jorge\.gemini\config\skills\rcalidad\scripts\preparar.js" [YYYYMM]
```

Devuelve `mes`, `periodo`, `finSeguimiento`, `corte`, `seguimientoCompleto`, `slack` (canal y fechas `after`/`before` para buscar),
`salidas` (y si existen), `fallos` (universo del ind. 3) y `avisos`.

- `ERROR:` → muéstralo y detente.
- `seguimientoCompleto: false` es lo normal (se ejecuta a inicios del mes siguiente): menciónalo en la entrega con la fecha de corte; no hace falta preguntar.
- Sin relación de `/rfallos` del mes → propón correr primero `/rfallos YYYYMM` (ya no necesita la exportación manual: la arma desde VTiger). Si eso no es posible (meses anteriores a 202609), ve a **Transición**.

## Delegación (ahorro de tokens)

Las búsquedas en Slack son lo que más tokens consume y no requieren criterio fino: **delégalas**; tú conservas las decisiones (paso 4), la generación y la entrega.

| Tarea | Subagente (`invoke_subagent`) | Devuelve |
|---|---|---|
| Paso 2: búsquedas de eventos y `mensajes.json` | `TypeName: "self"`, `Role: "Buscador de Eventos Slack"`, `Model: "flash"` | Ruta del archivo, mensajes por palabra clave, truncados que no pudo completar |
| Paso 3: barrido de control | `TypeName: "self"`, `Role: "Barrido de Control Slack"`, `Model: "pro"`; si son más de 25 TT, divídelos en lotes de ~15 y lanza los agentes **en paralelo** | Solo los sospechosos: TT, fecha, autor, cita textual (≤ 2 líneas) y ts; más la lista de TT revisados sin hallazgo (solo IDs) |

Pásale a cada subagente el texto completo de su paso, los datos de `preparar.js` que necesita (`slack.*`, lista de TT con su fecha base) y la ruta del scratchpad.
Lanza el subagente del paso 2 en cuanto tengas la salida del paso 1. El del paso 3 necesita la lista de cambios del mes (sale de `datos.json`).
Verifica tú cada sospechoso antes de preguntarle a Jorge (lee su ts con: `node "C:\Users\jorge\.gemini\config\scripts\slack.js" replies C02CGD1D9NX <ts> "<scratchpad>\msg.json"`). Nunca descartes un evento etiquetado por lo que diga un subagente.

## Paso 2 — Leer los eventos del canal [subagente]

Canal **#mtto**, privado, ID `C02CGD1D9NX`. Ejecuta con `run_command` el helper de Slack **cuatro veces**, una por palabra clave:
`node "C:\Users\jorge\.gemini\config\scripts\slack.js" search "<clave> in:<#C02CGD1D9NX> after:<fecha> before:<slack.before>" "<scratchpad>\<clave>.json"`

- Palabras clave: `LDP`, luego `LIBERADO` (eventos publicados antes del 09/10/2026), `REABIERTO` y `ORIGEN`.
- `after:<slack.after>` para LDP y LIBERADO; para REABIERTO y ORIGEN usa `after:<slack.afterIncidencias>` (desde que existen los eventos), porque las de un cambio pueden ser de meses anteriores a su LDP.
- El helper pagina hasta agotar resultados y los deja en orden cronológico (más antiguo primero), con el texto completo de cada mensaje.
- Las guías de registro son los mensajes del 07/10/2026 (ts `1791397394.905699`, fijado) y del 02/11/2026 (ts `1793644437.922729`); sus ejemplos no son eventos. Si aparecen en los resultados, ignóralos.
- La búsqueda de `LDP` también trae standups ("en espera de LDP", `TT#####: LDP`). `eventos.js` solo toma las líneas que **empiezan** con la clave; el resto se ignora.

Si el helper de Slack falla por el token (p. ej. error de autenticación o token expirado no renovable), avisa al usuario y detente.
Si algún texto aparece truncado, léelo completo con `node "C:\Users\jorge\.gemini\config\scripts\slack.js" replies C02CGD1D9NX <ts> "<scratchpad>\msg.json"` (devuelve el mensaje aunque no tenga hilo; si es una respuesta en hilo, usa el `ts` del mensaje padre).

Guarda **todos** los mensajes encontrados, tal cual, en `<scratchpad>/mensajes.json`:

```json
[{"ts":"1791234567.000100","autor":"Saulo Lopez","texto":"LDP TT106586 | CAMBIO | Petroservicios | 09/10/2026"}]
```

Después (tú, con el archivo que escribió el subagente):

```powershell
node "C:\Users\jorge\.gemini\config\skills\rcalidad\scripts\eventos.js" "<scratchpad>/mensajes.json" > "<scratchpad>/datos.json"
```

Devuelve `cambios`, `fallosLdp`, `reaperturas`, `origenes`, `noLeidos` (líneas con la palabra clave mal escritas) y `avisos`.

## Paso 3 — Barrido de control (menciones sin etiqueta) [subagente]

Para detectar reaperturas o situaciones de fallo no etiquetadas, busca cada TT evaluado (fallos del paso 1 y cambios entregados en el mes) en el canal:
`node "C:\Users\jorge\.gemini\config\scripts\slack.js" search "TT###### in:<#C02CGD1D9NX> after:<día anterior a su fecha base> before:<fecha base + 31 días>" "<scratchpad>\TT######.json"` (para los cambios basta `before:<fecha base + 11 días>`).

Márcalo como **sospechoso** solo si una mención **posterior a la fecha base** (dentro de los 10 días naturales para cambios o 30 días naturales para fallos) indica un reporte de fallo, reapertura o atención de falla del caso
("reabre", "regresó", "otra vez", "de nuevo", "nuevamente", "persiste", "sigue fallando", "no quedó", "lo rechazaron", "volvió a", o en cambios un regreso a revisión/desarrollo por un fallo reportado tras la entrega).
Que el TT siga en los standups como "Entregado, en espera de respuesta", "Piloto", "RSP" o "CEC" **no** es incidencia.
En fallos, pasar de Entregado a revisión no es reapertura (antes del 16/10/2026 sí contaba); sí lo es pasar de RSP, CEC o Cancelado a revisión o desarrollo. Que pase de RSP a `REVPR` (observaciones al PR) o que el tester encuentre algo durante pruebas (SDP/tester/integración) **no** cuenta como incidencia. Los apoyos a soporte (tipo `AP`) nunca cuentan.

## Paso 3b — Contrastar con VTiger

Credenciales en `C:\Users\jorge\.mtto\vtiger.json`; nunca las muestres. Si VTiger falla, avisa y sigue sin él.

1. **Tipo y comentarios** de todos los TT evaluados (cambios de `datos.json`, `fallosLdp`, `origenes` y sospechosos del paso 3):
   ```powershell
   node "C:\Users\jorge\.gemini\config\skills\mtto-comun\vtiger.js" casos TT##### TT##### ...
   ```
   El `tipo` de VTiger decide si un LDP es de cambio o de fallo: si coincide con el evento, no preguntes; si no coincide, pregúntalo en el paso 4 citando VTiger.
   Para cada sospechoso, lee los comentarios con `vtiger.js caso TT#####`: un comentario de soporte o del cliente que diga que el problema regresó es evidencia, y uno que diga que es una solicitud nueva la descarta. Cítalo en la pregunta.
2. **Cambios entregados en el mes (universo del ind. 2):** consulta en VTiger los cambios entregados en el mes (`cf_1104`) y crúzalos con los standups (`canal.js estado`) y correos de entrega (`correos_mtto.json`):
   ```powershell
   node "C:\Users\jorge\.gemini\config\skills\mtto-comun\vtiger.js" query "SELECT ticket_no,ticket_title,cf_867,cf_1086,cf_1104 FROM HelpDesk WHERE cf_751='Proyectos' AND cf_867='Cambio' AND cf_1104>='AAAA-MM-01' AND cf_1104<='AAAA-MM-<último día>'"
   ```
   Filtra solo cambios asignados al equipo de Mantenimiento (`vtiger.js casos ...`) que tengan entrega real en el mes (correo de entrega o `ENT`/`PIL`/`RSP` en `#mtto`; descarta fechas `cf_1104` de cargas masivas sin entrega real). Con esos casos arma `datos.cambios` (`[{tt, tipo, cliente, fecha}]`) usando la fecha de entrega (en `dd/mm/aaaa`).

## Criterios de decisión

| Situación | Decisión automática | Se pregunta solo si... |
|---|---|---|
| Cambio con `cf_1104` en el mes por carga masiva en VTiger, sin correo de entrega ni `ENT` en `#mtto` en el mes (o de otro departamento) | **No se agrega.** Se menciona en la entrega si conviene aclarar por qué no entró (ej. TT104769 en 202611). | Solo si hay duda razonable de que sí se entregó ese mes. |
| Cambio entregado en el mes (`cf_1104` + correo de entrega o `ENT` en `#mtto`), aunque no tenga `LDP` ni `RSP` todavía | **Sí se agrega** con su fecha de entrega y seguimiento de 10 días naturales (criterio de Jorge del 11/12/2026). | Nunca. |
| Cambio entregado en el mes con 10 días naturales sin reporte de fallo ni atención de falla en los standups | Se considera **limpio ("Sí")**. | Nunca. |
| `ORIGEN` cuya causa dice "solicitud nueva", "requerimiento nuevo", "alcance" o "mejora" | Se pregunta, citando la causa. | Siempre. |
| Sospechoso del barrido sin evidencia en los comentarios de VTiger | No se agrega. Se informa como "mención sin evidencia". | Solo si el texto dice de forma explícita "reabre", "regresó" o "no quedó" **y** es posterior a la fecha base. |

## Paso 4 — Resolver dudas con el usuario (ask_question, varias por llamada)

Pregunta antes de generar sobre:
- cada línea de `noLeidos` (qué quiso decir; corrige el evento en `datos.json` solo con su respuesta);
- cada sospechoso del paso 3 (¿se agrega como REABIERTO/ORIGEN?);
- `ORIGEN` cuya causa parezca un problema distinto o una solicitud nueva (la guía dice que eso no es reincidencia);
- `LDP` (o `LIBERADO`) de CAMBIO o MEJORA de un TT que también está en la relación de fallos (¿es cambio o corrección de fallo?), salvo que VTiger ya lo resuelva (paso 3b);
- cambios liberados en VTiger sin `LDP` (paso 3b).

Si el usuario confirma un evento no etiquetado, agrégalo a `datos.json` con `"autor": "confirmado por Jorge"`.
Los comentarios generales (transición, eventos confirmados, baja muestra) se informan solo en el chat; los reportes no llevan observaciones.

## Paso 5 — Generar

```powershell
node "C:\Users\jorge\.gemini\config\skills\rcalidad\scripts\generar.js" [YYYYMM] "<scratchpad>/datos.json"
```

(`--sobrescribir` solo con autorización; `--solo-cambios` regenera únicamente el Excel de cambios.) Crea en `$RAIZ\YYYYMM`:

- **`MMYYYY_TasaExitoCambios.xlsx`** — detalle `Caso | Tipo | Cliente | Fecha de entrega | Fin de seguimiento (=D+10) | Incidencia atribuible | Fecha de incidencia | Sin fallo (=IF(F="","Sí","No"))`, y debajo el resumen: periodo evaluado, cambios evaluables, sin fallo, tasa de éxito y clasificación (fórmulas).
- **`MMYYYY_ResolucionDefinitivaFallos.xlsx`** — detalle `Título | Criticidad | Fecha real de respuesta | Fin de seguimiento | Reapertura o recurrencia | Fecha | Sin reapertura`, resumen por criticidad P1–P4 (`COUNTIF`/`COUNTIFS`), total, clasificación y periodo evaluado.

Ninguno lleva fecha de corte ni observaciones. Ambos usan el estilo de `/rfallos`: hoja `Worksheet`, horizontal, encabezados con relleno `#4F81BD` y texto blanco, fechas `dd/mm/yyyy`.
La consola devuelve un JSON con los resultados, los casos con incidencia, `cambiosFueraDePeriodo` y `eventosSinCasoEvaluado`.

## Paso 6 — Verificar

Vuelca ambos xlsx con `require('C:/Users/jorge/.gemini/config/skills/rcalidad/scripts/node_modules/xlsx')` y confirma que las filas de detalle y los totales coinciden con el JSON de salida.

## Paso 7 — Entregar (en el chat, breve)

1. Rutas de los dos archivos, periodo evaluado y fecha de corte (y que los casos de fin de mes tienen seguimiento parcial).
2. **Ind. 2:** X de N cambios sin fallo = P%, CLASIFICACIÓN; tabla de los que fallaron (TT, liberación, incidencia).
3. **Ind. 3:** X de N fallos sin reapertura = P%, CLASIFICACIÓN; tabla por criticidad y lista de reabiertos/recurrentes. Menciona los `fallosLdp` que no estén en la relación de `/rfallos`.
4. Eventos descartados o confirmados en el chat, `noLeidos` sin resolver, `eventosSinCasoEvaluado` y `cambiosFueraDePeriodo`.
5. Si hubo mensajes mal escritos, sugiere un recordatorio para el equipo citando `GUIA_CANAL.md` (no lo envíes sin autorización).

## Transición (reportes 202609 y anteriores)

El formato de eventos empezó a usarse el 07/10/2026 (con LIBERADO; desde el 09/10/2026, LDP); septiembre no tiene mensajes de eventos. Para meses sin eventos registrados haz lo posible y márcalo:
- **Universo de fallos** sin relación de `/rfallos`: arma `"fallos"` en `datos.json` (`[{tt, titulo, criticidad, fecha}]`) con los archivos del mes
  (`*RelacionFallosAtendidos_NoUrgentes.xlsx` y `*_Urgentes.docx`); criticidad `"S/C"` si no existe.
- **Universo de cambios:** reconstrúyelo con los TT de cambio/mejora del informe de encuestas de cambios del mes y los standups (entregas, CEC). Confirma la lista y las fechas con el usuario.
- Haz el barrido del paso 3 para todos y confirma cada sospechoso.
- En la entrega del chat aclara que es periodo de transición y qué eventos se reconstruyeron o confirmaron.
