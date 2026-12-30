extends RefCounted
const Bench=preload("res://bench.gd")
const ROOT:="user://lie-zip"
const INDEX:="user://lie-zip/latest.cfg"
const PLAN:=[[1280,"overview"],[1280,"close"],[960,"close"],[960,"overview"],[640,"overview"],[640,"close"]]
const MODES:=["pixel","sector","off","off","sector","pixel"]
const STEPS:=40
const WARMUP:=12

static func matches(r:Dictionary,idx:int,count:int,warm:int) -> bool:
    if not r.get("complete",false) or r.get("plan")!="visibility" or r.get("schema")!="lie2-lab/7" or r.target!=11 or idx<0 or idx>=PLAN.size():
        return false
    var spec:Array=PLAN[idx]
    if r.route!=spec[1] or r.size!=[spec[0],spec[0]*5/8] or r.orders!=[MODES] or r.measured!=count or r.warmup!=warm:
        return false
    if r.blocks.size()!=6 or r.summary.size()!=1 or r.summary[0].count!=10000:
        return false
    for i in 6:
        var row:Dictionary=r.blocks[i]
        if row.scenario!=3 or row.mode!=MODES[i] or row.start.light!=59 or row.camera!=r.blocks[0].camera or row.camera.size()!=count or row.frame_ms.size()!=count:
            return false
        if row.casts_shadows!=(row.mode!="off") or row.sector_selection!=(row.mode=="sector"):
            return false
        if row.shadow_budget!=r.blocks[0].shadow_budget or row.shadow_tiers!=r.blocks[0].shadow_tiers:
            return false
        if row.candidate_triangles.size()!=count or row.active_walls.size()!=count or row.selector_us.size()!=count:
            return false
        for j in count:
            var n:int=row.candidate_triangles[j]
            if n<0 or n>row.shadow_budget[j] or (row.mode=="off" and n!=0) or (row.mode=="pixel" and n!=row.shadow_budget[j]):
                return false
    return r.blocks[1].candidate_triangles==r.blocks[4].candidate_triangles and r.blocks[1].active_walls==r.blocks[4].active_walls

static func pack(files:Dictionary,path:String) -> bool:
    var zip:=ZIPPacker.new()
    if zip.open(path)!=OK:
        return false
    var ok:=true
    for name in files:
        if zip.start_file(name)!=OK:
            ok=false
            break
        var status:=zip.write_file(files[name])
        if zip.close_file()!=OK or status!=OK:
            ok=false
            break
    if zip.close()!=OK or not ok:
        return false
    # Read back the complete contents before offering a copy to Android.
    var check:=ZIPReader.new()
    if check.open(path)!=OK:
        return false
    ok=check.get_files().size()==files.size()
    for name in files:
        if check.read_file(name)!=files[name]:
            ok=false
            break
    check.close()
    return ok

static func create(reports:Array,automatic:bool,steps:int=STEPS,warm:int=WARMUP) -> Dictionary:
    if reports.size()!=(PLAN.size() if automatic else 1):
        return {}
    if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(ROOT))!=OK:
        return {}
    var stamp:=Time.get_datetime_string_from_system().replace("-","").replace(":","").replace("T","-")
    var name:="LIE-08-%s-%s-%06d.zip" % ["Auto" if automatic else "Manual",stamp,Time.get_ticks_usec()%1000000]
    var path:=ROOT.path_join(name)
    var temp:=path+".tmp"
    if FileAccess.file_exists(path):
        return {}
    var files:={}
    var label:="Serie automática" if automatic else "Prueba individual"
    var lines:=PackedStringArray(["Lie Engine 2.7 · Lab 08",label,""])
    var meta:={"schema":"lie2-zip/1","kind":"auto" if automatic else "manual","reports":[],
        "complete":true,"test_duration":false,"version":reports[0].version}
    if automatic:
        meta.test_duration=steps!=STEPS or warm!=WARMUP
        lines.append("Distrito · 10 000 piezas · luz 59° · seis recorridos")
        lines.append("LOD píxel, sectores y control sin sombras en ida y vuelta. El control cambia la imagen.")
    else:
        var single:Dictionary=reports[0]
        meta.test_duration=single.test_duration if single.plan=="endurance" else (single.measured!=STEPS or single.warmup!=WARMUP)
    if meta.test_duration:
        lines.append("Ensayo abreviado de validación.")
    for i in reports.size():
        var r:Dictionary=reports[i]
        if not r.get("complete",false) or (automatic and not matches(r,i,steps,warm)):
            return {}
        var entry:="%02d-%s-%dx%d.json" % [i+1,r.route,r.size[0],r.size[1]]
        var body:=JSON.stringify(r)
        files[entry]=body.to_utf8_buffer()
        meta.reports.append({"file":entry,"bytes":files[entry].size(),"sha256":body.sha256_text(),
            "route":r.route,"size":r.size,"plan":r.plan,"measured":r.measured})
        lines.append("")
        lines.append(Bench.describe(r))
    files["RESUMEN.txt"]=("\n".join(lines)+"\n").to_utf8_buffer()
    files["manifest.json"]=JSON.stringify(meta,"  ").to_utf8_buffer()
    if not pack(files,temp) or DirAccess.rename_absolute(ProjectSettings.globalize_path(temp),ProjectSettings.globalize_path(path))!=OK:
        if FileAccess.file_exists(temp):
            DirAccess.remove_absolute(ProjectSettings.globalize_path(temp))
        return {}
    return {"name":name,"path":path,"kind":meta.kind,"count":reports.size(),"uri":"","public_name":"",
        "sha256":FileAccess.get_sha256(path)}

static func remember(data:Dictionary) -> bool:
    var settings:=ConfigFile.new()
    settings.set_value("latest","zip",data)
    if settings.save(INDEX+".new")!=OK:
        return false
    return DirAccess.rename_absolute(ProjectSettings.globalize_path(INDEX+".new"),ProjectSettings.globalize_path(INDEX))==OK

static func valid(data:Dictionary) -> bool:
    if not data.has_all(["name","path","kind","count","uri","public_name","sha256"]):
        return false
    var name:String=data.name
    return name.begins_with("LIE-08-") and name.ends_with(".zip") and name.get_file()==name and data.path==ROOT.path_join(name) and FileAccess.file_exists(data.path) and FileAccess.get_sha256(data.path)==data.sha256

static func recover() -> Dictionary:
    var cfg:=ConfigFile.new()
    if not FileAccess.file_exists(INDEX) or cfg.load(INDEX)!=OK:
        return {}
    var data=cfg.get_value("latest","zip",{})
    return data if data is Dictionary and valid(data) else {}

static func copy_to(data:Dictionary,destination:String) -> bool:
    if not valid(data) or destination.is_empty():
        return false
    var bytes:=FileAccess.get_file_as_bytes(data.path)
    if bytes.is_empty():
        return false
    var file:=FileAccess.open(destination,FileAccess.WRITE)
    if not file:
        return false
    file.store_buffer(bytes)
    file.flush()
    var ok:=file.get_error()==OK and file.get_position()==bytes.size()
    file.close()
    return ok and (destination.begins_with("content://") or FileAccess.get_sha256(destination)==data.sha256)
