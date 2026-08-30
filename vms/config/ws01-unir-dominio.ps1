# Une ws01 al dominio corp.cyber.lab.
#
# Se ejecuta con:  win-exec ws01 --fichero ws01-unir-dominio.ps1
#
# El equipo se deja en la unidad organizativa de equipos en lugar de en el
# contenedor por defecto. Importa: las directivas de grupo se aplican por unidad
# organizativa, y un equipo que cae en el contenedor por defecto solo recibe las
# del dominio entero. Dicho de otro modo, si el puesto no esta donde toca, el
# bastionado que se le aplique despues no le llega.
#
# La maquina se reinicia al terminar. Eso corta la sesion de administracion
# remota, cosa esperada.

$ErrorActionPreference = 'Stop'

$Dominio = 'corp.cyber.lab'
$OU = 'OU=Equipos,OU=CORP,DC=corp,DC=cyber,DC=lab'

Write-Output "== Estado de partida =="
Write-Output "Equipo: $env:COMPUTERNAME"
Write-Output "Dominio actual: $((Get-WmiObject Win32_ComputerSystem).Domain)"

Write-Output ""
Write-Output "== Comprobacion previa de nombres =="
# Sin resolver los registros de servicio del dominio no hay union posible, y el
# error que da la union en ese caso no dice que el problema es de nombres. Se
# comprueba antes para que el fallo, si lo hay, se explique solo.
$srv = Resolve-DnsName -Name "_ldap._tcp.dc._msdcs.$Dominio" -Type SRV -ErrorAction SilentlyContinue
if (-not $srv) {
    throw "No se resuelven los registros de servicio de $Dominio. Revisa que el servidor de nombres del equipo sea dc01 (10.10.30.10)."
}
$srv | Where-Object { $_.Type -eq 'SRV' } |
    Select-Object Name, NameTarget, Port | Format-Table -AutoSize

Write-Output "== Uniendo al dominio =="
$clave = ConvertTo-SecureString 'CyberLab.2026' -AsPlainText -Force
$credencial = New-Object System.Management.Automation.PSCredential("CORP\Administrador", $clave)

Add-Computer -DomainName $Dominio `
             -Credential $credencial `
             -OUPath $OU `
             -Force `
             -Restart
