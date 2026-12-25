![Laboratorio TFM](imagenes/banner.svg)

# Laboratorio TFM

Entorno de prácticas de ciberseguridad que monté para mi trabajo de fin del Máster de Ciberseguridad, avalado por la UCAM (Universidad Católica de Murcia). Despliega cinco máquinas virtuales y varios servicios en contenedor sobre WSL2, repartidos en cuatro redes aisladas por un cortafuegos. Sirve para practicar reconocimiento, explotación, bastionado, detección, respuesta y análisis forense en un solo equipo.

## Arquitectura

| Red | Rango | Contenido |
| --- | --- | --- |
| Atacante | `10.10.10.0/24` | Kali Linux |
| Expuesta (DMZ) | `10.10.20.0/24` | Metasploitable 2, DVWA, OWASP Juice Shop y un nginx para bastionar |
| Corporativa | `10.10.30.0/24` | Dominio de Active Directory con Windows Server 2022 y Windows 11, y un servidor Debian 13 |
| Vigilancia (SOC) | `10.10.40.0/24` | Wazuh, Greenbone, Keycloak, Gophish y Mailpit |

El cortafuegos es nftables y descarta por defecto todo el tráfico entre redes. Solo permite estos flujos:

| Origen | Destino | Permitido |
| --- | --- | --- |
| Atacante | Expuesta | Todo |
| Expuesta | Corporativa | SSH, DNS, Kerberos, RPC, NetBIOS, LDAP, SMB, RDP, WinRM y NTP |
| Atacante, Expuesta y Corporativa | Vigilancia | Agente y API de Wazuh, y syslog |
| Vigilancia | Todas | Todo |
| Todas | Internet | Cerrado. Se abre por red con `lab net internet on` |

La red corporativa solo se alcanza desde una máquina comprometida de la red expuesta. Los intentos directos desde el atacante se descartan y quedan registrados para Wazuh.

## Requisitos

- Windows 10 (compilación 19041) o Windows 11, con WSL2.
- Virtualización activada en la BIOS y virtualización anidada disponible.
- 16 GB de memoria para los perfiles ligeros y 24 GB para usar las cinco máquinas a la vez.
- 160 GB de disco libres, y 200 GB recomendados.

`bootstrap.ps1` comprueba los requisitos sin modificar el equipo:

```powershell
.\bootstrap.ps1
```

Las imágenes de instalación de Kali, Debian, Windows y Metasploitable 2 se descargan aparte.

## Instalación

La guía completa está en [docs/instalacion.md](docs/instalacion.md). Las máquinas Linux se instalan con preseed y las Windows con `autounattend.xml`, sin intervención.

## Uso

El laboratorio se maneja con la orden `lab`:

| Orden | Función |
| --- | --- |
| `lab up <perfil>` | Arranca las redes, el cortafuegos, las máquinas y los contenedores del perfil |
| `lab down` | Para las máquinas y los contenedores |
| `lab status` | Muestra el estado de las redes, el cortafuegos, el aislamiento, los relojes y las máquinas |
| `lab pause` y `lab resume` | Guardan y recuperan el estado al hibernar el equipo |
| `lab net internet on [red]` | Abre la salida a Internet de una red (`attack`, `dmz`, `corp` o `soc`) o de todas |
| `lab net internet off` | Cierra la salida a Internet |
| `lab snapshot crear <nombre>` | Crea una instantánea de todas las máquinas. También admite `listar` y `volver` |

Cada perfil arranca lo necesario para un tipo de ejercicio:

| Perfil | Máquinas virtuales | Memoria |
| --- | --- | --- |
| `recon` | Kali, Metasploitable 2 y Debian | 6,5 GB |
| `exploit` | Las cinco | 14,5 GB |
| `devsecops` | Ninguna, solo contenedores | 2 GB |
| `soc` | Kali, Metasploitable 2 y Debian, con Wazuh | 6,5 GB, más unos 5 GB de Wazuh |
| `gobierno` | Ninguna | 0 |

## Documentación

- [Instalación](docs/instalacion.md)
- [Servicios en contenedor](docs/servicios.md)
- [Ejercicios](docs/ejercicios.md)

## Estructura

```
docker/       servicios en contenedor
docs/         documentación
proteccion/   certificados, credenciales y agentes de Wazuh
scripts/      orden lab, cortafuegos y utilidades
soc/          archivo de eventos de Wazuh
vms/          redes, instalación y configuración de las máquinas
```

## Seguridad

El laboratorio contiene software vulnerable y credenciales conocidas. No lo conectes a una red de producción ni publiques sus puertos. Las técnicas que se practican aquí solo pueden usarse en sistemas propios o con autorización por escrito.

El trabajo de fin de máster y la aplicación del ejercicio de desarrollo seguro no están incluidos.

## Licencia

[MIT](LICENSE)

---

Diseñé y monté este laboratorio para mi trabajo de fin de máster. Este README está redactado con ayuda de IA y revisado por mí.

Bray Lozano - [braylozano.com](https://braylozano.com)
