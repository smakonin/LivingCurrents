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
var phases: Dictionary={}
var shimmer_w: Dictionary={}
var selected_id := ""
var selected_label := "All appliances"
var unavailable_bins := 0
var warm := false
var show_labels:=true
var background := PackedVector2Array()
var background_sizes := PackedFloat32Array()
var sky_texture: ImageTexture
var core_texture: ImageTexture
var bloom_texture: ImageTexture
var diffraction_texture: ImageTexture
var current_frame: Dictionary={}

func _ready() -> void:
    var rng:=RandomNumberGenerator.new()
    rng.seed=502612
    for i in range(1200):
        background.append(Vector2(rng.randf(),rng.randf()))
        background_sizes.append(.25+pow(rng.randf(),3.1)*1.05)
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
    core_texture=optical_texture(0)
    bloom_texture=optical_texture(1)
    diffraction_texture=optical_texture(2)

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
    phases.clear()
    shimmer_w.clear()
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
        if not phases.has(id):
            var phase:=float(absi(id.hash())%360)*PI/180.0
            phases[id]=Vector2(phase,phase*1.7)
        if not shimmer_w.has(id): shimmer_w[id]=float(m.rate) if m.rate!=null else 0.0
        if m.rate==null:
            glows[id]=0.0
            shimmer_w[id]=0.0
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
    if select_at(event.position,get_viewport_rect().size):
        get_viewport().set_input_as_handled()

func select_at(point:Vector2,size:Vector2) -> bool:
    var hit := ""
    var best:=42.0
    for s in stars:
        var p: Vector2=s.p*size
        var d:=p.distance_to(point)
        if d<best:
            best=d
            hit=s.id
    if hit=="" and selected_id=="": return false
    # Select another star, toggle the same one, or dismiss on empty sky.
    selected_id="" if hit==selected_id else hit
    update_selection()
    return true

func _process(delta: float) -> void:
    if not visible: return
    for s in stars:
        glows[s.id]=lerpf(float(glows.get(s.id,0.0)),float(s.m.glow),1.0-exp(-delta*3.5))
        var target:float=float(s.m.rate) if s.m.rate!=null else 0.0
        var smooth_w:=lerpf(float(shimmer_w.get(s.id,0.0)),target,1.0-exp(-delta*3.5))
        if s.m.rate==null or (target==0 and smooth_w<.01): smooth_w=0.0
        shimmer_w[s.id]=smooth_w
        if smooth_w>0:
            var frequency:=twinkle_frequency(smooth_w)
            var phase:Vector2=phases[s.id]
            phase+=Vector2(frequency,frequency*1.43)*TAU*delta
            phases[s.id]=Vector2(fposmod(phase.x,TAU),fposmod(phase.y,TAU))
    queue_redraw()

func star_color(id: String) -> Color:
    var colors: Array=ALT if warm else COLORS
    return colors[absi(id.hash())%colors.size()]

static func twinkle_frequency(rate:Variant) -> float:
    if rate==null or float(rate)<=0: return 0.0
    # Continuous phase integration uses a gentle 0–1.8 cycles per second.
    # A secondary component stays below 2.6 Hz; this is shimmer, not a strobe.
    return 1.8*clampf(sqrt(float(rate)/HALO_REF_W),0.0,1.0)

static func twinkle_amplitude(rate:Variant) -> float:
    if rate==null or float(rate)<=0: return 0.0
    return .28*clampf(sqrt(float(rate)/HALO_REF_W),0.0,1.0)

static func twinkle(rate:Variant,phase:Vector2) -> float:
    return 1.0+twinkle_amplitude(rate)*(.65*sin(phase.x)+.35*sin(phase.y))

static func optical_alpha(p:Vector2,kind:int) -> float:
    var r:=p.length()
    # Fade to exactly zero at the edge of the sprite, without hard silhouettes.
    var edge:=1.0-smoothstep(.72,1.0,r)
    if kind==0:
        return exp(-r*r/0.060)*edge
    if kind==1:
        return exp(-r*r/0.24)*edge
    var power:=0.0
    for i in range(3):
        var axis:=Vector2.from_angle(float(i)*PI/3.0)
        var along:=absf(p.dot(axis))
        var cross:=absf(p.cross(axis))
        # A thin, softly tapering diffraction streak; 3 axes, 6 rays.
        var width:=lerpf(.035,.008,smoothstep(0.0,1.0,along))
        power+=exp(-along*4.2)*exp(-cross*cross/(2.0*width*width))
    return minf(power,1.0)*edge

static func optical_texture(kind:int) -> ImageTexture:
    var img:=Image.create(256,256,false,Image.FORMAT_RGBA8)
    for y in range(256):
        for x in range(256):
            var pt:=Vector2((float(x)+.5)/128.0-1.0,(float(y)+.5)/128.0-1.0)
            img.set_pixel(x,y,Color(1,1,1,optical_alpha(pt,kind)))
    return ImageTexture.create_from_image(img)

func optical_sprite(texture:ImageTexture,p:Vector2,radius:float,color:Color,opacity:float) -> void:
    if radius<=0 or opacity<=.001 or texture==null: return
    var extent:=Vector2.ONE*radius
    draw_texture_rect(texture,Rect2(p-extent,extent*2.0),false,Color(color,clampf(opacity,0,1)))

func _draw() -> void:
    var size:=get_viewport_rect().size
    var scale_factor:=clampf(size.y/720.0,.65,2.0)
    var font:=ThemeDB.fallback_font
    draw_rect(Rect2(Vector2.ZERO,size),Color("#070d1d"))
    if sky_texture!=null: draw_texture_rect(sky_texture,Rect2(Vector2.ZERO,size),false)
    for i in range(background.size()):
        var radius:=background_sizes[i]*scale_factor
        draw_circle(background[i]*size,radius,Color(.65,.78,.94,.10+radius*.20),true,-1,true)
    if stars.is_empty():
        if show_labels: draw_string(font,Vector2(size.x*.5-172,size.y*.5),"Waiting for electricity device history",HORIZONTAL_ALIGNMENT_LEFT,-1,17,Color("#a8bdd1"))
        return
    for s in stars:
        var p: Vector2=s.p*size
        var m: Dictionary=s.m
        var c:=star_color(s.id)
        var r:=minf(float(m.radius),34.0)*scale_factor
        var strength: float=glows.get(s.id,0.0)
        var scintillation:=twinkle(shimmer_w.get(s.id,0.0),phases.get(s.id,Vector2.ZERO))
        var luminance:=clampf(strength*scintillation,0.0,1.28)
        # Current power animates only the diffuse bloom and fine rays.
        # Energy uses the same square-root scale for the luminous core footprint.
        optical_sprite(bloom_texture,p,(8.0+float(r)+luminance*54.0)*scale_factor,c,.48*luminance)
        if m.missing>0:
            draw_arc(p,7.0*scale_factor,0,TAU,32,Color(c,.45),1.2,true)
        elif r>.05:
            var ray_extent:=r*1.8+(8.0+luminance*40.0)*scale_factor
            optical_sprite(diffraction_texture,p,ray_extent,c,.34+.55*luminance)
            optical_sprite(bloom_texture,p,maxf(3.0,r*.88),c,.65)
            optical_sprite(core_texture,p,maxf(1.7,r*.65),c.lerp(Color.WHITE,.82),.98)
        else:
            draw_arc(p,2.8*scale_factor,0,TAU,24,Color(c,.72),1.0,true)
        # A load with zero or partial daily history may still be actively drawing
        # positive observed power: the optical halo above is independent.
        if luminance>.005 and (m.missing>0 or r<=.05):
            optical_sprite(diffraction_texture,p,(12.0+luminance*42.0)*scale_factor,c,.7*luminance)
        if show_labels and stars.size()<=8 and s.id!=selected_id:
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
