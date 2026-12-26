extends SceneTree
const C=preload("res://stream_client.gd")
const M=preload("res://mapping.gd")
const E=preload("res://eco_canvas.gd")
var failures:=0

func check(value:bool,label:String) -> void:
    if not value:
        failures+=1
        printerr("FAIL ",label)

func frame(seq:int=0)->Dictionary:
    return {"schema":"living-currents/0.1","kind":"replay","source":"test","seq":seq,"ts_ms":1000000+seq*1000,
        "channels":{"electricity":{"rate":500,"rate_unit":"W","rolling_24h":1500,"daily_mean":1000,"volume_unit":"Wh","mean_rate":400,"std_rate":200,"quality":"observed"}}}

func line(f:Dictionary)->PackedByteArray:
    return (JSON.stringify(f)+"\n").to_utf8_buffer()

func _initialize()->void:
    var client=C.new()
    var a:=line(frame())
    check(client.ingest(a.slice(0,12)) and client.accepted==0,"partial frame")
    var rest:=a.slice(12)
    rest.append_array(line(frame(1)))
    check(client.ingest(rest) and client.accepted==2,"coalesced frame")
    check(client.ingest(line(frame(1))) and client.rejected==1,"duplicate sequence")
    var invalid:=frame(2)
    invalid.channels.electricity.rate_unit="kW"
    check(client.ingest(line(invalid)) and client.rejected==2,"wrong unit")
    check(M.counts(frame(),false)==[2,0,0],"normal population and missing utilities")
    check(M.counts(frame(),true)==[19,0,0],"instant original adjusted formula")
    var filled:=frame(2)
    filled.channels.electricity.quality="imputed"
    check(M.counts(filled,true)==[0,0,0],"imputed instant disabled")
    var zero:=frame(2)
    zero.channels.electricity.rolling_24h=0
    check(M.counts(zero,false)==[0,0,0],"known zero not invented")
    client.status="connected"
    client.last_receipt=client.clock_now()-16
    check(not client.fresh(),"freshness timeout")
    client.last_frame.cadence_ms=60000
    check(client.fresh(),"one-minute source stays fresh")
    client.last_receipt=client.clock_now()-181
    check(not client.fresh(),"one-minute source eventually expires")
    client.stop()
    check(not client.fresh() and not client.enabled and client.last_frame.is_empty(),"manual disconnect clears source")
    client.configure("localhost",18779)
    check(client.enabled and client.host=="localhost" and client.port==18779,"explicit reconnect")
    var values:Array=[]; values.resize(24); values.fill(100.0)
    var selected:Array=[]; selected.resize(24); selected.fill(25.0)
    selected[1]=110.0
    values[2]=0.0
    var devices=[{"id":"house","label":"House","role":"total","hourly_wh":values},{"id":"appliance","label":"Appliance","role":"load","hourly_wh":selected}]
    var pair:=E.selected_pair(devices,"appliance")
    check(pair[0].hourly_wh[0]==75 and pair[1].hourly_wh[0]==25,"remaining aggregate")
    check(pair[0].hourly_wh[1]==null and pair[1].hourly_wh[2]==null,"invalid share unavailable")
    check(E.selected_pair(devices.slice(1),"appliance").is_empty(),"no inferred aggregate")
    if failures==0:
        print("PROTOCOL SELFTEST PASS")
    quit(0 if failures==0 else 1)
