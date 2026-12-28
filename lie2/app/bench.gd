extends RefCounted

# Viewport timings can be delayed. Preserve the raw sequence and never turn
# a missing timestamp into a zero. Intervals include scheduling and display waits.
const ORDER := ["cube","photo","auto","auto","photo","cube"]
const WALL_ORDER := ["wall","auto","auto","wall"]
const TITLES := {"wall":"1 prisma","cube":"Lab 02","photo":"Foto 1K","auto":"Auto","surface":"Lie 2","mesh":"Malla","source":"Original"}

static func order_for(scene: int) -> Array:
    return WALL_ORDER if scene==1 else ORDER

static func title(scene: int, mode: String) -> String:
    return "200 cubos" if scene==1 and mode=="auto" else TITLES[mode]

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
    var lines := PackedStringArray()
    var routes := {"edge":"Canto","macro":"Macro","fixed":"Mi vista","close":"Cerca","overview":"General"}
    lines.append("%s    ·    %d × %d    ·    %s" % [str(result.gpu).left(38),result.size[0],result.size[1],routes[result.route]])
    lines.append("FPS medios    ·    Cuadro p50 / p95    ·    GPU del visor p50")
    for group in result.summary:
        lines.append("%s   ·   %d %s" % [group.title,group.count,"pieza" if group.count==1 else "piezas"])
        var is_wall: bool = group.has("wall")
        for mode in (["wall","auto"] if is_wall else ["cube","photo","auto"]):
            var row: Dictionary = group[mode]
            var txt := "    %-10s    %.1f FPS    ·    %.2f / %.2f ms" % [title(1 if is_wall else 0,mode),row.fps,row.frame.p50_ms,row.frame.p95_ms]
            txt += "    GPU %.2f ms" % row.gpu.p50_ms if row.gpu.n>0 else "    GPU sin datos"
            lines.append(txt)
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
    return {"schema":"lie2-lab/4","date_local":Time.get_datetime_string_from_system(),
        "version":ProjectSettings.get_setting("application/config/version"),
        "engine":Engine.get_version_info().string,"system":OS.get_name(),"model":OS.get_model_name(),
        "gpu":RenderingServer.get_video_adapter_name(),"driver":RenderingServer.get_current_rendering_driver_name(),
        "renderer":RenderingServer.get_current_rendering_method(),"size":[view.size.x,view.size.y],
        "vsync":DisplayServer.window_get_vsync_mode(),"screen_hz":hz if hz>0 and is_finite(hz) else null,
        "scan_sha256":manifest.scan_sha256,"bank":manifest.sha256,"warmup":warm,"measured":count,
        "orders":[],"blocks":[],"summary":[],"complete":false,
        "scope":"Frame post-draw intervals include waiting and UI. Viewport CPU/GPU in ms, potentially lagged, null if unavailable. Camera = yaw, pitch, distance, focus XYZ. Logical triangles exclude culling, floor and extra passes. Visible/shadow primitives and calls are raw viewport counters. Same direct lighting and shadows. Shared cache memory (bytes), not PSS or per-method ownership. No physical power or thermal sensor."}
