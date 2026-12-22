# Control setup · v0.5

Click the top-center badge or press F1. On some Mac keyboards use Fn + F1. Opening setup pauses the simulation. Choose the input device at the top left. Save & use writes the settings for that device to Godot's user data folder in controls-v1.cfg. Esc or Cancel discards unsaved edits. P resumes. The next session always starts with the keyboard so an attached controller cannot unexpectedly start the aircraft. Use G or the input list to select a saved controller again.

## Keyboard and mouse

![Mouse settings](Mouse-controls.png)

Hold a flight key or drag in the lower test area to see the response. Dragging up pushes the nose down. Dragging down raises the nose. The on-screen stick starts where you press and has full deflection at 110 logical pixels. Releasing it centers steering, subject to trim. The mouse wheel and W/S set persistent power. A/D, the arrow keys and Q/E still work in mouse mode when the stick is released.

Choose low rates to make small movements easier. F toggles low and high rates during flight, and Shift temporarily uses high rates. A trim of +5 adds 5% of maximum command even at neutral. Digital keys use adjustable rates and trim. The sliders for dead zone and expo govern analog input. A larger dead zone ignores more motion near neutral. More expo softens the response around neutral while keeping the selected maximum. Use Preview to compare the two rates without affecting the aircraft.

## Xbox and other controllers

![Simulated Xbox mapping](Xbox-layout.png)

G selects the first Godot gamepad. Use the list to choose a specific one. A Godot gamepad may also be listed as a raw USB joystick. The two entries use separate profiles. Avoid choosing a raw mapping for Xbox unless your OS needs it. Mode 2 is the starting layout.

| Control | Mode 2 | Mode 1 |
|---|---|---|
| Roll | Right X | Right X |
| Pitch | Right Y | Left Y |
| Yaw | Left X | Left X |
| Throttle | Left Y | Right Y |

The spring-centered Xbox throttle uses only the forward half of travel. For a trigger, select RT in the throttle Input menu. At center uses the positive half after direction reversal, so a trigger resting at zero is idle. Full-span RC throttles normally use At endpoint. After calibration verify that the channel reads zero at idle, and increases to 100% at full power. The throttle lock clears at 4% or below.

Controller A pauses or resumes, B cuts power and Y switches cameras. X and LB are the default restart and rate buttons. Change them in the two lower menus. A, B and Y stay reserved for gamepads. Restart and rate switches act once per press or axis crossing. A held switch does not continuously restart the simulation. Avoid activating the restart switch while calibrating.

## USB transmitter

1. Connect the transmitter in USB joystick mode. Open F1 and select its USB entry. The host reads up to 16 axes and 32 buttons from each of up to eight raw devices with at least four axes. Grant joystick access in the OS if needed.
2. Select a mode **before** tuning. Changing presets restores that mode's defaults. Assign each input directly or click Learn and move exactly one control in the requested direction. When mapping an occupied axis the previous channel swaps to the free axis. Recheck all four.
3. Center roll, pitch and yaw and set power to idle. Click Calibrate travel. Slowly move each control from one end to the other. Return to center and idle, then click Finish travel. Incomplete travel is rejected. Hover over an axis field to review the measured limits.
4. Confirm that right roll and yaw are positive, pushing the nose down is positive pitch, pulling up is negative pitch and idle is zero throttle. Use Reverse if needed. A centered joystick may need At center. Save & use after checking the live bars.
5. Optionally assign a reset button or a spare axis marked + or −. An axis switch activates past 65% travel in that direction. Use a distinct physical input for rates. Duplicate channels and conflicting switch assignments are rejected.

Profiles are keyed by backend and device identity. Two identical models with the same reported identity can share settings. A lost device pauses flight and clears the control commands. Reconnection alone cannot restart flight. Check neutral controls, select the device again, then press P. This detects OS-level disconnection. A receiver that stays connected and holds its last values during radio loss may appear valid to the computer.

## Reproduce the checks

Use the runtime environment from README.md. The first command checks controller response, saved profiles, learned axes, calibration, switches and disconnect behavior. The mouse flight test drives the input handler in manual mode through the live JSBSim link. The virtual joystick test uses the Linux pygame-ce wheel's SDL2 library. It sends raw axes, flies the aircraft and detaches the simulated device while airborne. No physical radio is needed for these tests.

```sh
godot --headless --path godot --script res://check_controls.gd
python run_sim.py --headless --mouse-test
python tests/virtual_radio.py
python run_sim.py --headless --smoke
python run_sim.py --headless --verify-demos
```

The [test log](../validation/runtime-v0.5.txt) records the platform and measured results. The short preview uses recorded JSBSim states from a mouse input test, rendered at 24 fps. The setup screen motions are simulated. Physical Xbox, USB transmitter and macOS operation still require a hardware test. Test your controller in the preview bars before trying a manual takeoff.
