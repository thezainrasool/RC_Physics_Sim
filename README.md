# AeroBench

Design an RC plane from its dimensions, get its aerodynamics, and fly it before you build it.

![AeroBench flight view](docs/site/loop.jpg)

**Download:** get the Windows or Linux zip from [Releases](https://github.com/thezainrasool/RC_Physics_Sim/releases). Extract it to a normal folder, then double-click `AeroBench.exe` (Windows) or run `./aerobench.sh` (Linux). Nothing else needs installing.

- **Build:** enter wing, tail, body, power and weight. AeroSandbox, NeuralFoil and a vortex-lattice solver produce the flight model and a matching 3D aircraft.
- **Fly:** JSBSim runs the physics at 120 Hz and Godot 4 draws it. Use a keyboard, mouse, gamepad or USB transmitter.
- **Review:** each flight ends with a report on stall margin, L/D, load factor, battery use and the landing.

Results are preliminary estimates for training and design comparison. They are not evidence that an aircraft is airworthy.

[Version history](CHANGELOG.md) · [Release notes and packaging](docs/RELEASE.md) · [Validation](docs/VALIDATION.md)

The rest of this page covers the source install, including the browser-based Flight Studio, which has extra engineering charts and custom airfoil import.

## Flight Studio

Extract the entire ZIP to a writable folder. On macOS, install Python 3.12 and put Godot 4 standard in Applications. Open **Designer.command** or run `bash Designer.command` in the extracted directory. Windows users can open **Designer.cmd** with Python 3.12 and Godot 4 available. First launch downloads the scientific packages into a local virtual environment. Keep the launcher window open while using the browser. Use Ctrl+C there to stop the local server after closing the simulator. Existing Launch scripts still fly directly.

![Model workspace](docs/Studio.png)

1. Choose **New** to start with the AeroScout geometry, or choose a reference or saved aircraft and **Duplicate**. Enter a short unique design name. References are protected. Save writes a local draft with imported coordinates under designs. Reopen using the aircraft menu. Use one editor tab at a time.
2. Edit **Wing**, **Tail**, **Body**, **Power** or **Mass & CG**. Taper is tip chord divided by root chord. Coordinates are metres aft, right and up. A custom section is a Selig .dat file ordered from the trailing edge around the nose and back. Set the propeller curve to generic when changing the reference 6×4 prop. Battery mass, dimensions where provided, and position affect inertia and balance. Battery discharge and voltage are outside this model.
3. Try a 1.13 m span and leave the battery target at 0.25 MAC. **Update 3D** rebuilds the mesh and balance. Drag to orbit, scroll to zoom and open Control surfaces to inspect hinges. The CG bar shows a chordwise projection. Enter realistic travel limits or turn off automatic balance to place the battery manually.
4. **Analyze** saves the draft, builds the flight model and opens Engineering. Inspect the speed, trim, stability and section charts. The Analysis tab sets speed and panel resolution. The reference 30 × 12 mesh has 3,240 panels on the AeroScout. A 10 × 4 grid makes a fast preliminary check. Hover a plotted sample for its value. Scroll down for NeuralFoil stations, the report and text download. After reopening a saved design, analyze again to refresh results.
5. **Build & Fly** rebuilds and starts the selected aircraft in a separate Godot window. Press F2 for weather or 1 for the scripted takeoff. Close the simulator before rebuilding. Scripted controls are tuned for the reference plane. Watch the launcher for startup errors.

![Engineering dashboard](docs/Engineering.png)

Successful builds install the matching XML, engine, GLB, hinges and performance data together. Generated files including plane.yaml and any imported sections are under aircraft/studio_NAME. Copy the designs directory to preserve drafts between releases. If analysis fails, the draft can contain the most recent edits while the last successful simulator build remains in place.

Static thrust uses propeller coefficients at zero advance ratio and rated shaft power. Estimated maximum speed uses the level lift balance and a thrust/drag crossing with neutral controls. Outside the analyzed speed range, the last coefficient curves are held constant and a warning appears. No motor RPM limit, battery sag or trim drag correction is applied. These values are preliminary. Neutral point uses CG plus the estimated static margin times MAC. The report cannot establish real-world airworthiness. The AeroScout section and masses are approximations, and the Rascal trim and roll discrepancies remain open.

For Linux or manual setup, activate a Python 3.12 virtual environment, run `python -m pip install -r requirements-runtime.txt ./builder`, then `python designer.py`. Use a WebGL 2 browser. Godot is required for flight. The designer runs on loopback and uses local files. Test results are in validation/runtime-v0.7.txt.


Keyboard, mouse, Xbox-style gamepads and configurable USB joystick input. The AeroScout S 2 and Rascal 110 share the same control system. The default calm preset retains the original reference flights.

## Try the new field

Press **F2** or click **Field** at the top of the screen. Choose a weather preset, adjust the sliders and select **Apply & restart**. Press **C** for chase view, **V** to cycle pilot positions and **+ / −** to zoom. Press **0** for normal magnification. Use **R** to recover after a collision.

Try **1** for takeoff or **3** for landing. Compare Calm reference with Light headwind, then try Crosswind. The scripted pilots can drift in wind. See the [field and weather guide](docs/FLYING-FIELD.md) for conditions, collision rules and tests.

![AeroScout at the new field](docs/Field.jpg)

## Fly with a mouse

1. Start the app. It opens on the AeroScout runway with keyboard input enabled.
2. Press **J** for mouse steering and **C** for chase view. Scroll up or hold **W** to build power. The wheel changes power by four percentage points per step. **X** cuts it.
3. For the simulated AeroScout, try roughly 80% power and wait for about 10–12 m/s. Hold the left button near the middle of the view and drag down about one fifth of the control circle. Ease off as the aircraft climbs. Release to center pitch and roll. Q and E steer yaw.
4. Press **P** to pause or **R** to restart. Click the top-center controls badge or press **F1** for the setup screen. Saving keeps the simulation paused until you resume.

![In-flight mouse control](docs/Mouse-flight.jpg)

## Choose controls

| Key | Use |
|---|---|
| K | Keyboard only |
| J | Mouse steering with keyboard backup |
| G | First connected Godot gamepad. Press A or P to resume. |
| F1 or top-center badge | Select a device, test inputs and edit the profile |
| F or Shift | Toggle high rates or hold temporarily for high rates |

**Xbox default** uses the right stick for roll and pitch. Move the left stick forward for power and left or right for yaw. Releasing the left stick returns power to idle. To use the right trigger instead, choose RT on the throttle row under F1. A pauses, B cuts power, X resets, Y cycles views and LB switches rates. If two devices appear for the same controller, choose the Gamepad entry for the Xbox layout.

On switching profiles, power returns to zero. After selecting, resetting or resuming a controller, put the throttle at idle to release the power lock. If a selected device disconnects the simulation pauses. Reconnect, explicitly select it again and resume, or press K then P for the keyboard. See the [control guide](docs/CONTROLS.md) for calibration, reset bindings and tests.

## Installation

Extract the entire archive. You need **Godot 4** (tested with 4.8 standard) and **Python 3.12**. The launchers install the runtime dependencies in a local .venv on the first run. That setup requires internet access. Subsequent flights run locally. The optional aircraft builder has additional dependencies.

- **macOS** — Put Godot.app in Applications. Open Launch.command in the extracted folder, or run `bash Launch.command` in Terminal there. The launcher checks common Python.org and Homebrew paths.
- **Windows** — Put the extracted Godot 4 executable beside Launch.cmd or on PATH. Run Launch.cmd. The script uses the Python launcher `py -3.12`.
- **Linux** — With godot or godot4 on PATH, run `bash Launch.command`.

For a nonstandard Godot location, add `--godot "/path/to/executable"` or set GODOT_BIN. On macOS the executable inside the app bundle is Godot.app/Contents/MacOS/Godot. You can also install the runtime manually in a Python 3.12 virtual environment.

```sh
python -m pip install -r requirements-runtime.txt
python run_sim.py
```

## Flight demonstrations and keyboard shortcuts

**Press C and then 1 to see an automated takeoff.** Watch the aircraft take off in chase view. Before the six-second demonstration ends, press Space to take control. Keyboard and mouse inherit the current throttle. Controllers must first return to idle. Try 2 for a higher cruise start. Press M for a fresh manual start on the runway. Use a short pull on the down arrow to lift the nose as speed builds. Each demo starts independently and freezes at the end.

| Key | Action |
|---|---|
| W / S | Increase / decrease throttle. It holds when released. |
| X | Cut throttle |
| A / D | Roll left / right |
| ↑ / ↓ | Push nose down / pull nose up |
| Q / E | Yaw left / right |
| Shift | Hold for high rates. Configure both rates per channel. |
| C | Alternate between a fixed tracking camera and chase camera |
| B | Onboard (FPV) camera |
| O | Free orbit camera: right-drag to orbit, wheel to zoom |
| T | Airshow smoke trail on/off |
| F11 | Fullscreen on/off |
| 1 / 2 / 3 | Takeoff / cruise / landing |
| 4 / 5 | Loop / barrel roll |
| Space | Take over a running demo without resetting the aircraft |
| P / R | Pause or resume / restart the current mode |
| M / Tab | Return to manual start / cycle aircraft and reset |
| Esc / H | Open the hangar: aircraft, start case, weather, sound, graphics, flight summary, back to the launcher, Quit |

The hangar pauses the flight and never changes throttle. Esc in the hangar returns to the paused flight; press P to resume. Sound and graphics settings are saved to Godot's user data folder in settings.cfg. A LOW AIRSPEED cue appears in flight below 1.2 × the estimated stall speed. The HUD shows true airspeed, CG height above ground, angle of attack, throttle, propeller RPM, horizontal distance from the start and simulation time. High angle of attack is flagged at the positive lift peak from the generated performance report. Press P to resume after switching windows. If the app is waiting for JSBSim, close duplicate instances and use the launcher to start both processes. Keep local UDP ports 5005 and 5006 available.

## Choose a model or case at launch

```sh
python run_sim.py --aircraft aeroscout_s2 --case loop
python run_sim.py --aircraft rascal
python run_sim.py --help
```

The launcher discovers generated folders containing a matching XML, GLB and hinges.json under godot/jsbsim_root/aircraft. Use the builder's **both** mode to add an aircraft, then restart the simulator. The included pilot settings and regression targets are tuned for the sample AeroScout. Other aircraft can respond differently. Test another aircraft under a unique name to preserve the reference files.

## Verification and scope

See [Live flight tests](docs/LIVE-FLIGHT.md) for the Godot checks and the UDP contract. The reference profile uses a **NACA 2412 approximation**, estimated component masses totalling 788 g and a CG at 25% of mean aerodynamic chord. These are simulation inputs. Flight conditions and aircraft parameters remain configurable.

This is a source release tested on Linux. macOS and Windows launchers have not been run on those operating systems. There is no bundled native executable. Physical Xbox and USB transmitter testing remains pending. The tests use synthetic input and an SDL virtual joystick. Obstacle collisions use approximate geometry. The runway and grass are physically flat. Motor audio and crash scoring remain future work. Flight performance has not been confirmed against a real AeroScout.

## Builder and reference results

**Validation status** — The AeroScout mesh convergence and scripted flight checks passed. The independent Rascal 110 reference comparison passed the stall target and missed the neutral trim and roll targets. See validation/Validation-v0.3.pdf and docs/VALIDATION.md before interpreting the numbers.

Open aircraft/aeroscout_s2/inspect.html in a WebGL 2 browser for a standalone interactive preview. No installation or server is needed for the preview. The builders run offline in Python 3.12 after dependency installation. Prebuilt AeroScout S 2 results are in aircraft/aeroscout_s2. Open Flight-checks.pdf for trajectories, preflight_report.txt for estimates and flights/results.json for acceptance metrics. Every CSV contains simulated states and pilot inputs at 120 Hz.

### Rebuild from the extracted project root

Windows PowerShell with Python 3.12 installed

```powershell
py -3.12 -m venv .venv
.venv\Scripts\python.exe -m pip install "./builder[test]"
.venv\Scripts\python.exe builder/build_aircraft.py planes/aeroscout_s2.yaml --fly all
.venv\Scripts\python.exe -m pytest builder -q
.venv\Scripts\python.exe builder/plots.py aircraft/aeroscout_s2
```

On a Mac or Linux machine

```sh
python3.12 -m venv .venv
source .venv/bin/activate
python -m pip install "./builder[test]"
python builder/build_aircraft.py planes/aeroscout_s2.yaml --fly all
python -m pytest builder -q
python builder/plots.py aircraft/aeroscout_s2
```

## Select the test inputs

Copy the aircraft YAML and change its name before experimenting. The name selects the output directory. Use a NACA four-digit section like naca2412 or a Selig .dat path relative to the aircraft file. Positions are metres aft, right and up from the nose. Mass is in kg. Remove balance to use the listed component locations directly. When enabled, balance moves a point mass along x within limits_m to reach fraction_mac, measured aft of the mean aerodynamic chord leading edge. The computed positions and tensor are in mass.json.

```sh
python builder/build_aircraft.py planes/aeroscout_s2.yaml --speed 14 --conditions planes/conditions.yaml --fly cruise loop barrel_roll
```

Omit --fly to build only. Select any subset of takeoff, landing, cruise, loop, barrel_roll. Use --fly all to refresh all logs before plotting. Earlier CSVs and plots persist until regenerated. The analysis speed sets the whole-aircraft reference polar. Each condition separately sets initial true airspeed (m/s), altitude AGL (m) and duration (s). Set the initial takeoff height near CG height above the wheel contact plane. Cruise freezes inputs at hold_after seconds. The barrel settings specify entry climb angle in radians, pitch rate bias and cosine modulation, yaw rate amplitude in rad/s, and normalized throttle. Scripted pilot gains suit the sample. Other planes may need retuning. The general builder accepts a different configuration without requiring any test case.

## Sample assumptions and limitations

[HobbyZone HBZ38000 manual, page 3](https://www.horizonhobby.com/on/demandware.static/-/Sites-horizon-master/default/Manuals/HBZ38000-Manual-EN.pdf#page=3) gives 1.095 m span, 0.867 m length, 612 g empty and 788 g with battery. [The S 2 manual, page 9](https://www.horizonhobby.com/on/demandware.static/-/Sites-horizon-master/default/Manuals/HBZ380001_MANUAL_EN.pdf#page=9) lists the 60–75 mm root CG range. NACA 2412 is a substitute. Wing and tail planforms are drawing estimates reduced to trapezoids. Incidence, controls, tail sections, thrust, propeller coefficients, individual masses, travel bounds and contact parameters need measurements. The calculated 64.64 mm CG applies to this geometry only. Do not transfer simulated settings to a real aircraft.

The mass model uses plates, tapered elliptical shell rings, point masses and optional aligned boxes. For the sample, an estimated battery box and an APC 6x4E propeller proxy are selected. Change the curve to generic before changing diameter or pitch. The VLM computes rotational damping and a first-order interaction correction for lift and pitch. JSBSim reads angle and speed tables for baseline longitudinal forces and moments. The report solves stall and best glide using interpolated coefficients at each speed and includes axial thrust offset in the cruise estimate. The model omits dynamic stall, propwash and electronic stabilization. Control response and lateral derivatives still use a single reference speed.

## What passed

The tests exercise mass and inertia, adjustable balance, invalid geometry, a second symmetric-airfoil build, aerodynamic signs, stall arithmetic and the generated JSBSim files from the Godot data folder. Flight checks use actual simulated trajectories in still air. Takeoff requires ground contact followed by a climb, landing requires touchdown and stopping, cruise checks altitude and speed, and the aerobatic checks require inversion, rotation and upright recovery. Loop phase integrates body pitch rate. Roll phase unwraps bank angle. The barrel end view projects the first 4.9 seconds perpendicular to the horizontal entry-to-exit displacement. Landing plot shows the first 8 seconds. Logs include recovery and rollout. Flight-path angles near zero ground speed are undefined physically.

## Builder modes

Run these commands from the extracted project with the Python environment above.

```sh
python builder/build_aircraft.py planes/aeroscout_s2.yaml --mode aero
python builder/build_aircraft.py planes/aeroscout_s2.yaml --mode mesh
python builder/build_aircraft.py planes/aeroscout_s2.yaml --mode both --fly all
godot --headless --script godot/check_model.gd -- aircraft/aeroscout_s2/aeroscout_s2.glb
```

The default is both. Aero writes the JSBSim model, motor and propeller XML, coefficients.json, mass.json and preflight_report.txt. Mesh writes a GLB, hinges.json and inspect.html with the GLB embedded. Each mode updates its own outputs. Run both after a geometry change to keep physics and graphics synchronized. The builder copies the XML, GLB, performance report and hinge definitions to godot/jsbsim_root/aircraft/<name>. Model inspection uses a WebGL 2 browser with no network calls. Drag to orbit, scroll to zoom or use the fixed views. Sliders follow the maximum angles in the YAML. Propeller speed is illustrative.

### Coordinate and animation contract

The exported GLB uses the aircraft structural axes and nose datum in metres. A generic Y-up viewer may display it sideways. In Godot, use plane_visual.gd on the imported model under a separate world pose parent. Call bind(model, definitions) with parsed hinges.json once, then update_from_properties(properties, dt) with JSBSim property names and values in radians or rpm. The script converts (aft, right, up) into (right, up, aft). For north-east-down world displacements, use (east, -down, -north). At level north the structural nose points down Godot's negative Z. Position the nose datum relative to the simulated CG using the negative transformed mass.json CG offset when supplying a CG-based world pose.

The sample contains all nine specified meshes. Their pivot locations are in the GLB. Node extras and hinges.json carry axis vectors, hinge endpoints and JSBSim property names. A non-straight horizontal tail hinge adds elevator_R for the right half. It follows the same elevator property as elevator. This keeps each half on its own physical rotation line. Godot checks the exported scene and transforms headlessly. The output is in docs/godot-check.txt. The Python tests include custom airfoil coordinates and alternate tail geometry.

### Geometry assumptions

The visual and aerodynamic builders share the coordinate loader, reference stations and body cross-section dimensions. The visual loft adds a small hinge gap and finite trailing edge. Canopy, struts, nacelle, wheel and saddle details are visual approximations. Set propulsion.layout to pusher or tractor and set propulsion.position to the propeller centre. Optional landing_gear.wheel_radius_m controls wheel size. Primary and accent colours use six hexadecimal digits. The sample moves the estimated pusher plane from 490 mm to 535 mm aft of the nose to clear the wing and uses 10.77145416 degrees of horizontal-tail leading-edge sweep for a straight elevator hinge. The model is a simulation asset, not manufacturing geometry. No collision-free guarantee is made for arbitrary user inputs.
