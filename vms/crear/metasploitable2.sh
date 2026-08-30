#!/usr/bin/env bash
#
# Despliega Metasploitable2 en la DMZ.
#
# Es una imagen de 2012 sobre Ubuntu 8.04, asi que no entiende virtio: su kernel
# es anterior. Por eso se define con maquina i440fx, disco IDE y tarjeta e1000,
# que son los que ese sistema sabe manejar.
#
# La imagen se distribuye en formato VMware y se convierte a qcow2 con qemu-img.

set -euo pipefail

NOMBRE="metasploitable2"
ORIGEN="${ORIGEN_VMDK:-/var/lib/libvirt/isos/Metasploitable.vmdk}"
DISCO="/var/lib/libvirt/images/${NOMBRE}.qcow2"
PUERTO_VNC=5950
MAC="52:54:00:20:00:10"

if [[ ! -f "$DISCO" ]]; then
    [[ -r "$ORIGEN" ]] || { echo "Falta la imagen original: $ORIGEN" >&2; exit 1; }
    echo "Convirtiendo la imagen de VMware a qcow2..."
    qemu-img convert -p -f vmdk -O qcow2 "$ORIGEN" "$DISCO"
fi

if virsh dominfo "$NOMBRE" >/dev/null 2>&1; then
    echo "La maquina $NOMBRE ya existe."
    exit 0
fi

# Reserva de direccion por MAC, para que la maquina tenga siempre la misma.
virsh net-update lab-dmz add ip-dhcp-host \
    "<host mac='${MAC}' name='${NOMBRE}' ip='10.10.20.10'/>" \
    --live --config >/dev/null 2>&1 || true

virt-install \
    --name "$NOMBRE" \
    --memory 512 \
    --vcpus 1 \
    --machine pc \
    --import \
    --disk "path=${DISCO},format=qcow2,bus=ide" \
    --network "bridge=br-dmz,model=e1000,mac=${MAC}" \
    --graphics "vnc,listen=0.0.0.0,port=${PUERTO_VNC}" \
    --osinfo detect=off,name=generic \
    --noautoconsole

echo "Metasploitable2 arrancada. Consola VNC en el puerto ${PUERTO_VNC}."
echo "Direccion reservada: 10.10.20.10"
