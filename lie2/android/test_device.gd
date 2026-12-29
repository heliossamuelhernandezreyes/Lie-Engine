extends Node
const Handoff=preload("res://downloads.gd")
func _ready() -> void:
    var handoff=Handoff.new()
    var zip=ZIPPacker.new()
    var path="user://probe.zip"
    assert(zip.open(path)==OK)
    for name in ["RESUMEN.txt","manifest.json"]:
        assert(zip.start_file(name)==OK)
        var body:="Prueba Android · Lie Engine" if name.ends_with("txt") else '{"test":"zip"}'
        assert(zip.write_file(body.to_utf8_buffer())==OK)
        assert(zip.close_file()==OK)
    assert(zip.close()==OK)
    print("LIE_BRIDGE_TEST ",OS.get_name()," ",handoff.connect_android())
    assert(handoff.publish("user://absent.zip","LIE-empty.zip").is_empty())
    var saved=handoff.publish(path,"LIE-Android-Probe.zip")
    print("LIE_DOWNLOAD ",saved)
    if saved.has("uri"):
        print("LIE_PROBE_OK")
        await get_tree().create_timer(0.5).timeout
        print("LIE_SHARE_CHOOSER ",handoff.share(path,saved.uri))
