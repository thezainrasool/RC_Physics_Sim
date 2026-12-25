# Flying field · v0.6

Press **F2** or click the lower half of the top-center display. Opening this panel pauses the simulator. **Apply & restart** starts the selected flight again with the new weather. To keep the current flight, press Esc and then P. (Outside this panel, Esc opens the hangar since v0.8.) A new launch defaults to Calm reference. The active settings persist across resets, camera changes, aircraft changes and demonstrations within the session.

![Field settings](Weather.png)

## Cameras

- **C** alternates between a stationary pilot and chase view. **V** selects the next ground position. Three west-side pilot stations are available alongside the runway plus a close inspection position. The active view appears at the upper left.
- **+** and **−** set magnification from 0.6× to 2.0×. **0** restores 1.0×. Mouse scrolling remains the throttle control in mouse flight mode.
- Ground view automatically changes field of view with distance. Try the midfield position during a landing to judge the flare. Chase mode keeps the horizon level through rolls and limits the speed of camera turns near vertical flight.
- Visual tracking uses a short buffer with a target delay of 35 ms. Positions interpolate linearly and rotations use spherical interpolation. The newest JSBSim state drives controls and telemetry. Pause, reset and collision hold use the exact state without interpolation.

## Conditions

| Preset | Wind from | Steady wind | Added gust | Turbulence scale | Field temperature | Elevation |
|---|---|---:|---:|---:|---:|---:|
| Calm reference | — | 0 | 0 | 0 | 15 °C | 0 m |
| Light headwind | 000° | 2 m/s | 0.5 m/s | 0.1 m/s | 19 °C | 100 m |
| Crosswind | 090° | 3 m/s | 0 | 0 | 18 °C | 0 m |
| Gusty afternoon | 320° | 4 m/s | 2 m/s | 0.8 m/s | 27 °C | 250 m |
| Hot & high | 020° | 1 m/s | 0 | 0.1 m/s | 34 °C | 1,800 m |

Directions are clockwise from north and describe where wind comes **from**. The compass arrow and windsock point **downwind**. Runway 36 faces north. A 090° wind blows from the pilot's right to left when looking north. The setup panel shows steady components relative to runway 36. The HUD shows the current horizontal wind and air density at the aircraft. Gusts and turbulence can change this reading. The windsock uses the same wind as the aircraft because this model assumes a spatially uniform wind field.

Wind components enter JSBSim at 120 Hz. Gusts are repeatable pulses and turbulence is a deterministic sum of waves on three axes. The slider sets an amplitude scale. These are practice scenarios with no live weather data. Temperature sets a constant offset from the standard atmosphere at field elevation. JSBSim calculates density. Initial velocities are ground-relative, so initial airspeeds can differ. Flight height always uses the field surface as zero.

**Ground effect** is off in Calm reference to preserve v0.5 trajectories. It starts enabled in the other presets. The model reduces the induced part of drag within one span of the ground using the previous step's lift, dynamic pressure and an assumed efficiency of 0.8. It uses CG height as the reference and limits the correction to 40% of total drag. The effect tapers to zero by one span. It does not model a change in lift or pitch with proximity to the ground. This approximation has no physical AeroScout calibration.

The five demonstration pilots keep their original control laws. In gusty or crosswind conditions they may drift off the runway, hit obstacles or miss their targets. Use Space for manual takeover. For comparison, restart the same case under Calm reference.

## Field limits

The paved strip is 240 m by 9 m. Runway markings, grass and pilot box share one surface to avoid disappearing layers. The tree line uses instanced meshes. Scenery beyond the flight area provides distance cues. The physics surface stays flat across the field with uniform rolling resistance.

The host checks approximate wing and fuselage points against the boxes for hangars, shelter, rails, windsock pole and individual trees. The 455 m operating radius is centered 75 m north of the aircraft start. An obstacle strike, boundary exit, ground penetration or touchdown above 3.5 m/s sink freezes flight. Press **R** to reset. The threshold is a simulator rule. Collision boxes are coarse, tree crowns are conservative and small runway markers are visual. Damage, structural failure, terrain following and aircraft-specific crash limits are outside this release.

## Launch and test

With the runtime installed, select a weather preset at launch.

```sh
python run_sim.py --case takeoff --weather gusty
python run_sim.py --case cruise --weather crosswind
python run_sim.py --case landing --weather breeze
python run_sim.py --weather high
python run_sim.py --weather calm
```

The following checks use the standard test environment in README.md. The final two commands require a graphics display. The flight reference tests use calm weather.

```sh
python -m pytest -q builder tests
godot --headless --path godot --script res://check_conditions.gd
python tests/weather_link.py
python run_sim.py --headless --verify-demos
python tests/render_field.py field-check
python tests/check_field.py field-check
```

The recorded [v0.6 results](../validation/runtime-v0.6.txt) cover simulation, live weather transmission, camera checks and the historical field visibility regression. Hardware-dependent GPU behavior remains unverified on macOS and Windows.

## Preview

The 42.25-second video starts with the five calm AeroScout demonstrations. At 33.25 seconds the field panel shows the Gusty afternoon settings. At 36.25 seconds a second takeoff shows the drift in that preset. The video uses recorded JSBSim states rendered in the Godot scene. Run `python tests/check_field.py /path/to/AeroScout-v0.6.mp4` to repeat the visibility and flash checks.
