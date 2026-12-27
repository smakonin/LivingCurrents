"""No datasets or nonstandard Python packages needed."""
import json
import socket
import sys
import threading
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "examples"))
import custom_stream as example


class CustomStreamTests(unittest.TestCase):
    def test_frame_history_and_units(self):
        # Opening cooking interval is active; 20 fictional minutes later it ends.
        for seq in (0, 19, 20, 1439, 1440):
            frame = example.make_frame(seq)
            self.assertEqual(frame["schema"], "living-currents/0.1")
            self.assertEqual(frame["kind"], "synthetic")
            self.assertEqual(frame["ts_ms"], example.START_MS + seq * 60_000)
            self.assertEqual(frame["cadence_ms"], 1000)
            total, *loads = frame["electricity_devices"]
            self.assertEqual(total["role"], "total")
            self.assertEqual(len({d["id"] for d in frame["electricity_devices"]}), 4)
            self.assertEqual(total["rate_w"], sum(d["rate_w"] for d in loads))
            self.assertEqual(len(total["hourly_wh"]), 24)
            for h in range(24):
                self.assertAlmostEqual(total["hourly_wh"][h],
                                       sum(d["hourly_wh"][h] for d in loads))
            channels = frame["channels"]
            self.assertAlmostEqual(sum(total["hourly_wh"]), 4655)
            self.assertAlmostEqual(channels["electricity"]["rolling_24h"], 4655)
            self.assertAlmostEqual(channels["water"]["rolling_24h"], 210)
            self.assertAlmostEqual(channels["natural_gas"]["rolling_24h"], 4.8)
            self.assertEqual(channels["electricity"]["rate_unit"], "W")
            self.assertEqual(channels["water"]["volume_unit"], "L")
            self.assertEqual(channels["natural_gas"]["volume_unit"], "m3")
        self.assertEqual(example.make_frame(19)["electricity_devices"][-1]["rate_w"], 900)
        self.assertEqual(example.make_frame(20)["electricity_devices"][-1]["rate_w"], 0)

    def test_tcp_connections_and_framing(self):
        with example.Producer(("127.0.0.1", 0), example.Client) as server:
            server.cadence_ms = 100
            worker = threading.Thread(target=server.serve_forever, daemon=True)
            worker.start()
            try:
                with socket.create_connection(server.server_address, timeout=3) as a, \
                     socket.create_connection(server.server_address, timeout=3) as b:
                    with a.makefile("rb") as stream_a, b.makefile("rb") as stream_b:
                        for seq in (0, 1, 2):
                            for stream in (stream_a, stream_b):
                                line = stream.readline(65537)
                                self.assertTrue(line.endswith(b"\n"))
                                self.assertLessEqual(len(line), 65536)
                                frame = json.loads(line)
                                self.assertEqual(frame["seq"], seq)
                                self.assertEqual(frame["cadence_ms"], 100)
            finally:
                server.shutdown()
                worker.join(timeout=3)


if __name__ == "__main__":
    unittest.main()
