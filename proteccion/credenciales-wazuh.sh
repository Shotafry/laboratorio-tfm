#!/usr/bin/env bash
# Genera las credenciales del sistema de gestion de eventos y sus resumenes.
#
# POR QUE NO SE DEJAN LAS DE DEMOSTRACION
#
# El despliegue de referencia trae usuarios de demostracion con contrasenas
# publicadas en la documentacion: admin/SecretPassword y kibanaserver/kibanaserver.
# Estan en internet y en cada copia del repositorio de Wazuh.
#
# El servicio vive en un segmento aislado, asi que el riesgo practico es bajo,
# pero dejarlas seria justo lo que la etapa de secretos de la cadena de
# integracion existe para encontrar. Y ademas hace que la prueba de que se
# configuro un control de acceso valga menos.
#
# EL RESUMEN NO SE PUEDE ESCRIBIR A MANO
#
# El indexador guarda las contrasenas como resumen bcrypt en internal_users.yml.
# El resumen se calcula con la herramienta que trae la propia imagen, no con una
# libreria de fuera, para que el formato y el coste sean los que el producto
# espera.
set -euo pipefail

DESTINO=/opt/cyber-lab/docker/wazuh
IMAGEN=wazuh/wazuh-indexer:4.14.7

# Se lee un bloque acotado y se corta con cut, no con head. Con `tr < /dev/urandom
# | head -c` el head cierra la tuberia, tr muere con SIGPIPE, y con pipefail
# activo eso mata el guion entero con un 141 que no dice nada.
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

python3 - "$DESTINO/config/wazuh_indexer/internal_users.yml" "$R_ADMIN" "$R_TABLERO" <<'PY'
import re
import sys
from pathlib import Path

fichero, r_admin, r_tablero = Path(sys.argv[1]), sys.argv[2], sys.argv[3]
texto = fichero.read_text(encoding="utf-8")

# Se sustituye el resumen del usuario que toca y no el primero que aparezca:
# el fichero trae cinco usuarios de demostracion y todos tienen una clave hash.
def cambiar(texto, usuario, nuevo):
    patron = re.compile(rf"(^{usuario}:\n(?:  .*\n)*?  hash: )\"[^\"]*\"", re.M)
    texto, n = patron.subn(rf'\1"{nuevo}"', texto)
    if n != 1:
        raise SystemExit(f"Se esperaba una sustitucion para {usuario} y hubo {n}")
    return texto

texto = cambiar(texto, "admin", r_admin)
texto = cambiar(texto, "kibanaserver", r_tablero)

# Los tres usuarios de demostracion que no se usan se quitan. Una cuenta que no
# hace falta y que tiene contrasena publicada no se deja puesta.
for sobra in ("kibanaro", "logstash", "readall", "snapshotrestore"):
    texto = re.sub(rf"^{sobra}:\n(?:  .*\n|  - .*\n)*", "", texto, flags=re.M)

texto = texto.replace('description: "Demo admin user"',
                      'description: "Administracion del indexador, laboratorio"')
texto = texto.replace('description: "Demo kibanaserver user"',
                      'description: "Cuenta de servicio del tablero, laboratorio"')

fichero.write_text(texto, encoding="utf-8")
print("internal_users.yml actualizado")
PY

echo
echo "Usuarios que quedan en el indexador:"
grep -E '^[a-z]+:' "$DESTINO/config/wazuh_indexer/internal_users.yml" | sed 's/^/  /'
echo
echo "Credenciales en $DESTINO/.env, que no se versiona."
