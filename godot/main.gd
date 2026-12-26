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
var soak_samples := 0
var soak_first := -1
var soak_last := -1
var connection_panel: PanelContainer
var host_field: LineEdit
var port_field: SpinBox
var mode_field: OptionButton
var status_field: Label
var panel_error: Label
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
        elif args[i]=="--soak":
            soak_samples=int(args[i+1])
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
    make_connection_panel(layer)
    client.received.connect(on_frame)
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
    overlay.text = "Living Currents  |  %s\n%s%s\nElectricity %d   Water %d   Gas %d\n1/2 fluid · 3 Leaves · 4 Spiral · C connection · H status · F fullscreen" % [mode,marker,stamp,n[0],n[1],n[2]]
    # Synthetic, stale and disconnected sources remain identifiable even in art-only mode.
    if visual_mode>=3:
        overlay.text="Living Currents  |  %s\n%s%s\n%s · %d unavailable bins\n3/4 canvases · [/] device · 0 all · P palette · C connection · H status" % [mode,marker,stamp,eco.selected_label,eco.unavailable_bins]
        overlay.add_theme_color_override("font_color",Color("#203039") if eco.spring_by_mode[visual_mode] else Color("#e3e8ec"))
        overlay.add_theme_color_override("font_outline_color",Color("#fff3e8") if eco.spring_by_mode[visual_mode] else Color.BLACK)
    else:
        overlay.add_theme_color_override("font_color",Color("#e3e8ec"))
        overlay.add_theme_color_override("font_outline_color",Color.BLACK)
    overlay.text += quality_note
    if not show_overlay and (not client.fresh() or client.last_frame.get("kind") in ["synthetic","replay"]):
        overlay.visible = true
        overlay.text = marker + quality_note
    status_field.text = "%s:%d · %s\n%s%s" % [client.host,client.port,client.status,marker,stamp]
    if soak_samples>0:
        if client.accepted>=soak_samples:
            var span: int=int(client.last_ts)-soak_first
            if client.rejected!=0 or not client.fresh() or span!=int(client.accepted-1)*(60000 if client.last_frame.source=="AMPds2" else 1000):
                printerr("SOAK FAIL accepted=",client.accepted," rejected=",client.rejected," span_ms=",span)
                get_tree().quit(1)
            else:
                print("SOAK PASS source=",client.last_frame.source," samples=",client.accepted," span_ms=",span," visual=",visual_mode)
                get_tree().quit(0)
        elif client.accepted>0 and int(client.accepted/5)%4+1!=visual_mode:
            set_visual(int(client.accepted/5)%4+1)
        elif Time.get_ticks_msec()*.001-began>maxf(45.0,soak_samples*2.5):
            printerr("SOAK FAIL timeout")
            get_tree().quit(1)
    if capture_dir!="" and client.fresh() and not capture_started:
        capture_started=true
        capture_modes.call_deferred()
    if verify_ampds or verify_r1hz or verify_electrical:
        if client.accepted>=3 and canvas.sim_steps>=4:
            eco.set_frame(client.last_frame)
            var all_leaves: int=eco.leaf_specs.size()
            var all_rays: int=eco.rays.size()
            eco.cycle_selection(1)
            var selection_ok: bool=eco.selected_id!="" and not eco.selected_label.is_empty()
            eco.clear_selection()
            var devs: Array=client.last_frame.get("electricity_devices",[])
            var expected_devices:=19 if verify_r1hz else 7
            var expected_source: String="R1Hz" if verify_r1hz else "AMPds2"
            var electrical_ok: bool=client.last_frame.channels.size()==1 and client.last_frame.channels.has("electricity") if verify_r1hz or verify_electrical else client.last_frame.channels.size()==3
            if client.last_frame.get("kind")!="replay" or client.last_frame.source!=expected_source or devs.size()!=expected_devices or not electrical_ok or all_leaves==0 or all_rays!=360 or not selection_ok:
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
        KEY_C:
            toggle_connection_panel()
        KEY_BRACKETLEFT:
            if visual_mode>=3: eco.cycle_selection(-1)
        KEY_BRACKETRIGHT:
            if visual_mode>=3: eco.cycle_selection(1)
        KEY_0:
            if visual_mode>=3: eco.clear_selection()
        KEY_P:
            if visual_mode>=3: eco.toggle_palette()
        KEY_H:
            show_overlay=not show_overlay
        KEY_F:
            get_window().mode=Window.MODE_WINDOWED if get_window().mode==Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
        KEY_ESCAPE:
            if connection_panel.visible:
                connection_panel.hide()
                return
            if get_window().mode==Window.MODE_FULLSCREEN:
                get_window().mode=Window.MODE_WINDOWED
            else:
                get_tree().quit()

func set_visual(value:int) -> void:
    visual_mode=value
    if mode_field!=null:
        mode_field.select(value-1)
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
    for mode in [3,4]:
        set_visual(mode)
        eco.cycle_selection(1)
        await get_tree().create_timer(.4).timeout
        await RenderingServer.frame_post_draw
        var result:=get_viewport().get_texture().get_image().save_png(capture_dir+"/selected-"+str(mode)+".png")
        if result!=OK:
            get_tree().quit(1)
            return
        eco.clear_selection()
    print("CAPTURE PASS: four Godot canvases and selected appliance views")
    get_tree().quit(0)


func on_frame(f: Dictionary) -> void:
    if soak_first<0:
        soak_first=int(f.ts_ms)
    soak_last=int(f.ts_ms)

func make_connection_panel(layer:CanvasLayer) -> void:
    connection_panel=PanelContainer.new()
    connection_panel.custom_minimum_size=Vector2(430,0)
    connection_panel.position=Vector2(30,160)
    var style:=StyleBoxFlat.new()
    style.bg_color=Color("#101c25")
    style.border_color=Color("#537581")
    style.set_border_width_all(1)
    style.set_corner_radius_all(12)
    style.content_margin_left=22
    style.content_margin_right=22
    style.content_margin_top=18
    style.content_margin_bottom=18
    connection_panel.add_theme_stylebox_override("panel",style)
    var column:=VBoxContainer.new()
    column.add_theme_constant_override("separation",12)
    connection_panel.add_child(column)
    var title:=Label.new()
    title.text="Living Currents — connection"
    title.add_theme_font_size_override("font_size",24)
    column.add_child(title)
    var explainer:=Label.new()
    explainer.text="Connect to a Living Currents v0.1 TCP producer.\nFor local replay, start AMPds2 or R1Hz separately."
    column.add_child(explainer)
    var host_label:=Label.new()
    host_label.text="TCP host"
    column.add_child(host_label)
    host_field=LineEdit.new()
    host_field.text=client.host
    host_field.placeholder_text="127.0.0.1"
    host_field.max_length=253
    column.add_child(host_field)
    var port_label:=Label.new()
    port_label.text="TCP port"
    column.add_child(port_label)
    port_field=SpinBox.new()
    port_field.min_value=1
    port_field.max_value=65535
    port_field.value=client.port
    column.add_child(port_field)
    var row:=HBoxContainer.new()
    row.add_theme_constant_override("separation",8)
    column.add_child(row)
    var connect_button:=Button.new()
    connect_button.text="Connect / reconnect"
    connect_button.pressed.connect(apply_connection)
    row.add_child(connect_button)
    var stop_button:=Button.new()
    stop_button.text="Disconnect"
    stop_button.pressed.connect(stop_connection)
    row.add_child(stop_button)
    var mode_label:=Label.new()
    mode_label.text="Artwork"
    column.add_child(mode_label)
    mode_field=OptionButton.new()
    for label in ["Elements — accumulated","Elements — inverse","Leaves of Consumption","Spirals of Consumption"]:
        mode_field.add_item(label)
    mode_field.select(0)
    mode_field.item_selected.connect(func(i:int): set_visual(i+1))
    column.add_child(mode_field)
    status_field=Label.new()
    status_field.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    column.add_child(status_field)
    panel_error=Label.new()
    panel_error.add_theme_color_override("font_color",Color("#ffc0a8"))
    panel_error.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    column.add_child(panel_error)
    var close_button:=Button.new()
    close_button.text="Return to artwork"
    close_button.pressed.connect(func(): connection_panel.hide())
    column.add_child(close_button)
    layer.add_child(connection_panel)
    connection_panel.hide()

func toggle_connection_panel() -> void:
    connection_panel.visible=not connection_panel.visible
    if connection_panel.visible:
        host_field.text=client.host
        port_field.value=client.port
        host_field.grab_focus()

func apply_connection() -> void:
    var h:=host_field.text.strip_edges()
    if h.is_empty() or h.contains("/") or h.contains(" "):
        panel_error.text="Enter a hostname or IP address, not a URL."
        return
    panel_error.text=""
    client.configure(h,int(port_field.value))

func stop_connection() -> void:
    client.stop()
    panel_error.text=""
