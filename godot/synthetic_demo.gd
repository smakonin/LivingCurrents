extends RefCounted
## Fictional periodic day, never reads a dataset or opens a connection.
## Each emitted source minute advances one minute per wall second.
const SOURCE = "fictional-day-v1"
const START_MS = 1577904000000 # 2020-01-01T18:40:00Z
const START_MINUTE = 1120
const IDS = ["BASE", "COOLING", "COOKING"]
const LABELS = ["Base load", "Cooling", "Cooking"]
var profiles: Array = []
var daily: Array = []
var means: Array = []
var deviations: Array = []

func _init() -> void:
    # The first three channels are disjoint electricity loads (W).
    # Water and gas are separate fictional periodic rates (L/min, m3/h).
    for channel in range(5):
        var values := PackedFloat64Array()
        var total := 0.0
        var squares := 0.0
        for minute in range(1440):
            var v := rate(channel, minute)
            values.append(v)
            total += v
            squares += v*v
        profiles.append(values)
        var mean := total/1440.0
        means.append(mean)
        deviations.append(sqrt(maxf(0.0,squares/1440.0-mean*mean)))
        daily.append(total if channel==3 else total/60.0)

static func rate(channel: int, minute: int) -> float:
    var m := posmod(minute,1440)
    match channel:
        0: return 120.0
        1: return 100.0 if m%60<20 else 0.0
        2: return 900.0 if (m>=420 and m<445) or (m>=1080 and m<1120) else 0.0
        3: return 6.0 if (m>=420 and m<435) or (m>=1100 and m<1120) else 0.0
        4: return 0.8 if m%60<15 else 0.0
    return 0.0

func utility(channel: int, minute: int, ru: String, vu: String) -> Dictionary:
    return {"rate":rate(channel,minute),"rate_unit":ru,"volume_unit":vu,
        "rolling_24h":daily[channel],"daily_mean":daily[channel],
        "mean_rate":means[channel],"std_rate":deviations[channel]}

func frame(seq: int) -> Dictionary:
    var minute := START_MINUTE+seq
    var total_bins: Array=[]
    total_bins.resize(24)
    total_bins.fill(0.0)
    var devices: Array=[]
    var current := 0.0
    for channel in range(3):
        var bins: Array=[]
        for hour in range(24):
            var energy := 0.0
            for m in range(minute-1440+60*hour,minute-1440+60*(hour+1)):
                energy += float(profiles[channel][posmod(m,1440)])/60.0
            bins.append(energy)
            total_bins[hour]+=energy
        var v := rate(channel,minute)
        current += v
        devices.append({"role":"load","id":IDS[channel],"label":LABELS[channel],"rate_w":v,"hourly_wh":bins})
    devices.push_front({"role":"total","id":"MAIN","label":"Fictional total","rate_w":current,"hourly_wh":total_bins})
    # Combined power variance is calculated from simultaneous fictional values,
    # not the sum of individual variances.
    var mean: float = means[0]+means[1]+means[2]
    var squares := 0.0
    for m in range(1440):
        var p := rate(0,m)+rate(1,m)+rate(2,m)
        squares+=p*p
    var electricity := {"rate":current,"rate_unit":"W","volume_unit":"Wh",
        "rolling_24h":daily[0]+daily[1]+daily[2],"daily_mean":daily[0]+daily[1]+daily[2],
        "mean_rate":mean,"std_rate":sqrt(maxf(0.0,squares/1440.0-mean*mean))}
    return {"schema":"living-currents/0.1","source":SOURCE,"kind":"synthetic","seq":seq,
        "ts_ms":START_MS+seq*60000,"cadence_ms":1000,
        "channels":{"electricity":electricity,"water":utility(3,minute,"L/min","L"),"natural_gas":utility(4,minute,"m3/h","m3")},
        "electricity_devices":devices}
