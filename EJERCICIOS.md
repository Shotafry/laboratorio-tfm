# Qué hacer con el laboratorio una vez levantado

Este repositorio trae el laboratorio y no los ejercicios. Es a propósito.

Un entorno que viene con los ejercicios resueltos deja de servir para lo único
que sirve un laboratorio propio, que es obligarte a decidir. Ejecutar un guion
ajeno y ver que funciona no enseña nada que no enseñe un vídeo.

Lo que sí va aquí es la lista de lo que se puede hacer dentro, en qué orden, y
**dónde están las trampas**. Las trampas son la parte que cuesta descubrir, y
contarlas no te quita el trabajo: te ahorra las tardes que se van en perseguir
un síntoma que apunta al sitio equivocado.

---

## Antes de nada, comprueba que el aislamiento existe

```bash
lab up recon
lab status
```

`lab status` lee la tabla de reglas y se niega a decir que sí cuando no puede
saberlo: sin política cargada responde `INDETERMINADO` y no «aislado». Pero no
genera tráfico, así que no te dice si el aislamiento funciona, solo si existe.

Comprobarlo de verdad es el primer ejercicio, y consiste en lanzar desde el
puesto del atacante el tránsito que debe estar prohibido y mirar qué contesta.
Que sea `filtered` y no `closed` es la diferencia entre algo que descarta sin
responder y algo que simplemente no escucha.

**La trampa.** Durante el montaje de este laboratorio el cortafuegos se declaró
activo con el conjunto de reglas sin cargar, porque lo que respondía era el
gestor de servicios y no la tabla de reglas. Todo lo que midas a partir de aquí
depende de que el aislamiento sea real, así que empieza rompiéndolo a propósito
para ver si te enteras.

---

## 1. Reconocimiento

Desde el puesto del atacante, descubrir qué hay en la zona expuesta y qué
contesta la red corporativa.

**Lo que hay que producir:** un mapa de puertos y servicios de la zona expuesta,
y la comprobación de que la corporativa devuelve todo filtrado.

**Las trampas.**

Todos los puertos filtrados y todos cerrados son cosas distintas, y las
herramientas lo dicen con una palabra que se lee por encima. Filtrado significa
que algo descarta sin contestar, que es lo que hace un cortafuegos bien puesto.

Las herramientas de recolección de información pública inventan. Una de ellas
declaró treinta y siete perfiles de un nombre de usuario que no existe. Si vas a
llevar un hallazgo a un informe, visítalo antes uno por uno.

Y si haces reconocimiento sobre un dominio propio que sirve un proveedor
externo, los resultados hablan del proveedor y no de ti. Direcciones marcadas
como maliciosas que solo comparten red de entrega de contenidos no son un
hallazgo, son ruido.

---

## 2. Explotación y movimiento lateral

Entrar en la zona expuesta y desde ahí alcanzar la red corporativa.

**Lo que hay que producir:** acceso por dos vías distintas, una web y una de
sistema, y la demostración de que la red corporativa se alcanza desde la máquina
comprometida y no desde el puesto del atacante.

**Las trampas.**

El movimiento lateral no se demuestra con una captura de que llegas. Se
demuestra con dos: la misma orden fallando desde el atacante y funcionando desde
la máquina comprometida. Sin las dos mitades no has enseñado que el cortafuegos
se rodea, solo que existe un camino.

Al probar persistencia, reinicia. Una persistencia que no sobrevive a un
reinicio no es persistencia, y eso solo se ve reiniciando.

---

## 3. Protección

Endurecer los sistemas y medir el efecto.

**Lo que hay que producir:** una medición antes y otra después con la misma
herramienta, más una segunda herramienta que sirva de contraste.

**Las trampas.**

Una puntuación de bastionado sola no dice nada. Lo que dice algo es la
diferencia entre dos mediciones comparables, y aun así conviene contrastarla con
otra herramienta: aquí dos herramientas coincidieron en el agregado y
discreparon en el detalle, y la discrepancia era lo interesante.

Cuidado con lo que miden esas herramientas de verdad. Una comprobación de aviso
legal en el acceso puntuó cero porque busca treinta y una palabras en inglés, y
el aviso estaba en castellano.

Al configurar la política de contraseñas, pruébala provocándola. Una regla que
prohíbe usar el nombre de usuario en la contraseña puede estar comparando por
igualdad y aceptar cualquier variante que lo contenga.

---

## 4. Detección y respuesta

Desplegar la recogida de eventos, escribir tu propia regla de detección y
responder a un incidente que te montes tú.

**Lo que hay que producir:** dos fuentes de eventos llegando de verdad, una
regla propia que dispare en una prueba controlada, y un simulacro cronometrado.

**Las trampas.** Esta es la parte donde más cosas dicen lo que no es.

**Cuenta los eventos en el índice, no en la configuración.** Que el agente diga
que vigila una fuente no significa que entregue nada. Un filtro de diario
escrito donde parece que va se acepta sin una queja, el agente informa de que
está vigilando, y no llega ni un evento. El panel vacío se lee igual que si no
hubiera pasado nada.

**Archiva todo lo que llega y no solo lo que dispara una alerta.** Cuando una
regla no salta, la única forma de saber si el problema es la regla o la fuente
es mirar lo que llegó de verdad. Sin archivo estás a ciegas, y con archivo se
resuelve en un minuto.

**Comprueba que la respuesta automática ha hecho algo.** El guion de bloqueo que
traen algunos productos busca iptables, ipfw o pf, y en una máquina que solo
tiene nft escribe una línea en su registro y **termina con código de salida
cero**. El sistema lee ese cero y da la respuesta por ejecutada. En el
cortafuegos no hay ninguna regla. Aquí tienes `proteccion/bloquear-origen-nft`,
que sí la escribe, y su código explica el diálogo completo que hay que contestar
para que el bloqueo caduque.

**Cuidado con los controles que se solapan.** Si tienes tres cosas defendiendo
el mismo puerto, la segunda ejecución de tu prueba puede no registrar ni un
intento porque otra ya bloqueó el origen. Retira los bloqueos anteriores antes
de repetir una medición.

**Confirma la caída antes de arrancar el cronómetro** en una prueba de
recuperación. Un tiempo de cero segundos no distingue una recuperación
instantánea de una caída que nunca llegó a producirse.

---

## 5. Forense

Sacar una imagen del disco de una máquina y recuperar algo que se haya borrado.

**Lo que hay que producir:** una adquisición con verificación de integridad y la
recuperación de un artefacto, con su resumen criptográfico coincidiendo con el
que anotaste antes de borrarlo.

**Las trampas.**

La recuperación por inodo en ext4 devuelve **cero bytes sin dar error**. Al
borrar, el sistema conserva el inodo y le vacía la lista de bloques: el inodo
sigue ahí y ya no sabe dónde estaban sus datos. Los datos sí siguen. Lo que ya
no hay es quien diga dónde, así que hay que buscarlos por su forma en el espacio
no asignado.

Y una recuperación sin comparación no demuestra nada. Haber recuperado algo
parecido no es haber recuperado aquello.

**No cargues la imagen entera en memoria.** Un proceso sin límite dejó al
anfitrión sin memoria, el núcleo empezó a matar procesos y se llevó las cinco
máquinas virtuales de golpe, dos de ellas con el disco dañado.

**No guardes la cadena de custodia en `/tmp`.** En muchos sistemas vive en
memoria. Aquí se perdió dos minutos después de escribirla.

---

## 6. Gobierno

Escribir la política, analizar el riesgo del propio laboratorio y sacar un plan.

**Lo que hay que producir:** un inventario valorado, una tabla de riesgo con su
metodología declarada, y una lista priorizada de lo que arreglarías.

**Las trampas.**

**Lee el inventario del laboratorio, no lo escribas.** Pregúntale al hipervisor
qué máquinas hay, al cortafuegos qué segmentos existen y a los ficheros de
despliegue qué servicios corren. Un inventario escrito a mano envejece con quien
lo escribió y no con el sistema.

**Una tabla de riesgos con todo en verde no es una buena noticia, es un
síntoma.** Si te sale que en tu laboratorio no pasa nada, revisa las escalas
antes de darla por buena. La escala de valor de MAGERIT es logarítmica, y
multiplicarla por un porcentaje de degradación como si fuera lineal hunde el
impacto de cualquier daño parcial.

Y mira la frecuencia. Si el catálogo se aplica activo por activo, declarar una
amenaza como alta sobre catorce activos está afirmando ciento cuarenta sucesos
al año en un laboratorio que enciendes los fines de semana.

---

## El hilo que atraviesa todo esto

Si de todos los ejercicios te llevas una sola cosa, que sea esta.

Casi todo lo que sale mal en este laboratorio tiene la misma forma: **algo que
informa de una cosa distinta de la que dice informar**. Un cortafuegos activo
con las reglas sin cargar. Un servicio de hora sincronizado con el reloj quince
horas atrasado. Un agente que vigila y no entrega. Un bloqueo que termina bien y
no bloquea. Una recuperación que devuelve un fichero vacío sin error.

La única forma que hemos encontrado de saber si un control cubre lo que dice es
**provocarle el fallo que dice prevenir y ver si protesta**. Vale igual para un
cortafuegos, para una regla de detección, para una etapa de una cadena de
integración y para un guion propio de cuarenta líneas.

Y vale sobre todo para lo que escribes tú. La comprobación que más enseñó aquí
fue una puesta a propósito contra un fallo concreto, con su comentario
explicando por qué hacía falta. Estaba, estaba razonada, y preguntaba lo que no
era.

Eso es peor que no tener comprobación, porque da tranquilidad.
