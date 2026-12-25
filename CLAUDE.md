# AeroBench (RC Flight Simulator) | Development handoff

**Baseline** · [v0.7 source snapshot](https://github.com/thezainrasool/RC_Physics_Sim/commit/b1c035f6406d03bfe8bad54db55e276e4ffdc498) on main. The repository began with this import. Earlier milestones below describe development history, not Git tags. No v0.8 code is in this baseline.

**Goal** · Let someone design an RC aircraft, inspect the engineering estimates, generate matching geometry and flight dynamics, and fly it interactively. Keep all sample choices editable. The user primarily flies with keyboard and mouse, sometimes an Xbox controller. They use a Mac with Apple Silicon. Windows remains the original distribution target.

**Status** · v1.0 code complete (see the stage table and docs/RELEASE.md). Open before release: native Windows test of the bundle, physical controller and radio tests, a licence, and the owner's decision on the Rascal roll gate. Reproduce the smoke test before any change. Leave reference physics unchanged during interface work. This document records plans, not authorization to release or publish anything.

## Read selectively

- [README](README.md) covers launchers, Studio, controls, units and generation. [Original brief](docs/PROJECT_BRIEF.md) records M0–M5 and initial constraints. Its proposed layout differs from the shipped code. The version numbers below do not map one-to-one to M0–M5.
- For flight changes, read [live link](docs/LIVE-FLIGHT.md), [controls](docs/CONTROLS.md), [weather and cameras](docs/FLYING-FIELD.md) and [field regression](docs/FIELD-CHECK.md).
- For physics changes, read [method and reproduction](docs/VALIDATION.md), [acceptance log](validation/acceptance.txt) and [Rascal comparison](validation/rascal.json).
- For design work, see [Studio](docs/Studio.png), [Engineering](docs/Engineering.png) and [v0.7 test record](validation/runtime-v0.7.txt). Avoid loading embedded GLB HTML, long CSVs or generated XML into context unless diagnosing that output.

## Reproduce before changing code

Run from the repository root. Use Python 3.12 and Godot 4 standard (tested on Linux with Godot 4.8). The builder pins AeroSandbox 4.2.10, NeuralFoil 0.3.3 and JSBSim 1.3.3. First setup needs package downloads.

```sh
python3.12 -m venv .venv
source .venv/bin/activate
python -m pip install -r requirements-runtime.txt "./builder[test]"
export OPENBLAS_NUM_THREADS=1
python -m pytest -q builder tests
python run_sim.py --headless --smoke
python run_sim.py --headless --verify-demos
```

PowerShell equivalents for setup are `py -3.12 -m venv .venv`, `.\.venv\Scripts\Activate.ps1` and `$env:OPENBLAS_NUM_THREADS="1"`. Set `GODOT_BIN` to the executable if discovery fails. Direct Godot test commands below assume `godot` is on PATH. Run live checks sequentially because they share UDP ports.

- `python designer.py` opens a local WebGL 2 browser editor. Keep the server running. Use **New** or **Duplicate**, edit the span, **Update 3D**, **Analyze**, then **Build & Fly**. Close Godot before rebuilding. Designer.command and Designer.cmd automate setup for users.
- `python run_sim.py --aircraft aeroscout_s2` goes directly to manual flight. Launch.command and Launch.cmd are runtime-only shortcuts. Use J for mouse, F1 for controls, F2 for conditions, C/V for camera/station, P for pause, R for reset, Tab to cycle aircraft. Keys 1–5 select takeoff, cruise, landing, loop and barrel roll. Space takes manual control during a demo.
- To test an independent build, copy [the sample](planes/aeroscout_s2.yaml) to a temporary YAML, **change its internal name** to a unique identifier, then run `python builder/build_aircraft.py path/to/copy.yaml --fly all`. Keep relative .dat paths valid. The name controls both output directories. Review the diff before committing. Never regenerate a reference just to make a failing test pass.

## What was built and why

| Stage | Work and decisions |
|---|---|
| Initial prototype | Offline aerodynamic tables and JSBSim flights first. AeroScout S 2 was selected as a test case. The user chose NACA 2412 as an approximation and a quarter-chord CG. Five independent maneuvers use control laws and integrated dynamics. |
| v0.2 | Added the procedural model builder, GLB, named hinges and self-contained WebGL inspection. The same aircraft definition drives the mesh and flight model. No CAD pipeline. |
| v0.3 | Studied VLM convergence, added section and whole-aircraft comparisons, control derivatives, prop and inertia estimates. A small solver residual alone hid grid sensitivity. Uniform spacing and finite wake regularization improved the reference result. Rascal validation remains partial. |
| v0.4 | Connected live JSBSim to Godot. The inspected extension checkout lacked a build dependency and its example selected a fixed Cessna. Used the brief's Python/UDP fallback to support generated planes. Added fixed-step demos, live takeover, cameras, HUD and aircraft switching. |
| v0.4.1 | Reproduced missing runway and grass at frame 206 in Godot before encoding. Replaced overlapping surfaces with a single shader-drawn ground plane and adjusted near clipping. Preserve the regression test. |
| v0.5 | Added mouse stick, keyboard, gamepad and raw USB input, modes, rates, trim, profiles, calibration and disconnect pause. Keyboard startup and explicit recovery avoid accidental power on reconnect. |
| v0.6 | Added field landmarks, windsock, five weather presets, adjustable atmospheric inputs, optional ground effect, four viewing positions, zoom, camera smoothing and impact handling. Calm reference preserves earlier trajectories. |
| v0.7 | Added browser-based Flight Studio, saved copies, custom sections, mass/balance editor, generated 3D preview, engineering charts, reports and Build & Fly. A 1.13 m span variant produced a 6.73 m/s estimated stall versus 6.84 m/s at 1.095 m. A separate 1.12 m variant flew through the browser launch path. |
| v0.7.1 | Physics fix. NeuralFoil sections at Ncrit 9 carry a low-Re laminar-bubble kink near zero local alpha (2D slope up to ~1.8 × 2π on thin tails). AeroBuildup carried it into whole-aircraft CL and Cm and doubled the Rascal's near-zero static margin (29.8% vs 16.7% MAC coupled VLM). Lifting-surface CL and Cm now come from the coupled VLM below 4° and hand back to the sectional model by 10°. The fuselage increment stays AeroBuildup's, and the drag polar is shifted by the induced-drag change. Rascal trim error went from −41.3% to −20.0%, and all five AeroScout demos still pass with re-recorded live end states. Added tests/test_linear_core.py and builder/roll_check.py. |
| v0.8 | Hangar and pause menu on Esc/H (godot/scripts/hangar.gd), persisted sound and graphics settings (settings.gd), procedural motor and wind audio (audio.gd), and HUD cues for low airspeed and link loss. Flight statistics in simulation time with end-event classes (udp_bridge/stats.py). Replay was **dropped by owner decision**. |
| v0.9 | builder/flight_checks.py: hands-off trim, full-up stall, adverse yaw and roll power for both references, all passing and audited by acceptance.py. Host costs about 35 µs per step. |
| v1.0 | packaging/build_bundle.py builds standalone Windows and Linux bundles (Python 3.12 + runtime wheels + Godot 4.8; 109 and 126 MB zipped). The Linux bundle passed smoke and all five demos in a clean environment. The Windows bundle is cross-built and still untested on Windows. See docs/RELEASE.md. |
| v1.1 | Windows `RC Flight Simulator.exe` launcher (packaging/launcher, MinGW) and icon; the bundle is now exe + README + app/. Launcher start screen (godot/scripts/launcher.gd), onboard/orbit cameras, synthesised sound effects, smoke/dust effects (effects.gd), F11, and `run_sim.py --record` (movie writer + lockstep host). Checks: godot/check_launcher.gd. |
| v1.3 | In-app aircraft builder (godot/scripts/designer.gd + design_cli.py, reusing designer.py), battery endurance (udp_bridge/battery.py), flight report (flight_log.gd, debrief.gd), round-gauge HUD (hud.gd). Bundles ship the builder with CasADi solver plugins pruned. |
| v1.4 | Renamed AeroBench. Dark theme with lime accent; palette notes in setup.gd, artwork from packaging/brand via make_icon.py. Website in docs/index.html. |

**Original acceptance gates** · M0 chose the UDP fallback. Transmitter visibility and the M1 hands-on Rascal circuit remain unverified. M2 generation works. M3 integration works with two outstanding validation misses. M4 is partially implemented. M5 export remains open. Treat the original brief as intent and keep these gaps visible even though the version sequence advanced.

## Ownership and contracts

1. **Authoring.** [designer.py](designer.py) serves [studio/index.html](studio/index.html) on loopback with a session token. Keep writes local. Drafts in `designs/studio_*.json` include imported sections. Saving or previewing does not publish a new flight model. Builds stage outputs before replacement. A failed build can leave a newer draft alongside an older working model. Preserve rollback and reference protection. Studio outputs and personal drafts are ignored by Git.
2. **Definition.** [schema.py](builder/schema.py) validates YAML. [geometry.py](builder/geometry.py) supplies shared stations and NACA or Selig .dat coordinates. [mass_props.py](builder/mass_props.py) computes CG and inertia. Structural coordinates in metres are aft, right, up from the nose datum. The sample uses estimated masses totaling 0.788 kg. Automatic balance moves the battery within limits to 25% of mean aerodynamic chord, measured from the MAC leading edge. Prop inertia mass does not add component weight.
3. **Aerodynamics.** [aero.py](builder/aero.py) combines AeroBuildup with coupled versus isolated wing corrections from [vlm.py](builder/vlm.py). The AeroScout reference uses 30 × 12 × 9 = 3,240 panels. Count varies by geometry. NeuralFoil section plots cover root and tip on three surfaces at 8, selected speed and 30 m/s. Use those three rows, not the whole-aircraft speed index. The latter uses a separate grid plus analysis speed. End values are held outside its range. Post-stall blending and damping are approximations.
4. **Generation.** [build_aircraft.py](builder/build_aircraft.py) orchestrates mesh_builder, viewer, jsbsim_writer and report. Engineering outputs live in `aircraft/<name>/`. Runtime copies live in `godot/jsbsim_root/aircraft/<name>/`. After geometry changes build both modes together. Keep XML, Engines, GLB, hinges.json and performance.json synchronized. Preserve node names, hinge axes, JSBSim property names, units and executable bits on Mac launchers.
5. **Dynamics.** [run_sim.py](run_sim.py) starts [sim_server.py](udp_bridge/sim_server.py), waits for READY, launches Godot and manages shutdown. [flight.py](builder/flight.py) supplies shared scripted pilots. The host advances JSBSim at 120 Hz and sends state at 60 Hz. Commands go to 127.0.0.1:5006 and state to :5005. Preserve model, sequence and reset epoch checks. Host freezes after 450 ms without commands. Client pauses on link loss after 600 ms. A reset recreates dynamics. Manual takeover must preserve state.
6. **Rendering.** [flight.gd](godot/scripts/flight.gd) routes input, receives samples, interpolates poses and aims cameras. [plane_visual.gd](godot/plane_visual.gd) animates the visual model. Godot XYZ = east, height AGL, negative north. Rotate around CG, not the mesh origin. Distinguish normalized pilot commands from actual surface radians. Attitude is in radians, alpha in degrees, true speed in m/s and prop speed in RPM. The ~35 ms render buffer must never drive physics.
7. **Environment.** [field.json](godot/field.json) shares presets and obstacles. [conditions.py](udp_bridge/conditions.py) drives JSBSim. Wind bearings indicate origin, the windsock points downwind. Gusts are deterministic, field terrain is flat, impacts use simplified envelopes. Ground effect is an induced-drag approximation capped at 40% of total drag and off in Calm. Keep one visual ground surface aligned with contact height.

## Evidence and open physics work

v0.7.1 on Linux with Godot 4.8: **51 pytest passes**, smoke for both references and all five live demos pass. Historical Linux results for v0.7 were **47 pytest passes** on clean extraction, one third-party deprecation warning, 18 section/speed chart combinations and a headless launch from Studio. These establish software behavior. Physical Xbox, RC transmitter, native Windows and macOS testing, and measured AeroScout validation remain open. No installed dependencies or test success should be assumed in a fresh session.

The separate command `python builder/acceptance.py` audits stored artifacts. **Expected baseline exit is 1** from two Rascal misses. Recompute evidence when physics changes. The 20% threshold compares against a hand-tuned JSBSim model, not measured ground truth.

| Rascal metric | Reference | Generated | Error |
|---|---:|---:|---:|
| Stall, m/s | 8.79 | 9.14 | +3.98% |
| Neutral trim, m/s | 33.53 | 26.82 | −20.01% (v0.7: −41.32%) |
| Peak roll, °/s | 56.99 | 157.02 | +175.54% |

**v0.7.1 notes.** Trim is now at the 20% line. The rest is dominated by estimated rigging (wing incidence, decalage) in planes/rascal.yaml, which no solver change can settle without measured data. Do not tune the linear-core bounds to cross the line: trim sits where the blend weight is 1, so it is insensitive to them anyway. For roll, `python builder/roll_check.py planes/rascal.yaml aircraft/rascal` gives an independent strip-theory aileron power of 0.39/rad ideal and 0.31/rad with a 0.8 plain-flap factor. The generated secant is 0.37/rad, giving 139–174°/s steady roll at 16 m/s. The ArduPilot reference uses 0.13/rad (about 75°/s steady). The roll miss therefore reflects the hand-tuned reference, not a generated-model defect. Replacing or supplementing this gate with the independent check needs the owner's approval.

Reference inertia alone yielded ~149.74°/s. Also substituting the aileron moment slope gave ~50.73°/s. Substituting the pitch law then gave ~32.92 m/s trim. These are diagnostic substitutions only. Investigate control effectiveness, pitch moment and neutral point before tuning mass. Keep reference-only coefficients out of the general solver. [Validation procedure](docs/VALIDATION.md) covers convergence, sensitivity, optional XFOIL, network-dependent benchmarking and evidence regeneration.

## Remaining roadmap and proposed acceptance gates

> **Implemented 2026-12-22** as described in the stage table. These sections are the original plan. Items still open: hardware and native-platform tests, measured AeroScout data, the Rascal gate decision, the licence, a macOS bundle and smaller Godot export templates. Recording and replay were deliberately not built.

### v0.8a — interface, field audio and settings

- Start in [flight.gd](godot/scripts/flight.gd), [hud.gd](godot/scripts/hud.gd), [setup.gd](godot/scripts/setup.gd) and the launcher. Reuse aircraft discovery and existing pause/reset paths. Build a hangar with preview, aircraft and case selection, weather, resume and restart. Preserve Studio's selected model and bypass interactive menus for automated launches.
- Improve HUD legibility, units, pause/link-loss indicators and low-speed cues. Reuse the existing F1/F2 panels. Keep controls accessible to keyboard, mouse and Xbox users. Prevent menu clicks or focus changes from changing throttle.
- Derive motor and prop sound from actual RPM and load where available. Add wind ambience, independent volume/mute, saved quality presets and a low-cost graphics option. Support headless runs without audio hardware.
- **Checkpoint** — launch both references and a Studio copy, switch aircraft, pause/resume, persist settings, reconnect a controller and exit without leaving the host running. Repeat smoke and field checks. Save a working checkpoint before adding recording.

### v0.8b — flight review and impact handling

- The original brief §§2 and 10 excludes replay. A later v0.8 proposal included it. Confirm that scope with the owner before implementing recording/replay. Keep the rest of v0.8 independent of that decision.
- Add flight statistics and telemetry graphs. Use simulation time for peak speed, altitude, duration, distance and touchdown sink rate. Segment by aircraft and reset epoch. Improve collision reporting and reset behavior around the existing hard-landing threshold of 3.5 m/s. Distinguish a runway landing, obstacle impact and leaving the field.
- If approved, record bounded, versioned local snapshots of the accepted stream including pose, controls, surfaces, phase, weather and events. Playback should be read-only with pause, seek, speed and camera selection. Keep the live host paused. Test truncated files, model mismatch, reset boundaries and returning to manual flight without stale input.
- **Checkpoint** — verify statistics against known traces, recover after each impact type and rerun all five demos. Do not let recording or drawing charts change the integration cadence.

### v0.9 — validation and optimization

- Resolve both Rascal misses without regressing AeroScout. Repeat convergence and sensitivity studies, independent stall calculation, ten-second hands-off trim, full-up stall, adverse yaw and hinge checks. Document remaining uncertainties and obtain measured flight data if available.
- Evaluate roll response, post-stall behavior, ground effect, gear, motor and prop assumptions. Studio speed estimates assume rated shaft power and omit battery sag, RPM limits and trim drag. Never report extrapolated top speed as measured performance.
- Test physical controllers and radio disconnect behavior. Profile frame time, memory, builder latency and long flights on target hardware. Check low and high frame caps, shallow camera angles, weather extremes and repeated model swaps. Keep the Linux regression suite separate from hardware evidence.

### v1.0 — standalone distribution

- Prioritize a clean Windows installation. Package Godot, the Python host, JSBSim, runtime dependencies and aircraft. Decide whether the larger scientific builder ships separately after measuring size. Original target is a few hundred MB with a hard limit below 1 GB. Keep one field and textures at most 2K.
- A native Apple Silicon build is a proposed additional target. Verify process startup/shutdown, writable user paths, permissions, signing and first launch on each claimed platform. Test offline on a machine without Python or Godot installed. Document licenses, build commands, installation, controls, example designs and limitations.

## Targeted regression checklist

| Change | Run from root |
|---|---|
| Runtime timing | `python run_sim.py --headless --smoke --fps 30` and repeat at 120. Also run `python run_sim.py --headless --smoke --aircraft rascal`. |
| Controls | `godot --headless --path godot --script res://check_controls.gd`, `python run_sim.py --headless --mouse-test`, Linux SDL virtual device via `python tests/virtual_radio.py`. |
| Weather | `godot --headless --path godot --script res://check_conditions.gd` then `python tests/weather_link.py`. |
| Field rendering | With display and render dependencies, run `python tests/render_field.py field-check` then `python tests/check_field.py field-check`. Inspect frame 206. Use the full reel for flash checks. |
| Hangar, launcher, cameras, audio, effects | `godot --headless --audio-driver Dummy --path godot --script res://check_hangar.gd` and `res://check_launcher.gd` |
| Flight checks | `python builder/flight_checks.py` then `python builder/acceptance.py` |
| Bundles | `python -m pytest -q tests/test_bundle.py`, then `python packaging/build_bundle.py --target linux`, extract it to an empty folder and run `./aerobench.sh --headless --smoke` and `--verify-demos` |
| Studio | `python -m pytest -q tests/test_designer.py`, then manually test import, invalid balance, duplicate, save/reopen, preview, all section plots, failed rebuild and launch. Browser checks are separate from pytest. |

For calm reference, live takeoff ends after 720 steps at ~12.57 m AGL (v0.7.1). The five demos span 9,720 steps. CSV rows are pre-step, so the last live sample is one step later. On landing, CG rests ~0.14 m above ground. See [recorded end states](docs/LIVE-FLIGHT.md) before changing tolerances.

At each checkpoint, record the exact commands, platform, observed results, skipped checks and remaining failures. Update this handoff and the relevant focused guide when behavior changes. Keep experimental data separate from tracked golden files.
