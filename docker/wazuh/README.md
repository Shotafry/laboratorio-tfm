# Sistema de gestión de eventos del laboratorio

Wazuh 4.14.7 en un solo nodo, dentro del segmento del centro de operaciones.

| Pieza | Dirección | Qué hace |
|---|---|---|
| `wazuh.indexer` | 10.10.40.10:9200 | Guarda e indexa los eventos. Es un OpenSearch |
| `wazuh.manager` | 10.10.40.11 | Recibe de los agentes, aplica reglas y decide qué es alerta |
| `wazuh.dashboard` | 10.10.40.12:5601 | Interfaz de consulta |

Nada de eso está publicado en el anfitrión. Se alcanza desde dentro del
segmento, que es donde están los agentes y desde donde se captura.

## Puesta en marcha desde cero

El orden importa y los dos primeros pasos son de una sola vez.

```bash
# 1. Credenciales propias y su resumen bcrypt para el indexador
bash proteccion/credenciales-wazuh.sh

# 2. Certificados. ESTE PASO NECESITA INTERNET y es el único que lo necesita
lab net internet on
cd docker/wazuh && docker compose -f generar-certificados.yml run --rm generador
lab net internet off

# 3. Arranque
docker compose up -d

# 4. Agentes
bash proteccion/configurar-agentes.sh todo
```

## Las tres fuentes de eventos

| Fuente | Agente | De dónde sale |
|---|---|---|
| Cortafuegos | `lab-host` | Registro del núcleo del anfitrión, por journald, filtrado por transporte `kernel` |
| Aplicación web | `lab-host` | `/var/log/cyber-lab/nginx/access.log`, que el contenedor de nginx escribe en un directorio de la distro |
| Sistema | `linux-victim` | journald de la máquina: autenticación, sesiones y uso de sudo |

El servidor web no lleva agente dentro a propósito. Meterlo obliga a construir
una imagen propia, y entonces el sujeto medido en el bastionado de la capa web
deja de ser la imagen del fabricante. Sacando el registro a un directorio de la
distro lo lee el agente del anfitrión y la imagen se queda como está.

El cortafuegos se lee de journald y no de `dmesg -T` porque `dmesg` calcula la
hora desde el reloj monótono, que no avanza mientras el equipo está suspendido.
En este anfitrión, que hiberna entre sesiones, la diferencia llegó a dieciséis
segundos sobre el mismo suceso. Un sistema de correlación con las horas mal no
correlaciona.

## Lo que cambia respecto del despliegue de referencia

**Credenciales propias.** Las de referencia (`admin/SecretPassword` y
`kibanaserver/kibanaserver`) están publicadas en la documentación del producto.
Se generan con `proteccion/credenciales-wazuh.sh`, que calcula el resumen bcrypt
con la herramienta que trae la propia imagen. Los tres usuarios de demostración
que no se usan se quitan del catálogo.

**El `wazuh.yml` del tablero no se monta.** El guion de arranque de la imagen
añade a ese fichero el bloque con la dirección de la API y su contraseña,
tomándola del entorno, y solo lo añade si no encuentra ya el identificador
dentro. Montando el de referencia pasan las dos cosas malas: su contraseña
publicada gana, porque el bloque ya está; y si se quitara el bloque, el guion
escribiría la contraseña de verdad dentro de un fichero del repositorio. Sin
montarlo, el volumen recibe el que trae la imagen, con el bloque comentado.

**Montón de Java limitado a 2 GB** en el indexador. Sin límite, OpenSearch
reclama la mitad de la memoria de la máquina y no queda sitio para las máquinas
virtuales. Estaba previsto como riesgo en el diseño del laboratorio.

**Comprobación de salud por certificado y no por puerto.** El puerto 9200
responde mucho antes de que el complemento de seguridad haya inicializado su
índice, y arrancar el manager en esa ventana lo deja sin poder escribir. La
comprobación consulta el estado del clúster con el certificado de administración,
que ya está montado, de modo que la credencial no tiene que entrar en el entorno
del contenedor solo para eso.

**Imágenes fijadas por digest**, como el resto del laboratorio.

## Lo que costó, para no repetirlo

**Una sola dirección por nodo en `config/certs.yml`.** La herramienta de emisión
compara la cantidad de nombres con la de direcciones y aborta si no coinciden.
Con dos direcciones para un nombre no emite nada, y el mensaje habla del nodo del
tablero aunque el error esté en la lista.

**El generador de certificados necesita Internet.** No trae la herramienta
dentro: la descarga al arrancar. Sin salida se queda parado en `Checking
https://packages.wazuh.com/...` sin decir que está esperando la red, y no termina.
Y tiene que ir en una de las cuatro redes del laboratorio, porque la cadena de
salida del cortafuegos solo contempla esas: en una red creada por compose no hay
salida ni con el aislamiento abierto.

**Un `local_rules.xml` con un grupo vacío no arranca.** `wazuh-analysisd` termina
con `Error loading the rules` y el manager se queda con todos sus servicios
caídos, incluido el de registro de agentes. Desde fuera se ve como un contenedor
en marcha que no acepta agentes.

**`offset="after_prematch"` solo vale en el decodificador que declara el
prematch**, no en los que lo heredan por `<parent>`. En los hijos da `Invalid
offset value` y tira el manager entero. Cada hijo lleva la expresión completa.

Para diagnosticar cualquiera de las dos últimas, el camino corto es:

```bash
docker exec wazuh-manager /var/ossec/bin/wazuh-analysisd -t   # valida y dice dónde
docker exec -it wazuh-manager /var/ossec/bin/wazuh-logtest    # prueba una línea
```

## Reglas propias

En `config/reglas/`, montadas fichero a fichero y no como directorio: el manager
carga lo que su configuración enumera, y un directorio montado encima taparía el
catálogo que trae la imagen.

El caso de uso que implementan está en
EJERCICIOS.md, apartado de deteccion y respuesta. La regla la escribes tu, y
el fichero de reglas trae una plantilla con la forma y las comprobaciones.
