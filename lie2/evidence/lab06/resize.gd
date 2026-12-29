extends SceneTree
const Demo=preload("res://lab.gd")
var lab:=Demo.new()
var w:=Window.new()
var failures:=0
func _initialize()->void:
    call_deferred("run")
func run():
    root.gui_embed_subwindows=true
    w.content_scale_mode=Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
    w.content_scale_aspect=Window.CONTENT_SCALE_ASPECT_EXPAND
    w.content_scale_size=Vector2i(1280,720)
    w.size=Vector2i(1280,720)
    root.add_child(w)
    w.add_child(lab)
    lab.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    process_frame.connect(func():RenderingServer.frame_post_draw.emit())
    var output=[]
    # Use a conservative 16:10 fit inside rounded screen bounds.
    # 1437 x 898 becomes 1436 x 897 after flooring width and height.
    for pair in [[1280,720,840,525],[2048,1152,1344,840],[2400,1080,1272,795],[2712,1220,1436,897],[1920,1080,1260,787],[3840,2160,2520,1575],[1280,720,840,525]]:
        w.size=Vector2i(pair[0],pair[1])
        for i in 6: await process_frame
        var d=lab.display_info
        var record={"window":d.window,"canvas":[lab.ui.size.x,lab.ui.size.y],"stage":[lab.ui.stage.size.x,lab.ui.stage.size.y],"physical":d.image,"render":[lab.view.size.x,lab.view.size.y],"height":d.effective_height}
        output.append(record)
        print(record)
        if d.window!=[pair[0],pair[1]] or d.image!=[pair[2],pair[3]] or d.effective_height!=mini(lab.view.size.y,d.image[1]):
            failures+=1
    w.size=Vector2i(2048,1152)
    for i in 6: await process_frame
    lab.command("resolution",640)
    if lab.world.screen_height!=840 or lab.display_info.effective_height!=400 or lab.view.size!=Vector2i(640,400):
        failures+=1
    lab.command("fit")
    if lab.world.screen_height!=840 or lab.display_info.effective_height!=800 or lab.view.size!=Vector2i(1280,800):
        failures+=1
    var out=FileAccess.open(OS.get_environment("LIE2_EVIDENCE").path_join("screens.json"),FileAccess.WRITE)
    out.store_string(JSON.stringify({"scope":"Godot headless embedded Window, expand mode. Synthetic display resolutions for layout checks, not phone data.","samples":output,"failures":failures},"  ")+"\n")
    out.close()
    w.queue_free()
    await process_frame
    print("WINDOW FAILURES ",failures)
    quit(failures)
