extends RefCounted
# Live preview only. Use the wall clock for missed frames and the viewport's
# GPU timer to avoid cutting quality during a CPU-bound interval or a pause.
const WINDOW:=24
const TARGET_MS:=1000.0/60.0
var samples:=0
var late:=0
var valid:=0
var expensive:=0
var headroom:=0
var streak:=0
var cooldown:=0

static func limit(fit_width:int) -> int:
    if fit_width>=1280:
        return 1280
    if fit_width>=960:
        return 960
    return mini(640,fit_width)

func reset(hold:int=0) -> void:
    samples=0
    late=0
    valid=0
    expensive=0
    headroom=0
    streak=0
    cooldown=hold

func step(width:int,cap:int,ms:float,gpu:float) -> int:
    if width>cap or width<640:
        reset(48)
        return cap
    if ms<=0.0 or not is_finite(ms) or ms>200.0:
        reset(24)
        return width
    if cooldown>0:
        cooldown-=1
        return width
    samples+=1
    late+=int(ms>TARGET_MS+1.3)
    if gpu>0.0 and is_finite(gpu):
        valid+=1
        expensive+=int(gpu>TARGET_MS-2.0)
        # Estimate a conservative cost at the next step using its area.
        var up:=960 if width==640 else 1280
        headroom+=int(gpu*up*up<14.2*width*width)
    if samples<WINDOW:
        return width
    var next:=width
    if late>=6 and (valid<18 or expensive>=6):
        streak=mini(0,streak)-1
        if streak<=-2 and width>640:
            next=960 if width==1280 else 640
    elif late<=1 and headroom>=22:
        streak=maxi(0,streak)+1
        if streak>=5 and width<cap:
            next=mini(cap,960 if width==640 else 1280)
    else:
        streak=0
    var keep:=clampi(streak,-2,5)
    reset(72 if next!=width else 0)
    if width==next:
        streak=keep
    return next
