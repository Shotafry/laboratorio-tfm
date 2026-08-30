#!/usr/bin/env bash
#
# Deja las ordenes del laboratorio disponibles en el PATH, siempre como enlace
# al fichero del repositorio.
#
# Existe porque el 16 de agosto de 2026 nos mordio lo contrario. /usr/local/bin
# tenia una COPIA del gestor, del dia anterior, mientras que win-exec e
# iso-al-laboratorio si eran enlaces. Los cambios se editaban en el repositorio
# y la orden que se ejecutaba era otra: el arreglo parecia no funcionar y en
# realidad ni siquiera se estaba ejecutando.
#
# Un enlace no puede desincronizarse. Una copia si, y no avisa.

set -euo pipefail

LAB_DIR=/opt/cyber-lab
DESTINO=/usr/local/bin

[ -d "$LAB_DIR" ] || { echo "No existe $LAB_DIR" >&2; exit 1; }

# Nombre de la orden y fichero del repositorio al que apunta.
declare -A ORDENES=(
    [lab]="scripts/lab"
    [vm-exec]="scripts/vm-exec"
    [win-exec]="scripts/win-exec"
    [pantalla]="scripts/pantalla"
    [teclear]="scripts/teclear"
    [terminal-web]="scripts/terminal-web"
    [iso-al-laboratorio]="scripts/iso-al-laboratorio"
    [inventario-maquinas]="scripts/inventario-maquinas.sh"
    # Los nombres antiguos se conservan porque estan en la bitacora y en notas,
    # pero apuntan a los guiones actuales de vms/crear.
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

    # Una copia previa se guarda antes de sustituirla, por si llevaba algun
    # cambio hecho a mano que no llego al repositorio.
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
