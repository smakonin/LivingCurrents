extends Node2D
const Client = preload("res://stream_client.gd")
const Mapper = preload("res://mapping.gd")
const Fluid = preload("res://fluid_canvas.gd")
const Eco = preload("res://eco_canvas.gd")
var client = Client.new()
var canvas: Node2D
var overlay: Label
var eco: Node2D
var visual_mode := 1
var eco_frame_accepted := -1
var eco_fresh := false
var inverse := false
var show_overlay := true
var verify := false
var verify_ampds := false
var verify_r1hz := false
var verify_electrical := false
var capture_dir := ""
var capture_started := false
var began := 0.0

func _ready() -> void:
    for arg in OS.get_cmdline_user_args():
        if arg == "--verify-stream":
            verify = true
        elif arg == "--verify-ampds":
            verify_ampds = true
        elif arg=="--verify-r1hz":
            verify_r1hz=true
        elif arg=="--verify-electricity-only":
            verify_electrical=true
    var args := OS.get_cmdline_user_args()
    for i in range(args.size()-1):
        if args[i]=="--host":
            client.host = args[i+1]
        elif args[i]=="--port":
            client.port = int(args[i+1])
        elif args[i]=="--capture-dir":
            capture_dir=args[i+1]
    canvas = Fluid.new()
    add_child(canvas)
    eco = Eco.new()
    add_child(eco)
    eco.hide()
    var layer := CanvasLayer.new()
    add_child(layer)
    overlay = Label.new()
    overlay.position = Vector2(18,16)
    overlay.add_theme_font_size_override("font_size",18)
    overlay.add_theme_color_override("font_color",Color("#e3e8ec"))
    overlay.add_theme_color_override("font_outline_color",Color.BLACK)
    overlay.add_theme_constant_override("outline_size",5)
    overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
    layer.add_child(overlay)
    began = Time.get_ticks_msec()*0.001

func _process(_delta:float) -> void:
    client.update()
    var n := Mapper.counts(client.last_frame,inverse) if client.fresh() else Mapper.counts({},inverse)
    if visual_mode>=3 and (eco_frame_accepted!=client.accepted or eco_fresh!=client.fresh()):
        eco_frame_accepted=client.accepted
        eco_fresh=client.fresh()
        eco.set_frame(client.last_frame if eco_fresh else {})
    if n != canvas.counts_now:
        canvas.set_counts(n)
    var mode: String = ["Normal / 24h","Inverse / instant","Leaves / electricity","Spiral / electricity"][visual_mode-1]
    var marker := "WAITING FOR DATA"
    if client.fresh():
        marker = "%s · %s · seq %d" % [str(client.last_frame.kind).to_upper(),client.last_frame.source,client.last_sequence]
    elif client.status == "connected":
        marker = "STALE / WAITING FOR DATA"
    var quality_note := ""
    if client.fresh():
        var flagged: Array[String]=[]
        for k in client.last_frame.get("channels",{}):
            var ch: Variant=client.last_frame.channels[k]
            if ch is Dictionary and ch.get("quality","observed")!="observed":
                flagged.append(k+":"+str(ch.get("quality")))
        if not flagged.is_empty():
            quality_note=" · "+", ".join(flagged)
    overlay.visible = show_overlay
    var stamp := ""
    if client.fresh():
        stamp = "  " + Time.get_datetime_string_from_unix_time(client.last_ts/1000) + "Z"
    overlay.text = "Living Currents  |  %s\n%s%s\nElectricity %d   Water %d   Gas %d\n1/2 fluid · 3 Leaves · 4 Spiral · H status · F fullscreen" % [mode,marker,stamp,n[0],n[1],n[2]]
    # Synthetic, stale and disconnected sources remain identifiable even in art-only mode.
    overlay.text += quality_note
    if not show_overlay and (not client.fresh() or client.last_frame.get("kind") in ["synthetic","replay"]):
        overlay.visible = true
        overlay.text = marker + quality_note
    if capture_dir!="" and client.fresh() and not capture_started:
        capture_started=true
        capture_modes.call_deferred()
    if verify_ampds or verify_r1hz or verify_electrical:
        if client.accepted>=3 and canvas.sim_steps>=4:
            eco.set_frame(client.last_frame)
            var devs: Array=client.last_frame.get("electricity_devices",[])
            var expected_devices:=19 if verify_r1hz else 7
            var expected_source: String="R1Hz" if verify_r1hz else "AMPds2"
            var electrical_ok: bool=client.last_frame.channels.size()==1 and client.last_frame.channels.has("electricity") if verify_r1hz or verify_electrical else client.last_frame.channels.size()==3
            if client.last_frame.get("kind")!="replay" or client.last_frame.source!=expected_source or devs.size()!=expected_devices or not electrical_ok or eco.leaf_specs.is_empty() or eco.rays.size()!=360:
                printerr("AMPDS FAIL: incorrect history or art geometry")
                get_tree().quit(1)
            else:
                print("REPLAY PASS source=",client.last_frame.source," seq=",client.last_sequence," ts_ms=",client.last_ts," devices=",devs.size()," leaves=",eco.leaf_specs.size()," rays=",eco.rays.size()," normal_counts=",Mapper.counts(client.last_frame,false)," inverse_counts=",Mapper.counts(client.last_frame,true))
                get_tree().quit(0)
        elif Time.get_ticks_msec()*0.001-began>55:
            printerr("AMPDS FAIL: stream timeout")
            get_tree().quit(1)
    if verify:
        if client.accepted >= 3 and client.rejected >= 1 and canvas.sim_steps >= 4:
            if n[0] <= 0 or n[1] <= 0 or n[2] <= 0:
                printerr("FAIL: no agents for valid sample")
                get_tree().quit(1)
            else:
                print("STREAM PASS accepted=",client.accepted," rejected=",client.rejected," counts=",n," fluid_steps=",canvas.sim_steps)
                get_tree().quit(0)
        elif Time.get_ticks_msec()*0.001-began > 10:
            printerr("STREAM FAIL timeout accepted=",client.accepted," rejected=",client.rejected)
            get_tree().quit(1)

func _unhandled_key_input(event:InputEvent) -> void:
    if not event is InputEventKey or not event.pressed or event.echo:
        return
    match event.keycode:
        KEY_1:
            set_visual(1)
        KEY_2:
            set_visual(2)
        KEY_3:
            set_visual(3)
        KEY_4:
            set_visual(4)
        KEY_H:
            show_overlay=not show_overlay
        KEY_F:
            get_window().mode=Window.MODE_WINDOWED if get_window().mode==Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
        KEY_ESCAPE:
            if get_window().mode==Window.MODE_FULLSCREEN:
                get_window().mode=Window.MODE_WINDOWED
            else:
                get_tree().quit()

func set_visual(value:int) -> void:
    visual_mode=value
    inverse=value==2
    canvas.reset_mode(inverse)
    canvas.visible=value<=2
    canvas.set_process(value<=2)
    eco.visible=value>=3
    if value>=3:
        eco.select_mode(value)
        eco.set_frame(client.last_frame if client.fresh() else {})
        eco_frame_accepted=client.accepted
        eco_fresh=client.fresh()

func capture_modes() -> void:
    for mode in range(1,5):
        set_visual(mode)
        await get_tree().create_timer(2.5 if mode<=2 else .5).timeout
        await RenderingServer.frame_post_draw
        var result:=get_viewport().get_texture().get_image().save_png(capture_dir+"/mode-"+str(mode)+".png")
        if result!=OK:
            printerr("CAPTURE FAILED mode=",mode)
            get_tree().quit(1)
            return
    print("CAPTURE PASS: four Godot canvases")
    get_tree().quit(0)
