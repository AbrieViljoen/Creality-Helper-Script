# Nozzle Cleaning Fan Control for Creality K1 series (K1 Helper Script)
#
# Limits the part-cooling fan ("fan") while Creality's prtouch_v2 nozzle
# cleaning routine runs, so the fan cannot blow at 100% on a hot nozzle.
# Rebuilt as readable source from the original compiled module; if the
# firmware's prtouch object changes, it logs a warning and does nothing
# instead of stopping Klipper.
import logging
from types import MethodType


class PRTouchFan:
    def __init__(self, config):
        self.printer = config.get_printer()
        self.max_speed = config.getfloat('max_speed', 0.4, minval=0., maxval=1.)
        self.printer.register_event_handler('klippy:ready', self._handle_ready)

    def _handle_ready(self):
        try:
            prtouch = self.printer.lookup_object('probe').mcu_probe
            original = prtouch.set_fan_speed
        except Exception:
            logging.warning("prtouch_v2_fan: prtouch.set_fan_speed not found, "
                            "nozzle cleaning fan limit disabled")
            return
        max_speed = self.max_speed

        def set_fan_speed(obj, fan_name='None', fan_spd=0.0):
            if fan_name == 'fan' and fan_spd > max_speed:
                fan_spd = max_speed
            return original(fan_name, fan_spd)

        prtouch.set_fan_speed = MethodType(set_fan_speed, prtouch)
        logging.info("prtouch_v2_fan: nozzle cleaning fan limited to %.2f", max_speed)


def load_config(config):
    return PRTouchFan(config)
