extends SceneTree
var failures:=0
func check(v:bool,label:String) -> void:
    if not v: failures+=1; printerr("FAIL ",label)
func _initialize() -> void:
    run.call_deferred()
func run() -> void:
    var main=load("res://main.tscn").instantiate()
    root.add_child(main)
    main.set_process(false)
    main.client.stop()
    check(main.toolbar.visible and main.overlay.visible,"normal controls visible")
    main.toggle_focus()
    check(main.focus_mode and not main.overlay.visible and not main.toolbar.visible and not main.eco.show_labels and not main.stars.show_labels,"focus hides all controls and labels")
    var tap:=InputEventScreenTouch.new()
    tap.pressed=true
    tap.double_tap=true
    main._input(tap)
    check(not main.focus_mode and main.toolbar.visible and main.overlay.visible and main.eco.show_labels and main.stars.show_labels,"double tap restores normal UI")
    main.toggle_focus()
    var click:=InputEventMouseButton.new()
    click.pressed=true
    click.button_index=MOUSE_BUTTON_LEFT
    click.double_click=true
    main._input(click)
    check(not main.focus_mode and main.toolbar.visible,"double click restores normal UI")
    main.toggle_focus()
    var escape:=InputEventKey.new()
    escape.pressed=true
    escape.keycode=KEY_ESCAPE
    main._input(escape)
    check(not main.focus_mode and main.toolbar.visible,"escape restores normal UI")
    if failures==0: print("FOCUS SELFTEST PASS")
    quit(0 if failures==0 else 1)
