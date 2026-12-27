extends Node2D
## Constellations of Consumption (2026): a new data-driven artwork.
## One data star per disjoint reported load. Positions are stable per source.
const CORE_REF_WH := 1000.0
const HALO_REF_W := 2000.0
const COLORS := [Color("#83d8ff"),Color("#ffd49a"),Color("#c1a8ff"),Color("#77e7ca"),Color("#f6a9c9"),Color("#e6efff")]
const ALT := [Color("#ffcb78"),Color("#ff9e83"),Color("#f7e1b9"),Color("#ffd0a6"),Color("#e6aaff"),Color("#f6f2dc")]
var stars: Array[Dictionary]=[]
var positions: Dictionary={}
var glows: Dictionary={}
var selected_id := ""
var selected_label := "All appliances"
var unavailable_bins := 0
var warm := false
var background := PackedVector2Array()
var background_sizes := PackedFloat32Array()
var sky_texture: ImageTexture
var current_frame: Dictionary={}
var sky_seconds:=0.0

func _ready() -> void:
    var rng:=RandomNumberGenerator.new()
    rng.seed=502612
    for i in range(430):
        background.append(Vector2(rng.randf(),rng.randf()))
        background_sizes.append(rng.randf_range(.3,1.15))
    # Soft, fixed decorative nebula, not a measurement or randomized telemetry.
    var img:=Image.create(320,180,false,Image.FORMAT_RGBA8)
    for y in range(180):
        for x in range(320):
            var p:=Vector2(float(x)/320.0,float(y)/180.0)
            var a:=exp(-pow(p.distance_to(Vector2(.20,.62))/.40,2.0))
            var b:=exp(-pow(p.distance_to(Vector2(.79,.28))/.31,2.0))
            var band:=exp(-pow((p.y-.84+.65*p.x)/.22,2.0))
            var grain:=rng.randf_range(0.0,.008)
            img.set_pixel(x,y,Color(.014+.025*a+.018*b+.015*band+grain,.025+.029*a+.009*b+.012*band+grain,.065+.073*a+.058*b+.035*band+grain))
    sky_texture=ImageTexture.create_from_image(img)

static func metrics(d: Dictionary) -> Dictionary:
    var bins: Array=d.get("hourly_wh",[])
    var total:=0.0
    var missing:=24-bins.size()
    for v in bins:
        if v==null: missing+=1
        else: total+=float(v)
    var rate: Variant=d.get("rate_w")
    var quality: String=d.get("quality","observed")
    # Derived/filled/flagged readings do not look like measured power.
    var known: bool=rate!=null and quality=="observed"
    return {"wh":total,"missing":missing,"rate":rate if known else null,
        "radius":sqrt(total/CORE_REF_WH)*13.0 if missing==0 else 0.0,
        "glow":clampf(sqrt(float(rate)/HALO_REF_W),0,1) if known else 0.0,
        "quality":quality}

func clear_source() -> void:
    positions.clear()
    glows.clear()
    selected_id=""
    set_frame({})

func set_frame(f: Dictionary) -> void:
    current_frame=f
    stars.clear()
    var loads: Array=f.get("electricity_devices",[]).filter(func(d):return d.role=="load")
    # A total is never double-counted as a load. No fake history for bare summaries.
    if loads.is_empty():
        loads=f.get("electricity_devices",[]).filter(func(d):return d.role=="total")
    loads.sort_custom(func(a,b):return str(a.id)<str(b.id))
    for d in loads:
        var id: String=d.id
        if not positions.has(id):
            positions[id]=position_for(id)
        var m:=metrics(d)
        if not glows.has(id): glows[id]=m.glow
        if m.rate==null: glows[id]=0.0
        stars.append({"id":id,"label":d.label,"bins":d.hourly_wh,"m":m,"p":positions[id]})
    if not stars.any(func(s):return s.id==selected_id): selected_id=""
    update_selection()
    queue_redraw()

func position_for(id: String) -> Vector2:
    var rng:=RandomNumberGenerator.new()
    rng.seed=absi(id.hash())+20261226
    var best:=Vector2(.5,.5)
    var best_score:=-1.0
    # Best-candidate spacing in roughly 16:9 artwork coordinates. Existing
    # placements are retained if a device is absent temporarily or order changes.
    for i in range(96):
        var p:=Vector2(rng.randf_range(.12,.88),rng.randf_range(.23,.78))
        var score:=10.0
        for q in positions.values():
            var d: Vector2=(p-q)*Vector2(1.78,1.0)
            score=minf(score,d.length())
        if score>best_score:
            best_score=score
            best=p
        if score>.25: break
    return best

func cycle_selection(direction: int) -> void:
    var ids: Array=[""]
    for s in stars: ids.append(s.id)
    selected_id=ids[posmod(ids.find(selected_id)+direction,ids.size())]
    update_selection()

func clear_selection() -> void:
    selected_id=""
    update_selection()

func toggle_palette() -> void:
    warm=not warm
    queue_redraw()

func update_selection() -> void:
    unavailable_bins=0
    selected_label="All appliances · %d stars" % stars.size()
    for s in stars:
        if s.id==selected_id:
            var m: Dictionary=s.m
            var energy: String="%.0f Wh / 24h" % m.wh if m.missing==0 else "partial history · %d hour(s) unavailable" % m.missing
            var power: String="%.0f W now" % m.rate if m.rate!=null else "current rate unavailable"
            selected_label="%s · %s · %s" % [s.label,energy,power]
            unavailable_bins=m.missing
            break
    queue_redraw()

func _unhandled_input(event: InputEvent) -> void:
    if not visible or not event is InputEventMouseButton or not event.pressed or event.button_index!=MOUSE_BUTTON_LEFT:
        return
    var hit := ""
    var best:=42.0
    var size:=get_viewport_rect().size
    for s in stars:
        var p: Vector2=s.p*size
        var d:=p.distance_to(event.position)
        if d<best:
            best=d
            hit=s.id
    if hit!="":
        selected_id="" if selected_id==hit else hit
        update_selection()
        get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
    if not visible: return
    sky_seconds+=delta
    for s in stars:
        glows[s.id]=lerpf(float(glows.get(s.id,0.0)),float(s.m.glow),1.0-exp(-delta*3.5))
    queue_redraw()

func star_color(id: String) -> Color:
    var colors: Array=ALT if warm else COLORS
    return colors[absi(id.hash())%colors.size()]

static func twinkle(rate: Variant,id: String,time: float) -> float:
    if rate==null or float(rate)<=0.0: return 1.0
    var phase:=float(absi(id.hash())%360)*PI/180.0
    # Smooth, independent scintillation, without rapid flashing. The power
    # determines how noticeable it is, but the daily core geometry never pulses.
    var amplitude:=.22*clampf(sqrt(float(rate)/400.0),.08,1.0)
    return 1.0+amplitude*(.65*sin(time*3.8+phase)+.35*sin(time*6.1+phase*1.7))

static func six_points(p:Vector2,r:float) -> PackedVector2Array:
    var points:=PackedVector2Array()
    # 6 points / 12 vertices, angular spacing 30 degrees; polygon area
    # equals a circle of radius r, preserving the area-based Wh mapping.
    var outer:=r*sqrt(PI/(3.0*.48))
    for i in range(12):
        var a:float=-PI/2.0+float(i)*TAU/12.0
        points.append(p+Vector2(cos(a),sin(a))*outer*(1.0 if i%2==0 else .48))
    return points

func draw_glow(p: Vector2,r: float,color: Color,strength: float) -> void:
    if strength<=.001: return
    for i in range(18,0,-1):
        var t:=float(i)/18.0
        var c:=color
        c.a=strength*.075*pow(1.0-t,1.4)+.002*strength
        draw_circle(p,r*t,c,true,-1,true)

func _draw() -> void:
    var size:=get_viewport_rect().size
    var scale_factor:=clampf(size.y/720.0,.65,2.0)
    var font:=ThemeDB.fallback_font
    draw_rect(Rect2(Vector2.ZERO,size),Color("#070d1d"))
    if sky_texture!=null: draw_texture_rect(sky_texture,Rect2(Vector2.ZERO,size),false)
    for i in range(background.size()):
        var radius:=background_sizes[i]*scale_factor
        draw_circle(background[i]*size,radius,Color(.65,.78,.94,.10+radius*.14),true,-1,true)
    if stars.is_empty():
        draw_string(font,Vector2(size.x*.5-172,size.y*.5),"Waiting for electricity device history",HORIZONTAL_ALIGNMENT_LEFT,-1,17,Color("#a8bdd1"))
        return
    for s in stars:
        var p: Vector2=s.p*size
        var m: Dictionary=s.m
        var c:=star_color(s.id)
        var r:=minf(float(m.radius),34.0)*scale_factor
        var strength: float=glows.get(s.id,0.0)
        var scintillation:=twinkle(m.rate,s.id,sky_seconds)
        var luminance:=clampf(strength*scintillation,0.0,1.22)
        draw_glow(p,26.0*scale_factor+r+luminance*60.0*scale_factor,c,luminance)
        if luminance>.005:
            # Three diagonal diffraction axes make six fine points.
            for axis in range(3):
                var direction:=Vector2.from_angle(-PI/2.0+axis*PI/3.0)
                var length:float=r*1.48+(8.0+luminance*40.0)*scale_factor
                var shimmer:=Color(c,.55*luminance)
                draw_line(p-direction*length,p+direction*length,shimmer,1.2,true)
                var tip:=Color(c,.20*luminance)
                draw_line(p-direction*length*1.3,p+direction*length*1.3,tip,.65,true)
        if m.missing>0:
            draw_arc(p,7.0*scale_factor,0,TAU,32,Color(c,.45),1.2,true)
        elif r>.05:
            # Soft spectral core; the outer radius carries the daily energy.
            for j in range(14,0,-1):
                var t:=float(j)/14.0
                var shade:=c.lerp(Color("#fff7ed"),pow(1.0-t,1.6))
                shade.a=.42+.55*(1.0-t)
                draw_colored_polygon(six_points(p,r*t),shade)
        else:
            var outline:=six_points(p,2.8*scale_factor)
            outline.append(outline[0])
            draw_polyline(outline,Color(c,.72),1.0,true)
        if stars.size()<=8 and s.id!=selected_id:
            var label: String=s.label
            var font_size:=roundi(14*scale_factor)
            var width:=font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size).x
            draw_string(font,p+Vector2(-width/2,maxf(r,8.0)+24*scale_factor),label,HORIZONTAL_ALIGNMENT_LEFT,-1,font_size,Color("#c4d4e8"))
    for s in stars:
        if s.id!=selected_id: continue
        var p: Vector2=s.p*size
        var c:=star_color(s.id)
        var orbit:=maxf(57.0,minf(float(s.m.radius),34.0)+33.0)*scale_factor
        draw_arc(p,orbit,-PI+0.15,PI-0.15,96,Color(c,.23),1.0,true)
        var previous: Variant=null
        for i in range(24):
            var a:= -PI+0.15+float(i)/23.0*(TAU-.3)
            var q:=p+Vector2(cos(a),sin(a))*orbit
            var wh: Variant=s.bins[i]
            if wh==null:
                previous=null
                continue
            if previous!=null: draw_line(previous,q,Color(c,.22),1.0,true)
            if float(wh)==0:
                draw_arc(q,2.2*scale_factor,0,TAU,16,Color(c,.75),1.0,true)
            else:
                var dot_r:=minf(7.0,1.4+sqrt(float(wh)/100.0)*1.9)*scale_factor
                draw_circle(q,dot_r,Color(c,.85),true,-1,true)
            previous=q
        break
