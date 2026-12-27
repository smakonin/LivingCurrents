extends Node2D
const Client = preload("res://stream_client.gd")
const Mapper = preload("res://mapping.gd")
const Fluid = preload("res://fluid_canvas.gd")
const Eco = preload("res://eco_canvas.gd")
const Constellation = preload("res://constellation_canvas.gd")
const ARTWORKS = ["Elements — accumulated","Elements — inverse","Leaves of Consumption","Spirals of Consumption","Constellations of Consumption"]
const Demo = preload("res://synthetic_demo.gd")
const DEMO_URL = "demo://synthetic"
var client = Client.new()
var canvas: Node2D
var overlay: Label
var eco: Node2D
var stars: Node2D
var toolbar_menu: MenuButton
var full_icon_button: Button
var settings_icon_button: Button
var focus_mode:=false
var focus_fullscreen_seen:=false
var icon_cache: Dictionary={}
var initial_mode := 1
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
var previous_source := ""
var connection_panel: PanelContainer
var url_field: LineEdit
var endpoint_url := "tcp://127.0.0.1:8769"
var web_origin := ""
var demo = null
var demo_seq := 0
var demo_next := 0.0
var use_demo := false
var bridge_available := false
var verify_demo := false
var device_button: Button
var palette_button: Button
var mode_field: OptionButton
var source_field: OptionButton
var toolbar: HBoxContainer
var status_field: Label
var panel_error: Label
var capture_dir := ""
var capture_started := false
var began := 0.0

func _ready() -> void:
    for arg in OS.get_cmdline_user_args():
        if arg == "--demo":
            use_demo = true
        elif arg == "--verify-demo":
            use_demo = true
            verify_demo = true
        elif arg == "--verify-stream":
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
        elif args[i]=="--artwork":
            initial_mode=clampi(int(args[i+1]),1,5)
        elif args[i]=="--capture-dir":
            capture_dir=args[i+1]
    endpoint_url="tcp://%s:%d" % [client.host,client.port]
    if OS.has_feature("web"):
        web_origin=str(JavaScriptBridge.eval("window.location.origin"))
        var static_preview := bool(JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('demo') === '1'"))
        bridge_available = is_local_web() and not static_preview
        use_demo = not bridge_available
        client.stop()
    if OS.has_feature("web") and bool(JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('artwork') === '5'")):
        initial_mode=5
    if bridge_available and bool(JavaScriptBridge.eval("new URLSearchParams(window.location.search).get('source') === 'r1hz'")):
        endpoint_url="tcp://127.0.0.1:8770"
    canvas = Fluid.new()
    add_child(canvas)
    eco = Eco.new()
    add_child(eco)
    eco.hide()
    stars=Constellation.new()
    add_child(stars)
    stars.hide()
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
    make_toolbar(layer)
    client.received.connect(on_frame)
    if use_demo:
        start_synthetic()
    elif OS.has_feature("web"):
        if initial_mode!=5: connection_panel.show()
        apply_connection()
    set_visual(initial_mode)
    began = Time.get_ticks_msec()*0.001

func _process(_delta:float) -> void:
    if demo != null and client.clock_now() >= demo_next:
        client.ingest((JSON.stringify(demo.frame(demo_seq))+"\n").to_utf8_buffer())
        demo_seq += 1
        demo_next=client.clock_now()+1.0
    client.update()
    device_button.disabled=visual_mode<3 or not client.fresh()
    palette_button.disabled=visual_mode<3
    var n := Mapper.counts(client.last_frame,inverse) if client.fresh() else Mapper.counts({},inverse)
    if visual_mode>=3 and (eco_frame_accepted!=client.accepted or eco_fresh!=client.fresh()):
        eco_frame_accepted=client.accepted
        eco_fresh=client.fresh()
        active_art().set_frame(client.last_frame if eco_fresh else {})
    if n != canvas.counts_now:
        canvas.set_counts(n)
    var mode: String = ["Normal / 24h","Inverse / instant","Leaves / electricity","Spiral / electricity","Constellations / electricity"][visual_mode-1]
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
    if focus_mode:
        if get_window().mode==Window.MODE_FULLSCREEN:
            focus_fullscreen_seen=true
        elif focus_fullscreen_seen:
            restore_focus()
    overlay.visible = show_overlay
    if toolbar!=null: toolbar.visible=not focus_mode
    if settings_icon_button!=null: settings_icon_button.tooltip_text="Settings · "+marker+quality_note
    if full_icon_button!=null:
        var full:=get_window().mode==Window.MODE_FULLSCREEN
        full_icon_button.icon=make_icon("restore" if full else "fullscreen")
        full_icon_button.tooltip_text="Exit fullscreen" if full else "Fullscreen (F)"
    var stamp := ""
    if client.fresh():
        stamp = "  " + Time.get_datetime_string_from_unix_time(client.last_ts/1000) + "Z"
    overlay.text = "Living Currents  |  %s\n%s%s\nElectricity %d   Water %d   Gas %d\n1–5 artworks · C connection · H focus · F fullscreen" % [mode,marker,stamp,n[0],n[1],n[2]]
    # Full source provenance remains in normal status and Settings; intentional focus mode hides text.
    if visual_mode==5:
        overlay.text="Living Currents  |  Constellations of Consumption\n%s%s\n%s\nCore = 24h Wh · halo = current W · select a star for hourly history" % [marker,stamp,stars.selected_label]
        overlay.add_theme_color_override("font_color",Color("#e3e8ec"))
        overlay.add_theme_color_override("font_outline_color",Color.BLACK)
    elif visual_mode>=3:
        overlay.text="Living Currents  |  %s\n%s%s\n%s · %d unavailable bins\n1–5 artworks · [/] device · 0 all · P palette · C connection · H focus" % [mode,marker,stamp,eco.selected_label,eco.unavailable_bins]
        overlay.add_theme_color_override("font_color",Color("#203039") if eco.spring_by_mode[visual_mode] else Color("#e3e8ec"))
        overlay.add_theme_color_override("font_outline_color",Color("#fff3e8") if eco.spring_by_mode[visual_mode] else Color.BLACK)
    else:
        overlay.add_theme_color_override("font_color",Color("#e3e8ec"))
        overlay.add_theme_color_override("font_outline_color",Color.BLACK)
    overlay.text += quality_note
    panel_error.visible=not panel_error.text.is_empty()
    status_field.text = "%s · %s\n%s%s" % [endpoint_url,client.status,marker,stamp]
    if soak_samples>0:
        if client.accepted>=soak_samples:
            var span: int=int(client.last_ts)-soak_first
            if client.rejected!=0 or not client.fresh() or span!=int(client.accepted-1)*(60000 if client.last_frame.source=="AMPds2" else 1000):
                printerr("SOAK FAIL accepted=",client.accepted," rejected=",client.rejected," span_ms=",span)
                get_tree().quit(1)
            else:
                print("SOAK PASS source=",client.last_frame.source," samples=",client.accepted," span_ms=",span," visual=",visual_mode)
                get_tree().quit(0)
        elif client.accepted>0 and int(client.accepted/5)%5+1!=visual_mode:
            set_visual(int(client.accepted/5)%5+1)
        elif Time.get_ticks_msec()*.001-began>maxf(45.0,soak_samples*2.5):
            printerr("SOAK FAIL timeout")
            get_tree().quit(1)
    if capture_dir!="" and client.fresh() and not capture_started:
        capture_started=true
        capture_modes.call_deferred()
    if verify_demo and client.accepted>=3:
        stars.set_frame(client.last_frame)
        eco.set_frame(client.last_frame)
        var ok: bool=client.rejected==0 and client.fresh() and eco.leaf_specs.size()>0 and eco.rays.size()==360 and client.last_frame.electricity_devices.size()==4
        eco.cycle_selection(1)
        ok=ok and eco.selected_id!="" and eco.unavailable_bins==0 and stars.stars.size()==3
        print("DEMO ", "PASS" if ok else "FAIL", " frames=",client.accepted," source=",client.source_id," leaves=",eco.leaf_specs.size()," rays=",eco.rays.size())
        get_tree().quit(0 if ok else 1)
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
            stars.set_frame(client.last_frame)
            var expected_stars:=expected_devices-1
            var electrical_ok: bool=client.last_frame.channels.size()==1 and client.last_frame.channels.has("electricity") if verify_r1hz or verify_electrical else client.last_frame.channels.size()==3
            if client.last_frame.get("kind")!="replay" or client.last_frame.source!=expected_source or devs.size()!=expected_devices or not electrical_ok or all_leaves==0 or all_rays!=360 or not selection_ok or stars.stars.size()!=expected_stars:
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
    if focus_mode:
        if event.keycode in [KEY_H,KEY_F]: leave_focus()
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
        KEY_5:
            set_visual(5)
        KEY_C:
            toggle_connection_panel()
        KEY_BRACKETLEFT:
            if visual_mode>=3: active_art().cycle_selection(-1)
        KEY_BRACKETRIGHT:
            if visual_mode>=3: active_art().cycle_selection(1)
        KEY_0:
            if visual_mode>=3: active_art().clear_selection()
        KEY_P:
            if visual_mode>=3: active_art().toggle_palette()
        KEY_H:
            toggle_focus()
        KEY_F:
            toggle_fullscreen()
        KEY_ESCAPE:
            if connection_panel.visible:
                connection_panel.hide()
                return
            if get_window().mode==Window.MODE_FULLSCREEN:
                get_window().mode=Window.MODE_WINDOWED
            elif not OS.has_feature("web"):
                get_tree().quit()

func set_visual(value:int) -> void:
    visual_mode=value
    if mode_field!=null:
        mode_field.select(value-1)
    if toolbar_menu!=null:
        for i in range(ARTWORKS.size()): toolbar_menu.get_popup().set_item_checked(i,i==value-1)
    inverse=value==2
    canvas.reset_mode(inverse)
    canvas.visible=value<=2
    canvas.set_process(value<=2)
    eco.visible=value==3 or value==4
    stars.visible=value==5
    if value>=3:
        if value<5: eco.select_mode(value)
        active_art().set_frame(client.last_frame if client.fresh() else {})
        eco_frame_accepted=client.accepted
        eco_fresh=client.fresh()

func active_art() -> Node2D:
    return stars if visual_mode==5 else eco

func capture_modes() -> void:
    for mode in range(1,6):
        set_visual(mode)
        await get_tree().create_timer(2.5 if mode<=2 else .5).timeout
        await RenderingServer.frame_post_draw
        print("CAPTURE mode=",mode," source=",client.source_id," seq=",client.last_sequence," ts_ms=",client.last_ts," viewport=",get_viewport_rect().size," palette=",eco.spring_by_mode.get(mode,"fluid"))
        var result:=get_viewport().get_texture().get_image().save_png(capture_dir+"/mode-"+str(mode)+".png")
        if result!=OK:
            printerr("CAPTURE FAILED mode=",mode)
            get_tree().quit(1)
            return
    for mode in [3,4,5]:
        set_visual(mode)
        active_art().cycle_selection(1)
        await get_tree().create_timer(.4).timeout
        await RenderingServer.frame_post_draw
        print("CAPTURE selected mode=",mode," source=",client.source_id," seq=",client.last_sequence," ts_ms=",client.last_ts," device=",active_art().selected_id," palette=",eco.spring_by_mode.get(mode,"constellation"))
        var result:=get_viewport().get_texture().get_image().save_png(capture_dir+"/selected-"+str(mode)+".png")
        if result!=OK:
            get_tree().quit(1)
            return
        active_art().clear_selection()
    print("CAPTURE PASS: five Godot canvases and selected appliance views")
    get_tree().quit(0)


func on_frame(f: Dictionary) -> void:
    if previous_source!="" and (previous_source!=f.source or int(f.seq)==0):
        canvas.clear_artwork()
        eco.clear_selection()
        eco.set_frame({})
        stars.clear_source()
        eco_frame_accepted=-1
    previous_source=f.source
    if soak_first<0:
        soak_first=int(f.ts_ms)
    soak_last=int(f.ts_ms)

func make_connection_panel(layer:CanvasLayer) -> void:
    connection_panel=PanelContainer.new()
    connection_panel.custom_minimum_size=Vector2(430,0)
    connection_panel.position=Vector2(30,100)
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
    column.add_theme_constant_override("separation",6)
    connection_panel.add_child(column)
    var title:=Label.new()
    title.text="Living Currents — connection"
    title.add_theme_font_size_override("font_size",24)
    column.add_child(title)
    var explainer:=Label.new()
    explainer.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    explainer.text="Try the built-in fictional demo, or connect to your own stream. Raw TCP requires the local bridge; secure WebSocket works on HTTPS." if OS.has_feature("web") else "Connect to a Living Currents v0.1 TCP or WebSocket producer, or try the fictional demo."
    column.add_child(explainer)
    if OS.has_feature("web") and bridge_available:
        var preset_label:=Label.new()
        preset_label.text="Local replay preset"
        column.add_child(preset_label)
        source_field=OptionButton.new()
        source_field.add_item("AMPds2 · minute readings")
        source_field.add_item("R1Hz · second readings")
        source_field.add_item("Custom stream")
        source_field.add_item("Synthetic demo (fictional)")
        source_field.item_selected.connect(func(i:int):
            if i==0: url_field.text="tcp://127.0.0.1:8769"
            elif i==1: url_field.text="tcp://127.0.0.1:8770"
            elif i==3: url_field.text=DEMO_URL
            else: url_field.text=""
        )
        column.add_child(source_field)
    var endpoint_label:=Label.new()
    endpoint_label.text="Stream URL"
    column.add_child(endpoint_label)
    url_field=LineEdit.new()
    url_field.text=endpoint_url
    url_field.placeholder_text="tcp://127.0.0.1:8769"
    url_field.max_length=1024
    column.add_child(url_field)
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
    for label in ARTWORKS:
        mode_field.add_item(label)
    mode_field.select(0)
    mode_field.item_selected.connect(func(i:int): set_visual(i+1))
    column.add_child(mode_field)
    var demo_button:=Button.new()
    demo_button.text="Try synthetic demo (no network)"
    demo_button.pressed.connect(start_synthetic)
    column.add_child(demo_button)
    var art_row:=HBoxContainer.new()
    device_button=Button.new()
    device_button.text="Next appliance"
    device_button.pressed.connect(func(): active_art().cycle_selection(1))
    art_row.add_child(device_button)
    var all_button:=Button.new()
    all_button.text="All appliances"
    all_button.pressed.connect(func(): active_art().clear_selection())
    art_row.add_child(all_button)
    palette_button=Button.new()
    palette_button.text="Palette"
    palette_button.pressed.connect(func(): active_art().toggle_palette())
    art_row.add_child(palette_button)
    column.add_child(art_row)
    status_field=Label.new()
    status_field.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    column.add_child(status_field)
    panel_error=Label.new()
    panel_error.add_theme_color_override("font_color",Color("#ffc0a8"))
    panel_error.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
    panel_error.hide()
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
        url_field.text=endpoint_url
        if source_field!=null:
            source_field.select(0 if endpoint_url=="tcp://127.0.0.1:8769" else (1 if endpoint_url=="tcp://127.0.0.1:8770" else (3 if endpoint_url==DEMO_URL else 2)))
        url_field.grab_focus()

func apply_connection() -> void:
    var url:=url_field.text.strip_edges()
    if url==DEMO_URL:
        start_synthetic()
        return
    if url.begins_with("ws://") or url.begins_with("wss://"):
        if OS.has_feature("web") and web_origin.begins_with("https://") and url.begins_with("ws://"):
            panel_error.text="HTTPS pages require a secure wss:// stream."
            return
        endpoint_url=url
        panel_error.text=""
        demo=null
        client.configure_websocket(url)
        clear_source_artwork()
        return
    if not url.begins_with("tcp://"):
        panel_error.text="Enter tcp://hostname:port or a ws:// / wss:// URL."
        return
    var authority:=url.substr(6)
    var separator:=authority.rfind(":")
    if separator<=0 or authority.contains("/") or authority.contains(" ") or authority.contains("@"):
        panel_error.text="TCP requires a host and port (no path or credentials)."
        return
    var hostname:=authority.substr(0,separator)
    var port_text:=authority.substr(separator+1)
    if not port_text.is_valid_int() or int(port_text)<1 or int(port_text)>65535:
        panel_error.text="Port must be in 1–65535."
        return
    if hostname.begins_with("[") and hostname.ends_with("]"):
        hostname=hostname.substr(1,hostname.length()-2)
    elif hostname.contains(":"):
        panel_error.text="IPv6 hosts must be enclosed in brackets."
        return
    if hostname.is_empty():
        panel_error.text="Host cannot be empty."
        return
    if OS.has_feature("web"):
        if not bridge_available:
            panel_error.text="Raw TCP requires the locally served bridge. Use wss:// here, or open the local viewer."
            return
        demo=null
        client.configure_websocket(web_origin.replace("http://","ws://")+"/stream?target="+url.uri_encode())
    else:
        demo=null
        client.configure(hostname,int(port_text))
    endpoint_url=url
    panel_error.text=""
    clear_source_artwork()

func is_local_web() -> bool:
    return web_origin.begins_with("http://127.0.0.1:") or web_origin.begins_with("http://localhost:")

func start_synthetic() -> void:
    client.stop()
    demo=Demo.new()
    demo_seq=0
    demo_next=0.0
    client.status="connected"
    endpoint_url=DEMO_URL
    url_field.text=DEMO_URL
    if source_field!=null: source_field.select(3)
    panel_error.text=""
    clear_source_artwork()

func clear_source_artwork() -> void:
    canvas.clear_artwork()
    eco.clear_selection()
    eco.set_frame({})
    stars.clear_source()
    eco_frame_accepted=-1

func make_icon(name:String) -> Texture2D:
    if not icon_cache.has(name):
        var shape: String=""
        match name:
            "artwork": shape='<rect x="3" y="4" width="18" height="16" rx="2"/><circle cx="8" cy="9" r="1.6"/><path d="M4 17l5-5 4 4 3-3 5 5"/>'
            "settings": shape='<path d="M10 3h4l.5 2.4 2 .9 2.1-1.2 2 3.4-1.8 1.6v2.8l1.8 1.6-2 3.4-2.1-1.2-2 .9-.5 2.4h-4l-.5-2.4-2-.9-2.1 1.2-2-3.4 1.8-1.6v-2.8L3.4 8.5l2-3.4 2.1 1.2 2-.9z"/><circle cx="12" cy="12" r="3.1"/>'
            "fullscreen": shape='<path d="M9 3H3v6M15 3h6v6M21 15v6h-6M9 21H3v-6"/>'
            "restore": shape='<path d="M3 9h6V3M21 9h-6V3M15 21v-6h6M3 15h6v6"/>'
            "focus": shape='<rect x="3" y="3" width="18" height="18" rx="3"/><circle cx="12" cy="12" r="4"/><path d="M12 1v4M12 19v4M1 12h4M19 12h4"/>'
        var svg: String='<svg xmlns="http://www.w3.org/2000/svg" width="28" height="28" viewBox="0 0 24 24"><g fill="none" stroke="#eef3fa" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round">'+shape+'</g></svg>'
        var im:=Image.new()
        im.load_svg_from_string(svg)
        icon_cache[name]=ImageTexture.create_from_image(im)
    return icon_cache[name]

func style_icon(button:Button, key:String, tip:String) -> void:
    button.icon=make_icon(key)
    button.tooltip_text=tip
    button.custom_minimum_size=Vector2(44,44)
    button.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER
    button.expand_icon=false
    for state in ["normal","hover","pressed","focus"]:
        var style:=StyleBoxFlat.new()
        style.bg_color=Color("#18212dd9") if state=="normal" else Color("#40536ce8")
        style.set_corner_radius_all(10)
        style.set_content_margin_all(6)
        if state=="focus":
            style.set_border_width_all(1)
            style.border_color=Color("#c5defa")
        button.add_theme_stylebox_override(state,style)

func make_toolbar(layer:CanvasLayer) -> void:
    var bar:=HBoxContainer.new()
    toolbar=bar
    bar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
    bar.offset_left=-208; bar.offset_right=-16
    bar.offset_top=14; bar.offset_bottom=58
    bar.add_theme_constant_override("separation",5)
    toolbar_menu=MenuButton.new()
    style_icon(toolbar_menu,"artwork","Choose artwork (1–5)")
    var popup:=toolbar_menu.get_popup()
    for i in range(ARTWORKS.size()): popup.add_radio_check_item(ARTWORKS[i],i+1)
    popup.id_pressed.connect(set_visual)
    bar.add_child(toolbar_menu)
    settings_icon_button=Button.new()
    style_icon(settings_icon_button,"settings","Settings (C)")
    settings_icon_button.pressed.connect(toggle_connection_panel)
    bar.add_child(settings_icon_button)
    full_icon_button=Button.new()
    style_icon(full_icon_button,"fullscreen","Fullscreen (F)")
    full_icon_button.pressed.connect(toggle_fullscreen)
    bar.add_child(full_icon_button)
    var focus_button:=Button.new()
    style_icon(focus_button,"focus","Focus mode (H) · Escape or double-click/tap to exit")
    focus_button.pressed.connect(toggle_focus)
    bar.add_child(focus_button)
    layer.add_child(bar)

func toggle_fullscreen() -> void:
    if focus_mode:
        leave_focus()
        return
    get_window().mode=Window.MODE_WINDOWED if get_window().mode==Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN

func set_canvas_labels(enabled:bool) -> void:
    eco.show_labels=enabled
    stars.show_labels=enabled
    eco.queue_redraw()
    stars.queue_redraw()

func toggle_focus() -> void:
    if focus_mode:
        leave_focus()
        return
    focus_mode=true
    focus_fullscreen_seen=get_window().mode==Window.MODE_FULLSCREEN
    show_overlay=false
    overlay.hide()
    toolbar.hide()
    connection_panel.hide()
    set_canvas_labels(false)
    if not focus_fullscreen_seen: get_window().mode=Window.MODE_FULLSCREEN

func restore_focus() -> void:
    focus_mode=false
    focus_fullscreen_seen=false
    show_overlay=true
    overlay.show()
    toolbar.show()
    set_canvas_labels(true)

func leave_focus() -> void:
    restore_focus()
    if get_window().mode==Window.MODE_FULLSCREEN: get_window().mode=Window.MODE_WINDOWED

func _input(event:InputEvent) -> void:
    if not focus_mode: return
    var escape:bool=event is InputEventKey and event.pressed and event.keycode==KEY_ESCAPE
    var double_click:bool=event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT and event.double_click
    var double_tap:bool=event is InputEventScreenTouch and event.pressed and event.double_tap
    if escape or double_click or double_tap:
        leave_focus()
        get_viewport().set_input_as_handled()

func stop_connection() -> void:
    demo=null
    client.stop()
    panel_error.text=""
