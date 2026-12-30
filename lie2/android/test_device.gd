extends Node
const Handoff=preload("res://downloads.gd")

func record(note:String) -> void:
    print(note)
    var mode:=FileAccess.READ_WRITE if FileAccess.file_exists("user://stage.txt") else FileAccess.WRITE
    var file=FileAccess.open("user://stage.txt",mode)
    if file:
        file.seek_end()
        file.store_line(note)
        file.close()

func _ready() -> void:
    record("LIE_START "+OS.get_name()+" "+ProjectSettings.globalize_path("user://probe.zip"))
    await get_tree().create_timer(1.0).timeout
    var handoff=Handoff.new()
    var zip=ZIPPacker.new()
    var path="user://probe.zip"
    if zip.open(path)!=OK:
        record("LIE_FAIL open")
        return
    for name in ["RESUMEN.txt","manifest.json"]:
        var body:="Prueba Android · Lie Engine" if name.ends_with("txt") else '{"test":"zip"}'
        if zip.start_file(name)!=OK or zip.write_file(body.to_utf8_buffer())!=OK or zip.close_file()!=OK:
            record("LIE_FAIL entry")
            return
    if zip.close()!=OK:
        record("LIE_FAIL close")
        return
    record("LIE_JAVA "+str(Engine.has_singleton("JavaClassWrapper"))+" runtime "+str(Engine.has_singleton("AndroidRuntime")))
    record("LIE_BRIDGE_TEST "+str(handoff.connect_android()))
    if not handoff.publish("user://absent.zip","LIE-empty.zip").is_empty():
        record("LIE_FAIL absent file")
        return
    var saved=handoff.publish(path,"LIE-Android-Probe.zip")
    record("LIE_DOWNLOAD "+str(saved))
    if saved.has("uri"):
        record("LIE_PROBE_OK")
        await get_tree().create_timer(0.5).timeout
        record("LIE_SHARE_CHOOSER "+str(handoff.share(path,saved.uri)))
    else:
        record("LIE_FAIL publish")
