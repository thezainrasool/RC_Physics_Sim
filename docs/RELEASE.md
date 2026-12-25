# Release notes and packaging

See [CHANGELOG.md](../CHANGELOG.md) for what changed in every version.

## v1.4.0 (2026-12-23)

- **Packages** include the builder. CasADi's optimisation solvers are left out because the builder never loads them.
- **Backend for the in-app builder:** `design_cli.py` runs as its own process and reuses `designer.py`'s validation and staged publishing. The flight host still imports only JSBSim and numpy. It rescans aircraft when asked for one it does not know.
- **Theme:** colours are set in `godot/scripts/setup.gd`; logo sources are in `packaging/brand`; `packaging/icon/make_icon.py` regenerates the icon and launcher artwork (needs cairosvg).
- **Website:** `docs/index.html`, served by GitHub Pages from the `/docs` folder.
- **Still open:** the Windows program has not been tested by its builder on a Windows PC, the repository has no licence file, and the two Rascal acceptance items below remain.

## v1.1 (2026-12-22)

- **Windows app:** unzip and double-click `RC Flight Simulator.exe`. It is a small native launcher (`packaging/launcher`, cross-built with MinGW) with the app icon and version info. It starts the bundled Python and Godot without a console window, allows only one copy, and if startup fails shows the end of `app\logs\last-run.log`. Everything else sits in `app\`. A console script is kept for troubleshooting.
- **Launcher screen:** shown on every normal start over a slow orbit of the parked aircraft. Choose the aircraft (with a card of builder estimates), the start (runway or one of five demos), weather, camera, pilot station, input device (with F1 setup), fullscreen, graphics, stall horn, volume and effects. Choices are saved. Enter or FLY starts the flight, in fullscreen by default. F11 toggles fullscreen at any time. The hangar can return to the launcher. Automated runs never show it.
- **Cameras:** B onboard (FPV) and O free orbit (right-drag, wheel) join C chase and V pilot stations.
- **Sound effects** (all synthesised, no asset licences): brushless whine added to the motor, wheel rumble, touchdown thump scaled by sink rate, stall horn, crash, and UI clicks. Wind noise uses airspeed on board and field wind at the pilot station. Aircraft sounds fall off with distance from the pilot. There is a separate effects volume and a stall-horn switch.
- **Visual effects:** T toggles an airshow smoke ribbon. Touchdowns raise a dust puff, and crashes leave dust and dark smoke.
- **Icon:** `packaging/icon/make_icon.py` (vector, cairo) produces the PNG and the multi-size ICO.
- **Trailer recording:** `python run_sim.py --record trailer.avi` renders `godot/showcase.gd` with Godot's movie writer while the host runs in lockstep (one step per command), so the video plays at true speed with sound even on a slow machine.
- **Not tested on Windows yet.** Wine could not start in the build sandbox. The exe imports only KERNEL32, USER32 and msvcrt.

## v1.0 (2026-12-22)

### What changed since v0.7

| Version | Change |
|---|---|
| v0.7.1 | **Physics.** Attached-flow CL and Cm now come from the coupled VLM. NeuralFoil's low-Re kink near zero alpha had doubled pitch stiffness: the Rascal's static margin went from 29.8% to 13.3% MAC. Rascal neutral-trim error went from −41.3% to −20.0%. Independent strip-theory check of aileron power added in `builder/roll_check.py`. |
| v0.8a | **Hangar and pause menu** (Esc or H): choose aircraft, start case and weather; Restart; Fly selection; Quit. Sound and graphics settings persist in `settings.cfg`. Procedural motor sound follows the host's RPM and throttle, and wind noise follows airspeed; both mute independently. A low-cost graphics option turns off MSAA and renders 3D at 75% scale. New HUD cues for low airspeed and lost flight link. |
| v0.8b | **Flight statistics** in simulation time, per aircraft and reset: duration, airborne time, distance, peak speed and height, landings and runway landings, and the last touchdown's sink rate and surface. Ends are classified as hard landing, obstacle, left the field or ground impact. Shown in the hangar. **No recording or replay**: the owner decided replay is out of scope. |
| v0.9 | **Standard flight checks** (`builder/flight_checks.py`): 10 s hands-off trim, full-up stall, adverse yaw and roll power against strip theory, for both reference aircraft. All pass and are part of `acceptance.py`. Host profile: about 35 µs per 120 Hz step including state packing (under 0.5% of one core), and about 32 MB RSS. A Rascal aero build takes about 10 s. |
| v1.0 | **Standalone bundles** for Windows and Linux with Python 3.12, the runtime wheels and Godot 4.8 inside. The scientific builder ships separately (source install). |

### Open items carried forward

- **Rascal acceptance gates.** Trim is at −20.01%, against a 20% limit. The rest comes from estimated incidences in `planes/rascal.yaml`. The roll error is +175% against a hand-tuned reference whose aileron power (0.13/rad) is less than half of strip theory. Replacing that gate with the independent roll check needs the owner's decision; until then `acceptance.py` still exits 1 on these two items.
- **Hardware not tested**: RC transmitter, Xbox pad, and native runs on Windows and macOS. The Windows bundle was cross-built on Linux and has not been launched on Windows yet. Do that before calling v1.0 released.
- **Licence**: the repository has no licence file. Choose one before public distribution. Third-party licences are listed in `packaging/THIRD-PARTY.txt`.
- **No macOS bundle yet.** The same script can add one: python-build-standalone has aarch64-apple-darwin builds, but signing and notarisation are needed.
- **Field rendering checks** (`tests/render_field.py`) need a display and were not rerun for v0.8 to v1.0. The v0.8 hangar draws only when it is opened.

## Building bundles

```sh
python packaging/build_bundle.py --target windows   # works from Linux too
python packaging/build_bundle.py --target linux
```

The script downloads into `packaging/.cache` and writes to `dist/`:

- **Python:** python-build-standalone CPython 3.12.8 (20241206).
- **Runtime wheels:** from `requirements-runtime.txt`, fetched for the target platform with pip's `--platform`.
- **Godot:** the official Godot 4.8 binary.

It trims tests, pip, Tk and debug symbols, then copies only the runtime files listed in `PROJECT`. `tests/test_bundle.py` checks that list and that the runtime imports nothing from the scientific builder.

| Bundle | Unpacked | ZIP |
|---|---:|---:|
| Windows x64 | 264 MB | 109 MB |
| Linux x64 | 320 MB | 126 MB |

Both are under the 1 GB limit from the original brief. Most of the size is the Godot binary (about 130 MB unpacked). Exporting with Godot release templates instead of shipping the engine binary would save roughly 60 MB. That needs the 1.35 GB template download and an export preset, and is left as an optimisation.

The Linux bundle was tested by extracting it into an empty folder, then running smoke for both aircraft and all five live demos with only `/usr/bin:/bin` on the PATH. All passed, and no host process was left running.
