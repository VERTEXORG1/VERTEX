<#
Aplica funciones, vistas y procedimientos (database/procedures/R__*.sql) en el orden de orden_aplicacion.txt
(funciones y vistas primero, por dependencias; luego procedimientos) contra la base indicada. Se detiene en el primer error.
Debe correrse DESPUES de migrations/V089__nombres_claros.sql (que crea los esquemas y mueve las tablas).
Uso:  powershell -File database\scripts\aplicar_procedimientos.ps1 -Base VERTEX_V2 [-Servidor localhost]
Cuenta de Windows administradora (-E). No toca datos: solo CREATE OR ALTER y el GRANT de vertex_retencion.
#>
param(
    [Parameter(Mandatory = $true)][string]$Base,
    [string]$Servidor = 'localhost'
)
$ErrorActionPreference = 'Stop'
$carpeta = Join-Path $PSScriptRoot '..\procedures'
$orden = Get-Content (Join-Path $carpeta 'orden_aplicacion.txt') -Encoding UTF8 | Where-Object { $_.Trim() -ne '' }
# Guarda (reemplaza la de DB_NAME() = 'VERTEX_V2' que tenia cada R__): solo bases del modelo v2 con V089 aplicada
# (esquema planta con Sistemas y v2 vacio). Evita aplicar por error en VERTEX_PRUEBA (modelo viejo) u otra base.
$chk = "SET NOCOUNT ON; SELECT CASE WHEN OBJECT_ID(N'planta.Sistemas', N'U') IS NOT NULL AND NOT EXISTS (SELECT 1 FROM sys.objects WHERE schema_id = SCHEMA_ID(N'v2')) THEN 'OK' ELSE 'NO' END;"
$r = (& sqlcmd -S $Servidor -E -C -d $Base -I -b -h -1 -W -Q $chk | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or $r -ne 'OK') { throw "La base $Base no tiene el modelo v2 con V089 aplicada (planta.Sistemas y v2 vacio). No se aplica nada." }
$i = 0
foreach ($f in $orden) {
    $i++
    $ruta = Join-Path $carpeta $f
    if (-not (Test-Path $ruta)) { throw "No existe $f" }
    & sqlcmd -S $Servidor -E -C -d $Base -I -b -f 65001 -i $ruta | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "Fallo en $f (archivo $i de $($orden.Count)); se detiene." }
}
# Permiso por objeto que no vive en los R__ (la base lo pierde al recrear el procedimiento)
$grant = "IF DATABASE_PRINCIPAL_ID(N'vertex_retencion') IS NOT NULL GRANT EXECUTE ON retencion.comparar_restauracion TO vertex_retencion;"
& sqlcmd -S $Servidor -E -C -d $Base -I -b -Q $grant | Out-Host
if ($LASTEXITCODE -ne 0) { throw 'Fallo el GRANT a vertex_retencion.' }
Write-Host "Aplicados $($orden.Count) archivos en $Base."
