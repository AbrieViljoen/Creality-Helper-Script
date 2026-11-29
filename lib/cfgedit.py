#!/usr/bin/env python3
"""Safe editor for Klipper/Moonraker config files, used by the K1 helper script.

Replaces the sed one-liners of the original script. Every write is atomic
(temp file + rename) and nothing below the SAVE_CONFIG marker is ever touched.
Sections disabled by this tool are commented with a '#HS# ' prefix so that
re-enabling restores exactly the lines that were disabled - nothing else.

Python 3.8 compatible (K1 firmware ships 3.8.2). Exit codes: 0 ok / true,
1 false / not found, 2 usage or I/O error.
"""
import json
import os
import re
import socket
import sys
import time

MARK = "#HS# "
SAVE_MARK = "#*# <---------------------- SAVE_CONFIG ---------------------->"
HEADER_RE = re.compile(r"^\[([^\]]+)\]\s*(#.*)?$")


def die(msg, code=2):
    sys.stderr.write("cfgedit: %s\n" % msg)
    sys.exit(code)


def read_lines(path):
    try:
        with open(path, "r") as f:
            return f.read().split("\n")
    except OSError as e:
        die("cannot read %s: %s" % (path, e))


def write_lines(path, lines):
    tmp = "%s.hs-tmp" % path
    data = "\n".join(lines)
    try:
        with open(tmp, "w") as f:
            f.write(data)
            f.flush()
            os.fsync(f.fileno())
        try:
            st = os.stat(path)
            os.chmod(tmp, st.st_mode & 0o7777)
        except OSError:
            pass
        os.rename(tmp, path)
    except OSError as e:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        die("cannot write %s: %s" % (path, e))


def body_end(lines):
    """Index of the first line of the SAVE_CONFIG block (or len)."""
    for i, line in enumerate(lines):
        if line.startswith("#*# <"):
            return i
    return len(lines)


def norm(name):
    return " ".join(name.split())


def header_name(line):
    m = HEADER_RE.match(line.strip())
    return norm(m.group(1)) if m else None


def find_section(lines, name, prefix=""):
    """Return (start, end) of an active section (prefix='') or of a section
    disabled by us (prefix=MARK). end is exclusive and excludes trailing
    blank/comment lines that visually belong to the next section."""
    name = norm(name)
    end_body = body_end(lines)
    start = None
    for i in range(end_body):
        line = lines[i]
        if prefix:
            if not line.startswith(prefix):
                continue
            line = line[len(prefix):]
        if header_name(line) == name:
            start = i
            break
    if start is None:
        return None
    j = start + 1
    while j < end_body:
        raw = lines[j]
        if prefix:
            if not raw.startswith(prefix):
                break
        elif header_name(raw) is not None:
            break
        j += 1
    k = j
    if not prefix:
        while k > start + 1 and (lines[k - 1].strip() == "" or lines[k - 1].lstrip().startswith("#")):
            k -= 1
    return start, k


def has_section(path, name):
    return find_section(read_lines(path), name) is not None


def disable_section(path, name):
    lines = read_lines(path)
    rng = find_section(lines, name)
    if rng is None:
        return 1
    s, e = rng
    for i in range(s, e):
        lines[i] = MARK + lines[i]
    write_lines(path, lines)
    return 0


def enable_section(path, name):
    lines = read_lines(path)
    rng = find_section(lines, name, prefix=MARK)
    if rng is not None:
        s, e = rng
        for i in range(s, e):
            lines[i] = lines[i][len(MARK):]
        write_lines(path, lines)
        return 0
    # Legacy: sections commented by the original Guilouz script ('#' before
    # every line, block ends at the first blank line).
    name_n = norm(name)
    end_body = body_end(lines)
    for i in range(end_body):
        st = lines[i].strip()
        if st.startswith("#") and header_name(st.lstrip("#").strip()) == name_n:
            j = i
            while j < end_body and lines[j].strip() != "":
                if lines[j].lstrip().startswith("#"):
                    lines[j] = re.sub(r"^(\s*)#", r"\1", lines[j], count=1)
                j += 1
            write_lines(path, lines)
            return 0
    return 1


def include_line(inc):
    return "[include %s]" % inc


def add_include(path, inc, after=None):
    lines = read_lines(path)
    target = include_line(inc)
    end_body = body_end(lines)
    for i in range(end_body):
        st = lines[i].strip()
        if st == target:
            return 0
        if st.lstrip("#").strip() == target:
            lines[i] = target
            write_lines(path, lines)
            return 0
    pos = None
    if after:
        for i in range(end_body):
            if lines[i].strip() == include_line(after):
                pos = i + 1
                # keep insertion order: go past includes already following the anchor
                while pos < end_body and lines[pos].strip().startswith("[include "):
                    pos += 1
                break
    if pos is None:
        last_inc = None
        for i in range(end_body):
            if lines[i].strip().startswith("[include "):
                last_inc = i
        if last_inc is not None:
            pos = last_inc + 1
        else:
            pos = 0
            while pos < end_body and lines[pos].lstrip().startswith("#"):
                pos += 1
    lines.insert(pos, target)
    write_lines(path, lines)
    return 0


def remove_include(path, inc):
    lines = read_lines(path)
    target = include_line(inc)
    end_body = body_end(lines)
    keep = [l for i, l in enumerate(lines)
            if i >= end_body or l.strip().lstrip("#").strip() != target]
    if len(keep) == len(lines):
        return 1
    write_lines(path, keep)
    return 0


def has_include(path, inc):
    lines = read_lines(path)
    target = include_line(inc)
    return any(l.strip() == target for l in lines[:body_end(lines)])


def add_line_before_section(path, line_text, section):
    """Insert a standalone line (e.g. '[virtual_pins]') before a section
    header unless an identical active line already exists."""
    lines = read_lines(path)
    end_body = body_end(lines)
    if any(l.strip() == line_text for l in lines[:end_body]):
        return 0
    pos = None
    for i in range(end_body):
        if lines[i].strip() == include_line(section) or header_name(lines[i]) == norm(section):
            pos = i
            break
    if pos is None:
        pos = 0
    lines.insert(pos, line_text)
    write_lines(path, lines)
    return 0


def remove_line(path, line_text):
    lines = read_lines(path)
    end_body = body_end(lines)
    keep = [l for i, l in enumerate(lines) if i >= end_body or l.strip() != line_text]
    if len(keep) == len(lines):
        return 1
    write_lines(path, keep)
    return 0


def sub_in_section(path, section, pattern, repl):
    lines = read_lines(path)
    rng = find_section(lines, section)
    if rng is None:
        return 1
    s, e = rng
    rx = re.compile(pattern)
    changed = False
    for i in range(s, e):
        new = rx.sub(repl, lines[i])
        if new != lines[i]:
            lines[i] = new
            changed = True
    if changed:
        write_lines(path, lines)
    return 0 if changed else 1


def ensure_block(path, section, block_file):
    """Append the block from block_file unless [section] (active) exists.
    A section we disabled earlier is re-enabled instead."""
    lines = read_lines(path)
    if find_section(lines, section) is not None:
        return 0
    if find_section(lines, section, prefix=MARK) is not None:
        return enable_section(path, section)
    with open(block_file) as f:
        block = f.read().strip("\n").split("\n")
    end_body = body_end(lines)
    head, tail = lines[:end_body], lines[end_body:]
    while head and head[-1].strip() == "":
        head.pop()
    head += [""] + block + [""]
    if tail:
        head += [""]
    write_lines(path, head + tail)
    return 0


def remove_section(path, section):
    """Delete an active section completely (used for blocks we own)."""
    lines = read_lines(path)
    rng = find_section(lines, section)
    if rng is None:
        return 1
    s, e = rng
    while e < len(lines) and lines[e].strip() == "" and e < body_end(lines):
        e += 1
    del lines[s:e]
    write_lines(path, lines)
    return 0


def saveconfig_get(path):
    lines = read_lines(path)
    return lines[body_end(lines):]


def saveconfig_restore(target, source):
    """Replace target's SAVE_CONFIG block with the one from source."""
    src = saveconfig_get(source)
    if not src or not src[0].startswith("#*# <"):
        die("no SAVE_CONFIG block in %s" % source, 1)
    lines = read_lines(target)
    head = lines[:body_end(lines)]
    while head and head[-1].strip() == "":
        head.pop()
    write_lines(target, head + [""] + src)
    return 0


OPT_RE = re.compile(r"^(\s*)([A-Za-z0-9_]+)\s*[:=]\s*(.*)$")


def _strip_comment(v):
    m = re.search(r"\s[#;]", v)
    return (v[:m.start()] if m else v).strip()


def get_option(path, section, key):
    lines = read_lines(path)
    rng = find_section(lines, section)
    if rng is None:
        return None
    s, e = rng
    for i in range(s + 1, e):
        m = OPT_RE.match(lines[i])
        if m and not m.group(1) and m.group(2) == key:
            return _strip_comment(m.group(3))
    return None


def set_option(path, section, key, value):
    lines = read_lines(path)
    rng = find_section(lines, section)
    if rng is None:
        return 1
    s, e = rng
    for i in range(s + 1, e):
        m = OPT_RE.match(lines[i])
        if m and not m.group(1) and m.group(2) == key:
            if _strip_comment(m.group(3)) == value:
                return 0
            lines[i] = "%s: %s" % (key, value)
            write_lines(path, lines)
            return 0
    lines.insert(s + 1, "%s: %s" % (key, value))
    write_lines(path, lines)
    return 0


def klippy_query(sock_path, method, params=None, timeout=3.0):
    s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
    s.settimeout(timeout)
    s.connect(sock_path)
    req = json.dumps({"id": 1, "method": method, "params": params or {}})
    s.sendall(req.encode() + b"\x03")
    buf = b""
    while b"\x03" not in buf:
        chunk = s.recv(65536)
        if not chunk:
            break
        buf += chunk
    s.close()
    return json.loads(buf.split(b"\x03")[0].decode())


def klippy_state(sock_path="/tmp/klippy_uds", wait=0.0):
    """Print '<state>\t<message>'. With wait>0 poll until the state is no
    longer 'startup' (or unreachable). Exit 0 only if ready."""
    deadline = time.time() + wait
    state, msg = "unreachable", ""
    while True:
        try:
            res = klippy_query(sock_path, "info").get("result", {})
            state = res.get("state", "unknown")
            msg = res.get("state_message", "")
        except (OSError, ValueError):
            state, msg = "unreachable", ""
        if state not in ("startup", "unreachable") or time.time() >= deadline:
            break
        time.sleep(1.0)
    print("%s\t%s" % (state, " ".join(msg.split())))
    return 0 if state == "ready" else 1


def klippy_printing(sock_path="/tmp/klippy_uds"):
    """Exit 0 if a print is running or paused."""
    try:
        res = klippy_query(sock_path, "objects/query",
                           {"objects": {"print_stats": ["state"]}})
        st = res["result"]["status"]["print_stats"]["state"]
    except (OSError, ValueError, KeyError):
        return 1
    print(st)
    return 0 if st in ("printing", "paused") else 1


def main(argv):
    if len(argv) < 2:
        die(__doc__)
    cmd, a = argv[1], argv[2:]

    def need(n):
        if len(a) < n:
            die("%s needs %d argument(s)" % (cmd, n))

    if cmd == "has-section":
        need(2); return 0 if has_section(a[0], a[1]) else 1
    if cmd == "disable-section":
        need(2); return disable_section(a[0], a[1])
    if cmd == "enable-section":
        need(2); return enable_section(a[0], a[1])
    if cmd == "add-include":
        need(2); return add_include(a[0], a[1], a[2] if len(a) > 2 else None)
    if cmd == "remove-include":
        need(2); return remove_include(a[0], a[1])
    if cmd == "has-include":
        need(2); return 0 if has_include(a[0], a[1]) else 1
    if cmd == "add-line-before":
        need(3); return add_line_before_section(a[0], a[1], a[2])
    if cmd == "remove-line":
        need(2); return remove_line(a[0], a[1])
    if cmd == "sub-in-section":
        need(4); return sub_in_section(a[0], a[1], a[2], a[3])
    if cmd == "ensure-block":
        need(3); return ensure_block(a[0], a[1], a[2])
    if cmd == "remove-section":
        need(2); return remove_section(a[0], a[1])
    if cmd == "saveconfig-get":
        need(1); print("\n".join(saveconfig_get(a[0]))); return 0
    if cmd == "saveconfig-restore":
        need(2); return saveconfig_restore(a[0], a[1])
    if cmd == "get-option":
        need(3)
        v = get_option(a[0], a[1], a[2])
        if v is None:
            return 1
        print(v); return 0
    if cmd == "set-option":
        need(4); return set_option(a[0], a[1], a[2], a[3])
    if cmd == "klippy-state":
        return klippy_state(wait=float(a[0]) if a else 0.0)
    if cmd == "klippy-printing":
        return klippy_printing()
    die("unknown command %s" % cmd)


if __name__ == "__main__":
    sys.exit(main(sys.argv))
