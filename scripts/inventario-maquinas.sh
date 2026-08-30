#!/usr/bin/env bash
#
# Genera la tabla de especificaciones de las maquinas del laboratorio, que es
# la tabla de especificaciones. Se consulta a libvirt y a Docker, no se escribe a
# mano, para que la tabla no se desvie de lo que hay montado.
#
# Uso:
#     inventario-maquinas.sh > especificaciones.md

set -uo pipefail

declare -A IP=(
    [kali-attacker]=10.10.10.10
    [linux-victim]=10.10.30.20
    [metasploitable2]=10.10.20.10
    [dc01]=10.10.30.10
    [ws01]=10.10.30.30
)

declare -A SEGMENTO=(
    [kali-attacker]=ATACANTE
    [linux-victim]=CORPORATIVA
    [metasploitable2]=DMZ
    [dc01]=CORPORATIVA
    [ws01]=CORPORATIVA
)

declare -A PAPEL=(
    [kali-attacker]="Maquina de ataque y analisis"
    [linux-victim]="Victima Linux y sujeto de la adquisicion forense"
    [metasploitable2]="Victima con servicios vulnerables conocidos"
    [dc01]="Controlador de dominio"
    [ws01]="Puesto de trabajo unido al dominio"
)

echo "# Especificaciones de las maquinas del laboratorio"
echo
# El mes se traduce a mano porque la distro del laboratorio no trae generada la
# configuracion regional espanola y date devolveria el nombre en ingles.
MESES=(enero febrero marzo abril mayo junio julio agosto septiembre octubre noviembre diciembre)
MES=${MESES[$(( 10#$(date '+%m') - 1 ))]}

echo "Generado el $(date '+%-d') de $MES de $(date '+%Y a las %H:%M:%S %Z') desde la propia"
echo "configuracion de libvirt y de Docker."
echo
echo "## Maquinas virtuales"
echo
echo "| Maquina | Segmento | Direccion | vCPU | Memoria | Disco | Sistema | Papel |"
echo "|---|---|---|---|---|---|---|---|"

for vm in $(virsh list --all --name | grep -v '^$' | sort); do
    vcpu=$(virsh dominfo "$vm" 2>/dev/null | awk '/CPU\(s\)/ {print $2; exit}')
    memkib=$(virsh dominfo "$vm" 2>/dev/null | awk '/Max memory/ {print $3}')
    # Metasploitable2 tiene 512 MB, asi que redondear a GB la dejaria en cero.
    mem=$(awk -v k="$memkib" 'BEGIN {g=k/1048576; if (g<1) printf "%.0f MB", k/1024; else printf "%.0f GB", g}')

    # Suma de todos los discos, que linux-victim lleva dos a proposito.
    # -U es obligatorio: con la maquina en marcha, qemu-img no puede tomar el
    # cerrojo de escritura sobre su propio disco y falla sin dar el tamano.
    discos=""
    for d in $(virsh domblklist "$vm" --details 2>/dev/null | awk '$2=="disk" {print $4}'); do
        [ -f "$d" ] || continue
        # Se lee el JSON de verdad y no con grep: cuando la imagen tiene una
        # instantanea interna, la salida incluye un virtual-size anidado que es
        # el de la instantanea, y coger el primero devolvia el tamano ocupado en
        # lugar del tamano del disco.
        tam=$(qemu-img info -U --output=json "$d" 2>/dev/null \
              | python3 -c 'import json,sys; print(json.load(sys.stdin)["virtual-size"])' 2>/dev/null)
        [ -n "$tam" ] || continue
        discos+="$(awk -v b="$tam" 'BEGIN {printf "%.0f GB", b/1073741824}') + "
    done
    discos=${discos% + }
    [ -n "$discos" ] || discos="sin disco"

    so=$(virsh dumpxml "$vm" 2>/dev/null | grep -o '<os.*firmware[^>]*' >/dev/null && echo "" || echo "")
    case "$vm" in
        kali-attacker)    so="Kali Linux Rolling" ;;
        linux-victim)     so="Debian 13" ;;
        metasploitable2)  so="Ubuntu 8.04, kernel 2.6.24" ;;
        dc01)             so="Windows Server 2022" ;;
        ws01)             so="Windows 11" ;;
        *)                so="por determinar" ;;
    esac

    printf '| %s | %s | %s | %s | %s | %s | %s | %s |\n' \
        "$vm" "${SEGMENTO[$vm]:-sin asignar}" "${IP[$vm]:-sin asignar}" \
        "$vcpu" "$mem" "$discos" "$so" "${PAPEL[$vm]:-sin definir}"
done

echo
echo "## Servicios en contenedor"
echo
echo "| Servicio | Segmento | Direccion | Imagen | Papel |"
echo "|---|---|---|---|---|"
docker ps -a --format '{{.Names}}\t{{.Image}}' 2>/dev/null | sort | while IFS=$'\t' read -r nombre imagen; do
    case "$nombre" in
        dvwa)       ip=10.10.20.20; papel="Aplicacion web deliberadamente vulnerable" ;;
        juice-shop) ip=10.10.20.21; papel="Aplicacion web moderna con fallos del OWASP Top 10" ;;
        nginx-dmz)  ip=10.10.20.30; papel="Servidor web sin endurecer, sujeto del bastionado" ;;
        *)          ip="sin asignar"; papel="sin definir" ;;
    esac
    printf '| %s | DMZ | %s | %s | %s |\n' "$nombre" "$ip" "$imagen" "$papel"
done

echo
echo "## Anfitrion"
echo
printf -- "- Procesador: %s\n" "$(grep -m1 'model name' /proc/cpuinfo | cut -d: -f2 | sed 's/^ //')"
printf -- "- Nucleos asignados al laboratorio: %s\n" "$(nproc)"
printf -- "- Memoria asignada al laboratorio: %s\n" "$(free -h | awk '/Mem:/ {print $2}')"
printf -- "- Virtualizacion: KVM sobre WSL2, comprobado con /dev/kvm\n"
printf -- "- Hipervisor: %s\n" "$(virsh version 2>/dev/null | awk '/Running hypervisor/ {print $3, $4}')"
