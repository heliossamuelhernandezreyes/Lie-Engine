extends RefCounted
# Android-only Java classes are looked up dynamically so desktop, headless
# exports and the lab's graphics tests use the same project.
var bridge
var activity
var pending:=false

func connect_android() -> bool:
    if OS.get_name()!="Android" or not Engine.has_singleton("AndroidRuntime") or not Engine.has_singleton("JavaClassWrapper"):
        return false
    if bridge==null:
        bridge=Engine.get_singleton("JavaClassWrapper").wrap("org.lieengine.lab.LieDownloads")
    activity=Engine.get_singleton("AndroidRuntime").getActivity()
    return bridge!=null and activity!=null

func publish(path:String,name:String) -> Dictionary:
    if not connect_android():
        return {}
    var value=bridge.publish(activity,ProjectSettings.globalize_path(path),name)
    if value is String and value.begins_with("content://"):
        var lines:PackedStringArray=value.split("\n",false,1)
        if lines.size()==2:
            return {"uri":lines[0],"name":lines[1]}
    return {}

func share(path:String,uri:String) -> bool:
    if not connect_android():
        return false
    # JavaClassWrapper can expose the JNI boolean as an integer on Android.
    var opened=bridge.share(activity,uri,ProjectSettings.globalize_path(path))
    return (opened is bool and opened) or (opened is int and opened!=0)

func choose(path:String,name:String) -> bool:
    if pending or not connect_android():
        return false
    pending=true
    bridge.saveAs(activity,ProjectSettings.globalize_path(path),name)
    return true

func status() -> String:
    if bridge==null:
        return ""
    var value=bridge.poll()
    if value is String and not value.is_empty():
        pending=false
        return value
    return ""
