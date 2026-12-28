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
    verify(w.mode=="wall" and w.scenario==1 and w.triangles==12,"initial wall")
    verify(w.groups.size()==1 and w.groups[0].node is MeshInstance3D,"single wall renderer")
    verify(w.wall_mesh.surface_get_array_len(0)==8 and w.layout_hash.length()==64,"wall table and corners")
    verify(not lab.command("mode","source") and not lab.command("route","macro"),"wall controls")
    verify(w.wall_mesh.surface_get_material(0).get_shader_parameter("pigment")==w.bank.materials.auto.get_shader_parameter("pigment"),"photo map reused")
    var table: Texture2D=w.wall_mesh.surface_get_material(0).get_shader_parameter("cells")
    verify(table.get_width()==20 and table.get_height()==10,"one cell per brick")
    print("WALL TABLE ",w.layout_hash)
    for width in Demo.WIDTHS:
        lab.command("resolution",width)
        lab.command("route","edge")
        var initial:=w.snapshot()
        verify(not lab.command("all"),"edge is wall-only")
        for mode in ["auto","wall","auto","wall"]:
            verify(lab.command("mode",mode),"swap")
            verify(w.groups.size()==(1 if mode=="wall" else 8),"renderer count")
            verify(w.triangles==(12 if mode=="wall" else 2400),"budget")
            verify(w.get_child_count()==4+w.groups.size(),"no hidden renderers")
            verify(Routes.record(w)==[initial.yaw,initial.pitch,initial.distance,initial.focus[0],initial.focus[1],initial.focus[2]],"identical camera")
    verify(lab.command("scene",0) and not lab.command("mode","wall") and not lab.command("route","edge"),"wall only")
    verify(w.mode=="auto","fallback to Auto")
    verify(not lab.command("route","other"),"invalid path")
    verify(lab.command("light",74),"select lighting")
    var samples:=0
    for width in Demo.WIDTHS:
        verify(lab.command("resolution",width),"viewport")
        for scene in 4:
            verify(lab.command("scene",scene),"scene")
            var routes:=Routes.IDS.duplicate()
            if scene==1:
                routes.append("edge")
            for route in routes:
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
                var modes := ["cube","photo","auto","surface","mesh"]
                if scene==1:
                    modes.append("wall")
                for mode in modes:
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
                    if mode=="wall":
                        verify(counts.min()==12 and counts.max()==12,"single prism")
                    if mode=="mesh":
                        verify(counts==previous,"same baseline LOD budget")
                    previous=counts
                    if route=="close" and scene==3:
                        print("DISTRICT ",width," ",mode," ",counts.min()," ",counts.max())
    print("ROUTES ",samples," measured poses, failures ",errors)
    lab.queue_free()
    await process_frame
    quit(1 if errors>0 else 0)
