#!/usr/bin/env bash
# Crea dc01, el controlador de dominio: Windows Server 2022 en la red corporativa.
# La instalacion es desatendida, con vms/unattend/dc01-autounattend.xml.
#
# Disco SATA y tarjeta e1000e para no inyectar controladores virtio durante la
# instalacion. Se usa OVMF sin arranque seguro porque KVM anidado en WSL2 no
# admite la otra variante ("KVM: entry failed, hardware error").

set -euo pipefail

LAB_DIR=/opt/cyber-lab
IMAGENES=/var/lib/libvirt/images
# Las imagenes se leen del almacen del laboratorio. Se copian con iso-al-laboratorio.
ALMACEN=/var/lib/libvirt/isos
ISOS="$ALMACEN"

ISO_RESPUESTAS="$IMAGENES/dc01-respuestas.iso"
DISCO="$IMAGENES/dc01.qcow2"

# Se usa la version mas alta de virtio.
ORIGEN_SERVER="$ISOS/WindowsSERVER_EVAL_x64FRE_es-es.iso"
ORIGEN_VIRTIO=$(ls -1v "$ISOS"/virtio-win-*.iso 2>/dev/null | tail -1)

[ -f "$ORIGEN_SERVER" ] || { echo "Falta la imagen de Windows Server: $ORIGEN_SERVER" >&2; exit 1; }
[ -n "$ORIGEN_VIRTIO" ] || { echo "No hay ninguna imagen virtio-win-*.iso en $ISOS" >&2; exit 1; }

ISO_SERVER=$("$LAB_DIR/scripts/iso-al-laboratorio" "$ORIGEN_SERVER")
ISO_VIRTIO=$("$LAB_DIR/scripts/iso-al-laboratorio" "$ORIGEN_VIRTIO")
echo "Usando $(basename "$ISO_VIRTIO")"

if virsh dominfo dc01 >/dev/null 2>&1; then
    # No usar --remove-all-storage: borra tambien las ISO montadas.
    echo "dc01 ya existe. Para rehacerla:" >&2
    echo "  virsh destroy dc01; virsh undefine dc01 --nvram" >&2
    echo "  rm -f $DISCO $ISO_RESPUESTAS" >&2
    exit 1
fi

# El instalador busca autounattend.xml en la raiz de las unidades conectadas.
echo "Preparando la imagen del fichero de respuestas"
TRABAJO=$(mktemp -d)
cp "$LAB_DIR/vms/unattend/dc01-autounattend.xml" "$TRABAJO/autounattend.xml"
genisoimage -quiet -J -r -V RESPUESTAS -o "$ISO_RESPUESTAS" "$TRABAJO"
rm -rf "$TRABAJO"

echo "Creando el disco de 60 GB"
qemu-img create -f qcow2 "$DISCO" 60G >/dev/null

echo "Lanzando la instalacion desatendida"
virt-install \
    --name dc01 \
    --memory 4096 \
    --vcpus 2 \
    --cpu host-passthrough \
    --machine q35 \
    --boot cdrom,hd,loader=/usr/share/OVMF/OVMF_CODE_4M.fd,loader.readonly=yes,loader.type=pflash,loader.secure=no,nvram.template=/usr/share/OVMF/OVMF_VARS_4M.fd \
    --disk "path=$DISCO,format=qcow2,bus=sata" \
    --disk "path=$ISO_SERVER,device=cdrom,bus=sata,readonly=on" \
    --disk "path=$ISO_RESPUESTAS,device=cdrom,bus=sata,readonly=on" \
    --disk "path=$ISO_VIRTIO,device=cdrom,bus=sata,readonly=on" \
    --network network=lab-corp,model=e1000e \
    --graphics vnc,port=5930,listen=0.0.0.0,keymap=es \
    --video model.type=vga,model.vram=65536 \
    --channel unix,target.type=virtio,target.name=org.qemu.guest_agent.0 \
    --os-variant win2k22 \
    --noautoconsole

echo "dc01 instalandose. Consola web en el puerto 6930."
