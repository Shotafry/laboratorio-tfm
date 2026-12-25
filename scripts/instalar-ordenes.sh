#!/usr/bin/env bash
# Enlaza las ordenes del laboratorio en /usr/local/bin. Son enlaces y no copias
# para que cualquier cambio en el repositorio se aplique directamente.

set -euo pipefail

LAB_DIR=/opt/cyber-lab
DESTINO=/usr/local/bin

[ -d "$LAB_DIR" ] || { echo "No existe $LAB_DIR" >&2; exit 1; }

# Orden y fichero al que apunta.
declare -A ORDENES=(
    [lab]="scripts/lab"
    [vm-exec]="scripts/vm-exec"
    [win-exec]="scripts/win-exec"
    [pantalla]="scripts/pantalla"
    [teclear]="scripts/teclear"
    [terminal-web]="scripts/terminal-web"
    [iso-al-laboratorio]="scripts/iso-al-laboratorio"
    [inventario-maquinas]="scripts/inventario-maquinas.sh"
    [crear-kali]="vms/crear/kali-attacker.sh"
    [crear-victima]="vms/crear/linux-victim.sh"
    [crear-metasploitable]="vms/crear/metasploitable2.sh"
    [crear-dc01]="vms/crear/dc01.sh"
    [crear-ws01]="vms/crear/ws01.sh"
)

cambios=0
for nombre in "${!ORDENES[@]}"; do
    origen="$LAB_DIR/${ORDENES[$nombre]}"
    enlace="$DESTINO/$nombre"

    if [ ! -f "$origen" ]; then
        printf '  \033[31mfalta el fichero %s, se omite %s\033[0m\n' "$origen" "$nombre"
        continue
    fi

    chmod +x "$origen" 2>/dev/null || true

    if [ -L "$enlace" ] && [ "$(readlink -f "$enlace")" = "$(readlink -f "$origen")" ]; then
        continue
    fi

    # Si habia una copia, se conserva con otro nombre.
    if [ -f "$enlace" ] && [ ! -L "$enlace" ]; then
        mv "$enlace" "$enlace.copia-antigua"
        printf '  \033[33m%s era una copia, guardada como %s.copia-antigua\033[0m\n' "$nombre" "$nombre"
    fi

    ln -sfn "$origen" "$enlace"
    printf '  \033[32menlazado %s\033[0m\n' "$nombre"
    cambios=$((cambios + 1))
done

echo ""
if [ "$cambios" -eq 0 ]; then
    printf '\033[32mTodo estaba ya enlazado al repositorio.\033[0m\n'
else
    printf '\033[32m%s ordenes actualizadas.\033[0m\n' "$cambios"
fi
