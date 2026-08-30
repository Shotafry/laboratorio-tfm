# Greenbone Community en el segmento de vigilancia

Escáner de vulnerabilidades del laboratorio. Cubre el requisito correspondiente y y alimenta el análisis CVSS de el requisito correspondiente.

## Los dos ficheros

`docker-compose.yml` es el despliegue oficial del fabricante, **descargado sin modificar** de `https://greenbone.github.io/docs/latest/_static/docker-compose.yml` el 16 de agosto de 2026. No se toca. Para actualizar Greenbone se vuelve a descargar encima.

`docker-compose.override.yml` es lo propio del laboratorio, y son dos cambios. Los dos existen por la misma razón: aquí Docker no gestiona el cortafuegos, así que su red por defecto no tendría ni salida a Internet ni encaminamiento hacia el resto de segmentos, y los contenedores que descargan la fuente de vulnerabilidades se quedarían mudos.

1. La red por defecto pasa a ser el puente del segmento de vigilancia, de modo que los veintiún contenedores nacen dentro del segmento que les corresponde y su salida la gobierna la política del laboratorio.
2. La interfaz web recibe la dirección fija 10.10.40.20.

Separarlo así tiene una ventaja concreta: si el fabricante añade un servicio nuevo, entra en el segmento correcto sin que haya que acordarse de nada, porque no hay una lista de servicios que mantener.

## Puesta en marcha

Las imágenes se descargan sin abrir el laboratorio, porque `docker pull` lo ejecuta el anfitrión y el anfitrión tiene su propia salida por WSL. Lo que sí necesita salida es la sincronización de la fuente, que ocurre dentro de los contenedores.

```bash
docker compose -f docker-compose.yml -f docker-compose.override.yml pull

lab net internet on soc      # solo este segmento, no los cuatro
docker compose -f docker-compose.yml -f docker-compose.override.yml up -d
```

La primera sincronización **tarda horas**. Se lanza y se sigue trabajando en otra cosa. Al terminar:

```bash
lab net internet off
```

La interfaz queda en `https://10.10.40.20` y también en `https://127.0.0.1` desde el anfitrión. El usuario administrador se crea durante el primer arranque; la contraseña aparece en el registro de `gvmd`.

## Por qué en contenedor y no dentro de Kali

Regla del laboratorio: si el ejercicio necesita el sistema operativo, va en máquina virtual; si necesita solo el servicio, va en contenedor. Greenbone son veintiún procesos que se hablan entre ellos, y meterlos dentro de la máquina atacante mezclaría la herramienta de análisis con la de ataque, que son papeles distintos y viven en segmentos distintos.
