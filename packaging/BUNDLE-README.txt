RC Flight Simulator 1.0 - standalone runtime
=============================================

1. Extract the whole ZIP to a folder you can write to (for example Documents or
   Desktop, not Program Files). Godot keeps a small cache next to the project.
2. Windows: double-click "RC Flight Simulator.cmd".
   Linux:   run ./rc-flight-sim.sh
   No Python or Godot installation is needed; both are inside this folder.
3. Options (add after the launcher in a terminal):
     --aircraft rascal          fly the Rascal 110 instead of the AeroScout S 2
     --weather breeze|crosswind|gusty|high
     --case takeoff|cruise|landing|loop|barrel_roll
     --fps 30                   lower frame cap for slow laptops
4. In flight: Esc or H opens the hangar (aircraft, start, weather, sound,
   graphics, flight summary, quit). F1 controls, F2 field and weather,
   P pause, R reset, C camera, V pilot station. See docs/CONTROLS.md.

USB radios and gamepads are read through SDL (pygame-ce). Plug the radio in
before starting, then choose it under F1.

Designing new aircraft (Flight Studio) needs the full source release, because
the scientific builder (AeroSandbox, NeuralFoil) is not part of this bundle.
Copy a built aircraft folder into godot/jsbsim_root/aircraft/ to fly it here.

Performance figures are preliminary engineering estimates, not measurements.
This simulator is a trainer, not evidence of airworthiness.
