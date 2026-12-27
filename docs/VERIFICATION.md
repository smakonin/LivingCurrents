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

## Standalone fictional browser demo (2026-12-26)

The bundled `fictional-day-v1` generator uses a repeating fictional day. It emits the same JSON-lines protocol through the normal frame validator; it never opens a socket or reads a dataset. The source clock starts at 2020-01-01T18:40:00Z and advances 60 seconds every emitted wall second. Three disjoint electricity load profiles total 4,655 Wh/day (2,880 base, 800 cooling, 975 cooking), and the supplied aggregate is the exact binwise sum. The opening sample is 120 W while its preceding hour contains 753.333 Wh. The fictional water and gas profiles integrate to 210 L and 4.8 m³/day. These are examples, not measured or typical household consumption.

- Godot 4.8: `DEMO SELFTEST PASS` validates aggregate/hour bins, daily totals, source timestamp framing, source disconnect, selected-load comparison, and utility units across day rollover; `DEMO PASS frames=3 source=fictional-day-v1 leaves=480 rays=360` verifies actual renderer paths.
- Full regression: `tests/run_smoke.sh` and `python3 tests/test_web_bridge.py` passed, including actual AMPds2 and R1Hz replays, electricity-only AMPds2, malformed framing, and bridge access controls.
- Static Web export tested at `http://127.0.0.1:8788/?demo=1` behind Python's static server **without the bridge**. All four artwork modes drawn with the visible synthetic marker; selection showed Base load vs Remainder of Fictional total with no unavailable bins; fullscreen entered by button and exited using F. After compacting the configuration panel, verified the rebuilt export's first paint, panel within 1280×720, Disconnect (paused, no fallback), and explicit restart (seq 0). The static-server access log contained only export-asset GETs. This was a desktop browser check, not a deployed HTTPS or mobile browser test.
- Actual native Godot captures (Apple M6, compatibility OpenGL, 1280×720 logical viewport) are retained locally under `previews/synthetic-v1/`. `capture.txt` records the exact frame and palette of each. Mode 3 (Leaves, Autumn) and mode 4 (Spiral, Spring) were captured at seq 5 / 2020-01-01T18:45:00Z; selected views at seq 6, Base load. These images are screenshots of rendered fictional data, not generated illustrations.

The repository remains private; no public Pages or portfolio change is made in this step. No household samples are bundled in the web export.

## Constellations of Consumption (2026-12-26)

Fifth original artwork, distinct from the historical four. The fixture verifies that Cooking transitions 900→0 W at sequence 1439→1440 while complete daily 975 Wh remains invariant and latest hour rises 585→600 Wh. The star core remains the same radius while the halo target falls to zero. Additional tests check reordered device records, aggregate exclusion, missing history and imputed rate handling, and source reset. `CONSTELLATION SELFTEST PASS`; the full native replay and bridge regression suite also passed with 18 R1Hz load stars and six AMPds2 load stars (one explicit aggregate excluded).

The final browser export was opened at `http://127.0.0.1:8779/?artwork=5&source=r1hz` and showed actual R1Hz data (18 stars at seq 3, then Clothes Dryer selected, 3,170 Wh over 24h and 1 W now). Verified the visible five-artwork menu switching to Leaves, then the polished final preview with complete Fullscreen button and clicked star showing its orbital history. No raw household records included in the repository, no public release performed.

Six-point star refinement: measured the 12-vertex polygon area against the original equivalent-circle area; verified independent time-varying, bounded twinkle for positive observed power and no twinkle when zero or unavailable. Godot constellation selftest passed after rebuilding the web export. Visually confirmed six-point stars and current-power spikes in the real AMPds2 browser replay (six load stars).

Optical refinement following Stephen's astronomy image reference: replaced solid six-point polygons with a procedurally generated Gaussian core, soft bloom and three narrow tapered diffraction axes, and a denser decorative background. The source reference image itself is not bundled. Tests confirm the core radial falloff, transparent boundaries, ray-vs-gap contrast along all six directions, unchanged energy/rate mapping and bounded power-driven twinkle. Godot selftest and web build passed; actual browser rendered the three fictional appliance stars at sequence 2 with bright soft cores, visible fading rays and no hard outlines. The public repository and website remain unchanged.

Click-away refinement: selected star, empty-sky dismissal, repeated same-star toggle, and empty-sky no-op tests pass. Verified in the rebuilt browser preview by clicking Base load (2,880 Wh, 120 W) and then the empty sky; the ring disappeared and All appliances returned.

Compact control and focus refinement: replaced the always-visible artwork dropdown and text buttons with four icon-only controls, tested the artwork menu and switching to Leaves, settings panel, focus fullscreen without text or icons, and Escape and double-click return to normal view in the actual desktop web export. A Godot focus-event selftest additionally verifies double-tap, double-click, Escape, and visibility restoration; physical touchscreen was not tested. Positive observed appliance power now controls independently integrated shimmer phases, with monotonic frequency and amplitude (0–1.8 Hz primary, below 2.6 Hz secondary) and no zero/unknown twinkling. Energy size remains unchanged. Constellation and focus unit tests, both actual dataset replays, synthetic framing and bridge tests all passed.
The final shimmer scale approaches zero continuously with power; all whole-watt steps from 0 to 1,999 W are strictly monotonic for amplitude and frequency. Observed power transitions ease smoothly, missing current data stops shimmer immediately, and zero settles to stillness.

## Initial public release (2026-12-26)

Rebuilt Web release using Godot 4.8 (single-threaded WebAssembly/Compatibility). Published files are limited to generated Web export assets and project documentation, including runtime license notices. The actual R1Hz screenshot was captured at 1280×720 on Godot native at sequence 32, 2017-09-20T07:00:32Z, with 18 reported circuit stars (whole-house aggregate excluded). All five canvases and three selected-appliance views rendered successfully; the screenshot is unmodified. The public viewer runs the built-in fictional stream and has no raw dataset or TCP proxy.

## Custom-stream developer example (2026-12-26)

The standalone Python example is a loopback-only, three-utility fictional producer with three independent electrical loads and an explicit aggregate. Unit tests verify 4,655 Wh/day, 210 L/day, 4.8 m³/day, matching sum of load bins and simultaneous TCP clients with increasing sequence and newline framing. All five native Godot canvases and three selected-load views rendered from the external producer; the browser test used the documented local bridge, entered tcp://127.0.0.1:8768, showed the actual custom-stream-example source and 3 stars, and selected Cooking (975 Wh/24h, 900 W). The example uses source minutes at a one-second wall-clock cadence. The public browser build and original repositories were not changed.
