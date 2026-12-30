extends RefCounted
# The screen, application window, fitted image and internal raster can all
# have different sizes. All public sizes are pixel counts, never logical DPI.
const NEAR := 24.0
const FAR := 8.0
const HYSTERESIS := 0.12
const MAX_WIDTH := 1280
const MIN_WIDTH := 320

static func fit(area: Vector2i) -> Vector2i:
    var w:=maxi(1,mini(area.x,floori(area.y*1.6)))
    return Vector2i(w,maxi(1,floori(w*0.625)))

# The full UI and the drawable window have the same bounds in two
# coordinate systems. Use the actual ratio, including aspect expansion.
static func window_pixels(stage:Vector2, canvas:Vector2, window:Vector2i) -> Vector2i:
    var scale:=Vector2(window)/canvas.max(Vector2.ONE)
    var area:=Vector2i((stage*scale).round()).min(window).max(Vector2i.ONE)
    return fit(area)

static func raster(pixels: Vector2i) -> Vector2i:
    var w:=clampi((fit(pixels).x/16)*16,MIN_WIDTH,MAX_WIDTH)
    return Vector2i(w,w*5/8)

static func visible_height(image: Vector2i, internal: Vector2i) -> int:
    return maxi(1,mini(fit(image).y,internal.y))

# Recompute from the closest depth of the oriented wall, not its centroid.
# Keep nearby walls detailed even when their centre leaves the view.
static func width_px(camera_pos: Vector3, back: Vector3, pose: Transform3D, half: Vector3, scale_px: float, cone: float) -> float:
    var local_back: Vector3 = (back * pose.basis).abs()
    var rel:=camera_pos-pose.origin
    var z: float = rel.dot(back)-half.dot(local_back)
    # Every visible point has positive depth >= distance * cos(diagonal FOV/2).
    # This also avoids selecting near detail for distant walls behind the eye.
    z=maxf(z,(rel.length()-half.length())*cone)
    return scale_px/maxf(z,0.01)

static func level(px: float, old: int) -> int:
    if old<0:
        return 0 if px>=NEAR else (1 if px>=FAR else 2)
    if px >= NEAR*(1.0+(-HYSTERESIS if old==0 else HYSTERESIS)):
        return 0
    if px < FAR*(1.0+(HYSTERESIS if old==2 else -HYSTERESIS)):
        return 2
    return 1

# Rectangles only join vertically when both endpoints coincide. Never cross a
# transparent doorway. Level 1 retains stagger. Level 2 omits subpixel joints.
static func rectangles(cells: Image, tier: int) -> Array[Rect2i]:
    var rects: Array[Rect2i]=[]
    var previous: Dictionary={}
    for row in cells.get_height():
        var current: Dictionary={}
        var col:=0
        while col<cells.get_width():
            if cells.get_pixel(col,row).r<=0.0:
                col+=1
                continue
            var start:=col
            col+=1
            if tier>0:
                while col<cells.get_width() and cells.get_pixel(col,row).r>0.0:
                    col+=1
            var key:=Vector2i(start,col)
            if tier==2 and previous.has(key):
                var id:int=previous[key]
                var rect:=rects[id]
                rect.size.y+=1
                rects[id]=rect
                current[key]=id
            else:
                current[key]=rects.size()
                rects.append(Rect2i(start,row,col-start,1))
        previous=current
    return rects

static func compile_casters(cells: Image, box: BoxMesh, step: Vector2, shift: float, y_bias: float) -> Dictionary:
    # Store the near transforms while creating each unique template. This
    # avoids GPU readback and works even with Godot's dummy renderer.
    var placements:Array[Transform3D]=[]
    var levels:Array[MultiMesh]=[]
    var center:=Vector2(cells.get_size())*0.5
    for tier in 3:
        var ranges:=rectangles(cells,tier)
        var mm:=MultiMesh.new()
        mm.mesh=box
        mm.transform_format=MultiMesh.TRANSFORM_3D
        mm.instance_count=ranges.size()
        for i in ranges.size():
            var r:=ranges[i]
            var xy:Vector2=(Vector2(r.position)+0.5*Vector2(r.size)-center)*step
            if tier!=2:
                xy.x+=shift if r.position.y%2 else -shift
            var scale_factor:=Vector3(1.0+(r.size.x-1)*step.x/box.size.x,1.0+(r.size.y-1)*step.y/box.size.y,1.0)
            var pose:=Transform3D(Basis.from_scale(scale_factor),Vector3(xy.x,xy.y+y_bias,0))
            mm.set_instance_transform(i,pose)
            if tier==0:
                placements.append(pose)
        levels.append(mm)
    return {"proxies":levels,"placements":placements}
