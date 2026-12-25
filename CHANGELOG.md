# Version history

Each version below is one commit in this repository.

## v1.4.0 (2026-12-23)
- The app is now called **AeroBench**, with its own logo and icon. Settings and stick calibration saved under the old name carry over once.
- Dark theme on every menu. Lime marks the main action, slider levels, live readings and chart lines.
- The flight report no longer plots a false angle-of-attack spike after the aircraft stops.
- Project website in `docs/`.

## v1.3 (2026-12-23)
- **Aircraft builder inside the app:** edit wing, tail, body, power, weight and paint, see estimates and a 3D model as you type, then Build and fly.
- **Battery endurance** set in hours. The pack is sized from cruise power, warns at 20%, and cuts the motor when empty.
- **Flight report** after each flight: charts, aerodynamics, battery use, landing grade and notes.
- New flight HUD with round gauges, a compass and a toolbar.
- The packages now include the aerodynamic builder and its libraries.

## v1.1.1 (2026-12-22)
- Fixed "No module named 'udp_bridge'" on PCs with other Python settings.

## v1.1 (2026-12-22)
- Windows program with an icon, a launcher screen, onboard and orbit cameras, sound effects, and smoke.

## v1.0 (2026-12-22)
- First standalone packages for Windows and Linux. No Python or Godot install needed.

## v0.9 (2026-12-22)
- Standard flight checks: hands-off trim, full-up stall, adverse yaw and roll power.

## v0.8 (2026-12-22)
- Hangar and pause menu, saved settings, motor and wind sound, and flight statistics.

## v0.7.1 (2026-12-22)
- Physics fix: attached-flow lift and pitching moment now come from the vortex-lattice solver. The Rascal's static margin went from 29.8% to 13.3% MAC.

Versions up to v0.7 are described in [CLAUDE.md](CLAUDE.md).
