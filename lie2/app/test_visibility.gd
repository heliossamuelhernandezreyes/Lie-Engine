# Compare actual scene colour after each mode has settled. The camera-only
# negative control deliberately drops off-camera shadow sources, test only.
extends SceneTree
const Demo=preload("res://lab.gd")
var lab:=Demo.new()
var dir:=OS.get_environment("LIE2_EVIDENCE")
var rows:=[]
var errors:=0
var wrong:=0

func _initialize() -> void:
    call_deferred("run")

func frames(n:int) -> void:
    for _i in n:
        await RenderingServer.frame_post_draw

func sample() -> Dictionary:
    var vp:=lab.view
    return {"visible":vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
        "shadow":vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME),
        "calls":vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)}

func run() -> void:
    if dir.is_empty() or RenderingServer.get_rendering_device()==null:
        quit(2)
        return
    root.add_child(lab)
    lab.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    await frames(5)
    var w:=lab.world
    if not lab.ready_for_input or lab.display_info.image[1]<800:
        printerr("Need full raster, got ",lab.display_info)
        quit(2)
        return
    var cases:=[[1280,"close",59,1],[960,"close",59,4],[640,"close",59,4],
        [1280,"overview",59,5],[960,"overview",59,5],[640,"overview",59,5],
        [960,"close",-120,5],[960,"close",0,5],[640,"close",165,5]]
    for spec in cases:
        lab.command("resolution",spec[0])
        lab.command("route",spec[1])
        lab.command("light",spec[2])
        var base:=w.snapshot()
        for i in range(-12,40):
            w.shadow_experiment("pixel")
            var pose:=Demo.Routes.pose(3,spec[1],i,40,base)
            Demo.Routes.apply(w,pose,i==-12)
            if i<0 or i%spec[3]!=0:
                continue
            await frames(2)
            var before:=sample()
            var ref:=lab.view.get_texture().get_image()
            var full:=w.shadow_budget
            w.shadow_experiment("sector")
            w.update_view()
            await frames(2)
            var after:=sample()
            var cropped:=lab.view.get_texture().get_image()
            var same:=ref.get_data()==cropped.get_data()
            var row:={"step":i,"case":spec,"full":full,"cut":w.coverage.triangles,"remaining":w.coverage.active,
                "before":before,"after":after,"identical":same}
            if not same or after.shadow>before.shadow or before.visible!=after.visible or before.visible<=2 or before.shadow<=2 or w.coverage.triangles>full:
                if errors<2:
                    ref.save_png(dir.path_join("failure-%d-before.png"%errors))
                    cropped.save_png(dir.path_join("failure-%d-after.png"%errors))
                errors+=1
                printerr("VISIBILITY FAIL ",JSON.stringify(row))
            if before.shadow>0:
                w.shadow_experiment("pixel")
                var frustum:=w.camera.get_frustum()
                for j in w.groups.size():
                    var panel:Dictionary=w.groups[j].panel
                    w.casters[j].visible=Demo.World.ShadowSectors.mask_for(frustum,panel.frame,false)!=0
                await frames(2)
                var naive:=lab.view.get_texture().get_image()
                w.restore_casters()
                var match_eye:=ref.get_data()==naive.get_data()
                row.camera_only_identical=match_eye
                if not match_eye:
                    if wrong==0:
                        ref.save_png(dir.path_join("reference.png"))
                        cropped.save_png(dir.path_join("sectors.png"))
                        naive.save_png(dir.path_join("camera-only.png"))
                    wrong+=1
            rows.append(row)
        print("VISIBILITY ",spec," count ",rows.size()," errors ",errors," camera-only differences ",wrong)
    var file:=FileAccess.open(dir.path_join("visibility.json"),FileAccess.WRITE)
    file.store_string(JSON.stringify({"cases":rows,"errors":errors,"eye_differences":wrong,"extra_instances":w.coverage.cached_instances},"  "))
    file.close()
    w.shadow_experiment("pixel")
    lab.queue_free()
    await process_frame
    print("VISIBILITY END ",errors)
    var near_reduction:=0
    for item in rows:
        if item.case==cases[0]:
            near_reduction+=item.before.shadow-item.after.shadow
    quit(0 if rows.size()==108 and errors==0 and wrong>0 and near_reduction>0 else 1)
