# Milestone 1 verification (2026-12-26)

Godot 4.8 native macOS compatibility renderer. The current build is a functional first port, not an exact visual reproduction of the Processing/JOGL/MSAFluid implementation.

- Synthetic loopback: split/coalesced JSON lines, one malformed frame rejected, three utilities mapped to agents, simulation advanced.
- AMPds2 native data replay: original minute timestamps, all three utility channels, seven explicitly identified total/load records, 24 hourly history bins. Both mappings and first Leaves/Spiral geometry constructed successfully from live TCP receipt.
- AMPds2 electricity-only: only electricity emitted; no water or gas agent counts.
- R1Hz native data replay: source timestamps one second apart, main + 18 circuit histories, only electricity. Bounded history ring unit test verified 1,000 W held for 3,600 seconds integrates to 1,000 Wh; exact timestamp seek tested across variable-length CSV lines.
- Rendered native Godot screenshots: all four canvases and two explicit selected-device views captured from an actual AMPds2 TCP replay; no fabricated artwork screenshot. Local previews are excluded from Git pending final visual review.
- Not yet verified: exact original Processing rendering parity, independent remote device integration, full two-year playback, day-long soak, full original interaction controls and exact Processing parity. These remain follow-up work. No dataset files or original checkout modifications are included.

Reproduction: `./tests/run_smoke.sh`, then run `./start-ampds.command` or `./start-r1hz.command`. Keys 1–4 select canvases.

- Native connection panel manually tested: Disconnect cleared populations and stopped fresh data; Connect/reconnect restarted the AMPds2 replay; Artwork dropdown selected Spiral.
- Protocol selftest: fragmented/coalesced, duplicate sequence, wrong unit, explicit zero, missing utility, imputed rate, stale timeout, matching aggregate and invalid ratios.
- 25-sample continuous replay per source (AMPds2 at 60×, R1Hz native 1 Hz), cycling all four canvases: 25 accepted per run, zero rejected, spans 1,440,000 ms and 24,000 ms respectively.

- Native transport-independent Godot Web export compiled and ran in the actual browser via localhost bridge. AMPds2 frames rendered, converted through raw TCP to WebSocket; switching the URL preset to R1Hz displayed one-second replay and zero water/gas populations. R1Hz Spiral rendered its 19 electrical histories.
- Fullscreen button enlarged the artwork to the display, F restored browser view. The same configuration box accepts custom TCP URLs via a local explicit allowlist and direct WebSockets.
- Gateway tests verified a correct same-origin upgrade and payload, 403 for a nonlocal browser origin, and 403 for an unapproved TCP destination. No external service or raw household data is published.
