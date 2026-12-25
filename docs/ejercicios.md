# Ejercicios

Guía de los ejercicios que se pueden hacer en el laboratorio, con el resultado esperado de cada uno. No incluye las soluciones.

## Aislamiento de las redes

**Perfil:** `recon`

Comprobar desde `kali-attacker` que la red corporativa no es accesible.

- **Resultado:** `nmap` muestra los puertos de `10.10.30.0/24` como `filtered`, y el registro del cortafuegos contiene entradas `LAB-FW-DENY-ATACANTE-A-CORP`.
- `lab status` lee las reglas cargadas, pero no genera tráfico. La comprobación real es el escaneo.

## Reconocimiento

**Perfil:** `recon`

Identificar los equipos, puertos y servicios de la red expuesta.

- **Resultado:** inventario de servicios con su versión y las vulnerabilidades candidatas.
- Verifica a mano los resultados de las herramientas OSINT antes de incluirlos en un informe. Suelen devolver perfiles que no existen.

## Explotación y movimiento lateral

**Perfil:** `exploit`

Comprometer una máquina de la red expuesta y llegar desde ella a la corporativa.

- **Resultado:** acceso por una vulnerabilidad web y por una de sistema, y conexión a la red corporativa a través de la máquina comprometida.
- Documenta la misma conexión desde el atacante, donde falla, y desde la máquina comprometida, donde funciona.
- Reinicia la máquina para confirmar que la persistencia sigue activa.

## Bastionado

**Perfil:** `recon`

Aplicar medidas de seguridad en el servidor Debian y en nginx, y medir la mejora.

- **Resultado:** puntuación antes y después con la misma herramienta, contrastada con una segunda.
- Lynis busca palabras en inglés en el aviso legal de acceso, así que puntúa con cero un texto en español.
- La regla de Keycloak que impide usar el nombre de usuario como contraseña solo rechaza valores idénticos. Pruébala también con variantes.

## Detección y respuesta

**Perfil:** `soc`

Escribir una regla de Wazuh, provocar el ataque que detecta y responder al incidente.

- **Resultado:** una alerta con origen y destino, la dirección atacante bloqueada y la cronología del incidente.
- Comprueba en `wazuh-archives-*` que el evento llega antes de modificar la regla.
- Comprueba con `nft list ruleset` que el bloqueo se ha aplicado. El panel muestra la respuesta como ejecutada aunque falle.
- Retira los bloqueos anteriores antes de repetir una prueba.
- En una prueba de recuperación, confirma que el servicio ha caído antes de medir el tiempo.

## Análisis forense

**Perfil:** `soc`

Adquirir el segundo disco de `linux-victim` y recuperar un fichero borrado.

- **Resultado:** imagen del disco con su hash verificado, y el fichero recuperado con el mismo hash que el original.
- En ext4, la recuperación por inodo puede devolver un fichero de 0 bytes sin mostrar ningún error. En ese caso hay que buscar el contenido en el espacio no asignado (*file carving*).
- Guarda la cadena de custodia fuera de `/tmp`, que puede estar en memoria.
- Limita la memoria de la herramienta de análisis para no agotar la del anfitrión.

## Gestión de riesgos

**Perfil:** ninguno

Inventariar los activos del laboratorio, analizar sus riesgos y priorizar las medidas.

- **Resultado:** inventario valorado, matriz de riesgos y plan de tratamiento.
- `inventario-maquinas` genera el inventario a partir de libvirt y Docker.
- La escala de valor de MAGERIT es logarítmica y no se puede multiplicar directamente por un porcentaje de degradación.
