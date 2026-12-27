# Living Currents Stream v0.1 — proposed project protocol

A display is a TCP client; a producer accepts persistent clients and sends UTF-8 JSON Lines (one JSON object followed by LF; CRLF accepted). TCP is a byte stream, so a client must buffer split frames and handle multiple frames in one read. Default demo port 8769, bound to localhost. No credentials or actual meter data are included. Cleartext TCP is for trusted local networks; for remote access use an authenticated encrypted tunnel or future TLS transport. Do not expose household telemetry or the demo server to the public Internet.

For a step-by-step integration guide and working producer, see [Connecting your own data](CUSTOM_STREAMS.md).

## Sample record

```json
{"schema":"living-currents/0.1","source":"home-meter","kind":"measured","seq":42,"ts_ms":1798329600000,"channels":{"electricity":{"rate":850,"rate_unit":"W","rolling_24h":19200,"daily_mean":15000,"volume_unit":"Wh","mean_rate":650,"std_rate":220},"water":{"rate":0,"rate_unit":"L/min","rolling_24h":340,"daily_mean":400,"volume_unit":"L","mean_rate":2.5,"std_rate":1.2},"natural_gas":{"rate":0.3,"rate_unit":"m3/h","rolling_24h":5,"daily_mean":4,"volume_unit":"m3","mean_rate":0.25,"std_rate":0.17}}}
```

- `schema`: exact version string; `source`: nonempty source identifier; `kind`: measured, synthetic or replay. `seq`: nonnegative, strictly increasing integer within a connection; `ts_ms`: sample timestamp in Unix UTC milliseconds, nondecreasing within a connection. Reconnection starts a fresh sequence scope.
- `channels`: snapshot. A channel can be omitted or null to indicate unavailable, never a measured zero. Every present channel must use the canonical units below. Missing or null numeric fields mean unknown, not zero. Valid numeric values are finite and nonnegative. Signed electricity export is a future extension; consumption rate is nonnegative in v0.1.
- `rate`: instantaneous demand; `rolling_24h` and `daily_mean`: accumulated quantity over previous 24 h and typical historical day, respectively; `mean_rate`, `std_rate`: historical instantaneous positive-demand statistics in rate units. The producer is responsible for calibration, history coverage, and using the same units. No measurement aggregation is implied by receipt cadence.

| channel | rate_unit | volume_unit |
|---|---|---|
| electricity | W | Wh |
| water | L/min | L |
| natural_gas | m3/h | m3 |

An unknown baseline disables that channel in the corresponding mode. For instantaneous mode, source-flagged imputed samples do not emit agents; rolling/history windows can include imputed values as disclosed. For a valid baseline, use ceil(rolling_24h / daily_mean) for normal mode (capped at 128 in prototype). In inverse mode, use the original formula, with electricity corrected by half the mean, lower bound zero, denominator mean + 1.8 × std, and floor(32 × (1 − adjusted/denominator)), clamped to 1…32.

Producers may emit at any cadence but this prototype treats frames older than the larger of 15 seconds and 3 × optional wall-clock cadence_ms (100–300000 ms) from receipt as stale for display freshness. The display checks transport freshness only, shows the source sample timestamp, and does not certify that a timestamp is current or that recorded history is complete. A disconnected/stale connection stops new dye injection. The client reconnects; it does not substitute demo data. Frame size limit 64 KiB, malformed/unknown/version/unit failures rejected. No consumer acknowledgments and no credentials; this is a draft project interoperability convention, not an industry standard.


## Optional electricity-only appliance history
A frame can contain just the electricity channel, or additional water/gas channels. Do not invent missing utilities. Optional `electricity_devices` is an array of up to 64 records with unique `id`, label, role (`total` or `load`; at most one total), `rate_w`, and exactly 24 `hourly_wh` values (oldest first; null means unknown). Each bin is the energy over a one-hour interval, consecutive and ending at ts_ms, not a power value. An aggregate-only stream may omit appliance records; an appliance canvas must not infer disaggregation from aggregate power. Optional quality distinguishes observed, imputed, derived. A replay uses historical ts_ms and kind=replay, not current measurements.

AMPds2 adapter uses WHE, WHW and WHG, P/Pt, inst_rate/counter, dm³ converted to m³ for gas only. Five selected appliance meters HPE, FGE, FRE, WOE, TVE plus explicit nonnegative derived remainder OTHER. Seven complete preceding 24-hour intervals supply fixed calibration per connection; positive non-imputed samples support instantaneous mean/std. Rolling totals and 24 hourly bins use counter differences from the cleaned series and may include reconstructed values. The adapter retains the source plus-sign flag per sample; it does not pretend every cleaned sample was observed. The dataset is never copied into the project.

Reference: Makonin et al. (2016), [AMPds2 descriptor, Table 4](https://doi.org/10.1038/sdata.2016.37).


## R1Hz
The R1Hz adapter uses only power.csv (W) and appliances.csv; main is the declared aggregate, not the sum of the presented circuits. All 18 explicit circuit histories are provided. The seven-day calibration and hourly totals integrate nonnegative one-second power readings (rectangular W·s / 3600 Wh). Missing or negative consumption values invalidate the corresponding interval rather than becoming zero. The input marker is retained; 's' and '+' are imputed and explicitly identified. The native 1 Hz sample timestamps stay unchanged even when playback is sped up. No gas/water or fictitious device channels. Files remain in their existing dataset directory.

Reference: [R1Hz dataset descriptor](https://doi.org/10.1109/IEEEDATA.2026.3746420), [source and marker documentation](https://github.com/smakonin/R1Hz.dataset).
