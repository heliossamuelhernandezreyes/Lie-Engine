extends RefCounted
const CUBE := preload("res://cube.gdshader")

const PHOTO := preload("res://photo.gdshader")
const PROXIES := ["cube","photo","auto"]
const ROOT := "res://bank/"
const EXPECTED := "b55b9d584fcfa6d7baf9e1d815c02578d91e092efc4cf88a47c23bbee643031b"
const RADIAL := preload("res://radial.gdshader")
const SOURCE := preload("res://source.gdshader")
var manifest: Dictionary
var photographic: Dictionary
var relief: Dictionary
var extent: Vector3
var meshes := {}
var materials := {}
var fault := ""

func read_verified(name: String, high: bool=false) -> PackedByteArray:
    var rec := photographic if high else manifest
    var bytes := FileAccess.get_file_as_bytes(("res://photo/" if high else ROOT) + name)
    var hash := HashingContext.new()
    hash.start(HashingContext.HASH_SHA256)
    if not bytes.is_empty():
        hash.update(bytes)
    if bytes.size() != int(rec.bytes.get(name, -1)) or hash.finish().hex_encode() != rec.sha256.get(name, ""):
        fault = "No se pudo verificar " + name
        return PackedByteArray()
    return bytes

func cube(prefix: String, depth: bool, high: bool=false) -> Cubemap:
    var layers: Array[Image] = []
    var n := int(photographic.resolution if high else manifest.resolution)
    for face in 6:
        var data := read_verified("%s-%d.bin" % [prefix, face], high)
        if not fault.is_empty():
            return null
        var img := Image.create_from_data(n, n, false, Image.FORMAT_RH if depth else Image.FORMAT_RGBA8, data)
        if (not depth or high) and img.generate_mipmaps() != OK:
            fault = "No se pudieron preparar los niveles de detalle."
            return null
        layers.append(img)
    var result := Cubemap.new()
    if result.create_from_images(layers) != OK:
        fault = "No se pudo crear el mapa de " + prefix
        return null
    return result

func start() -> bool:
    var record = JSON.parse_string(FileAccess.get_file_as_string(ROOT + "capture.json"))
    if not record is Dictionary or record.get("schema") != "lie2.radial.v1" or record.get("scan_sha256") != EXPECTED:
        fault = "Falta el banco del escaneo original."
        return false
    manifest = record
    extent = Vector3(record.extents[0], record.extents[1], record.extents[2])
    var color := cube("rgb", false)
    var normals := cube("normal", false)
    var radius := cube("radial", true)
    if not fault.is_empty():
        return false
    for method in ["surface", "mesh", "cube"]:
        var mat := ShaderMaterial.new()
        mat.shader = CUBE if method=="cube" else RADIAL
        mat.set_shader_parameter("pigment", color)
        mat.set_shader_parameter("shape_normal", normals)
        mat.set_shader_parameter("radius_map", radius)
        mat.set_shader_parameter("half_extent", extent)
        if method != "cube":
            mat.set_shader_parameter("reconstruct", method == "surface")
        materials[method] = mat
        if method == "cube":
            # surface-6 contains the 8 shared corners, without displacement.
            var proxy := load_geometry("surface-6",mat)
            if not proxy or proxy.surface_get_array_len(0)!=8 or proxy.surface_get_array_index_len(0)!=36:
                fault="La caja debe tener 8 vértices y 12 triángulos."
                return false
            meshes["cube"]=proxy
            continue
        for level in 7:
            var key := "%s-%d" % [method,level]
            meshes[key] = load_geometry(key, mat)
            if not fault.is_empty():
                return false
    return load_photographic()

func load_photographic() -> bool:
    var record = JSON.parse_string(FileAccess.get_file_as_string("res://photo/photo.json"))
    if not record is Dictionary or record.get("schema")!="lie2.photo.v1" or record.get("scan_sha256")!=EXPECTED or record.get("resolution")!=1024 or record.get("extents")!=manifest.extents:
        fault = "Falta el material fotográfico de Lab 03."
        return false
    if record.get("grain_size") != [512.0,384.0] or record.get("bytes",{}).get("grain.bin") != 512*384*4:
        fault = "Falta la textura de poros de Lab 03."
        return false
    photographic = record
    var raw := read_verified("grain.bin",true)
    if not fault.is_empty():
        return false
    var tile := Image.create_from_data(512,384,false,Image.FORMAT_RGBA8,raw)
    if not tile or tile.generate_mipmaps() != OK:
        fault = "No se pudo cargar el detalle de la arcilla."
        return false
    var grain := ImageTexture.create_from_image(tile)
    if not grain:
        fault = "No se pudo crear la textura de poros."
        return false
    var color := cube("rgb",false,true)
    var normals := cube("normal",false,true)
    var radius := cube("radial",true,true)
    if not fault.is_empty():
        return false
    var bounds := read_limits()
    if not bounds:
        fault = "No se pudo verificar el mapa de relieve."
        return false
    for method in ["photo","auto"]:
        var mat := ShaderMaterial.new()
        mat.shader = PHOTO
        mat.set_shader_parameter("pigment",color)
        mat.set_shader_parameter("shape_normal",normals)
        mat.set_shader_parameter("radius_map",radius)
        mat.set_shader_parameter("half_extent",extent)
        mat.set_shader_parameter("adaptive",method=="auto")
        mat.set_shader_parameter("limits_map",bounds)
        mat.set_shader_parameter("selective",false)
        mat.set_shader_parameter("grain_map",grain)
        materials[method]=mat
        meshes[method]=load_geometry("surface-6",mat)
        if not meshes[method] or meshes[method].surface_get_array_index_len(0)!=36:
            fault="La caja fotográfica debe tener 12 triángulos."
            return false
    return true

func load_geometry(key: String, mat: ShaderMaterial) -> ArrayMesh:
    var bytes := read_verified(key + ".bin")
    if bytes.size() < 16 or bytes.decode_u32(0) != 0x3245494c:
        fault = "Cabecera inválida en " + key
        return null
    var n := bytes.decode_u32(4)
    var count := bytes.decode_u32(8)
    var original := key == "source"
    if n == 0 or count == 0 or bytes.decode_u32(12) != int(original) or bytes.size() != 16 + (n+count)*12 + (28*n if original else 0):
        fault = "Tamaño inválido en " + key
        return null
    var a := []
    a.resize(Mesh.ARRAY_MAX)
    var end := 16+n*12
    a[Mesh.ARRAY_VERTEX] = bytes.slice(16,end).to_vector3_array()
    a[Mesh.ARRAY_INDEX] = bytes.slice(end,end+count*12).to_int32_array()
    end += count*12
    if original:
        a[Mesh.ARRAY_NORMAL] = bytes.slice(end,end+12*n).to_vector3_array()
        a[Mesh.ARRAY_COLOR] = bytes.slice(end+12*n).to_color_array()
    var mesh := ArrayMesh.new()
    mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
    mesh.surface_set_material(0,mat)
    return mesh

func get_mesh(mode: String, level: int) -> ArrayMesh:
    if mode in PROXIES:
        return meshes[mode]
    if mode == "source":
        if not meshes.has(mode):
            var mat := ShaderMaterial.new()
            mat.shader = SOURCE
            meshes[mode] = load_geometry(mode,mat)
        return meshes[mode]
    return meshes["%s-%d" % [mode,level]]

func read_limits() -> Cubemap:
    var info = JSON.parse_string(FileAccess.get_file_as_string("res://relief/meta.json"))
    var data := FileAccess.get_file_as_bytes("res://relief/limits.bin")
    if not info is Dictionary or info.get("schema")!="lie2.limits.v1" or info.get("resolution")!=64 or info.get("padding")!=48:
        return null
    if info.get("format")!="RG8" or data.size()!=49152 or info.get("bytes")!=data.size() or info.get("radial",[]).size()!=6:
        return null
    var hash := HashingContext.new()
    hash.start(HashingContext.HASH_SHA256)
    hash.update(data)
    if hash.finish().hex_encode()!=info.get("sha256"):
        return null
    var layers: Array[Image] = []
    for i in 6:
        if info.radial[i]!=photographic.sha256["radial-%d.bin"%i]:
            return null
        layers.append(Image.create_from_data(64,64,false,Image.FORMAT_RG8,data.slice(i*8192,(i+1)*8192)))
    var bounds := Cubemap.new()
    if bounds.create_from_images(layers)!=OK:
        return null
    relief=info
    return bounds
