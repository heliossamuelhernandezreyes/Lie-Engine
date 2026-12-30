# Independent check for false negatives. Clip finite rays from the eight
# corners of every rejected near brick against the six original camera
# planes. This tests geometric coverage only, not PCF filtering or timings.
extends SceneTree
const Lab=preload("res://lab.gd")
const S=Lab.World.ShadowSectors
var lab:=Lab.new()
var skipped:=0
var wrong:=0
var views:=0
var close_samples:=[]

func _initialize() -> void:
    call_deferred("run")

static func may_reach(eye:Array[Plane],p:Vector3,fall:Vector3) -> bool:
    var start:=0.0
    var end:=p.y
    for plane in eye:
        var dist:=plane.distance_to(p)
        var a:=plane.normal.dot(fall)
        if absf(a)<0.000001:
            if dist>0.0001:
                return false
        elif a<0.0:
            start=maxf(start,-dist/a)
        else:
            end=minf(end,-dist/a)
        if end<start:
            return false
    return true

func verify_view(w) -> void:
    var planes:=S.volume(w.camera,w.key)
    var eye:Array[Plane]=w.camera.get_frustum()
    var fall:Vector3=-w.key.global_basis.z
    fall/=-fall.y
    var h:Vector3=w.shadow_box.size*0.5
    views+=1
    for g in w.groups:
        var wall:Dictionary=g.panel
        var pose:Transform3D=wall.frame
        var mask:=S.mask_for(planes,pose,true)
        if mask==255:
            continue
        var index:=0
        for y in 28:
            for x in 10:
                if wall.cells.get_pixel(x,y).r==0.0:
                    continue
                var brick:Transform3D=wall.placements[index]
                index+=1
                # Derive the sector independently from the actual grid.
                var bit:=1<<((x/5)*4+y/7)
                if bit&mask:
                    continue
                for k in 8:
                    var local:=Vector3(h.x if k&1 else -h.x,h.y if k&2 else -h.y,h.z if k&4 else -h.z)
                    var p:=pose*(brick*local)
                    skipped+=1
                    if may_reach(eye,p,fall):
                        if wrong<3:
                            printerr("False negative ",p," with angle ",w.light_angle)
                        wrong+=1

func run() -> void:
    root.add_child(lab)
    lab.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    if not lab.ready_for_input:
        quit(1)
        return
    var w:=lab.world
    lab.command("resolution",1280)
    w.screen_height=897
    w.shadow_experiment("sector")
    var base:=w.snapshot()
    for angle in [59,-120,0,165]:
        w.set_light(angle)
        for i in range(-12,40):
            Lab.Routes.apply(w,Lab.Routes.pose(3,"close",i,40,base),i==-12)
            if i>=0 and angle==59:
                close_samples.append([w.shadow_budget,w.coverage.triangles,w.coverage.active])
            if i>=0 and i%5==0:
                verify_view(w)
    var directory:=OS.get_environment("LIE2_EVIDENCE")
    if not directory.is_empty():
        var f:=FileAccess.open(directory.path_join("receivers.json"),FileAccess.WRITE)
        if f:
            f.store_string(JSON.stringify({"rays":skipped,"false_negatives":wrong,"views":views,"full_cut_active":close_samples}))
            f.close()
    print("RECEIVERS ",views," / rejected corner rays ",skipped," / false negatives ",wrong)
    lab.queue_free()
    await process_frame
    quit(0 if views==32 and wrong==0 and skipped>0 else 1)
