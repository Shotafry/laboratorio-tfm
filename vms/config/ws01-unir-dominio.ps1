# Une ws01 al dominio corp.cyber.lab, en la unidad organizativa Equipos para que
# reciba sus directivas. La maquina se reinicia al terminar.
#
# Uso: win-exec ws01 --fichero vms/config/ws01-unir-dominio.ps1

$ErrorActionPreference = 'Stop'

$Dominio = 'corp.cyber.lab'
$OU = 'OU=Equipos,OU=CORP,DC=corp,DC=cyber,DC=lab'

Write-Output "== Estado de partida =="
Write-Output "Equipo: $env:COMPUTERNAME"
Write-Output "Dominio actual: $((Get-WmiObject Win32_ComputerSystem).Domain)"

Write-Output ""
Write-Output "== Comprobacion previa de nombres =="
# Comprueba el DNS: sin los registros SRV del dominio, la union falla con un error
# que no menciona la causa.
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
