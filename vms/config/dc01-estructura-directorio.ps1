# Crea las unidades organizativas, los grupos y los usuarios de corp.cyber.lab.
# Se puede ejecutar varias veces. Las personas son ficticias.
#
# Uso: win-exec dc01 --fichero vms/config/dc01-estructura-directorio.ps1

$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory

$Raiz = (Get-ADDomain).DistinguishedName
$Clave = ConvertTo-SecureString 'CyberLab.2026' -AsPlainText -Force

# No devuelve nada: PowerShell incluiria los mensajes en el valor de retorno.
function Nueva-OU {
    param([string]$Nombre, [string]$Padre)
    $dn = "OU=$Nombre,$Padre"
    if (Get-ADOrganizationalUnit -Filter "DistinguishedName -eq '$dn'" -ErrorAction SilentlyContinue) {
        Write-Output "  ya existia: $dn"
    } else {
        # Protegida contra el borrado accidental, como recomienda Microsoft.
        New-ADOrganizationalUnit -Name $Nombre -Path $Padre -ProtectedFromAccidentalDeletion $true
        Write-Output "  creada: $dn"
    }
}

function Nuevo-Grupo {
    param([string]$Nombre, [string]$Ruta, [string]$Descripcion)
    if (Get-ADGroup -Filter "Name -eq '$Nombre'" -ErrorAction SilentlyContinue) {
        Write-Output "  ya existia: $Nombre"
    } else {
        New-ADGroup -Name $Nombre -GroupScope Global -GroupCategory Security `
                    -Path $Ruta -Description $Descripcion
        Write-Output "  creado: $Nombre"
    }
}

function Nuevo-Usuario {
    param([string]$Cuenta, [string]$Nombre, [string]$Apellidos,
          [string]$Puesto, [string]$Ruta, [string]$Grupo)
    if (Get-ADUser -Filter "SamAccountName -eq '$Cuenta'" -ErrorAction SilentlyContinue) {
        Write-Output "  ya existia: $Cuenta"
    } else {
        New-ADUser -Name "$Nombre $Apellidos" `
                   -GivenName $Nombre -Surname $Apellidos `
                   -SamAccountName $Cuenta `
                   -UserPrincipalName "$Cuenta@corp.cyber.lab" `
                   -Title $Puesto `
                   -Path $Ruta `
                   -AccountPassword $Clave `
                   -Enabled $true `
                   -ChangePasswordAtLogon $false
        Write-Output "  creado: $Cuenta ($Nombre $Apellidos, $Puesto)"
    }
    if ($Grupo) { Add-ADGroupMember -Identity $Grupo -Members $Cuenta -ErrorAction SilentlyContinue }
}

$ouCorp      = "OU=CORP,$Raiz"
$ouUsuarios  = "OU=Usuarios,$ouCorp"
$ouEquipos   = "OU=Equipos,$ouCorp"
$ouGrupos    = "OU=Grupos,$ouCorp"
$ouServicios = "OU=Servicios,$ouCorp"
$ouIT        = "OU=Sistemas,$ouUsuarios"
$ouRRHH      = "OU=Personal,$ouUsuarios"
$ouVentas    = "OU=Ventas,$ouUsuarios"

Write-Output "== Unidades organizativas =="
Nueva-OU 'CORP'      $Raiz
Nueva-OU 'Usuarios'  $ouCorp
Nueva-OU 'Equipos'   $ouCorp
Nueva-OU 'Grupos'    $ouCorp
Nueva-OU 'Servicios' $ouCorp
Nueva-OU 'Sistemas'  $ouUsuarios
Nueva-OU 'Personal'  $ouUsuarios
Nueva-OU 'Ventas'    $ouUsuarios

Write-Output ""
Write-Output "== Grupos de seguridad =="
Nuevo-Grupo 'GG_Sistemas'     $ouGrupos 'Administracion de sistemas e infraestructura'
Nuevo-Grupo 'GG_Personal'     $ouGrupos 'Departamento de personal'
Nuevo-Grupo 'GG_Ventas'       $ouGrupos 'Departamento comercial'
Nuevo-Grupo 'GG_Soporte'      $ouGrupos 'Soporte a usuarios, sin permisos de administracion'
Nuevo-Grupo 'GG_Servicios'    $ouGrupos 'Cuentas de servicio de aplicaciones'

Write-Output ""
Write-Output "== Usuarios =="
Nuevo-Usuario 'a.marin'  'Ana'   'Marin Costa'  'Administradora de sistemas' $ouIT     'GG_Sistemas'
Nuevo-Usuario 'd.serra'  'Diego' 'Serra Bueno'  'Tecnico de soporte'         $ouIT     'GG_Soporte'
Nuevo-Usuario 'l.pardo'  'Laura' 'Pardo Gil'    'Responsable de personal'    $ouRRHH   'GG_Personal'
Nuevo-Usuario 'h.vidal'  'Hugo'  'Vidal Sanz'   'Comercial'                  $ouVentas 'GG_Ventas'
Nuevo-Usuario 'm.leon'   'Marta' 'Leon Ruiz'    'Responsable comercial'      $ouVentas 'GG_Ventas'

Write-Output ""
Write-Output "== Cuenta de servicio =="
# Cuenta de servicio con SPN registrado.
if (-not (Get-ADUser -Filter "SamAccountName -eq 'svc_informes'" -ErrorAction SilentlyContinue)) {
    New-ADUser -Name 'Servicio de informes' `
               -SamAccountName 'svc_informes' `
               -UserPrincipalName 'svc_informes@corp.cyber.lab' `
               -Description 'Cuenta de servicio de la aplicacion interna de informes' `
               -Path $ouServicios `
               -AccountPassword $Clave `
               -Enabled $true `
               -PasswordNeverExpires $true
    Add-ADGroupMember -Identity 'GG_Servicios' -Members 'svc_informes'
    Write-Output "  creada: svc_informes"
} else {
    Write-Output "  ya existia: svc_informes"
}
setspn -S "HTTP/informes.corp.cyber.lab" CORP\svc_informes 2>&1 | Out-String

Write-Output ""
Write-Output "== Delegacion de minimo privilegio =="
# GG_Sistemas entra en el grupo Administradores, no en Administradores del dominio.
Add-ADGroupMember -Identity 'Administradores' -Members 'GG_Sistemas' -ErrorAction SilentlyContinue
Write-Output "  GG_Sistemas anadido a Administradores locales del dominio"

Write-Output ""
Write-Output "== Resultado =="
Get-ADOrganizationalUnit -Filter * -SearchBase $ouCorp |
    Select-Object -ExpandProperty DistinguishedName | Sort-Object
Write-Output ""
Get-ADUser -Filter * -SearchBase $ouCorp -Properties Title |
    Select-Object SamAccountName, Name, Title | Format-Table -AutoSize
Get-ADGroup -Filter * -SearchBase $ouGrupos |
    Select-Object Name, GroupScope | Format-Table -AutoSize
