# Servicios del laboratorio en contenedores

## Por qué Docker no gestiona el cortafuegos

`daemon.json` desactiva la gestión de iptables por parte de Docker. La razón es que, por defecto, Docker pone la política de la cadena FORWARD de iptables en DROP y añade sus propias reglas de aceptación para sus redes. En un equipo normal eso es correcto, pero aquí conviviría con la política de nftables del laboratorio y tendríamos dos cortafuegos decidiendo sobre el mismo tráfico, cada uno sin saber del otro.

El resultado práctico sería que el tráfico entre máquinas virtuales de segmentos distintos, que no es tráfico de Docker, quedaría bloqueado por reglas que nadie escribió a propósito. Y peor: al depurar, las reglas que uno lee en los ficheros del proyecto no serían las que de verdad se aplican.

Con `"iptables": false`, toda la política vive en `scripts/nft/`, está versionada, se lee de un vistazo y es la que realmente decide. La salida a Internet de los contenedores la da la misma regla de traducción de direcciones que la de las máquinas virtuales, porque comparten los mismos rangos.

## Cómo se conectan los contenedores a los segmentos

## DVWA necesita crear su base la primera vez

Recién levantado, DVWA redirige todo a su instalador y ningún acceso funciona. Hay que pulsar una vez el botón de crear la base de datos, o hacerlo desde la línea de órdenes:

```bash
G=/tmp/dvwa.cookie
T=$(curl -sS -c $G -b $G http://10.10.20.20/setup.php | grep -oP "user_token.\s*value=.\K[^'\"]+" | head -1)
curl -sS -c $G -b $G -X POST -d "create_db=Create+%2F+Reset+Database&user_token=$T" http://10.10.20.20/setup.php >/dev/null
```

Después entra con `admin` y `password`, que son las credenciales de fábrica. El dato importa para el ejercicio: una aplicación que conserva su usuario de fábrica ya es un hallazgo.

La misma orden sirve para dejar la aplicación como estaba después de un ejercicio destructivo.

## Redes

Las redes de Docker se crean con el driver `bridge` apuntando por nombre a los puentes que ya ha creado libvirt. Docker no crea un puente nuevo: se engancha al existente. Así, contenedores y máquinas virtuales del mismo segmento comparten dominio de difusión y se ven en capa 2, que es lo que hace que el escaneo y el movimiento lateral se comporten como en una red real.

Reparto de direcciones dentro de cada segmento:

| Rango | Para qué |
|---|---|
| `.1` | Puerta de enlace, que es el host del laboratorio |
| `.10` a `.99` | Máquinas virtuales, con reserva por MAC |
| `.100` a `.199` | Concesiones dinámicas de DHCP |
| `.200` a `.250` | Contenedores, con dirección fija |
