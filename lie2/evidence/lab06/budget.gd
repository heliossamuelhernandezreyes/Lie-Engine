extends SceneTree
const Demo=preload("res://lab.gd")
var lab:=Demo.new()
func _initialize():
    call_deferred("run")
func run():
    process_frame.connect(func():RenderingServer.frame_post_draw.emit())
    root.add_child(lab)
    lab.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    for i in 5:
        await process_frame
    var w=lab.world
    var output:={"scope":"Headless scene graph. District, 40 camera poses after 12 warm-up steps. Assigned light-pass geometry before culling. Excludes floor. Independent of GPU, elapsed time and mobile performance.","control_triangles":120000,"groups":40,"samples":[]}
    # Count distinct transforms retained for the district only. The numbers
    # describe affine transform payload, not driver overhead or process memory.
    var unique:={}
    var district_total:=0
    for panel in w.layouts[3].panels:
        for mm in panel.proxies:
            unique[mm.get_instance_id()]=mm.instance_count
            district_total+=mm.instance_count
    var shared=unique.values().reduce(func(a,b):return a+b)
    output.caster_cache={"distinct_multimeshes":unique.size(),"unshared_transforms":district_total,
        "shared_transforms":shared,"bytes_per_transform":48,"shared_transform_payload":shared*48}
    print("CACHE ",output.caster_cache)
    assert(unique.size()==9 and district_total==11540)
    for width in [640,960,1280]:
        lab.command("resolution",width)
        for route in ["overview","close"]:
            lab.command("route",route)
            w.home()
            w.set_light(59)
            var base=w.snapshot()
            for image_height in ([400] if width==640 else ([600] if width==960 else [525,800])):
                w.screen_height=image_height
                var values=[]
                var details=[]
                for j in range(-12,40):
                    Demo.Routes.apply(w,Demo.Routes.pose(3,route,j,40,base),j==-12)
                    if j>=0:
                        values.append(w.shadow_budget)
                        details.append(Array(w.shadow_lods))
                var total=values.reduce(func(a,b):return a+b)
                var row={"width":width,"visible_height":image_height,"route":route,"first_tiers":details[0],"start":values[0],"minimum":values.min(),"maximum":values.max(),"mean":total/40.0,"reduction_pct":100.0*(1.0-total/4800000.0)}
                print("BUDGET ",row)
                output.samples.append(row)
    var out=FileAccess.open(OS.get_environment("LIE2_EVIDENCE").path_join("budgets.json"),FileAccess.WRITE)
    out.store_string(JSON.stringify(output,"  ")+"\n")
    out.close()
    lab.command("fit")
    lab.command("route","overview")
    await lab.endurance(100000,15)
    print("15 BINS complete=",lab.latest.complete," count=",lab.latest.blocks.size()," dialog size=",lab.ui.dialog.size)
    lab.ui.write_result(OS.get_environment("LIE2_EVIDENCE").path_join("bins15.json"))
    lab.queue_free()
    await process_frame
    quit()
