<#
.SYNOPSIS
    Elimina el laboratorio.

.DESCRIPTION
    Muestra lo que se va a borrar y su tamano, y pide escribir el nombre de la
    distribucion para confirmar. No borra las imagenes de instalacion salvo con
    -TambienIsos, ni nada fuera de la carpeta indicada en -Raiz.

.PARAMETER Raiz
    Donde vive el laboratorio. Por defecto C:\cyber-lab.

.PARAMETER Distro
    Nombre de la distro de WSL. Por defecto cyber-lab.

.PARAMETER TambienIsos
    Borra tambien la carpeta de imagenes de instalacion.

.PARAMETER Simular
    Muestra lo que se borraria, sin borrar nada.

.EXAMPLE
    .\teardown.ps1 -Simular
    .\teardown.ps1
#>
[CmdletBinding()]
param(
    [string]$Raiz = 'C:\cyber-lab',
    [string]$Distro = 'cyber-lab',
    [switch]$TambienIsos,
    [switch]$Simular
)

$ErrorActionPreference = 'Stop'

function Tamano {
    param([string]$Ruta)
    if (-not (Test-Path $Ruta)) { return $null }
    $s = (Get-ChildItem $Ruta -Recurse -File -Force -ErrorAction SilentlyContinue |
          Measure-Object Length -Sum).Sum
    if (-not $s) { return 0 }
    return [math]::Round($s / 1GB, 1)
}

# Rutas que no se pueden borrar.
$prohibidas = @(
    $env:SystemDrive + '\',
    $env:SystemRoot,
    $env:USERPROFILE,
    (Split-Path $env:USERPROFILE -Parent),
    ${env:ProgramFiles},
    ${env:ProgramFiles(x86)}
) | Where-Object { $_ }

$raizNormal = (Join-Path $Raiz '').TrimEnd('\')
foreach ($p in $prohibidas) {
    if ($raizNormal -ieq $p.TrimEnd('\')) {
        Write-Host ("La ruta {0} no es una carpeta de laboratorio." -f $Raiz) -ForegroundColor Red
        Write-Host 'Este guion no borra rutas del sistema ni perfiles de usuario.' -ForegroundColor Red
        exit 1
    }
}
if ($raizNormal.Split('\').Count -lt 2 -or $raizNormal.Length -lt 6) {
    Write-Host ("La raiz indicada es demasiado corta para ser una carpeta de laboratorio: {0}" -f $Raiz) -ForegroundColor Red
    exit 1
}

# Contenido que se va a borrar.
Write-Host ''
Write-Host 'Se va a borrar:' -ForegroundColor Yellow
Write-Host ''

$piezas = @()

# La distro de WSL, con las maquinas virtuales y las imagenes de contenedor dentro.
$anterior = [Console]::OutputEncoding
try {
    [Console]::OutputEncoding = [System.Text.Encoding]::Unicode
    $distros = (& wsl.exe --list --quiet 2>$null) -join "`n"
} finally {
    [Console]::OutputEncoding = $anterior
}
$hayDistro = $distros -split "`n" | Where-Object { $_.Trim() -ieq $Distro }

if ($hayDistro) {
    $piezas += [pscustomobject]@{
        Que = ("Distro de WSL '{0}'" -f $Distro)
        Detalle = 'con las cinco maquinas virtuales, sus discos y las imagenes de contenedor'
        GB = Tamano (Join-Path $Raiz 'wsl')
    }
} else {
    Write-Host ("  La distro '{0}' no existe en este equipo." -f $Distro) -ForegroundColor DarkGray
}

# La carpeta wsl ya esta contada con la distribucion.
foreach ($sub in @('capturas', 'artefactos', 'trabajo')) {
    $ruta = Join-Path $Raiz $sub
    if (Test-Path $ruta) {
        $piezas += [pscustomobject]@{
            Que = $ruta
            Detalle = 'carpeta del laboratorio'
            GB = Tamano $ruta
        }
    }
}

$rutaIsos = Join-Path $Raiz 'isos'
if (Test-Path $rutaIsos) {
    if ($TambienIsos) {
        $piezas += [pscustomobject]@{
            Que = $rutaIsos
            Detalle = 'imagenes de instalacion, que son descargas tuyas'
            GB = Tamano $rutaIsos
        }
    } else {
        Write-Host ("  Se conservan las imagenes de instalacion de {0} ({1} GB). Usa -TambienIsos si quieres tirarlas." -f $rutaIsos, (Tamano $rutaIsos)) -ForegroundColor DarkCyan
    }
}

if ($piezas.Count -eq 0) {
    Write-Host '  No hay nada que borrar. El laboratorio no esta en este equipo.' -ForegroundColor Green
    exit 0
}

foreach ($p in $piezas) {
    $gb = if ($null -eq $p.GB) { 'sin medir' } else { "{0} GB" -f $p.GB }
    Write-Host ("  {0,-46} {1,10}" -f $p.Que, $gb) -ForegroundColor White
    Write-Host ("    {0}" -f $p.Detalle) -ForegroundColor DarkGray
}

$total = ($piezas | Where-Object { $null -ne $_.GB } | Measure-Object GB -Sum).Sum
Write-Host ''
Write-Host ("  Total aproximado: {0} GB" -f [math]::Round($total, 1)) -ForegroundColor Yellow

# ----------------------------------------------------------------- confirmacion
if ($Simular) {
    Write-Host ''
    Write-Host 'Simulacion. No se ha borrado nada.' -ForegroundColor Cyan
    exit 0
}

Write-Host ''
Write-Host 'Esto no se deshace. Las instantaneas de las maquinas viven dentro de la distro' -ForegroundColor Red
Write-Host 'y se van con ella.' -ForegroundColor Red
Write-Host ''
$respuesta = Read-Host ("Escribe el nombre de la distro para confirmar ({0})" -f $Distro)

if ($respuesta -cne $Distro) {
    Write-Host 'No coincide. No se ha borrado nada.' -ForegroundColor Green
    exit 1
}

# ------------------------------------------------------------------- destruccion
Write-Host ''
if ($hayDistro) {
    Write-Host ("Retirando la distro {0}" -f $Distro) -ForegroundColor Cyan
    & wsl.exe --unregister $Distro
    if ($LASTEXITCODE -ne 0) {
        Write-Host 'La distro no se ha podido retirar. Se detiene aqui, sin borrar carpetas.' -ForegroundColor Red
        Write-Host 'Borrar el disco de una distro registrada deja WSL en un estado inconsistente.' -ForegroundColor Red
        exit 1
    }
}

# WSL borra el disco pero deja la carpeta.
$carpetaDistro = Join-Path $Raiz 'wsl'
if ((Test-Path $carpetaDistro) -and $hayDistro) {
    Write-Host ("Borrando {0}" -f $carpetaDistro) -ForegroundColor Cyan
    Remove-Item -LiteralPath $carpetaDistro -Recurse -Force -ErrorAction Continue
}

foreach ($p in $piezas) {
    if ($p.Que -like 'Distro de WSL*') { continue }
    if (Test-Path $p.Que) {
        Write-Host ("Borrando {0}" -f $p.Que) -ForegroundColor Cyan
        Remove-Item -LiteralPath $p.Que -Recurse -Force -ErrorAction Continue
    }
}

# Comprueba que no queda nada.
$quedan = @()
if (-not $hayDistro) { } else {
    try {
        [Console]::OutputEncoding = [System.Text.Encoding]::Unicode
        $ahora = (& wsl.exe --list --quiet 2>$null) -join "`n"
        [Console]::OutputEncoding = $anterior
        if ($ahora -split "`n" | Where-Object { $_.Trim() -ieq $Distro }) { $quedan += "la distro $Distro" }
    } catch { }
}
foreach ($p in $piezas) {
    if ($p.Que -notlike 'Distro de WSL*' -and (Test-Path $p.Que)) { $quedan += $p.Que }
}
if ($hayDistro -and (Test-Path $carpetaDistro)) { $quedan += $carpetaDistro }

Write-Host ''
if ($quedan.Count -gt 0) {
    Write-Host 'Ha quedado algo sin borrar:' -ForegroundColor Red
    $quedan | ForEach-Object { Write-Host ("  {0}" -f $_) -ForegroundColor Red }
    Write-Host 'Suele ser un fichero abierto por otro proceso. Cierra lo que use el laboratorio y repite.' -ForegroundColor Yellow
    exit 1
}

Write-Host 'El laboratorio ya no esta en este equipo.' -ForegroundColor Green
if (Test-Path $rutaIsos) {
    Write-Host ("Las imagenes de instalacion siguen en {0}." -f $rutaIsos) -ForegroundColor DarkGray
}
exit 0
