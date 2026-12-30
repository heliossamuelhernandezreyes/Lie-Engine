extends RefCounted
# Static, upright District walls, floor at y=0 and one directional key.
# Only shadow-only MultiMeshes are cropped. The visible prism is untouched.
const PAD := 0.35
const SX := 0.505
const SY := 0.2065
const STAGGER := 0.051
const THICK := 0.051
var tables:Dictionary={}
var active := 0
var triangles := 0
var elapsed_us := 0
var cached_instances := 0

# A two-column, four-band rectangle always maps to one draw, even if
# several sectors survive. Reuse the exact transforms from the original.
func prepare(groups:Array) -> void:
    for g in groups:
        var panel:Dictionary=g.panel
        var source:MultiMesh=panel.proxies[0]
        if not tables.has(source):
            tables[source]=make_table(source,panel.placements)
        panel.sectors=tables[source]

func make_table(source:MultiMesh,placements:Array[Transform3D]) -> Array:
    var table:=[]
    table.resize(256)
    var cells:=PackedInt32Array()
    for i in source.instance_count:
        var p:=placements[i].origin
        # The stagger is smaller than the half-brick offset. No centre is
        # on the horizontal split or a course boundary.
        cells.append(1<<(int(p.x>0.0)*4+clampi(floori(p.y/(2.0*SY))+2,0,3)))
    var ranges:={255:source}
    for m in range(1,256):
        var rows:=(m&15)|(m>>4)
        var cover:=0
        for j in 4:
            if (rows&((2<<j)-1)) and (rows>>j):
                cover|=1<<j
        var key:=(cover if m&15 else 0)|((cover<<4) if m&240 else 0)
        if not ranges.has(key):
            var indices:=PackedInt32Array()
            for i in cells.size():
                if cells[i]&key:
                    indices.append(i)
            var mm:=MultiMesh.new()
            mm.mesh=source.mesh
            mm.transform_format=MultiMesh.TRANSFORM_3D
            mm.instance_count=indices.size()
            cached_instances+=indices.size()
            for i in indices.size():
                mm.set_instance_transform(i,placements[indices[i]])
            ranges[key]=mm
        table[m]=ranges[key]
    return table

# For a possible caster p, the ray to a receiver is p+t*fall with
# 0 <= t <= p.y (fall.y == -1). Each camera half-space gives a linear
# bound on t. Eliminate t, including the facing pairs at silhouette edges.
static func volume(camera:Camera3D,light:DirectionalLight3D) -> Array[Plane]:
    var planes:Array[Plane]=[]
    var fall:Vector3=-light.global_basis.z
    if fall.y>=-0.01:
        return planes
    fall/=-fall.y
    var near_side:Array[Plane]=[]
    var far_side:Array[Plane]=[]
    for plane in camera.get_frustum():
        var p:Plane=plane
        p.d+=PAD
        var k:=p.normal.dot(fall)
        if k<0.0:
            planes.append(Plane(p.normal+Vector3.UP*k,p.d))
            near_side.append(p)
        else:
            planes.append(p)
            if k>0.0:
                far_side.append(p)
    for hi in far_side:
        for lo in near_side:
            var a:float=-lo.normal.dot(fall)
            var b:float=hi.normal.dot(fall)
            planes.append(Plane(hi.normal*a+lo.normal*b,hi.d*a+lo.d*b))
    return planes

# Test the full panel first. Only cut bands intersecting a boundary.
# The inequalities are homogeneous, so the planes need no normalization.
static func mask_for(planes:Array[Plane],pose:Transform3D,fine:bool) -> int:
    var mask:=255
    for p in planes:
        var nx:=p.normal.dot(pose.basis.x)*SX
        var ny:=p.normal.y*SY
        var h:=absf(nx)*(1.0+STAGGER/SX)+absf(p.normal.dot(pose.basis.z))*THICK
        var mid:=p.normal.dot(pose.origin)-p.d
        var radius:=h+absf(nx)+4.0*absf(ny)
        if mid>radius:
            return 0
        if not fine or mid<=-radius:
            continue
        var lo:=mid-h-absf(ny)-3.0*ny
        for j in 4:
            if lo>nx:
                mask&=~(1<<j)
            if lo> -nx:
                mask&=~(16<<j)
            lo+=2.0*ny
        if mask==0:
            return 0
    return mask

func apply(groups:Array,casters:Array,planes:Array[Plane]) -> void:
    triangles=0
    active=0
    for i in groups.size():
        var g:Dictionary=groups[i]
        var panel:Dictionary=g.panel
        var caster:MultiMeshInstance3D=casters[i]
        var fine:bool=g.tier==0
        var mask:=mask_for(planes,panel.frame,fine)
        if not mask:
            if caster.visible:
                caster.visible=false
            continue
        var mm:MultiMesh=panel.sectors[mask] if fine else panel.proxies[g.tier]
        if caster.multimesh!=mm:
            caster.multimesh=mm
        if not caster.visible:
            caster.visible=true
        triangles+=mm.instance_count*12
        active+=1
