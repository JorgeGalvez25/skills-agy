---
name: comisiones-internos
description: Genera los reportes mensuales de comisiones de los cambios internos de Mantenimiento a partir de los IDs de caso (TT#####) que indique el usuario. Consulta directo las tareas y horas en VTiger (equivalente al reporte 84, sin generar .xls intermedio), crea las carpetas del mes inmediato anterior (C:\Users\jorge\Dropbox\MTTO\Reportes Mensuales\Comisiones\<año>\YYYYMM-Mes\CambiosInternos\<Colaborador>) si no existen y genera un HorasCambioTT#####.xlsx por cambio. Usar cuando digan "/comisiones-internos", "genera las comisiones del mes", "reportes de comisiones de los colaboradores" o "comisiones de cambios internos". Los correos de autorización los hace /comisiones-correos.
argument-hint: "TT##### [TT##### ...]"
---

# Comisiones mensuales de cambios internos (/comisiones-internos)

Generas los Excel de comisiones de los cambios internos del mes a partir de los IDs de caso (`TT#####`) que indique el usuario.
Los Excel los crea **siempre** `scripts/generar.ps1` a partir de la plantilla de la skill, nunca a mano. Así el estilo es el mismo todos los meses.

- **Carpeta de la skill** (`$SK`): `C:\Users\jorge\.gemini\config\skills\comisiones-internos`.
- **Carpeta del mes** (`$MES`): por omisión es siempre el **mes inmediato anterior** dentro de `C:\Users\jorge\Dropbox\MTTO\Reportes Mensuales\Comisiones\<año>\YYYYMM-Mes` (por ejemplo, ejecutado en diciembre 2026 usa `2026\202611-Noviembre`; en enero usa diciembre del año anterior). Si las carpetas del mes o `CambiosInternos\<Colaborador>` no existen, el script las crea automáticamente. No hace falta estar parado en la carpeta del mes.
- **Fuente de horas:** consulta directo el módulo `ProjectTask` de VTiger vía `mtto-comun\vtiger.js horas` (equivalente al reporte 84 de VTiger, sin generar archivos `.xls` intermedios). Trae el acumulado total de tareas de cada caso sin filtrar por fecha.
- **Títulos y estatus de los cambios:** `C:\Users\jorge\Dropbox\MTTO\ReportesMTTO\CambiosProceso.xlsm`. Usa la columna A (ID), la B (Descripción) y la D (Estatus).
- Los scripts se corren en PowerShell 5.1 y usan Excel por COM para conservar el formato de las plantillas (no pasarlos a Python). Para revisar datos sueltos, Python con `openpyxl` lee los `.xlsx` sin abrir Excel. Los `.ps1` están guardados en UTF-8 con BOM. Si los editas, consérvalos con BOM; sin él, los acentos salen corruptos.

## Entrada esperada

- El usuario solo proporciona los IDs de los casos (`TT#####`) que quiere generar. Si no indicó ninguno, pídeselos antes de correr el script.
- La carpeta `<Colaborador>` (`Miguel`, `Saulo`, `Susana`, `Martin` o `Jorge`, sin acentos) y el desarrollador del formato se determinan automáticamente según **quien dedicó más horas a tareas de `Codificación`/`Codificacion`** en el caso. Si nadie registró tareas de codificación, se usa el `Asignado a` del caso en VTiger y se avisa en la entrega.

## Reglas de cálculo (fijas)

| Concepto | Valor |
|---|---|
| Horas que cuentan | Solo las tareas "Codificación"/"Codificacion" |
| Tarifa | $954 por hora (viene en la plantilla) |
| Importe | Horas × (1 − Descuento) × $954. El descuento es 0 salvo que el usuario indique otro. |
| Comisión | 15 % del importe |
| Reparto | 75 % para el programador y 25 % Adm. (Jorge) |
| Fecha de cada registro | Columna D (Fecha) del HorasCambio; `/comisiones-final` toma la primera como fecha del cambio |

## Paso 1 — Generar los Excel

```powershell
& 'C:\Users\jorge\.gemini\config\skills\comisiones-internos\scripts\generar.ps1' -TT TT104919,TT105977
```

Usa `run_command` (con `WaitMsBeforeAsync: 10000` y `NotificationTimeoutSeconds: 300`).
- Agrega `-Sobrescribir` solo si el usuario lo autoriza; sin esa opción, el script se detiene cuando un archivo de salida ya existe.
- Agrega `-Mes YYYYMM` solo si el usuario pide explícitamente un mes distinto al inmediato anterior.

El script consulta VTiger, crea las carpetas destino faltantes (`<año>\YYYYMM-Mes\CambiosInternos\<Colaborador>`) y crea `HorasCambioTT#####.xlsx` para cada cambio. Valida todos los casos antes de escribir archivos para no dejar salidas parciales si alguno falla.

Al final imprime, por cambio: carpeta del mes, colaborador, TT, quién codificó, horas, importe, primera y última fecha, horas de otras tareas, otros codificadores (si hubo más de uno), cuántas tareas tienen fecha fuera del mes, estatus en CambiosProceso, título y ruta del archivo generado.

Si el script falla con `no está en CambiosProceso.xlsm`, pregunta al usuario el título del caso. No lo inventes.

## Paso 2 — Entregar (en el chat, breve)

1. La carpeta del mes donde quedaron los archivos y una tabla: Colaborador | TT | Horas | Importe.
2. Las observaciones que el usuario debe confirmar:
   - si en algún TT hubo más de una persona con horas de `Codificación` (y a quién se asignó por tener más horas) o si no hubo tareas de codificación;
   - horas de otras tareas (análisis, pruebas, informe, etc.) que no generan comisión;
   - fechas de registro fuera del mes del reporte;
   - cambios que en CambiosProceso no están en estatus "Entregado" o "Finalizado";
   - errores de captura en los títulos (se dejan tal cual vienen);
   - que no se aplicó descuento.
3. Que, una vez revisados (y editados si hace falta), los correos de autorización se preparan con `/comisiones-correos`.

Los reportes por beneficiario y el consolidado no son parte de esta skill.
