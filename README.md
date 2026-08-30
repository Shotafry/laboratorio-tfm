![cyber-lab](imagenes/banner.png)

# cyber-lab

Un laboratorio de ciberseguridad completo, definido en código, que se levanta en
un portátil. Cinco máquinas repartidas en cuatro segmentos que no se hablan
salvo permiso explícito, servicios vulnerables a propósito en una zona expuesta,
un dominio Windows y un centro de vigilancia que recoge de todos.

Aquí va la infraestructura y no los ejercicios, y es a propósito. Un entorno que
viene con todo resuelto deja de servir para lo único que sirve un laboratorio
propio, que es obligarte a decidir. Lo que sí encontrarás es
[EJERCICIOS.md](EJERCICIOS.md), con lo que se puede hacer dentro, en qué orden
y dónde están las trampas que a mí me costaron tardes.

```bash
lab up exploit      # levanta lo que necesita el perfil, y solo eso
lab status          # redes, cortafuegos, aislamiento, reloj y máquinas
lab down            # lo para todo
```

---

## De dónde nace

De un trabajo fin de máster de ciberseguridad, y de una decisión que tomé al
empezarlo.

Existen plataformas excelentes para practicar, con máquinas preparadas y
objetivos que se resuelven uno detrás de otro. Todas comparten una cosa: alguien
ya tomó las decisiones difíciles. La red viene segmentada, el objetivo viene
elegido y el entorno viene montado. Se practica la técnica y se salta el
criterio.

Este laboratorio parte de lo contrario. Montarlo obliga a decidir cuántos
segmentos hacen falta y por qué, qué tráfico se permite entre ellos, dónde vive
la vigilancia para seguir en pie cuando cae el resto, y qué va en máquina
virtual y qué en contenedor. Ninguna de esas preguntas aparece cuando el entorno
viene hecho, y todas aparecen en cualquier infraestructura real.

Y hay una razón práctica: un laboratorio propio admite ejercicios que un entorno
compartido no. Apagar servicios para medir el efecto, cifrar una máquina para
ensayar la recuperación, o sacar una imagen forense de un disco sin destruir el
resto. La condición para hacerlo sin consecuencias es el aislamiento, y el
aislamiento hay que diseñarlo desde el principio.

---

## Qué hay dentro

### Los cuatro segmentos

| Segmento | Rango | Qué vive ahí | Quién puede entrar |
|---|---|---|---|
| Atacante | 10.10.10.0/24 | Puesto del analista con las herramientas del oficio | Nadie |
| Zona expuesta | 10.10.20.0/24 | Servicios vulnerables a propósito | El atacante |
| Corporativa | 10.10.30.0/24 | Dominio Windows y servidor Linux | Solo desde la zona expuesta, pivotando |
| Vigilancia | 10.10.40.0/24 | Recogida de eventos, identidades y análisis | Nadie inicia conexiones hacia aquí |

La política del cortafuegos es **denegación por defecto**. Desde el segmento del
atacante, la red corporativa devuelve todos los puertos filtrados: para llegar
hay que comprometer una máquina de la zona expuesta y salir desde dentro, que es
como ocurre de verdad.

### Las máquinas

| Máquina | Segmento | Memoria | vCPU | Disco | Para qué está |
|---|---|---|---|---|---|
| kali-attacker | Atacante | 4 GB | 2 | 40 GB | Puesto de trabajo ofensivo y de análisis |
| metasploitable2 | Zona expuesta | 512 MB | 1 | 1 GB | Servidor deliberadamente vulnerable, se importa ya hecho |
| linux-victim | Corporativa | 2 GB | 2 | 15 + 4 GB | Servidor con datos, y un segundo disco para la adquisición forense |
| dc01 | Corporativa | 4 GB | 2 | 60 GB | Controlador de dominio Windows |
| ws01 | Corporativa | 4 GB | 2 | 40 GB | Puesto de usuario unido al dominio |

El disco es lo que se aprovisiona, no lo que ocupa. Los discos crecen según se
usan, así que los 160 GB de la columna no se reservan de golpe.

### Los servicios en contenedor

| Conjunto | Segmento | Qué aporta |
|---|---|---|
| Zona expuesta | 10.10.20.0/24 | Dos aplicaciones web vulnerables y un servidor web para endurecer |
| Gestión de eventos | Vigilancia | Recoge, correlaciona, alerta y ejecuta respuesta activa |
| Identidades | Vigilancia | Política de contraseñas, segundo factor y roles diferenciados |
| Análisis de vulnerabilidades | Vigilancia | Escaneo autenticado de las máquinas |
| Concienciación | Vigilancia | Campaña de phishing simulada, con sumidero de correo propio |

---

## Antes de empezar

### Lo que necesitas

- **Windows 10 o 11** con WSL2 y virtualización anidada disponible.
- **Virtualización activada en el firmware**, y el arranque seguro **desactivado**. Las dos cosas a la vez no suelen poder: en muchos equipos el arranque seguro impide la virtualización anidada, y el síntoma no aparece al arrancar sino más tarde, cuando una máquina se niega a usar aceleración por hardware sin decir por qué.
- **Imágenes de instalación** de Kali, Debian, Windows Server y Windows 11, más los controladores virtio. No están aquí: son descargas tuyas y pesan gigas.

### Lo que consume de verdad

Estas cifras están medidas sobre el laboratorio en marcha, no estimadas.

| Recurso | Cuánto | Detalle |
|---|---|---|
| Memoria, todas las máquinas a la vez | **14,5 GB** | Por eso los perfiles levantan solo lo que hace falta |
| Memoria, perfil más ligero | **6,5 GB** | Reconocimiento: atacante y las dos víctimas Linux |
| Disco del laboratorio | **157 GB** | Con las cinco máquinas instaladas y las imágenes de contenedor. Reserva 200 GB |
| Contenedores | 31 imágenes | El análisis de vulnerabilidades son 21 de ellas |

**Con 16 GB de memoria en el equipo se puede trabajar**, pero no con todo
encendido a la vez. Es la razón de que exista el reparto por perfiles: cada uno
levanta las máquinas de su ejercicio y deja el resto apagado.

Un aviso que sale de una tarde perdida: si dejas al anfitrión sin memoria, el
núcleo empieza a matar procesos y lo más grande que encuentra son las máquinas
virtuales. Aquí se llevó las cinco de golpe y dejó dos discos dañados. Los
límites de recursos están puestos por eso.

---

## Instalación

### 1. Comprobar antes de tocar nada

```powershell
.\bootstrap.ps1
```

Comprueba WSL2, la virtualización anidada, la memoria, el disco libre y las
imágenes de instalación, y **dice exactamente qué falta** en lugar de empezar y
romperse a la mitad. No modifica nada.

### 2. Crear la distro y enlazar las órdenes

La distro vive fuera de cualquier carpeta sincronizada, porque son decenas de
gigas. Con ella creada:

```bash
bash /opt/cyber-lab/scripts/instalar-ordenes.sh
```

Eso deja en `/usr/local/bin` los enlaces a `lab` y al resto de órdenes. Son
**enlaces al repositorio y no copias**: editar un guion ya lo cambia dentro del
laboratorio. Si un arreglo parece no surtir efecto, lo primero que hay que
comprobar es que la orden no se haya vuelto una copia.

### 3. La política de cortafuegos, antes que nada

```bash
sudo cp /opt/cyber-lab/scripts/lab-firewall.service /etc/systemd/system/
sudo systemctl enable --now lab-firewall
```

Sin esta unidad hay una ventana entre el arranque del sistema y la primera orden
en la que los cuatro puentes están levantados, el reenvío activo y la política
sin cargar. Aquí pasó, y el indicador de aislamiento salía en verde mientras
duraba.

### 4. El resto

Los pasos siguientes están en [ARRANQUE.md](ARRANQUE.md): las imágenes de
instalación, los certificados de la autoridad propia, el servidor de identidades
y la creación de las máquinas.

---

## Uso

```
lab up <perfil>              recon | exploit | devsecops | soc | gobierno
lab down                     para máquinas y contenedores
lab status                   redes, cortafuegos, aislamiento, reloj, máquinas
lab pause                    guarda el estado antes de hibernar el portátil
lab resume                   restaura y verifica la deriva de reloj
lab net internet on          salida al exterior por los cuatro segmentos
lab net internet on <seg>    solo por uno: attack, dmz, corp o soc
lab net internet off         cierra la salida por completo
lab snapshot crear|listar|volver <nombre>
lab console <maquina>
```

### Los perfiles

| Perfil | Máquinas que levanta | Memoria | Para qué |
|---|---|---|---|
| `recon` | Atacante y las dos víctimas Linux | 6,5 GB | Reconocimiento pasivo y activo |
| `exploit` | Las cinco | 14,5 GB | Explotación, post-explotación y movimiento lateral |
| `devsecops` | Ninguna, solo contenedores | 2 GB | Análisis de aplicación y cadena de integración |
| `soc` | Atacante y las dos víctimas Linux | 6,5 GB | Detección, respuesta y forense |
| `gobierno` | Ninguna | 0 | Trabajo documental |

`lab up` levanta las máquinas del perfil y los servicios de la zona expuesta, y
en el perfil del centro de operaciones también el gestor de eventos. **El
servidor de identidades, el analizador de vulnerabilidades y la campaña de
concienciación viven en su propio fichero de composición** y se levantan a mano
desde su carpeta. Cada uno tiene sus credenciales y sus certificados, y
levantarlos todos juntos son varios gigas que casi nunca hacen falta a la vez.

El perfil del centro de operaciones no levanta las máquinas Windows a propósito.
Nacieron dentro de él pensando que la vigilancia vigila el dominio, y en la
práctica ningún ejercicio las usa. Son 8 GB que hacen falta en otro sitio.

### El aislamiento es el estado por defecto

La salida a Internet está cerrada. Abrirla es una decisión explícita, sirve para
aprovisionar, y se vuelve a cerrar en cuanto deja de hacer falta:

```bash
lab net internet on corp     # solo el segmento que lo necesita
# ... instalar lo que sea ...
lab net internet off
```

---

## Cómo saber que ha ido bien

Aquí no vale un «debería funcionar». Estas órdenes comprueban de verdad, y hay
una razón: durante el montaje el cortafuegos se declaró **activo con el conjunto
de reglas sin cargar**, porque lo que respondía era el gestor de servicios y no
la tabla de reglas.

```bash
lab status
```

Cinco comprobaciones: los cuatro segmentos levantados, la política cargada, el
aislamiento probado provocando el tránsito que debe estar prohibido, la deriva
de reloj de cada máquina y el estado de las máquinas.

**La del aislamiento se niega a decir que sí cuando no puede saberlo.** Si la
tabla de reglas no está cargada no responde «aislado», responde
`INDETERMINADO`, porque sin política no hay nada que aísle. Eso es lo que aquí
falló: el chequeo ingenuo daba verde con los puentes arriba, el reenvío activo y
ninguna regla puesta.

Lo que **no** hace es generar tráfico. Comprobar de verdad que un tránsito
prohibido falla es un ejercicio y lo tienes en [EJERCICIOS.md](EJERCICIOS.md):
lánzalo desde el atacante contra la red corporativa y mira qué contesta.

Y la del reloj está porque el equipo hiberna. Al volver, las máquinas van con
horas de retraso, y eso desordena la correlación de eventos. El servicio de hora
no sirve para detectarlo: aquí se declaró sincronizado con su máquina quince
horas atrasada.

---

## Lo que no está incluido, y por qué

- **Las imágenes de instalación.** Son descargas tuyas y pesan gigas.
- **Las credenciales.** Cada servicio trae un fichero de ejemplo con valores de relleno. La primera cosa que hace el arranque es pedirte que los cambies.
- **Los certificados.** Se generan en tu máquina con la autoridad propia del laboratorio, y las claves privadas no salen de ahí.
- **La aplicación del ejercicio de desarrollo seguro.** Era una aplicación propia con vulnerabilidades reintroducidas a mano, y no se publica. El ejercicio se puede repetir con cualquier aplicación deliberadamente vulnerable.
- **Las capturas y el informe del trabajo del que salió esto.** No pintan nada aquí.

---

## Uso responsable

Este laboratorio corre software deliberadamente vulnerable y herramientas
ofensivas. Está diseñado para vivir **aislado**, y la salida a Internet está
cerrada por defecto por ese motivo.

Lo que aprendas aquí se usa contra infraestructura propia o contra sistemas para
los que tengas autorización expresa y por escrito. Nada más. Si un dominio es
tuyo pero lo sirve un proveedor externo, la autorización sobre el dominio no es
autorización sobre la infraestructura de quien lo sirve.

---

## Estructura

```
cyber-lab/
├── bootstrap.ps1        comprueba prerrequisitos y dice qué falta
├── teardown.ps1         destruye el laboratorio, preguntando antes
├── ARRANQUE.md          instalación desde cero, paso a paso
├── EJERCICIOS.md        qué hacer con el laboratorio, y dónde están las trampas
├── scripts/             el gestor lab y las herramientas de apoyo
├── vms/                 definiciones de máquina y ficheros de instalación
├── docker/              los conjuntos de servicios en contenedor
├── proteccion/          certificados, credenciales y despliegue de agentes
├── soc/                 lo que enciende el archivo del sistema de eventos
├── imagenes/            el banner
└── LICENSE
```

### Lo que no vas a encontrar, y por qué

**Los guiones que hacen los ejercicios.** No están el reconocimiento, la
explotación, el pivote, el bastionado, la caza, el simulacro ni el forense.
Ejecutar un guion ajeno y ver que funciona no enseña nada, y este laboratorio
existe para lo contrario. En su lugar, [EJERCICIOS.md](EJERCICIOS.md) dice qué
hacer y dónde están las trampas, que es la parte que de verdad cuesta descubrir.

**El ejercicio de desarrollo seguro.** Dependía de una aplicación propia que no
se publica. Se repite con cualquier aplicación deliberadamente vulnerable.

Sí está `proteccion/bloquear-origen-nft`, que no resuelve ningún ejercicio:
arregla un hueco real. El guion de bloqueo que traen algunos productos busca
iptables, y en una máquina que solo tiene nft termina con código de salida cero
sin escribir ninguna regla.

---

## Licencia

MIT. Haz lo que quieras con esto, y si lo mejoras, cuéntamelo.

Escrito por **Bray**.
