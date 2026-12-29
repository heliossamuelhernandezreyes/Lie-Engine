# Headless validates only state, geometry and serialization. GPU gates run on
# an actual Vulkan device with capture, without replacing the draw callback.
extends SceneTree
const Demo=preload("res://lab.gd")
const Proof=preload("res://smoke.gd")
const LOD=Demo.World.PixelLOD
var lab:=Demo.new()
var folder:=OS.get_environment("LIE2_EVIDENCE")
var gpu:=false
var report:={"failures":[],"views":[],"counts":[]}
func _initialize() -> void:
    call_deferred("run")

func check(ok:bool, label:String) -> void:
    if not ok:
        printerr("Pixel failure / ",label)
        report.failures.append(label)

func wait_draw(count:int=3) -> void:
    for i in count:
        await RenderingServer.frame_post_draw

func verify_geometry(scene:int) -> void:
    var w=lab.world
    check(lab.command("scene",scene) and lab.command("variant",11),"activate")
    var counts:=[0,0,0]
    for panel in w.layouts[scene].panels:
        var im:Image=panel.cells
        for tier in 3:
            var hits:=PackedInt32Array()
            hits.resize(im.get_width()*im.get_height())
            var boxes:=LOD.rectangles(im,tier)
            check(panel.proxies[tier].instance_count==boxes.size(),"shadow resource")
            for rect in boxes:
                for x in range(rect.position.x,rect.end.x):
                    for y in range(rect.position.y,rect.end.y):
                        hits[y*im.get_width()+x]+=1
            counts[tier]+=boxes.size()
            for x in im.get_width():
                for y in im.get_height():
                    check(hits[y*im.get_width()+x]==int(im.get_pixel(x,y).r>0),"window and occupancy")
    check(counts==[[],[200,10,1],[1000,142,12],[10000,1420,120]][scene],"tier budgets")
    report.counts.append(counts)
    var shader:ShaderMaterial=w.groups[0].node.material_override
    check(shader.shader.get_shader_uniform_list().size()==14,"pixel shader")
    check(shader.get_shader_parameter("pigment")==w.bank.materials.auto.get_shader_parameter("pigment"),"shared material")
    for width in Demo.WIDTHS:
        lab.command("resolution",width)
        for route in ["overview","close"]:
            lab.command("route",route)
            var base:Dictionary=w.snapshot()
            var last_budget:=0
            for j in 40:
                Demo.Routes.apply(w,Demo.Routes.pose(scene,route,j,40,base),j==0)
                var total:=0
                for node in w.casters:
                    total+=node.multimesh.instance_count*12
                check(w.shadow_budget==total and total>=counts[2]*12 and total<=counts[0]*12,"budget accounting")
                check(w.casters.size()==w.groups.size(),"caster groups")
                last_budget=total
                w.update_view()
                check(w.shadow_budget==last_budget,"stable pose")

func capture(bits:int,ground:bool,label:String) -> Image:
    check(lab.command("variant",bits),"mode")
    lab.world.stage_floor.visible=ground
    await wait_draw()
    var frame:=lab.view.get_texture().get_image()
    check(frame.save_png(folder.path_join(label+".png"))==OK,"write frame")
    return frame

func compare_view(scene:int, route:String, width:int, angle:int, ground:bool) -> void:
    lab.command("scene",scene)
    lab.command("resolution",width)
    lab.command("route",route)
    lab.command("light",angle)
    var s:="lod-%s-%s-%d-%d-%d" % [scene,route,width,angle,int(ground)]
    var auto:=await capture(0,ground,s+"-auto")
    var normal:=await capture(3,ground,s+"-simple")
    var px:=await capture(11,ground,s+"-pixel")
    var a:=Proof.compare(auto,px)
    var b:=Proof.compare(normal,px)
    var record:={"case":s,"auto":a,"simple":b,"tiers":Array(lab.world.shadow_lods),"logical_shadow":lab.world.shadow_budget,
        "shadow":lab.view.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
        "visible":lab.view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)}
    report.views.append(record)
    print("PIXEL VIEW ",JSON.stringify(record))
    check(a.coverage>5000 and a.mean_rgb>0.06 and a.iou>0.97 and a.mae_rgb<0.06,"image vs Auto "+s)
    check(b.iou>0.98 and b.mae_rgb<0.035,"image vs P+S "+s)
    check(record.visible>0 and record.shadow>0,"nonempty passes")
    lab.world.stage_floor.visible=true

func run() -> void:
    gpu=DisplayServer.get_name()!="headless"
    if not gpu:
        process_frame.connect(func():RenderingServer.frame_post_draw.emit())
    else:
        check(RenderingServer.get_rendering_device()!=null,"Vulkan device")
    root.add_child(lab)
    lab.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    await wait_draw(6)
    var w:=lab.world
    check(lab.ready_for_input and w.scenario==3 and w.mask()==11 and lab.fit_screen,"pixel boot")
    check(lab.ui.progress.text==lab.hint() and lab.hint().contains("LOD píxel"),"boot hint")
    check(lab.view.size==LOD.raster(Vector2i(lab.display_info.image[0],lab.display_info.image[1])),"auto display fit")
    check(LOD.raster(Vector2i(820,512))==Vector2i(816,510) and LOD.raster(Vector2i(2712,1220))==Vector2i(1280,800),"raster")
    check(LOD.window_pixels(Vector2(840,525),Vector2(1280,720),Vector2i(2048,1152))==Vector2i(1344,840),"canvas stretch")
    check(LOD.window_pixels(Vector2(840,525),Vector2(1280,720),Vector2i(1280,720))==Vector2i(840,525),"unit scale")
    check(LOD.window_pixels(Vector2(848,530),Vector2(1600,720),Vector2i(2400,1080))==Vector2i(1272,795),"wide display")
    check(LOD.visible_height(Vector2i(1800,1000),Vector2i(640,400))==400,"resolution limit")
    check(LOD.level(8.5,2)==2 and LOD.level(7.5,1)==1 and LOD.level(9.1,2)==1,"far hysteresis")
    check(LOD.level(23,0)==0 and LOD.level(25,1)==1 and LOD.level(27,1)==0,"near hysteresis")
    report.display=lab.display_info
    report.renderer=RenderingServer.get_current_rendering_method()
    report.gpu=RenderingServer.get_video_adapter_name()
    report.real_render=gpu
    print("DISPLAY ",report.display,"  ",lab.view.size)
    if gpu:
        root.get_texture().get_image().save_png(folder.path_join("pixel-interface.png"))
        if OS.get_environment("LIE2_LARGE_VIEW")=="1":
            check(lab.view.size==Vector2i(1280,800) and lab.display_info.effective_height==800 and lab.display_info.image==[1344,840],"full density viewport")
    for scene in [1,2,3]:
        verify_geometry(scene)
    check(w.caster_templates.size()==4,"four unique occupancy templates")
    check(w.layouts[3].panels[0].proxies[0]==w.layouts[2].panels[0].proxies[0],"templates shared across buildings")
    check(w.layouts[3].panels[0].pixel_material!=w.layouts[2].panels[0].pixel_material,"separate cell styles")
    check(lab.command("scene",0) and w.mode=="auto" and not lab.command("variant",11),"single brick bypass")
    check(lab.command("scene",3) and w.mask()==11,"pixel preference")
    if gpu:
        for selection in [[3,"overview",640,59,false],[3,"overview",1280,59,false],[2,"close",960,95,false],[1,"edge",640,-38,false],[3,"overview",640,15,true],[3,"close",1280,59,true],[2,"overview",640,120,true]]:
            await compare_view.callv(selection)
    lab.command("variant",11)
    lab.command("scene",3)
    lab.command("resolution",640)
    lab.command("light",59)
    for config in [["overview",640],["close",640],["overview",1280],["close",1280]]:
        var route:String=config[0]
        var tag:=route+("-1280" if config[1]==1280 else "")
        lab.command("resolution",config[1])
        lab.command("route",route)
        var old:=w.snapshot()
        await lab.run_series(false,8,5)
        check(old==w.snapshot(),"return to original LOD")
        check(lab.latest.blocks.size()==6 and lab.latest.complete,"six blocks")
        for block in lab.latest.blocks:
            check(block.camera==lab.latest.blocks[0].camera,"identical trajectory")
        lab.ui.write_result(folder.path_join("pixel-"+tag+".json"))
        await wait_draw()
        if gpu:
            root.get_texture().get_image().save_png(folder.path_join("pixel-results-"+tag+".png"))
        lab.ui.dialog.hide()
    var last:=lab.latest
    lab.run_series(false,8,5)
    check(lab.busy and lab.command("stop"),"cancel")
    await wait_draw(4)
    check(not lab.busy and lab.latest==last,"retain previous result")
    check(lab.command("fit") and lab.fit_screen,"fit again")
    var before:=w.snapshot()
    var h:=Demo.Bench.Endurance.new()
    h.add(25000,0.0)
    h.add(25001,1.27)
    var rec:=h.record(1,{})
    check(rec.frame_p95_ms==25.1 and rec.over_25_ms==1 and rec.gpu_n==1 and rec.gpu_p50_ms==1.3,"histogram")
    await lab.endurance(1500000 if gpu else 100000,2)
    check(lab.latest.plan=="endurance" and lab.latest.test_duration and lab.latest.blocks.size()==2 and lab.latest.measured>0,"short endurance")
    check(w.snapshot()==before,"restore after endurance")
    if lab.latest.plan=="endurance":
        lab.ui.write_result(folder.path_join("pixel-endurance.json"))
        await wait_draw()
        if gpu:
            root.get_texture().get_image().save_png(folder.path_join("pixel-sustained.png"))
        lab.ui.dialog.hide()
    last=lab.latest
    check(lab.command("endurance") and lab.busy and lab.command("stop"),"stop endurance")
    await wait_draw(4)
    check(not lab.busy and lab.latest==last and w.snapshot()==before,"retain on stop")
    if folder:
        var out:=FileAccess.open(folder.path_join("pixels.json"),FileAccess.WRITE)
        out.store_string(JSON.stringify(report,"  "))
        out.close()
    lab.queue_free()
    await process_frame
    print("PIXEL TEST failures ",report.failures.size())
    quit(0 if report.failures.is_empty() else 1)
