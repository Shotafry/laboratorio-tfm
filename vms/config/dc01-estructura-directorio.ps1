# Crea la estructura del directorio de corp.cyber.lab.
#
# Se ejecuta con:  win-exec dc01 --fichero dc01-estructura-directorio.ps1
#
# Es idempotente: comprueba antes de crear, asi que se puede volver a lanzar
# sobre un dominio a medio montar sin que reviente ni duplique nada.
#
# Criterio de diseno: una organizacion pequena pero verosimil. Separar usuarios
# por departamento y equipos por tipo es lo que permite despues delegar permisos
# y aplicar directivas distintas, que es de lo que va el minimo privilegio. Un
# dominio con todo colgando del contenedor por defecto no deja demostrar nada.
#
# Todas las personas son ficticias. No corresponden a nadie real.

$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory

$Raiz = (Get-ADDomain).DistinguishedName
$Clave = ConvertTo-SecureString 'CyberLab.2026' -AsPlainText -Force

# Ojo con devolver valores desde una funcion de PowerShell: todo lo que la
# funcion escriba en el canal de salida forma parte de lo que devuelve, mensajes
# incluidos. Por eso esta no devuelve nada y los nombres distinguidos se
# construyen fuera, donde se ven de un vistazo.
function Nueva-OU {
    param([string]$Nombre, [string]$Padre)
    $dn = "OU=$Nombre,$Padre"
    if (Get-ADOrganizationalUnit -Filter "DistinguishedName -eq '$dn'" -ErrorAction SilentlyContinue) {
        Write-Output "  ya existia: $dn"
    } else {
        # La proteccion contra borrado accidental se deja activa a proposito:
        # es la configuracion recomendada y obliga a quitarla de forma explicita
        # antes de borrar una unidad entera.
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
# Una aplicacion que se autentica contra el directorio necesita su propia cuenta
# con nombre de servicio registrado. Se crea aqui porque forma parte de la
# estructura, igual que en cualquier dominio con aplicaciones internas.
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
# GG_Sistemas administra los equipos del dominio, pero no es administrador del
# dominio. La diferencia importa: un tecnico que necesita unir equipos y
# reiniciarlos no necesita poder crear controladores de dominio.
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
