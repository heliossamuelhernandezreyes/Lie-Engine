# Validate state changes and serialization on a headless host. Any times from
# this test belong to the dummy driver. Never use these to estimate FPS.
extends SceneTree
const Demo = preload("res://lab.gd")
var lab := Demo.new()
var failures := 0
func _initialize() -> void:
    call_deferred("run")

func verify(ok: bool, label: String) -> void:
    if not ok:
        failures+=1
        printerr("Report failure / "+label)

func run() -> void:
    lab.start_pixel=false
    root.add_child(lab)
    if DisplayServer.get_name()=="headless":
        process_frame.connect(func(): RenderingServer.frame_post_draw.emit())
    lab.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    if not lab.ready_for_input:
        printerr(lab.world.bank.fault)
        quit(1)
        return
    verify(DisplayServer.get_name()=="headless","headless test only")
    for method in ["wall","auto","cube"]:
        var mat: ShaderMaterial = lab.world.wall_mesh.surface_get_material(0) if method=="wall" else lab.world.bank.materials[method]
        var uniforms:=mat.shader.get_shader_uniform_list().size()
        verify(uniforms=={"wall":13,"auto":8,"cube":4}[method],"shader parse")
        print("Uniforms ",method," ",uniforms)
    for test in [["matrix",3,"close",7],["matrix",0,"macro",6],["pair",1,"edge",1],["all",2,"overview",3],["pair",2,"fixed",4],["pair",3,"close",2]]:
        verify(lab.command("scene",test[1]) and lab.command("variant",test[3]) and lab.command("route",test[2]),"choice")
        verify(lab.command("light",59),"lamp")
        var saved:=lab.world.snapshot()
        await lab.run_series(test[0]=="all",3,2,test[0]=="matrix")
        verify(saved==lab.world.snapshot(),"restore")
        verify(lab.latest.complete and lab.latest.plan==test[0],"plan")
        var txt:=Demo.Bench.describe(lab.latest)
        verify(txt.length()<1800 and txt.contains("GPU"),"portable report")
        print("Report ",test," ",lab.latest.blocks.size()," blocks, length ",txt.length()," / ",lab.ui.dialog.size)
        if test[0]=="matrix":
            # Separate in-memory fixture exercises formatting when GPU times are available.
            var fixture: Dictionary=lab.latest.duplicate(true)
            for id in fixture.orders[0]:
                fixture.summary[0][id].gpu={"n":6,"p50_ms":20.0 if id=="auto" else 15.0,"p95_ms":30.0}
            var formatted:=Demo.Bench.describe(fixture)
            verify(formatted.contains("-25.0%") and formatted.contains("Menor mediana"),"change formatting")
        var destination := OS.get_environment("LIE2_REPORT_TEST")
        if destination:
            lab.ui.write_result(destination.path_join("%s-%s-%d.json"%[test[0],test[2],test[1]]))
        lab.ui.dialog.hide()
    var previous:=lab.latest
    lab.run_series(false,3,2,true)
    verify(lab.busy and not lab.command("variant",1) and lab.command("stop"),"cancel")
    for i in 5:
        await process_frame
    verify(not lab.busy and lab.latest==previous,"preserve last complete")
    lab.queue_free()
    await process_frame
    print("REPORT FAILURES ",failures)
    quit(1 if failures else 0)
