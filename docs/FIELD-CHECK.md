# v0.4.1 field rendering

The 33.25-second reference preview shows a loss of grass stripes and asphalt at 8.583 s. The same camera and JSBSim state reproduce the fault directly in Godot, before video compression.

| Original field at frame 206 | Corrected field at frame 206 |
|---|---|
| ![Missing runway](Original-field.jpg) | ![Visible runway and mown grass](Corrected-field.jpg) |

## Cause and change

The original scene used a large base slab under separate grass strips, with a runway and paint just above those. Their depths could become indistinguishable at shallow viewing angles and long distances. As the camera moved the wrong surface sometimes covered much of the frame.

A single subdivided ground plane now sits at the same zero height as the JSBSim contact plane. A world-space shader draws the grass, asphalt, pilot box, threshold bars and runway lines on that surface. The markings take account of their projected width to reduce shimmer. The camera near plane moved from 3.5 cm to 12 cm to improve depth precision. No changes were made to aircraft dynamics or pilot commands.

## Reproduce

Use the extracted project root with the builder test environment installed, a graphics display and Godot 4 available. The first command renders 60 frames of the original cruise. The second checks both runway visibility and the grass pattern in the area below the aircraft.

```sh
python tests/render_field.py field-check
python tests/check_field.py field-check
```

To check every clip with FFmpeg available, run the following in a fresh output folder. The video samples every fifth 120 Hz physics state. One second of playback corresponds to one second of simulated time. The demo cases begin independently and the preview includes a camera cut during takeoff.

```sh
python tests/render_field.py full-check --full
ffmpeg -framerate 24 -i full-check/%04d.jpg -frames:v 798 -c:v libx264 -pix_fmt yuv420p -crf 17 -movflags +faststart preview.mp4
python tests/check_field.py preview.mp4
```

The video check looks for a large one-frame color change that immediately reverses. It excludes HUD rows and known cuts. It measures the mean excess change across the image, with a threshold of 5 on a 0–255 scale. This catches broad flashes and can miss smaller local artifacts. This fixture assumes the included 1280 × 720 camera, AeroScout and case settings.

See [the measured results](../validation/runtime-v0.4.1.txt) for the original and corrected previews and the live tests. The test platform was Linux with Godot 4.8, OpenGL compatibility mode and Mesa software rendering. Other graphics drivers may differ.
