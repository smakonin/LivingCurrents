extends Node2D
## Godot Leaves and Spiral inspired by eco-vis's original data mappings.
## Original palette values and conceptual mappings credited in docs/ORIGINAL.md.
const AUTUMN = [Color8(64,80,96),Color8(64,64,0),Color8(117,48,0),Color8(80,16,0),Color8(192,112,0),Color8(32,80,32),Color8(176,48,0)]
const SPRING = [Color8(177,160,165),Color8(225,76,104),Color8(235,206,123),Color8(153,190,196),Color8(182,143,187),Color8(237,142,120),Color8(196,228,165)]
const IDS = ["WHE","HPE","FGE","FRE","WOE","TVE","OTHER"]
const MASK_SIZE = Vector2i(132,88)
var mode := 3
var show_labels:=true
var spring_by_mode := {3:false,4:true}
var selected_id := ""
var selected_label := "All devices"
var frame: Dictionary = {}
var leaf_specs: Array[Dictionary] = []
var rays: Array[Dictionary] = []
var masks: Array[ImageTexture] = []
var rng := RandomNumberGenerator.new()
var message := "Awaiting electrical history"
var unavailable_bins := 0
var load_count := 0

func _ready() -> void:
    make_masks()

func select_mode(next: int) -> void:
    mode = next
    queue_redraw()

func toggle_palette() -> void:
    spring_by_mode[mode] = not spring_by_mode[mode]
    queue_redraw()

func cycle_selection(direction: int) -> void:
    var options: Array = [""]
    for d in frame.get("electricity_devices",[]):
        if d.role=="load":
            options.append(d.id)
    var i := options.find(selected_id)
    selected_id=options[posmod(i+direction,options.size())]
    set_frame(frame)

func clear_selection() -> void:
    selected_id=""
    set_frame(frame)

func make_masks() -> void:
    # Pre-render six interior stipple and six aura variants as alpha textures.
    # Geometry follows original's tapered Bezier-inspired leaf / surrounding aura.
    var pattern := RandomNumberGenerator.new()
    pattern.seed=2011
    for variant in range(12):
        var aura := variant>=6
        var im := Image.create(MASK_SIZE.x,MASK_SIZE.y,false,Image.FORMAT_RGBA8)
        im.fill(Color(1,1,1,0))
        var bend := pattern.randf_range(-.16,.23)
        var halfwidth := pattern.randf_range(.16,.23)
        var count := 15000 if aura else 6000
        for point in range(count):
            var t := pattern.randf_range(-.12,1.12) if aura else pattern.randf()
            var q := clampf(t,0,1)
            var x := t-.5
            var center := bend*q*q
            var width_at := halfwidth*sin(PI*q)
            var y := center
            var alpha := 0.0
            if aura:
                var side := -1 if pattern.randf()<.5 else 1
                var distance := pattern.randf_range(0,.37)
                y += side*(width_at+distance)
                alpha=pow(1.0-distance/.37,1.7)*.17*clampf(1.0-abs(t-q)/.12,0,1)
            else:
                var u := pattern.randf_range(-1,1)
                y += u*width_at
                alpha=(1.0-abs(u))*.33
            var px := clampi(roundi((x/1.45+.5)*(MASK_SIZE.x-1)),0,MASK_SIZE.x-1)
            var py := clampi(roundi((y/1.05+.5)*(MASK_SIZE.y-1)),0,MASK_SIZE.y-1)
            var old := im.get_pixel(px,py).a
            im.set_pixel(px,py,Color(1,1,1,1.0-(1.0-old)*(1.0-alpha)))
        masks.append(ImageTexture.create_from_image(im))

static func selected_pair(devices: Array, id: String) -> Array:
    var total: Dictionary={}
    var selected: Dictionary={}
    for d in devices:
        if d.role=="total":
            total=d
        elif d.id==id:
            selected=d
    if total.is_empty() or selected.is_empty():
        return []
    var rem: Array=[]
    var part: Array=[]
    for i in range(24):
        var t: Variant=total.hourly_wh[i]
        var a: Variant=selected.hourly_wh[i]
        if t==null or a==null or float(t)<=0 or float(a)>float(t):
            rem.append(null); part.append(null)
        else:
            rem.append(float(t)-float(a)); part.append(a)
    return [{"id":total.id,"label":"Remainder of "+str(total.label),"role":"load","hourly_wh":rem},
            {"id":selected.id,"label":selected.label,"role":"load","hourly_wh":part}]

func set_frame(f: Dictionary) -> void:
    frame = f
    leaf_specs.clear()
    rays.clear()
    unavailable_bins=0
    load_count=0
    var devices: Array = f.get("electricity_devices",[])
    if devices.is_empty():
        message = "Electricity device history unavailable"
        queue_redraw()
        return
    var loads: Array = devices.filter(func(d): return d.role=="load")
    load_count=loads.size()
    if loads.is_empty():
        loads = devices.filter(func(d): return d.role=="total")
        selected_id=""
        message = "Aggregate electricity only"
    else:
        message = "Electricity by device"
    if loads.is_empty():
        queue_redraw()
        return
    if selected_id!="":
        var pair:=selected_pair(devices,selected_id)
        if pair.is_empty():
            selected_label="Selected device or matching aggregate unavailable"
            message=selected_label
            queue_redraw()
            return
        loads=pair
        selected_label=str(pair[1].label)+" vs "+str(pair[0].label)
        for v in pair[1].hourly_wh:
            if v==null:
                unavailable_bins+=1
    else:
        selected_label="All devices"
    rng.seed = int(f.get("ts_ms",0))/3600000
    for hour in range(24):
        var ordered := loads.duplicate()
        if selected_id=="":
            ordered.sort_custom(func(a,b): return float(a.hourly_wh[hour] if a.hourly_wh[hour]!=null else -1)>float(b.hourly_wh[hour] if b.hourly_wh[hour]!=null else -1))
        for d in ordered:
            var value: Variant = d.hourly_wh[hour]
            if value==null:
                continue
            var n := mini(48,int(float(value)/100.0+1.0))
            if selected_id!="":
                var whole: float=float(loads[0].hourly_wh[hour])+float(loads[1].hourly_wh[hour])
                if whole<=0:
                    continue
                var selected_n:=clampi(ceili(20*float(loads[1].hourly_wh[hour])/whole),0,20)
                n=selected_n if d.id==loads[1].id else 20-selected_n
            for j in range(n):
                if leaf_specs.size()>=2200:
                    break
                var scale := rng.randf_range(.6,1.0)*rng.randf_range(.09,.145)
                var position:=Vector2(rng.randf(),rng.randf())
                var rotation:=rng.randf_range(0,TAU)
                if selected_id!="":
                    position=Vector2((hour%6+1)/7.0,(floori(hour/6.0)+.65)/4.0)+Vector2(rng.randf_range(-.028,.028),rng.randf_range(-.025,.025))
                    rotation=rng.randf_range(-.45,.45) if d.id==loads[0].id else rng.randf_range(.95,2.1)
                    scale*=.82
                var mask:=rng.randi_range(0,5) + (6 if rng.randf()<.3 and selected_id=="" else 0)
                leaf_specs.append({"p":position,"angle":rotation,"scale":scale,"mask":mask,"id":d.id})
    var spiral_order:=loads.duplicate()
    if selected_id=="":
        spiral_order.sort_custom(func(a,b): return sum_wh(a.hourly_wh)<sum_wh(b.hourly_wh))
    for hour in range(24):
        for sub in range(15):
            var t := float(sub)/15
            var theta := TAU*(float(hour)+t)/24.0-PI/2
            var r := 0.0
            var segments: Array[Dictionary] = []
            for d in spiral_order:
                var a: Variant = d.hourly_wh[hour]
                var b: Variant = d.hourly_wh[(hour+1)%24]
                if a==null or b==null:
                    continue
                var p := t*t*(3.0-2.0*t) # original cubic interpolation
                var v := lerpf(float(a),float(b),p)/100+1
                var length := (-r+sqrt(r*r+2*v))/2.0
                segments.append({"start":r,"end":r+length,"id":d.id})
                r += length
            rays.append({"angle":theta,"segments":segments,"max_radius":r})
    queue_redraw()

func color_for(id: String) -> Color:
    var spring: bool=spring_by_mode[mode]
    var i:=IDS.find(id)
    if i>=0:
        return SPRING[i] if spring else AUTUMN[i]
    if id=="MAIN":
        return SPRING[0] if spring else AUTUMN[0]
    # Extended palettes allow more than seven distinct device IDs.
    var hue:=float(absi(id.hash())%360)/360
    return Color.from_hsv(hue,.35 if spring else .79,.86 if spring else .54)

func sum_wh(values: Array) -> float:
    var total := 0.0
    for value in values:
        if value!=null:
            total+=float(value)
    return total

func _draw() -> void:
    var vs := get_viewport_rect().size
    var spring: bool=spring_by_mode[mode]
    draw_rect(Rect2(Vector2.ZERO,vs),Color8(248,233,226) if spring else Color8(20,10,3))
    if mode==3:
        for leaf in leaf_specs:
            var s: float = leaf.scale*vs.x
            var size:=Vector2(s,s*.67)
            var c:=color_for(leaf.id)
            c.a=.92
            draw_set_transform(Vector2(leaf.p)*vs,leaf.angle)
            draw_texture_rect(masks[leaf.mask],Rect2(-size/2,size),false,c)
        draw_set_transform(Vector2.ZERO)
    else:
        var max_r := 1.0
        for ray in rays:
            max_r=maxf(max_r,ray.max_radius)
        var scale_to_view := minf(vs.x,vs.y)*.44/max_r
        var center := vs/2
        for ray in rays:
            var direction := Vector2.from_angle(ray.angle)
            for segment in ray.segments:
                var c := color_for(segment.id)
                c.a=.86
                draw_line(center+direction*float(segment.start)*scale_to_view,
                    center+direction*float(segment.end)*scale_to_view,c,2.0,true)
    if show_labels and leaf_specs.is_empty() and rays.is_empty():
        var ink := Color("#333333") if spring else Color.WHITE
        draw_string(ThemeDB.fallback_font,vs/2-Vector2(160,0),message,HORIZONTAL_ALIGNMENT_LEFT,-1,20,ink)
