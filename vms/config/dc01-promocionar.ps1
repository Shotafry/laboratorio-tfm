# Convierte dc01 en controlador del dominio corp.cyber.lab. La maquina se reinicia
# al terminar y la sesion remota se corta.
#
# Uso: win-exec dc01 --fichero vms/config/dc01-promocionar.ps1

$ErrorActionPreference = 'Stop'

$Dominio = 'corp.cyber.lab'
$NetBIOS = 'CORP'

Write-Output "== Estado de partida =="
Write-Output "Equipo: $env:COMPUTERNAME"
Write-Output "Dominio actual: $((Get-WmiObject Win32_ComputerSystem).Domain)"

# El rol incluye el servidor DNS del dominio.
Write-Output ""
Write-Output "== Instalando el rol de servicios de dominio =="
$rol = Install-WindowsFeature -Name AD-Domain-Services -IncludeManagementTools
Write-Output "Resultado: $($rol.ExitCode). Reinicio necesario: $($rol.RestartNeeded)"

Import-Module ADDSDeployment

# Contrasena del modo de restauracion (DSRM). En produccion debe ser distinta de la
# del administrador.
$dsrm = ConvertTo-SecureString 'CyberLab.2026' -AsPlainText -Force

Write-Output ""
Write-Output "== Promocionando a controlador de dominio de $Dominio =="

Install-ADDSForest `
    -DomainName $Dominio `
    -DomainNetbiosName $NetBIOS `
    -SafeModeAdministratorPassword $dsrm `
    -InstallDns `
    -DomainMode 'WinThreshold' `
    -ForestMode 'WinThreshold' `
    -DatabasePath 'C:\Windows\NTDS' `
    -LogPath 'C:\Windows\NTDS' `
    -SysvolPath 'C:\Windows\SYSVOL' `
    -NoRebootOnCompletion:$false `
    -Force
