extends Node2D
## Small semi-Lagrangian velocity / RGB dye prototype with pressure projection.
## Not the original MSA still-fluid numerical solver. See docs/ORIGINAL.md.
const W = 120
const H = 68
const N = W * H
const TICK = 1.0 / 20.0
const M = preload("res://mapping.gd")
var velocity := PackedVector2Array()
var velocity_next := PackedVector2Array()
var dye := PackedVector3Array()
var dye_next := PackedVector3Array()
var pressure := PackedFloat32Array()
var pressure_next := PackedFloat32Array()
var div := PackedFloat32Array()
var texture: ImageTexture
var pixels: Image
var agents: Array[Dictionary] = []
var sparks: Array[Dictionary] = []
var inverse := false
var rng := RandomNumberGenerator.new()
var tick_accum := 0.0
var sim_steps := 0
var counts_now: Array[int] = [0,0,0]
var view_size := Vector2(1280,720)

func _ready() -> void:
    rng.seed = 2011
    velocity.resize(N); velocity_next.resize(N)
    dye.resize(N); dye_next.resize(N)
    pressure.resize(N); pressure_next.resize(N); div.resize(N)
    pixels = Image.create(W,H,false,Image.FORMAT_RGB8)
    pixels.fill(Color.BLACK)
    texture = ImageTexture.create_from_image(pixels)
    texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

func reset_mode(value: bool) -> void:
    if inverse == value:
        return
    inverse = value
    clear_artwork()

func clear_artwork() -> void:
    agents.clear(); sparks.clear()
    counts_now = [0,0,0]
    velocity.fill(Vector2.ZERO)
    velocity_next.fill(Vector2.ZERO)
    dye.fill(Vector3.ZERO)
    dye_next.fill(Vector3.ZERO)
    if pixels!=null:
        pixels.fill(Color.BLACK)
        texture.update(pixels)
    queue_redraw()

func set_counts(target: Array[int]) -> void:
    counts_now = target.duplicate()
    for kind in range(3):
        var count := 0
        for a in agents:
            if a.kind == kind:
                count += 1
        while count > target[kind]:
            for j in range(agents.size()):
                if agents[j].kind == kind:
                    agents.remove_at(j)
                    count -= 1
                    break
        while count < target[kind]:
            var p := Vector2(rng.randf_range(2,W-3),rng.randf_range(2,H-3))
            var direction := Vector2(1 if rng.randf()>.5 else -1,1 if rng.randf()>.5 else -1)
            var agent := {"kind":kind,"p":p,"dir":direction,"clock":0.0,"duration":1.0,"begin":p,"c1":p,"c2":p,"end":p}
            if not inverse and kind == 1:
                water_path(agent)
            agents.append(agent)
            count += 1

func water_path(a: Dictionary) -> void:
    var p: Vector2 = a.p
    var end := p + Vector2(rng.randf_range(-25,25),rng.randf_range(-14,14))
    var normal := (end-p).orthogonal()
    a.begin = p
    a.c1 = p + normal
    a.c2 = end + normal
    a.end = end
    a.clock = 0.0
    a.duration = maxf(1.2, p.distance_to(end) / 4.5)

func cell(p: Vector2) -> int:
    return clampi(roundi(p.y),1,H-2)*W+clampi(roundi(p.x),1,W-2)

func inject() -> void:
    for a in agents:
        var old: Vector2 = a.p
        var p := old
        var kind: int = a.kind
        if inverse or kind == 2:
            p += Vector2(a.dir) * (0.18 if inverse else 0.23)
            if p.x <= 1.0 or p.x >= W-2:
                a.dir.x *= -1
            if p.y <= 1.0 or p.y >= H-2:
                a.dir.y *= -1
            p = p.clamp(Vector2.ONE,Vector2(W-2,H-2))
        elif kind == 0:
            p += Vector2(rng.randf_range(-1.4,1.4),rng.randf_range(-1.4,1.4))
            p = p.clamp(Vector2.ONE,Vector2(W-2,H-2))
        else:
            a.clock += TICK
            if a.clock >= a.duration:
                water_path(a)
            var t := clampf(float(a.clock)/float(a.duration),0,1)
            var omt := 1.0-t
            p = Vector2(a.begin)*(omt*omt*omt) + Vector2(a.c1)*(3*omt*omt*t) + Vector2(a.c2)*(3*omt*t*t) + Vector2(a.end)*(t*t*t)
            p = p.clamp(Vector2.ONE,Vector2(W-2,H-2))
        a.p = p
        var i := cell(p)
        var col := Color.from_hsv(M.HUES[kind],1.0,1.0)
        dye[i] += Vector3(col.r,col.g,col.b)*(0.18 if inverse else 0.6)
        velocity[i] = (velocity[i]+(p-old)*0.52).limit_length(2.0)
        if not inverse and sparks.size()<1800:
            sparks.append({"p":p,"old":p,"alpha":rng.randf_range(.25,.8)})

func sample_v(a: PackedVector2Array,p: Vector2) -> Vector2:
    var x := clampf(p.x,0,W-1.001)
    var y := clampf(p.y,0,H-1.001)
    var i := floori(y)*W+floori(x)
    var fx: float = x-floorf(x); var fy: float = y-floorf(y)
    return a[i].lerp(a[i+1],fx).lerp(a[i+W].lerp(a[i+W+1],fx),fy)

func sample_d(a: PackedVector3Array,p: Vector2) -> Vector3:
    var x := clampf(p.x,0,W-1.001)
    var y := clampf(p.y,0,H-1.001)
    var i := floori(y)*W+floori(x)
    var fx: float = x-floorf(x); var fy: float = y-floorf(y)
    return a[i].lerp(a[i+1],fx).lerp(a[i+W].lerp(a[i+W+1],fx),fy)

func step() -> void:
    inject()
    # Advect velocity, then project for approximately divergence-free flow.
    for y in range(1,H-1):
        for x in range(1,W-1):
            var i := y*W+x
            velocity_next[i] = sample_v(velocity,Vector2(x,y)-velocity[i])*0.975
    var swap_v := velocity
    velocity = velocity_next
    velocity_next = swap_v
    pressure.fill(0.0)
    pressure_next.fill(0.0)
    for y in range(1,H-1):
        for x in range(1,W-1):
            var i := y*W+x
            div[i] = 0.5*(velocity[i+1].x-velocity[i-1].x+velocity[i+W].y-velocity[i-W].y)
    for iteration in range(6):
        for y in range(1,H-1):
            for x in range(1,W-1):
                var i := y*W+x
                pressure_next[i]=(pressure[i-1]+pressure[i+1]+pressure[i-W]+pressure[i+W]-div[i])*0.25
        var swap_p := pressure
        pressure = pressure_next
        pressure_next = swap_p
    for y in range(1,H-1):
        for x in range(1,W-1):
            var i := y*W+x
            velocity[i]-=Vector2(pressure[i+1]-pressure[i-1],pressure[i+W]-pressure[i-W])*0.5
            var adv := sample_d(dye,Vector2(x,y)-velocity[i])
            var near := (dye[i-1]+dye[i+1]+dye[i-W]+dye[i+W])*0.25
            dye_next[i] = adv.lerp(near,.04)*.997
    var swap_d := dye
    dye = dye_next
    dye_next = swap_d
    for y in range(H):
        for x in range(W):
            var d := dye[y*W+x]
            pixels.set_pixel(x,y,Color(1.0-exp(-d.x),1.0-exp(-d.y),1.0-exp(-d.z),1))
    texture.update(pixels)
    for j in range(sparks.size()-1,-1,-1):
        var s := sparks[j]
        s.old = s.p
        s.p = (Vector2(s.p) + sample_v(velocity,s.p)*0.8).clamp(Vector2.ZERO,Vector2(W-1,H-1))
        s.alpha *= .985
        if s.alpha < .025:
            sparks.remove_at(j)
    sim_steps += 1
    queue_redraw()

func _process(delta: float) -> void:
    tick_accum += minf(delta,.2)
    if tick_accum >= TICK:
        tick_accum = fmod(tick_accum,TICK)
        step()

func _draw() -> void:
    view_size = get_viewport_rect().size
    if texture != null:
        draw_texture_rect(texture,Rect2(Vector2.ZERO,view_size),false)
    if not inverse:
        var scale_to_view := view_size / Vector2(W,H)
        for s in sparks:
            draw_line(Vector2(s.old)*scale_to_view,Vector2(s.p)*scale_to_view,Color(1,1,1,s.alpha*.66),1.0,true)
