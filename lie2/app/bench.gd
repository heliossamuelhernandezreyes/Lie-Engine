extends RefCounted

# Viewport timings can be delayed. Preserve the raw sequence and never turn
# a missing timestamp into a zero. Intervals include scheduling and display waits.
const Endurance = preload("res://endurance.gd")
const IDS := ["auto","wall","auto_s","wall_s","auto_r","wall_r","auto_sr","wall_sr"]
const TITLES := {"sector":"Sectores","off":"Sin sombra","pixel":"LOD píxel","auto":"Auto","wall":"Paredes","auto_s":"Sombras","wall_s":"P + S",
    "auto_r":"Relieve","wall_r":"P + R","auto_sr":"S + R","wall_sr":"P + S + R",
    "cube":"Lab 02","photo":"Foto 1K","surface":"Lie 2","mesh":"Malla","source":"Original"}

static func order_for(scene: int, target: int=7, matrix: bool=false) -> Array:
    var options := [0,2,6,4] if scene==0 else [0,1,3,2,6,7,5,4]
    if not matrix:
        options=[0,target & (6 if scene==0 else 7)]
        if target==11 and scene>0:
            return ["auto","wall_s","pixel","pixel","wall_s","auto"]
    var ids: Array = []
    for i in options:
        ids.append(IDS[i])
    var reversed := ids.duplicate()
    reversed.reverse()
    return ids+reversed

static func title(_scene: int, mode: String) -> String:
    return TITLES[mode]

static func stats(series: Array) -> Dictionary:
    var values := []
    for item in series:
        if item != null and is_finite(item) and item>0:
            values.append(float(item))
    if values.is_empty():
        return {"n":0,"p50_ms":null,"p95_ms":null}
    values.sort()
    var n := values.size()
    var middle := (float(values[(n-1)/2])+float(values[n/2]))*0.5
    return {"n":n,"p50_ms":middle,"p95_ms":values[ceili(n*0.95)-1]}

static func aggregate(blocks: Array, scenario: int, method: String) -> Dictionary:
    var frame := []
    var gpu := []
    var cpu := []
    for block in blocks:
        if block.scenario == scenario and block.mode == method:
            frame.append_array(block.frame_ms)
            gpu.append_array(block.viewport_gpu_ms)
            cpu.append_array(block.viewport_cpu_ms)
    var elapsed := 0.0
    for seconds_ms in frame:
        elapsed += seconds_ms
    return {"fps":1000.0*frame.size()/elapsed if elapsed>0 else null,"frame":stats(frame),"gpu":stats(gpu),"cpu":stats(cpu)}

static func describe(result: Dictionary) -> String:
    if result.get("plan")=="endurance":
        return Endurance.describe(result)
    var lines := PackedStringArray()
    var routes := {"edge":"Canto","macro":"Macro","fixed":"Mi vista","close":"Cerca","overview":"General"}
    lines.append("Lie 2.7 · Lab 08    %s    ·    %d × %d    ·    %s" % [str(result.gpu).left(36),result.size[0],result.size[1],routes[result.route]])
    if result.plan=="visibility":
        lines.append("Distrito · 10 000 piezas · 59° · %d cuadros por variante" % (2*result.measured))
        var group:Dictionary=result.summary[0]
        for id in ["pixel","sector","off"]:
            var row:Dictionary=group[id]
            var gpu:="sin datos" if row.gpu.n==0 else "%.2f ms"%row.gpu.p50_ms
            lines.append("%s   ·   %.1f FPS   ·   GPU mediana %s   ·   cuadro p95 %.2f ms" % [TITLES[id],row.fps,gpu,row.frame.p95_ms])
        return "\n".join(lines)
    lines.append("P = paredes   ·   S = sombra simple   ·   R = relieve selectivo")
    lines.append("Luz %d°   ·   %d cuadros por variante   ·   Tiempos p50 / p95 en ms" % [result.blocks[0].start.light,2*result.measured])
    for i in result.summary.size():
        var group: Dictionary = result.summary[i]
        var order: Array = result.orders[i]
        lines.append("%s   ·   %d %s" % [group.title,group.count,"pieza" if group.count==1 else "piezas"])
        var best := ""
        var lowest := INF
        for method in order.slice(0,order.size()/2):
            var row: Dictionary = group[method]
            var txt := "    %-10s  %.1f FPS   ·   cuadro %.2f / %.2f" % [TITLES[method],row.fps,row.frame.p50_ms,row.frame.p95_ms]
            txt += "   ·   GPU %.2f / %.2f" % [row.gpu.p50_ms,row.gpu.p95_ms] if row.gpu.n>0 else "   ·   GPU sin datos"
            if method!="auto" and group.auto.gpu.n>0 and row.gpu.n>0:
                txt+="   (%+.1f%%)" % (100.0*(row.gpu.p50_ms/group.auto.gpu.p50_ms-1.0))
            lines.append(txt)
            if row.gpu.n==2*result.measured and row.gpu.p50_ms<lowest:
                lowest=row.gpu.p50_ms
                best=method
        if order.size()>4 and best!="" and order.slice(0,order.size()/2).all(func(v): return group[v].gpu.n==2*result.measured):
            lines.append("Menor mediana de GPU en esta prueba · %s" % TITLES[best])
    if result.get("target",0)==11:
        var disp:Dictionary=result.display
        lines.append("Pantalla %d × %d (%.2f MP)   ·   Visor %d × %d   ·   LOD %d px" % [disp.screen[0],disp.screen[1],disp.screen[0]*disp.screen[1]/1.0e6,disp.image[0],disp.image[1],disp.effective_height])
        var total:=0
        var slow:=0
        for block in result.blocks:
            if block.mode=="pixel":
                for t in block.frame_ms:
                    total+=1
                    slow+=int(t>25.0)
        lines.append("LOD píxel   ·   %d de %d cuadros sobre 25 ms" % [slow,total])
    lines.append("Cambio de tiempo GPU frente a Auto. Menos ms es mejor.")
    return "\n".join(lines)

static func memory() -> Dictionary:
    var values := {"engine_static":OS.get_static_memory_usage(),"rd_textures":null,"rd_buffers":null,"rd_total":null}
    var rd := RenderingServer.get_rendering_device()
    if rd:
        values.rd_textures=rd.get_memory_usage(RenderingDevice.MEMORY_TEXTURES)
        values.rd_buffers=rd.get_memory_usage(RenderingDevice.MEMORY_BUFFERS)
        values.rd_total=rd.get_memory_usage(RenderingDevice.MEMORY_TOTAL)
    for k in values:
        if values[k]!=null and values[k]<=0:
            values[k]=null
    return values

static func report(view: SubViewport, manifest: Dictionary, count: int, warm: int) -> Dictionary:
    var hz := DisplayServer.screen_get_refresh_rate()
    return {"schema":"lie2-lab/6","date_local":Time.get_datetime_string_from_system(),
        "version":ProjectSettings.get_setting("application/config/version"),
        "engine":Engine.get_version_info().string,"system":OS.get_name(),"model":OS.get_model_name(),
        "gpu":RenderingServer.get_video_adapter_name(),"driver":RenderingServer.get_current_rendering_driver_name(),
        "renderer":RenderingServer.get_current_rendering_method(),"size":[view.size.x,view.size.y],
        "vsync":DisplayServer.window_get_vsync_mode(),"screen_hz":hz if hz>0 and is_finite(hz) else null,
        "scan_sha256":manifest.scan_sha256,"bank":manifest.sha256,"warmup":warm,"measured":count,
        "orders":[],"blocks":[],"summary":[],"complete":false,
        "scope":"Frame post-draw intervals include waiting and UI. Viewport CPU/GPU in ms, potentially lagged, null if unavailable. Camera = yaw, pitch, distance, focus XYZ. Logical triangles exclude culling, floor and extra passes. Visible/shadow primitives and calls are raw viewport counters. Identical light and poses. Mask 1 packs walls, 2 replaces shadow casters with fitted opaque boxes, 4 enables bounded relief tracing. 11 uses projected LOD, packed walls and cached caster tiers. Logical shadow triangles count potential casters only. Shared cache memory (bytes), not PSS or per-method ownership. No physical power or thermal sensor."}
