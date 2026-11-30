<#
.SYNOPSIS
    Prueba VERTEX en local contra la base VERTEX_ENSAYO del servidor.

.DESCRIPTION
    1. Lee el destino SSH de %USERPROFILE%\.vertex\ensayo.json (fuera del repositorio).
       La primera vez lo pide y lo guarda. Nunca se muestra en pantalla.
    2. Abre un tunel SSH hacia el SQL Server del servidor.
    3. Lee del servidor las claves del backend (sin mostrarlas) y crea un .env temporal
       fuera del repositorio, apuntando a VERTEX_ENSAYO.
    4. Arranca el backend (puerto 3100) y el frontend (Vite, modo normal) y abre el navegador.
    5. Al pulsar una tecla cierra todo y borra el .env temporal.

    Uso:  powershell -ExecutionPolicy Bypass -File .\start-ensayo.ps1
    -Prueba  solo comprueba que todo arranca (no abre navegador) y cierra al terminar.
#>
param([switch]$Prueba)

$ErrorActionPreference = 'Stop'

$Root         = $PSScriptRoot
$BackendDir   = Join-Path $Root 'apps\backend'
$FrontendDir  = Join-Path $Root 'apps\frontend'
$ConfigDir    = Join-Path $env:USERPROFILE '.vertex'
$ConfigFile   = Join-Path $ConfigDir 'ensayo.json'
$TempDir      = Join-Path $env:TEMP 'vertex-ensayo'
$EnvTemporal  = Join-Path $TempDir 'backend.env'
$BaseEnsayo   = 'VERTEX_ENSAYO'
$BackendPort  = 3100
$FrontendPort = 5173
$FrontendUrl  = "http://localhost:$FrontendPort"
$HealthUrl    = "http://localhost:$BackendPort/health"
$EnvServidor  = '/opt/vertex/apps/backend/.env'
$Espera       = 90

$Host.UI.RawUI.WindowTitle = 'VERTEX - Ensayo'

function Write-Step($msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Write-Ok($msg)   { Write-Host "    [OK] $msg" -ForegroundColor Green }
function Write-Warn($msg) { Write-Host "    [!]  $msg" -ForegroundColor Yellow }

$script:Procesos = @()

function Limpiar {
    foreach ($p in $script:Procesos) {
        try { if ($p -and -not $p.HasExited) { & taskkill /PID $p.Id /T /F *> $null } } catch {}
    }
    $script:Procesos = @()
    if (Test-Path $TempDir) { Remove-Item -Recurse -Force $TempDir -ErrorAction SilentlyContinue }
}

function Exit-WithError($msg) {
    Write-Host "    [X]  $msg" -ForegroundColor Red
    Limpiar
    if (-not $Prueba) { Read-Host "`nPulsa Enter para cerrar" }
    exit 1
}

function Test-Port([int]$Port) {
    foreach ($addr in @('127.0.0.1', '::1')) {
        $ip = [System.Net.IPAddress]::Parse($addr)
        $client = New-Object System.Net.Sockets.TcpClient($ip.AddressFamily)
        try {
            $async = $client.BeginConnect($ip, $Port, $null, $null)
            if ($async.AsyncWaitHandle.WaitOne(500) -and $client.Connected) { return $true }
        } catch {
        } finally { $client.Close() }
    }
    return $false
}

try {
    # -----------------------------------------------------------------------
    Write-Step 'Comprobando requisitos'
    foreach ($cmd in @('ssh', 'npm', 'node')) {
        if (-not (Get-Command $cmd -ErrorAction SilentlyContinue)) {
            Exit-WithError "No se encontro '$cmd' en el PATH."
        }
    }
    foreach ($dir in @($BackendDir, $FrontendDir)) {
        if (-not (Test-Path (Join-Path $dir 'node_modules'))) {
            Exit-WithError "Falta node_modules en $dir. Ejecuta npm install ahi primero."
        }
    }
    if (Test-Port $BackendPort)  { Exit-WithError "El puerto $BackendPort ya esta en uso. Cierra lo que lo use y vuelve a intentar." }
    if (Test-Port $FrontendPort) { Exit-WithError "El puerto $FrontendPort ya esta en uso (otro VERTEX abierto?). Cierralo y vuelve a intentar." }
    Write-Ok 'Todo listo'

    # -----------------------------------------------------------------------
    Write-Step 'Destino del servidor'
    if (-not (Test-Path $ConfigFile)) {
        Write-Host '    Es la primera vez. Se pedira una sola vez y se guarda fuera del repositorio.'
        $destino = Read-Host '    Destino SSH (alias o usuario@servidor)'
        $clave   = Read-Host '    Archivo de clave SSH (Enter si no usas uno)'
        if ([string]::IsNullOrWhiteSpace($destino)) { Exit-WithError 'Destino vacio.' }
        New-Item -ItemType Directory -Force -Path $ConfigDir | Out-Null
        @{ destino = $destino.Trim(); clave = $clave.Trim().Trim('"') } | ConvertTo-Json | Set-Content -Path $ConfigFile -Encoding UTF8
        Clear-Host
    }
    $cfg = Get-Content -Raw $ConfigFile | ConvertFrom-Json
    $sshBase = @('-o', 'BatchMode=yes', '-o', 'StrictHostKeyChecking=accept-new', '-o', 'ConnectTimeout=15')
    if ($cfg.clave) { $sshBase += @('-i', $cfg.clave) }
    Write-Ok "Destino leido de $ConfigFile"

    # -----------------------------------------------------------------------
    Write-Step 'Abriendo tunel hacia la base de datos'
    $TunelPort = 14330
    while (Test-Port $TunelPort) { $TunelPort++ }
    $tunel = Start-Process ssh -PassThru -WindowStyle Hidden -ArgumentList (
        $sshBase + @('-o', 'ExitOnForwardFailure=yes', '-N', '-L', "${TunelPort}:127.0.0.1:1433", $cfg.destino))
    $script:Procesos += $tunel
    $ok = $false
    for ($i = 0; $i -lt 20; $i++) {
        if ($tunel.HasExited) { break }
        if (Test-Port $TunelPort) { $ok = $true; break }
        Start-Sleep -Milliseconds 750
    }
    if (-not $ok) { Exit-WithError 'No se pudo abrir el tunel SSH. Revisa tu conexion y el archivo de destino (se puede borrar para volver a pedirlo).' }
    Write-Ok "Tunel abierto (puerto local $TunelPort)"

    # -----------------------------------------------------------------------
    Write-Step 'Preparando la configuracion temporal del backend'
    $lineas = & ssh @sshBase $cfg.destino "cat $EnvServidor" 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $lineas) { Exit-WithError 'No se pudo leer la configuracion del backend en el servidor.' }
    $reemplazadas = 'DB_SERVER|DB_PORT|DB_NAME|PORT|HOST|CORS_ORIGIN|SEED_DB_USER|SEED_DB_PASSWORD'
    $salida = @($lineas | Where-Object { $_ -notmatch "^\s*($reemplazadas)\s*=" })
    $salida += @(
        'DB_SERVER=127.0.0.1',
        "DB_PORT=$TunelPort",
        "DB_NAME=$BaseEnsayo",
        "PORT=$BackendPort",
        'HOST=127.0.0.1',
        "CORS_ORIGIN=$FrontendUrl,http://127.0.0.1:$FrontendPort"
    )
    New-Item -ItemType Directory -Force -Path $TempDir | Out-Null
    [IO.File]::WriteAllLines($EnvTemporal, [string[]]$salida, (New-Object Text.UTF8Encoding($false)))
    $lineas = $null; $salida = $null
    Write-Ok 'Configuracion temporal creada (se borra al cerrar)'

    # -----------------------------------------------------------------------
    Write-Step 'Iniciando backend y frontend'
    $cmdBack = "`$Host.UI.RawUI.WindowTitle = 'VERTEX Ensayo - Backend'; npx tsx --env-file='$EnvTemporal' src/main.ts"
    $back = Start-Process powershell.exe -PassThru -WorkingDirectory $BackendDir -ArgumentList '-NoExit', '-ExecutionPolicy', 'Bypass', '-Command', $cmdBack
    $script:Procesos += $back
    $cmdFront = "`$Host.UI.RawUI.WindowTitle = 'VERTEX Ensayo - Frontend'; `$env:VITE_API_URL = 'http://localhost:$BackendPort'; `$env:VITE_DEMO_MODE = 'false'; npm run dev -- --port $FrontendPort --strictPort"
    $front = Start-Process powershell.exe -PassThru -WorkingDirectory $FrontendDir -ArgumentList '-NoExit', '-ExecutionPolicy', 'Bypass', '-Command', $cmdFront
    $script:Procesos += $front
    Write-Ok 'Ventanas abiertas (no las cierres a mano)'

    Write-Step "Esperando la base de datos (maximo $Espera s)"
    $reloj = [Diagnostics.Stopwatch]::StartNew()
    $db = $null; $viteOk = $false
    while ($reloj.Elapsed.TotalSeconds -lt $Espera) {
        try { $db = (Invoke-RestMethod -Uri $HealthUrl -TimeoutSec 5).db } catch { $db = $null }
        $viteOk = Test-Port $FrontendPort
        if ($db -eq 'conectada' -and $viteOk) { break }
        Start-Sleep -Seconds 1
    }
    if ($db -ne 'conectada') { Exit-WithError "La base $BaseEnsayo no conecto (estado: $db). Revisa la ventana del backend." }
    if (-not $viteOk)        { Exit-WithError 'El frontend no respondio. Revisa su ventana.' }
    Write-Ok "Base $BaseEnsayo conectada"

    if ($Prueba) {
        Write-Ok 'Prueba terminada: todo arranco bien'
    } else {
        Start-Process $FrontendUrl
        Write-Host "`nVERTEX en ensayo listo en $FrontendUrl" -ForegroundColor Green
        Write-Host '  Usuario: admin.vertex. La primera vez VERTEX pedira cambiar la contrasena temporal.'
        Write-Host '  Esta ventana mantiene el tunel abierto. Pulsa una tecla para cerrar todo.' -ForegroundColor Yellow
        $null = $Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown')
    }
}
finally {
    Write-Step 'Cerrando tunel, backend y frontend'
    Limpiar
    Write-Ok 'Todo cerrado y configuracion temporal borrada'
}
