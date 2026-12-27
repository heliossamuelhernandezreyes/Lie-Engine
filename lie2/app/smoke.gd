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
    if not lab.ready_for_input:
        printerr(lab.world.bank.fault)
        quit(1)
        return
    await wait_frames(7)
    root.get_texture().get_image().save_png(destination.path_join("interface.png"))
    var w := lab.world
    for pose in [[27,17,0.26,-38],[79,-15,0.24,80],[153,42,0.31,-60],[-34,24,0.157,25]]:
        w.yaw = pose[0]
        w.pitch = pose[1]
        w.distance = pose[2]
        w.set_light(pose[3])
        var row := {"pose":pose}
        var stem := "view"+str(report.views.size())
        check(w.set_method("source"),"original")
        var ref := await capture(stem+"-source")
        for method in ["surface","mesh"]:
            check(w.set_method(method),method)
            var test := await capture(stem+"-"+method)
            row[method] = compare(ref,test)
            check(row[method].iou>0.95 and row[method].mean_rgb>0.08 and row[method].mae_rgb<0.12,stem+" "+method)
        print("IMAGE ",JSON.stringify(row))
        report.views.append(row)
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
        state.difference = compare(other,s)
        print("SCENE ",JSON.stringify(state))
        report.scenes.append(state)
    var output := FileAccess.open(destination.path_join("smoke.json"),FileAccess.WRITE)
    output.store_string(JSON.stringify(report,"  "))
    output.close()
    var failed: bool = not report.failures.is_empty()
    print("LIE2 VULKAN ", "FAIL" if failed else "PASS")
    lab.queue_free()
    await process_frame
    await process_frame
    quit(1 if failed else 0)
