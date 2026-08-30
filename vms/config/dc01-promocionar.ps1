# Promociona dc01 a controlador de dominio del bosque corp.cyber.lab.
#
# El nombre del dominio sigue la convencion del resto del laboratorio, donde
# cada segmento es <segmento>.cyber.lab. La red corporativa de libvirt ya declara
# corp.cyber.lab y linux-victim ya nace en ese dominio, asi que el directorio se
# monta sobre el espacio de nombres que ya existia.
#
# Se ejecuta con:  win-exec dc01 --fichero dc01-promocionar.ps1
#
# La maquina se reinicia al terminar. Eso corta la sesion de administracion
# remota, cosa esperada: la orden de promocion informa del reinicio y luego se
# pierde la conexion. Se comprueba el resultado volviendo a conectar despues.

$ErrorActionPreference = 'Stop'

$Dominio = 'corp.cyber.lab'
$NetBIOS = 'CORP'

Write-Output "== Estado de partida =="
Write-Output "Equipo: $env:COMPUTERNAME"
Write-Output "Dominio actual: $((Get-WmiObject Win32_ComputerSystem).Domain)"

# El rol trae consigo el servidor DNS, que es lo que convierte a esta maquina en
# la referencia de nombres del segmento corporativo.
Write-Output ""
Write-Output "== Instalando el rol de servicios de dominio =="
$rol = Install-WindowsFeature -Name AD-Domain-Services -IncludeManagementTools
Write-Output "Resultado: $($rol.ExitCode). Reinicio necesario: $($rol.RestartNeeded)"

Import-Module ADDSDeployment

# Contrasena del modo de restauracion de servicios de directorio. En un entorno
# real seria distinta de la del administrador y estaria custodiada aparte; aqui
# se mantiene la del laboratorio porque el entorno es aislado y desechable.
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
