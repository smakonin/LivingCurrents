extends RefCounted
## Re-expression of the original ConsumptionData.pde population formulas.
const KEYS = ["electricity", "water", "natural_gas"]
const HUES = [45.0 / 360.0, 165.0 / 360.0, 285.0 / 360.0]
const NORMAL_CAP = 128
const SWARM_SIZE = 32

static func counts(frame: Dictionary, inverse: bool) -> Array[int]:
    var result: Array[int] = [0, 0, 0]
    var channels: Dictionary = frame.get("channels", {})
    for i in range(KEYS.size()):
        var ch: Variant = channels.get(KEYS[i])
        if not ch is Dictionary:
            continue
        if inverse:
            if ch.get("quality") == "imputed":
                continue
            if ch.get("rate") == null or ch.get("mean_rate") == null or ch.get("std_rate") == null:
                continue
            var mean := float(ch.mean_rate)
            var limit := mean + 1.8 * float(ch.std_rate)
            if limit <= 0:
                continue
            var adjusted := maxf(0.0, float(ch.rate) - (mean / 2.0 if i == 0 else 0.0))
            result[i] = int(clampf(floor(SWARM_SIZE * (1.0 - adjusted / limit)), 1.0, SWARM_SIZE))
        else:
            if ch.get("rolling_24h") == null or ch.get("daily_mean") == null or float(ch.daily_mean) <= 0:
                continue
            result[i] = int(clampf(ceil(float(ch.rolling_24h) / float(ch.daily_mean)), 0.0, NORMAL_CAP))
    return result
