extends SceneTree

const Demo = preload("res://lab.gd")
var lab: Demo
var destination := OS.get_environment("LIE2_EVIDENCE")
var report := {"views":[],"failures":[]}
func _initialize() -> void:
    call_deferred("run")

func wait_frames(count: int=3) -> void:
    for i in count:
        await RenderingServer.frame_post_draw

func check(ok: bool, name: String) -> void:
    if not ok:
        report.failures.append(name)
        printerr("Failure / ",name)

func capture(label: String) -> Image:
    await wait_frames()
    var image := lab.view.get_texture().get_image()
    check(not image.is_empty(),label)
    check(image.save_png(destination.path_join(label+".png"))==OK,label+" saved")
    return image

func compare(a: Image,b: Image) -> Dictionary:
    var union_count := 0
    var both := 0
    var err := 0.0
    var covered := 0
    var avg := 0.0
    for y in a.get_height():
        for x in a.get_width():
            var p := a.get_pixel(x,y)
            var q := b.get_pixel(x,y)
            if p.a>0.5 or q.a>0.5:
                union_count += 1
            if q.a>0.5:
                covered += 1
                avg += q.r+q.g+q.b
            if p.a>0.5 and q.a>0.5:
                both += 1
                err += absf(p.r-q.r)+absf(p.g-q.g)+absf(p.b-q.b)
    return {"iou":float(both)/maxi(union_count,1),"mae_rgb":err/(3*maxi(both,1)),
        "coverage":covered,"mean_rgb":avg/(3*maxi(covered,1))}

# A green sheet intersects the brick. The visible brick mask now depends on
# true hit depth as well as the silhouette. A box depth fails this test.
func mask_overlap(a: Image, b: Image, floor_image: Image=null) -> Dictionary:
    var both:=0
    var source_count:=0
    var cube_count:=0
    for y in a.get_height():
        for x in a.get_width():
            var p:=a.get_pixel(x,y)
            var q:=b.get_pixel(x,y)
            var first:=p.g-p.r<0.2
            var second:=q.g-q.r<0.2
            if floor_image!=null:
                var base:=floor_image.get_pixel(x,y)
                first=base.g-p.g>0.045
                second=base.g-q.g>0.045
            source_count+=int(first)
            cube_count+=int(second)
            both+=int(first and second)
    return {"source":source_count,"cube":cube_count,"iou":float(both)/maxi(source_count+cube_count-both,1)}

func check_depth_shadow() -> void:
    var w:=lab.world
    w.home()
    w.set_light(-48)
    var sheet:=MeshInstance3D.new()
    var quad:=QuadMesh.new()
    quad.size=Vector2.ONE
    sheet.mesh=quad
    var green:=StandardMaterial3D.new()
    green.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
    green.albedo_color=Color(0,1,0)
    sheet.material_override=green
    sheet.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    w.camera.add_child(sheet)
    sheet.position.z=-0.204
    check(w.set_method("source"),"source depth")
    var orig:=await capture("slice-source")
    check(w.set_method("cube"),"cube depth")
    report.slice=mask_overlap(orig,await capture("slice-cube"))
    print("SLICE ",report.slice)
    check(report.slice.source>1000 and report.slice.source<100000 and report.slice.iou>0.99,"oblique depth cut")
    check(w.set_method("photo"),"photo depth")
    report.photo_slice=mask_overlap(orig,await capture("slice-photo"))
    check(report.photo_slice.iou>0.98,"photographic depth")
    sheet.free()
    w.stage_floor.position.y=-0.05
    w.stage_floor.visible=true
    w.distance=0.42
    w.pitch=36.0
    var node: MultiMeshInstance3D=w.groups[0].node
    node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
    check(w.set_method("source"),"original shadow")
    orig=await capture("shadow-source")
    check(w.set_method("cube"),"cube shadow")
    var shadow:=await capture("shadow-cube")
    check(w.set_method("auto"),"photo shadow")
    var photo_shadow:=await capture("shadow-photo")
    node.visible=false
    var floor_img:=await capture("shadow-floor")
    report.shadow=mask_overlap(orig,shadow,floor_img)
    report.photo_shadow=mask_overlap(orig,photo_shadow,floor_img)
    check(report.photo_shadow.iou>0.97,"photographic shadow")
    print("SHADOW ",report.shadow)
    check(report.shadow.source>1000 and report.shadow.iou>0.98,"cast shadow")
    w.stage_floor.position.y=0.0
    w.build(0)

func run() -> void:
    if destination.is_empty() or RenderingServer.get_rendering_device()==null:
        printerr("Expected LIE2_EVIDENCE and a native Vulkan rendering device")
        quit(1)
        return
    report.gpu = RenderingServer.get_video_adapter_name()
    report.renderer = RenderingServer.get_current_rendering_method()
    report.os_name = OS.get_name()
    check(report.renderer=="mobile","mobile renderer")
    lab = Demo.new()
    root.add_child(lab)
    lab.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    if not lab.ready_for_input:
        printerr(lab.world.bank.fault)
        quit(1)
        return
    await wait_frames(7)
    root.get_texture().get_image().save_png(destination.path_join("interface.png"))
    var w := lab.world
    check(lab.command("route","macro") and not lab.command("all"),"macro")
    check(lab.command("light",-54),"raking light")
    for method in ["source","cube","photo","auto"]:
        check(lab.command("mode",method),"macro mode")
        var img:=await capture("macro-"+method)
        check(img.get_size()==Vector2i(1280,800) and img.get_pixel(640,400).a>0.9,"macro centre")
    await lab.run_series(false,4,3)
    check(lab.latest.complete and lab.latest.route=="macro","macro trial")
    lab.ui.write_result(destination.path_join("macro.json"))
    lab.ui.dialog.hide()
    check(lab.command("route","overview") and lab.command("resolution",960),"view series")
    for pose in [[27,17,0.26,-38],[79,-15,0.24,80],[153,42,0.31,-60],[-34,24,0.157,25]]:
        w.yaw = pose[0]
        w.pitch = pose[1]
        w.distance = pose[2]
        w.set_light(pose[3])
        var row := {"pose":pose}
        var stem := "view"+str(report.views.size())
        check(w.set_method("source"),"original")
        var ref := await capture(stem+"-source")
        for method in ["cube","surface","mesh"]:
            check(w.set_method(method),method)
            var test := await capture(stem+"-"+method)
            row[method] = compare(ref,test)
            check(row[method].iou>0.99 and row[method].mean_rgb>0.08 and row[method].mae_rgb<0.12,stem+" "+method)
        for method in ["photo","auto"]:
            check(w.set_method(method),method)
            var test := await capture(stem+"-"+method)
            row[method]=compare(ref,test)
            check(row[method].iou>0.985 and row[method].mean_rgb>0.08,stem+" "+method)
        print("IMAGE ",JSON.stringify(row))
        report.views.append(row)
    await check_depth_shadow()
    report.scenes = []
    for scene in 4:
        check(w.build(scene),"piece count")
        check(scene==0 or not w.set_method("source"),"guard full mesh")
        check(w.set_method("surface"),"surface")
        var s := await capture("scene"+str(scene))
        var state := w.snapshot()
        check(w.set_method("mesh"),"mesh")
        var other := await capture("control"+str(scene))
        check(state.logical_triangles==w.triangles,"matched triangle counts")
        check(w.set_method("cube") and w.triangles==12*state.pieces,"12 triangles per brick")
        var cube := await capture("cube"+str(scene))
        check(w.set_method("photo") and w.triangles==12*state.pieces,"photo budget")
        var photo:=await capture("photo"+str(scene))
        check(w.set_method("auto") and w.triangles==12*state.pieces,"auto budget")
        var auto_image:=await capture("auto"+str(scene))
        state.auto_difference=compare(photo,auto_image)
        check(state.auto_difference.mae_rgb<0.05 and state.auto_difference.iou>0.97,"auto vs photo")
        state.cube_difference = compare(other,cube)
        state.difference = compare(other,s)
        print("SCENE ",JSON.stringify(state))
        report.scenes.append(state)
    check(lab.command("scene",0) and lab.command("resolution",640),"controls")
    check(not lab.command("resolution",810) and not lab.command("light",181),"reject invalid controls")
    check(lab.command("resolution",1280) and lab.view.size==Vector2i(1280,800),"large viewport")
    check(lab.command("resolution",960) and lab.view.size==Vector2i(960,600),"default viewport")
    check(lab.command("mode","source") and lab.command("light",35),"source and light")
    var start := w.snapshot()
    var touch := InputEventScreenTouch.new()
    touch.index=2
    touch.pressed=true
    touch.position=lab.frame.get_global_rect().get_center()
    lab._input(touch)
    var drag := InputEventScreenDrag.new()
    drag.index=2
    drag.position=touch.position+Vector2(100,-5)
    lab._input(drag)
    check(w.yaw!=start.yaw,"touch orbit")
    touch.index=3
    lab._input(touch)
    drag.position+=Vector2(60,0)
    lab._input(drag)
    check(w.distance<start.distance,"touch zoom")
    lab.clear_gestures()
    check(lab.command("route","fixed") and not lab.command("all"),"single view")
    var current:=w.snapshot()
    await lab.run_series(false,4,3)
    check(w.snapshot()==current and lab.latest.route=="fixed","keep custom camera")
    for block in lab.latest.blocks:
        for pose in block.camera:
            check(pose==Demo.Routes.record(w) and block.start.light==35,"repeat custom camera and lamp")
    lab.ui.write_result(destination.path_join("fixed.json"))
    lab.ui.dialog.hide()
    check(lab.command("route","overview") and lab.command("resolution",640),"overview")
    var saved := w.snapshot()
    await lab.run_series(true,6,3)
    check(lab.latest.complete and lab.latest.blocks.size()==24,"finished trial")
    check(lab.latest.screen_hz==null or is_finite(lab.latest.screen_hz),"finite refresh metadata")
    check(w.snapshot()==saved,"camera, light and method restored")
    for row in lab.latest.blocks:
        var first: Dictionary = lab.latest.blocks[row.scenario*6]
        check(row.camera==first.camera and row.start.light==35,"matched trajectories")
        check(row.visible_primitives.max()>0 and row.visible_calls.max()>0,"visible counters")
        check(row.mode in w.Bank.PROXIES and row.logical_triangles.min()==12*row.start.pieces and row.logical_triangles.max()==12*row.start.pieces,"constant budget")
        check(row.frame_ms.size()==6 and row.memory_after.has("rd_total"),"timings and memory")
    var stats := Demo.Bench.stats([1,3,null,0,7,9])
    check(stats.n==4 and stats.p50_ms==5 and stats.p95_ms==9,"percentiles")
    await wait_frames()
    check(lab.ui.dialog.size.y<root.get_visible_rect().size.y,"results fit display")
    root.get_texture().get_image().save_png(destination.path_join("summary.png"))
    lab.ui.dialog.hide()
    lab.ui.write_result(destination.path_join("trial.json"))
    check(lab.command("mode","cube") and lab.command("scene",2),"select building")
    await wait_frames()
    root.get_texture().get_image().save_png(destination.path_join("building.png"))
    check(lab.command("scene",3),"select district")
    await wait_frames()
    root.get_texture().get_image().save_png(destination.path_join("district.png"))
    check(lab.command("route","close") and lab.command("light",-38),"close controls")
    check(w.triangles==120000,"district cube budget")
    await wait_frames()
    root.get_texture().get_image().save_png(destination.path_join("district-close.png"))
    for method in ["cube","surface","mesh"]:
        check(lab.command("mode",method),"close method")
        await capture("near-"+method)
    check(lab.command("mode","cube"),"cube near")
    # Check the actual high-resolution view that triggered the phone
    # investigation, independently from the shorter 640x400 timing trials.
    check(lab.command("resolution",1280),"1280 near")
    report.high_resolution=[]
    for step in [0,20]:
        var pose:=Demo.Routes.pose(3,"close",step,40,w.snapshot())
        Demo.Routes.apply(w,pose,true)
        var sample:={"step":step,"camera":Demo.Routes.record(w),"light":w.light_angle}
        var ctrl: Image
        for method in ["mesh","surface","cube","photo","auto"]:
            check(lab.command("mode",method),"high resolution method")
            var img:=await capture("district-%02d-%s" % [step,method])
            check(img.get_size()==Vector2i(1280,800),"near image resolution")
            if method=="mesh":
                ctrl=img
            var diff:=compare(ctrl,img)
            check(diff.coverage>img.get_width()*img.get_height()*0.7 and diff.mean_rgb>0.10 and (method in ["photo","auto"] or diff.mae_rgb<0.08),"near image content")
            sample[method]={"logical_triangles":w.triangles,"comparison_to_mesh":diff,
                    "visible_primitives":lab.view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
                    "shadow_primitives":lab.view.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)}
        check(sample.photo.logical_triangles==120000 and sample.auto.logical_triangles==120000,"photo 1280 counts")
        check(sample.cube.logical_triangles==120000 and sample.surface.logical_triangles==sample.mesh.logical_triangles,"1280 counts")
        report.high_resolution.append(sample)
    check(lab.command("mode","auto") and lab.command("reset"),"district photo")
    await wait_frames()
    root.get_texture().get_image().save_png(destination.path_join("district-auto.png"))
    check(lab.command("resolution",640) and lab.command("reset"),"restore test resolution")
    var close_start:=w.snapshot()
    await lab.run_series(false,4,2)
    check(lab.latest.complete and lab.latest.route=="close" and lab.latest.blocks.size()==6,"near trial")
    check(w.snapshot()==close_start,"restore close view")
    lab.ui.write_result(destination.path_join("close.json"))
    lab.ui.dialog.hide()
    var trial := lab.latest.duplicate(true)
    lab.run_series(false,4,3)
    check(lab.busy and not lab.command("scene",1) and lab.command("stop"),"lock and stop")
    await wait_frames(3)
    check(not lab.busy and lab.latest==trial,"cancel preserves report")
    check(lab.ui.rail.get_global_rect().end.x<=root.get_visible_rect().size.x,"panel fits")
    var output := FileAccess.open(destination.path_join("smoke.json"),FileAccess.WRITE)
    output.store_string(JSON.stringify(report,"  "))
    output.close()
    var failed: bool = not report.failures.is_empty()
    print("LIE2 VULKAN ", "FAIL" if failed else "PASS")
    lab.queue_free()
    await process_frame
    await process_frame
    quit(1 if failed else 0)
