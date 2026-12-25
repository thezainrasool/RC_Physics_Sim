# v0.4 live flight checks

## What the tests cover

The release runs JSBSim 1.3.3 with a fixed 1/120 s step. The launcher starts the physics host, waits for its ready message, starts Godot and stops the host when Godot exits. The Python host uses the UDP fallback in §7.5 of the project brief. The native extension checkout lacked its Godot C++ build dependency and the inspected example selected a fixed Cessna model. No custom native extension is required.

Use the following commands in the extracted folder after installing the runtime. Headless runs exercise the actual Godot scene and network connection. Omit --headless for a visible run. The FPS argument caps rendering and does not change the JSBSim timestep.

```sh
python run_sim.py --headless --smoke --fps 30
python run_sim.py --headless --smoke --fps 120
python run_sim.py --headless --smoke --aircraft rascal
python run_sim.py --headless --verify-demos
```

The short check injects key events through the flight input handler. It checks axes, mesh placement relative to the CG, opposite aileron deflections, elevator and rudder response, propeller motion, pause and resume, a stationary reset, takeoff, transfer from cruise to manual flight and switching to the other installed aircraft. The two AeroScout frame caps both yielded 720 takeoff steps, 12.5716 m AGL and 64.7677 m forward travel (v0.7.1 aerodynamics). These headless caps test timing independence. They do not measure graphics throughput on a user's computer.

The longer check advances all five reference demonstrations through the live link and checks elapsed time, end state and continuity. It verifies landing contact and checks that the aircraft in Godot actually turns upside down in both aerobatic cases.

| AeroScout case | Steps | Simulated seconds | Final AGL in m | Final true airspeed in m/s |
|---|---:|---:|---:|---:|
| Takeoff | 720 | 6 | 12.57 | 21.64 |
| Cruise | 2,160 | 18 | 29.93 | 14.13 |
| Landing and rollout | 4,920 | 41 | 0.14 | 0.00 |
| Loop | 720 | 6 | 35.05 | 21.94 |
| Barrel roll | 1,200 | 10 | 34.96 | 18.43 |

The last airborne landing sample precedes touchdown at about 4.92 seconds. The end height is the CG above the runway when resting on the wheels. The cruise pilot holds all four commands constant from 8 seconds onward. The scripted cases are independent initial conditions using a shared feedback pilot in builder/flight.py. The simulator reads no recorded trajectories to fly them.

## Numerical and link tests

```sh
python -m pip install "./builder[test]"
python -m pytest -q builder tests
```

The runtime tests compare all 9,720 time-aligned reference rows with their JSBSim equivalents for speed, height, angle of attack, RPM and the four pilot commands. Offline CSVs log the state immediately before each integration step. The final live state includes the last step. For example, the takeoff CSV ends at 5.99167 s and 12.5314 m. The live test ends at 6 s and 12.5716 m. The network test sends reordered packets, interrupts the stream, checks the freeze, resumes it, then resets the aircraft. Use an unmodified copy of the included AeroScout data when running regression checks.

## Data flow and units

1. The host loads the selected generated XML and its engine files. The Godot client loads the matching GLB and hinges.json at runtime. For wheel-equipped aircraft the manual start uses wheel clearance relative to the CG. The takeoff preset allows a few millimetres of initial compression. A model without wheels gets an airborne manual start at 15 m and 14 m/s.
2. Godot sends normalized roll, pitch and yaw inputs in the range −1 to 1, throttle from 0 to 1, selected model, case, pause state, sequence and reset counter to 127.0.0.1 port 5006. The host rejects old sequence numbers and ignores commands from outside the matching local port. Changing the counter recreates the flight model. Taking control changes the pilot without a reset.
3. The host schedules fixed steps against a monotonic clock. After a long stall it limits catch-up. If inputs stop for over 450 ms, simulation freezes. At 60 Hz the host sends time, position, attitude, surface angles, speed, RPM, accumulated propeller phase and status to loopback port 5005. Godot rejects earlier resets and mismatched aircraft.
4. The initial point is an equatorial origin. The host converts WGS84 geodetic latitude and wrapped longitude differences to local north and east. Godot's XYZ position is east, AGL and negative north, in metres. Rotation applies heading about up with reversed sign, pitch about right and roll about forward. The neutral nose points north along negative Z. Airframe geometry starts at the nose datum and is offset so the pose rotates around the computed CG.
5. The ground camera tracks from a fixed position. The chase camera keeps the horizon level. Surfaces use JSBSim angles in radians and the exported hinge axes. Above 1,800 RPM the visual propeller switches to a translucent disc. Its phase still follows the integrated engine RPM while the blades are hidden.

The numerical checks establish software consistency. The Rascal model remains a comparison case with unresolved trim and roll discrepancies described in VALIDATION.md. External hardware, flight safety and real aircraft performance are outside the evidence collected here.
