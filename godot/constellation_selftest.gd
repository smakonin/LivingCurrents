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
    check(S.twinkle(0,Vector2(1,2))==1.0 and S.twinkle(null,Vector2(1,2))==1.0,"off and unavailable stars cannot twinkle")
    check(S.twinkle_frequency(0)==0.0 and S.twinkle_amplitude(0)==0.0 and S.twinkle_frequency(.00001)<.001,"continuous to zero")
    check(S.twinkle_frequency(1800)>S.twinkle_frequency(120) and S.twinkle_frequency(120)>S.twinkle_frequency(1),"higher demand twinkles faster")
    check(S.twinkle_amplitude(1800)>S.twinkle_amplitude(120),"higher demand shimmers more")
    for w in range(1,2000):
        check(S.twinkle_frequency(w)>S.twinkle_frequency(w-1) and S.twinkle_amplitude(w)>S.twinkle_amplitude(w-1),"continuous monotonic scale")
    check(S.twinkle_frequency(100000)*1.43<3.0,"bounded gentle frequency")
    check(not is_equal_approx(S.twinkle(900,Vector2.ZERO),S.twinkle(900,Vector2(1,2))),"active star varies smoothly")
    for t in range(100): check(S.twinkle(900,Vector2(float(t)/10.0,float(t)/7.0))>=.72 and S.twinkle(900,Vector2(float(t)/10.0,float(t)/7.0))<=1.28,"bounded twinkle")
    check(is_equal_approx(S.optical_alpha(Vector2.ZERO,0),1.0),"bright core center")
    check(S.optical_alpha(Vector2(.3,0),0)>S.optical_alpha(Vector2(.6,0),0),"radial smooth falloff")
    check(S.optical_alpha(Vector2(1,0),0)==0 and S.optical_alpha(Vector2(1,0),2)==0,"no hard texture edge")
    for axis in range(6):
        var ray:=Vector2.from_angle(axis*PI/3.0)*.5
        var gap:=Vector2.from_angle((axis+.5)*PI/3.0)*.5
        check(S.optical_alpha(ray,2)>S.optical_alpha(gap,2)*5.0,"six narrow tapered diffraction rays")
    var size:=Vector2(1280,720)
    var star_point:Vector2=view.stars[0].p*size
    check(view.select_at(star_point,size) and view.selected_id==view.stars[0].id,"click star selects")
    check(view.select_at(Vector2(10,700),size) and view.selected_id=="","click empty sky dismisses ring")
    check(not view.select_at(Vector2(10,700),size),"empty sky with no selection is no-op")
    check(view.select_at(star_point,size) and view.select_at(star_point,size) and view.selected_id=="","same star toggles ring")
    view.clear_source()
    check(view.positions.is_empty() and view.stars.is_empty(),"source clear")
    view.free()
    if failures==0: print("CONSTELLATION SELFTEST PASS")
    quit(0 if failures==0 else 1)
