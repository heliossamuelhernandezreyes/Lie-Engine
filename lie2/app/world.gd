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
    return build(1)

func set_light(degrees: float) -> void:
    light_angle = degrees
    key.rotation_degrees = Vector3(-39,light_angle,0)

# The two renderers consume exactly the same ordered list of 200 poses.
# Only the active representation has nodes (including in the shadow pass).
func variation(id: int) -> Color:
    if scenario==0:
        return Color(1,0,0,1)
    return Color(0.89+0.18*float((id*71+13)%97)/96.0,
                 float((id*37+19)%79)/39.0-1.0,
                 float((id*53+7)%101)/100.0-0.35,1)

func pack_wall(blocks: Dictionary) -> bool:
    if bank.extent.x>=DX*0.5 or bank.extent.y>=DY*0.5:
        return false
    var cells := Image.create_empty(20,10,false,Image.FORMAT_RGBAF)
    var total := 0
    for poses in blocks.values():
        for pose: Transform3D in poses:
            var y := roundi(pose.origin.y/DY-0.5)
            var x := roundi(pose.origin.x/DX+9.5-(0.25 if y%2 else -0.25))
            if x<0 or y<0 or x>=20 or y>=10 or cells.get_pixel(x,y).r>0.0:
                return false
            var style := variation(total)
            # Two half-turn bits. All four orientations have determinant +1.
            style.a = int(pose.basis.x.x<0.0)+2*int(pose.basis.y.y<0.0)
            cells.set_pixel(x,y,style)
            total+=1
    if total!=200:
        return false
    var hash := HashingContext.new()
    hash.start(HashingContext.HASH_SHA256)
    hash.update(cells.get_data())
    layout_hash=hash.finish().hex_encode()
    var mat := ShaderMaterial.new()
    mat.shader = WALL_SHADER
    var shared: ShaderMaterial = bank.materials.auto
    for channel in ["radius_map","shape_normal","pigment","grain_map","half_extent"]:
        mat.set_shader_parameter(channel,shared.get_shader_parameter(channel))
    var table := ImageTexture.create_from_image(cells)
    if not table:
        return false
    mat.set_shader_parameter("cells",table)
    var half := Vector3(DX*10.25,DY*5,bank.extent.z)
    mat.set_shader_parameter("wall_extent",half)
    mat.set_shader_parameter("spacing",Vector2(DX,DY))
    # Reuse the signed corners and the 36 indices of the Lab 03 cage.
    var a: Array = bank.meshes.auto.surface_get_arrays(0)
    var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
    if verts.size()!=8 or a[Mesh.ARRAY_INDEX].size()!=36:
        return false
    for i in verts.size():
        verts[i]=verts[i].sign()*half
    a[Mesh.ARRAY_VERTEX]=verts
    wall_mesh=ArrayMesh.new()
    wall_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
    wall_mesh.surface_set_material(0,mat)
    return wall_mesh.get_surface_count()==1 and wall_mesh.surface_get_array_index_len(0)==36

func build(index: int, reset_camera: bool=true) -> bool:
    if index < 0 or index >= COUNTS.size():
        return false
    for group in groups:
        group.node.free()
    groups.clear()
    scenario = index
    if (scenario > 0 and mode == "source") or (scenario!=1 and mode=="wall"):
        mode = "auto"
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
    var total := 0
    if scenario==1 and not wall_mesh and not pack_wall(blocks):
        bank.fault="No se pudo preparar el muro."
        return false
    if mode=="wall":
        var prism := MeshInstance3D.new()
        prism.mesh=wall_mesh
        prism.position.y=5.0*DY
        add_child(prism)
        groups.append({"node":prism})
        total=200
    else:
        for poses in blocks.values():
            var mm := MultiMesh.new()
            mm.transform_format = MultiMesh.TRANSFORM_3D
            mm.use_custom_data = true
            mm.instance_count = poses.size()
            var midpoint := Vector3.ZERO
            for i in poses.size():
                var pose: Transform3D = poses[i]
                mm.set_instance_transform(i,pose)
                mm.set_instance_custom_data(i,variation(total))
                midpoint += pose.origin
                total += 1
            var node := MultiMeshInstance3D.new()
            node.multimesh = mm
            add_child(node)
            groups.append({"node":node,"mm":mm,"center":midpoint/poses.size(),"level":-1})
    stage_floor.visible = index>0
    camera.near = 0.002 if index==0 else 0.015
    camera.far = 3.0 if index==0 else (90.0 if index==3 else 30.0)
    key.directional_shadow_max_distance = [0.75,10.0,12.0,40.0][index]
    if reset_camera:
        home()
    else:
        update_view(true)
    return total == COUNTS[index] and bank.fault.is_empty()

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
    if value not in ["surface","mesh","cube","source","photo","auto","wall"] or (value=="source" and scenario!=0) or (value=="wall" and scenario!=1):
        return false
    var remount := (mode=="wall")!=(value=="wall")
    mode = value
    if remount:
        return build(scenario,false)
    update_view(true)
    return bank.fault.is_empty()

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
        triangles=wall_mesh.surface_get_array_index_len(0)/3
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
            "logical_triangles":triangles,"groups":groups.size(),"pieces":COUNTS[scenario]}

func restore(saved: Dictionary) -> void:
    if scenario!=saved.scenario or (mode=="wall")!=(saved.mode=="wall"):
        mode=saved.mode
        build(saved.scenario)
    mode = saved.mode
    yaw = saved.yaw
    pitch = saved.pitch
    distance = saved.distance
    focus = Vector3(saved.focus[0],saved.focus[1],saved.focus[2])
    set_light(saved.light)
    update_view(true)
