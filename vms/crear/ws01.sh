#!/usr/bin/env bash
#
# Crea ws01, el puesto de trabajo del laboratorio.
#
# Windows 11 Pro en el segmento corporativo. Pro y no Home porque la edicion
# Home no puede unirse a un dominio, y sin union no hay puesto sobre el que
# aplicar directivas ni al que moverse lateralmente.
#
# Windows 11 exige modulo de plataforma segura y arranque seguro, y aqui no hay
# ninguno de los dos. El arranque seguro no es una eleccion: su variante de OVMF
# usa el modo de gestion del sistema del procesador, que KVM anidado dentro de
# WSL2 no soporta, y la maquina ni llega a arrancar. Las comprobaciones se saltan
# desde el propio fichero de respuestas.
#
# Igual que dc01: disco SATA y tarjeta e1000e para no tener que inyectar
# controladores de virtio durante la instalacion.

set -euo pipefail

LAB_DIR=/opt/cyber-lab
IMAGENES=/var/lib/libvirt/images
ISOS=/var/lib/libvirt/isos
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
DESCARGAS="$ALMACEN"

ISO_RESPUESTAS="$IMAGENES/ws01-respuestas.iso"
DISCO="$IMAGENES/ws01.qcow2"

# Se busca primero en el almacen del laboratorio, que es donde deben estar. Solo
# si falta se trae desde la carpeta de descargas del usuario, y siempre por
# medio de iso-al-laboratorio, que la copia y la marca inmutable.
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
    # NUNCA con --remove-all-storage: libvirt borra todo el almacenamiento
    # asociado al dominio, incluidas las imagenes ISO montadas como lector de
    # solo lectura. Aqui se borra a mano y solo lo que es de la maquina.
    echo "ws01 ya existe. Para rehacerla:" >&2
    echo "  virsh destroy ws01; virsh undefine ws01 --nvram" >&2
    echo "  rm -f $DISCO $ISO_RESPUESTAS" >&2
    exit 1
fi

# Imagen con el fichero de respuestas. Tiene que llamarse autounattend.xml y
# estar en la raiz, que es lo unico que mira el instalador.
echo "Preparando la imagen del fichero de respuestas"
TRABAJO=$(mktemp -d)
cp "$LAB_DIR/vms/unattend/ws01-autounattend.xml" "$TRABAJO/autounattend.xml"
genisoimage -quiet -J -r -V RESPUESTAS -o "$ISO_RESPUESTAS" "$TRABAJO"
rm -rf "$TRABAJO"

# El disco es qcow2 con reserva por uso, asi que el tamano declarado no ocupa
# nada hasta que se escribe. Se declaran 40 GB en lugar de los 30 previstos
# porque Windows 11 deja muy poco margen para actualizaciones por debajo de eso,
# y ampliar despues cuesta mas que declararlo bien ahora.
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

# El arranque desde el lector pide pulsar una tecla y espera cinco segundos. Si
# nadie la pulsa, el firmware pasa al disco, que esta vacio, y termina en el
# interprete de ordenes UEFI. Las pulsaciones se envian desde aqui y desde el
# primer instante, porque llegar dos segundos tarde ya es llegar tarde.
echo "Enviando la pulsacion que arranca desde el lector"
for _ in $(seq 1 60); do
    virsh send-key ws01 --codeset linux KEY_ENTER >/dev/null 2>&1 || true
    sleep 0.5
done

echo "ws01 instalandose. Consola web en el puerto 6931."
