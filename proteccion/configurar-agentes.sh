#!/usr/bin/env bash
# Configura los agentes de Wazuh.
#
#   lab-host       anfitrion: registro del cortafuegos y de nginx
#   linux-victim   servidor Debian: autenticacion, sesiones y sudo
#
# El cortafuegos se lee de journald porque dmesg calcula mal la hora cuando el
# equipo ha estado suspendido.
#
# Uso: configurar-agentes.sh [anfitrion|victima|todo]
set -euo pipefail

source "$(dirname "$0")/../scripts/sello-es.sh" 2>/dev/null || true

QUE="${1:-todo}"
MANAGER=10.10.40.11
DEB=/var/cache/wazuh-agent.deb
REGISTRO_NGINX=/var/log/cyber-lab/nginx

rojo()  { printf '\033[31m%s\033[0m\n' "$1"; }
verde() { printf '\033[32m%s\033[0m\n' "$1"; }

# --- bloques de configuracion ---------------------------------------------

fuentes_anfitrion() {
cat <<'XML'
  <!-- Fuente 1: cortafuegos, desde journald. Se lee el diario entero porque los
       filtros de localfile no entregan los eventos del nucleo. -->
  <localfile>
    <log_format>journald</log_format>
    <location>journald</location>
  </localfile>

  <!-- Fuente 2: registro de nginx, en formato combined. -->
  <localfile>
    <log_format>syslog</log_format>
    <location>/var/log/cyber-lab/nginx/access.log</location>
  </localfile>
  <localfile>
    <log_format>syslog</log_format>
    <location>/var/log/cyber-lab/nginx/error.log</location>
  </localfile>
XML
}

fuentes_victima() {
cat <<'XML'
  <!-- Fuente 3: autenticacion, sesiones y sudo, desde journald. -->
  <localfile>
    <log_format>journald</log_format>
    <location>journald</location>
  </localfile>
XML
}

# --- utilidades -----------------------------------------------------------

# Inserta las fuentes al final de la configuracion y retira las anteriores para
# no duplicarlas.
inyectar() {
    local fichero="$1" bloques="$2"
    python3 - "$fichero" <<PY
import re, sys
from pathlib import Path
f = Path(sys.argv[1])
t = f.read_text(encoding="utf-8", errors="replace")
marca_i, marca_f = "<!-- lab: fuentes del laboratorio -->", "<!-- lab: fin -->"
t = re.sub(re.escape(marca_i) + ".*?" + re.escape(marca_f), "", t, flags=re.S)
bloque = marca_i + "\n" + """$bloques""" + marca_f + "\n"
if "</ossec_config>" not in t:
    raise SystemExit("La configuracion no tiene </ossec_config>, no se toca")
i = t.rindex("</ossec_config>")
f.write_text(t[:i] + bloque + t[i:], encoding="utf-8")
print("  fuentes escritas")
PY
}

apuntar_al_manager() {
    local fichero="$1"
    python3 - "$fichero" "$MANAGER" <<'PY'
import re, sys
from pathlib import Path
f, ip = Path(sys.argv[1]), sys.argv[2]
t = f.read_text(encoding="utf-8", errors="replace")
t, n = re.subn(r"<address>[^<]*</address>", f"<address>{ip}</address>", t)
if n == 0:
    raise SystemExit("No hay <address> en la configuracion del agente")
f.write_text(t, encoding="utf-8")
print(f"  manager apuntado a {ip} ({n} sitio)")
PY
}

# --- anfitrion ------------------------------------------------------------

anfitrion() {
    echo "--- agente del anfitrion"
    [ -f /var/ossec/etc/ossec.conf ] || { rojo "El agente no esta instalado en la distro"; return 1; }

    mkdir -p "$REGISTRO_NGINX"
    # nginx escribe en el directorio y el agente solo lo lee.
    chmod 755 "$REGISTRO_NGINX"

    apuntar_al_manager /var/ossec/etc/ossec.conf
    inyectar /var/ossec/etc/ossec.conf "$(fuentes_anfitrion)"

    systemctl enable --now wazuh-agent >/dev/null 2>&1 || true
    systemctl restart wazuh-agent
    sleep 6
    if systemctl is-active --quiet wazuh-agent; then
        verde "  agente del anfitrion activo"
    else
        rojo "  el agente del anfitrion no arranco"
        journalctl -u wazuh-agent -n 15 --no-pager | sed 's/^/    /'
        return 1
    fi
}

# --- maquina victima ------------------------------------------------------

# La maquina no tiene Internet: el paquete se descarga por HTTP desde el anfitrion.
victima() {
    echo "--- agente de linux-victim"
    local IP=10.10.30.20
    if ! virsh domstate linux-victim 2>/dev/null | grep -q running; then
        rojo "  linux-victim no esta encendida. Arrancala con 'lab up' y repite"
        return 1
    fi

    local PUERTO=8099
    ( cd "$(dirname "$DEB")" && timeout 180 python3 -m http.server "$PUERTO" --bind 10.10.30.1 >/dev/null 2>&1 ) &
    local SERVIDOR=$!
    sleep 2

    vm-exec linux-victim "curl -sfL -o /tmp/wazuh-agent.deb http://10.10.30.1:$PUERTO/$(basename "$DEB") && ls -la /tmp/wazuh-agent.deb" | sed 's/^/    /'

    # Una descarga incompleta instalaria un paquete roto.
    local ESPERADO REAL
    ESPERADO=$(stat -c%s "$DEB")
    REAL=$(vm-exec linux-victim "stat -c%s /tmp/wazuh-agent.deb" | tr -dc '0-9')
    kill "$SERVIDOR" 2>/dev/null || true
    if [ "$ESPERADO" != "$REAL" ]; then
        rojo "  el paquete llego con $REAL bytes y son $ESPERADO. No se instala"
        return 1
    fi
    echo "    paquete completo, $REAL bytes"

    vm-exec linux-victim "WAZUH_MANAGER=$MANAGER WAZUH_AGENT_NAME=linux-victim dpkg -i /tmp/wazuh-agent.deb 2>&1 | tail -3" | sed 's/^/    /'

    # El XML se envia en base64 y se compara el hash al llegar.
    local TMP
    TMP=$(mktemp)
    fuentes_victima > "$TMP"
    local B64 SUMA
    B64=$(base64 -w0 "$TMP")
    SUMA=$(sha256sum "$TMP" | cut -d' ' -f1)
    vm-exec linux-victim "echo '$B64' | base64 -d > /tmp/fuentes.xml; sha256sum /tmp/fuentes.xml | cut -d' ' -f1" | sed 's/^/    /'
    local SUMA_REMOTA
    SUMA_REMOTA=$(vm-exec linux-victim "sha256sum /tmp/fuentes.xml | cut -d' ' -f1" | tr -dc 'a-f0-9')
    rm -f "$TMP"
    if [ "$SUMA" != "$SUMA_REMOTA" ]; then
        rojo "  el bloque de fuentes llego cambiado. No se aplica"
        return 1
    fi

    vm-exec linux-victim "python3 - <<'PY'
import re
from pathlib import Path
f = Path('/var/ossec/etc/ossec.conf')
t = f.read_text(encoding='utf-8', errors='replace')
bloques = Path('/tmp/fuentes.xml').read_text(encoding='utf-8')
i, fin = '<!-- lab: fuentes del laboratorio -->', '<!-- lab: fin -->'
t = re.sub(re.escape(i) + '.*?' + re.escape(fin), '', t, flags=re.S)
j = t.rindex('</ossec_config>')
f.write_text(t[:j] + i + chr(10) + bloques + fin + chr(10) + t[j:], encoding='utf-8')
print('  fuentes escritas')
PY" | sed 's/^/    /'

    vm-exec linux-victim "systemctl enable --now wazuh-agent >/dev/null 2>&1; systemctl restart wazuh-agent; sleep 6; systemctl is-active wazuh-agent" | sed 's/^/    /'
}

case "$QUE" in
    anfitrion) anfitrion ;;
    victima)   victima ;;
    todo)      anfitrion; victima ;;
    *) echo "uso: configurar-agentes.sh [anfitrion|victima|todo]"; exit 1 ;;
esac

echo
echo "Agentes registrados en el manager:"
docker exec wazuh-manager /var/ossec/bin/agent_control -l 2>/dev/null | sed 's/^/  /' || \
    rojo "No se pudo consultar el manager"
