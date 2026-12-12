---
name: rindicadores
description: Genera en un solo paso todos los reportes mensuales de indicadores del Departamento de Mantenimiento (los 6 reportes y sus PDF) para el mes anterior por omisión o para cualquier mes YYYYMM indicado, y soporta el modo "cierre" al vencer el seguimiento de 30 días. Crea la carpeta YYYYMM si no existe, extrae de Outlook los 3 reportes de Calidad y Procesos (indicadores 4, 5 y 6), orquesta /rfallos (indicador 1), /rcalidad (indicadores 2 y 3) y /rpdf (cuando estén los 6 reportes), calcula el resumen ponderado con resumen.js y guarda el estado en .rindicadores.json. Usar cuando digan "/rindicadores", "/rindicadores YYYYMM", "/rindicadores YYYYMM cierre", "genera los indicadores del mes", "reportes mensuales de indicadores", "todos los indicadores del mes" o "cierre mensual de indicadores".
argument-hint: "[YYYYMM] [cierre]"
---

# Reportes mensuales de indicadores (/rindicadores [YYYYMM] [cierre])

Orquestas de principio a fin la generación de los **6 reportes mensuales de indicadores** del Departamento de Mantenimiento, sus **PDF** y el **resumen ponderado**, usando los scripts de `/rindicadores`, `/rfallos`, `/rcalidad` y `/rpdf`.

| # | Indicador | Peso | Fuente | Evidencia en `YYYYMM\` |
|---|---|---|---|---|
| 1 | Cumplimiento de atención de fallos según criticidad | 30% | `/rfallos` (VTiger) | `MMYYYY_RelacionFallosAtendidos.xlsx` |
| 2 | Tasa de éxito de cambios liberados | 15% | `/rcalidad` (Slack `#mtto` + VTiger) | `MMYYYY_TasaExitoCambios.xlsx` |
| 3 | Resolución definitiva de fallos | 25% | `/rcalidad` (Slack `#mtto` + Ind. 1) | `MMYYYY_ResolucionDefinitivaFallos.xlsx` |
| 4 | Cumplimiento con políticas y procesos | 10% | Correo `CUMPLIMIENTO A PROCESOS MANTENIMIENTO: <MES> <AÑO>` | `CumplimientoPoliticasyProcesos.docx` (o adjunto) |
| 5 | Satisfacción de clientes en fallos entregados | 10% | Correo `REPORTE MENSUAL CASOS FALLOS: <MES> <AÑO>` | Adjunto `MMYYYY_Resultados Encuestas_Casos Fallos_<Mes>.xlsx` (o `.docx`) |
| 6 | Satisfacción de clientes en cambios y mejoras | 10% | Correo `INFORME RESULTADOS ENCUESTA CAMBIOS: <MES> <AÑO>` | Adjunto `.xlsx` si hubo entregas, o `MMYYYY_Resultados Encuestas_Cambios_<Mes>.docx` |

**Carpeta de la skill** (`$SK`): `C:\Users\jorge\.gemini\config\skills\rindicadores`.
**Carpeta raíz de indicadores** (`$RAIZ`): `C:\Users\jorge\Dropbox\MTTO\Reportes Mensuales\Indicadores`.

## Reglas que no se negocian

1. **Argumento:** `YYYYMM` opcional (por omisión el **mes anterior** al actual) y palabra clave opcional `cierre`. Si `YYYYMM` tiene formato inválido, pregunta y detente.
2. **Solo abre otros SKILL en excepciones:** este documento contiene el flujo completo para una corrida normal. Abre `rfallos/SKILL.md`, `rcalidad/SKILL.md` o `rpdf/SKILL.md` únicamente si ocurre un `ERROR:`, un mes de transición (`≤ 202609`) o un formato inesperado.
3. **No sobrescribas sin autorización:** si algún reporte ya existe, informa cuáles existen y pregunta antes de usar `-Sobrescribir` o `--sobrescribir`.
4. **Usa siempre los scripts oficiales:** no crees reportes a mano ni modifiques scripts para un mes particular.
5. **PDF automático solo con los 6 reportes completos:** corre `rpdf.ps1` únicamente cuando haya 6 reportes (`.xlsx`/`.docx`, excluyendo `~$*`) en `$RAIZ\YYYYMM`.
6. **Total ponderado (reparto proporcional):** cuando uno o más indicadores no aplican, su peso se reparte proporcionalmente entre los que sí aplican: `Σ (resultado × peso) ÷ Σ pesos aplicables` (regla confirmada por Jorge el 11/12/2026). Lo calcula `resumen.js`; no lo calcules a mano.
7. **Integridad:** nunca ajustes criticidades ni descartes incidencias para mejorar porcentajes. Español con acentos y fechas `dd/mm/aaaa`.

## Delegación y control de contexto

El trabajo pesado se manda a subagentes; la sesión principal conserva solo las decisiones y los resultados.

| Tarea | A quién | Qué devuelve |
|---|---|---|
| Correos de Outlook (Paso 1) | Sesión principal (un solo comando) | El JSON del script |
| Criticidades P1–P4 (Paso 2) | Sesión principal (requiere criterio) | `<scratchpad>/criticidades.json` |
| Búsqueda de eventos en Slack (Paso 3) | Subagente (`invoke_subagent`, `TypeName: "self"`, `Model: "flash"`) | Ruta de `<scratchpad>/mensajes.json` y conteo por palabra clave |
| Barrido de control por TT (Paso 3) | Subagente (`invoke_subagent`, `TypeName: "self"`, `Model: "pro"`), en lotes de ~15 TT **en paralelo** | Solo los sospechosos (TT, fecha, autor, cita ≤ 2 líneas y `ts`) + IDs sin hallazgo |
| Consulta a VTiger de cambios entregados (Paso 3) | Sesión principal | Lista de TT entregados en el mes (`cf_1104`, estatus y asignado) |
| Verificación de los `.xlsx` (Paso 4) | Sesión principal con `verificar.js` | JSON corto (`ok`, conteos, `errores`) |
| Revisión visual de PNG de Excel (Paso 4) | Subagente (`invoke_subagent`, `TypeName: "self"`, `Model: "pro"`) | Solo páginas con problema y causa |

**La sesión principal no debe:**
- leer PNG con `read_file`, salvo las páginas que el subagente marque con problema;
- imprimir JSON completos (extrae solo los campos necesarios con `node -e`);
- repetir búsquedas en Slack que ya hizo un subagente (solo verifica cada sospechoso por su `ts` con `node "C:\Users\jorge\.gemini\config\scripts\slack.js" replies C02CGD1D9NX <ts> "<scratchpad>\msg.json"`; nunca descartes un evento etiquetado por lo que diga un subagente).

---

## Paso 0 — Arranque y aviso de cierre

1. Resuelve `YYYYMM` (si se omitió, mes anterior).
2. Revisa si existe `$RAIZ\YYYYMM\.rindicadores.json`.
3. **Si NO se pidió `cierre`:** revisa el mes anterior a `YYYYMM` (`prev = YYYYMM - 1`). Si existe `$RAIZ\<prev>\.rindicadores.json` con `seguimientoCompleto: false` y `hoy >= finSeguimiento`, propón en una sola pregunta (`ask_question`) hacer primero el cierre de `<prev>` antes de continuar con `YYYYMM`.
4. **Si se pidió `cierre` (`/rindicadores YYYYMM cierre`):**
   - Comprueba que `hoy >= finSeguimiento` y que ya existan `MMYYYY_TasaExitoCambios.xlsx` y `MMYYYY_ResolucionDefinitivaFallos.xlsx`. Si aún no vence `finSeguimiento`, avisa la fecha y detente.
   - Salta los Pasos 1 y 2. Ejecuta únicamente la parte de Slack y VTiger del Paso 3 con el corte actual.
   - Si no hay eventos nuevos respecto a lo ya reportado, informa que el resultado queda **definitivo** sin cambios, actualiza `seguimientoCompleto: true` y `corte` en `.rindicadores.json`, y **no regeneres** Excel ni PDF.
   - Si hay eventos nuevos, muéstralos y pide autorización **una sola vez** para regenerar ambos Excel de calidad con `--sobrescribir` y sus PDF (`rpdf.ps1`), luego ejecuta el Paso 5.

---

## Paso 1 — Correos de Calidad y Procesos (Indicadores 4, 5 y 6)

Ejecuta con `run_command` (omite `-Clave` si no se indicó mes; agrega `-Sobrescribir` solo con autorización; la cuenta de Outlook se configura con el parámetro `-Cuenta` del script):

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "C:\Users\jorge\.gemini\config\skills\rindicadores\scripts\correos-indicadores.ps1" [-Clave YYYYMM]
```

El script crea `$RAIZ\YYYYMM` si no existe, busca los 3 correos del mes en la cuenta de Outlook configurada en el script (parámetro `-Cuenta`), guarda los adjuntos `.xlsx` tal cual y convierte a `.docx` los correos sin adjunto. Devuelve JSON con `clave`, `mes`, `carpeta`, `carpetaCreada`, `faltantes` e `indicadores[]`.

- Si termina con `ERROR:` (p. ej. Outlook cerrado), pregunta con `ask_question` si continuar solo con los Ind. 1, 2 y 3 o esperar a abrir Outlook.
- Si `faltantes > 0`, anota qué correos faltan y continúa con los Pasos 2 y 3 (al final se omitirá `rpdf.ps1`).
- Si un archivo devolvió `estado: "existente"`, consérvalo salvo autorización de `-Sobrescribir`.

---

## Paso 2 — Indicador 1: Fallos atendidos (`/rfallos`, condensado)

1. **Extraer:**
   ```powershell
   node "C:/Users/jorge/.gemini/config/skills/rfallos/scripts/extraer.js" YYYYMM
   ```
   Devuelve `clave`, `salida`, `salidaExiste`, `evaluables[]` (`id`, `tipo`, `estatus`, `asignacion`, `respuesta`, `titulo`), `cancelados[]` y `avisos[]`.
   - Si `salidaExiste: true`, pregunta si se conserva (y salta al Paso 3) o se sobrescribe (`--sobrescribir`).
   - Si hay `ERROR:` o `avisos` graves (casos sin fecha), abre `rfallos/SKILL.md` y resuelve con el usuario.
2. **Clasificar criticidad P1–P4** por módulo y descripción del título (objetivos en días hábiles: **P1 = 2 · P2 = 4 · P3 = 8 · P4 = 12**; matriz: EXCELENTE ≥ 97%, BUENO ≥ 93%, REGULAR ≥ 85%, NO ACEPTABLE < 85%):
   - **P1:** impide vender, despachar, cambiar precios o facturar/timbrar en general; caída total.
   - **P2:** afectación importante con alternativa temporal (una sola isla/terminal, kiosco, transmisiones a terceros, impresión de tickets).
   - **P3:** reportes (por defecto P3), liquidaciones, inventarios, CxC, saldos, migraciones, "Apoyo a soporte" sin impacto operativo inmediato. Precedentes de Jorge (`202611`): `LIQUIDACIONES-ERROR AL TRATAR DE LIQUIDAR` (TT107324) → **P3**; `IGAS DESPACHADORES-TURNO NO ACTUALIZA EN APP AL RESTAURAR COMUNICACION` (TT108135) → **P3**.
   - **P4:** detalle cosmético/visual, columna faltante, capacitación o consulta registrada como fallo.
   - **Cuándo preguntar (`ask_question`, varias por llamada):** únicamente si con la criticidad alternativa razonable el caso cambia de "Cumple" a "No cumple", o si podría ser **P1**. Si cumple con cualquier criticidad razonable, decide sin preguntar y menciónalo en "criticidades discutibles".
   - Guarda `{"TT######":"P3", ...}` en `<scratchpad>/criticidades.json`.
3. **Generar:**
   ```powershell
   node "C:/Users/jorge/.gemini/config/skills/rfallos/scripts/generar.js" YYYYMM "<scratchpad>/criticidades.json" [--sobrescribir]
   ```
   Guarda el resumen de salida (`feriadosDescontados`, `incumplidos`, `cancelados`, `promedioDias`).

---

## Paso 3 — Indicadores 2 y 3: Calidad de entregas (`/rcalidad`, condensado)

1. **Preparar:**
   ```powershell
   node "C:/Users/jorge/.gemini/config/skills/rcalidad/scripts/preparar.js" YYYYMM
   ```
   Devuelve `periodo`, `finSeguimiento`, `corte`, `seguimientoCompleto`, `slack` (`after`, `before`, `afterIncidencias`), `salidas` (y si existen) y `fallos`. Si ambas salidas existen y no es modo `cierre`, pregunta si se conservan o se regeneran con `--sobrescribir`.
2. **Eventos de Slack `#mtto` (`C02CGD1D9NX`) [subagente `flash`]:**
   Pide al subagente ejecutar `node "C:\Users\jorge\.gemini\config\scripts\slack.js" search "<clave> in:<#C02CGD1D9NX> after:<fecha> before:<slack.before>" "<scratchpad>\<clave>.json"`:
   - `LDP` y `LIBERADO` con `after:<slack.after>`;
   - `REABIERTO` y `ORIGEN` con `after:<slack.afterIncidencias>`.
   - Ignorar los mensajes de guía del 07/10/2026 (`1791397394.905699`) y del 02/11/2026 (`1793644437.922729`). Completar mensajes truncados con `node "C:\Users\jorge\.gemini\config\scripts\slack.js" replies C02CGD1D9NX <ts> "<scratchpad>\msg.json"`.
   - Guardar todo en `<scratchpad>/mensajes.json` (`[{ts, autor, texto}]`).
   Luego en la sesión principal:
   ```powershell
   node "C:/Users/jorge/.gemini/config/skills/rcalidad/scripts/eventos.js" "<scratchpad>/mensajes.json" > "<scratchpad>/datos.json"
   ```
3. **Barrido de control [subagentes `pro`, lotes de ~15 TT en paralelo]:**
   Para cada fallo de `preparar.js` (`before:<fecha base + 31 días>`) y cada cambio entregado en el mes (`before:<fecha base + 11 días>`), busca `TT######` en `#mtto` (`after:<día previo a fecha base>`). Marca sospechoso solo si una mención posterior a la fecha base indica reporte de fallo, reapertura o atención de falla en los standups (nunca `REVPR`, pruebas/SDP ni `AP`; seguir en `ENT`/`PIL`/`RSP` sin falla no es incidencia).
4. **Contrastar con VTiger y armar cambios entregados (sesión principal):**
   - Cambios entregados en el mes (universo del Ind. 2 — **no esperar a LDP**; ventana de **10 días naturales** desde la entrega):
     ```powershell
     node "C:/Users/jorge/.gemini/config/skills/mtto-comun/vtiger.js" query "SELECT ticket_no,ticket_title,cf_867,cf_1086,cf_1104 FROM HelpDesk WHERE cf_751='Proyectos' AND cf_867='Cambio' AND cf_1104>='AAAA-MM-01' AND cf_1104<='AAAA-MM-<último día>'"
     ```
     Filtra solo cambios del equipo de Mantenimiento (`vtiger.js casos ...`) con entrega real en el mes (correo de entrega en `correos_mtto.json` o `ENT`/`PIL`/`RSP` en `#mtto`; descarta `cf_1104` de cargas masivas sin entrega real). Arma `datos.cambios` con su fecha de entrega (`dd/mm/aaaa`).
   - Tipo y comentarios de los TT de `datos.json` y de cada sospechoso:
     ```powershell
     node "C:/Users/jorge/.gemini/config/skills/mtto-comun/vtiger.js" casos TT##### ...
     node "C:/Users/jorge/.gemini/config/skills/mtto-comun/vtiger.js" caso TT#####
     ```
5. **Criterios de decisión (aplica antes de preguntar):**
   - Cambio entregado en el mes (`cf_1104` + correo de entrega o `ENT` en `#mtto`), aunque no tenga `LDP` ni `RSP` → **sí se evalúa** en Ind. 2 con ventana de **10 días naturales** desde la entrega (criterio de Jorge del 11/12/2026). Si pasan 10 días sin reporte de fallo ni atención de falla en standups, se considera **limpio ("Sí")**.
   - Cambio con `cf_1104` en el mes por carga masiva en VTiger, sin correo de entrega ni `ENT` en `#mtto` (o de otro departamento) → **no se agrega** (ej. TT104769 en 202611).
   - `ORIGEN` cuya causa menciona solicitud/requerimiento nuevo, alcance o mejora → **preguntar** citando la causa.
   - Sospechoso sin evidencia en comentarios de VTiger → **no se agrega** (informar como "mención sin evidencia"), salvo que el texto diga explícitamente "reabre", "regresó" o "no quedó" y sea posterior a la fecha base.
   - `noLeidos` → **preguntar** qué quiso decir.
   Solo pregunta con `ask_question` lo que quede fuera de las decisiones automáticas. Si Jorge confirma un evento, agrégalo a `datos.json` con `"autor": "confirmado por Jorge"`.
6. **Generar:**
   ```powershell
   node "C:/Users/jorge/.gemini/config/skills/rcalidad/scripts/generar.js" YYYYMM "<scratchpad>/datos.json" [--sobrescribir]
   ```

---

## Paso 4 — Verificación, PDF y revisión visual

1. **Verificar Excel generados:**
   ```powershell
   node "C:/Users/jorge/.gemini/config/skills/rindicadores/scripts/verificar.js" YYYYMM
   ```
   Confirma `ok: true` y que los conteos coinciden con los pasos 2 y 3. Si hay `errores`, detente y corrige antes de exportar PDF.
2. **PDF (solo si `reportes === 6`):** ejecuta `rpdf.ps1` con `run_command` en primer plano (`timeout` 600000):
   ```powershell
   & "C:\Users\jorge\.gemini\config\skills\rpdf\scripts\rpdf.ps1" "C:\Users\jorge\Dropbox\MTTO\Reportes Mensuales\Indicadores\YYYYMM"
   ```
   Delega la revisión visual de **solo los PNG de Excel** (`%TEMP%\rpdf_YYYYMM\`) a un subagente (invocando `invoke_subagent` con `TypeName: "research"`, `Role: "Inspector Visual de Reportes"`, `Model: "pro"`) verificando texto no cortado, gráficas completas, columnas/filas dentro de página y caracteres □□. Abre con `read_file` únicamente las imágenes que el subagente marque con problema.
   Si hay menos de 6 reportes, omite `rpdf.ps1` e indica qué faltó.

---

## Paso 5 — Resumen consolidado, control y aprendizaje

1. **Guardar archivo de control** `$RAIZ\YYYYMM\.rindicadores.json` con:
   ```json
   {
     "clave": "YYYYMM",
     "corte": "dd/mm/aaaa",
     "finSeguimiento": "dd/mm/aaaa",
     "seguimientoCompleto": false,
     "decisiones": []
   }
   ```
2. **Calcular el resumen oficial (no calcular a mano):**
   ```powershell
   node "C:/Users/jorge/.gemini/config/skills/rindicadores/scripts/resumen.js" YYYYMM
   ```
   Si algún indicador devuelve `clasificacion: "REVISAR"` (por ejemplo, Ind. 4 con tabla en imagen), léelo y resuelve su valor (o pregunta a Jorge si no es inequívoco).
3. **Entregar en el chat (breve):**
   - Ruta de `$RAIZ\YYYYMM`, archivos generados/conservados y estado de `PDF\`.
   - **Tabla de los 6 indicadores + fila `Total ponderado`** (salida de `resumen.js`):
     `# | Indicador | Peso | Resultado | Clasificación | Archivo`
     - Si algún indicador devuelve `provisional: true` (Ind. 2 a 10 días naturales de la entrega; Ind. 3 a 30 días naturales), márcalo como **provisional al dd/mm/aaaa** y, si `seguimiento.completo` es `false`, agrega debajo de la tabla: `Seguimiento definitivo a partir del <finSeguimiento> (usa /rindicadores YYYYMM cierre).`
     - En Ind. 5 y 6 (si son Excel), muestra siempre enviadas, respuestas, tasa de respuesta y marca `muestraBaja` si hubo < 5 respuestas (promedio móvil 3 meses).
     - Debajo de la tabla, lista los `avisos` del script.
   - **Detalles breves:** incumplidos/criticidades discutibles/feriados/cancelados (Ind. 1); eventos confirmados/descartados y `fallosLdp` fuera de relación (Ind. 2 y 3); fechas de correos y faltantes (Ind. 4–6); resumen de `rpdf` (papel/orientación/escala o motivo de omisión).
4. **Mecanismo de aprendizaje:** si en esta corrida Jorge resolvió una duda que no estaba en los criterios de decisión, agrégala como regla nueva en la tabla de la skill que corresponde (`rcalidad/SKILL.md` o `rfallos/SKILL.md`), con la fecha y el TT de precedente, e indica en el resumen qué regla se agregó.
5. **Revisión de `MMYYYY_RelacionFallosAtendidos.xlsx`:** al terminar la corrida (salvo en modo `cierre`), recuerda siempre a Jorge revisar `MMYYYY_RelacionFallosAtendidos.xlsx` y pedirle que confirme cuando termine si lo modificó. Si confirma que hizo cambios, vuelve a generar **únicamente** el PDF de ese archivo pasando `-Archivo MMYYYY_RelacionFallosAtendidos.xlsx` a `rpdf.ps1` (si están los 6 reportes completos, con su revisión visual de PNG) y recalcula el resumen con `resumen.js` por si cambió algún resultado o el total ponderado.

No hagas commits (la carpeta de indicadores no es repositorio).
