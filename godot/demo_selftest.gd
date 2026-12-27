extends SceneTree
const D=preload("res://synthetic_demo.gd")
const C=preload("res://stream_client.gd")
const E=preload("res://eco_canvas.gd")
var failures:=0

func check(value: bool, label: String) -> void:
    if not value:
        failures+=1
        printerr("FAIL: ",label)

func _initialize() -> void:
    var demo=D.new()
    var client=C.new()
    client.stop()
    client.status="connected"
    for seq in [0,1,800,1439,1440]:
        var f: Dictionary=demo.frame(seq)
        check(client.ingest((JSON.stringify(f)+"\n").to_utf8_buffer()),"fixture transport")
        var ds: Array=f.electricity_devices
        check(ds.size()==4 and ds[0].role=="total","explicit aggregate")
        var sums: Array=[0.0,0.0,0.0,0.0]
        for h in range(24):
            check(is_equal_approx(ds[0].hourly_wh[h],ds[1].hourly_wh[h]+ds[2].hourly_wh[h]+ds[3].hourly_wh[h]),"aggregate bin sum")
            for i in range(4):
                sums[i]+=ds[i].hourly_wh[h]
        for i in range(4):
            check(is_equal_approx(sums[i],[4655.0,2880.0,800.0,975.0][i]),"rolling daily energy")
        check(E.selected_pair(ds,"COOKING")[1].hourly_wh.size()==24,"valid selected-load history")
        check(is_equal_approx(f.channels.water.rolling_24h,210.0),"fictional water litres")
        check(is_equal_approx(f.channels.natural_gas.rolling_24h,4.8),"fictional gas cubic metres")
        if seq==0:
            check(ds[0].rate_w==120.0,"current 120 W")
            check(is_equal_approx(ds[0].hourly_wh[23],753.333333333),"last hour 753.333 Wh")
    check(client.accepted==5 and client.rejected==0 and client.fresh(),"accepted and fresh offline frames")
    client.stop()
    check(not client.fresh(),"disconnect clears offline frame")
    if failures==0: print("DEMO SELFTEST PASS")
    quit(0 if failures==0 else 1)
