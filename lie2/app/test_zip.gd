# Run only with a disposable data profile. Headless frame intervals do not
# represent performance. Graphical runs render a shortened suite via Vulkan.
extends SceneTree
const Demo=preload("res://lab.gd")
const Zip=Demo.Reports
var lab:=Demo.new()
var failures:=0
var folder:=OS.get_environment("LIE2_EVIDENCE")
var visual:=false

func _initialize() -> void:
    call_deferred("run")

func check(ok:bool,note:String) -> void:
    if not ok:
        printerr("ZIP FAILURE ",note)
        failures+=1

func wait_for(count:int) -> void:
    for i in count:
        await RenderingServer.frame_post_draw

func check_policy() -> void:
    var a:=Demo.Adaptive.new()
    var width:=1280
    for i in 47:
        width=a.step(width,1280,21.0,16.0)
    check(width==1280,"no drop on isolated window")
    check(a.step(width,1280,21.0,16.0)==960,"drop after sustained pressure")
    width=960
    for i in 72:
        width=a.step(width,1280,23.0,18.0)
    check(width==960,"no change during cool-down")
    for i in 48:
        width=a.step(width,1280,22.0,17.0)
    check(width==640,"lower bound")
    for i in 192:
        width=a.step(width,960,16.67,5.0)
    check(width==960,"recover after five clean windows")
    for i in 240:
        width=a.step(width,960,16.7,4.0)
    check(width==960 and a.limit(1120)==960 and a.limit(560)==560,"respect screen cap")
    a.reset()
    for i in 96:
        width=a.step(width,1280,28.0,6.0)
    check(width==960,"CPU-limited frames")
    for i in 48:
        width=a.step(width,1280,22.0,0.0)
    check(width==640,"missing GPU timer fallback")
    a.reset()
    for i in 120:
        width=a.step(width,1280,16.5,10.5)
    check(width==640,"insufficient headroom")
    for i in 48:
        width=a.step(width,1280,300.0,3.0)
    check(width==640,"ignore pauses")

func run() -> void:
    check_policy()
    if folder.is_empty():
        printerr("Set LIE2_EVIDENCE to an empty output directory")
        quit(2)
        return
    visual=DisplayServer.get_name()!="headless"
    if not visual:
        process_frame.connect(func():RenderingServer.frame_post_draw.emit())
    root.add_child(lab)
    lab.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    await wait_for(5)
    check(lab.ready_for_input,"startup")
    if visual:
        check(RenderingServer.get_rendering_device()!=null,"real render")
        root.get_texture().get_image().save_png(folder.path_join("inicio.png"))
    lab.ui.more(lab.METHODS.size()+3)
    check(lab.adaptive and lab.world.use_sectors and lab.world.coverage.active==40,"live sectors in broad view")
    check(lab.world.coverage.cached_instances==6616,"same split on CPU and GPU")
    lab.command("route","close")
    check(lab.world.coverage.active<40 and lab.world.cropped,"preview crop")
    lab.command("light",-120)
    check(lab.world.coverage.active>0,"light updates preview")
    lab.command("route","overview")
    check(not lab.world.cropped and lab.world.casters.all(func(c): return c.visible),"restore all in overview")
    var kept:=lab.view.size
    lab.automate(4,3)
    await wait_for(3)
    check(not lab.adaptive and not lab.world.use_sectors and lab.view.size.x==1280,"lock reference")
    lab.command("stop")
    await wait_for(4)
    check(lab.adaptive and lab.world.use_sectors and lab.view.size==kept,"restore preview on cancellation")
    lab.command("scene",1)
    check(lab.adaptive and not lab.world.use_sectors,"no sectors on individual wall")
    lab.command("route","edge")
    lab.command("resolution",960)
    check(not lab.adaptive,"fixed button exits adaptive mode")
    lab.command("light",-33)
    lab.command("spin")
    var saved:=lab.world.snapshot()
    var original_latest:=lab.latest
    if visual:
        await lab.automate(4,3)
    else:
        check(lab.command("bundle"),"button launches standard plan")
        check(lab.busy and lab.bundling and not lab.command("bundle"),"no concurrent start")
        while lab.busy:
            await RenderingServer.frame_post_draw
    check(lab.world.snapshot()==saved and lab.route=="edge" and lab.view.size.x==960 and lab.spinning and not lab.fit_screen,"restore controls")
    check(lab.world.key.shadow_enabled and not lab.world.use_sectors,"no experiment state after run")
    check(lab.latest==original_latest,"keep manual results")
    check(not lab.busy and not lab.bundling and lab.archive.get("count")==6,"single automatic archive")
    check(lab.ui.zip_dialog.visible and not lab.ui.dialog.visible,"one final dialog")
    if lab.archive.is_empty():
        printerr("ZIP FAILURE missing archive")
        quit(1)
        return
    var first:=lab.archive.duplicate(true)
    check(Zip.recover()==first and Zip.valid(first),"reload private archive")
    check(Zip.copy_to(first,folder.path_join("automatic.zip")),"external ZIP")
    check(not Zip.copy_to(first,folder.path_join("missing/none.zip")),"missing path failure")
    check(Zip.create([],true).is_empty(),"reject incomplete")
    await wait_for(3)
    if visual:
        root.get_texture().get_image().save_png(folder.path_join("archivo.png"))
    check(lab.ui.folder_button.size.y>=48,"save touch height")
    lab.ui.zip_dialog.hide()
    # Exercise only the dialog layout for a published file on a desktop.
    lab.archive.uri="content://test/layout-only"
    lab.archive.public_name=lab.archive.name
    lab.ui.present_zip()
    await wait_for(3)
    check(lab.ui.share_button.visible and lab.ui.share_button.size.y>=48,"share touch height")
    check(lab.ui.zip_dialog.dialog_text.contains("Guardado en Descargas"),"published layout")
    if visual:
        root.get_texture().get_image().save_png(folder.path_join("compartir-layout.png"))
    lab.ui.zip_dialog.hide()
    lab.archive=first.duplicate(true)
    lab.command("spin")
    lab.command("fit")
    var state:=lab.world.snapshot()
    lab.automate(4,3)
    await wait_for(9)
    check(lab.world.use_sectors,"cancel during sectors")
    check(lab.command("stop"),"cancel")
    await wait_for(5)
    check(Zip.recover()==first and lab.archive==first and not lab.busy and lab.fit_screen and lab.world.snapshot()==state,"cancel retains complete ZIP")
    check(lab.world.key.shadow_enabled and not lab.world.use_sectors,"sector mode reset")
    lab.automate(4,3)
    await wait_for(17)
    check(not lab.world.key.shadow_enabled,"control mode")
    lab.command("stop")
    await wait_for(5)
    check(lab.world.key.shadow_enabled and not lab.world.use_sectors and lab.archive==first and lab.world.snapshot()==state,"cancel control restores shadows")
    check(lab.command("archive"),"reopen")
    lab.ui.zip_dialog.hide()
    lab.command("scene",3)
    lab.command("variant",11)
    lab.command("route","overview")
    await lab.run_series(false,4,3)
    lab.ui.dialog.hide()
    lab.export_individual()
    check(lab.archive.kind=="manual" and Zip.copy_to(lab.archive,folder.path_join("single.zip")),"individual ZIP")
    lab.ui.zip_dialog.hide()
    await lab.endurance(1800000 if visual else 180000,2)
    lab.ui.dialog.hide()
    lab.export_individual()
    check(lab.latest.plan=="endurance" and Zip.copy_to(lab.archive,folder.path_join("endurance.zip")),"endurance ZIP")
    check(Zip.recover()==lab.archive and Zip.valid(first),"later test left original untouched")
    lab.ui.zip_dialog.hide()
    lab.queue_free()
    await process_frame
    print("ZIP TEST failures ",failures)
    quit(0 if failures==0 else 1)
