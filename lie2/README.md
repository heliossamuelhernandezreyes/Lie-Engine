# Lie Engine 2.7 · Lab 08

**¿Qué trabajo se puede omitir sin cambiar la imagen?** En Distrito, un muro fuera del encuadre aún puede proyectar una sombra sobre el suelo o sobre otra pared. Lab 08 compara la selección por píxeles de Lab 07 con un recorte que también considera la dirección de la luz. Conserva los bancos de captura, el material de las caras, el relieve y los umbrales de LOD.

El APK de depuración usa Godot 4.7.2, Mobile y Vulkan para Android ARM64. Su identificador es `org.lieengine.radial.lab08`, versión `2.7.0-lab.8` (20708). Admite instalación en paralelo con Lab 07. La aplicación abre con el ajuste de Lab 07. Se prueba el nuevo recorte desde **Prueba + ZIP** o **Más pruebas > Meta 60 FPS**.

## Recoger una medición en el teléfono

1. Toca **Prueba + ZIP**. La aplicación elige Distrito, 10 000 ladrillos, luz a 59° y tres tamaños de render.
2. Mantén la aplicación abierta hasta ver **6 de 6 recorridos completos**. Las sombras desaparecen en dos pasadas de control de cada recorrido. Puedes cancelar con **Detener**. Perder el foco o cambiar el tamaño de la ventana también cancela la prueba. El último archivo completo se conserva.
3. Adjunta el archivo `LIE-08-Auto-…zip` desde **Descargas** o usa **Compartir ZIP**. Si Android no acepta la copia directa, toca **Guardar en…**. **Último ZIP** recupera el archivo interno. No hace falta copiar texto, extraer el ZIP ni abrir un JSON.

El archivo contiene un resumen de lectura directa, seis informes y un índice con tamaños y sumas SHA-256. Incluye modelo del equipo, sistema, GPU, hora local y mediciones. La app comprueba el contenido antes de ofrecerlo, no solicita permisos de almacenamiento y no lo envía automáticamente.

| Paso | Cámara | Resolución fija |
| ---: | --- | ---: |
| 1 | General | 1280 × 800 |
| 2 | Cerca | 1280 × 800 |
| 3 | Cerca | 960 × 600 |
| 4 | General | 960 × 600 |
| 5 | General | 640 × 400 |
| 6 | Cerca | 640 × 400 |

Cada ruta tiene seis bloques. El orden es **LOD píxel, sectores, sin sombra, sin sombra, sectores, LOD píxel**. Cada bloque incluye 12 cuadros de preparación y 40 de medición. Son 432 de preparación y 1440 medidos en total. Los bloques comparten cámara, iluminación, niveles de detalle y caché. El par sin sombras cuantifica el costo residual del cuadro y cambia intencionadamente la imagen. Para valorar el recorte compara directamente los dos primeros métodos en cada sentido del orden.

- `shadow_budget` mide los triángulos de sombra que asignaría el LOD anterior. `candidate_triangles` y `active_walls` indican lo que queda después de elegir sectores y antes del descarte de Godot.
- `shadow_primitives` y `shadow_calls` son contadores del visor después del descarte. El suelo también interviene. No confundas el presupuesto inicial con el trabajo que se ahorra en la GPU.
- `selector_us` mide el tiempo del código de selección. El tiempo de CPU del visor tiene otro alcance. Para decidir conviene revisar el tiempo total de cuadro, su p95, el número de cuadros de más de 25 ms y la mediana de GPU. Si los contadores se reducen pero aumenta el tiempo total, no conviene activar la técnica en esa situación.
- El ZIP automático está separado de la última medición manual. **Probar LOD** y **Test 15 min** conservan las comparaciones de Lab 07 y pausan el modo dinámico mientras miden.

## Qué conserva la selección

[Godot agrupa las instancias de un MultiMesh](https://docs.godotengine.org/en/stable/classes/class_multimesh.html). Una pared cercana puede enviar todos los ladrillos al mapa de sombras aunque solo una franja pueda influir en pantalla. Lab 08 mantiene el mismo prisma visible. Para la luz, el nivel fino se divide en dos columnas de cinco ladrillos y cuatro bandas de siete hiladas. Se conservan puertas y ventanas. Los niveles de fila y fachada solo permiten retirar paredes completas.

Para determinar si una parte de un muro puede proyectar sombra sobre una superficie visible, el laboratorio toma el volumen de cámara y lo extiende en dirección contraria a la luz hasta la altura de la parte evaluada. Para un punto `p`, el rayo es `p + t * caída`, con componente vertical de caída igual a -1 y `0 ≤ t ≤ p.y`. La cota usa el suelo horizontal a altura cero. Se eliminan los límites de `t` con los seis planos de cámara y se añade un margen de 35 cm. El filtro admite casos de más por precaución. No considera superficies bajo ese suelo, otras luces ni reflejos.

Los sectores supervivientes se incluyen en el rectángulo común más pequeño, con un solo MultiMesh por pared. Las máscaras comparten 6616 transformaciones adicionales, unos 310 KiB de datos de transformación de 12 flotantes sin contar recursos, referencias y copias del controlador. Los tres diseños del distrito guardan también las 744 posiciones originales de nivel fino. La caché se crea al primer uso y permanece disponible para todas las variantes. En vistas centrales a 10 m o más del objetivo, con el foco a un metro o menos del origen, el motor conserva el LOD de referencia y omite la búsqueda por sectores. El distrito completo no mostró reducción de triángulos.

## Resultados y límites de Lab 08

Se probaron 108 encuadres con el renderizador Mobile en [Vulkan por software en Linux](https://github.com/heliossamuelhernandezreyes/Lie-Engine/actions/runs/52653360496). Son 60 tomas de cerca con luz a 59°, 24 generales y otras 24 de cerca con luz a -120°, 0° o 165°. Se compararon todos los bytes del color del visor a la misma resolución después de estabilizar cada modo. En las 108 tomas el recorte por sectores conservó la imagen. Al descartar cualquier muro fuera del volumen de cámara cambiaron 69 imágenes. En el primer caso cambiaron 1325 de 1 024 000 píxeles. La prueba exige igualdad exacta, aunque la diferencia pueda ser pequeña a simple vista.

| Cámara a 59° | Muestras | Triángulos de sombra con LOD | Con sectores | Reducción media |
| --- | ---: | ---: | ---: | ---: |
| Cerca, 1280 × 800 | 40 | 77 531.6 | 36 048.5 | 53.5 % |
| Cerca, 960 × 600 | 10 | 73 941.2 | 36 317.6 | 50.9 % |
| Cerca, 640 × 400 | 10 | 68 274.8 | 35 321.6 | 48.3 % |
| General, tres resoluciones | 24 | Igual | Igual | 0 % |

La comparación de 1280 usa el recorrido completo. Las de 960 y 640 usan una de cada cuatro posiciones. No se puede atribuir toda diferencia entre filas a la resolución. En las 40 vistas cercanas a 1280, las llamadas del pase de sombras bajaron de 27.025 a 16.825 por cuadro. La geometría visible no cambió. Falta medir el efecto en FPS, CPU y GPU físicos. No se ha probado el APK de Lab 08 en un teléfono real.

- [Datos por posición](evidence/lab08/visibility.json), [registro de verificación](evidence/lab08/verification.json), [identidad del paquete](evidence/lab08/android-build.json).
- Una [prueba geométrica independiente](evidence/lab08/receiver_test.gd) usó los recursos compilados del APK. Comprueba los rayos desde los ocho vértices de cada caja fina descartada usando los seis planos originales y el límite del suelo. En 32 vistas, ninguno de los [1 867 176 rayos](evidence/lab08/receivers.json) alcanzó el volumen visible. Muestrear vértices no demuestra cobertura exacta para todas las superficies ni para todos los filtros de sombra.
- La [primera prueba](https://github.com/heliossamuelhernandezreyes/Lie-Engine/actions/runs/52651335378) comparó el control de cámara solo en 54 de 108 vistas. Hubo cambios en 42. En la [segunda ejecución](https://github.com/heliossamuelhernandezreyes/Lie-Engine/actions/runs/52652529366) falló el analizador del ZIP. Esperaba 8184 transformaciones a partir de un controlador sin pantalla que devolvía datos distintos al leer instancias. Vulkan usó 6616. Ahora se conservan las posiciones originales en CPU durante la construcción. La prueba sin pantalla y la gráfica usan el mismo conjunto de transformaciones.

### Modo interactivo opcional

**Más pruebas > Meta 60 FPS** adapta la resolución al tamaño del visor, con pasos de 640, 960 y 1280 de ancho. Si el visor es menor se mantiene el ajuste de pantalla. En Distrito con LOD por píxeles activa también los sectores. Elegir **Pantalla** o una resolución fija desactiva el modo. La meta de 60 es un objetivo, no una predicción de la velocidad del equipo.

La política observa intervalos de 24 cuadros. Pide dos ventanas con retrasos repetidos y presión de GPU, o sin un temporizador fiable, antes de bajar un escalón. Exige cinco ventanas estables y holgura de GPU estimada al nuevo tamaño para subir. Espera 72 cuadros después de cada cambio. Las pausas y los cuadros por encima de 200 ms reinician el contador. Los ensayos mantienen fijo el render y restauran la vista previa al salir. Se probaron las reglas con intervalos sintéticos y cambios de estado, aún sin resultados de estabilidad en Android.

### Qué queda por investigar

El código de [paredes](app/wall_trace.gdshaderinc) atraviesa celdas y el [material](app/trace.gdshaderinc) puede descartar fragmentos o escribir su profundidad final. Así, el costo de la superficie visible sigue siendo una hipótesis independiente del de sus sombras. Si la pasada sin sombras sigue lejos de 16.67 ms por cuadro, conviene medir ese recorrido antes de subdividir más los muros. Si la CPU domina el p95, conviene probar una selección menos frecuente y volver a comparar imágenes al mover la cámara.

El siguiente ensayo de [oclusión](https://docs.godotengine.org/en/stable/tutorials/3d/occlusion_culling.html) debe mantener puertas, ventanas y juntas abiertas. Una pared sólida usada como oclusor podría borrar objetos visibles por esos huecos. El experimento actual no implementa oclusión completa por píxel ni demuestra un ahorro de batería.


## Mediciones opcionales

**Test 15 min** repite el recorrido de LOD píxel cada 20 segundos y resume los resultados por minuto. Se ejecuta por separado. Para esta y otras pruebas individuales, toca **Guardar ZIP** al terminar o abre **Resultados** y toca **Guardar ZIP**. El archivo se llama `LIE-08-Manual-…zip`. El menú **Más pruebas** conserva las combinaciones y la comparación de las cuatro escenas. **Pantalla** ajusta la resolución al visor. Un dedo gira la cámara, dos dedos acercan y desplazan, y un doble toque restablece el encuadre. **Mi vista** fija la cámara.

**Probar LOD** ejecuta Auto → P + S → LOD píxel → LOD píxel → P + S → Auto. Cada tramo utiliza la misma cámara con 12 cuadros de preparación y 40 medidos. P + S combina paredes con sombra simple por pieza y permite aislar el aporte de Lab 06. El porcentaje de la pantalla compara la mediana de GPU con Auto. Para comparar con P + S, mira directamente los milisegundos de ambas filas, el p95 del cuadro y los cuadros de más de 25 ms. Repite en condiciones similares de brillo, carga y temperatura inicial.

El ensayo continuo usa tiempo de reloj, con histogramas de 0.1 ms y memoria de tamaño fijo. Cuenta intervalos entre cuadros completos y guarda el tiempo del visor por separado cuando existe. Los valores RD corresponden a la memoria que informa el dispositivo de renderizado. La app no lee temperatura, consumo de batería ni memoria total del proceso. Una caída de FPS por sí sola no identifica la causa.

## Archivo de pruebas de Lab 07

El [registro de compilación](evidence/lab07/android-build.json) identifica el APK de prueba y el adaptador de Android. Se comprobaron firma v2 y v3, alineación de 16 KiB, arquitectura, permisos, atribución, 52 archivos de los bancos y mapa de límites. Se extrajeron los recursos compilados del instalador para repetir la serie completa sin pantalla, cancelar, reabrir y analizar los ZIP. El [registro de pruebas](evidence/lab07/verification.json) conserva los resultados, límites y fallos de puesta en marcha.

La [prueba de transferencia](https://github.com/heliossamuelhernandezreyes/Lie-Engine/actions/runs/52645103803) instaló en Android 15 emulado una app de prueba x86_64 con el mismo adaptador de Descargas. Se comprobó el rechazo de un archivo inexistente, la aparición del selector de destino para compartir, la descarga del ZIP desde la carpeta pública y la lectura correcta del resumen. No se seleccionó un destinatario. El emulador registró errores de shaders de OpenGL ES en esa app auxiliar. Esta comprobación cubre la transferencia de archivos.

La [prueba gráfica](https://github.com/heliossamuelhernandezreyes/Lie-Engine/actions/runs/52645103795) usó Godot Mobile con Vulkan por software en Linux. Se validaron la serie automática abreviada, una individual y dos intervalos breves del modo de resistencia. Las imágenes de la ventana de compartir solo comprueban el diseño. Esa ejecución solo cubrió Linux y no midió la GPU de un teléfono.

## Qué adapta el motor

- **Pantalla** lee el tamaño de pantalla y ventana que reporta el sistema y calcula el área que queda para la imagen 16:10, descontando los controles. El ancho automático se redondea hacia abajo en múltiplos de 16 y se limita a 320–1280. Se puede elegir 640, 960 o 1280 manualmente.
- **Detalle visible** usa el menor de los dos altos, el interno y el de la imagen mostrada. El ancho estimado en píxeles de cada ladrillo depende de su tamaño físico, la profundidad de su centro y la proyección de la cámara. Es una estimación de escala. No predice agudeza visual ni cuenta los píxeles ocultos. La vista individual del ladrillo mantiene el control Auto.
- **Relieve** conserva el material, las normales y el grano. Después del primer cruce confirmado se pueden omitir refinamientos si el ladrillo ocupa hasta 36 px y el intervalo de profundidad restante equivale como máximo a 0.32 px y 4 mm. El valor en píxeles expresa la longitud axial a esa escala. No garantiza un error de imagen.
- **Sombras** elige una representación por pared a partir de la profundidad más cercana estimada. Por encima de 24 px usa una caja por pieza, entre 8 y 24 px combina tramos de la misma fila y por debajo de 8 px agrupa rectángulos. Una banda de ±12 % evita alternar de nivel al mover poco la cámara. La representación lejana aproxima el desfase entre filas y las juntas. Respeta las celdas vacías de puertas y ventanas. La dirección del sol puede hacer visibles las diferencias.
- **Memoria** mantiene los tres niveles preparados y comparte las transformaciones de sombra si coinciden las dimensiones, el desplazamiento y todos los huecos. Cuatro plantillas cubren el muro, las fachadas con puerta, las de ventana y las cerradas. Los tonos y giros siguen perteneciendo a cada pared. Se cambian referencias durante el recorrido sin reconstruir las cajas. En Distrito se reutilizan nueve MultiMesh con 860 transformaciones únicas entre los tres niveles. Crear una copia para cada fachada requeriría 11 540 transformaciones. Con 12 componentes de 32 bits por transformación, el contenido compartido suma 41 280 bytes. Quedan fuera los nodos, los metadatos, las tablas de estilo, los bancos y la memoria adicional del controlador.

## Resultados y límites del renderizador de Lab 06

La siguiente tabla resume el [presupuesto geométrico](evidence/lab06/budgets.json) para 10 000 ladrillos. Cada ruta tiene 40 poses después de 12 pasos de preparación. Se supone que la imagen mostrada es al menos tan alta como el render. La referencia P + S asigna 120 000 triángulos de sombra. Tanto P + S como LOD píxel asignan 480 triángulos visibles en 40 prismas. Son conteos previos al descarte de Godot, sin suelo.

| Render | Sombra media en General | Reducción en General | Sombra media en Cerca | Reducción en Cerca |
| --- | ---: | ---: | ---: | ---: |
| 640 × 400 | 9 308 | 92.2 % | 105 215 | 12.3 % |
| 960 × 600 | 17 040 | 85.8 % | 120 000 | 0 % |
| 1280 × 800 | 22 069 | 81.6 % | 120 000 | 0 % |

El [ensayo de cómputo Vulkan](evidence/lab06/pixels-guarded.json) usó 524 288 rayos en muro, puerta, ventana y pared trasera. Hubo coincidencia en los 479 280 impactos y en todos los fallos de intersección frente al trazado completo a la misma escala. En la [primera iteración](evidence/lab06/pixels-first.json) el máximo desplazamiento axial alcanzó 15.39 mm. El límite adicional lo redujo a 3.32 mm. Las consultas radiales bajaron de 2 055 513 a 1 722 922 para los 243 172 rayos de 2 a 36 px, un 16.18 %. La reducción fue de 6.00 % en la mezcla de 2 a 1024 px. Se conserva el [control del algoritmo previo](evidence/lab06/kernel-control.json). Los resultados aíslan la búsqueda de relieve. No incluyen el costo de luces, memoria, ramas ni fotogramas completos.

Una [prueba de escalado](evidence/lab06/viewport-first.json) reveló que Godot devolvía 840 × 525 unidades lógicas para un visor que ocupaba 1344 × 840 píxeles. La conversión se hace ahora con la proporción entre la ventana y el lienzo completo. Una [serie de cambios de tamaño](evidence/lab06/screens.json) repite seis resoluciones y vuelve al punto de partida. Por ejemplo, una ventana de 2712 × 1220 contiene 3.31 millones de píxeles. Con los controles de esta aplicación quedan unos 1436 × 897 píxeles para el visor tras el ajuste conservador a 16:10. Se elige un render de 1280 × 800. Son tamaños simulados en Godot. El redondeo del visor hacia abajo puede dejar un píxel disponible en cada eje.

La [prueba gráfica completa](https://github.com/heliossamuelhernandezreyes/Lie-Engine/actions/runs/52514794023) usó Godot Mobile y llvmpipe. En la [ventana compacta](evidence/lab06/vulkan-compact.json) el visor medía 840 × 525 y el ajuste automático eligió 832 × 520. La [ejecución a tamaño completo](evidence/lab06/vulkan-full.json) empleó una ventana de 2048 × 1152 para mostrar íntegramente el render de 1280 × 800. Se compararon siete encuadres contra Auto y P + S, cuatro de ellos con el suelo oculto para medir las siluetas. En esos cuatro, la intersección sobre unión mínima de la máscara de LOD píxel frente a Auto fue de 99.9995 %. Esta métrica no describe la fidelidad del color ni la estabilidad en movimiento.

| Distrito | Auto (ms) | P + S (ms) | LOD píxel (ms) | Cambio frente a P + S |
| --- | ---: | ---: | ---: | ---: |
| General · 1280 × 800 | 445.88 | 185.09 | 182.01 | -1.7 % |
| Cerca · 1280 × 800 | 534.23 | 250.11 | 266.92 | +6.7 % |
| General · 640 × 400 | 262.02 | 97.20 | 83.68 | -13.9 % |
| Cerca · 640 × 400 | 231.68 | 109.14 | 113.14 | +3.7 % |

Medianas de 16 intervalos de cuadro por modo en la ejecución a tamaño completo. El renderizado por software, el tamaño reducido de la muestra y la carga variable del servidor limitan la comparación. Antes de elegir un modo para el juego hay que revisar los p95, el cambio con el tiempo y las sombras en movimiento en el dispositivo objetivo. La serie del APK mide 80 cuadros por modo.

En la vista General la reducción de triángulos de sombra superó el 80 %, pero a 1280 × 800 el tiempo mediano de cuadro apenas bajó un 1.7 % frente a P + S. En Cerca con esa resolución los 40 muros conservaron sombra por pieza y la mediana subió un 6.7 %. El siguiente experimento sería medir el costo de elegir niveles durante el acercamiento y comparar con P + S en la GPU del teléfono. Hasta entonces, el modo LOD píxel es experimental.

El [registro de Android de Lab 06](evidence/lab06/android-build.json) identifica el APK anterior. Se verificaron firmas v2 y v3, alineación de 16 KiB, ausencia de permisos, los 33 archivos del escaneo, los 19 de fotografía y los límites. Se cargaron los recursos exportados en Godot sin pantalla en Linux y se repitieron los conteos de geometría. Esta comprobación no ejecuta Android. Están pendientes el comportamiento táctil, los tiempos reales de la Mali y la sesión de 15 minutos en teléfono.

## Cómo repetir las pruebas

El repositorio mantiene el código y los generadores. Los bancos se distribuyen aparte. Sigue [reconstruir desde el escaneo](#reconstruir-desde-el-escaneo) o copia los directorios intactos `bank`, `photo`, `relief` y el archivo `ATTRIBUTION.txt` desde el proyecto de Lab 05 a una copia de `lie2/app`. No mezcles scripts de distintas versiones. Usa una carpeta de datos desechable para las pruebas.

También puedes recuperar solo los bancos y la atribución del APK de esta entrega. Los datos de esta entrega se verifican contra el registro de compilación. Desde la raíz del repositorio en Bash, ajusta la ruta de `apk` y define `GODOT` con la ruta del ejecutable 4.7.2 antes de comenzar.

~~~bash
set -e
apk="/ruta/Lie-Engine-2.7-Lab-08.apk"
expected=$(python3 -c 'import json; print(json.load(open("lie2/evidence/lab08/android-build.json"))["sha256"])')
printf '%s  %s\n' "$expected" "$apk" | sha256sum -c -
work=$(mktemp -d)
cp -R lie2/app "$work/lab"
unzip -q "$apk" 'assets/bank/*' 'assets/photo/*' 'assets/relief/*' 'assets/ATTRIBUTION.txt' -d "$work"
cp -R "$work/assets/." "$work/lab/"
export XDG_DATA_HOME="$work/datos"
"$GODOT" --headless --path "$work/lab" --editor --import --quit
~~~

Con `$work/lab` listo, ejecuta las pruebas desde la misma terminal. La prueba de captura requiere una sesión con pantalla y Vulkan.

~~~bash
mkdir -p "$work/evidence"
export LIE2_EVIDENCE="$work/evidence"
export XDG_DATA_HOME="$work/datos"
"$GODOT" --headless --path "$work/lab" --script res://test_zip.gd
"$GODOT" --headless --path "$work/lab" --script "$PWD/lie2/evidence/lab08/receiver_test.gd"
"$GODOT" --resolution 2240x1260 --path "$work/lab" --rendering-driver vulkan --rendering-method mobile --audio-driver Dummy --script res://test_visibility.gd
for f in "$work/evidence"/{automatic,single,endurance}.zip; do
    python3 lie2/tools/analyze.py "$f" --manifest "$work/lab/bank/capture.json" --photos "$work/lab/photo/photo.json"
done
"$GODOT" --headless --path "$work/lab" --script "$PWD/lie2/evidence/lab06/budget.gd"
"$GODOT" --headless --path "$work/lab" --script "$PWD/lie2/evidence/lab06/resize.gd"
"$GODOT" --path "$work/lab" --rendering-driver vulkan --rendering-method mobile --audio-driver Dummy --script res://test_pixels.gd
for f in "$work/evidence"/pixel-*.json; do
    python3 lie2/tools/analyze.py "$f" --manifest "$work/lab/bank/capture.json" --photos "$work/lab/photo/photo.json"
done
~~~

El ensayo de ZIP sin pantalla simula las señales de fin de cuadro para comprobar la secuencia completa, la cancelación y la recuperación. Los tiempos obtenidos así carecen de valor para medir rendimiento. La ejecución con pantalla y Vulkan acorta la serie a cuatro muestras por tramo y tres de preparación.

El script de presupuesto usa alturas controladas y una prueba breve de 15 intervalos. El ensayo gráfico usa dos intervalos cortos. Ambos marcan `test_duration=true`. El analizador rechaza informes parciales, ensayos breves etiquetados como completos, recuentos inconsistentes y discrepancias entre cámaras de la serie comparativa.

## Controles conservados de Lab 05

| Control | Qué cambia | Qué revisar |
| --- | --- | --- |
| Paredes (P) | Un prisma por pared con una tabla que conserva las piezas, los giros, el tono y los huecos | Bordes, juntas y ángulos rasantes |
| Sombra simple (S) | Cada ladrillo ocupado proyecta una sombra aproximada con una caja opaca algo menor en una pasada separada | Sombras de contacto, huecos y costo de dibujar más cajas |
| Relieve selectivo (R) | Un mapa de límites permite omitir muestras exteriores y terminar antes algunos cálculos en zonas suaves | Detalle cercano y costo de la consulta adicional |
| Base Auto | Restablece los cubos por pieza, con el muestreo adaptativo de referencia | Punto de comparación |

**Comparar A/B** mide Auto y la combinación seleccionada en orden de ida y vuelta. Si no hay interruptores activos, compara con todos los disponibles. **Medir las 4** compara Auto con todos los ajustes aplicables en cada escena. El menú superior conserva las técnicas anteriores para inspección visual.

| Escena | Ladrillos | Triángulos en Auto | Prismas con P | Triángulos con P |
| --- | ---: | ---: | ---: | ---: |
| Muro | 200 | 2 400 | 1 | 12 |
| Edificio | 1 000 | 12 000 | 4 | 48 |
| Distrito | 10 000 | 120 000 | 40 | 480 |

Estos conteos describen la geometría asignada a la vista antes del descarte. Excluyen suelo y sombras. Cada edificio conserva 208, 256, 280 y 256 ladrillos en sus paredes mediante tablas de 10 × 28. La puerta deja libres 72 celdas y cada ventana lateral aporta otras 24. El muro sencillo conserva la tabla de 20 × 10 del Lab 04. El ladrillo individual admite las cuatro variantes sin P.

Las fuentes y sus licencias están documentadas en [los créditos](CREDITS.md).

## Datos históricos de Lab 05

- El exportador comprobó la arquitectura, el manifiesto, los 33 binarios del escaneo, los 19 de fotografía y el mapa de límites de 49 152 bytes. El instalador pasó la verificación de firma v2 y v3 y la de alineación de 16 KiB. [Registro de compilación](evidence/lab05/android-build.json).
- Las pruebas sin pantalla recorrieron 9 600 posiciones y comprobaron las distribuciones, los informes, la cancelación y la restauración de la vista. Las pruebas de informes usan una señal simulada para el controlador sin pantalla. Sus intervalos carecen de valor como medida de rendimiento.
- En Vulkan por software con llvmpipe se probaron 131 072 rayos por caso en muro, puerta, ventana y pared trasera. Se comparó el recorrido de celdas con una búsqueda exhaustiva usando el mismo trazado radial. Ambos coincidieron al decidir si el rayo tocaba un ladrillo. El modo selectivo también coincidió en los 524 288 rayos con el del prisma completo. La mayor diferencia de distancia entre relieve selectivo y completo se situó en 0.05287 mm en los impactos comunes. Las primeras iteraciones llegaron a 1.67 mm. Se conservan sus informes en evidence/lab05/vulkan-v0.json a vulkan-v3.json. El ajuste final limita la salida anticipada a cruces bien definidos.
- Se contabilizaron 5 868 943 evaluaciones radiales en el recorrido completo y 5 602 482 en el selectivo. El conteo excluye la consulta adicional de límites, las ramas del shader, las luces y las sombras. La comparación usa las funciones de los shaders en un programa de cómputo separado y mapas con mipmaps generados en CPU. [Resultados finales](evidence/lab05/vulkan-kernels.json).
- Quedan pendientes la inspección gráfica completa de Godot y la medición en Android. La prueba anterior solo evalúa intersecciones aisladas. Un menor número de triángulos o de muestras radiales por sí solo no demuestra una mejora en FPS, batería ni temperatura.

## Validación del paquete sin regenerar el escaneo

Esta sección presupone que la copia de lie2/app ya tiene los bancos. Las pruebas de informes crean datos locales de prueba. Utiliza un perfil desechable para preservar cualquier resultado personal.

~~~bash
work=$(mktemp -d)
mkdir -p "$work/evidence"
cp -R lie2/app "$work/lab"
export XDG_DATA_HOME="$work/datos"
"$GODOT" --headless --path "$work/lab" --editor --import --quit
"$GODOT" --headless --path "$work/lab" --script res://test_routes.gd
LIE2_REPORT_TEST="$work/evidence" "$GODOT" --headless --path "$work/lab" --script res://test_reports.gd
python3 lie2/tools/analyze.py "$work/evidence/matrix-close-3.json"
~~~

Para repetir solo la prueba de cómputo en Linux se necesitan un compilador C++17, los encabezados y el cargador de Vulkan, un dispositivo Vulkan, glslangValidator y NumPy. La prueba usa la carpeta de trabajo preparada en la sección anterior o durante la reconstrucción desde el escaneo. El resultado local queda en `$work/vk/replay.json`.

~~~bash
mkdir -p "$work/vk"
cp lie2/vk/{check.py,test.cpp} "$work/vk/"
(
    cd "$work/vk"
    g++ -std=c++17 -O2 test.cpp -lvulkan -o check
    LIE2_APP="$work/lab" python3 check.py
    LIE2_PIXELS=1 LIE2_APP="$work/lab" python3 check.py
)
~~~

La tabla de límites se deriva de los seis mapas radiales de fotografía a 1 024 × 1 024. Cada bloque de 16 × 16 se amplía 48 texeles por lado para calcular cotas en RG8. Cerca de costuras, entradas recortadas y ángulos rasantes se conserva la búsqueda completa. La ejecución puede repetir hasta 48 pasos y dos refinamientos. El modo selectivo puede finalizar tras el primero. La sombra simple conserva una caja por ladrillo ocupado, aunque esté activo el prisma de pared en la pasada visible. La sombra usa una aproximación geométrica y puede diferir en los bordes.

## Materiales y controles de Lab 03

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

El banco fotográfico utiliza 60.75 MiB de muestras sin comprimir. Con todos sus niveles de detalle son unos 81 MiB de datos de textura, además del banco anterior y los recursos del motor. Foto 1K, Auto y el prisma comparten los mismos tres mapas cúbicos y la textura de grano. Auto reduce la frecuencia de muestreo del relieve lejano, pero mantiene los datos residentes. Hay que medir el efecto en cada GPU.


## Control de profundidad de Lab 03

El primer ensayo de desplazamiento de ±0.25 mm falló el criterio de profundidad de 0.35 mm en la vista a 300° de giro y −47° de inclinación. El p95 llegó a 0.399 mm. Después de ensayar intensidades intermedias se fijó el límite en ±0.15 mm. En ocho vistas por CPU de 224 × 224 con paso fino, el peor p95 observado fue de 0.306 mm y el menor solapamiento de siluetas (IoU) fue de 99.619 %. Todavía hay errores locales, con un p99 de hasta 3.58 mm. El cálculo usa los píxeles comunes y compara contra la malla original. Estos valores describen la forma con el paso fino. La nitidez, el color, el nivel adaptativo lejano y el rendimiento en el teléfono requieren evaluaciones separadas.

## Geometría por escena con cubos individuales


| Escena | Piezas | Grupos | Lie Cube en todo momento | Lie 2 y Malla al centrar General a 960 × 600 |
| --- | ---: | ---: | ---: | ---: |
| Ladrillo | 1 | 1 | 12 | 49 152 |
| Muro | 200 | 8 | 2 400 | 96 000 |
| Edificio | 1 000 | 16 | 12 000 | 232 320 |
| Distrito | 10 000 | 160 | 120 000 | 407 424 |

Estos conteos corresponden a la geometría asignada antes del descarte por cámara. Excluyen el suelo y las pasadas de sombras. Lie 2 y Malla eligen por grupo entre 49 152, 12 288, 3 072, 768, 192, 48 y 12 triángulos por pieza, con umbrales de 320, 153, 78, 38, 18 y 8 píxeles e histéresis del 8 %. Los cambios de nivel pueden afectar el contorno.

### Cómo se reconstruye el ladrillo

El shader rasteriza la cara de salida de la caja. Desde ahí calcula la entrada del rayo y busca el primer cruce muestreado con el campo radial. Descarta los rayos sin cruce. El método de referencia refina el tramo encontrado con dos pasos de secante acotados y usa el impacto para calcular profundidad, iluminación y material. Los rayos ortográficos permiten repetir la búsqueda en la pasada de sombra. El trazado supone transformaciones rígidas.

En el modo Lab 02 el tamaño proyectado estimado de cada ladrillo selecciona pasos más finos a partir de 96 píxeles de ancho. Hay un límite de 48 pasos y la búsqueda se interrumpe al detectar un cruce o llegar a la salida. Los mapas de color y normal suman 12 MiB antes de generar mipmaps y el mapa de radios ocupa 3 MiB por maestro. Las instancias reutilizan esos datos.

Auto interpola entre los niveles 0 y 3 del mapa de radios por debajo de 256 píxeles estimados. Aumenta el paso gradualmente entre 220 y 28 píxeles. Foto 1K y Auto usan mipmaps de color y normal.

La técnica depende de un radio exterior por dirección. Pierde cavidades ocultas y puede saltarse relieves estrechos o fallar en ángulos rasantes. La búsqueda por píxel, la escritura de profundidad, las zonas donde se superponen varias cajas y el trazado de sombras pueden costar más que la geometría que se ahorra. Las tasas de cuadros y el consumo de energía deben medirse en cada dispositivo.

## Cómo leer los datos

Combinar 8 recorre Auto, P, P+S, S, S+R, P+S+R, P+R y R. Después repite la serie en orden inverso. Cada bloque emplea 12 cuadros de calentamiento y 40 medidos. En total son 640 cuadros medidos y 192 de calentamiento para ocho variantes. La prueba con un solo ladrillo usa Auto, S, S+R y R en ida y vuelta. Las comparaciones por pareja usan el orden A, B, B, A. Se prepara una sola trayectoria por escena y se mantiene la dirección de la luz.

- `frame_ms` mide intervalos entre señales de fin de dibujo. Incluye la interfaz, las esperas y la planificación de cuadros. El resumen calcula los FPS como 1000 veces el número de cuadros dividido por la suma de sus intervalos en milisegundos.
- `viewport_gpu_ms` y `viewport_cpu_ms` son tiempos del visor que pueden llegar con retraso. Una lectura ausente se guarda como `null`. La mediana es p50 y el p95 usa rango más cercano por exceso.
- `camera` conserva giro, inclinación, distancia y las tres coordenadas del punto de enfoque por cuadro. `logical_triangles` registra la geometría asignada. Los campos `visible_primitives`, `shadow_primitives`, `visible_calls` y `shadow_calls` proceden directamente de los contadores del visor. Pueden incluir otras superficies y reflejar cuadros anteriores.
- `memory_before` y `memory_after` registran en bytes la memoria estática de Godot y las asignaciones del dispositivo gráfico. La caché es compartida. `original_loaded` indica si el usuario ya cargó el escaneo de referencia. Estos datos no permiten atribuir memoria a cada método ni medir PSS, temperatura o potencia.

El analizador admite los informes de Lab 01 a Lab 08 y los archivos ZIP de Lab 07 y 08. Lee cada entrada en memoria, comprueba el índice y los informes sin extraer archivos al disco y verifica el orden de la serie automática. El contenedor usa `lie2-zip/1` y conserva informes `lie2-lab/6` para las pruebas manuales y `lie2-lab/7` para la serie automática de visibilidad. Recalcula las estadísticas y verifica el orden, la cámara, el presupuesto y la integridad del informe según la versión. En Lab 05, plan identifica la serie, orders fija el orden por escena y relief identifica el mapa de límites. Las letras s y r en el sufijo del modo indican sombra simple y relieve selectivo.

Desde la raíz del repositorio, verifica un informe del teléfono con Python 3.

```bash
python3 lie2/tools/analyze.py /ruta/LIE-08-Auto-*.zip  # un ZIP por invocación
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

El paquete de Godot de Lab 05 contiene los bancos que se usan en la sección de validación. Conserva bank, photo, relief y ATTRIBUTION.txt juntos dentro del proyecto. La generación completa requiere descargar el GLB y las imágenes originales. Al regenerar los mapas fotográficos, photo.py también produce los límites. Para crear únicamente ese último mapa usa el siguiente comando.

~~~bash
python3 lie2/tools/relief.py "$work/lab"
~~~

## Prueba gráfica con Godot y Vulkan

El [flujo de pruebas](../.github/workflows/lie2-lab.yml) ejecuta el proyecto en Linux con Vulkan por software. Para repetir la prueba usa una sesión gráfica desechable con Vulkan y la copia de trabajo anterior. La prueba guarda vistas, estadísticas y registros en la carpeta de evidencia.

```bash
export LIE2_EVIDENCE="$work/evidence"
mkdir -p "$LIE2_EVIDENCE"
"$GODOT" --headless --path "$work/lab" --script res://test_routes.gd
"$GODOT" --path "$work/lab" --rendering-driver vulkan --rendering-method mobile --audio-driver Dummy --script res://smoke.gd
python lie2/tests/wall_layout.py "$work/lab" "$LIE2_EVIDENCE/wall-close.json"
for route in trial fixed close macro edge wall-close matrix; do
    python lie2/tools/analyze.py "$LIE2_EVIDENCE/$route.json" --manifest "$work/lab/bank/capture.json" --photos "$work/lab/photo/photo.json"
done
```

## Exportar el APK de depuración

Usa plantillas oficiales 4.7.2, Java 21, Android SDK con platform-tools, platforms/android-35 y build-tools 36.0.0. El exportador compila el adaptador de Descargas con javac y d8 y lo incorpora a una copia temporal de la plantilla. La opción `--bridge` acepta una carpeta ya compilada con `classes.dex` y `bridge.json` de la misma fuente. El exportador reutiliza la configuración Android del repositorio, que escribe la ruta del SDK en la configuración local de Godot. Conviene usar un perfil de compilación separado. Configura `ANDROID_HOME`, `JAVA_HOME` y `GODOT` antes de ejecutar los comandos. La llave temporal es de pruebas y debe permanecer fuera del proyecto. Guárdala por separado si necesitas actualizar la misma instalación.

```bash
keytool -genkeypair -keystore "$work/lab.keystore" -alias androiddebugkey -storepass android -keypass android -keyalg RSA -keysize 2048 -validity 10000 -dname 'CN=Lie Engine 2 Laboratory,O=Lie,C=MX'
python lie2/tools/android.py --stage "$work/lab" --godot "$GODOT" --sdk "$ANDROID_HOME" --keystore "$work/lab.keystore" --output "$work/out/Lie-Engine-2.7-Lab-08.apk"
```

El exportador alinea el paquete, verifica la firma y comprueba la identidad de la aplicación, arquitectura, permisos, atribución y 52 binarios de los dos bancos, además del mapa de límites. La firma se genera localmente y cambia si cambia la llave.

## Referencias históricas

Los siguientes apartados corresponden a versiones anteriores. Sus mediciones se conservan para documentar los ensayos y los problemas conocidos.

## Lab 04 · Resultados del muro

[Prueba con Godot 4.7.2 Mobile y Vulkan](https://github.com/heliossamuelhernandezreyes/Lie-Engine/actions/runs/52291350237) en Linux con llvmpipe (LLVM 22.1.2, 256 bits). En cada una de las siete vistas a 1280 × 800 se desactivó el suelo para aislar la pared. Godot contó **una llamada de dibujo visible con 12 triángulos y otros 12 en la pasada de sombras** para el prisma. El contador del visor con suelo puede sumar dos triángulos y una llamada.

| Vista | Giro | Luz | IoU de silueta | Diferencia media por canal de 0 a 255 |
| --- | ---: | ---: | ---: | ---: |
| General | 15° | -38° | 99.99932 % | 0.766 |
| Cerca | 38° | 95° | 100.00000 % | 0.094 |
| Extremo derecho | 90° | 35° | 100.00000 % | 0.231 |
| Cara posterior | 148° | 136° | 100.00000 % | 0.201 |
| Extremo izquierdo | -83° | -95° | 99.99942 % | 0.232 |
| Desde arriba | 4° | 12° | 99.99958 % | 0.209 |
| Frontal | 0° | 0° | 100.00000 % | 0.078 |

Se comparan los mismos 200 ladrillos en Auto y en el prisma. La intersección sobre unión (IoU) mide la coincidencia de las zonas opacas de ambas imágenes. La diferencia RGB se calcula solo donde ambas son opacas. La máscara de sombra aislada coincidió en 100.000 % y el corte de profundidad con un plano en 100.000 %. Son pruebas de encuadres concretos. El color, la silueta y la profundidad pueden diferir en otros ángulos. El escaneo original de 500 000 triángulos se usa como referencia de una sola pieza.

En la revisión independiente de la cuadrícula, 32 768 rayos cruzaron 307 617 cajas de ladrillo sin que el recorrido omitiera ninguna de esas intersecciones. El máximo observado fue de 34 visitas. Esta comprobación en CPU se limita a la selección de cajas. Las pruebas de recorridos revisaron 8 880 posiciones de cámara sin fallos.

### Tiempos en Linux con trazado por software

| Ruta | Visor | Modo | Cuadros | Cuadro p50 (ms) | Cuadro p95 (ms) | FPS medios |
| --- | ---: | --- | ---: | ---: | ---: | ---: |
| General | 640 × 400 | 1 prisma | 12 | 42.49 | 44.49 | 23.76 |
| General | 640 × 400 | 200 cubos | 12 | 56.63 | 59.66 | 17.81 |
| Canto | 640 × 400 | 1 prisma | 16 | 52.26 | 54.84 | 20.25 |
| Canto | 640 × 400 | 200 cubos | 16 | 76.44 | 85.83 | 13.40 |
| Cerca | 1280 × 800 | 1 prisma | 80 | 152.84 | 159.21 | 6.54 |
| Cerca | 1280 × 800 | 200 cubos | 80 | 188.12 | 217.26 | 5.22 |

En Cerca, la mediana del intervalo entre cuadros bajó un 18.8 % y el p95 un 26.7 % con el prisma. Se usaron los ajustes de la aplicación para Android, con 95° de luz y cuatro bloques que suman 80 cuadros medidos por método. General y Canto fueron controles más breves a 640 × 400. Estos tiempos incluyen la interfaz y las esperas de una máquina virtual compartida. Falta medir en la GPU Mali del teléfono. Una sola serie no establece una ventaja sostenida, térmica o de consumo.

### Identidad de los datos

En la [primera ejecución](https://github.com/heliossamuelhernandezreyes/Lie-Engine/actions/runs/52290296827) los mapas recompilados desde las mismas fuentes diferían del paquete de Lab 03. En el banco básico de 512, por ejemplo, cambiaron 26 de los 1 572 864 radios. La segunda ejecución guardó también los 19 mapas fotográficos para verificar los derivados exactos. Los 52 binarios de la prueba final coinciden con los incluidos en el APK y el proyecto de Lab 04. La segunda ejecución reprodujo también el conjunto de Lab 03.

- [Revisión de prueba](https://github.com/heliossamuelhernandezreyes/Lie-Engine/tree/f742f2c39e504f7c8690f352bf75eb434815caf8/lie2)
- SHA-256 del APK de depuración de Lab 04 `9d8ea2a351328a4f444e101bea9bcdb305524d525b40ef7d34ca454a08c85249`
- SHA-256 de la tabla de 200 piezas `f12977b4d49e858427cbac117ca6ff836f049cbb2907d440b093646577553dee`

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
