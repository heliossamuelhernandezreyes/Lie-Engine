extends SceneTree
const Demo = preload("res://lab.gd")
const Routes = Demo.Routes
var errors:=0

func _initialize() -> void:
    call_deferred("run")

func verify(ok: bool, detail: String) -> void:
    if not ok:
        printerr("Route failure / ",detail)
        errors+=1

func run() -> void:
    var lab:=Demo.new()
    root.add_child(lab)
    lab.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var w:=lab.world
    if not lab.ready_for_input:
        printerr(w.bank.fault)
        quit(1)
        return
    verify(w.mode=="auto","initial method")
    verify(not lab.command("route","other"),"invalid path")
    verify(lab.command("light",74),"select lighting")
    var samples:=0
    for width in Demo.WIDTHS:
        verify(lab.command("resolution",width),"viewport")
        for scene in 4:
            verify(lab.command("scene",scene),"scene")
            for route in Routes.IDS:
                if route=="macro" and scene!=0:
                    verify(not lab.command("route",route),"macro only for the single brick")
                    continue
                if route=="macro":
                    verify(lab.command("route",route) and not lab.command("all"),"macro single scene")
                verify(lab.command("route",route),"path")
                if route=="fixed":
                    lab.orbit(Vector2(23,-14))
                    lab.pan(Vector2(3,5))
                    verify(not lab.command("all"),"single view only")
                var base:=w.snapshot()
                if route!="fixed":
                    w.home()
                    w.set_light(74)
                    base=w.snapshot()
                var cameras:=[]
                var previous:=[]
                for mode in ["cube","photo","auto","surface","mesh"]:
                    verify(lab.command("mode",mode) and w.light_angle==74,"lighting")
                    var path:=[]
                    var counts:=[]
                    for i in range(-12,40):
                        Routes.apply(w,Routes.pose(scene,route,i,40,base),i==-12)
                        if i<0:
                            continue
                        samples+=1
                        counts.append(w.triangles)
                        path.append(Routes.record(w))
                    verify(cameras.is_empty() or path==cameras,"camera path equality")
                    cameras=path
                    verify((path[0]==path[12])==(route=="fixed"),"motion")
                    if mode in w.Bank.PROXIES:
                        verify(counts.min()==12*w.COUNTS[scene] and counts.min()==counts.max(),"proxy budget")
                    if mode=="mesh":
                        verify(counts==previous,"same baseline LOD budget")
                    previous=counts
                    if route=="close" and scene==3:
                        print("DISTRICT ",width," ",mode," ",counts.min()," ",counts.max())
    print("ROUTES ",samples," measured poses, failures ",errors)
    lab.queue_free()
    await process_frame
    quit(1 if errors>0 else 0)
