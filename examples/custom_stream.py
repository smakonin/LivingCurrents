#!/usr/bin/env python3
"""Self-contained, loopback-only Living Currents producer (fictional data).

Replace the profiles/history with your real readings and calibration to
integrate another data source. No external packages or datasets required.
"""
import argparse
import json
import socketserver
import statistics
import time

MINUTES = 1440
START_MS = 1577902800000  # Fictional 2020-01-01T18:20:00Z
START_MINUTE = 18 * 60 + 20

# Each profile contains the average rate for one minute. Disjoint electrical
# loads sum to the example whole-home meter. These are invented, not measured.
LOADS = [
    ("BASE", "Base load", [120.0] * MINUTES),
    ("COOL", "Cooling", [100.0 if m % 60 < 20 else 0.0 for m in range(MINUTES)]),
    ("COOK", "Cooking", [900.0 if 420 <= m < 445 or 1080 <= m < 1120 else 0.0
                          for m in range(MINUTES)]),
]
ELECTRIC = [sum(load[2][m] for load in LOADS) for m in range(MINUTES)]
WATER = [6.0 if 420 <= m < 435 or 1100 <= m < 1120 else 0.0
         for m in range(MINUTES)]
GAS = [0.8 if m % 60 < 15 else 0.0 for m in range(MINUTES)]


def quantity(profile, start, end, minutes_per_rate_unit):
    """Integrate a half-open interval [start, end) of one-minute samples."""
    return sum(profile[m % MINUTES] for m in range(start, end)) / minutes_per_rate_unit


def hourly_wh(profile, minute):
    return [quantity(profile, minute - MINUTES + h * 60,
                     minute - MINUTES + (h + 1) * 60, 60)
            for h in range(24)]


def channel(profile, minute, rate_unit, volume_unit, divisor):
    positive = [value for value in profile if value > 0]
    # One complete repeated fictional day is the exact historical baseline;
    # real producers should use independent, complete historical days.
    return {
        "rate": profile[minute % MINUTES],
        "rate_unit": rate_unit,
        "rolling_24h": quantity(profile, minute - MINUTES, minute, divisor),
        "daily_mean": sum(profile) / divisor,
        "volume_unit": volume_unit,
        "mean_rate": statistics.mean(positive) if positive else None,
        "std_rate": statistics.pstdev(positive) if positive else None,
    }


def make_frame(seq, cadence_ms=1000):
    minute = START_MINUTE + seq
    devices = [
        {"id": id_, "label": label, "role": "load",
         "rate_w": profile[minute % MINUTES], "hourly_wh": hourly_wh(profile, minute)}
        for id_, label, profile in LOADS
    ]
    devices.insert(0, {
        "id": "MAIN", "label": "Fictional total", "role": "total",
        "rate_w": ELECTRIC[minute % MINUTES], "hourly_wh": hourly_wh(ELECTRIC, minute)
    })
    return {
        "schema": "living-currents/0.1",
        "source": "custom-stream-example",
        "kind": "synthetic",
        "seq": seq,
        "ts_ms": START_MS + seq * 60000,
        "cadence_ms": cadence_ms,
        "channels": {
            "electricity": channel(ELECTRIC, minute, "W", "Wh", 60),
            "water": channel(WATER, minute, "L/min", "L", 1),
            "natural_gas": channel(GAS, minute, "m3/h", "m3", 60),
        },
        "electricity_devices": devices,
    }


def encode(frame):
    return (json.dumps(frame, separators=(",", ":"), allow_nan=False) + "\n").encode("utf-8")


class Producer(socketserver.ThreadingTCPServer):
    allow_reuse_address = True
    daemon_threads = True


class Client(socketserver.BaseRequestHandler):
    def handle(self):
        # Each connection starts a fresh sequence and fictional replay.
        seq = 0
        self.request.settimeout(5)
        try:
            while True:
                self.request.sendall(encode(make_frame(seq, self.server.cadence_ms)))
                seq += 1
                time.sleep(self.server.cadence_ms / 1000)
        except OSError:
            pass  # Consumer disconnected; other connections are unaffected.


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--port", type=int, default=8768)
    parser.add_argument("--cadence-ms", type=int, default=1000,
                        help="wall-clock interval in milliseconds (100–300000)")
    parser.add_argument("--print-frame", action="store_true",
                        help="emit the first JSON line, without opening a socket")
    args = parser.parse_args()
    if not 1 <= args.port <= 65535 or not 100 <= args.cadence_ms <= 300000:
        parser.error("port or cadence outside valid range")
    if args.print_frame:
        print(encode(make_frame(0, args.cadence_ms)).decode("utf-8"), end="")
        return
    with Producer(("127.0.0.1", args.port), Client) as server:
        server.cadence_ms = args.cadence_ms
        print(f"Fictional custom stream listening on tcp://127.0.0.1:{args.port}", flush=True)
        try:
            server.serve_forever()
        except KeyboardInterrupt:
            pass


if __name__ == "__main__":
    main()
