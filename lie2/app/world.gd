extends Node3D

const Bank = preload("res://bank.gd")
const COUNTS := [1,200,1000,10000]
const DISTANCE := [0.26,3.85,4.8,15.8]
const PITCH := [17.0,9.0,22.0,36.0]
const YAW := [27.0,15.0,35.0,28.0]
const DX := 0.202
const DY := 0.059
const DZ := 0.102
const LIMITS := [320.0,153.0,78.0,38.0,18.0,8.0]
var bank := Bank.new()
var camera := Camera3D.new()
var key := DirectionalLight3D.new()
var fill := DirectionalLight3D.new()
var groups: Array[Dictionary] = []
var scenario := 0
var mode := "wall"
var wall_mesh: ArrayMesh
var simple_shadows := false
var selective := false
var layouts := {}
var casters: Array[MultiMeshInstance3D] = []
var shadow_box := BoxMesh.new()
var caster_templates := {}
const PACK := 1
const SHADOW := 2
const RELIEF := 4
const PIXELS := 11
const PixelLOD = preload("res://pixel_lod.gd")
const PIXEL_SHADER := preload("res://pixel_wall.gdshader")
const ShadowSectors=preload("res://shadow_sectors.gd")
var coverage:=ShadowSectors.new()
var use_sectors:=false
var cropped:=false
var pixel_lod := false
var screen_height := 800
var shadow_budget := 0
var shadow_lods := PackedInt32Array([0,0,0])
var layout_hash := ""
const WALL_SHADER := preload("res://wall.gdshader")
var yaw := 0.0
var pitch := 0.0
var distance := 1.0
var focus := Vector3.ZERO
var light_angle := -38.0
var triangles := 0
var histogram := PackedInt32Array()
var draw_height := 600
var level_override := -1
var stage_floor := MeshInstance3D.new()

func initialize() -> bool:
    if not bank.start():
        return false
    var env := Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = Color("#172633")
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color("#d6e6ff")
    env.ambient_light_energy = 0.40
    env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
    env.tonemap_exposure = 0.64
    camera.environment = env
    camera.fov = 45.0
    add_child(camera)
    camera.make_current()
    key.light_color = Color("#ffe6cd")
    key.light_energy = 1.30
    key.shadow_enabled = true
    key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
    key.shadow_bias = 0.045
    key.shadow_normal_bias = 0.85
    add_child(key)
    add_child(fill)
    fill.light_color = Color("#c0defa")
    fill.light_energy = 0.34
    fill.rotation_degrees = Vector3(-20,135,0)
    add_child(stage_floor)
    var plane := PlaneMesh.new()
    plane.size = Vector2(90,90)
    var mat := StandardMaterial3D.new()
    mat.albedo_color = Color("#354856")
    mat.roughness = 0.95
    plane.material = mat
    stage_floor.mesh = plane
    # An opaque approximation, used ONLY in the light pass. The measured
    # lower face is shallower than the top. Keep all openings and joints.
    shadow_box.size = 2.0*bank.extent*Vector3(0.96,0.82,0.94)
    var opaque := StandardMaterial3D.new()
    opaque.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    shadow_box.material = opaque
    return build(1)

func set_light(degrees: float) -> void:
    light_angle = degrees
    key.rotation_degrees = Vector3(-39,light_angle,0)

# The two renderers consume exactly the same ordered list of poses.
# Only the active representation has nodes (including in the shadow pass).
func variation(id: int) -> Color:
    if scenario==0:
        return Color(1,0,0,1)
    return Color(0.89+0.18*float((id*71+13)%97)/96.0,
                 float((id*37+19)%79)/39.0-1.0,
                 float((id*53+7)%101)/100.0-0.35,1)

func make_prism(cells: Image, shift: float) -> ArrayMesh:
    var mat := ShaderMaterial.new()
    mat.shader = WALL_SHADER
    var shared: ShaderMaterial = bank.materials.auto
    for channel in ["radius_map","shape_normal","pigment","grain_map","half_extent","limits_map"]:
        mat.set_shader_parameter(channel,shared.get_shader_parameter(channel))
    var table := ImageTexture.create_from_image(cells)
    if not table:
        return null
    var grid := Vector2(cells.get_size())
    mat.set_shader_parameter("cells",table)
    mat.set_shader_parameter("grid",grid)
    mat.set_shader_parameter("shift_x",shift/DX)
    var half := Vector3(DX*grid.x*0.5+shift,DY*grid.y*0.5,bank.extent.z)
    mat.set_shader_parameter("wall_extent",half)
    mat.set_shader_parameter("spacing",Vector2(DX,DY))
    var a: Array = bank.meshes.auto.surface_get_arrays(0)
    var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
    if verts.size()!=8 or a[Mesh.ARRAY_INDEX].size()!=36:
        return null
    for i in verts.size():
        verts[i]=verts[i].sign()*half
    a[Mesh.ARRAY_VERTEX]=verts
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
    mesh.surface_set_material(0,mat)
    return mesh

func prepare(index: int) -> bool:
    if layouts.has(index):
        return true
    if bank.extent.x>=DX*0.5 or bank.extent.y>=DY*0.5:
        return false
    var frames := {0:Transform3D(Basis.IDENTITY,Vector3(0,5*DY,0))} if index==1 else {}
    var blocks := {}
    if index == 0:
        blocks[0] = [Transform3D.IDENTITY]
    elif index == 1:
        for row in 10:
            for col in 20:
                var x := (float(col)-9.5 + (0.25 if row%2 else -0.25))*DX
                place(blocks, int(col/5)+int(row/5)*4, Vector3(x,(row+0.5)*DY,0),0,row*20+col)
    else:
        for building in (10 if index == 3 else 1):
            var origin := Vector3.ZERO
            if index == 3:
                var run := 4 if building<4 else 3
                var column := building if building<4 else (building-4)%3
                var line := 0 if building<4 else (1 if building<7 else 2)
                origin = Vector3((column-(run-1)*0.5)*3.3,0,(line-1)*3.3)
            var id := 0
            for side in 4:
                var angle := side*PI/2.0
                var rotate_side := Basis(Vector3.UP,angle)
                frames[building*10+side]=Transform3D(rotate_side,origin+rotate_side*Vector3(0,14*DY,5*DX))
                for row in 28:
                    for col in 10:
                        if side==0 and col>=3 and col<=6 and row<18:
                            continue
                        if side%2==1 and col>=3 and col<=6 and row>=10 and row<16:
                            continue
                        # Alternate the end that closes the corner at every course.
                        var stagger := 0.5*DZ if row%2 else -0.5*DZ
                        var p := Vector3((col-4.5)*DX+stagger,(row+0.5)*DY,5.0*DX)
                        place(blocks,building*100+side*10+int(row/7),origin+rotate_side*p,angle,id+1000*building)
                        id += 1
            assert(id == 1000)
    var grid := Vector2i(20,10) if index==1 else Vector2i(10,28)
    var shift := 0.25*DX if index==1 else 0.5*DZ
    var panels := {}
    for key_id in frames:
        var cells := Image.create_empty(grid.x,grid.y,false,Image.FORMAT_RGBAF)
        cells.fill(Color(0,0,0,0))
        panels[key_id]={"frame":frames[key_id],"cells":cells,"count":0}
    var total := 0
    var batches := []
    for group_id in blocks:
        var poses: Array = blocks[group_id]
        var mm := MultiMesh.new()
        # The renderer computes bounds even for a cached, unmounted batch.
        # Supply its real proxy before allocating any instances.
        mm.mesh=bank.get_mesh("auto",0)
        mm.transform_format=MultiMesh.TRANSFORM_3D
        mm.use_custom_data=true
        mm.instance_count=poses.size()
        var midpoint := Vector3.ZERO
        var panel: Dictionary = panels.get(int(group_id/10),{})
        for i in poses.size():
            var pose: Transform3D = poses[i]
            var style := variation(total)
            mm.set_instance_transform(i,pose)
            mm.set_instance_custom_data(i,style)
            midpoint+=pose.origin
            total+=1
            if index==0:
                continue
            # Express each oriented brick in the side's rigid local frame.
            var local: Transform3D = panel.frame.affine_inverse()*pose
            var y := roundi(local.origin.y/DY+0.5*(grid.y-1))
            var stagger := shift if y%2 else -shift
            var x := roundi((local.origin.x-stagger)/DX+0.5*(grid.x-1))
            var center := Vector3((x-0.5*(grid.x-1))*DX+stagger,(y-0.5*(grid.y-1))*DY,0)
            var cells: Image = panel.cells
            if x<0 or y<0 or x>=grid.x or y>=grid.y or cells.get_pixel(x,y).r>0.0:
                return false
            if center.distance_to(local.origin)>0.00001 or absf(local.basis.x.x)<0.99999 or absf(local.basis.y.y)<0.99999:
                return false
            style.a=int(local.basis.x.x<0.0)+2*int(local.basis.y.y<0.0)
            cells.set_pixel(x,y,style)
            panel.count+=1
        batches.append({"mm":mm,"center":midpoint/poses.size(),"poses":poses})
    var hash := HashingContext.new()
    hash.start(HashingContext.HASH_SHA256)
    for side in panels:
        var panel: Dictionary = panels[side]
        if panel.count!=(200 if index==1 else [208,256,280,256][side%10]):
            return false
        hash.update(panel.cells.get_data())
        panel.mesh=make_prism(panel.cells,shift)
        if not panel.mesh:
            return false
    var digest := hash.finish().hex_encode()
    if index==1:
        wall_mesh=panels[0].mesh
        layout_hash=digest
    if total!=COUNTS[index] or panels.size()!=[0,1,4,40][index]:
        return false
    layouts[index]={"batches":batches,"panels":panels.values(),"sha256":digest}
    return true

func mask() -> int:
    return 8*int(pixel_lod) + int(mode=="wall") + SHADOW*int(simple_shadows) + RELIEF*int(selective)

func set_variant(bits: int) -> bool:
    if bits<0 or (bits>7 and bits!=PIXELS) or (scenario==0 and (bits & PACK)!=0):
        return false
    var packed := (bits & PACK)!=0
    if mode in ["wall","auto"] and mask()==bits:
        return true
    pixel_lod=bits==PIXELS
    mode="wall" if packed else "auto"
    simple_shadows=(bits & SHADOW)!=0
    selective=(bits & RELIEF)!=0
    return build(scenario,false)

func build(index: int, reset_camera: bool=true) -> bool:
    if index < 0 or index >= COUNTS.size():
        return false
    scenario=index
    if use_sectors or not key.shadow_enabled:
        use_sectors=false
        cropped=false
        key.shadow_enabled=true
    if not prepare(index):
        bank.fault="No se pudo verificar la distribución de ladrillos."
        return false
    for group in groups:
        group.node.free()
    groups.clear()
    for caster in casters:
        caster.free()
    casters.clear()
    if (scenario>0 and mode=="source") or (scenario==0 and mode=="wall"):
        mode="auto"
        if pixel_lod:
            pixel_lod=false
            simple_shadows=false
    var layout: Dictionary = layouts[index]
    bank.materials.auto.set_shader_parameter("selective",selective)
    if mode=="wall":
        for panel in layout.panels:
            var prism := MeshInstance3D.new()
            if pixel_lod:
                if not panel.has("proxies"):
                    var shift:=0.25*DX if index==1 else 0.5*DZ
                    # Reuse only opaque caster transforms. Each panel owns
                    # its style, textures and light response independently.
                    var cells:Image=panel.cells
                    var key_id:="%dx%d/%d/" % [cells.get_width(),cells.get_height(),int(index==1)]
                    for row in cells.get_height():
                        for col in cells.get_width():
                            key_id+="1" if cells.get_pixel(col,row).r>0.0 else "0"
                    if not caster_templates.has(key_id):
                        caster_templates[key_id]=PixelLOD.compile_casters(cells,shadow_box,Vector2(DX,DY),shift,bank.extent.y*0.05)
                    panel.proxies=caster_templates[key_id].proxies
                    panel.placements=caster_templates[key_id].placements
                    # All panels keep their original texture objects and table.
                    var original:ShaderMaterial=panel.mesh.surface_get_material(0)
                    var material:=ShaderMaterial.new()
                    material.shader=PIXEL_SHADER
                    for key_name in ["radius_map","shape_normal","pigment","grain_map","half_extent","limits_map","cells","grid","shift_x","wall_extent","spacing"]:
                        material.set_shader_parameter(key_name,original.get_shader_parameter(key_name))
                    panel.half=original.get_shader_parameter("wall_extent")
                    panel.pixel_material=material
                prism.material_override=panel.pixel_material
            prism.mesh=panel.mesh
            prism.mesh.surface_get_material(0).set_shader_parameter("selective",selective)
            prism.transform=panel.frame
            add_child(prism)
            groups.append({"node":prism,"panel":panel,"tier":-1})
    else:
        for batch in layout.batches:
            var node := MultiMeshInstance3D.new()
            node.multimesh=batch.mm
            add_child(node)
            groups.append({"node":node,"mm":batch.mm,"center":batch.center,"level":-1})
    if simple_shadows:
        for group in groups:
            group.node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        if pixel_lod:
            for panel in layout.panels:
                var caster:=MultiMeshInstance3D.new()
                caster.multimesh=panel.proxies[0]
                caster.transform=panel.frame
                caster.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
                add_child(caster)
                casters.append(caster)
        for batch in ([] if pixel_lod else layout.batches):
            if not batch.has("shadow"):
                var shadow := MultiMesh.new()
                shadow.transform_format=MultiMesh.TRANSFORM_3D
                shadow.mesh=shadow_box
                shadow.instance_count=batch.mm.instance_count
                for i in shadow.instance_count:
                    var transform_i: Transform3D = batch.poses[i]
                    transform_i.origin.y+=bank.extent.y*0.05
                    shadow.set_instance_transform(i,transform_i)
                batch.shadow=shadow
            var caster := MultiMeshInstance3D.new()
            caster.multimesh=batch.shadow
            caster.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
            add_child(caster)
            casters.append(caster)
    stage_floor.visible = index>0
    camera.near = 0.002 if index==0 else 0.015
    camera.far = 3.0 if index==0 else (90.0 if index==3 else 30.0)
    key.directional_shadow_max_distance = [0.75,10.0,12.0,40.0][index]
    if reset_camera:
        home()
    else:
        update_view(true)
    return bank.fault.is_empty()

func place(blocks: Dictionary, group: int, pos: Vector3, angle: float, id: int) -> void:
    if not blocks.has(group):
        blocks[group] = []
    var flip := Basis(Vector3.UP,angle+(PI if (id*31)%17<8 else 0.0))
    if id%3==0:
        flip = flip * Basis(Vector3.RIGHT,PI)
    blocks[group].append(Transform3D(flip,pos))

func home() -> void:
    yaw = YAW[scenario]
    pitch = PITCH[scenario]
    distance = DISTANCE[scenario]
    focus = Vector3(0,[0.0,5*DY,14*DY,11*DY][scenario],0)
    set_light(-38.0)
    update_view(true)

func set_method(value: String) -> bool:
    if value in ["auto","wall"]:
        return set_variant(PACK if value=="wall" else 0)
    if value not in ["surface","mesh","cube","source","photo"] or (value=="source" and scenario!=0):
        return false
    var remount := mask()!=0
    mode=value
    pixel_lod=false
    simple_shadows=false
    selective=false
    if remount:
        return build(scenario,false)
    update_view(true)
    return bank.fault.is_empty()

# The comparison and optional preview use these settings. Return to the
# original state on exit, cancellation and any scene change.
func shadow_experiment(method:String) -> void:
    use_sectors=method=="sector" and pixel_lod and scenario==3
    key.shadow_enabled=method!="off"
    if use_sectors:
        coverage.prepare(groups)
    elif pixel_lod and cropped:
        restore_casters()
    coverage.elapsed_us=0

func restore_casters() -> void:
    for i in groups.size():
        casters[i].visible=true
        casters[i].multimesh=groups[i].panel.proxies[groups[i].tier]
    cropped=false

func update_lods(reset: bool) -> void:
    var h:=mini(screen_height,draw_height)
    var slope:=tan(deg_to_rad(camera.fov)*0.5)
    var scale_px:=h*bank.extent.x/slope
    var cone:=1.0/sqrt(1.0+slope*slope*(1.0+1.6*1.6))
    var back:=camera.basis.z
    var eye:=camera.position
    shadow_lods.fill(0)
    shadow_budget=0
    for i in groups.size():
        var group:=groups[i]
        var panel:Dictionary=group.panel
        if reset:
            panel.pixel_material.set_shader_parameter("pixel_scale",float(h)/draw_height)
        var px:=PixelLOD.width_px(eye,back,panel.frame,panel.half,scale_px,cone)
        var tier:=PixelLOD.level(px,-1 if reset else group.tier)
        if group.tier!=tier:
            casters[i].multimesh=panel.proxies[tier]
            group.tier=tier
        shadow_lods[tier]+=1
        shadow_budget+=12*panel.proxies[tier].instance_count
    if use_sectors:
        var start:=Time.get_ticks_usec()
        # No measured gain in the centred, broad district views. Keeping
        # every caster here can only add geometry, never remove a shadow.
        if distance>=10.0 and focus.length_squared()<=1.0:
            if cropped:
                restore_casters()
            coverage.triangles=shadow_budget
            coverage.active=groups.size()
        else:
            coverage.apply(groups,casters,ShadowSectors.volume(camera,key))
            cropped=true
        coverage.elapsed_us=Time.get_ticks_usec()-start

func update_view(reset: bool=false) -> void:
    pitch = clampf(pitch,-88.0 if scenario==0 else 1.0,88.0)
    yaw = wrapf(yaw,-180.0,180.0)
    distance = clampf(distance,0.066 if scenario==0 else 0.24,DISTANCE[scenario]*3.0)
    var h := deg_to_rad(yaw)
    var v := deg_to_rad(pitch)
    camera.position = focus + distance*Vector3(sin(h)*cos(v),sin(v),cos(h)*cos(v))
    if scenario==0:
        # Allow macro distance on a broad face without orbiting into the box.
        var half := bank.extent + Vector3.ONE*.006
        var q := camera.position / half
        if q.abs()[q.abs().max_axis_index()] < 1.0:
            var dir := (camera.position-focus).normalized()
            var exit_distance := INF
            for a in 3:
                if absf(dir[a])>0.00001:
                    exit_distance=minf(exit_distance,(signf(dir[a])*half[a]-focus[a])/dir[a])
            distance=maxf(distance,exit_distance)
            camera.position=focus+distance*dir
    camera.look_at(focus,Vector3.UP)
    var focal := draw_height * 0.5 / tan(deg_to_rad(camera.fov)*0.5)
    triangles = 0
    histogram.resize(7)
    histogram.fill(0)
    if mode=="wall":
        triangles=12*groups.size()
        if pixel_lod:
            update_lods(reset)
        return
    for group in groups:
        if mode in Bank.PROXIES:
            if reset or group.level!=-2:
                group.mm.mesh=bank.get_mesh(mode,0)
                group.level=-2
            triangles += 12 * group.mm.instance_count
            continue
        var z := maxf(0.001,(camera.position - group.center).dot(camera.basis.z))
        # Cap the off-axis estimate. The engine frustum-culls MultiMesh batches.
        z = maxf(z, camera.position.distance_to(group.center)*0.65)
        var pixels := (2.0*bank.extent.x)*focal/maxf(0.001,z)
        var level := 0
        while level < LIMITS.size() and pixels < LIMITS[level]:
            level += 1
        var old := int(group.level)
        if old>=0 and not reset and old != level:
            var edge := float(LIMITS[mini(level,old)])
            if absf(pixels-edge) < edge*0.08:
                level = old
        if level_override>=0:
            level=level_override
        var mm: MultiMesh = group.mm
        if reset or old!=level:
            mm.mesh = bank.get_mesh(mode,level)
            group.level = level
        var count := mm.instance_count
        histogram[level] += count
        triangles += count * (500000 if mode=="source" else int(bank.manifest.levels[level][mode]))

func snapshot() -> Dictionary:
    return {"scenario":scenario,"mode":mode,"yaw":yaw,"pitch":pitch,"distance":distance,
            "focus":[focus.x,focus.y,focus.z],"light":light_angle,"levels":([] if mode in Bank.PROXIES or mode=="wall" else Array(histogram)),
            "mask":mask(),"layout_sha256":layouts[scenario].sha256,
            "shadow_groups":casters.size() if simple_shadows else groups.size(),
            "shadow_triangles":shadow_budget if pixel_lod else (12*COUNTS[scenario] if simple_shadows else triangles),
            "tiers":Array(shadow_lods) if pixel_lod else [],
            "panel_levels":groups.map(func(g): return g.tier) if pixel_lod else [],
            "logical_triangles":triangles,"groups":groups.size(),"pieces":COUNTS[scenario]}

func restore(saved: Dictionary) -> void:
    if scenario!=saved.scenario or mode!=saved.mode or mask()!=saved.mask:
        mode=saved.mode
        pixel_lod=saved.mask==PIXELS
        simple_shadows=(saved.mask & SHADOW)!=0
        selective=(saved.mask & RELIEF)!=0
        build(saved.scenario,false)
    yaw = saved.yaw
    pitch = saved.pitch
    distance = saved.distance
    focus = Vector3(saved.focus[0],saved.focus[1],saved.focus[2])
    set_light(saved.light)
    update_view(true)
    if pixel_lod:
        for i in groups.size():
            var level:int=saved.panel_levels[i]
            groups[i].tier=level
            casters[i].multimesh=groups[i].panel.proxies[level]
        update_lods(false)
