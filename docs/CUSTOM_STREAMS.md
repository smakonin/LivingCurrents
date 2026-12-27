# Connecting your own data to Living Currents

Living Currents is a **consumer** of real-time or historical utility data. A custom
stream is a producer that reads meters, sensors, a database, or a recorded dataset,
calculates the required history, and emits the Living Currents v0.1 protocol.
You do not need to edit Godot or recreate any artwork.

## 1. Run a working stream

Clone the project from GitHub and open a terminal in its root. The [example producer](../examples/custom_stream.py) uses
only Python 3's standard library and fictional data; no meter or dataset is
required.

```bash
python3 examples/custom_stream.py
```

It listens on `tcp://127.0.0.1:8768`, sends one JSON Lines record per real second,
and advances the fictional source clock one minute per record. This is a synthetic
replay, not a claim about measured household consumption. Each connection starts
a fresh sequence. Press Ctrl+C to stop the example.

Inspect a single complete frame without starting a server:

```bash
python3 examples/custom_stream.py --print-frame | python3 -m json.tool
```

## 2. Connect the display

**Native Godot:** open `godot/project.godot` in Godot 4, run the project, click
the gear icon, enter `tcp://127.0.0.1:8768`, and select Connect. Alternatively:

```bash
godot --path godot -- --host 127.0.0.1 --port 8768 --artwork 5
```

**Local browser:** use the already-built Web files shipped in `docs/`. In a
second terminal, run the local TCP-to-WebSocket bridge with your exact endpoint:

```bash
python3 scripts/web_bridge.py --directory docs --port 8780 --allow tcp://127.0.0.1:8768
```

Open [the local viewer](http://127.0.0.1:8780/?artwork=5), click the gear, select
the custom stream option if shown, enter the TCP URL above, and select Connect.
The default AMPds2 preset may be unavailable until you change the address. The
bridge allows only explicitly listed TCP endpoints from its own local origin.

**[Public HTTPS browser viewer](https://makonin.com/LivingCurrents/?artwork=5):**
the public demo has no TCP proxy. Browsers cannot connect directly to raw TCP,
and HTTPS pages cannot use insecure `ws://` connections. If you already operate
an authorized secure WebSocket service, send the same UTF-8 JSON Lines records,
including the trailing newline, over `wss://` and enter that URL in Settings.
The WebSocket server must permit the viewer's origin and use a trusted TLS
certificate. The public viewer does not provide an authentication-token field;
do not put secrets in URLs, or expose private household telemetry merely to
use the remote viewer. Use the native app or local bridge for private data.

## 3. Implement the protocol

The producer is a TCP server (or an appropriate secure WebSocket server).
The display initiates a persistent connection and receives frames; it sends no
application-level requests or acknowledgments. Write **one UTF-8 JSON object
followed by LF (newline)** per frame. TCP reads and writes need not align to
frame boundaries.

An electricity-only snapshot can look like this (all quantities are illustrative):

```json
{
  "schema": "living-currents/0.1",
  "source": "my-meter",
  "kind": "measured",
  "seq": 0,
  "ts_ms": 1798329600000,
  "cadence_ms": 1000,
  "channels": {
    "electricity": {
      "rate": 850,
      "rate_unit": "W",
      "rolling_24h": 19200,
      "daily_mean": 15000,
      "volume_unit": "Wh",
      "mean_rate": 650,
      "std_rate": 220
    }
  }
}
```

Use the actual observation time as `ts_ms` (Unix milliseconds, UTC), not a
formatted date string or an epoch in seconds. Use a stable source identifier
and strictly increasing nonnegative integer `seq` per connection. The source
timestamp must be positive and nondecreasing. Set `kind` to `measured`,
`replay`, or `synthetic` accurately. Use `cadence_ms` (100–300000) for the expected
**wall-clock** interval; replay timestamps retain the original source timeline.

| Utility | Instantaneous rate | Accumulated quantity |
| --- | --- | --- |
| Electricity | W | Wh |
| Water | L/min | L |
| Natural gas | m3/h | m3 |

Use these exact unit strings. Rates and quantities must be finite and
nonnegative. If your meter reports kW or kWh, multiply by 1,000 to convert to
W or Wh. Convert gas from litres to m³ by dividing by 1,000. Do not silently
convert net export into positive consumption. The current protocol does not
represent signed export.

An aggregate-only producer can drive the two Elements artworks using
`channels`. For Normal, supply rolling 24-hour accumulated quantity and an
independently calculated historical daily mean. For Inverse, supply current
rate and the historical positive-rate mean and population standard deviation.
Missing channel or numeric field = unknown. A measured zero = numeric `0`.
Unknown denominators/history must not be filled with made-up values.

### Appliance-level data

To enable Leaves, Spirals, and Constellations with individual appliances, add
`electricity_devices` alongside `channels`. Each device has a stable short
`id`, human-readable `label`, `role` (`load` or `total`), current `rate_w`, and
exactly 24 `hourly_wh` values. Use at most 64 records and at most one explicit
aggregate total. IDs must be unique. This example is one constant 120 W
load for the whole preceding day:

```json
{
  "id": "BASE",
  "label": "Base load",
  "role": "load",
  "rate_w": 120,
  "hourly_wh": [
    120,120,120,120,120,120,120,120,120,120,120,120,
    120,120,120,120,120,120,120,120,120,120,120,120
  ]
}
```

Hours are ordered **oldest to newest** and are consecutive one-hour intervals
ending at `ts_ms`. Use Wh, not W. In this case the complete core represents
2,880 Wh, and the halo/shimmer responds to the current 120 W. Do not report a
whole-home aggregate again as a load, or sum overlapping circuits as if they
were independent. Do not infer appliance data from aggregate demand.
Incomplete hourly coverage is `null`; a known non-consuming hour is zero.
For imputed or derived instantaneous values, identify the quality explicitly:
`"quality": "imputed"` or `"quality": "derived"` on the relevant record.
Constellations does not twinkle on unobserved rates.

## 4. Compute history from real observations

For uniformly sampled average electricity power `P` over interval duration
`dt` seconds, interval energy in Wh is `P * dt / 3600`. For water rate
in L/min, volume is `rate * dt / 60`; for gas rate in m³/h it is
`rate * dt / 3600`. If a trustworthy cumulative meter is available, use
counter differences after handling resets, wraparound, units and gaps.
Instantaneous samples require a justified integration method; do not assume
receipt cadence equals observation duration.

Maintain enough history for the rolling window and a separately defined
historical baseline. Compute each hourly bin over its exact interval, dividing
energy crossing a boundary appropriately. If a gap means the total is not
known, mark it `null` rather than filling it with zero or pretending a partial
sum is a complete day. Calibrate using complete days of the same units and
document the reference period, integration method, and imputation.

For an existing source, replace the example's fictional profiles and history
functions with an adapter to actual sensors, a database, or an existing
data-collection pipeline. Keep the transport and JSON serialization logic.
The repository also contains adapters for [AMPds2](../scripts/ampds_replay.py) and [R1Hz](../scripts/r1hz_replay.py) as realistic examples
of multi-utility and appliance-level replay, including source timestamps and
quality flags.

## 5. Verify the integration

- Check the status shows your source, kind, sequence number and sample timestamp,
  with no stale or waiting message. Disconnecting must not silently switch to
  demo data.
- Try Normal and Inverse using a known rolling total and current demand.
- For appliance streams, select each of the three appliance artworks. Click an
  appliance star to inspect its hourly Wh history, and click empty sky to
  dismiss it. Check that increasing power smoothly increases shimmer while
  the core still represents the preceding 24-hour Wh.
- Test measured zero separately from missing data, a reconnect, and a deliberate
  gap. Keep each encoded line at or below the 64 KiB frame limit.
- The display considers the connection stale after max(15 s, 3 × cadence).
  This tests receipt freshness, not whether the source observation is current.

Run `python3 tests/test_custom_stream.py` to verify the example calculations, frame boundaries, and two simultaneous clients.

For the complete technical contract and source-specific conventions, see
[STREAM.md](STREAM.md). This is a project interoperability protocol, not a
ratified industry standard.
