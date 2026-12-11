---
name: mtto-prs
description: Lista los pull requests pendientes (activos) de Azure DevOps en la organización igasmxproyectos, primero los de Mantenimiento (autor del equipo o revisores MTTO) y luego los de otros equipos, con TT, repo, ramas, autor, días abiertos, votos, conflictos y liga. Solo lectura. Usar cuando digan "/mtto-prs", "qué PR hay pendientes", "lista los pull request abiertos", "PR sin revisar", "qué PR tiene Saulo" o pregunten por los PR de un TT.
argument-hint: "[filtro opcional: TT, colaborador, repo o proyecto]"
---

# PR pendientes en Azure DevOps (/mtto-prs [filtro])

Solo lectura: nunca se aprueba, vota, comenta ni cierra un PR.

1. Ejecutar (con el argumento como `-Filtro` si lo hay; busca en todas las columnas):
   ```powershell
   & "C:\Users\jorge\.gemini\config\skills\mtto-prs\scripts\listar.ps1" -Filtro "<filtro>"
   ```
   El script usa el token y las funciones de `mtto-revpr\scripts\comun.ps1` y el equipo de `mtto-comun\equipo.json`. Si termina con `SIN_TOKEN` o `TOKEN_INVALIDO`, explicar cómo resolverlo según la sección "Token" de `mtto-revpr\SKILL.md`.
2. Mostrar las tablas tal como salen (ordenadas de más antiguo a más reciente) y, debajo, un resumen breve:
   - PR con `CONFLICTOS` o con más de 30 días abiertos (candidatos a cerrar o a pedir al autor que actualice).
   - PR de un mismo TT en varios repos, para revisarlos juntos.
   - PR de Mantenimiento con `Sin votos` que ya pueden revisarse (para revisarlos a fondo está `/mtto-revpr`).
