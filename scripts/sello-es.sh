#!/usr/bin/env bash
# Imprime la fecha y la hora en espanol sin depender del idioma del sistema.

sello_es() {
    local dias=(domingo lunes martes miércoles jueves viernes sábado)
    local meses=(enero febrero marzo abril mayo junio julio agosto \
                 septiembre octubre noviembre diciembre)
    local d m
    d=${dias[$(date +%w)]}
    m=${meses[$(( 10#$(date +%m) - 1 ))]}
    printf '%s, %s de %s de %s %s' \
        "$d" "$(date +%d)" "$m" "$(date +%Y)" "$(date '+%H:%M:%S %Z')"
}

# Si se ejecuta en vez de importarse, imprime el sello y ya.
[ "${BASH_SOURCE[0]}" = "$0" ] && sello_es && echo
