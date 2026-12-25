AeroBench 1.4 - standalone
====================================

START
  1. Extract the whole ZIP to a normal folder you can write to
     (Documents or Desktop - not Program Files, not inside the ZIP).
  2. Windows: double-click "AeroBench.exe".
     Linux:   run ./aerobench.sh
  Nothing else to install: Python, the physics engine and Godot are in app\.

THE LAUNCHER
  Pick the aircraft, how to start (on the runway or a demo), the weather,
  the camera, your controls, fullscreen, graphics and sound. Press FLY
  (or Enter). Choices are remembered for next time.

DESIGN YOUR OWN AIRCRAFT
  Press "Design new" in the launcher. Start from a reference aircraft, change
  the wing, tail, body, power, weight and paint, then press "Build and fly".
  A build takes roughly 10 to 30 seconds. Your designs stay in the aircraft
  list. To move them to a newer version, copy app\designs and the studio_
  folders in app\aircraft and app\godot\jsbsim_root\aircraft.

BATTERY
  Endurance is set in hours in the launcher. At 20% you are told to land; at
  0% the motor cuts and you glide. "Unlimited" turns this off.

FLIGHT REPORT
  Opens by itself after a crash, a finished demo or a landing to a stop.
  Also in the hangar (Esc).

IN FLIGHT
  W/S power   X cut   A/D roll   Up/Down pitch   Q/E yaw   Shift high rates
  C chase   B onboard (FPV)   O free orbit (right-drag, wheel)   V pilot station
  T airshow smoke   +/- zoom   P pause   R reset   1-5 demos   Space take over a demo
  Esc or H hangar (switch aircraft/weather, sound, flight summary, launcher, quit)
  F1 controls setup   F2 field and weather   F11 fullscreen
  Mouse stick: J.  Gamepad: G.  USB radio: choose it in the launcher or F1.

SOUND
  Motor (follows RPM and load), wind, wheel rumble, touchdown, stall horn,
  crash. Volumes are in the launcher and the hangar. Sounds from the aircraft
  get quieter with distance when you fly from the pilot station.

TROUBLESHOOTING
  If it does not start, a message shows the end of app\logs\last-run.log.
  app\Start with console (troubleshooting).cmd runs with a visible console.
  Only one copy can run at a time (it uses local UDP ports 5005/5006).
  Windows SmartScreen may warn about an unsigned app: More info > Run anyway.

Performance figures are preliminary estimates, not measurements. This is a
trainer, not evidence of airworthiness.
