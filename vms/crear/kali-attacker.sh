#!/usr/bin/env bash
#
# Crea la maquina atacante del laboratorio.
#
# Instalacion desatendida mediante preseed servido por HTTP desde el host, de
# modo que la maquina se puede rehacer identica en cualquier momento. La consola
# grafica queda expuesta por VNC en el puerto 5910 para poder seguir
# la instalacion desde el navegador sin instalar ningun cliente.
#
# El kernel y el initrd se indican a mano porque el autodetector de virt-install
# no reconoce el arbol de instalacion de Kali y falla con "Could not find an
# installable distribution", aunque la ISO si trae install.amd/vmlinuz.

set -euo pipefail

NOMBRE="kali-attacker"
# LAS IMAGENES SE BUSCAN EN EL ALMACEN DEL LABORATORIO
#
# Antes apuntaban a la carpeta de descargas de un equipo concreto, y eso rompia
# la reconstruccion en cualquier otro sitio. Peor: el 15 de agosto de 2026 un
# `virsh undefine --remove-all-storage` se llevo por delante dos ISO que estaban
# montadas como lector, y eran descargas del usuario y no del laboratorio.
#
# Desde entonces las imagenes viven en /var/lib/libvirt/isos marcadas como
# inmutables, y se traen con `iso-al-laboratorio`. Si falta alguna, el guion lo
# dice y para, en lugar de arrancar una maquina sin instalador.
ALMACEN=/var/lib/libvirt/isos
ISO="$ALMACEN/kali-linux-2025.2-installer-amd64.iso"
DISCO="/var/lib/libvirt/images/${NOMBRE}.qcow2"
PUERTO_VNC=5910
MAC="52:54:00:10:00:10"

[[ -r "$ISO" ]] || { echo "No se encuentra la ISO: $ISO" >&2; exit 1; }
curl -sf -o /dev/null "http://10.10.10.1:8000/${NOMBRE}.cfg" \
    || { echo "El servidor de preseed no responde. Arranca: systemctl start preseed-http" >&2; exit 1; }

if virsh dominfo "$NOMBRE" >/dev/null 2>&1; then
    echo "La maquina $NOMBRE ya existe. Para rehacerla:"
    # Nunca con --remove-all-storage: libvirt borra todo el almacenamiento
    # del dominio, incluidas las ISO montadas como lector de solo lectura.
    echo "  virsh destroy $NOMBRE; virsh undefine $NOMBRE"
    echo "  rm -f $DISCO"
    exit 1
fi

virt-install \
    --name "$NOMBRE" \
    --memory 4096 \
    --vcpus 2 \
    --cpu host-passthrough \
    --disk "path=${DISCO},size=40,format=qcow2,bus=virtio,discard=unmap" \
    --location "${ISO},kernel=install.amd/vmlinuz,initrd=install.amd/initrd.gz" \
    --extra-args "auto=true priority=critical preseed/url=http://10.10.10.1:8000/${NOMBRE}.cfg hostname=${NOMBRE} domain=attack.cyber.lab" \
    --network "bridge=br-attack,model=virtio,mac=${MAC}" \
    --graphics "vnc,listen=0.0.0.0,port=${PUERTO_VNC}" \
    --video virtio \
    --osinfo debian12 \
    --noautoconsole \
    --wait 0

echo "Instalacion lanzada. Consola VNC en el puerto ${PUERTO_VNC}."
echo "Direccion asignada por DHCP segun la MAC: 10.10.10.10"
