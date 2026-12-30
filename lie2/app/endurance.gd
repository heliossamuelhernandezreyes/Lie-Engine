extends RefCounted
# Keep a fixed-size histogram, not 15 minutes of per-frame arrays on mobile.
# 0.1 ms upper edges, plus overflow, which is never reported as a valid p95.
const LIMIT:=5000
var frames:=PackedInt32Array()
var gpu:=PackedInt32Array()
var elapsed_us:=0
var count:=0
var gpu_count:=0
var over25:=0
var worst:=0

func _init() -> void:
    frames.resize(LIMIT+2)
    gpu.resize(LIMIT+2)

func add(dt:int,gpu_ms:float) -> void:
    elapsed_us+=dt
    count+=1
    frames[mini((dt+99)/100,LIMIT+1)]+=1
    over25+=int(dt>25000)
    worst=maxi(worst,dt)
    if gpu_ms>0 and is_finite(gpu_ms):
        gpu_count+=1
        gpu[mini(ceili(gpu_ms*10.0),LIMIT+1)]+=1

func percentile(data:PackedInt32Array,n:int,fraction:float):
    if n==0:
        return null
    var left:=ceili(n*fraction)
    for i in range(1,LIMIT+1):
        left-=data[i]
        if left<=0:
            return i/10.0
    return null

func record(number:int,memory:Dictionary) -> Dictionary:
    return {"index":number,"frames":count,"elapsed_us":elapsed_us,"fps":1.0e6*count/elapsed_us,
        "frame_p95_ms":percentile(frames,count,0.95),"over_25_ms":over25,"longest_us":worst,
        "gpu_n":gpu_count,"gpu_p50_ms":percentile(gpu,gpu_count,0.50),
        "gpu_p95_ms":percentile(gpu,gpu_count,0.95),"memory":memory}

static func describe(r:Dictionary) -> String:
    var lines:=PackedStringArray()
    var routes:={"overview":"General","close":"Cerca","edge":"Canto","fixed":"Mi vista"}
    lines.append("Lab 08    ·    LOD píxel    ·    %s   ·   %s   ·   %d × %d" % [r.summary[0].title,routes[r.route],r.size[0],r.size[1]])
    lines.append("%s   ·   %s   ·   Luz %d°" % [str(r.gpu).left(32),"Prueba corta" if r.test_duration else "15 minutos",r.start.light])
    lines.append("Tramo   ·   FPS   ·   p95 cuadro   ·   GPU p50   ·   Cuadros >25 ms   ·   RD")
    for b in r.blocks:
        var p95:="%.1f ms" % b.frame_p95_ms if b.frame_p95_ms!=null else ">500 ms"
        var g:="%.1f ms" % b.gpu_p50_ms if b.gpu_p50_ms!=null else "s/d"
        var mem:="%.0f MiB" % (b.memory.rd_total/1048576.0) if b.memory.rd_total!=null else "s/d"
        lines.append("%02d       ·   %.1f   ·   %s   ·   %s   ·   %d/%d   ·   %s" % [b.index,b.fps,p95,g,b.over_25_ms,b.frames,mem])
    lines.append("Cambio de FPS del primero al último   %+.1f%%" % (100.0*(r.blocks[-1].fps/r.blocks[0].fps-1.0)))
    lines.append("RD es memoria del renderizador. Esta prueba no mide temperatura.")
    return "\n".join(lines)
