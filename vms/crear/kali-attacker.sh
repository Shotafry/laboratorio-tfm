#!/usr/bin/env bash
# Crea kali-attacker, la maquina atacante.
# La instalacion es desatendida, con preseed servido por HTTP. La consola VNC
# queda en el puerto 5910.
#
# El kernel y el initrd se indican a mano porque virt-install no reconoce la
# imagen de Kali.

set -euo pipefail

NOMBRE="kali-attacker"
# Las imagenes se leen del almacen del laboratorio. Se copian con iso-al-laboratorio.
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
    # No usar --remove-all-storage: borra tambien las ISO montadas.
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
