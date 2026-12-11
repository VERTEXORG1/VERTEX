#!/bin/bash
# prueba_modo0.sh - PRUEBA con ROLLBACK: modo demo en 0 + procedimientos nuevos + revision de julio SIN limpieza.
# Debe dar: corte 9999-12-31 en todas las lineas y los mismos errores abiertos que hoy (sin recorte). Nada queda escrito.
set -euo pipefail
AQUI=$(cd "$(dirname "$0")" && pwd)
source "$AQUI/lib.sh"
{ echo "SET XACT_ABORT ON;"; echo "BEGIN TRANSACTION;"; echo "GO"
  echo "UPDATE dbo.ConfiguracionSistema SET valor = N'0' WHERE clave = 'MODO_DEMO_SIN_SELLO';"
  echo "PRINT '# modo demo en la prueba = ' + CAST(dbo.fn_vx_modo_demo() AS VARCHAR(1));"; echo "GO"
  juntar_procs "$PROC_DIR"
  echo ":setvar ETIQ antes"; cat "$AQUI/40_estado.sql"; echo; echo "GO"
  for f in 30_revision.sql resolver_mes.sql 60_revision.sql; do { cat "$AQUI/$f" 2>/dev/null || cat "$f"; } | grep -v "THROW 50001"; echo; echo "GO"; done
  echo ":setvar ETIQ despues"; cat "$AQUI/40_estado.sql"; echo; echo "GO"
  echo "IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;"; echo "PRINT '# prueba modo 0 terminada: TODO DESHECHO (ROLLBACK)';"; echo "GO"
} > prueba_modo0.sql
etapa prueba_modo0.sql -v MODO=cuenta -v MES=2026-07-01 -v ETIQ=x
