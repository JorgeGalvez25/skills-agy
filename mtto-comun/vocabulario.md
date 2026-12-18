# Cómo leer los estatus de #mtto

Resumen para interpretar la salida de `canal.js estado`. El detalle de las reglas del formato está en `mtto-standup/SKILL.md`
y el de los eventos en `rcalidad/GUIA_CANAL.md`.

Cada colaborador publica su standup diario (~17:00) con las secciones **standby** y **seguimiento**, una línea por caso:
`TT##### - Tipo - Código: motivo` (antes del formato de códigos, `TT#####: estatus`). La línea dice cómo queda el caso al cierre del día.
Tipo: `C` cambio o mejora, `F` fallo, `AP` apoyo a soporte.

| `etapa` (script) | Códigos | Significado |
|---|---|---|
| `pausa` | `P` | Detenido: pausa, standby, en espera de logs |
| `trabajo` | `R`, `AN`, `D` | Revisando, analizando o en desarrollo |
| `piloto` | `PIL` | Liberado al cliente en piloto |
| `entregado` | `ENT`, `EST` | Entregado, en espera de respuesta de soporte o del cliente; `EST` = se preguntó el estatus |
| `rsp` | `RSP` | Revisión SCRUM Pendiente: el cliente dio por bueno; falta integrarlo a MAIN y las pruebas de la versión |
| `revpr` | `REVPR` | Después de RSP, corrige el código por las observaciones al PR. No es cierre ni reapertura |
| `pruebas` | `ACO`, `ESPLDP`, `BUGPRU` | Caso propio en integración a la versión (`ACO`: recibió el correo ACO, falta mandar la SDP) o en pruebas con el tester; sigue abierto hasta la LDP |
| `tester` | `PRU`, `ESPBUG`, `FINPRU` | Caso de un compañero que este colaborador prueba (puede cerrar su parte con `FINPRU` o `LDP`) |
| `ldp` | `LDP` | El tester liberó de pruebas (cierre) |
| `cierre` | `CEC`, Cancelado | Cierre sin pasar a RSP, incluidos los cancelados. "Probablemente se cancele" no cuenta |

- `contador`: "x2", "x3"… = veces que se ha repetido la misma acción (indica estancamiento).
- `enUltimo: false` con una etapa que no es `rsp`, `revpr`, `ldp` ni `cierre`: el caso **dejó de aparecer** sin estatus de cierre.
- `antes`: el caso se atendió primero con otro ID (el de soporte) y su historia ya viene unida.
- `sinTT`: trabajo sin número de caso. Un caso urgente sin ID aparece como `TTsinidN` hasta que recibe su TT.
- Eventos (mensaje aparte): `LDP` (antes `LIBERADO`), `REABIERTO`, `ORIGEN`.
- Los standups anteriores al 08/10/2026 traen bloques "Ayer" y "Hoy"; el script ya toma solo "Hoy".

## Seguimiento sin respuesta o en espera

Aplica a los casos en `entregado` (`ENT`, `EST`) y a los que esperan algo de soporte o del cliente. Lo usan `/mtto-fechas` y `/mtto-standup`.

- **Sin respuesta de soporte:** han pasado 5 o más días hábiles desde la última entrega (correo de entrega, `entrega` de VTiger o primer `ENT` del historial,
  la más reciente) y no hay respuesta posterior: ni correo externo (`sinRespuesta`) ni comentario en VTiger. Se sugiere sacarlo del seguimiento:
  - `RSP` si lo entregado fue una corrección o un cambio de código: se toma por buena.
  - `CEC` si no hubo cambio de código: apoyo a soporte (`AP`), consulta, configuración, explicación, ajuste de datos o sin corrección.
  - Si no se sabe si hubo código, se pregunta.
- **Cambios (`C`) tras 10 días naturales desde la entrega:** en cambios entregados (`ENT`, `EST`, `PIL`), el principal evaluador es el cliente y no se espera a la LDP. Si pasan **10 días naturales** desde la entrega (correo de entrega, `cf_1104` de VTiger o primer `ENT`) sin reportes de fallo ni atención de falla en los standups, el cambio se considera **limpio**:
  - **Cambio cobrado:** recordar al colaborador mandar la **carta de aceptación al cliente** (y pasarlo a `RSP` si sigue en seguimiento).
  - **Cambio sin costo** (cliente externo): recordar **informar a Evelyn de Procesos** que el cambio ya es encuestable y se puede hablar al cliente para validar su satisfacción con el proceso (y pasarlo a `RSP` si aplica).
  - **Cambio interno** (cliente `IMAGENSOFT` en VTiger): **no aplica encuesta ni carta**; no se recuerda avisar a Evelyn ni mandar carta, solo pasarlo a `RSP` si sigue en seguimiento.
  - Si es de cliente externo y no consta si es cobrado o sin costo, incluir el recordatorio condicional con ambas opciones.
  - Aplica también cuando un cambio pasa a `RSP` tras irse limpio si no consta que ya se envió la carta o el aviso a Evelyn.
  - Consta con el correo del colaborador (tipo `carta`: «TT##### Entrega de carta de aceptación»; tipo `conclusion`: «TT##### Conclusión del cambio») en la caché de correos; `/mtto-standup` los devuelve en `cierresCambio`. Si ya está, no se recuerda.
- **Soporte pidió tiempo para revisar** (lo dice su respuesta, un comentario o el standup) **o el fallo es intermitente** (se espera a que se repita):
  no aplica lo anterior. El desarrollador indica el plazo antes de volver a preguntar, en la línea del standup
  (`TT##### - F - ENT: soporte lo revisa, preguntar el 14/12`) o al aclarar el caso por DM. Si no lo indicó, se le pide que lo indique.

## Soporte pide cancelar o cerrar el caso

Lo detecta `pedidos` de `correos.js estado` (y la regla `pedido-soporte` de `/mtto-standup`): una respuesta de soporte o del cliente que pide cancelar o cerrar el caso,
aunque llegue en el hilo del ID de soporte o vaya dirigida a Jorge y no al desarrollador.

- **Cancelar:** el desarrollador responsable manda el correo `TT##### CEC` con el motivo (se cancela a petición de soporte), lo anota con `CEC` en el standup
  y mueve el caso a Cancelado en VTiger. No se le mueve la fecha ni se sigue trabajando.
- **Cerrar** (soporte da por buena la entrega): `RSP` si hubo corrección de código, `CEC` si no; con su correo y su estatus en VTiger, como en "Sin respuesta de soporte".
- Si el pedido fue para Jorge (`alDesarrollador: false`), Jorge le reenvía el correo al desarrollador o le pide el CEC.
- El pedido queda atendido (`atendido`) cuando hay un correo CEC o RSP propio del caso posterior; mientras no, sigue señalándose.
