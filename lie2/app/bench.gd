extends RefCounted

# Viewport timings can be delayed. Preserve the raw sequence and never turn
# a missing timestamp into a zero. Intervals include scheduling and display waits.
const ORDER := ["surface","mesh","mesh","surface"]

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
    return {"frame":stats(frame),"gpu":stats(gpu),"cpu":stats(cpu)}

static func describe(result: Dictionary) -> String:
    var lines := PackedStringArray()
    lines.append(str(result.gpu).left(58))
    lines.append("%d × %d   ·   A / B / B / A" % [result.size[0],result.size[1]])
    for group in result.summary:
        lines.append("\n%s   ·   %d %s" % [group.title,group.count,"pieza" if group.count==1 else "piezas"])
        for mode in ["surface","mesh"]:
            var row: Dictionary = group[mode]
            var text := "%s    %.2f / %.2f ms" % ["Lie 2" if mode=="surface" else "Malla",row.frame.p50_ms,row.frame.p95_ms]
            if row.gpu.n>0:
                text += "    GPU %.2f ms" % row.gpu.p50_ms
            lines.append(text)
    var peak := 0
    for row in result.blocks:
        var used = row.memory_after.rd_total
        if used!=null:
            peak=maxi(peak,int(used))
    if peak>0:
        lines.append("\nMemoria gráfica compartida   ·   %.1f MiB máx. observado" % (peak/1048576.0))
    lines.append("Cuadro p50 / p95   ·   GPU del visor en mediana, si se registró")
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
    return {"schema":"lie2-lab/1","date_local":Time.get_datetime_string_from_system(),
        "version":ProjectSettings.get_setting("application/config/version"),
        "engine":Engine.get_version_info().string,"system":OS.get_name(),"model":OS.get_model_name(),
        "gpu":RenderingServer.get_video_adapter_name(),"driver":RenderingServer.get_current_rendering_driver_name(),
        "renderer":RenderingServer.get_current_rendering_method(),"size":[view.size.x,view.size.y],
        "vsync":DisplayServer.window_get_vsync_mode(),"screen_hz":hz if hz>0 and is_finite(hz) else null,
        "scan_sha256":manifest.scan_sha256,"bank":manifest.sha256,"warmup":warm,"measured":count,
        "order":ORDER,"blocks":[],"summary":[],"complete":false,
        "scope":"Frame post-draw intervals include waiting and UI. Viewport CPU/GPU in ms, potentially lagged, null if unavailable. Same direct lighting and shadows. Shared cache memory (bytes), not PSS or per-method ownership. No physical power or thermal sensor."}

static func move(w, step: int, count: int, base_yaw: float, base_distance: float) -> void:
    var t := TAU * step / count
    w.yaw = base_yaw + 26.0*sin(t)
    w.distance = base_distance * (0.85+0.15*cos(t))
    w.update_view()
