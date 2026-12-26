extends Node2D
## First Godot interpretations of eco-vis Leaves and Spiral.
## Original palette values / conceptual mappings attributed in docs/ORIGINAL.md.
const AUTUMN = [Color8(64,80,96),Color8(64,64,0),Color8(117,48,0),Color8(80,16,0),Color8(192,112,0),Color8(32,80,32),Color8(176,48,0)]
const SPRING = [Color8(177,160,165),Color8(225,76,104),Color8(235,206,123),Color8(153,190,196),Color8(182,143,187),Color8(237,142,120),Color8(196,228,165)]
const IDS = ["WHE","HPE","FGE","FRE","WOE","TVE","OTHER"]
var mode := 3
var frame: Dictionary = {}
var leaf_specs: Array[Dictionary] = []
var rays: Array[Dictionary] = []
var rng := RandomNumberGenerator.new()
var message := "Awaiting electrical history"

func select_mode(next: int) -> void:
    mode = next
    queue_redraw()

func set_frame(f: Dictionary) -> void:
    frame = f
    leaf_specs.clear()
    rays.clear()
    var devices: Array = f.get("electricity_devices",[])
    if devices.is_empty():
        message = "Electricity device history unavailable"
        queue_redraw()
        return
    var loads: Array = devices.filter(func(d): return d.role=="load")
    if loads.is_empty():
        loads = devices.filter(func(d): return d.role=="total")
        message = "Aggregate electricity only"
    else:
        message = "Household electricity by device"
    if loads.is_empty():
        queue_redraw()
        return
    # Original palette is indexed per utility/device. Unknown IDs get a stable color.
    rng.seed = int(f.get("ts_ms",0))/3600000
    for hour in range(24):
        var ordered := loads.duplicate()
        ordered.sort_custom(func(a,b): return float(a.hourly_wh[hour] if a.hourly_wh[hour]!=null else -1)>float(b.hourly_wh[hour] if b.hourly_wh[hour]!=null else -1))
        for d in ordered:
            var value: Variant = d.hourly_wh[hour]
            if value==null:
                continue
            var n := mini(48,int(float(value)/100.0+1.0))
            for j in range(n):
                if leaf_specs.size()>=2200:
                    break
                var scale := rng.randf_range(.6,1.0)*rng.randf_range(.075,.115)
                leaf_specs.append({"p":Vector2(rng.randf(),rng.randf()),"angle":rng.randf_range(0,TAU),"scale":scale,"bend":rng.randf_range(-.18,.32),"color":AUTUMN[color_index(d.id)]})
    loads.sort_custom(func(a,b): return sum_wh(a.hourly_wh)<sum_wh(b.hourly_wh))
    for hour in range(24):
        for sub in range(15):
            var t := float(sub)/15
            var theta := TAU*(float(hour)+t)/24.0-PI/2
            var r := 0.0
            var segments: Array[Dictionary] = []
            for d in loads:
                var a: Variant = d.hourly_wh[hour]
                var b: Variant = d.hourly_wh[(hour+1)%24]
                if a==null or b==null:
                    continue
                var p := t*t*(3.0-2.0*t) # source's cubic easing
                var v := lerpf(float(a),float(b),p)/100+1
                var length := (-r+sqrt(r*r+2*v))/2.0
                segments.append({"start":r,"end":r+length,"color":SPRING[color_index(d.id)]})
                r += length
            rays.append({"angle":theta,"segments":segments,"max_radius":r})
    queue_redraw()

func color_index(id: String) -> int:
    var i := IDS.find(id)
    return i if i>=0 else absi(id.hash())%AUTUMN.size()

func sum_wh(values: Array) -> float:
    var total := 0.0
    for value in values:
        if value!=null:
            total+=float(value)
    return total

func leaf_polygon(bend: float) -> PackedVector2Array:
    var pts := PackedVector2Array()
    for side in [-1.0,1.0]:
        for i in range(21):
            var t := float(i)/20.0 if side<0 else 1.0-float(i)/20.0
            var x := -0.5+t
            var y: float = side * sin(t*PI)*.18 + bend*t*t
            pts.append(Vector2(x,y))
    return pts

func _draw() -> void:
    var vs := get_viewport_rect().size
    if mode==3:
        draw_rect(Rect2(Vector2.ZERO,vs),Color8(20,10,3))
        for leaf in leaf_specs:
            var poly := leaf_polygon(leaf.bend)
            var s: float = leaf.scale*vs.x
            for i in range(poly.size()):
                poly[i] = (poly[i]*s).rotated(leaf.angle)+Vector2(leaf.p)*vs
            var c: Color = leaf.color
            c.a = .50
            draw_colored_polygon(poly,c)
    else:
        draw_rect(Rect2(Vector2.ZERO,vs),Color8(248,233,226))
        var max_r := 1.0
        for ray in rays:
            max_r=maxf(max_r,ray.max_radius)
        var scale_to_view := minf(vs.x,vs.y)*.44/max_r
        var center := vs/2
        for ray in rays:
            var direction := Vector2.from_angle(ray.angle)
            for segment in ray.segments:
                var c: Color = segment.color
                c.a=.82
                draw_line(center+direction*float(segment.start)*scale_to_view,
                    center+direction*float(segment.end)*scale_to_view,c,2.0,true)
    if leaf_specs.is_empty() and rays.is_empty():
        var ink := Color.WHITE if mode==3 else Color("#333333")
        draw_string(ThemeDB.fallback_font,vs/2-Vector2(160,0),message,HORIZONTAL_ALIGNMENT_LEFT,-1,20,ink)
