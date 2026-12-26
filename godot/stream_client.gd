extends RefCounted
## A non-blocking TCP JSON-lines reader; frame boundaries are independent of TCP reads.
signal received(frame: Dictionary)
const LIMIT = 65536
const UNITS = {
    "electricity": ["W", "Wh"],
    "water": ["L/min", "L"],
    "natural_gas": ["m3/h", "m3"]
}
const FIELDS = ["rate", "rolling_24h", "daily_mean", "mean_rate", "std_rate"]
var enabled := true
var host := "127.0.0.1"
var port := 8769
var peer: StreamPeerTCP
var ws: WebSocketPeer
var websocket_url := ""
var buffer := PackedByteArray()
var status := "disconnected"
var next_retry := 0.0
var connect_started := 0.0
var last_sequence := -1
var last_ts := -1
var source_id := ""
var accepted := 0
var rejected := 0
var last_frame: Dictionary = {}
var last_receipt := -1000.0

func clock_now() -> float:
    return Time.get_ticks_msec() * 0.001

func fresh() -> bool:
    return status == "connected" and not last_frame.is_empty() and clock_now() - last_receipt <= maxf(15.0,3.0*float(last_frame.get("cadence_ms",0))/1000.0)

func disconnect_now() -> void:
    if peer != null:
        peer.disconnect_from_host()
    peer = null
    if ws!=null:
        ws.close()
    ws=null
    buffer.clear()
    status = "disconnected"
    next_retry = clock_now() + 2.0
    last_frame = {}
    last_sequence = -1
    last_ts = -1
    source_id = ""

func configure(new_host: String, new_port: int) -> void:
    disconnect_now()
    host=new_host
    port=new_port
    websocket_url=""
    enabled=true
    next_retry=0.0

func configure_websocket(url: String) -> void:
    disconnect_now()
    websocket_url=url
    enabled=true
    next_retry=0.0

func update_websocket() -> void:
    var now:=clock_now()
    if ws==null:
        if now<next_retry:
            return
        ws=WebSocketPeer.new()
        ws.inbound_buffer_size=262144
        if ws.connect_to_url(websocket_url)!=OK:
            disconnect_now()
            return
        status="connecting"
        connect_started=now
    ws.poll()
    match ws.get_ready_state():
        WebSocketPeer.STATE_CONNECTING:
            if now-connect_started>8.0:
                disconnect_now()
        WebSocketPeer.STATE_OPEN:
            status="connected"
            for i in range(mini(ws.get_available_packet_count(),32)):
                if not ingest(ws.get_packet()):
                    disconnect_now()
                    return
        _:
            disconnect_now()

func stop() -> void:
    enabled=false
    disconnect_now()
    status="paused"

func update() -> void:
    if not enabled:
        return
    if websocket_url!="":
        update_websocket()
        return
    var now := clock_now()
    if peer == null:
        if now < next_retry:
            return
        peer = StreamPeerTCP.new()
        if peer.connect_to_host(host, port) != OK:
            disconnect_now()
            return
        connect_started = now
        status = "connecting"
    if peer.poll() != OK:
        disconnect_now()
        return
    match peer.get_status():
        StreamPeerTCP.STATUS_CONNECTING:
            if now - connect_started > 5.0:
                disconnect_now()
            return
        StreamPeerTCP.STATUS_CONNECTED:
            status = "connected"
        _:
            disconnect_now()
            return
    var n := mini(peer.get_available_bytes(), LIMIT)
    if n > 0:
        var result := peer.get_data(n)
        if result[0] != OK:
            disconnect_now()
            return
        if not ingest(result[1]):
            disconnect_now()

func ingest(data: PackedByteArray) -> bool:
    buffer.append_array(data)
    while true:
        var boundary := buffer.find(10)
        if boundary < 0:
            return buffer.size() <= LIMIT
        if boundary > LIMIT:
            rejected += 1
            return false
        var raw := buffer.slice(0, boundary)
        buffer = buffer.slice(boundary + 1)
        var line := raw.get_string_from_utf8().strip_edges()
        if line.is_empty():
            continue
        var parser := JSON.new()
        if parser.parse(line) != OK:
            rejected += 1
            continue
        var parsed: Variant = parser.data
        if not valid_frame(parsed):
            rejected += 1
            continue
        var f: Dictionary = parsed
        last_sequence = int(f.seq)
        last_ts = int(f.ts_ms)
        source_id = f.source
        accepted += 1
        last_receipt = clock_now()
        last_frame = f
        received.emit(f)
    return true

static func valid_number(x: Variant) -> bool:
    return (x is int or x is float) and is_finite(float(x)) and float(x) >= 0.0

func valid_frame(x: Variant) -> bool:
    if not x is Dictionary:
        return false
    var f: Dictionary = x
    if f.get("schema") != "living-currents/0.1" or not f.get("source") is String:
        return false
    if f.source.is_empty() or f.source.length() > 256 or (source_id != "" and f.source != source_id):
        return false
    if f.get("kind") not in ["measured","synthetic","replay"]:
        return false
    if not valid_number(f.get("seq")) or not valid_number(f.get("ts_ms")):
        return false
    if float(f.seq) != floor(float(f.seq)) or float(f.ts_ms) != floor(float(f.ts_ms)):
        return false
    if int(f.seq) <= last_sequence or int(f.ts_ms) <= 0 or int(f.ts_ms) < last_ts:
        return false
    if f.has("cadence_ms") and (not valid_number(f.cadence_ms) or float(f.cadence_ms)<100 or float(f.cadence_ms)>300000):
        return false
    var cs: Variant = f.get("channels")
    if not cs is Dictionary:
        return false
    for key in cs:
        if not UNITS.has(key):
            return false
        var c: Variant = cs[key]
        if c == null:
            continue
        if not c is Dictionary or c.get("rate_unit") != UNITS[key][0] or c.get("volume_unit") != UNITS[key][1]:
            return false
        for field in FIELDS:
            if c.get(field) != null and not valid_number(c.get(field)):
                return false
    if f.has("electricity_devices"):
        var devices: Variant = f.electricity_devices
        if not devices is Array or devices.size()>64:
            return false
        var ids: Dictionary = {}
        var total_count := 0
        for d in devices:
            if not d is Dictionary or not d.get("id") is String or not d.get("label") is String:
                return false
            if d.id.is_empty() or d.id.length()>64 or d.label.length()>128 or ids.has(d.id):
                return false
            ids[d.id]=true
            if d.get("role") not in ["total","load"]:
                return false
            if d.role=="total":
                total_count+=1
            if d.get("rate_w")!=null and not valid_number(d.rate_w):
                return false
            if not d.get("hourly_wh") is Array or d.hourly_wh.size()!=24:
                return false
            for value in d.hourly_wh:
                if value!=null and not valid_number(value):
                    return false
        if total_count>1:
            return false
    return true
