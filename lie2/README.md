# Lie Engine 2.2 · Lab 03 · Lie Cube

El experimento compara el ladrillo de Lab 02 con dos modos de material fotográfico. En los tres se dibujan **12 triángulos por pieza**. El sólido es el escaneo Stratford de 500 000 triángulos reconstruido dentro de una caja. [Lab 02](https://github.com/heliossamuelhernandezreyes/Lie-Engine/tree/e7787c5b527db2d14dc77a4bad723ab44b6b6b29/lie2) conserva el ensayo anterior con Lie 2 y Malla.

La aplicación de prueba para Android ARM64 usa el paquete `org.lieengine.radial.lab03`, versión `2.2.0-lab.3`. Se puede instalar junto a las dos anteriores. Funciona sin conexión con Godot 4.7.2 Mobile y Vulkan. La firma es de depuración.

## Probar en Android

1. Selecciona **Ladrillo** y **Macro**. Alterna **Lab 02**, **Foto 1K**, **Auto** y **Original**. Cambia la luz para reconocer las pequeñas irregularidades y los puntos en los que cambia el brillo. El escaneo de referencia conserva el color de sus vértices. La nueva arcilla procede de otra fotografía.
2. Usa **Cerca** con **Distrito** a **1280 × 800**. Para repetir la prueba del POCO X7 Pro, ajusta la luz a **95°** y pulsa **Medir las 4**. Verás los FPS medios y los tiempos por cuadro. Envíate el JSON antes de ejecutar otra prueba.
3. **Comparar cubos** mide los tres primeros botones de material en la escena actual. **Medir las 4** incluye Ladrillo, Muro, Edificio y Distrito. Las rutas General y Cerca se repiten de forma idéntica. **Macro** mueve la cámara delante de un solo ladrillo, a unos 3.6 a 5.2 cm del plano frontal de la caja. Estas distancias usan la escala elegida para el experimento.
4. Arrastra con un dedo para girar. Usa dos para mover y acercar. Un doble toque centra la escena. Para medir el encuadre exacto que elegiste, selecciona **Mi vista** y **Comparar cubos**. En escritorio también puedes usar el botón izquierdo para girar, el derecho para mover y la rueda para acercar.
5. **Resultados** recupera la última serie completa. **Guardar JSON** y **Copiar JSON** permiten compartirla manualmente. El informe incluye modelo del equipo, adaptador gráfico, sistema y hora local. Detener la prueba o cambiar de aplicación cancela la serie en curso.
6. Repite los recorridos varias veces con el mismo brillo y en condiciones parecidas. Revisa la vista de canto, el interior del edificio y el suelo bajo las sombras. Anota si hay saltos de detalle o calentamiento.

## Qué se compara

| Modo de cubo | Mapas por cara | Reconstrucción |
| --- | --- | --- |
| Lab 02 | 512 × 512 | Color y normal del escaneo, rugosidad 0.6 y pasos del ensayo anterior |
| Foto 1K | 1024 × 1024 | Arcilla fotográfica, normales, rugosidad y microrrelieve. Usa el radio de máxima resolución a cualquier distancia |
| Auto | Compartidos con Foto 1K | En primer plano usa el mismo detalle. Al alejarse filtra la profundidad y aumenta la separación entre muestras |

Los tres modos comparten las transformaciones, las rotaciones de pieza, el brillo base por instancia, la luz y las sombras. **Lie 2**, **Malla** y **Original** siguen disponibles para inspección manual. Original requiere la escena de un solo ladrillo. El conjunto de edificios mantiene puertas y ventanas abiertas y carece de mortero, techos, interiores y física.

### De dónde sale la imagen

[Red Brick](https://polyhaven.com/a/red_brick), de Rob Tuytel, es un material de pared CC0 de 1.4 × 1.4 m según los metadatos de Poly Haven. [El registro de la fuente](red-brick-8k.json) fija los cuatro JPG de 8192 × 8192, sus URL, tamaños y SHA-256. Conserva esos originales fuera del repositorio. Se proyectan diez regiones de arcilla sin juntas. Los extremos, lados y caras anchas reciben recortes diferentes. La proyección en coordenadas de objeto mezcla las caras en las esquinas. Las caras anchas mezclan tres franjas solapadas. El detalle real está limitado por el área de fotografía de cada recorte. Un mapa de 1024 por cara no equivale a fotografiar cada cara de forma independiente a esa resolución.

Se conserva parte del color de Stratford. La normal GL perturba las normales geométricas y la rugosidad ocupa el alfa del color lineal. El relieve se limita a ±0.15 mm a lo largo del radio. Es una decisión artística, sin medición física del desplazamiento. Las diferencias de cocción y desgaste se obtienen con dos parámetros por instancia y una máscara de pátina en el alfa de la normal. Cambian el color de las marcas, mientras que la geometría escaneada se reutiliza.

La primera prueba de Macro daba un aspecto borroso a la arcilla. En la versión final el grano se extrae de las frecuencias altas de luminancia y pendiente de una de las diez regiones y se mezcla en los tres ejes del objeto. Se usa un mosaico de 512 × 384 con repetición cada 4 × 3 cm. La intensidad sube de forma gradual de 460 a 1200 píxeles de ancho estimado de la pieza. A esa distancia la capa solo modula luz y color. Las marcas pueden repetirse en vistas muy próximas.

El banco fotográfico utiliza 60.75 MiB de muestras sin comprimir. Con todos sus niveles de detalle son unos 81 MiB de datos de textura, además del banco anterior y los recursos del motor. Ambos modos nuevos comparten los mismos tres mapas cúbicos y la textura de grano. Auto reduce la frecuencia de muestreo del relieve lejano, pero mantiene los datos residentes. Hay que medir el efecto en cada GPU.


## Control de profundidad de Lab 03

El primer ensayo de desplazamiento de ±0.25 mm falló el criterio de profundidad de 0.35 mm en la vista a 300° de giro y −47° de inclinación. El p95 llegó a 0.399 mm. Después de ensayar intensidades intermedias se fijó el límite en ±0.15 mm. En ocho vistas por CPU de 224 × 224 con paso fino, el peor p95 observado fue de 0.306 mm y el menor solapamiento de siluetas (IoU) fue de 99.619 %. Todavía hay errores locales, con un p99 de hasta 3.58 mm. El cálculo usa los píxeles comunes y compara contra la malla original. Estos valores describen la forma con el paso fino. La nitidez, el color, el nivel adaptativo lejano y el rendimiento en el teléfono requieren evaluaciones separadas.

## Geometría por escena


| Escena | Piezas | Grupos | Lie Cube en todo momento | Lie 2 y Malla al centrar General a 960 × 600 |
| --- | ---: | ---: | ---: | ---: |
| Ladrillo | 1 | 1 | 12 | 49 152 |
| Muro | 200 | 8 | 2 400 | 96 000 |
| Edificio | 1 000 | 16 | 12 000 | 232 320 |
| Distrito | 10 000 | 160 | 120 000 | 407 424 |

Estos conteos corresponden a la geometría asignada antes del descarte por cámara. Excluyen el suelo y las pasadas de sombras. Lie 2 y Malla eligen por grupo entre 49 152, 12 288, 3 072, 768, 192, 48 y 12 triángulos por pieza, con umbrales de 320, 153, 78, 38, 18 y 8 píxeles e histéresis del 8 %. Los cambios de nivel pueden afectar el contorno.

### Cómo se reconstruye el ladrillo

El shader rasteriza la cara de salida de la caja. Desde ahí calcula la entrada del rayo y busca el primer cruce muestreado con el campo radial. Descarta los rayos sin cruce. Refina el tramo encontrado con dos pasos de secante acotados y usa el impacto para calcular profundidad, iluminación y material. Los rayos ortográficos permiten repetir la búsqueda en la pasada de sombra. El trazado supone transformaciones rígidas.

En el modo Lab 02 el tamaño proyectado estimado de cada ladrillo selecciona pasos más finos a partir de 96 píxeles de ancho. Hay un límite de 48 pasos y la búsqueda se interrumpe al detectar un cruce o llegar a la salida. Los mapas de color y normal suman 12 MiB antes de generar mipmaps y el mapa de radios ocupa 3 MiB por maestro. Las instancias reutilizan esos datos.

Auto interpola entre los niveles 0 y 3 del mapa de radios por debajo de 256 píxeles estimados. Aumenta el paso gradualmente entre 220 y 28 píxeles. Foto 1K y Auto usan mipmaps de color y normal.

La técnica depende de un radio exterior por dirección. Pierde cavidades ocultas y puede saltarse relieves estrechos o fallar en ángulos rasantes. La búsqueda por píxel, la escritura de profundidad, las zonas donde se superponen varias cajas y el trazado de sombras pueden costar más que la geometría que se ahorra. Las tasas de cuadros y el consumo de energía deben medirse en cada dispositivo.

## Cómo leer los datos

Cada escena sigue el orden Lab 02, Foto 1K, Auto, Auto, Foto 1K, Lab 02. Cada bloque recorre 12 cuadros de calentamiento y 40 medidos. La serie de cuatro escenas suma 960 muestras medidas y 288 cuadros de calentamiento. Cada técnica recibe 80 muestras por escena. La trayectoria se calcula una vez por escena y se repite en cada bloque. La luz conserva la dirección elegida antes de medir.

- `frame_ms` mide intervalos entre señales de fin de dibujo. Incluye la interfaz, las esperas y la planificación de cuadros. El resumen calcula los FPS como 1000 veces el número de cuadros dividido por la suma de sus intervalos en milisegundos.
- `viewport_gpu_ms` y `viewport_cpu_ms` son tiempos del visor que pueden llegar con retraso. Una lectura ausente se guarda como `null`. La mediana es p50 y el p95 usa rango más cercano por exceso.
- `camera` conserva giro, inclinación, distancia y las tres coordenadas del punto de enfoque por cuadro. `logical_triangles` registra la geometría asignada. Los campos `visible_primitives`, `shadow_primitives`, `visible_calls` y `shadow_calls` proceden directamente de los contadores del visor. Pueden incluir otras superficies y reflejar cuadros anteriores.
- `memory_before` y `memory_after` registran en bytes la memoria estática de Godot y las asignaciones del dispositivo gráfico. La caché es compartida. `original_loaded` indica si el usuario ya cargó el escaneo de referencia. Estos datos no permiten atribuir memoria a cada método ni medir PSS, temperatura o potencia.

El analizador acepta informes `lie2-lab/1`, `lie2-lab/2` y `lie2-lab/3`. Verifica el orden de los bloques, las muestras, los presupuestos de geometría y los percentiles. A partir de Lab 02 también verifica la cámara de cada muestra y el presupuesto fijo de Lie Cube.

Desde la raíz del repositorio, verifica un informe del teléfono con Python 3.

```bash
python3 lie2/tools/analyze.py /ruta/informe.json
```

Se puede añadir `--manifest /ruta/bank/capture.json --photos /ruta/photo/photo.json` para comprobar la identidad de los datos.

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
python lie2/tools/material.py "$work/red_brick"
python lie2/tools/photo.py "$work/brick.glb" "$work/red_brick" "$work/lab"
python lie2/tests/photo_bank.py "$work/lab"
python lie2/tests/geometry.py "$work/lab/bank" "$work/geometry.json"
python lie2/tests/cube_trace.py "$work/lab/bank" "$work/cube_trace.json"
python lie2/tests/cube_trace.py "$work/lab/bank" "$work/photo_trace.json" "$work/lab/photo"
"$GODOT" --headless --path "$work/lab" --editor --import --quit
"$GODOT" --path "$work/lab" --rendering-driver vulkan --rendering-method mobile
```

Si ya tienes las carpetas `bank` y `photo` y el archivo `ATTRIBUTION.txt` del paquete de pruebas, copia los tres dentro de una copia limpia de `lie2/app`. Abre el proyecto de esa copia. Los binarios generados se mantienen fuera del repositorio.

Lab 02 proyecta 1 572 864 rayos hacia el centro, distribuidos en seis caras de 512 × 512. Se conserva la intersección exterior y el color y la normal interpolados. No se rellenó ningún rayo en este escaneo. Un solo radio por dirección pierde cavidades ocultas, huecos pasantes y superficies con varias capas. Los colores de origen pueden contener iluminación capturada. El aspecto cercano conserva menos detalle fino que la referencia.

## Repetir las pruebas de Vulkan

Usa una sesión gráfica desechable con Vulkan disponible. El ensayo escribe un informe de prueba en los datos locales de la aplicación. El [flujo de GitHub Actions](../.github/workflows/lie2-lab.yml) emplea Xvfb y Mesa por software. El artefacto contiene capturas reales, resultados geométricos, mediciones y registros.

```bash
export LIE2_EVIDENCE="$work/evidence"
mkdir -p "$LIE2_EVIDENCE"
"$GODOT" --headless --path "$work/lab" --script res://test_routes.gd
"$GODOT" --path "$work/lab" --rendering-driver vulkan --rendering-method mobile --audio-driver Dummy --script res://smoke.gd
for route in trial fixed close macro; do
    python lie2/tools/analyze.py "$LIE2_EVIDENCE/$route.json" --manifest "$work/lab/bank/capture.json" --photos "$work/lab/photo/photo.json"
done
```

## Exportar el APK de depuración

Usa plantillas oficiales 4.7.2, Java 21, Android SDK con platform-tools y build-tools 36.0.0. El exportador reutiliza la configuración Android del repositorio, que escribe la ruta del SDK en la configuración local de Godot. Conviene usar un perfil de compilación separado. Configura `ANDROID_HOME`, `JAVA_HOME` y `GODOT` antes de ejecutar los comandos. La llave temporal es de pruebas y debe permanecer fuera del proyecto. Guárdala por separado si necesitas actualizar la misma instalación.

```bash
keytool -genkeypair -keystore "$work/lab.keystore" -alias androiddebugkey -storepass android -keypass android -keyalg RSA -keysize 2048 -validity 10000 -dname 'CN=Lie Engine 2 Laboratory,O=Lie,C=MX'
python lie2/tools/android.py --stage "$work/lab" --godot "$GODOT" --sdk "$ANDROID_HOME" --keystore "$work/lab.keystore" --output "$work/out/Lie-Engine-2.2-Lab-03.apk"
```

El exportador alinea el paquete, verifica la firma y comprueba la identidad de la aplicación, arquitectura, permisos, atribución y 52 binarios de los dos bancos. La firma se genera localmente y cambia si cambia la llave.

## Lab 03 · Resultados de integración

[Prueba de Godot 4.7.2 Mobile con Vulkan en Linux](https://github.com/heliossamuelhernandezreyes/Lie-Engine/actions/runs/52244983728). La ejecución usó llvmpipe por software. Se compararon las siluetas de cuatro ángulos con iluminación variable a 960 × 600 frente a la malla original, además de una sombra aislada y del corte de la pieza con un plano.

| Medición | Resultado |
| --- | ---: |
| Menor intersección sobre unión de siluetas en Foto 1K | 99.745 % |
| Menor intersección sobre unión de siluetas en Auto | 99.745 % |
| Corte con el plano de prueba en Foto 1K | 99.681 % |
| Sombra direccional en Auto | 99.899 % |

Estos porcentajes solo expresan coincidencia de máscaras. La textura cambia deliberadamente. Con el encuadre de Macro y la luz a −54°, Auto y Foto 1K dieron el mismo RGB píxel por píxel. En los dos encuadres de Distrito la diferencia media absoluta entre ambos fue de 0.092 y 0.024 por canal en una escala de 0 a 255. La forma base y algunas manchas se repiten en el muro, y en los ángulos rasantes pueden verse pequeñas líneas o irregularidades. Las sombras conservan las limitaciones de la representación radial. El ensayo incluyó 7 800 combinaciones de cámara, modo, escena y resolución en las pruebas de rutas. Los recorridos renderizados son más cortos y prueban la integración de las cuatro opciones de cámara, los gestos, las métricas y la exportación de resultados. Los dos encuadres cercanos de Distrito a 1280 × 800 conservaron 120 000 triángulos lógicos en los tres modos de cubo. Los 52 archivos de datos se reprodujeron con las mismas huellas del APK.

Las cifras de una GPU física con Lab 02 sirven como antecedente. La versión 2.2 requiere su propia medición en Android, en particular al utilizar las texturas adicionales. Para comparar el relieve y el filtro a distancia conviene comenzar por los tres primeros modos en el mismo recorrido.

- Revisión del código probado `6e3de3bb3aa2b301c92ed7227e425be3180acd57`
- SHA-256 del manifiesto de fotografía en el APK `5cd0348ce597f6e877f602a3624b58f6a6c5b6eac41ba62d573aedb351250fbf`
- SHA-256 del instalador de Lab 03 `464e5b8aa4ab8cb8764476b9105daab85b55a43b3ce9878bb4549b9f0c655e3a`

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

Son intervalos por cuadro en una ejecución breve en Linux. La posición relativa de los métodos cambió al acercarse. En ese momento faltaba medir el resultado en Mali, con especial atención al tiempo de GPU, los cuadros lentos y la estabilidad de los bordes en movimiento.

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
- SHA-256 del APK de depuración de Lab 02 `070d57c123433d2a7c197445005f07c6ac42a625ffcf297975387076a6608760`
