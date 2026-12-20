<#
Compara y aplica funciones, vistas y procedimientos (database/procedures/R__*.sql) en el orden de orden_aplicacion.txt
(funciones y vistas primero, por dependencias; luego procedimientos) contra la base indicada.
Antes se llamaba aplicar_procedimientos.ps1 y aplicaba TODOS los archivos; desde el 20/12/2026 trabaja en dos tiempos:
  1) Sin -Aplicar (por defecto): SOLO COMPARA. Para cada archivo lee la definicion guardada en la base (OBJECT_DEFINITION) y la compara
     con el texto del archivo desde CREATE OR ALTER hasta el primer GO, sin contar espacios ni saltos de linea. Lista NUEVO (no existe en
     la base) y DISTINTO (la base tiene otra version). No toca nada.
  2) Con -Aplicar: aplica solo los NUEVO y DISTINTO, en el orden de orden_aplicacion.txt, y se detiene en el primer error.
Debe correrse DESPUES de migrations/V089__nombres_claros.sql (que crea los esquemas y mueve las tablas).
Uso:  powershell -File database\scripts\aplicar_funciones_vistas_y_procedimientos.ps1 -Base VERTEX_V2 [-Servidor localhost] [-Aplicar]
Cuenta de Windows administradora (-E). No toca datos: solo CREATE OR ALTER y el GRANT de vertex_retencion.
#>
param(
    [Parameter(Mandatory = $true)][string]$Base,
    [string]$Servidor = 'localhost',
    [switch]$Aplicar
)
$ErrorActionPreference = 'Stop'
$carpeta = Join-Path $PSScriptRoot '..\procedures'
$orden = Get-Content (Join-Path $carpeta 'orden_aplicacion.txt') -Encoding UTF8 | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' }
# Guarda: solo bases del modelo v2 con V089 aplicada (esquema planta con Sistemas y v2 vacio).
$chk = "SET NOCOUNT ON; SELECT CASE WHEN OBJECT_ID(N'planta.Sistemas', N'U') IS NOT NULL AND NOT EXISTS (SELECT 1 FROM sys.objects WHERE schema_id = SCHEMA_ID(N'v2')) THEN 'OK' ELSE 'NO' END;"
$r = (& sqlcmd -S $Servidor -E -C -d $Base -I -b -h -1 -W -Q $chk | Out-String).Trim()
if ($LASTEXITCODE -ne 0 -or $r -ne 'OK') { throw "La base $Base no tiene el modelo v2 con V089 aplicada (planta.Sistemas y v2 vacio). No se aplica nada." }

# Comparacion archivo <-> base (lectura con SqlClient: sqlcmd recorta definiciones largas)
$cn = New-Object System.Data.SqlClient.SqlConnection "Server=$Servidor;Database=$Base;Integrated Security=True;TrustServerCertificate=True"
$cn.Open()
$cmd = $cn.CreateCommand()
$cmd.CommandText = 'SELECT OBJECT_DEFINITION(OBJECT_ID(@n))'
[void]$cmd.Parameters.Add('@n', [System.Data.SqlDbType]::NVarChar, 300)
# La base guarda el lote entero (con los comentarios de cabecera) y cambia "CREATE OR ALTER" por "CREATE   ":
# se compara desde CREATE <PROCEDURE|FUNCTION|VIEW|TRIGGER> en los dos lados, sin "OR ALTER" ni espacios.
#   El corte se hace en el CREATE del propio objeto (por su nombre): los comentarios pueden citar otros CREATE.
function Limpiar-Texto([string]$t, [string]$objeto) {
    if ($null -eq $t) { return $null }
    $k = [regex]::Match($t, '(?i)\bCREATE\s+(OR\s+ALTER\s+)?(PROCEDURE|PROC|FUNCTION|VIEW|TRIGGER)\s+\[?' + [regex]::Escape($objeto.Split('.')[0]) + '\]?\.\[?' + [regex]::Escape($objeto.Split('.')[1]) + '\b')
    if ($k.Success) { $t = 'CREATE' + $k.Groups[2].Value + $objeto + $t.Substring($k.Index + $k.Length) }
    $g = [regex]::Match($t, '(?im)^\s*GO\s*$')                # fin del lote (solo en el archivo; la base no guarda GO)
    if ($g.Success) { $t = $t.Substring(0, $g.Index) }
    return ($t -replace '\s+', '')
}
$cambios = @()
foreach ($f in $orden) {
    $ruta = Join-Path $carpeta $f
    if (-not (Test-Path $ruta)) { $cn.Close(); throw "No existe $f" }
    $objeto = $f -replace '^R__', '' -replace '\.sql$', ''
    $texto = [System.IO.File]::ReadAllText($ruta)          # detecta UTF-8 / UTF-16 por el BOM
    $m = [regex]::Match($texto, '(?is)CREATE\s+OR\s+ALTER\b.*?(?=^\s*GO\s*$|\z)', 'Multiline')
    $cmd.Parameters['@n'].Value = $objeto
    $enBase = $cmd.ExecuteScalar()
    if ($enBase -is [System.DBNull]) { $cambios += [pscustomobject]@{ Archivo = $f; Estado = 'NUEVO' } }
    elseif (-not $m.Success -or (Limpiar-Texto $texto $objeto) -cne (Limpiar-Texto $enBase $objeto)) { $cambios += [pscustomobject]@{ Archivo = $f; Estado = 'DISTINTO' } }
}
$cn.Close()
Write-Host "$Base : $($orden.Count) archivos; iguales $($orden.Count - $cambios.Count); por aplicar $($cambios.Count)."
$cambios | ForEach-Object { Write-Host ("  {0,-9} {1}" -f $_.Estado, $_.Archivo) }
if (-not $Aplicar) { Write-Host 'Solo comparacion: no se aplico nada (usar -Aplicar).'; return }

$i = 0
foreach ($c in $cambios) {
    $i++
    & sqlcmd -S $Servidor -E -C -d $Base -I -b -f 65001 -i (Join-Path $carpeta $c.Archivo) | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "Fallo en $($c.Archivo) (archivo $i de $($cambios.Count)); se detiene." }
}
# Permiso por objeto que no vive en los R__ (la base lo pierde al recrear el procedimiento)
if ($cambios.Archivo -contains 'R__retencion.comparar_restauracion.sql') {
    $grant = "IF DATABASE_PRINCIPAL_ID(N'vertex_retencion') IS NOT NULL GRANT EXECUTE ON retencion.comparar_restauracion TO vertex_retencion;"
    & sqlcmd -S $Servidor -E -C -d $Base -I -b -Q $grant | Out-Host
    if ($LASTEXITCODE -ne 0) { throw 'Fallo el GRANT a vertex_retencion.' }
}
Write-Host "Aplicados $($cambios.Count) archivos en $Base."
