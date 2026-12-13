# foto_tomar.ps1 : corre cada indicador de foto_tomar.sql con sqlcmd y guarda foto\<indicador>.csv
# Uso: powershell -File foto_tomar.ps1 [-Base VERTEX_PRUEBA] [-Servidor localhost] [-Salida <carpeta>]
param(
  [string]$Base = 'VERTEX_PRUEBA',
  [string]$Servidor = 'localhost',
  [string]$Salida = (Join-Path $PSScriptRoot 'foto')
)
$ErrorActionPreference = 'Stop'
if ($Base -notin @('VERTEX_PRUEBA','VERTEX_V2')) { throw "Base no permitida: $Base" }
$existe = & sqlcmd -S $Servidor -E -d master -I -h -1 -W -Q "SET NOCOUNT ON; SELECT COUNT(*) FROM sys.databases WHERE name='$Base'"
if (($existe | Select-Object -First 1).Trim() -ne '1') { throw "La base $Base no existe en $Servidor" }
New-Item -ItemType Directory -Force $Salida | Out-Null
$lineas = Get-Content (Join-Path $PSScriptRoot 'foto_tomar.sql') -Encoding UTF8
$bloques = @{}; $orden = @(); $actual = $null
foreach ($l in $lineas) {
  if ($l -match '^-- ##INDICADOR\s+(\S+)') { $actual = $Matches[1]; $orden += $actual; $bloques[$actual] = New-Object System.Collections.Generic.List[string]; continue }
  if ($null -eq $actual) { continue }
  if ($l.Trim() -ieq 'GO' -or $l.Trim() -ieq 'SET NOEXEC OFF;') { continue }
  $bloques[$actual].Add($l)
}
$tmp = Join-Path $env:TEMP 'vertex_foto_tmp.sql'
foreach ($n in $orden) {
  $t0 = Get-Date
  $enc = "SET NOCOUNT ON;`r`nIF DB_NAME() NOT IN ('VERTEX_PRUEBA','VERTEX_V2') BEGIN RAISERROR('Base no permitida',16,1); RETURN; END`r`n"
  Set-Content -Path $tmp -Value ($enc + ($bloques[$n] -join "`r`n")) -Encoding UTF8
  $crudo = Join-Path $Salida "$n.raw"
  & sqlcmd -S $Servidor -E -d $Base -I -W -s"," -f 65001 -b -i $tmp -o $crudo
  if ($LASTEXITCODE -ne 0) { throw "Fallo el indicador $n (ver $crudo)" }
  # quita la linea de guiones que sqlcmd pone bajo el encabezado y lineas vacias
  $filas = Get-Content $crudo -Encoding UTF8 | Where-Object { $_.Trim() -ne '' -and $_ -notmatch '^-+(,-+)*$' }
  Set-Content -Path (Join-Path $Salida "$n.csv") -Value $filas -Encoding UTF8
  Remove-Item $crudo
  '{0,-34} {1,8} filas  {2:N1}s' -f $n, ($filas.Count - 1), ((Get-Date) - $t0).TotalSeconds
}
Remove-Item $tmp -ErrorAction SilentlyContinue
"Foto de $Base guardada en $Salida"
