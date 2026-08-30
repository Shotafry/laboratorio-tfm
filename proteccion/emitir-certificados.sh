#!/usr/bin/env bash
# Emite la autoridad de certificacion del laboratorio y el certificado del
# servidor web de la DMZ.
#
# POR QUE UNA AUTORIDAD PROPIA Y NO UN AUTOFIRMADO
#
# Un certificado autofirmado no tiene cadena, y la prueba de TLS lo reporta como
# un unico problema que tapa todo lo demas. Con una autoridad propia hay cadena
# de verdad, el analisis mide lo que interesa (protocolos, cifrados, curvas) y el
# unico aviso pendiente es que la autoridad no esta en el almacen publico, que es
# exactamente la situacion de cualquier certificado interno.
#
# DONDE VIVEN LAS CLAVES
#
# En /var/lib/cyber-lab/certs, DENTRO de la distro y FUERA del repositorio. Una
# clave privada en git es lo que la etapa de secretos existe para encontrar, y
# no tiene sentido ponerla a mano para luego buscarla.
#
# Uso:
#   emitir-certificados.sh [dias]
set -euo pipefail

DIAS="${1:-825}"          # 825 dias es el maximo que aceptan los navegadores
DESTINO=/var/lib/cyber-lab/certs
NOMBRE=portal.cyber.lab
DIRECCION=10.10.20.30

rojo()  { printf '\033[31m%s\033[0m\n' "$*"; }
verde() { printf '\033[32m%s\033[0m\n' "$*"; }

if [ "$(id -u)" -ne 0 ]; then
    rojo "hace falta root para escribir en $DESTINO"
    exit 1
fi

mkdir -p "$DESTINO"
chmod 755 "$DESTINO"
cd "$DESTINO"

# ------------------------------------------------------------------ autoridad
if [ ! -f ca.key ]; then
    echo "Emitiendo la autoridad del laboratorio"
    openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:4096 -out ca.key 2>/dev/null
    chmod 600 ca.key
    openssl req -x509 -new -key ca.key -sha256 -days 3650 -out ca.crt \
        -subj "/C=ES/O=Laboratorio/CN=Autoridad del laboratorio" \
        -addext "basicConstraints=critical,CA:TRUE,pathlen:0" \
        -addext "keyUsage=critical,keyCertSign,cRLSign" 2>/dev/null
    verde "  autoridad emitida, valida 10 anos"
else
    echo "La autoridad ya existe, se reutiliza"
fi

# ------------------------------------------------------------------- servidor
echo "Emitiendo el certificado de $NOMBRE"
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out servidor.key 2>/dev/null
chmod 644 servidor.key    # lo lee nginx dentro del contenedor, con otro uid

# El nombre alternativo lleva el nombre y la direccion, porque en el laboratorio
# se accede por las dos y un certificado sin la direccion en el SAN da un aviso
# que no tiene que ver con lo que se esta midiendo.
openssl req -new -key servidor.key -out servidor.csr \
    -subj "/C=ES/O=Laboratorio/CN=$NOMBRE" 2>/dev/null

cat > servidor.ext <<EXT
basicConstraints=CA:FALSE
keyUsage=critical,digitalSignature,keyEncipherment
extendedKeyUsage=serverAuth
subjectAltName=DNS:$NOMBRE,DNS:portal,IP:$DIRECCION
EXT

openssl x509 -req -in servidor.csr -CA ca.crt -CAkey ca.key -CAcreateserial \
    -out servidor.crt -days "$DIAS" -sha256 -extfile servidor.ext 2>/dev/null

# La cadena que sirve nginx: primero el del servidor, despues el de la autoridad.
cat servidor.crt ca.crt > cadena.crt

# Parametros de Diffie-Hellman propios. Sin ellos nginx usa los del grupo por
# defecto, y la prueba de TLS lo marca como reutilizacion de parametros comunes.
if [ ! -f dhparam.pem ]; then
    echo "Generando parametros Diffie-Hellman de 2048 bits, esto tarda"
    openssl dhparam -out dhparam.pem 2048 2>/dev/null
fi

rm -f servidor.csr servidor.ext
chmod 644 ca.crt servidor.crt cadena.crt dhparam.pem

verde "Listo. Ficheros en $DESTINO:"
ls -l "$DESTINO" | tail -n +2 | awk '{printf "  %-16s %s\n", $9, $5" bytes"}'
echo
echo "Comprobacion del certificado servido:"
openssl x509 -in servidor.crt -noout -subject -issuer -dates -ext subjectAltName \
    | sed 's/^/  /'
