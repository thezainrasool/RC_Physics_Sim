"""Raw SDL joystick channels for radios that aren't mapped as gamepads."""
import os


class Joysticks:
    def __init__(self):
        self.pg = None
        self.opened = {}
        os.environ.setdefault("PYGAME_HIDE_SUPPORT_PROMPT", "1")
        # Let the supervisor terminate this process even when SDL pumps events.
        os.environ["SDL_NO_SIGNAL_HANDLERS"] = "1"
        os.environ.setdefault("SDL_JOYSTICK_ALLOW_BACKGROUND_EVENTS", "1")
        # This separate process needs SDL's event queue but no second window.
        os.environ["SDL_VIDEODRIVER"] = "dummy"
        try:
            import pygame
        except ImportError:
            return
        try:
            pygame.display.init()
            pygame.joystick.init()
            self.pg = pygame
            for index in range(pygame.joystick.get_count()):
                self._open(index)
        except pygame.error:
            self.pg = None

    def _open(self, index):
        pad = self.pg.joystick.Joystick(index)
        if pad.get_numaxes() >= 4:
            self.opened[pad.get_instance_id()] = pad

    def sample(self):
        pg = self.pg
        if pg is None:
            return {}
        found = {}
        try:
            for event in pg.event.get():
                if event.type == pg.JOYDEVICEREMOVED:
                    self.opened.pop(event.instance_id, None)
                elif event.type == pg.JOYDEVICEADDED:
                    self._open(event.device_index)
            for key, pad in list(self.opened.items())[:8]:
                found[f"usb{key}"] = {
                    "name": pad.get_name()[:64],
                    "guid": "raw-" + pad.get_guid(),
                    "axes": [round(pad.get_axis(i), 5) for i in range(min(16, pad.get_numaxes()))],
                    "buttons": [i for i in range(min(32, pad.get_numbuttons())) if pad.get_button(i)],
                }
        except pg.error:
            # Absence of this sample must never leave a held throttle in use.
            return {}
        return found
