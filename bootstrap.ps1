<#
.SYNOPSIS
    Comprueba los requisitos del laboratorio sin modificar el equipo.

.DESCRIPTION
    Cada comprobacion muestra OK, AVISO o FALTA, el valor encontrado y como
    corregirlo. Solo FALTA impide instalar el laboratorio.

.PARAMETER Raiz
    Donde va a vivir el laboratorio. Por defecto C:\cyber-lab.

.PARAMETER Isos
    Carpeta con las imagenes de instalacion. Por defecto <Raiz>\isos.

.EXAMPLE
    .\bootstrap.ps1
    .\bootstrap.ps1 -Raiz D:\lab -Isos D:\isos
#>
[CmdletBinding()]
param(
    [string]$Raiz = 'C:\cyber-lab',
    [string]$Isos
)

if (-not $Isos) { $Isos = Join-Path $Raiz 'isos' }

$script:Bloqueantes = 0
$script:Avisos      = 0

function Resultado {
    param(
        [string]$Nombre,
        [ValidateSet('ok', 'aviso', 'mal')][string]$Estado,
        [string]$Detalle,
        [string]$Arreglo
    )
    $color = switch ($Estado) { 'ok' { 'Green' } 'aviso' { 'Yellow' } 'mal' { 'Red' } }
    $marca = switch ($Estado) { 'ok' { 'OK   ' } 'aviso' { 'AVISO' } 'mal' { 'FALTA' } }
    Write-Host ("[{0}] {1}" -f $marca, $Nombre) -ForegroundColor $color
    if ($Detalle) { Write-Host ("        {0}" -f $Detalle) -ForegroundColor DarkGray }
    if ($Arreglo -and $Estado -ne 'ok') {
        Write-Host ("        -> {0}" -f $Arreglo) -ForegroundColor DarkCyan
    }
    if ($Estado -eq 'mal')   { $script:Bloqueantes++ }
    if ($Estado -eq 'aviso') { $script:Avisos++ }
}

Write-Host ''
Write-Host 'COMPROBACION DE PRERREQUISITOS DEL LABORATORIO' -ForegroundColor Cyan
Write-Host ('Raiz: {0}   Imagenes: {1}' -f $Raiz, $Isos) -ForegroundColor DarkGray
Write-Host ''

# --------------------------------------------------------------- 1. Windows
$os = Get-CimInstance Win32_OperatingSystem
$build = [int]($os.BuildNumber)
if ($build -ge 19041) {
    Resultado 'Version de Windows' 'ok' ("{0}, compilacion {1}" -f $os.Caption, $build)
} else {
    Resultado 'Version de Windows' 'mal' ("compilacion {0}" -f $build) `
        'WSL2 necesita la compilacion 19041 o superior. Actualiza Windows.'
}

# ------------------------------------------------------- 2. Virtualizacion
# Se consulta el firmware y no Hyper-V, que es un componente distinto.
$cs = Get-CimInstance Win32_ComputerSystem
if ($cs.HypervisorPresent) {
    Resultado 'Virtualizacion' 'ok' 'hay un hipervisor activo en el equipo'
} else {
    $proc = Get-CimInstance Win32_Processor | Select-Object -First 1
    if ($proc.VirtualizationFirmwareEnabled) {
        Resultado 'Virtualizacion' 'aviso' 'activada en el firmware y sin hipervisor en marcha' `
            'Activa la plataforma de maquina virtual: dism /online /enable-feature /featurename:VirtualMachinePlatform /all'
    } else {
        Resultado 'Virtualizacion' 'mal' 'desactivada en el firmware' `
            'Entra en la BIOS o UEFI y activa VT-x, AMD-V o SVM, segun tu procesador.'
    }
}

# --------------------------------------------------------- 3. Arranque seguro
# En muchos equipos el arranque seguro impide la virtualizacion anidada.
try {
    $sb = Confirm-SecureBootUEFI -ErrorAction Stop
    if ($sb) {
        Resultado 'Arranque seguro' 'aviso' 'activado' `
            'Si al crear las maquinas no hay aceleracion por hardware, desactivalo en el firmware. En muchos equipos no convive con la virtualizacion anidada.'
    } else {
        Resultado 'Arranque seguro' 'ok' 'desactivado, que es lo que conviene aqui'
    }
} catch {
    # Distingue entre un equipo sin UEFI y una sesion sin permisos.
    if ($_.Exception.Message -match 'not supported|no es compatible') {
        Resultado 'Arranque seguro' 'ok' 'el equipo no arranca por UEFI, asi que no aplica'
    } else {
        Resultado 'Arranque seguro' 'aviso' 'no se ha podido comprobar' `
            'Confirm-SecureBootUEFI necesita una sesion de administrador. Vuelve a pasar esto elevado si quieres saberlo.'
    }
}

# ------------------------------------------------------------------ 4. WSL
$wsl = Get-Command wsl.exe -ErrorAction SilentlyContinue
if (-not $wsl) {
    Resultado 'WSL' 'mal' 'no esta instalado' 'Instalalo con: wsl --install'
} else {
    # wsl.exe escribe en UTF-16.
    $anterior = [Console]::OutputEncoding
    try {
        [Console]::OutputEncoding = [System.Text.Encoding]::Unicode
        $version = (& wsl.exe --version 2>$null) -join ' '
        $distros = (& wsl.exe --list --quiet 2>$null) -join ' '
    } finally {
        [Console]::OutputEncoding = $anterior
    }
    if ($version -match 'WSL') {
        Resultado 'WSL' 'ok' 'instalado, con la version moderna que trae wsl --version'
    } else {
        Resultado 'WSL' 'aviso' 'instalado, pero sin la version moderna' `
            'Actualizalo con: wsl --update'
    }
    if ($distros -match 'cyber-lab') {
        Resultado 'Distro del laboratorio' 'ok' 'cyber-lab ya existe en este equipo'
    } else {
        Resultado 'Distro del laboratorio' 'aviso' 'todavia no existe' `
            'Se crea durante la instalacion. Ver docs/instalacion.md.'
    }
}

# -------------------------------------------------------------- 5. Memoria
$memGb = [math]::Round($cs.TotalPhysicalMemory / 1GB, 1)
if ($memGb -ge 24) {
    Resultado 'Memoria del equipo' 'ok' ("{0} GB, suficiente para el perfil completo de 14,5 GB" -f $memGb)
} elseif ($memGb -ge 16) {
    Resultado 'Memoria del equipo' 'aviso' ("{0} GB" -f $memGb) `
        'Se trabaja bien con los perfiles ligeros, de 6,5 GB. El perfil de explotacion levanta las cinco maquinas y son 14,5 GB: no lo dejes con otras cosas abiertas.'
} else {
    Resultado 'Memoria del equipo' 'mal' ("{0} GB" -f $memGb) `
        'Con menos de 16 GB no caben ni los perfiles ligeros junto al anfitrion.'
}

# ---------------------------------------------------------------- 6. Disco
$unidad = (Split-Path -Qualifier $Raiz)
$libre = (Get-PSDrive -Name $unidad.TrimEnd(':') -ErrorAction SilentlyContinue).Free
if ($null -eq $libre) {
    Resultado 'Disco libre' 'mal' ("no se puede leer la unidad {0}" -f $unidad) `
        'Comprueba que la ruta de -Raiz existe o se puede crear.'
} else {
    $libreGb = [math]::Round($libre / 1GB, 1)
    if ($libreGb -ge 200) {
        Resultado 'Disco libre' 'ok' ("{0} GB libres en {1}" -f $libreGb, $unidad)
    } elseif ($libreGb -ge 120) {
        Resultado 'Disco libre' 'aviso' ("{0} GB libres en {1}" -f $libreGb, $unidad) `
            'Cabe, pero justo. El laboratorio completo ocupa unos 157 GB con las cinco maquinas instaladas y las imagenes de contenedor.'
    } else {
        Resultado 'Disco libre' 'mal' ("{0} GB libres en {1}" -f $libreGb, $unidad) `
            'Hacen falta 200 GB. El disco virtual crece y no se encoge solo.'
    }
}

# ------------------------------------------------------- 7. Imagenes de ISO
# Se buscan por patron y no por nombre exacto, porque cada version trae el suyo.
$esperadas = @{
    'Kali'            = 'kali*'
    'Debian'          = 'debian*'
    'Windows Server'  = '*server*'
    'Windows cliente' = 'Win11*'
    'Controladores virtio' = 'virtio*'
}
if (-not (Test-Path $Isos)) {
    Resultado 'Imagenes de instalacion' 'aviso' ("la carpeta {0} no existe" -f $Isos) `
        'Creala y deja ahi las imagenes. No estan en el repositorio: son descargas tuyas y pesan gigas.'
} else {
    $faltan = @()
    foreach ($e in $esperadas.GetEnumerator()) {
        $hay = Get-ChildItem -Path $Isos -Filter $e.Value -File -ErrorAction SilentlyContinue
        if (-not $hay) { $faltan += $e.Key }
    }
    if ($faltan.Count -eq 0) {
        Resultado 'Imagenes de instalacion' 'ok' ("las cinco estan en {0}" -f $Isos)
    } else {
        Resultado 'Imagenes de instalacion' 'aviso' ("faltan: {0}" -f ($faltan -join ', ')) `
            'Descargalas antes de crear las maquinas que las necesitan. El resto del laboratorio arranca sin ellas.'
    }
}

# ------------------------------------------------------------ 8. Privilegios
$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$esAdmin = (New-Object Security.Principal.WindowsPrincipal $id).IsInRole(
    [Security.Principal.WindowsBuiltInRole]::Administrator)
if ($esAdmin) {
    Resultado 'Privilegios' 'ok' 'la sesion es de administrador'
} else {
    Resultado 'Privilegios' 'aviso' 'la sesion no es de administrador' `
        'Algunos pasos de la instalacion lo necesitan. El uso diario del laboratorio, no.'
}

# ----------------------------------------------------------------- resumen
Write-Host ''
if ($script:Bloqueantes -gt 0) {
    $frase = if ($script:Bloqueantes -eq 1) { 'Una cosa impide arrancar' }
             else { "{0} cosas impiden arrancar" -f $script:Bloqueantes }
    $cola  = if ($script:Avisos -eq 0) { '.' }
             elseif ($script:Avisos -eq 1) { ', y queda un aviso.' }
             else { ", y quedan {0} avisos." -f $script:Avisos }
    Write-Host ($frase + $cola) -ForegroundColor Red
    Write-Host 'Resuelve las que salen como FALTA y vuelve a pasar esta comprobacion.' -ForegroundColor Red
    exit 1
}
if ($script:Avisos -gt 0) {
    $aviso = if ($script:Avisos -eq 1) { 'Nada impide arrancar. Queda un aviso, que conviene leer.' }
             else { "Nada impide arrancar. Quedan {0} avisos, que conviene leer." -f $script:Avisos }
    Write-Host $aviso -ForegroundColor Yellow
    Write-Host 'Continua con docs/instalacion.md.' -ForegroundColor Cyan
    exit 0
}
Write-Host 'Requisitos correctos. Continua con docs/instalacion.md.' -ForegroundColor Green
exit 0
