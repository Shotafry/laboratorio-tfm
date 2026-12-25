# Instalación

El laboratorio se construyó en agosto de 2026 en un portátil con WSL2. Esta guía se ha escrito a partir de los ficheros del repositorio y no se ha vuelto a probar en un equipo limpio, así que conviene leer cada guion antes de ejecutarlo.

Las rutas de los guiones suponen que el repositorio está en `/opt/cyber-lab` y que la distribución de WSL se llama `cyber-lab`.

## Requisitos

Desde PowerShell, en la carpeta del repositorio:

```powershell
.\bootstrap.ps1
```

Corrige todo lo que aparezca como `FALTA` antes de continuar. En muchos equipos el arranque seguro impide la virtualización anidada y hay que desactivarlo en la BIOS.

## Distribución de WSL

Importa una imagen de Debian 13 en una carpeta que no se sincronice con la nube, porque el disco llega a ocupar más de 150 GB:

```powershell
wsl --import cyber-lab C:\cyber-lab\wsl <imagen-debian.tar>
```

El resto de órdenes se ejecutan como `root` dentro de la distribución. Enlaza el repositorio e instala los paquetes:

```bash
ln -s /mnt/c/<ruta-del-repositorio> /opt/cyber-lab
apt install qemu-system-x86 qemu-utils libvirt-daemon-system libvirt-clients \
    virtinst ovmf genisoimage nftables chrony curl openssl python3-pip novnc websockify
pip install --break-system-packages pywinrm
```

Docker y su complemento Compose se instalan desde el [repositorio oficial](https://docs.docker.com/engine/install/debian/).

Crea los enlaces a las órdenes del laboratorio en `/usr/local/bin`:

```bash
bash /opt/cyber-lab/scripts/instalar-ordenes.sh
```

## Red, cortafuegos y hora

```bash
cd /opt/cyber-lab

# Docker deja el filtrado de paquetes en manos de nftables
cp docker/daemon.json /etc/docker/daemon.json
systemctl restart docker

# Servidor de hora de las cuatro redes
cp scripts/chrony-lab.conf /etc/chrony/conf.d/cyber-lab.conf
systemctl restart chrony

# Reglas de nftables antes de que arranquen los puentes
cp scripts/lab-firewall.service /etc/systemd/system/
systemctl enable --now lab-firewall

# Las cuatro redes de libvirt
for red in attack dmz corp soc; do
    virsh net-define "vms/redes/lab-$red.xml"
    virsh net-autostart "lab-$red"
    virsh net-start "lab-$red"
done
```

Comprueba el resultado con `lab status`: las cuatro redes deben estar activas y la política del cortafuegos debe ser `drop`.

## Imágenes de instalación

| Máquina | Fichero esperado |
| --- | --- |
| `kali-attacker` | `kali-linux-2025.2-installer-amd64.iso` |
| `linux-victim` | `debian-13.1.0-amd64-DVD-1.iso` |
| `dc01` | `WindowsSERVER_EVAL_x64FRE_es-es.iso` |
| `ws01` | `Win11_*_x64.iso` |
| `dc01` y `ws01` | `virtio-win-*.iso` |
| `metasploitable2` | `Metasploitable.vmdk` |

Cópialas al almacén del laboratorio, `/var/lib/libvirt/isos`:

```bash
iso-al-laboratorio /mnt/c/<ruta>/kali-linux-2025.2-installer-amd64.iso
```

La orden marca cada copia como inmutable. Si usas otra versión de Kali o de Debian, cambia el nombre en el guion de `vms/crear/`.

> [!WARNING]
> No uses `virsh undefine --remove-all-storage`. Borra también las imágenes ISO que la máquina tenga montadas. Para rehacer una máquina, sigue las órdenes que muestra su guion de creación.

## Máquinas virtuales

Las instalaciones de Kali y Debian leen su configuración por HTTP y descargan paquetes, así que necesitan el servidor de preseed y salida a Internet:

```bash
mkdir -p /srv/preseed && cp vms/preseed/*.cfg /srv/preseed/
cp scripts/preseed-http.service /etc/systemd/system/
systemctl start preseed-http
lab net internet on

bash vms/crear/kali-attacker.sh
bash vms/crear/linux-victim.sh
bash vms/crear/metasploitable2.sh
bash vms/crear/dc01.sh
bash vms/crear/ws01.sh
```

Para seguir una instalación, `pantalla <máquina>` guarda una captura de su consola en un fichero PNG. Cuando terminen todas:

```bash
systemctl stop preseed-http
lab net internet off
```

Las credenciales iniciales son iguales en todas las máquinas salvo en Metasploitable 2:

| Sistema | Usuario | Contraseña |
| --- | --- | --- |
| Kali y Debian | `analista` | `CyberLab.2026` |
| Windows | `Administrador` | `CyberLab.2026` |
| Metasploitable 2 | `msfadmin` | `msfadmin` |

Están escritas en `vms/preseed`, `vms/unattend`, `vms/config` y `scripts/win-exec`. Cámbialas ahí si el laboratorio va a ser accesible desde otros equipos.

## Dominio de Active Directory

```bash
win-exec dc01 --fichero vms/config/dc01-promocionar.ps1
# dc01 se reinicia al terminar
win-exec dc01 --fichero vms/config/dc01-estructura-directorio.ps1
win-exec ws01 --fichero vms/config/ws01-unir-dominio.ps1
```

El dominio es `corp.cyber.lab`. El segundo guion crea las unidades organizativas, los grupos y cinco usuarios ficticios.

## Servicios en contenedor

DVWA, Juice Shop y nginx arrancan con los perfiles `recon`, `exploit` y `soc` de `lab`. nginx necesita antes los certificados del laboratorio:

```bash
bash proteccion/emitir-certificados.sh
```

Wazuh, Greenbone, Keycloak y Gophish se configuran por separado. Los pasos están en [Servicios en contenedor](servicios.md).

## Desinstalación

```powershell
.\teardown.ps1 -Simular   # lista lo que se borraría
.\teardown.ps1            # pide confirmación y borra
```

Las imágenes ISO de la carpeta de Windows se conservan salvo que se añada `-TambienIsos`.

## Problemas conocidos

| Síntoma | Causa | Solución |
| --- | --- | --- |
| La máquina queda en pausa con `KVM: entry failed, hardware error` | El firmware OVMF con arranque seguro no funciona en KVM anidado sobre WSL2 | Usar la variante sin arranque seguro, como hacen `dc01.sh` y `ws01.sh` |
| La instalación de Windows 11 se detiene a preguntar la edición | La imagen incluye varias ediciones y no se ha indicado la clave genérica | Mantener el bloque `ProductKey` de `ws01-autounattend.xml` |
| No se puede iniciar sesión en Windows 11 al terminar | El administrador integrado queda deshabilitado en las versiones de cliente | Mantener la cuenta local que crea el fichero de respuestas |
| Un segmento no arranca y muestra `already in use` | WSL se reinició y el puente quedó sin libvirt | `lab up` retira el puente y lo vuelve a crear |
| El anfitrión cierra las máquinas de golpe | Memoria agotada | Usar un perfil más ligero |
| Los eventos llegan con la hora desplazada | El reloj de las máquinas se atrasa al hibernar el equipo | `lab resume` y `lab up` miden el desfase y lo corrigen |
