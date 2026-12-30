extends Control

const World = preload("res://world.gd")
const Bench = preload("res://bench.gd")
const Panels = preload("res://panels.gd")
const Routes = preload("res://routes.gd")
const METHODS := ["cube","photo","auto","surface","mesh","source"]
const WALL_METHODS := ["wall","auto","photo","cube","surface","mesh"]
var prefer_packed := true
const WIDTHS := [640,960,1280]
const NAMES := ["Ladrillo","Muro","Edificio","Distrito"]
var world := World.new()
var view := SubViewport.new()
var frame := TextureRect.new()
var ui := Panels.new()
var ready_for_input := false
var start_pixel := true
var fit_screen := false
const Adaptive=preload("res://adaptive_raster.gd")
var adaptive:=false
var policy:=Adaptive.new()
var tick:=0
var cap:=1280
var prefer_pixel := false
var display_info:Dictionary={}
var pending_resize:=false
var busy := false
var cancel := false
var latest := {}
const Reports=preload("res://reports_zip.gd")
const Downloads=preload("res://downloads.gd")
var downloads:=Downloads.new()
var archive:Dictionary={}
var bundling:=false
var trial_number:=0
var trial_result:Dictionary={}
var awaiting_share:=false
var status_clock:=0.0
var spinning := false
var route := "overview"
var fingers := {}
var drag_button := 0
var refresh := 0.0

func _ready() -> void:
    view.size = Vector2i(1280,800)
    world.draw_height = 800
    view.own_world_3d = true
    view.transparent_bg = true
    view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    add_child(view)
    view.add_child(world)
    if not world.initialize():
        var warning := Label.new()
        warning.text = world.bank.fault
        add_child(warning)
        return
    frame.texture = view.get_texture()
    frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
    frame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
    add_child(ui)
    ui.setup(self,frame)
    RenderingServer.viewport_set_measure_render_time(view.get_viewport_rid(),true)
    if FileAccess.file_exists("user://lie27-last.json"):
        var previous = JSON.parse_string(FileAccess.get_file_as_string("user://lie27-last.json"))
        if previous is Dictionary and previous.get("schema")=="lie2-lab/6" and previous.get("complete")==true and previous.has_all(["route","size","summary","gpu","blocks","date_local","orders","measured"]):
            latest=previous
    archive=Reports.recover()
    ready_for_input = true
    if start_pixel:
        fit_screen=true
        prefer_pixel=true
        world.build(3)
        world.set_variant(World.PIXELS)
        world.set_light(59.0)
    ui.progress.text=hint()
    refresh_display()
    ui.stage.resized.connect(schedule_fit)
    get_window().size_changed.connect(schedule_fit)
    ui.sync()
    ui.telemetry()

func schedule_fit() -> void:
    if not pending_resize:
        pending_resize=true
        call_deferred("refresh_display")

func refresh_display() -> void:
    if busy:
        # Do not mix two pixel densities in one report.
        if display_info.window!=[get_window().size.x,get_window().size.y]:
            cancel=true
        return
    pending_resize=false
    var sz:=get_window().size
    var screen:=DisplayServer.screen_get_size(get_window().current_screen)
    # The full-rect UI is in logical canvas units. Its screen transform
    # omits the root canvas stretch on some backends, including X11.
    var image:=World.PixelLOD.window_pixels(ui.stage.size,ui.size,sz)
    var old_size:=view.size
    var old_height:=world.screen_height
    if adaptive:
        var new_cap:=Adaptive.limit(World.PixelLOD.raster(image).x)
        if new_cap!=cap or view.size.x>new_cap or view.size.x<640 or not view.size.x in WIDTHS:
            cap=new_cap
            view.size=Vector2i(cap,cap*5/8)
            policy.reset(48)
        fit_screen=cap<640
    elif fit_screen:
        view.size=World.PixelLOD.raster(image)
    world.draw_height=view.size.y
    world.screen_height=image.y
    display_info={"screen":[screen.x,screen.y],"window":[sz.x,sz.y],"image":[image.x,image.y],
        "effective_height":mini(image.y,view.size.y),"automatic":fit_screen,
        "near_px":World.PixelLOD.NEAR,"far_px":World.PixelLOD.FAR,"hysteresis":World.PixelLOD.HYSTERESIS}
    if view.size!=old_size or world.screen_height!=old_height:
        world.update_view(true)
    ui.sync()

func clear_gestures() -> void:
    fingers.clear()
    drag_button = 0

func begin_route() -> void:
    var light:=world.light_angle
    world.home()
    world.set_light(light)
    if route in ["close","macro","edge"]:
        Routes.apply(world,Routes.pose(world.scenario,route,0,40,world.snapshot()),true)

func methods() -> Array:
    return WALL_METHODS if world.scenario>0 else METHODS

func target_mask() -> int:
    var selected := world.mask()
    return selected if selected!=0 else (6 if world.scenario==0 else 7)

func hint() -> String:
    if world.pixel_lod:
        return "Auto  /  P + S  /  LOD píxel"
    return "Auto frente a %s  ·  misma luz" % Bench.TITLES[Bench.IDS[target_mask()]]

func command(op: String, value=0) -> bool:
    if not ready_for_input:
        return false
    if busy:
        if op=="stop":
            cancel = true
            return true
        return false
    match op:
        "scene":
            if not value is int or value<0 or value>=4:
                return false
            clear_gestures()
            var light:=world.light_angle
            if (value!=0 and route=="macro") or (value!=1 and route=="edge"):
                route="close"
            if value>0 and world.scenario==0 and prefer_pixel:
                world.mode="wall"
                world.pixel_lod=true
                world.simple_shadows=true
                world.selective=false
            elif value>0 and world.scenario==0 and prefer_packed and world.mode=="auto":
                world.mode="wall"
            if not world.build(value):
                return false
            world.set_light(light)
            begin_route()
            ui.progress.text=hint()
        "route":
            if value not in Routes.IDS and value!="edge":
                return false
            if (value=="macro" and world.scenario!=0) or (value=="edge" and world.scenario!=1):
                return false
            route=value
            spinning=false
            clear_gestures()
            if route!="fixed":
                begin_route()
            ui.progress.text=hint()
        "mode":
            if value not in methods() or not world.set_method(value):
                return false
            if world.scenario!=0:
                prefer_packed=value=="wall"
                prefer_pixel=false
            ui.progress.text=hint()
        "toggle","variant":
            if not value is int or (op=="toggle" and value not in [1,2,4]):
                return false
            var mask: int=(world.mask() & 7) ^ value if op=="toggle" else value
            if not world.set_variant(mask):
                return false
            if world.scenario!=0:
                prefer_packed=world.mode=="wall"
                prefer_pixel=world.pixel_lod
            ui.progress.text=hint()
        "adaptive":
            adaptive=not adaptive
            fit_screen=not adaptive
            cap=0
            tick=0
            refresh_display()
        "fit":
            adaptive=false
            fit_screen=true
            refresh_display()
        "resolution":
            if value not in WIDTHS:
                return false
            adaptive=false
            fit_screen=false
            view.size=Vector2i(value,int(value)*5/8)
            refresh_display()
            world.update_view(true)
        "light":
            if (not value is float and not value is int) or not is_finite(value) or absf(value)>180:
                return false
            world.set_light(value)
            if world.use_sectors:
                world.update_view()
        "reset":
            spinning = false
            clear_gestures()
            begin_route()
        "spin":
            spinning = not spinning
        "bundle":
            if downloads.pending:
                return false
            automate()
        "archive":
            if archive.is_empty():
                return false
            ui.present_zip()
        "endurance":
            if not world.pixel_lod:
                return false
            endurance()
        "compare","all","matrix":
            if op=="all" and route in ["fixed","macro","edge"]:
                return false
            run_series(op=="all",40,12,op=="matrix")
        "results":
            if latest.is_empty():
                return false
            ui.present(latest)
        _:
            return false
    if not busy and not bundling:
        sync_preview()
    ui.sync()
    return true

func sync_preview() -> void:
    var enable:=adaptive and world.pixel_lod and world.scenario==3
    if enable!=world.use_sectors:
        world.shadow_experiment("sector" if enable else "pixel")
        world.update_view()

func freeze_preview() -> void:
    tick=0
    policy.reset(48)
    if world.use_sectors:
        world.shadow_experiment("pixel")

func live_raster() -> void:
    if ui.dialog.visible or ui.save_dialog.visible or ui.zip_dialog.visible or ui.zip_picker.visible:
        tick=0
        return
    var now:=Time.get_ticks_usec()
    if tick>0 and cap>=640:
        var gpu:=RenderingServer.viewport_get_measured_render_time_gpu(view.get_viewport_rid())
        var wanted:=policy.step(view.size.x,cap,(now-tick)*0.001,gpu)
        if wanted!=view.size.x:
            view.size=Vector2i(wanted,wanted*5/8)
            refresh_display()
    tick=now

func _process(delta: float) -> void:
    if not ready_for_input or busy:
        return
    if adaptive and not bundling:
        live_raster()
    if downloads.pending or awaiting_share:
        status_clock+=delta
        if status_clock>0.35:
            status_clock=0.0
            var message:=downloads.status()
            if not message.is_empty():
                ui.transfer_result(message)
            awaiting_share=false
    if spinning:
        world.yaw += 15.0*minf(delta,0.1)
        world.update_view()
    refresh += delta
    if refresh>0.25:
        refresh=0
        ui.telemetry()

func _notification(what: int) -> void:
    if what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT]:
        clear_gestures()
        tick=0
        policy.reset(24)
        if busy:
            cancel = true

func _input(event: InputEvent) -> void:
    if not ready_for_input or busy or ui.dialog.visible or ui.save_dialog.visible or ui.zip_dialog.visible or ui.zip_picker.visible:
        return
    var rect := frame.get_global_rect()
    if event is InputEventScreenTouch:
        if not event.pressed:
            fingers.erase(event.index)
        elif rect.has_point(event.position):
            fingers[event.index] = event.position
            if event.double_tap:
                command("reset")
    elif event is InputEventScreenDrag and fingers.has(event.index):
        var old: Vector2 = fingers[event.index]
        fingers[event.index] = event.position
        if fingers.size()==1:
            orbit(event.position-old)
        elif fingers.size()==2:
            var ids := fingers.keys()
            var other: Vector2 = fingers[ids[1] if ids[0]==event.index else ids[0]]
            var dist: float = event.position.distance_to(other)
            if dist>8 and old.distance_to(other)>8:
                world.distance *= old.distance_to(other)/dist
                pan((event.position-old)*0.5)
    elif event is InputEventMouseButton and event.device!=InputEvent.DEVICE_ID_EMULATION:
        if not event.pressed:
            drag_button=0
        elif rect.has_point(event.position):
            if event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
                world.distance *= 0.88 if event.button_index==MOUSE_BUTTON_WHEEL_UP else 1.0/0.88
                world.update_view()
            elif event.double_click:
                command("reset")
            else:
                drag_button=event.button_index
    elif event is InputEventMouseMotion and event.device!=InputEvent.DEVICE_ID_EMULATION:
        if drag_button==MOUSE_BUTTON_LEFT:
            orbit(event.relative)
        elif drag_button in [MOUSE_BUTTON_MIDDLE,MOUSE_BUTTON_RIGHT]:
            pan(event.relative)
    elif event is InputEventKey and event.pressed and not event.echo:
        match event.keycode:
            KEY_R: command("reset")
            KEY_SPACE: command("spin")
            KEY_TAB:
                var options:=methods()
                command("mode",options[(options.find(world.mode)+1)%(2 if world.scenario==1 else 3)])

func orbit(motion: Vector2) -> void:
    if spinning:
        spinning = false
        ui.sync()
    world.yaw -= motion.x*0.32
    world.pitch += motion.y*0.28
    world.update_view()

func pan(motion: Vector2) -> void:
    var units := world.distance*2*tan(deg_to_rad(world.camera.fov)*0.5)/maxf(1.0,minf(frame.size.y,frame.size.x/1.6))
    var base := world.camera.basis
    world.focus += (base.y*motion.y-base.x*motion.x)*units
    world.update_view()

func run_series(all_scenes: bool, events: int=40, warm: int=12, matrix: bool=false) -> void:
    if busy or (all_scenes and matrix) or events<2 or warm<2 or (all_scenes and route in ["fixed","macro","edge"]):
        return
    freeze_preview()
    busy=true
    cancel=false
    clear_gestures()
    var saved := world.snapshot()
    var was_spinning := spinning
    spinning=false
    var output := Bench.report(view,world.bank.manifest,events,warm)
    output.route=route
    output.display=display_info.duplicate(true)
    output.plan="matrix" if matrix else ("all" if all_scenes else "pair")
    output.target=0 if matrix else (7 if all_scenes else target_mask())
    if bundling:
        output.schema="lie2-lab/7"
        output.plan="visibility"
        output.sector_padding_m=World.ShadowSectors.PAD
        output.cache_transforms=world.coverage.cached_instances
        output.scope+=" shadow_budget is the uncut LOD. candidate_triangles and active_walls follow sector selection, before renderer culling. selector_us measures script time separately. off disables only the shadow map for diagnosis."
    output.relief=world.bank.relief
    output.photo_bank=world.bank.photographic.sha256
    output.photo_resolution=world.bank.photographic.resolution
    output.wall_layout={"sha256":world.layout_hash,"cells":[20,10],"bytes":3200,"pitch_m":[World.DX,World.DY],"reference":"auto"}
    output.original_loaded=world.bank.meshes.has("source")
    var scenes := [0,1,2,3] if all_scenes else [world.scenario]
    ui.sync()
    var rid := view.get_viewport_rid()
    for scene in scenes:
        if cancel:
            break
        if world.scenario!=scene and not world.build(scene):
            cancel=true
            break
        world.home()
        world.set_light(saved.light)
        var base := saved if route=="fixed" else world.snapshot()
        # Compute poses once so all methods replay identical input.
        var path := []
        for i in range(-warm,events):
            path.append(Routes.pose(scene,route,i,events,base))
        var order:Array=Reports.MODES if bundling else Bench.order_for(scene,output.target,matrix)
        output.orders.append(order)
        for block in order.size():
            if bundling:
                world.shadow_experiment(order[block])
            if cancel or not world.set_variant(World.PIXELS if bundling or order[block]=="pixel" else Bench.IDS.find(order[block])):
                cancel=true
                break
            Routes.apply(world,path[0],true)
            ui.sync()
            ui.progress.text = "%s   ·   %s   ·   %d / %d" % [NAMES[scene],Bench.title(scene,order[block]),block+1,order.size()]
            if bundling:
                ui.progress.text="%d/6 · %s · %d · %s " % [trial_number,("General" if route=="overview" else "Cerca"),view.size.x,Bench.title(scene,order[block])]
            for i in warm:
                Routes.apply(world,path[i])
                await RenderingServer.frame_post_draw
                if cancel:
                    break
            if cancel:
                break
            Routes.apply(world,path[warm])
            var row := {"scenario":scene,"mode":order[block],"block":block+1,"start":world.snapshot(),
                "frame_ms":[],"viewport_cpu_ms":[],"viewport_gpu_ms":[],"logical_triangles":[],
                "camera":[],"shadow_budget":[],"shadow_tiers":[],"visible_primitives":[],"shadow_primitives":[],"visible_calls":[],"shadow_calls":[]}
            if bundling:
                row.casts_shadows=world.key.shadow_enabled
                row.sector_selection=world.use_sectors
                row.candidate_triangles=[]
                row.active_walls=[]
                row.selector_us=[]
            row.memory_before = Bench.memory()
            var last := Time.get_ticks_usec()
            for i in events:
                if i>0:
                    Routes.apply(world,path[warm+i])
                await RenderingServer.frame_post_draw
                if cancel:
                    break
                var now := Time.get_ticks_usec()
                row.frame_ms.append((now-last)/1000.0)
                last=now
                var gpu := RenderingServer.viewport_get_measured_render_time_gpu(rid)
                var cpu := RenderingServer.viewport_get_measured_render_time_cpu(rid)
                row.viewport_gpu_ms.append(gpu if gpu>0 and is_finite(gpu) else null)
                row.viewport_cpu_ms.append(cpu if cpu>0 and is_finite(cpu) else null)
                row.logical_triangles.append(world.triangles)
                row.camera.append(Routes.record(world))
                if world.pixel_lod:
                    row.shadow_budget.append(world.shadow_budget)
                    row.shadow_tiers.append(Array(world.shadow_lods))
                if bundling:
                    var enabled:=world.key.shadow_enabled
                    row.candidate_triangles.append(world.coverage.triangles if world.use_sectors else (world.shadow_budget if enabled else 0))
                    row.active_walls.append(world.coverage.active if world.use_sectors else (world.groups.size() if enabled else 0))
                    row.selector_us.append(world.coverage.elapsed_us if world.use_sectors else 0)
                row.visible_primitives.append(view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
                row.shadow_primitives.append(view.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME))
                row.visible_calls.append(view.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
                row.shadow_calls.append(view.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME))
            row.memory_after = Bench.memory()
            output.blocks.append(row)
        if cancel:
            break
        var summary := {"title":NAMES[scene],"count":World.COUNTS[scene]}
        for method in order.slice(0,order.size()/2):
            summary[method]=Bench.aggregate(output.blocks,scene,method)
        output.summary.append(summary)
    finish_trial(output,saved,was_spinning)

func finish_trial(output:Dictionary,saved:Dictionary,was_spinning:bool) -> void:
    if bundling:
        world.shadow_experiment("pixel")
    world.restore(saved)
    spinning=was_spinning
    busy=false
    if pending_resize:
        refresh_display()
    output.complete=not cancel
    if bundling:
        trial_result=output if not cancel else {}
        return
    sync_preview()
    if not cancel:
        latest=output
        var file := FileAccess.open("user://lie27-last.json",FileAccess.WRITE)
        if file:
            file.store_string(JSON.stringify(latest,"  "))
            file.close()
        ui.present(latest)
    ui.progress.text="Prueba cancelada" if cancel else "Prueba completa"
    ui.sync()
    ui.telemetry()

# Move at a constant angular speed independent of device FPS.
func endurance(interval_us:int=60000000,intervals:int=15) -> void:
    if busy or not world.pixel_lod or intervals<1 or intervals>15 or interval_us<10000:
        return
    freeze_preview()
    busy=true
    cancel=false
    clear_gestures()
    var saved:=world.snapshot()
    var was_spinning:=spinning
    spinning=false
    var output:=Bench.report(view,world.bank.manifest,0,12)
    output.plan="endurance"
    output.route=route
    output.target=World.PIXELS
    output.interval_us=interval_us
    output.intervals=intervals
    output.cycle_us=20000000
    output.test_duration=interval_us!=60000000 or intervals!=15
    output.display=display_info.duplicate(true)
    output.photo_bank=world.bank.photographic.sha256
    output.photo_resolution=world.bank.photographic.resolution
    output.start=saved
    output.summary=[{"title":NAMES[world.scenario],"count":World.COUNTS[world.scenario]}]
    output.scope="Timed LOD trial. Each block includes the whole frame crossing its boundary. p95 and p50 are 0.1 ms upper edges, null above 500 ms or if unavailable. Engine and RenderingDevice bytes, not PSS. No temperature sensor."
    if route!="fixed":
        world.home()
        world.set_light(saved.light)
    var base:=world.snapshot()
    var rid:=view.get_viewport_rid()
    Routes.apply(world,Routes.pose(world.scenario,route,0,output.cycle_us,base),true)
    ui.sync()
    ui.progress.text="Preparando prueba continua"
    for i in output.warmup:
        await RenderingServer.frame_post_draw
        if cancel:
            break
    output.memory_before=Bench.memory()
    var t0:=Time.get_ticks_usec()
    var previous:=t0
    var notice:=-1
    for i in intervals:
        if cancel:
            break
        var bucket:=Bench.Endurance.new()
        var boundary:int=(i+1)*interval_us
        while previous-t0<boundary:
            var elapsed:=previous-t0
            if elapsed/1000000!=notice:
                notice=elapsed/1000000
                ui.progress.text="LOD píxel   ·   %02d:%02d   /   %d min" % [notice/60,notice%60,intervals]
            if route!="fixed":
                Routes.apply(world,Routes.pose(world.scenario,route,elapsed%output.cycle_us,output.cycle_us,base))
            await RenderingServer.frame_post_draw
            if cancel:
                break
            var now:=Time.get_ticks_usec()
            var gpu:=RenderingServer.viewport_get_measured_render_time_gpu(rid)
            bucket.add(maxi(1,now-previous),gpu)
            previous=now
        if cancel or bucket.count==0:
            cancel=true
            break
        output.blocks.append(bucket.record(i+1,Bench.memory()))
        output.measured+=bucket.count
    finish_trial(output,saved,was_spinning)

# Isolate shadow selection in the automatic series. No popups, save
# dialogs or filesystem writes between the measured passes.
func automate(events:int=Reports.STEPS,warm:int=Reports.WARMUP) -> void:
    if busy or bundling or events<2 or warm<2:
        return
    var original:=world.snapshot()
    var settings:=[route,view.size,fit_screen,prefer_pixel,prefer_packed,spinning,adaptive]
    freeze_preview()
    adaptive=false
    var keep:=DisplayServer.screen_is_kept_on()
    DisplayServer.screen_set_keep_on(true)
    var completed:Array=[]
    bundling=true
    clear_gestures()
    spinning=false
    var ok:=command("scene",3) and command("variant",World.PIXELS) and command("light",59)
    if ok:
        # Keep candidate resources resident during every variant.
        world.coverage.prepare(world.groups)
    for i in Reports.PLAN.size():
        var spec:Array=Reports.PLAN[i]
        if not ok or not command("resolution",spec[0]) or not command("route",spec[1]):
            ok=false
            break
        trial_number=i+1
        trial_result={}
        await run_series(false,events,warm)
        if cancel or not Reports.matches(trial_result,i,events,warm):
            ok=false
            break
        completed.append(trial_result)
    trial_result={}
    trial_number=0
    bundling=false
    DisplayServer.screen_set_keep_on(keep)
    route=settings[0]
    view.size=settings[1]
    fit_screen=settings[2]
    prefer_pixel=settings[3]
    prefer_packed=settings[4]
    spinning=settings[5]
    adaptive=settings[6]
    refresh_display()
    world.restore(original)
    sync_preview()
    if ok:
        busy=true
        ui.sync()
        ui.progress.text="Comprobando ZIP…"
        await RenderingServer.frame_post_draw
        busy=false
        if not cancel:
            make_archive(completed,true,events,warm)
    if cancel or not ok:
        ui.progress.text="Cancelada · ZIP anterior intacto" if cancel else "Serie incompleta · vuelve a intentarlo"
    ui.sync()

func make_archive(reports:Array,automatic:bool,events:int=Reports.STEPS,warm:int=Reports.WARMUP) -> void:
    var result:=Reports.create(reports,automatic,events,warm)
    if result.is_empty():
        ui.progress.text="No se creó el ZIP · revisa el espacio"
        return
    archive=result
    var remembered:=Reports.remember(archive)
    var saved:=downloads.publish(archive.path,archive.name)
    if not saved.is_empty():
        archive.uri=saved.uri
        archive.public_name=saved.name
        remembered=Reports.remember(archive)
    ui.progress.text="ZIP en Descargas" if not archive.uri.is_empty() else "ZIP listo · elige dónde guardar"
    ui.sync()
    ui.present_zip("" if remembered else "No se pudo guardar el acceso para el próximo inicio.")

func export_individual() -> void:
    if busy or latest.is_empty():
        return
    make_archive([latest],false)

func share_archive() -> void:
    if not Reports.valid(archive):
        ui.progress.text="No se encontró la copia interna"
        return
    if not archive.uri.is_empty() and downloads.share(archive.path,archive.uri):
        awaiting_share=true
        return
    ui.present_zip("No se pudo compartir. Usa Guardar en… y adjunta la copia.")

func choose_archive() -> void:
    if not Reports.valid(archive):
        ui.progress.text="No se encontró la copia interna"
        return
    if downloads.choose(archive.path,archive.name):
        ui.progress.text="Elige un destino para el ZIP"
        return
    ui.zip_picker.current_file=archive.name
    ui.zip_picker.popup_file_dialog()
