extends RefCounted

const IDS := ["overview","close","macro","fixed"]
const LABELS := ["General","Cerca","Macro","Mi vista"]

# Each sample depends only on the route, phase and saved camera, never FPS.
# The two building scenes share a central house at the world origin.
static func pose(scene: int, route: String, step: int, count: int, base: Dictionary) -> Array:
    var phase := TAU * step / count
    var sine := sin(phase)
    var cosine := cos(phase)
    var focus := Vector3(base.focus[0],base.focus[1],base.focus[2])
    if route=="fixed":
        return [base.yaw,base.pitch,base.distance,focus]
    if route=="edge":
        # Orbit around the right end cap, from the front to the rear.
        return [90.0-58.0*cosine,13.0+11.0*sine,0.61,Vector3(1.91,0.32,0.0)]
    if route=="macro":
        # Stand off 3.6–5.2 cm from the envelope, centred on the front face.
        return [13.0*sine,5.0*cosine,0.094+0.008*cosine,Vector3.ZERO]
    if route=="overview":
        return [base.yaw+26.0*sine,base.pitch,base.distance*(0.85+0.15*cosine),focus]
    match scene:
        0:
            return [70.0*sine,11.0+22.0*cosine,0.17+0.022*cosine,Vector3.ZERO]
        1:
            return [38.0*cosine,13.0+7.0*sine,0.42+0.15*sine,
                    Vector3(1.32*sine,0.33+0.08*cosine,0)]
        _:
            # Fly over the lintel of the front wall and look back from
            # inside. Rise above the last course before crossing the wall.
            var crest := sine*sine
            var yaw := 90.0-46.0*cosine
            var pitch := 27.0+50.0*crest
            var distance := 0.49+0.51*crest
            return [yaw,pitch,distance,Vector3(0.31*sine,1.41+0.16*cosine,1.01)]

static func apply(w, sample: Array, reset: bool=false) -> void:
    w.yaw=sample[0]
    w.pitch=sample[1]
    w.distance=sample[2]
    w.focus=sample[3]
    w.update_view(reset)

static func record(w) -> Array:
    return [w.yaw,w.pitch,w.distance,w.focus.x,w.focus.y,w.focus.z]
