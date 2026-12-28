# Lie Engine 2.1 · Lab 02 · Lie Cube

Cada ladrillo de **Lie Cube** ocupa una caja de ocho vértices y doce triángulos. El shader busca la superficie del escaneo dentro de la caja en cada píxel. El experimento mide si el ahorro de geometría compensa ese trabajo, especialmente al acercarse al muro de un distrito de 10 000 ladrillos.

El [Lab 01](https://github.com/heliossamuelhernandezreyes/Lie-Engine/tree/29bf17432b76c1ed817dc0a6b0b62fbff5d98cc1/lie2) conserva el comparador original. El nuevo paquete de depuración para Android ARM64 se llama `org.lieengine.radial.lab02`, versión `2.1.0-lab.2`. Puede instalarse junto a Lab 01. Usa Godot 4.7.2 Mobile con Vulkan y funciona sin conexión.

## Probar en Android

1. En horizontal, selecciona **Distrito**, **1280 × 800**, **Cerca** y **Comparar los 3**. La cámara pasa por encima del muro frontal y mira hacia el exterior desde dentro del edificio. La prueba regresa al encuadre inicial.
2. Para reproducir una toma manual, gira con un dedo y mueve o acerca la cámara con dos dedos. Elige **Mi vista** y pulsa **Comparar los 3**. La prueba se limita a esa escena y conserva la posición, el ángulo, la distancia y la luz. Pulsa dos veces el visor para centrar la cámara.
3. **General** usa el recorrido panorámico de Lab 01. **Medir las 4** recorre Ladrillo, Muro, Edificio y Distrito con la ruta seleccionada. También puedes comparar el mismo recorrido en 640 × 400 y 960 × 600.
4. Para inspeccionar las diferencias de contorno y sombreado, usa **Ladrillo**, alterna **Original**, **Lie Cube**, **Lie 2** y **Malla** y mueve el control de luz. El original de 500 000 triángulos se reserva para esta escena.
5. Pulsa **Guardar JSON** o **Copiar JSON** antes de comenzar otra medición. **Resultados** recupera la última serie completa. Detener la prueba o cambiar de aplicación cancela la serie en curso. Los resultados incluyen modelo, adaptador gráfico, sistema y hora local. El laboratorio no transmite estos datos.
6. Para estimar la variación, repite al menos tres veces en condiciones similares. Anota si el teléfono estaba cargando y si observaste saltos o calentamiento. En escritorio se puede girar con el botón izquierdo, acercar con la rueda y desplazar con el derecho.

## Qué se compara

| Método | Geometría | Detalle |
| --- | --- | --- |
| Lie Cube | Caja fija de 12 triángulos por instancia | Busca la primera entrada al campo radial y escribe la profundidad del impacto |
| Lie 2 | Superficie cerrada con siete niveles de detalle | Desplaza los vértices con el mismo campo radial |
| Malla | Malla simplificada por error cuadrático con siete niveles | Utiliza los vértices simplificados sin desplazamiento |
| Original | Topología del escaneo con el orden de cara adaptado a Godot | Color lineal y normales de los vértices del original |

Los tres métodos medidos usan los mismos mapas cúbicos de color y normal, transformaciones, variaciones de tono, luz direccional y sombras. Las piezas se instancian por grupos con MultiMesh. Los huecos de puerta y ventanas son espacios donde no se coloca un ladrillo. Se omiten mortero, techos, interiores y física. El laboratorio está separado del proyecto histórico de Lie 6.5.

| Escena | Piezas | Grupos | Lie Cube en todo momento | Lie 2 y Malla al centrar General a 960 × 600 |
| --- | ---: | ---: | ---: | ---: |
| Ladrillo | 1 | 1 | 12 | 49 152 |
| Muro | 200 | 8 | 2 400 | 96 000 |
| Edificio | 1 000 | 16 | 12 000 | 232 320 |
| Distrito | 10 000 | 160 | 120 000 | 407 424 |

Estos conteos corresponden a la geometría asignada antes del descarte por cámara. Excluyen el suelo y las pasadas de sombras. Lie 2 y Malla eligen por grupo entre 49 152, 12 288, 3 072, 768, 192, 48 y 12 triángulos por pieza, con umbrales de 320, 153, 78, 38, 18 y 8 píxeles e histéresis del 8 %. Los cambios de nivel pueden afectar el contorno.

### Cómo se reconstruye el ladrillo

El shader rasteriza la cara de salida de la caja. Desde ahí calcula la entrada del rayo y busca el primer cruce muestreado con el campo radial. Descarta los rayos sin cruce. Refina el tramo encontrado con dos pasos de secante acotados y usa el impacto para calcular profundidad, iluminación y material. Los rayos ortográficos permiten repetir la búsqueda en la pasada de sombra. El trazado supone transformaciones rígidas.

El tamaño proyectado estimado de cada ladrillo selecciona pasos más finos a partir de 96 píxeles de ancho. Hay un límite de 48 pasos y la búsqueda se interrumpe al detectar un cruce o llegar a la salida. Los mapas de color y normal suman 12 MiB antes de generar mipmaps y el mapa de radios ocupa 3 MiB por maestro. Las instancias reutilizan esos datos.

La técnica depende de un radio exterior por dirección. Pierde cavidades ocultas y puede saltarse relieves estrechos o fallar en ángulos rasantes. La búsqueda por píxel, la escritura de profundidad, las zonas donde se superponen varias cajas y el trazado de sombras pueden costar más que la geometría que se ahorra. Las tasas de cuadros y el consumo de energía deben medirse en cada dispositivo.

## Cómo leer los datos

Cada escena sigue el orden Lie Cube, Lie 2, Malla, Malla, Lie 2, Lie Cube. Cada bloque recorre 12 cuadros de calentamiento y 40 medidos. La serie de cuatro escenas suma 960 muestras medidas y 288 cuadros de calentamiento. Cada técnica recibe 80 muestras por escena. La trayectoria se calcula una vez por escena y se repite en cada bloque. La luz conserva la dirección elegida antes de medir.

- `frame_ms` mide intervalos entre señales de fin de dibujo. Incluye la interfaz, las esperas y la planificación de cuadros. El indicador de FPS es orientativo.
- `viewport_gpu_ms` y `viewport_cpu_ms` son tiempos del visor que pueden llegar con retraso. Una lectura ausente se guarda como `null`. La mediana es p50 y el p95 usa rango más cercano por exceso.
- `camera` conserva giro, inclinación, distancia y las tres coordenadas del punto de enfoque por cuadro. `logical_triangles` registra la geometría asignada. Los campos `visible_primitives`, `shadow_primitives`, `visible_calls` y `shadow_calls` proceden directamente de los contadores del visor. Pueden incluir otras superficies y reflejar cuadros anteriores.
- `memory_before` y `memory_after` registran en bytes la memoria estática de Godot y las asignaciones del dispositivo gráfico. La caché es compartida. `original_loaded` indica si el usuario ya cargó el escaneo de referencia. Estos datos no permiten atribuir memoria a cada método ni medir PSS, temperatura o potencia.

El analizador acepta informes `lie2-lab/1` y `lie2-lab/2`. Verifica el orden de los bloques, las muestras, los presupuestos de geometría y los percentiles. En Lab 02 también verifica la cámara de cada muestra y el presupuesto fijo de Lie Cube.

Desde la raíz del repositorio, verifica un informe del teléfono con Python 3.

```bash
python3 lie2/tools/analyze.py /ruta/informe.json
```

Se puede añadir `--manifest /ruta/bank/capture.json` para comprobar la identidad de los datos.

## Reconstruir desde el escaneo

Se necesita Linux, Python 3.12 y el ejecutable oficial de Godot 4.7.2 en la variable `GODOT`. El proyecto de trabajo se genera en una carpeta aparte. Se conserva la atribución en [CREDITS.md](CREDITS.md) y en el paquete. El compilador verifica el SHA-256 del GLB antes de leerlo. La escala, el pivote, la orientación y el material están en [brick-frame.json](brick-frame.json).

```bash
set -e
python3 -m venv /tmp/lie2-env
source /tmp/lie2-env/bin/activate
python -m pip install -r lie2/requirements.txt
export OPENBLAS_NUM_THREADS=1
work=$(mktemp -d)
curl -fLsS --retry 3 -o "$work/brick.glb" https://huggingface.co/datasets/allenai/objaverse/resolve/main/glbs/000-013/6077f6801089403993f6a6612ff5739a.glb
python lie2/tools/bake.py "$work/brick.glb" "$work/lab"
python lie2/tests/geometry.py "$work/lab/bank" "$work/geometry.json"
python lie2/tests/cube_trace.py "$work/lab/bank" "$work/cube_trace.json"
"$GODOT" --headless --path "$work/lab" --editor --import --quit
"$GODOT" --path "$work/lab" --rendering-driver vulkan --rendering-method mobile
```

Si ya tienes la carpeta `bank` y `ATTRIBUTION.txt` del paquete de pruebas, copia ambos dentro de una copia limpia de `lie2/app`. Abre el proyecto de esa copia. Los binarios generados se mantienen fuera del repositorio.

La preparación proyecta 1 572 864 rayos hacia el centro, distribuidos en seis caras de 512 × 512. Se conserva la intersección exterior y el color y la normal interpolados. No se rellenó ningún rayo en este escaneo. Un solo radio por dirección pierde cavidades ocultas, huecos pasantes y superficies con varias capas. Los colores de origen pueden contener iluminación capturada. El aspecto cercano conserva menos detalle fino que la referencia.

## Repetir las pruebas de Vulkan

Usa una sesión gráfica desechable con Vulkan disponible. El ensayo escribe un informe de prueba en los datos locales de la aplicación. El [flujo de GitHub Actions](../.github/workflows/lie2-lab.yml) emplea Xvfb y Mesa por software. El artefacto contiene capturas reales, resultados geométricos, mediciones y registros.

```bash
export LIE2_EVIDENCE="$work/evidence"
mkdir -p "$LIE2_EVIDENCE"
"$GODOT" --headless --path "$work/lab" --script res://test_routes.gd
"$GODOT" --path "$work/lab" --rendering-driver vulkan --rendering-method mobile --audio-driver Dummy --script res://smoke.gd
for route in trial fixed close; do
    python lie2/tools/analyze.py "$LIE2_EVIDENCE/$route.json" --manifest "$work/lab/bank/capture.json"
done
```

## Exportar el APK de depuración

Usa plantillas oficiales 4.7.2, Java 21, Android SDK con platform-tools y build-tools 36.0.0. El exportador reutiliza la configuración Android del repositorio, que escribe la ruta del SDK en la configuración local de Godot. Conviene usar un perfil de compilación separado. Configura `ANDROID_HOME`, `JAVA_HOME` y `GODOT` antes de ejecutar los comandos. La llave temporal es de pruebas y debe permanecer fuera del proyecto. Guárdala por separado si necesitas actualizar la misma instalación.

```bash
keytool -genkeypair -keystore "$work/lab.keystore" -alias androiddebugkey -storepass android -keypass android -keyalg RSA -keysize 2048 -validity 10000 -dname 'CN=Lie Engine 2 Laboratory,O=Lie,C=MX'
python lie2/tools/android.py --stage "$work/lab" --godot "$GODOT" --sdk "$ANDROID_HOME" --keystore "$work/lab.keystore" --output "$work/out/Lie-Engine-2.1-Lab-02.apk"
```

El exportador alinea el paquete, verifica la firma y comprueba la identidad de la aplicación, arquitectura, permisos, atribución y 33 binarios del banco. La firma se genera localmente y cambia si cambia la llave.

## Lab 02 · Validación de Lie Cube

El [primer prototipo](https://github.com/heliossamuelhernandezreyes/Lie-Engine/actions/runs/52219300787) perdía fragmentos del contorno en vistas rasantes. En la prueba geométrica de ocho cámaras su peor coincidencia de silueta fue 98,66 % y su peor p99 de error de profundidad llegó a unos 14,4 mm. Se redujo el paso de avance, sobre todo en las piezas grandes en pantalla y en las esquinas. Se mantuvo la caja de doce triángulos. La versión final todavía puede omitir un primer cruce estrecho.

La [validación de profundidad y sombra](https://github.com/heliossamuelhernandezreyes/Lie-Engine/actions/runs/52219897397) usó el mismo banco que el APK. La intersección sobre unión (IoU) mide los píxeles comunes divididos entre los ocupados en cualquiera de las dos máscaras. Es una medida de contorno en una vista concreta. El plano verde atraviesa el ladrillo para comprobar qué parte queda delante. En la prueba de sombra se oculta el objeto a la cámara, se mantiene su sombra en el piso y se compara con una imagen del piso vacío.

| Prueba | Resultado frente al original |
| --- | ---: |
| Peor IoU de silueta en cuatro vistas de Vulkan a 960 × 600 | 99,74 % |
| Mayor diferencia absoluta media de color por canal en los píxeles comunes, escala de 0 a 255 | 3,59 |
| IoU de la sección visible ante el plano verde | 99,86 % |
| IoU de una sombra direccional aislada | 99,91 % |
| Peor IoU de silueta en ocho vistas de CPU, pasos finos | 99,73 % |
| Peor IoU de silueta en ocho vistas de CPU, pasos largos | 99,27 % |

En las ocho vistas de CPU, el mayor p95 del error axial de profundidad fue de 0,221 mm con los pasos finos y 0,576 mm con los largos. En el p99 esos máximos subieron a 3,76 mm y 10,83 mm. Se comparan los rayos que sí encontraron ambas superficies. Los errores de contorno y los de profundidad miden aspectos distintos.

### Carga del recorrido cercano

Se verificaron 4 320 poses de cámara en las cuatro escenas, tres rutas, tres resoluciones y tres métodos. En **Distrito** con **Cerca**, tras doce cuadros de calentamiento, el rango de geometría asignada en los cuarenta cuadros medidos fue el siguiente.

| Resolución | Lie Cube | Lie 2 y Malla |
| --- | ---: | ---: |
| 640 × 400 | 120 000 | 4 532 736 a 7 676 544 |
| 960 × 600 | 120 000 | 9 261 696 a 16 150 656 |
| 1280 × 800 | 120 000 | 17 522 688 a 25 819 392 |

La [prueba de integración con Vulkan por software](https://github.com/heliossamuelhernandezreyes/Lie-Engine/actions/runs/52220225587) reprodujo los tres métodos en General, Cerca y Mi vista. Verificó las entradas táctiles, el cambio de método, la cancelación y la exportación de informes. El analizador validó los tres archivos. Las series de integración son más cortas que las del APK.

| Distrito a 640 × 400 en llvmpipe | Muestras por método | Lie Cube p50 | Lie 2 p50 | Malla p50 |
| --- | ---: | ---: | ---: | ---: |
| General | 12 | 268,63 ms | 158,23 ms | 155,54 ms |
| Cerca | 8 | 167,17 ms | 488,23 ms | 501,77 ms |

Son intervalos por cuadro en una ejecución breve en Linux. La posición relativa de los métodos cambió al acercarse. Queda por medir el resultado en Mali, con especial atención al tiempo de GPU, los cuadros lentos y la estabilidad de los bordes en movimiento.

Una [segunda ejecución](https://github.com/heliossamuelhernandezreyes/Lie-Engine/actions/runs/52220671113) mantuvo el mismo orden relativo a 640 × 400. También se renderizaron dos tomas estáticas a 1280 × 800, una a cada lado del muro. Con los niveles de detalle reiniciados al cambiar de método, Lie 2 y Malla asignaron 23 492 352 y 28 955 136 triángulos respectivamente para las tomas exterior e interior. Lie Cube asignó 120 000 en ambas. Los valores estáticos pueden variar frente al recorrido por la histéresis. La diferencia media absoluta de color de Lie Cube frente a Malla en los píxeles comunes fue de 1,08 y 0,51 por canal en escala de 0 a 255. La malla simplificada es un control. El escaneo completo solo se compara en el escenario de una pieza.

### Reproducibilidad

El APK usa los 33 binarios y el manifiesto de Lab 01, verificados byte a byte. En una recompilación del banco en otro procesador, los seis mapas de radio tuvieron hashes distintos. Se reprodujeron los dos conjuntos completos de hashes con el mismo escaneo y la misma biblioteca Embree al elegir AVX2 o AVX-512. Las diferencias afectaron a 26 de 1 572 864 radios. La mayor diferencia normalizada fue 0,00048828125, equivalente como máximo a 0,057 mm para las dimensiones del ladrillo. Los otros 27 binarios coincidieron. Usar el manifiesto incluido en el APK que originó cada informe permite conservar la comprobación estricta del analizador.

- Código de la aplicación exportada en [fe9c5d9](https://github.com/heliossamuelhernandezreyes/Lie-Engine/tree/fe9c5d9f3372d2d62f0125a765434d35b12cb670/lie2). Las pruebas de captura están excluidas del paquete.
- SHA-256 del manifiesto del APK `08d11b28fd3c4588dfe40247a0804d868ac7b458a8eae7374d319480130c7632`
- SHA-256 de `Lie-Engine-2.1-Lab-02.apk` de depuración `4d6d229d4de7711ebbc5dbb0f914d842d0ef14e988a21b826f45d3b5fd058e00`

## Lab 01 · Primera evaluación del escaneo

En la [prueba de integración](https://github.com/heliossamuelhernandezreyes/Lie-Engine/actions/runs/52156858575) se compararon cuatro tomas del ladrillo aislado a 960 × 600 bajo distintas direcciones de luz. Se midió intersección sobre unión (IoU) entre máscaras de píxeles opacos. Para el error de color solo se contaron los píxeles comunes. El suelo ocupa buena parte de la imagen en las demás escenas, por eso esas máscaras no sirven para medir la fidelidad del ladrillo.

| Medida frente al original | Lie 2 | Malla |
| --- | ---: | ---: |
| Peor IoU en las cuatro tomas de Vulkan | 99,64 % | 99,83 % |
| Mayor error absoluto medio por canal, escala de 0 a 255 | 3,87 | 3,66 |
| Peor IoU en ocho vistas de CPU, máximo detalle | 99,61 % | 99,78 % |
| Mayor p95 de diferencia de profundidad en esas vistas | 0,645 mm | 0,322 mm |

Los ensayos de CPU incluyen 112 comparaciones, ocho cámaras por siete niveles por dos técnicas. Forzar la representación de 12 triángulos en primer plano reduce la peor IoU a 73,86 % en Lie 2 y 71,34 % en Malla. La selección automática reserva esa aproximación para objetos pequeños.

Los archivos de color y normal comunes ocupan 12 MiB antes de generar los mipmaps. La geometría de los siete niveles ronda 1,13 MiB por método. Lie 2 necesita otros 3 MiB de radios por maestro. Las instancias reutilizan esos datos. En este caso la malla preservó mejor el contorno en las cuatro tomas y requiere menos datos específicos. Para elegir Lie 2 como método de uso general haría falta demostrar una ventaja medible y repetible en el equipo de destino, o al reutilizar la misma geometría base con muchos maestros diferentes.

### Incidencias documentadas

La primera preparación del flujo chocó con una carpeta histórica de evidencias. La segunda encontró una carpeta de aplicación que todavía no estaba en Git. La primera inspección visual mostró luz excesiva y esquinas abiertas. Se reajustaron la luz y el cierre de las hiladas. En [una ejecución posterior](https://github.com/heliossamuelhernandezreyes/Lie-Engine/actions/runs/52156493359) el monitor virtual devolvió una frecuencia NaN, que rompía la comparación por igualdad del informe al cancelar. La frecuencia ausente ahora se serializa como nula. La siguiente prueba conservó el informe al cancelar.

## Lab 01 · Serie completa del 27 de diciembre de 2026

La [serie completa a 960 × 600](https://github.com/heliossamuelhernandezreyes/Lie-Engine/actions/runs/52157074626) terminó con 640 muestras válidas, sin marcas de CPU o GPU ausentes. El analizador independiente verificó los 16 bloques contra sus datos crudos. Esta corrida usó llvmpipe bajo Linux. Los tiempos reflejan rasterización por software en un único ejecutor compartido. Las diferencias de mediana fueron menores al 2 % y cambiaron de signo con la escena. La prueba en la GPU física del teléfono sigue pendiente.

| Escena | Lie 2 p50 / p95 en ms | Malla p50 / p95 en ms |
| --- | ---: | ---: |
| Ladrillo | 59,83 / 66,56 | 60,82 / 69,75 |
| Muro | 96,36 / 104,00 | 97,53 / 105,61 |
| Edificio | 183,79 / 242,32 | 182,16 / 237,75 |
| Distrito | 217,05 / 256,40 | 213,49 / 254,19 |

El mayor valor de memoria gráfica observado al cierre de un bloque fue 108,3 MiB. En el ensayo de integración la referencia original ya estaba cargada para generar las imágenes comparativas. El manifiesto del banco usado en esta serie fue idéntico al incluido en el APK de pruebas.

- Revisión de código probada `a8c8aa5db98e3af2479182f961398460e97a7b26`
- SHA-256 del manifiesto `08d11b28fd3c4588dfe40247a0804d868ac7b458a8eae7374d319480130c7632`
- SHA-256 del APK de depuración de esta entrega `070d57c123433d2a7c197445005f07c6ac42a625ffcf297975387076a6608760`
