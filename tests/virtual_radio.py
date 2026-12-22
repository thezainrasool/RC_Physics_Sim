"""Live test with SDL2's virtual joystick and the production Godot/JSBSim path.
Run on a Linux pygame-ce wheel. No physical controller is required.
"""
import ctypes as ct
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0,str(ROOT))
from udp_bridge.joysticks import Joysticks
from udp_bridge.sim_server import serve


class Virtual(Joysticks):
    def __init__(self, flag):
        super().__init__()
        self.flag = flag
        self.start = None
        root = Path(self.pg.__file__).resolve().parents[1]
        dll = next((root/'pygame_ce.libs').glob('libSDL2-2*.so*'))
        self.lib = s = ct.CDLL(str(dll))
        s.SDL_JoystickOpen.restype = ct.c_void_p
        s.SDL_JoystickSetVirtualAxis.argtypes = (ct.c_void_p,ct.c_int,ct.c_int16)
        s.SDL_JoystickSetVirtualButton.argtypes = (ct.c_void_p,ct.c_int,ct.c_uint8)
        self.index = s.SDL_JoystickAttachVirtual(0,8,12,0)
        if self.index<0: raise RuntimeError('SDL virtual device unavailable')
        self.device = s.SDL_JoystickOpen(self.index)
        if not self.device: raise RuntimeError('SDL joystick open failed')

    def sample(self):
        if self.start is None and self.flag.exists():
            self.start = time.monotonic()
        t = time.monotonic()-self.start if self.start is not None else 0
        if self.device and t>=4.8:
            self.lib.SDL_JoystickDetachVirtual(self.index)
            self.device = None
        if self.device:
            def set_axis(n,v):
                if self.lib.SDL_JoystickSetVirtualAxis(self.device,n,int(v*32767))!=0:
                    raise RuntimeError('Set axis failed')
            # Start at idle, smoothly open the throttle, then add gentle back stick.
            set_axis(1,1.0-1.6*min(1,max(0,t-.45)/1.4))
            set_axis(3,0.0 if t<2.65 else .19)
            set_axis(2,.13 if 3.5<t<3.7 else 0.0)
        return super().sample()


def main():
    with tempfile.TemporaryDirectory() as tmp:
        flag = Path(tmp)/'armed'
        radio = Virtual(flag)
        env = dict(os.environ, RC_TEST_FLAG=str(flag))
        env.pop('SDL_VIDEODRIVER',None)
        client = subprocess.Popen([os.getenv('GODOT_BIN','godot'),'--path',str(ROOT/'godot'),
            '--headless','--max-fps','60','--script','res://check_usb.gd'],env=env)
        end=time.monotonic()+20
        sample = radio.sample
        def pump():
            if client.poll() is not None: raise SystemExit(client.returncode)
            if time.monotonic()>end: raise RuntimeError('Virtual flight timed out')
            return sample()
        radio.sample=pump
        try:
            serve("aeroscout_s2",joysticks=radio)
        finally:
            if client.poll() is None:
                client.terminate()
                client.wait(timeout=5)


if __name__=='__main__':
    main()
