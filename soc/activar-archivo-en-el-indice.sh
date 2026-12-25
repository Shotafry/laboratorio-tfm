#!/usr/bin/env bash
# Activa el indice wazuh-archives-*, que guarda todos los eventos recibidos.
#
# Filebeat lo trae desactivado y la imagen restaura su configuracion en cada
# arranque, asi que "lab up soc" ejecuta este guion despues de arrancar Wazuh.
set -euo pipefail

CONF=/etc/filebeat/filebeat.yml
INDEXADOR=https://10.10.40.10:9200
set -a; . /opt/cyber-lab/docker/wazuh/.env; set +a

rojo()  { printf '\033[31m%s\033[0m\n' "$1"; }
verde() { printf '\033[32m%s\033[0m\n' "$1"; }

echo "--- estado antes"
ANTES=$(docker exec wazuh-manager sed -n '/archives:/,+1p' "$CONF" | tr -d ' \n')
echo "  $ANTES"

# docker exec necesita -i para recibir el programa por la entrada estandar.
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
# Filebeat escribe en el registro del contenedor. Se cuentan las lineas porque el
# registro conserva las de arranques anteriores.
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
# El indice tiene que existir y contener documentos.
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
