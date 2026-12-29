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
    lab.start_pixel=false
    root.add_child(lab)
    lab.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    var w:=lab.world
    if not lab.ready_for_input:
        printerr(w.bank.fault)
        quit(1)
        return
    verify(w.mode=="wall" and w.scenario==1 and w.triangles==12,"initial wall")
    verify(w.groups.size()==1 and w.groups[0].node is MeshInstance3D,"single wall renderer")
    for batch in w.layouts[1].batches:
        verify(batch.mm.mesh!=null and batch.mm.mesh==w.bank.meshes.auto,"initial mesh on dormant batches")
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
                if scene>0:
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
                        verify(counts.min()==[0,12,48,480][scene] and counts.max()==counts.min(),"packed budget")
                    if mode=="mesh":
                        verify(counts==previous,"same baseline LOD budget")
                    previous=counts
                    if route=="close" and scene==3:
                        print("DISTRICT ",width," ",mode," ",counts.min()," ",counts.max())
    for scene in 4:
        verify(lab.command("scene",scene),"select matrix scene")
        var variants:=Demo.Bench.order_for(scene,0,true)
        verify(variants.size()==(8 if scene==0 else 16),"matrix length")
        verify(not lab.command("variant",8) and not lab.command("toggle",5),"reject invalid switches")
        if not scene:
            verify(not lab.command("toggle",1),"no pack for a single piece")
        var original:=w.snapshot()
        var layout: Dictionary=w.layouts[scene]
        var occupied:=0
        var holes:=0
        for side in layout.panels.size():
            var tile: Image=layout.panels[side].cells
            for x in tile.get_width():
                for y in tile.get_height():
                    var opening: bool = scene>1 and x>=3 and x<7 and ((side%4==0 and y<18) or (side%2==1 and y>=10 and y<16))
                    var style:=tile.get_pixel(x,y)
                    verify((style.r==0)==opening,"empty cells in apertures only")
                    holes+=int(opening)
                    occupied+=int(style.r>0)
        verify(holes==[0,0,120,1200][scene] and occupied==[0,200,1000,10000][scene],"wall contents")
        print("LAB05 ",scene,"  pieces ",occupied,"  open slots ",holes,"  SHA ",layout.sha256)
        for id in variants:
            var k:=Demo.Bench.IDS.find(id)
            verify(lab.command("variant",k) and w.mask()==k,"select variant")
            var state:=w.snapshot()
            verify(state.layout_sha256==original.layout_sha256 and state.focus==original.focus and state.light==original.light,"scene locked")
            verify(state.groups==([0,1,4,40][scene] if k&1 else [1,8,16,160][scene]),"group count")
            verify(state.logical_triangles==12*(state.groups if k&1 else state.pieces),"geometry")
            verify(w.casters.size()==([1,8,16,160][scene] if k&2 else 0),"shadow groups")
            var shadow_count:=0
            for node in w.casters:
                verify(node.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,"only shadows")
                shadow_count+=node.multimesh.instance_count
            verify(shadow_count==(state.pieces if k&2 else 0),"no missing or extra casters")
            for group in w.groups:
                verify((group.node.cast_shadow==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)==bool(k&2),"visible pass shadow state")
                if k&1:
                    verify(group.node.mesh.surface_get_material(0).get_shader_parameter("selective")==bool(k&4),"packed relief")
            verify(w.bank.materials.auto.get_shader_parameter("selective")==bool(k&4),"loose relief")
            verify(w.get_child_count()==4+state.groups+w.casters.size(),"no stale renderers")
        w.restore(original)
        verify(w.snapshot()==original,"restore all flags")
    print("ROUTES ",samples," measured poses, failures ",errors)
    lab.queue_free()
    await process_frame
    quit(1 if errors>0 else 0)
