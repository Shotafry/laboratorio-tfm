#!/usr/bin/env bash
# Crea ws01, el puesto de trabajo: Windows 11 Pro en la red corporativa.
# La instalacion es desatendida, con vms/unattend/ws01-autounattend.xml, que
# tambien omite las comprobaciones de TPM y arranque seguro.
#
# Disco SATA y tarjeta e1000e para no inyectar controladores virtio durante la
# instalacion. Se usa OVMF sin arranque seguro porque KVM anidado en WSL2 no
# admite la otra variante ("KVM: entry failed, hardware error").

set -euo pipefail

LAB_DIR=/opt/cyber-lab
IMAGENES=/var/lib/libvirt/images
ISOS=/var/lib/libvirt/isos
# Las imagenes se leen del almacen del laboratorio. Se copian con iso-al-laboratorio.
ALMACEN=/var/lib/libvirt/isos
DESCARGAS="$ALMACEN"

ISO_RESPUESTAS="$IMAGENES/ws01-respuestas.iso"
DISCO="$IMAGENES/ws01.qcow2"

ISO_WIN11=$(ls -1 "$ISOS"/Win11_*_x64.iso 2>/dev/null | tail -1 || true)
if [ -z "$ISO_WIN11" ]; then
    ORIGEN=$(ls -1 "$DESCARGAS"/Win11_*_x64.iso 2>/dev/null | tail -1 || true)
    [ -n "$ORIGEN" ] || { echo "No hay ninguna imagen Win11_*_x64.iso ni en $ISOS ni en las descargas" >&2; exit 1; }
    ISO_WIN11=$("$LAB_DIR/scripts/iso-al-laboratorio" "$ORIGEN")
fi

ISO_VIRTIO=$(ls -1v "$ISOS"/virtio-win-*.iso 2>/dev/null | tail -1 || true)
[ -n "$ISO_VIRTIO" ] || { echo "No hay ninguna imagen virtio-win-*.iso en $ISOS" >&2; exit 1; }
echo "Usando $(basename "$ISO_WIN11") y $(basename "$ISO_VIRTIO")"

if virsh dominfo ws01 >/dev/null 2>&1; then
    # No usar --remove-all-storage: borra tambien las ISO montadas.
    echo "ws01 ya existe. Para rehacerla:" >&2
    echo "  virsh destroy ws01; virsh undefine ws01 --nvram" >&2
    echo "  rm -f $DISCO $ISO_RESPUESTAS" >&2
    exit 1
fi

# El instalador busca autounattend.xml en la raiz de las unidades conectadas.
echo "Preparando la imagen del fichero de respuestas"
TRABAJO=$(mktemp -d)
cp "$LAB_DIR/vms/unattend/ws01-autounattend.xml" "$TRABAJO/autounattend.xml"
genisoimage -quiet -J -r -V RESPUESTAS -o "$ISO_RESPUESTAS" "$TRABAJO"
rm -rf "$TRABAJO"

# El disco crece segun se usa.
echo "Creando el disco de 40 GB"
qemu-img create -f qcow2 "$DISCO" 40G >/dev/null

echo "Lanzando la instalacion desatendida"
virt-install \
    --name ws01 \
    --memory 4096 \
    --vcpus 2 \
    --cpu host-passthrough \
    --machine q35 \
    --boot cdrom,hd,loader=/usr/share/OVMF/OVMF_CODE_4M.fd,loader.readonly=yes,loader.type=pflash,loader.secure=no,nvram.template=/usr/share/OVMF/OVMF_VARS_4M.fd \
    --disk "path=$DISCO,format=qcow2,bus=sata" \
    --disk "path=$ISO_WIN11,device=cdrom,bus=sata,readonly=on" \
    --disk "path=$ISO_RESPUESTAS,device=cdrom,bus=sata,readonly=on" \
    --disk "path=$ISO_VIRTIO,device=cdrom,bus=sata,readonly=on" \
    --network network=lab-corp,model=e1000e \
    --graphics vnc,port=5931,listen=0.0.0.0,keymap=es \
    --video model.type=vga,model.vram=65536 \
    --channel unix,target.type=virtio,target.name=org.qemu.guest_agent.0 \
    --os-variant win11 \
    --noautoconsole

# El arranque desde el lector pide pulsar una tecla durante cinco segundos.
echo "Enviando la pulsacion que arranca desde el lector"
for _ in $(seq 1 60); do
    virsh send-key ws01 --codeset linux KEY_ENTER >/dev/null 2>&1 || true
    sleep 0.5
done

echo "ws01 instalandose. Consola web en el puerto 6931."
