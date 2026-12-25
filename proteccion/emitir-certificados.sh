#!/usr/bin/env bash
# Emite la autoridad de certificacion del laboratorio y el certificado de nginx.
# Los ficheros quedan en /var/lib/cyber-lab/certs, fuera del repositorio.
#
# Uso: emitir-certificados.sh [dias]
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

# El SAN incluye el nombre y la IP porque se accede por los dos.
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

# Cadena para nginx: servidor y autoridad.
cat servidor.crt ca.crt > cadena.crt

# Parametros Diffie-Hellman propios.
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
