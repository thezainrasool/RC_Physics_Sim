# RC Flight Simulator: Project Brief and Execution Instructions

> **For the executing AI (ChatGPT / Codex):** This document is the full handoff from the planning phase. Ideas and decisions were made elsewhere; your job is to **build** what is described here. Follow the decisions in Section 2 exactly unless you hit a hard technical blocker. If you do, explain the blocker and propose the smallest change before deviating. Work milestone by milestone (Section 9), and don't move on until the current milestone's acceptance test passes.

---

## 1. What we are building and why

A **desktop flight simulator for RC planes we design ourselves**. The user types the aircraft's numbers (geometry, airfoils, masses, motor) into one file. The tool then automatically:

1. computes the plane's aerodynamics with low-fidelity methods (NeuralFoil/XFOIL plus a vortex-lattice method);
2. builds a JSBSim flight-dynamics model from them;
3. **generates the 3D model of the plane from the same numbers** (no CAD);
4. lets the user **fly it in real time with a real RC transmitter** (USB joystick) in a game-like 3D app built in **Godot 4**.

**Motivation:** At a 2022 Design-Build-Fly competition, the team's plane crashed partly because a hired pilot had never flown that aircraft. This tool lets designers learn to fly their own design before its first real flight, and shows them stall speed, trim speed and static margin in advance.

**Positioning:** This is a trainer and design-check tool, not a certification tool. Low-Reynolds-number aero is approximate. The goal is a believable feel and correct trends.

---

## 2. Fixed decisions (do not change)

| Topic | Decision |
|---|---|
| Game engine | **Godot 4** (latest stable). Unreal Engine 5 is a possible later upgrade, so keep everything engine-agnostic. |
| Flight dynamics | **JSBSim**, running inside Godot through the open-source GDExtension **`Q-coder/godotjsbsim`**. |
| Fallback if the GDExtension build fails | JSBSim runs in Python (`pip install jsbsim`) and streams the aircraft state to Godot over **UDP**. Godot only renders and sends control inputs back. |
| Aero | **Python + AeroSandbox**: NeuralFoil (XFOIL optional) for 2D polars, plus VLM or AeroBuildup for the whole aircraft. |
| 3D model | **Generated procedurally in Python from the plane file.** No CAD, no SolidWorks, no manual Blender modelling. Output is a **glTF (.glb)**. |
| Mass properties | CG and inertias **computed from a list of component masses and positions** in the plane file. |
| Controls | A real RC transmitter over USB (shows up as a joystick); a gamepad or keyboard as backup. |
| Platform | Windows laptop with an RTX 4060 laptop GPU and an Intel 13650HX. |
| Final app size | Exported Godot build of **a few hundred MB at most; 1 GB is the hard limit.** |
| Replays and cinematic renders | **Not needed.** This is a live, interactive, game-like app. |

---

## 3. System architecture

```
                   plane.yaml  (single source of truth)
                        │
          ┌─────────────┴──────────────┐
          ▼                            ▼
   [Python] Aero builder         [Python] 3D model builder
   NeuralFoil + VLM sweeps       lofted wings/tails/fuselage
          │                            │
          ▼                            ▼
   aircraft/<name>/<name>.xml    aircraft/<name>/<name>.glb
   (JSBSim model)                (named, hinged parts)
          │      └──► preflight_report.txt (stall, trim, static margin)
          ▼                            │
   ┌──────────────── Godot 4 app ──────┴───────────┐
   │  JSBSim (GDExtension) ◄── RC transmitter input │
   │        │  state @120 Hz                        │
   │        ▼                                       │
   │  3D scene + HUD (RC field, ground camera)      │
   └────────────────────────────────────────────────┘
```

**Key rule:** Python runs **offline** as the aircraft builder. The Godot app only consumes the files in `aircraft/<name>/`. (In the UDP fallback, a Python process also runs at runtime.)

---

## 4. Repository layout

```
rc-flight-sim/
├── builder/                      # Python aircraft builder
│   ├── pyproject.toml            # deps: aerosandbox, neuralfoil, numpy, pyyaml, trimesh, jsbsim
│   ├── build_aircraft.py         # CLI: python build_aircraft.py planes/myplane.yaml
│   ├── schema.py                 # load and validate plane.yaml (units, required fields)
│   ├── mass_props.py             # CG and inertia tensor from components
│   ├── aero.py                   # AeroSandbox model + coefficient sweeps
│   ├── jsbsim_writer.py          # writes the JSBSim XML (aero tables, mass, engine, gear)
│   ├── mesh_builder.py           # procedural 3D mesh → .glb
│   ├── report.py                 # pre-flight report
│   └── tests/                    # pytest: schema, mass props, Rascal comparison
├── planes/                       # input files (rascal.yaml, dbf2022.yaml, ...)
├── aircraft/                     # generated output, one folder per plane
├── godot/                        # Godot 4 project
│   ├── project.godot
│   ├── addons/godotjsbsim/       # built GDExtension
│   ├── jsbsim_root/              # JSBSim data: aircraft/, engine/, systems/
│   ├── scenes/  (Main.tscn, Field.tscn, HUD.tscn, Menu.tscn)
│   └── scripts/ (flight.gd, controls.gd, plane_visual.gd, cameras.gd, hud.gd, audio.gd)
├── udp_bridge/                   # fallback only: sim_server.py
└── docs/PROJECT_BRIEF.md         # this file
```

---

## 5. Input file: `plane.yaml`

All units are **SI** (m, kg, deg, W). The builder converts to JSBSim units where needed. Example:

```yaml
name: dbf2022
wing:
  airfoil: naca2412          # name (NACA 4-digit) or path to a .dat file
  span: 1.60
  root_chord: 0.28
  tip_chord: 0.20
  sweep_le_deg: 0
  dihedral_deg: 3
  twist_tip_deg: -1
  incidence_deg: 2
  position_le: [0.25, 0, 0.02]    # x aft from nose, y right, z up (m)
  aileron: {span_start: 0.55, span_end: 0.95, chord_frac: 0.25, max_deflection_deg: 20}
htail:
  airfoil: naca0009
  span: 0.55
  root_chord: 0.16
  tip_chord: 0.12
  position_le: [0.95, 0, 0.03]
  elevator: {chord_frac: 0.35, max_deflection_deg: 20}
vtail:
  airfoil: naca0009
  height: 0.20
  root_chord: 0.18
  tip_chord: 0.11
  position_le: [0.93, 0, 0.04]
  rudder: {chord_frac: 0.40, max_deflection_deg: 25}
fuselage:
  length: 1.10
  max_width: 0.10
  max_height: 0.12
  nose_position: [0, 0, 0]
propulsion:
  motor_power_w: 600
  prop_diameter_m: 0.30
  prop_pitch_m: 0.15
  position: [0.0, 0, 0]
components:                       # used for CG and inertias
  - {name: motor,    mass: 0.15, position: [0.03, 0, 0]}
  - {name: battery,  mass: 0.35, position: [0.18, 0, -0.01]}
  - {name: airframe, mass: 0.90, distributed: true}   # spread over wing/fuselage/tail by area
  - {name: servos,   mass: 0.08, position: [0.40, 0, 0]}
landing_gear:
  type: tricycle                  # or taildragger / hand_launch
  points: {nose: [0.05, 0, -0.10], left: [0.30, -0.15, -0.12], right: [0.30, 0.15, -0.12]}
colors: {primary: "#E0E0E0", accent: "#D85A30"}
```

Validate inputs in `schema.py` and give clear error messages (for example: "tip_chord must be > 0").

---

## 6. Python builder, module by module

**6.1 `mass_props.py`**
- Point masses plus distributed airframe mass (split between wing, tails and fuselage in proportion to wetted area, each treated as a thin plate or slender body).
- Output: total mass, CG location, and the inertia tensor (Ixx, Iyy, Izz, Ixz) about the CG.

**6.2 `aero.py`**
- Build an `asb.Airplane` from the YAML (wings with control surfaces, fuselage).
- Polars from NeuralFoil over the plane's Reynolds-number range (compute Re from the chords and a speed range of roughly 8–30 m/s).
- **Post-stall:** NeuralFoil/XFOIL are unreliable past stall. Blend smoothly into a flat-plate model (CL ≈ 2 sin α cos α, CD ≈ 2 sin²α) for |α| from about 15–20° up to 90°.
- Sweeps:
  - α from −20° to +25° (fine steps), plus post-stall points out to ±90°;
  - β from −20° to +20°;
  - aileron, elevator and rudder deflections across their full range.
- Extract:
  - CL(α), CD(α), Cm(α), CY(β), Cl(β), Cn(β);
  - control derivatives: Cl_δa, Cm_δe, Cn_δr, CY_δr;
  - damping derivatives: Clp, Cmq, Cnr (from VLM with rotation rates).

**6.3 `jsbsim_writer.py`** (copy the structure of JSBSim's bundled `aircraft/rascal/rascal.xml`)
- `<metrics>`: wing area, span, mean chord, aerodynamic reference point, eyepoint.
- `<mass_balance>`: empty mass, CG location and inertias (use JSBSim `unit` attributes, e.g. `unit="KG"`, `unit="M"`).
- `<ground_reactions>`: gear points plus extra contact points on the wingtips, nose and tail, so crashes and tip strikes behave.
- `<propulsion>`: `<electric_engine>` (power in watts) plus a `<propeller>` file (diameter, pitch, simple CT/CP tables).
- `<flight_control>`: map the normalized commands `fcs/aileron-cmd-norm`, `fcs/elevator-cmd-norm`, `fcs/rudder-cmd-norm` and `fcs/throttle-cmd-norm` to surface positions in radians, using the max deflections from the YAML.
- `<aerodynamics>`: six axes (DRAG, SIDE, LIFT, ROLL, PITCH, YAW) as functions with tables indexed on `aero/alpha-rad` and `aero/beta-rad`, plus control-position and rate terms.
- Write the output to `aircraft/<name>/` **and** copy it into `godot/jsbsim_root/aircraft/<name>/`.

**6.4 `mesh_builder.py`** (the 3D model, generated from the YAML)
- **Wings and tails:** loft the real airfoil coordinates between root and tip, applying chord, sweep, dihedral, twist and incidence.
- **Control surfaces:** split off the aft `chord_frac` of the section across the surface's span as a **separate mesh**. Put the node origin on the hinge line, so rotating the node deflects the surface correctly.
- **Fuselage:** elliptical cross-sections along its length (tapered nose and tail cone).
- **Propeller:** two simple twisted blades plus a spinner, as one node.
- Export a `.glb` with trimesh, using this **exact node naming contract**: `fuselage`, `wing`, `aileron_L`, `aileron_R`, `htail`, `elevator`, `vtail`, `rudder`, `propeller`. Apply simple materials from `colors`.
- Use the same body axes and origin as the JSBSim structural frame, with the conversion to Godot axes documented in one place (Section 7.3).

**6.5 `report.py`:** print and save stall speed, trim speed and angle of attack at cruise, static margin (% MAC), L/D max and the speed at which it occurs. Add warnings, e.g. "static margin < 5%: likely unstable".

---

## 7. Godot app

**7.1 Flight loop (`flight.gd`)**
- Load the JSBSim aircraft through the GDExtension.
- Step JSBSim at a **fixed 120 Hz** in `_physics_process` (set the physics tick to 120), independent of the render frame rate.
- Each tick:
  1. write the control inputs;
  2. step;
  3. read the state: `position/lat-geod-deg`, `position/long-gc-deg`, `position/h-sl-ft`, `attitude/phi-rad`, `attitude/theta-rad`, `attitude/psi-rad`, `velocities/vc-kts`, `aero/alpha-deg`, the surface positions (`fcs/left-aileron-pos-rad`, `fcs/elevator-pos-rad`, `fcs/rudder-pos-rad`) and `propulsion/engine[0]/propeller-rpm`.

**7.2 Controls (`controls.gd`)**
- Read the joystick axes through Godot's `Input`. Provide a **calibration screen**: move the sticks, then save the axis mapping, inversion, endpoints and expo.
- Reset key/switch: put the plane back at the runway start or a hand-launch position.

**7.3 Coordinate conversion (do this in one place)**
- Convert latitude/longitude/altitude to local metres relative to the field origin (a flat-earth approximation is fine for a small field).
- Godot is Y-up with −Z forward. Map JSBSim's north/east/down and Euler angles into that frame, and write a unit test: level flight heading north should match the expected Godot orientation.

**7.4 Scene and feel**
- **RC field:** grass ground, a runway strip, some trees, a pilot box and a sky with sun.
- **Cameras:**
  - pilot on the ground (default; the real RC view, which tracks the plane from a fixed point and zooms with distance);
  - chase camera;
  - cockpit view (optional).
- **Animated parts:** the control surfaces deflect with the sim's surface positions, and the prop spins with RPM (switch to a blurred disc at high RPM).
- **Audio:** motor sound whose pitch follows RPM, plus wind noise that scales with airspeed.
- **Environment:** wind speed and direction, plus a turbulence level, in the settings.
- **HUD:** airspeed, altitude AGL, angle of attack, throttle %, a stall warning (from α versus stall α), and a mini-map or distance indicator.
- **Menu:** aircraft selector that lists the folders in `jsbsim_root/aircraft/`, plus settings and calibration.
- **Crash detection:** excessive g or an impact speed limit triggers a crash and reset.

**7.5 UDP fallback contract (only if the GDExtension fails)**
- Python `sim_server.py` steps JSBSim at 120 Hz and sends JSON at 60 Hz on port 5005, e.g. `{"t":..., "lat":..., "lon":..., "alt_m":..., "phi":..., "theta":..., "psi":..., "vc_kts":..., "alpha_deg":..., "ail":..., "ele":..., "rud":..., "rpm":...}`.
- Godot sends the inputs back on port 5006, e.g. `{"ail":..., "ele":..., "rud":..., "thr":..., "reset":0}`.

---

## 8. Validation

1. **Rascal test:** write `planes/rascal.yaml` from the published Rascal 110 geometry, build it, and compare it with JSBSim's hand-tuned Rascal for trim speed, stall speed and roll rate at full aileron. They should be within roughly 15–20%.
2. **Hand calculations:** stall speed V_s = sqrt(2W / (ρ S CL_max)) should match the report.
3. **Sanity flights:**
   - hands-off trimmed flight should be stable for at least 10 s;
   - full-up elevator at low speed should produce a stall;
   - a turn with aileron only should show adverse yaw.
4. **Mesh check:** open the .glb in Godot and confirm that every named node exists and every surface rotates about its hinge.

---

## 9. Milestones and acceptance tests

| # | Milestone | Done when |
|---|---|---|
| M0 | Setup | Godot 4 installed; godotjsbsim built and its demo runs (or the UDP fallback is chosen); the transmitter is visible in Godot. |
| M1 | Fly the stock Rascal | Take off, fly a circuit and land with the transmitter; HUD and ground camera work. |
| M2 | Python builder | `build_aircraft.py planes/rascal.yaml` writes the XML, the .glb and the report without errors; tests pass. |
| M3 | Integration | The generated plane loads in Godot with moving surfaces and spinning prop, and the Section 8 validation passes. |
| M4 | Game polish | Audio, wind, menus, calibration, crash/reset and aircraft selector all work. |
| M5 | Export | Windows build runs on a clean machine, size well under 1 GB, plus a README with build steps. |

---

## 10. Working rules for the executor

- Build in small, testable steps. After each milestone, report what works, what doesn't, and the exact commands to run.
- Keep the **plane.yaml format, the node names, the JSBSim property names and the folder layout stable**; they are the contracts between the parts.
- Prefer simple, readable code over clever code. Comment the physics assumptions.
- Don't add CAD import, replay or cinematic features, or networking beyond the UDP fallback.
- Keep the app size small: textures 2K at most, one field map, no huge terrain.
- If a library API differs from what's written here (AeroSandbox and godotjsbsim evolve), check the current docs and adapt. Keep the intent.

## 11. Known risks

- **JSBSim XML learning curve:** copy the Rascal's structure.
- **Building the GDExtension on Windows** (SCons + MSVC) can be fiddly: use the UDP fallback if it's blocked for more than half a day.
- **Post-stall and low-Re accuracy:** blend to a flat-plate model and label the results as approximate.
- **Estimated inertias:** tune the distributed-mass split if roll or pitch response feels unrealistic.
- **Ground handling and transmitter calibration:** these need iteration.
