# Lie Engine 2 · Laboratorio 01

El primer experimento mide cuánto se pierde al reconstruir un ladrillo desde su centro y cuánto cuesta hacerlo en un teléfono. La escena usa un único escaneo de 500 000 triángulos. Puedes girarlo, cambiar la dirección de la luz e inspeccionarlo desde abajo. El distrito reutiliza ese escaneo 10 000 veces. El código anterior se conserva en el mismo repositorio.

## Probar en Android

El paquete de pruebas se llama `org.lieengine.radial.lab01`, versión `2.0.0-lab.1`. Usa ARM64, Godot 4.7.2 Mobile y Vulkan. La compilación de depuración funciona sin conexión. Tiene su propio identificador de aplicación.

1. Abre la aplicación en horizontal. Con un dedo giras y con dos acercas o mueves el encuadre. Un toque doble restablece la cámara y la luz. En escritorio usa arrastre izquierdo, rueda y arrastre derecho.
2. En **Ladrillo** alterna **Original**, **Lie 2** y **Malla**. Observa los bordes desgastados y las marcas de la cara superior. Cambiar el método conserva la vista. La referencia completa solo se habilita con una pieza.
3. Para una primera medición, vuelve a abrir la aplicación y deja **960 × 600**. Pulsa **Medir las 4** y mantén la aplicación en primer plano. Para repetir una sola escena usa **Comparar escena**. Ambas pruebas vuelven a una ruta fija y al terminar recuperan el encuadre del usuario.
4. Pulsa **Guardar JSON** y elige un destino. También puedes usar **Copiar JSON**. El botón **Resultados** recupera la última prueba completa. Detener la prueba o cambiar de aplicación cancela la serie. El JSON incluye modelo, adaptador, sistema y hora local. Se guarda en el dispositivo.
5. Repite tres veces en condiciones similares. Anota si el teléfono estaba cargando, si usaste enfriador y si observaste tirones. Para distinguir una mejora estable de un resultado aislado, revisa las medianas, el p95 y la variación de los bloques repetidos. La prueba corta deja abierto el comportamiento térmico sostenido.

## Qué se está comparando

| Vista | Geometría | Apariencia |
| --- | --- | --- |
| Original | Topología del escaneo con el orden de la cara ajustado a Godot | Color lineal de vértices y normales del original |
| Lie 2 | Superficie cerrada subdividida con vértices compartidos. El shader desplaza cada vértice con un radio R16F | Mapas cúbicos de color y normal, con mipmaps |
| Malla | Simplificación del mismo original mediante error cuadrático (QEM) | Los mismos mapas de color y normal que Lie 2 |

Ambas técnicas de prueba usan la rasterización, profundidad, luces direccionales y sombras de Godot. Es una comparación de representación geométrica bajo un material común. Una malla con UV convencionales, el renderizador de cómputo de Lie 6.5 y la iluminación propia de la versión anterior quedan fuera de esta medición.

| Escena | Piezas | Grupos MultiMesh | Triángulos lógicos al inicio a 960 × 600 |
| --- | ---: | ---: | ---: |
| Ladrillo | 1 | 1 | 49 152 |
| Muro | 200 | 8 | 96 000 |
| Edificio | 1 000 | 16 | 232 320 |
| Distrito | 10 000 | 160 | 407 424 |

La tabla cuenta la geometría asignada antes del descarte por cámara, sin sumar el suelo ni las pasadas de sombras. El edificio tiene cuatro muros con huecos para puerta y ventanas. Cada hilada alterna el cierre de las esquinas. Los diez edificios comparten la misma forma. Se omitieron mortero, techos, interiores, física y editor para aislar el costo de las piezas. Quedan separaciones visibles entre ladrillos.

El nivel de detalle se decide por grupo y ancho proyectado. Los umbrales son 320, 153, 78, 38, 18 y 8 píxeles con una banda de histéresis del 8 %. Los dos métodos usan exactamente 49 152, 12 288, 3 072, 768, 192, 48 y 12 triángulos por pieza. El nivel más bajo es una aproximación distante. Hay cambios perceptibles de silueta y sombras entre niveles.

## Cómo leer los datos

Cada escena sigue el orden Lie 2, Malla, Malla, Lie 2. Cada bloque recorre 12 cuadros de calentamiento y 40 medidos. La serie completa toma 640 muestras y 192 cuadros adicionales de calentamiento. Cada técnica recibe 80 muestras por escena. La cámara oscila 26 grados a cada lado y se acerca hasta el 70 % de la distancia inicial. El usuario puede modificar la luz en el visor. La medición restablece la dirección inicial para hacer repetible cada recorrido.

- `frame_ms` mide el intervalo entre señales de fin de dibujo. Incluye la interfaz, la espera y la planificación de cuadros. El indicador de FPS es orientativo.
- `viewport_gpu_ms` y `viewport_cpu_ms` son marcas del visor. Pueden llegar con retraso. Una lectura ausente se conserva como `null`. Cada resumen muestra cuántas se recibieron. La mediana es p50 y el p95 usa rango más cercano por exceso.
- `memory_before` y `memory_after` son instantáneas en bytes de la memoria estática de Godot y las asignaciones del dispositivo gráfico. Las mallas, texturas y cachés se comparten. La referencia de 500 000 caras se carga solo al elegirla y permanece en memoria. El campo `original_loaded` registra esa condición al iniciar la serie. Estos contadores no permiten estimar el PSS de Android, la temperatura, el consumo eléctrico ni el costo exclusivo de cada método.
- `logical_triangles` permite verificar que las trayectorias usaron el mismo presupuesto de triángulos. El analizador comprueba orden, cantidad de muestras, pose inicial, trayectorias y percentiles. Cuenta las lecturas ausentes y los intervalos mayores que 1/60 s.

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
"$GODOT" --path "$work/lab" --rendering-driver vulkan --rendering-method mobile --audio-driver Dummy --script res://smoke.gd
python lie2/tools/analyze.py "$LIE2_EVIDENCE/trial.json" --manifest "$work/lab/bank/capture.json"
```

## Exportar el APK de depuración

Usa plantillas oficiales 4.7.2, Java 21, Android SDK con platform-tools y build-tools 36.0.0. El exportador reutiliza la configuración Android del repositorio, que escribe la ruta del SDK en la configuración local de Godot. Conviene usar un perfil de compilación separado. Configura `ANDROID_HOME`, `JAVA_HOME` y `GODOT` antes de ejecutar los comandos. La llave temporal es de pruebas y debe permanecer fuera del proyecto. Guárdala por separado si necesitas actualizar la misma instalación.

```bash
keytool -genkeypair -keystore "$work/lab.keystore" -alias androiddebugkey -storepass android -keypass android -keyalg RSA -keysize 2048 -validity 10000 -dname 'CN=Lie Engine 2 Laboratory,O=Lie,C=MX'
python lie2/tools/android.py --stage "$work/lab" --godot "$GODOT" --sdk "$ANDROID_HOME" --keystore "$work/lab.keystore" --output "$work/out/Lie-Engine-2-Lab-01.apk"
```

El exportador alinea el paquete, verifica la firma y comprueba la identidad de la aplicación, arquitectura, permisos, atribución y 33 binarios del banco. La firma se genera localmente y cambia si cambia la llave.

## Primera evaluación del escaneo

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

## Serie completa del 27 de diciembre de 2026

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
