class CalibrateShaperConfig:
    def __init__(self, config):
        self.printer = config.get_printer()
        
        shaper_type = config.get('shaper_type', 'mzv')
        self.shaper_type_x = config.get('shaper_type_x' , shaper_type)
        self.shaper_freq_x = config.getfloat('shaper_freq_x', 0., minval=0.)

        self.shaper_type_y = config.get('shaper_type_y' , shaper_type)
        self.shaper_freq_y = config.getfloat('shaper_freq_y', 0., minval=0.)

        # Register commands
        gcode = config.get_printer().lookup_object('gcode')
        gcode.register_command("SAVE_INPUT_SHAPER", self.cmd_save_input_shaper)

    def get_status(self, eventtime):
        return {}

    def cmd_save_input_shaper(self, gcmd):
        # Only axes that are passed are written; the other axis keeps its
        # saved value (the upstream version wrote 0.0 = shaper disabled).
        configfile = self.printer.lookup_object('configfile')
        saved = []
        for axis in ('x', 'y'):
            freq = gcmd.get_float('SHAPER_FREQ_' + axis.upper(), None, minval=0.)
            stype = gcmd.get('SHAPER_TYPE_' + axis.upper(), None)
            if freq is None and stype is None:
                continue
            if freq is not None:
                setattr(self, 'shaper_freq_' + axis, freq)
                configfile.set('input_shaper', 'shaper_freq_' + axis, '%.1f' % (freq,))
            if stype is not None:
                setattr(self, 'shaper_type_' + axis, stype)
                configfile.set('input_shaper', 'shaper_type_' + axis, stype)
            saved.append(axis.upper())
        if not saved:
            raise gcmd.error("SAVE_INPUT_SHAPER: pass SHAPER_FREQ_X/SHAPER_TYPE_X and/or SHAPER_FREQ_Y/SHAPER_TYPE_Y")
        gcmd.respond_info("Input shaper for %s staged; run SAVE_CONFIG to write it" % ("/".join(saved),))

def load_config(config):
    return CalibrateShaperConfig(config)
