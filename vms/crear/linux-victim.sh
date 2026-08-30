#!/usr/bin/env bash
#
# Crea la victima Linux del segmento corporativo.
#
# Dos discos. El primero es el sistema. El segundo, de 4 GB, es el que se
# adquiere con dc3dd y se analiza en Autopsy durante el ejercicio forense, y por
# eso se deja fuera del particionado automatico del instalador.

set -euo pipefail

NOMBRE="linux-victim"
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
ISO="$ALMACEN/debian-13.1.0-amd64-DVD-1.iso"
DISCO="/var/lib/libvirt/images/${NOMBRE}.qcow2"
DISCO_FORENSE="/var/lib/libvirt/images/${NOMBRE}-datos.qcow2"
PUERTO_VNC=5920
MAC="52:54:00:30:00:20"
PRESEED="http://10.10.30.1:8000/${NOMBRE}.cfg"

[[ -r "$ISO" ]] || { echo "No se encuentra la ISO: $ISO" >&2; exit 1; }
curl -sf -o /dev/null "$PRESEED" \
    || { echo "El servidor de preseed no responde en $PRESEED" >&2; exit 1; }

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
    --memory 2048 \
    --vcpus 2 \
    --cpu host-passthrough \
    --disk "path=${DISCO},size=15,format=qcow2,bus=virtio,discard=unmap" \
    --disk "path=${DISCO_FORENSE},size=4,format=qcow2,bus=virtio,discard=unmap" \
    --location "${ISO},kernel=install.amd/vmlinuz,initrd=install.amd/initrd.gz" \
    --extra-args "auto=true priority=critical preseed/url=${PRESEED} hostname=${NOMBRE} domain=corp.cyber.lab" \
    --network "bridge=br-corp,model=virtio,mac=${MAC}" \
    --graphics "vnc,listen=0.0.0.0,port=${PUERTO_VNC}" \
    --video virtio \
    --osinfo debian12 \
    --noautoconsole \
    --wait 0

echo "Instalacion lanzada. Consola VNC en el puerto ${PUERTO_VNC}."
echo "Direccion asignada por DHCP segun la MAC: 10.10.30.20"
echo "Segundo disco para adquisicion forense: ${DISCO_FORENSE}"
