#!/usr/bin/env bash
# Crea linux-victim, el servidor Debian de la red corporativa.
# Tiene un segundo disco de 4 GB para el ejercicio de analisis forense.

set -euo pipefail

NOMBRE="linux-victim"
# Las imagenes se leen del almacen del laboratorio. Se copian con iso-al-laboratorio.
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
    # No usar --remove-all-storage: borra tambien las ISO montadas.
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
