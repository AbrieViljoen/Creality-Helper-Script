#!/usr/bin/env python3
"""Fake Klipper for the K1 helper simulator.

'validate' parses printer.cfg like Klipper (includes, configparser with
inline comments), checks that every section type has a module, and renders
every gcode template with jinja2. Result goes to /tmp/fake_klippy_state.
'serve' answers {"method":"info"} / objects/query on /tmp/klippy_uds."""
import configparser, glob, json, os, socket, sys, re
STATE = "/tmp/fake_klippy_state"
EXTRAS = "/usr/share/klipper/klippy/extras"
CORE = {"printer", "mcu", "stepper_x", "stepper_y", "stepper_z", "extruder", "include"}

def read_cfg(path, fc, seen):
    if path in seen:
        raise Exception("Recursive include of config file '%s'" % path)
    seen = seen | {path}
    data = open(path).read()
    # stop at SAVE_CONFIG like Klipper
    body = data.split("#*# <---------------------- SAVE_CONFIG ---------------------->")[0]
    lines = body.split("\n")
    buf = []
    for line in lines:
        m = re.match(r"^\[include ([^\]]+)\]\s*$", line.strip())
        if m:
            if buf:
                fc.read_string("\n".join(buf), path); buf = []
            pat = os.path.join(os.path.dirname(path), m.group(1).strip())
            files = sorted(glob.glob(pat))
            if not files and not glob.has_magic(pat):
                raise Exception("Include file '%s' does not exist" % pat)
            for f in files:
                read_cfg(f, fc, seen)
        else:
            buf.append(line)
    if buf:
        fc.read_string("\n".join(buf), path)

def validate():
    fc = configparser.RawConfigParser(strict=False, inline_comment_prefixes=(";", "#"))
    try:
        read_cfg("/usr/data/printer_data/config/printer.cfg", fc, set())
        import jinja2
        env = jinja2.Environment("{%", "%}", "{", "}")
        for sec in fc.sections():
            mod = sec.split()[0]
            base = re.sub(r"\d+$", "", mod)
            if mod not in CORE and not (base.startswith("extruder") or base.startswith("stepper")):
                if not (os.path.exists(os.path.join(EXTRAS, mod + ".py")) or os.path.isdir(os.path.join(EXTRAS, mod))):
                    raise Exception("Section '%s' is not a valid config section" % sec)
            if fc.has_option(sec, "gcode"):
                try:
                    env.from_string(fc.get(sec, "gcode"))
                except Exception as e:
                    raise Exception("Error loading template '%s:gcode': %s" % (sec, e))
        state = ("ready", "Printer is ready")
    except Exception as e:
        state = ("error", str(e))
    with open(STATE, "w") as f:
        json.dump(state, f)
    return state

def serve():
    path = "/tmp/klippy_uds"
    try: os.unlink(path)
    except OSError: pass
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM); s.bind(path); s.listen(5)
    while True:
        c, _ = s.accept()
        buf = b""
        while b"\x03" not in buf:
            d = c.recv(4096)
            if not d: break
            buf += d
        try:
            req = json.loads(buf.split(b"\x03")[0])
            st = json.load(open(STATE)) if os.path.exists(STATE) else ["startup", ""]
            if req.get("method") == "info":
                res = {"state": st[0], "state_message": st[1]}
            else:
                res = {"status": {"print_stats": {"state": open("/tmp/fake_print_state").read().strip() if os.path.exists("/tmp/fake_print_state") else "standby"}}}
            c.sendall(json.dumps({"id": req.get("id"), "result": res}).encode() + b"\x03")
        except Exception:
            pass
        c.close()

if __name__ == "__main__":
    if sys.argv[1] == "validate":
        print(validate())
    else:
        serve()
