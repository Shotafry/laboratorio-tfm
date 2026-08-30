#!/usr/bin/env bash
# Hace que el archivo de todo lo que llega acabe en el indice, y no solo en un
# fichero dentro del contenedor.
#
# QUE FALTABA Y POR QUE NO SE VEIA
#
# La configuracion del manager lleva `logall_json` encendido desde que se monto,
# asi que el manager escribe en /var/ossec/logs/archives/archives.json todo lo
# que le llega, genere alerta o no. Ese fichero es el que sirvio para averiguar
# por que una regla no se disparaba: se pudo mirar que habia llegado de verdad.
#
# Pero el envio al indice es otra cosa. El remitente que lleva los eventos al
# indexador trae dos entradas, alertas y archivo, y la segunda viene apagada de
# fabrica. El resultado es que el fichero crece, el manager cumple lo que se le
# pidio, y el indice de archivo no existe. Una consulta de caza contra
# wazuh-archives-* devuelve vacio, y ese vacio se lee como que no hay nada que
# encontrar.
#
# Es el mismo modo de fallo de siempre en una capa mas: cada eslabon informa de
# lo suyo y ninguno de si el siguiente esta escuchando.
#
# POR QUE SE PARCHEA, Y POR QUE HAY QUE VOLVER A HACERLO EN CADA ARRANQUE
#
# El punto de entrada de la imagen REESCRIBE el fichero del remitente cada vez
# que el contenedor arranca, porque le mete la contrasena del indexador desde el
# entorno. Asi que un parche seguido de un reinicio del contenedor no deja nada:
# el primer intento parecio funcionar y al mirar el registro del remitente ponia
# «Enabled modules/filesets: wazuh (alerts)», sin el archivo.
#
# Montar el fichero desde el repositorio tampoco vale. Por un lado llevaria la
# contrasena a algo versionado, y por otro el punto de entrada intentaria
# escribir encima de un fichero montado, que es exactamente lo que dejo a
# Gophish esperando su base de datos para siempre.
#
# Asi que se parchea con el contenedor ya arriba y se reinicia solo el
# remitente, que lo supervisa s6 y vuelve solo. Por eso este guion lo llama el
# gestor del laboratorio despues de levantar el centro de operaciones, y no una
# vez al montarlo.
#
# Uso:
#   activar-archivo-en-el-indice.sh
set -euo pipefail

CONF=/etc/filebeat/filebeat.yml
INDEXADOR=https://10.10.40.10:9200
set -a; . /opt/cyber-lab/docker/wazuh/.env; set +a

rojo()  { printf '\033[31m%s\033[0m\n' "$1"; }
verde() { printf '\033[32m%s\033[0m\n' "$1"; }

echo "--- estado antes"
ANTES=$(docker exec wazuh-manager sed -n '/archives:/,+1p' "$CONF" | tr -d ' \n')
echo "  $ANTES"

# Solo la linea de archivo. El bloque de alertas queda como esta.
# docker exec sin -i no conecta la entrada estandar, asi que el programa
# nunca llega a python y la orden termina en verde sin hacer nada. Costo un
# intento entero, y el sintoma fue el de siempre: ningun error.
docker exec -i wazuh-manager python3 - "$CONF" <<'PY'
import re, sys
from pathlib import Path
f = Path(sys.argv[1])
t = f.read_text(encoding="utf-8")
nuevo, n = re.subn(r"(archives:\s*\n\s*enabled:\s*)false", r"\1true", t)
if n == 0 and "archives:" in t:
    print("  ya estaba activado")
elif n == 0:
    raise SystemExit("  no encuentro el bloque de archivo en la configuracion")
else:
    f.write_text(nuevo, encoding="utf-8")
    print(f"  activado ({n} sitio)")
PY

echo "--- reiniciando el remitente, no el contenedor"
# El remitente arranca con -e, asi que escribe por la salida de error y su
# registro es el del contenedor, no el fichero de /var/log/filebeat. Ese fichero
# existe, tiene contenido y se queda parado en el primer arranque: leerlo daba
# siempre la respuesta de antes del parche.
#
# Ademas la linea se busca contando, no leyendo la ultima, porque el registro
# conserva las de los arranques anteriores.
linea_filesets() {
    docker logs --tail 400 wazuh-manager 2>&1 | grep -c "Enabled modules/filesets" || true
}
ANTES_N=$(linea_filesets)
docker exec wazuh-manager s6-svc -r /var/run/s6/services/filebeat
for _ in $(seq 1 25); do
    sleep 3
    [ "$(linea_filesets)" -gt "$ANTES_N" ] && break
done
ARRANCADO=$(docker logs --tail 400 wazuh-manager 2>&1 | grep "Enabled modules/filesets" | tail -1)
echo "  ${ARRANCADO##*INFO}"
case "$ARRANCADO" in
    *archives*) verde "  el remitente lee el archivo" ;;
    *) rojo "  el remitente sigue sin leer el archivo"; exit 1 ;;
esac

echo "--- esperando a que aparezca el indice de archivo"
# No se da por bueno hasta que el indice existe Y tiene documentos. Un indice
# creado y vacio significaria que el remitente arranco y no envio nada.
for _ in $(seq 1 40); do
    sleep 10
    LINEA=$(curl -sk -u "admin:$WAZUH_INDEXER_PASSWORD" \
        "$INDEXADOR/_cat/indices/wazuh-archives-*?h=index,docs.count" 2>/dev/null | head -1)
    DOCS=$(awk '{print $2}' <<<"$LINEA")
    if [ -n "${DOCS:-}" ] && [ "$DOCS" -gt 0 ] 2>/dev/null; then
        verde "  $LINEA"
        exit 0
    fi
done

rojo "  el indice de archivo no aparecio con documentos en siete minutos"
docker exec wazuh-manager tail -20 /var/ossec/logs/ossec.log | sed 's/^/    /'
docker exec wazuh-manager sh -c 'tail -20 /var/log/filebeat/filebeat 2>/dev/null' | sed 's/^/    /'
exit 1
