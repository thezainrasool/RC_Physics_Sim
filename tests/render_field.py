"""Sample generated JSBSim states and render via Godot at 24 frames/s."""
import argparse
import json
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
from udp_bridge.sim_server import Simulation

CLIPS = [('manual', 1.5), ('takeoff', 6), ('cruise', 2.5), ('loop', 6),
         ('barrel_roll', 10), ('landing', 7.25)]


def frames():
    number = 0
    for case, seconds in CLIPS:
        sim = Simulation('aeroscout_s2', case)
        for tick in range(round(120 * seconds)):
            if tick % 5 == 0:
                state = sim.state()
                chase = case not in ('manual', 'loop') and (case != 'takeoff' or state['t'] > 1.45)
                state.update(frame=number, chase=chase, error='', stale=False, paused=False)
                yield state
                number += 1
            sim.advance((0., 0., 0., 0.))


if __name__ == '__main__':
    cli = argparse.ArgumentParser(description=__doc__)
    cli.add_argument('output', type=Path)
    cli.add_argument('--project', type=Path, default=ROOT / 'godot')
    cli.add_argument('--godot', default=os.getenv('GODOT_BIN', 'godot'))
    cli.add_argument('--full', action='store_true', help='Render all 798 frames')
    args = cli.parse_args()
    dest = args.output.resolve()
    dest.mkdir(exist_ok=True, parents=True)
    with (dest / 'samples.jsonl').open('w') as out:
        for state in frames():
            if args.full or 180 <= state['frame'] < 240:
                print(json.dumps(state, allow_nan=False), file=out)
    subprocess.run([args.godot, '--path', str(args.project.resolve()), '--audio-driver', 'Dummy',
                    '--script', 'res://check_field.gd', '--', str(out.name), str(dest)], check=True)
