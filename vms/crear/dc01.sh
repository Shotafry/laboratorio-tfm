#!/usr/bin/env bash
#
# Crea dc01, el controlador de dominio del laboratorio.
#
# Windows Server 2022 Standard con experiencia de escritorio, en el segmento
# corporativo. La instalacion es desatendida: el fichero de respuestas viaja en
# una imagen ISO minuscula que se monta como segundo lector, que es donde el
# instalador lo busca.
#
# Disco SATA y tarjeta e1000e a proposito, para no tener que inyectar
# controladores de virtio durante la instalacion. El agente de QEMU si se
# instala en el primer arranque, desde el ISO de virtio montado como tercer
# lector, porque es la unica via de entrada si la maquina se queda sin red.
#
# El firmware es el OVMF sin arranque seguro, y esto no es una preferencia. La
# variante con arranque seguro usa el modo de gestion del sistema del
# procesador, y KVM anidado dentro de WSL2 no lo soporta: la maquina no llega a
# arrancar y QEMU la deja en pausa con "KVM: entry failed, hardware error".

set -euo pipefail

LAB_DIR=/opt/cyber-lab
IMAGENES=/var/lib/libvirt/images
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
ISOS="$ALMACEN"

ISO_RESPUESTAS="$IMAGENES/dc01-respuestas.iso"
DISCO="$IMAGENES/dc01.qcow2"

# La de virtio se busca por patron y se coge la de version mas alta, para no
# tener que tocar este fichero cada vez que salga una nueva.
ORIGEN_SERVER="$ISOS/OS/WindowsSERVER_EVAL_x64FRE_es-es.iso"
ORIGEN_VIRTIO=$(ls -1v "$ISOS"/virtio-win-*.iso 2>/dev/null | tail -1)

[ -f "$ORIGEN_SERVER" ] || { echo "Falta la imagen de Windows Server: $ORIGEN_SERVER" >&2; exit 1; }
[ -n "$ORIGEN_VIRTIO" ] || { echo "No hay ninguna imagen virtio-win-*.iso en $ISOS" >&2; exit 1; }

# Las maquinas nunca se montan contra la carpeta de descargas del usuario: se
# trabaja sobre la copia del laboratorio, que ademas esta marcada inmutable.
ISO_SERVER=$("$LAB_DIR/scripts/iso-al-laboratorio" "$ORIGEN_SERVER")
ISO_VIRTIO=$("$LAB_DIR/scripts/iso-al-laboratorio" "$ORIGEN_VIRTIO")
echo "Usando $(basename "$ISO_VIRTIO")"

if virsh dominfo dc01 >/dev/null 2>&1; then
    # NUNCA con --remove-all-storage: libvirt borra todo el almacenamiento
    # asociado al dominio, incluidas las imagenes ISO montadas como lector de
    # solo lectura. Aqui se borra a mano y solo lo que es de la maquina.
    echo "dc01 ya existe. Para rehacerla:" >&2
    echo "  virsh destroy dc01; virsh undefine dc01 --nvram" >&2
    echo "  rm -f $DISCO $ISO_RESPUESTAS" >&2
    exit 1
fi

# Imagen con el fichero de respuestas. Tiene que llamarse autounattend.xml y
# estar en la raiz, que es lo unico que mira el instalador.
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
