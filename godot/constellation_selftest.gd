extends SceneTree
const D=preload("res://synthetic_demo.gd")
const S=preload("res://constellation_canvas.gd")
var failures:=0
func check(v:bool, label:String) -> void:
    if not v: failures+=1; printerr("FAIL ",label)
func _initialize() -> void:
    var demo=D.new()
    var view=S.new()
    var before:Dictionary=demo.frame(1439)
    var after:Dictionary=demo.frame(1440)
    view.set_frame(before)
    var original:Dictionary=view.positions.duplicate()
    var a:Dictionary=S.metrics(before.electricity_devices[3])
    var b:Dictionary=S.metrics(after.electricity_devices[3])
    check(view.stars.size()==3,"aggregate excluded")
    check(a.rate==900 and b.rate==0 and a.glow>0 and b.glow==0,"cooking halo switches off")
    check(is_equal_approx(a.radius,b.radius) and is_equal_approx(a.wh,975.0),"daily core remains unchanged")
    check(is_equal_approx(before.electricity_devices[3].hourly_wh[23],585.0) and is_equal_approx(after.electricity_devices[3].hourly_wh[23],600.0),"last hourly history grows")
    after.electricity_devices.reverse()
    view.set_frame(after)
    check(view.positions==original,"positions invariant to input ordering and next frame")
    var missing:Dictionary=before.electricity_devices[3].duplicate(true)
    missing.hourly_wh[4]=null
    missing.quality="imputed"
    var m:Dictionary=S.metrics(missing)
    check(m.missing==1 and m.radius==0 and m.rate==null and m.glow==0,"missing history and flagged rate not fabricated")
    view.clear_source()
    check(view.positions.is_empty() and view.stars.is_empty(),"source clear")
    view.free()
    if failures==0: print("CONSTELLATION SELFTEST PASS")
    quit(0 if failures==0 else 1)
