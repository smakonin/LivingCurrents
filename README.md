# Living Currents — real-time data as living art

**[Launch the browser artwork](https://makonin.com/LivingCurrents/?artwork=5)** · [Connect your own data](docs/CUSTOM_STREAMS.md) · [Stream protocol](docs/STREAM.md) · [Original projects and citations](docs/ORIGINAL.md)

![Constellations of Consumption rendered in Godot with R1Hz replay](docs/media/constellations-r1hz.png)

*Actual Living Currents screenshot using R1Hz electricity data. The public browser viewer instead starts with a clearly labelled fictional demonstration; no household dataset is bundled.*

A combined revival of Elements of Consumption (2011) by Stephen Makonin, Philippe Pasquier and Lyn Bartram, and eco-vis (2012) by Stephen Makonin, Maryam H Kashani and Lyn Bartram. The archived original Processing checkout is preserved in `OG/` (EoC) and `OG-eco-vis/` (eco-vis) at the revision recorded in `docs/ORIGINAL.md`.

**Initial public release**: native Godot display with five experimental artworks, original three EoC hues and both population mappings, a real TCP receiver, and AMPds2 and R1Hz playback adapters. This is a first visual port, not a pixel-identical reproduction of the original MSAFluid solver or timing.

## Run
- Open `godot/project.godot` in Godot 4.
- Or run `./start-demo.command` on macOS: it starts a localhost **synthetic** TCP producer and launches the native artwork.
- For an existing compatible feed: run Godot with `--path godot -- --host 192.168.1.10 --port 8769` (replace with your authorized endpoint). Without a connection or fresh sample the artwork fades rather than silently switching to synthetic readings.

To run a real historical data replay, run `./start-ampds.command --speed 60` (default dataset folder `~/ai/datasets/AMPds.v2`). Add `--electricity-only` for electricity-only streams. Original data timestamps retained; 60× replay advances one recorded minute per real second. Seven days of prior records calibrate both modes, so default playback starts just after the first seven days.

Keys: **1** Normal (last 24 h relative to historical daily mean), **2** Inverse (instantaneous demand against historical rate statistics); **3** Leaves, **4** Spiral (first experimental reimplementations of the original eco-vis artworks, with optional electricity device history); **[ / ]** previous/next appliance, **0** all appliances, **P** switch Autumn/Spring palette; **5** Constellations of Consumption (new for Living Currents); **C** open native connection panel (hostname, port, reconnect/disconnect, artwork); **H** enter/leave clean fullscreen focus mode, **F** toggle regular fullscreen, **Esc** exit focus/fullscreen or close. Double-click or double-tap in focus mode to restore normal view.

See [Connect your own data](docs/CUSTOM_STREAMS.md) for a complete tutorial and runnable Python producer, and [Living Currents Stream v0.1](docs/STREAM.md) for the proposed wire protocol and units. The R1Hz adapter runs with `./start-r1hz.command` (default `~/ai/datasets/R1Hz`, speed 1×), with original one-second timestamps and all 18 explicit electricity circuit histories.

A producer must supply the historical statistics for the selected mode; the display does not invent a baseline. The demo computes *fixture* values, not real meter history. Live data is never sent to a public service. Native TCP works directly; the local browser version uses the WebSocket gateway below.

Original code/license and attribution are retained in OG. See [original source notes](docs/ORIGINAL.md) and [citation](docs/please_cite.bib). No original repository has been modified. Local legacy checkouts and datasets are excluded from Git; original source, licences, and citations can also be retrieved from the pinned URLs in docs/ORIGINAL.md.

Verification: run `./tests/run_smoke.sh` with the two published datasets in their default local directories. See [milestone verification](docs/VERIFICATION.md).


## Browser viewer
Run `./start-web.command` to start both local replay sources, then open http://127.0.0.1:8779/. The same Godot artworks have four compact icons: artwork menu, settings, fullscreen, and focus. Choose AMPds2 or R1Hz from the local preset dropdown (then Connect), or type a stream URL such as `tcp://127.0.0.1:8769`. The localhost gateway converts the authorized TCP stream into WebSocket messages. To connect a different TCP producer, start the gateway with its explicit allowlist: `python3 scripts/web_bridge.py --allow tcp://meter-host:8769`. You can also type a direct WebSocket URL; HTTPS origins require secure `wss://`. The gateway binds loopback only and accepts only the matching local browser origin and allowlisted endpoints. GitHub Pages by itself cannot proxy TCP.

### Standalone synthetic browser demo

The Web export starts the clearly labelled **fictional-day-v1** demo on a non-local origin. No live endpoint, bridge, household dataset, or external feed is required. Each wall second advances a fictional source minute. Configure selects the artwork, appliance comparison, palette, or a user-supplied secure WebSocket. The local gateway still starts with the AMPds2 replay preset; click **Try synthetic demo (no network)** to switch deliberately. Disconnect does not fall back to synthetic data.

The public browser viewer uses GitHub Pages. To regenerate the publishable files under `docs/`, run `./build-pages.command` (source code and static export are kept in the same repository). To preview the static deployment locally, run `./build-web.command`, then `python3 -m http.server 8788 --bind 127.0.0.1 --directory web`, and open [the static preview](http://127.0.0.1:8788/?demo=1). Native Godot can also run with `-- --demo`. The built-in fixture is not an actual meter trace and is separate from the TCP producer used in stream-framing tests.

### Constellations of Consumption

An original artwork for Living Currents: each reported electrical load occupies a stable colored star. The soft luminous core footprint encodes complete rolling 24-hour Wh using a square-root radius parameter (13 logical pixels at 1,000 Wh, capped at 34 for display safety); the separate fading halo and fine six-ray diffraction pattern respond to current W with a fixed square-root response saturating at 2,000 W. The optical texture is procedurally generated, with smooth Gaussian falloff to transparency rather than a solid star-shaped outline. Stars with positive observed power gently twinkle independently. As power increases, the primary shimmer frequency rises from zero to 1.8 Hz (secondary component below 2.6 Hz), with a modest increase in amplitude and smooth easing between source samples; the core area and position remain fixed, and zero/unavailable power does not twinkle. Clicking a star or using [ / ] selects it and reveals its 24 oldest-first hourly Wh points on an orbit. Click the same star or anywhere in empty sky to hide the orbit. Null bins make gaps, observed zero bins are outlined, and a partial history is never represented as a complete daily total. Unavailable or flagged current values suppress the current halo. Tiny, fixed background stars and the nebula are decorative, not measurements.

Use the artwork icon (opens the five-artwork menu) or key **5**. The focus icon enters fullscreen with every label and control hidden; Escape, double-click, or double-tap restores the view. Press **P** for the alternate palette. With the local bridge running, [open Constellations from R1Hz](http://127.0.0.1:8779/?artwork=5&source=r1hz); for the network-free fictional data, open the static preview with `?demo=1&artwork=5`. No protocol changes are required. The aggregate is not double-counted when actual load records are present.

## License and credits

The source is distributed with the [CDDL license](LICENSE). See [historical attribution and notices](docs/THIRD_PARTY_NOTICES.md), and [Godot Engine and bundled library notices](docs/GODOT-NOTICES.txt) for the browser runtime. The two original project repositories remain separate and unchanged.
