"""Check the reference camera on rendered JPEG frames or an encoded preview."""
import argparse
from pathlib import Path
import subprocess

import numpy as np


def load_frames(source):
    if source.is_dir():
        from PIL import Image
        for frame in range(180, 240):
            with Image.open(source / f"{frame:04d}.jpg") as image:
                yield np.asarray(image.convert("RGB"))
    else:
        # Decode in presentation order and sample the identical 2.5 s of cruise.
        raw = subprocess.check_output([
            "ffmpeg", "-loglevel", "error", "-i", str(source),
            "-vf", "trim=start_frame=180:end_frame=240,scale=1280:720",
            "-pix_fmt", "rgb24", "-f", "rawvideo", "-",
        ])
        yield from np.frombuffer(raw, dtype=np.uint8).reshape(60, 720, 1280, 3)


def inspect_frames(source):
    lost_pavement, lost_grass = [], []
    widths, contrasts = [], []
    for frame, image in enumerate(load_frames(source), 180):
        if image.shape != (720, 1280, 3):
            raise ValueError("Expected a 1280 by 720 reference render")
        # The region under the tail is clear of aircraft, trees and HUD.
        # Cool gray asphalt is about 105 pixels wide in this band.
        band = image[490:560].astype(np.float32)
        pavement = band[:, 480:800]
        width = (pavement[:, :, 2] > pavement[:, :, 1] + 2).sum(axis=1).mean()
        # If the plain meadow replaces the mown field, contrast disappears.
        green = band[:, 20:540, 1].mean(axis=0)
        contrast = np.percentile(green, 90) - np.percentile(green, 10)
        if width < 70:
            lost_pavement.append(frame)
        if contrast < 5:
            lost_grass.append(frame)
        widths.append(width)
        contrasts.append(contrast)
    print(f"Checked {len(widths)} cruise frames. Minimum asphalt width {min(widths):.1f} px,"
          f" minimum mowing contrast {min(contrasts):.1f} / 255.")
    print(f"Runway missing in {len(lost_pavement)} frames {lost_pavement}")
    print(f"Grass pattern missing in {len(lost_grass)} frames {lost_grass}")
    return not (lost_pavement or lost_grass)


def check_flashes(source):
    """Detect a one-frame reversal across a large part of the world view."""
    command = [
        "ffmpeg", "-loglevel", "error", "-i", str(source),
        "-vf", "scale=320:180", "-pix_fmt", "rgb24", "-f", "rawvideo", "-",
    ]
    pixels = np.frombuffer(subprocess.check_output(command), dtype=np.uint8)
    frames = pixels.reshape(-1, 180, 320, 3)
    if len(frames) not in (798, 1014):
        raise ValueError("Expected the reference reel or the extended weather preview")
    # Exclude HUD rows, the clip joins and the intentional camera cut.
    cuts = (36, 71, 180, 240, 384, 624, 798, 870)
    scores = {}
    for i in range(1, len(frames) - 1):
        if i in cuts or i + 1 in cuts:
            continue
        a, b, c = frames[i - 1:i + 2, 23:146].astype(np.int16)
        jump = np.minimum(np.abs(b - a), np.abs(c - b))
        score = np.maximum(jump - np.abs(c - a), 0).mean()
        scores[i] = float(score)
    spikes = [i for i, score in scores.items() if score > 5]
    print(f"Scanned {len(frames)} frames. Peak single-frame reversal "
          f"{max(scores.values()):.2f} / 255. Flashes above threshold {spikes}")
    return not spikes


if __name__ == "__main__":
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument("source", type=Path)
    args = cli.parse_args()
    passed = inspect_frames(args.source)
    if args.source.is_file():
        passed = check_flashes(args.source) and passed
    raise SystemExit(0 if passed else 1)
