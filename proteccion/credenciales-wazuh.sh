#!/usr/bin/env bash
# Genera las contrasenas de Wazuh y sustituye las de demostracion.
# Escribe docker/wazuh/.env y config/wazuh_indexer/internal_users.yml, que git
# ignora. El hash bcrypt se calcula con la herramienta de la propia imagen.
set -euo pipefail

DESTINO=/opt/cyber-lab/docker/wazuh
IMAGEN=wazuh/wazuh-indexer:4.14.7

# Se usa cut y no head: head cierra la tuberia y pipefail detiene el guion.
clave() { head -c 400 /dev/urandom | tr -dc 'A-Za-z0-9' | cut -c1-24; }

ADMIN=$(clave)
TABLERO=$(clave)
API=$(clave)

resumen() {
    docker run --rm -i "$IMAGEN" \
        bash -c "OPENSEARCH_JAVA_HOME=/usr/share/wazuh-indexer/jdk \
                 bash /usr/share/wazuh-indexer/plugins/opensearch-security/tools/hash.sh -p '$1'" \
        2>/dev/null | tail -1
}

echo "Calculando resumenes con la herramienta de la imagen"
R_ADMIN=$(resumen "$ADMIN")
R_TABLERO=$(resumen "$TABLERO")

for r in "$R_ADMIN" "$R_TABLERO"; do
    case "$r" in
        \$2*) ;;
        *) echo "El resumen no tiene forma de bcrypt: '$r'"; exit 1 ;;
    esac
done

cat > "$DESTINO/.env" <<EOF
# Credenciales del sistema de gestion de eventos. Fichero fuera de git.
# Generado por proteccion/credenciales-wazuh.sh el $(date -Iseconds).
WAZUH_INDEXER_PASSWORD=$ADMIN
WAZUH_DASHBOARD_PASSWORD=$TABLERO
WAZUH_API_PASSWORD=$API
EOF
chmod 600 "$DESTINO/.env"

cp "$DESTINO/config/wazuh_indexer/internal_users.yml.plantilla" \
   "$DESTINO/config/wazuh_indexer/internal_users.yml"

python3 - "$DESTINO/config/wazuh_indexer/internal_users.yml" "$R_ADMIN" "$R_TABLERO" <<'PY'
import re
import sys
from pathlib import Path

fichero, r_admin, r_tablero = Path(sys.argv[1]), sys.argv[2], sys.argv[3]
texto = fichero.read_text(encoding="utf-8")

# Se sustituye el resumen del usuario que toca y no el primero que aparezca.
def cambiar(texto, usuario, nuevo):
    patron = re.compile(rf"(^{usuario}:\n(?:  .*\n)*?  hash: )\"[^\"]*\"", re.M)
    texto, n = patron.subn(rf'\1"{nuevo}"', texto)
    if n != 1:
        raise SystemExit(f"Se esperaba una sustitucion para {usuario} y hubo {n}")
    return texto

texto = cambiar(texto, "admin", r_admin)
texto = cambiar(texto, "kibanaserver", r_tablero)

fichero.write_text(texto, encoding="utf-8")
print("internal_users.yml actualizado")
PY

echo
echo "Usuarios que quedan en el indexador:"
grep -E '^[a-z]+:' "$DESTINO/config/wazuh_indexer/internal_users.yml" | sed 's/^/  /'
echo
echo "Credenciales en $DESTINO/.env, que no se versiona."
