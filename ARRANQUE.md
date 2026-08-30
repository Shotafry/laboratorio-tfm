# Levantar el laboratorio desde cero

Esto es lo que hay que hacer una vez, sobre una máquina que no tiene nada. Para
el día a día basta con `lab up <perfil>`, y si vienes de hibernar, con
`lab resume`.

El orden importa. Cada bloque depende de que el anterior esté hecho.

---

## 0. Comprobar antes de tocar nada

```powershell
.\bootstrap.ps1
```

No instala nada. Mira si este equipo puede con el laboratorio y dice qué falta.
Si algo sale como FALTA, resuélvelo antes de seguir: los requisitos de un
entorno así no se descubren leyendo, se descubren a la tercera máquina.

---

## 1. La distro y las órdenes

El laboratorio corre dentro de una distro de WSL, y su disco pesa decenas de
gigas, así que ponla fuera de cualquier carpeta que sincronices con la nube.

```powershell
wsl --import cyber-lab C:\cyber-lab\wsl <imagen-base.tar>
```

Dentro de la distro, enlaza el repositorio y las órdenes:

```bash
ln -s /mnt/c/ruta/donde/clonaste/cyber-lab /opt/cyber-lab
bash /opt/cyber-lab/scripts/instalar-ordenes.sh
```

Eso deja en `/usr/local/bin` los enlaces a `lab`, `vm-exec`, `win-exec` y el
resto. Son **enlaces al repositorio y no copias**: editar un guion ya lo cambia
dentro del laboratorio, y al revés. Si un arreglo parece no surtir efecto, lo
primero que hay que mirar es que la orden no se haya vuelto una copia.

---

## 2. La política de cortafuegos, antes que nada

```bash
sudo cp /opt/cyber-lab/scripts/lab-firewall.service /etc/systemd/system/
sudo systemctl enable --now lab-firewall
```

Sin esta unidad hay una ventana entre el arranque del sistema y la primera orden
en la que los cuatro puentes están levantados, el reenvío activo y la política
sin cargar.

Aquí pasó, y lo peor no fue que pasara: fue que durante esa ventana el indicador
de aislamiento salía en verde, porque lo que respondía era el gestor de
servicios y no la tabla de reglas.

---

## 3. Las imágenes de instalación

No están en el repositorio. Son descargas tuyas y pesan gigas: Kali, Debian,
Windows Server, Windows 11 y los controladores virtio.

Déjalas donde quieras y tráelas al almacén del laboratorio:

```bash
iso-al-laboratorio /ruta/a/la/imagen.iso
```

Van a `/var/lib/libvirt/isos` y quedan marcadas como inmutables, y esa marca
tiene un motivo concreto.

**Nunca uses `virsh undefine <maquina> --remove-all-storage`.** Esa opción borra
todo el almacenamiento asociado al dominio, y el hipervisor no distingue entre
el disco de la máquina y un lector de solo lectura que apunta a una imagen tuya.
Aquí se llevó por delante dos imágenes de instalación que no eran del
laboratorio.

Para rehacer una máquina: `virsh destroy X`, `virsh undefine X --nvram`, y borra
a mano solo su disco.

---

## 4. Los certificados

```bash
bash /opt/cyber-lab/proteccion/emitir-certificados.sh
```

Crea la autoridad propia del laboratorio y el certificado del servidor web con
su nombre alternativo. Las claves privadas se quedan en la distro y no salen de
ahí.

---

## 5. Los servicios en contenedor

Cada conjunto trae un fichero de entorno de ejemplo con valores de relleno.
Cópialo y pon los tuyos antes de levantar nada:

```bash
cd /opt/cyber-lab/docker/keycloak && cp .env.ejemplo .env
```

Genera contraseñas de verdad, que para eso hay una orden en el comentario del
propio fichero. Las del despliegue de referencia de algunos productos están
publicadas en su documentación, y usarlas equivale a no tener ninguna.

Para el gestor de eventos hay además una orden que genera sus credenciales y
sustituye las de fábrica:

```bash
bash /opt/cyber-lab/proteccion/credenciales-wazuh.sh
```

---

## 6. Las máquinas

```bash
bash /opt/cyber-lab/vms/crear/kali-attacker.sh
```

Y así con cada una. La máquina deliberadamente vulnerable no se instala: su
imagen de disco se descarga ya hecha y su guion la importa.

Las dos Windows necesitan además el módulo de administración remota en la
distro, que es por donde se las maneja:

```bash
pip install --break-system-packages pywinrm
``` Las instalaciones son desatendidas: el fichero de respuestas
va dentro de `vms/preseed` para las Linux y `vms/unattend` para las Windows.

Las cinco máquinas se instalan con la misma contraseña, `CyberLab.2026`, escrita
en claro dentro de los ficheros de instalación. Es lo normal en un laboratorio
que vive aislado y al que hay que poder entrar sin buscar nada. Si el tuyo va a
estar accesible desde algo más que tu propio equipo, cámbiala ahí antes de
instalar.

Mientras se instalan puedes mirar cómo van sin abrir ninguna consola:

```bash
pantalla dc01
```

Dos avisos que aquí costaron una tarde cada uno.

**Una imagen de Windows con varias ediciones no se instala sola.** Indicar cuál
quieres por su nombre no basta: lo que determina la edición durante la
instalación es la clave, y sin ella el instalador se para a preguntar. Una
instalación que pregunta ya no es desatendida.

**En Windows cliente, poner la contraseña del administrador integrado en el
fichero de respuestas le asigna la clave y deja la cuenta deshabilitada.** En
Windows Server la habilita. Mismo campo, comportamiento contrario, y no está
señalado en ningún sitio. Crea en el fichero de respuestas una cuenta local del
grupo de administradores o terminarás con una máquina instalada en la que no
puede entrar nadie.

### El dominio

Con las dos máquinas Windows instaladas, el dominio se monta con tres guiones,
en este orden y con la orden de administración remota:

```bash
win-exec dc01 --fichero /opt/cyber-lab/vms/config/dc01-promocionar.ps1
win-exec dc01 --fichero /opt/cyber-lab/vms/config/dc01-estructura-directorio.ps1
win-exec ws01 --fichero /opt/cyber-lab/vms/config/ws01-unir-dominio.ps1
```

El primero promociona el controlador y reinicia, así que espera a que vuelva
antes de lanzar el segundo.

---

## 7. Los agentes del sistema de eventos

El agente se instala desde la propia distro, porque las máquinas del segmento
corporativo no tienen salida a Internet. Deja antes su paquete donde el guion lo
espera:

```bash
curl -o /var/cache/wazuh-agent.deb <url-del-paquete-de-tu-version>
bash /opt/cyber-lab/proteccion/configurar-agentes.sh
```

Y después enciende el archivo de todo lo que llega, no solo de lo que dispara
una alerta:

```bash
bash /opt/cyber-lab/soc/activar-archivo-en-el-indice.sh
```

Esto último parece un detalle y es lo que separa poder depurar de no poder. El
gestor escribe en su fichero de archivo todo lo que le llega, pero el remitente
que lo lleva al índice trae esa entrada apagada de fábrica. Sin ella, cuando una
regla no salte no vas a poder distinguir si el problema es la regla o si el
evento nunca llegó.

---

## Comprobar que ha ido bien

```bash
lab up recon
lab status
```

`lab status` comprueba cinco cosas: los segmentos, la política del cortafuegos,
el aislamiento, la deriva de reloj de cada máquina y el estado de las máquinas.

La del aislamiento no genera tráfico, lee la tabla de reglas. Lo que sí hace es
negarse a decir que sí cuando no puede saberlo: sin la tabla cargada responde
`INDETERMINADO` y no «aislado». Si quieres verlo, vacía el conjunto de reglas a
propósito y vuelve a pasarla.

Comprobar el aislamiento de verdad, lanzando el tránsito que debe estar
prohibido, es el primer ejercicio de [EJERCICIOS.md](EJERCICIOS.md).

Y a partir de aquí, [EJERCICIOS.md](EJERCICIOS.md).
