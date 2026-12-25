# Servicios en contenedor

Cada servicio tiene una dirección fija dentro de su red y no publica puertos en el anfitrión, salvo la interfaz de Greenbone. Las imágenes están fijadas por su huella (*digest*), excepto las de Greenbone, que usa el fichero oficial del fabricante.

| Servicio | Dirección | Red | Fichero |
| --- | --- | --- | --- |
| DVWA | `10.10.20.20` | Expuesta | `docker/docker-compose.yml` |
| OWASP Juice Shop | `10.10.20.21` | Expuesta | `docker/docker-compose.yml` |
| nginx | `10.10.20.30` | Expuesta | `docker/docker-compose.yml` |
| Wazuh (indexador) | `10.10.40.10` | Vigilancia | `docker/wazuh/` |
| Wazuh (gestor) | `10.10.40.11` | Vigilancia | `docker/wazuh/` |
| Wazuh (panel) | `10.10.40.12` | Vigilancia | `docker/wazuh/` |
| Greenbone | `10.10.40.20` | Vigilancia | `docker/greenbone/` |
| Keycloak | `10.10.40.30` | Vigilancia | `docker/keycloak/` |
| Mailpit | `10.10.40.40` | Vigilancia | `docker/gophish/` |
| Gophish | `10.10.40.41` | Vigilancia | `docker/gophish/` |

## Redes de Docker

Los contenedores se conectan a los mismos puentes que las máquinas virtuales, por lo que comparten red a nivel 2. Docker tiene desactivada la gestión de iptables (`docker/daemon.json`) y todo el filtrado lo hacen las reglas de `scripts/nft/`.

El reparto de direcciones es el mismo en las cuatro redes:

| Rango | Uso |
| --- | --- |
| `.1` | Anfitrión y puerta de enlace |
| `.2` a `.99` | Direcciones fijas de máquinas y contenedores |
| `.100` a `.191` | DHCP |
| `.192` a `.255` | Direcciones que Docker asigna por su cuenta |

La red de vigilancia, `lab-soc-docker`, la crea Greenbone. Wazuh, Keycloak y Gophish la necesitan antes de arrancar:

```bash
cd /opt/cyber-lab/docker/greenbone
docker compose -f docker-compose.yml -f docker-compose.override.yml create
```

## DVWA

La base de datos se crea la primera vez desde `http://10.10.20.20/setup.php`, con el botón *Create / Reset Database*. El usuario es `admin` y la contraseña, `password`.

## nginx

Tiene dos configuraciones para medir el efecto del bastionado, `sin-endurecer.conf.plantilla` y `endurecido.conf.plantilla`. Se activa una copiándola sobre `activo.conf`:

```bash
cd /opt/cyber-lab/docker/nginx/conf.d
cp sin-endurecer.conf.plantilla activo.conf
docker exec nginx-dmz nginx -s reload
```

## Wazuh

Versión 4.14.7 en un solo nodo. Los dos primeros pasos se hacen una sola vez:

```bash
cd /opt/cyber-lab

# Contraseñas propias, guardadas en docker/wazuh/.env
bash proteccion/credenciales-wazuh.sh

# Certificados. La herramienta se descarga de Internet
lab net internet on soc
(cd docker/wazuh && docker compose -f generar-certificados.yml run --rm generador)
lab net internet off

# Arranque, junto con las máquinas del perfil
lab up soc

# Agentes del anfitrión y de linux-victim
bash proteccion/configurar-agentes.sh todo
```

El último guion necesita el agente ya instalado en la distribución de WSL y su paquete `.deb` en `/var/cache/wazuh-agent.deb`, porque `linux-victim` no tiene salida a Internet.

| Fuente | Agente | Origen |
| --- | --- | --- |
| Cortafuegos | `lab-host` | journald del anfitrión |
| Servidor web | `lab-host` | `/var/log/cyber-lab/nginx/access.log` |
| Sistema | `linux-victim` | journald de la máquina |

El panel está en `https://10.10.40.12:5601`. Las reglas propias van en `docker/wazuh/config/reglas/local_rules.xml`, con identificadores a partir de 100000.

`lab up soc` activa también el índice `wazuh-archives-*`, que guarda todos los eventos recibidos y no solo las alertas. Esto se repite en cada arranque porque la imagen restaura su configuración original.

`proteccion/bloquear-origen-nft` es una respuesta activa que bloquea direcciones con nftables. Sustituye a `firewall-drop`, que en Debian 13 no encuentra iptables y termina sin aplicar ningún bloqueo.

### Diagnóstico

```bash
docker exec wazuh-manager /var/ossec/bin/wazuh-analysisd -t     # valida la configuración y las reglas
docker exec -it wazuh-manager /var/ossec/bin/wazuh-logtest      # prueba una línea de registro
```

| Síntoma | Causa |
| --- | --- |
| La emisión de certificados se detiene en `Checking https://packages.wazuh.com` | La red de vigilancia no tiene salida a Internet |
| `Different number of dashboard node names and IPs` | Un nodo de `config/certs.yml` tiene más de una dirección |
| `Error loading the rules` | `local_rules.xml` contiene un grupo mal formado |
| `Invalid offset value` | Se ha usado `offset="after_prematch"` en un decodificador hijo |

## Greenbone

`docker-compose.yml` es el fichero oficial sin modificar, descargado el 16 de agosto de 2026. Los cambios del laboratorio están en `docker-compose.override.yml`: la red y la dirección fija.

```bash
cd /opt/cyber-lab/docker/greenbone
docker compose -f docker-compose.yml -f docker-compose.override.yml pull
lab net internet on soc
docker compose -f docker-compose.yml -f docker-compose.override.yml up -d
```

La primera sincronización de vulnerabilidades tarda varias horas. Al terminar, cierra la salida con `lab net internet off`. La interfaz está en `https://10.10.40.20` y la contraseña inicial aparece en el registro de `gvmd`.

## Keycloak

Importa al arrancar el dominio `cyber-lab`, con política de contraseñas, bloqueo por fuerza bruta, segundo factor obligatorio para el usuario `responsable` y tres roles.

```bash
cd /opt/cyber-lab/docker/keycloak
cp .env.ejemplo .env      # cambia las contraseñas antes de arrancar
docker compose up -d
```

Se ejecuta en modo de desarrollo, sin TLS. Está basado en [keycloak-postgres-realm-import](https://github.com/Shotafry/keycloak-postgres-realm-import).

## Gophish y Mailpit

Gophish envía la campaña de phishing simulada y Mailpit recibe todo el correo sin entregarlo fuera del laboratorio. Las plantillas de `docker/gophish/plantillas/` corresponden a una organización ficticia.

```bash
cd /opt/cyber-lab/docker/gophish
docker compose up -d
```

La administración de Gophish está en `http://10.10.40.41:3333` y el buzón de Mailpit en `http://10.10.40.40:8025`.
