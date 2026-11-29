#!/bin/sh
# Builds a simulated K1C (firmware $1, default 1.3.5.22) at the real paths.
# Only for disposable test containers - it writes to /usr/data, /etc/init.d, /usr/share!
set -e
FW=${1:-1.3.5.22}
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../.." && pwd)
PY38=$(uv python find 3.8)
[ -f /tmp/fake_klippy.pid ] && kill "$(cat /tmp/fake_klippy.pid)" 2>/dev/null || true
rm -rf /usr/data /usr/share/klipper /usr/share/klippy-env /etc/init.d/S5* /tmp/fake_klippy_state /tmp/fake_print_state /tmp/klippy_uds
mkdir -p /usr/data/printer_data/config /usr/data/printer_data/logs /usr/data/creality/userdata/config \
         /usr/share/klipper/klippy/extras /usr/share/klippy-env/bin /etc/init.d /usr/lib/mjpg-streamer \
         /usr/lib/python3.8/site-packages/matplotlib /usr/lib/python3.8/site-packages/matplotlib-2.2.3-py3.8.egg-info
cp "$HERE"/stock/printer.cfg "$HERE"/stock/gcode_macro.cfg "$HERE"/stock/printer_params.cfg "$HERE"/stock/sensorless.cfg /usr/data/printer_data/config/
sed "s/\"sys_version\":\"[0-9.]*\"/\"sys_version\":\"$FW\"/" "$HERE/stock/system_version.json" > /usr/data/creality/userdata/config/system_version.json
# python with jinja2 for the fake klippy and cfgedit
"$PY38" -m venv /usr/share/klippy-env >/dev/null
/usr/share/klippy-env/bin/pip -q install jinja2 >/dev/null
# dummy klippy extras for every stock section type + helper-provided ones are symlinked at install
for m in $(cat /usr/data/printer_data/config/*.cfg | sed -n 's/^\[\([a-z0-9_]*\).*/\1/p' | sort -u) \
         gcode_macro delayed_gcode respond save_variables firmware_retraction duplicate_pin_override \
         temperature_fan resonance_tester input_shaper tuning_tower exclude_object prtouch_v2 screws_tilt_adjust; do
  [ -e /usr/share/klipper/klippy/extras/$m.py ] || echo "# dummy" > /usr/share/klipper/klippy/extras/$m.py
done
echo dummy > /usr/lib/python3.8/site-packages/matplotlib/ft2font.cpython-38-mipsel-linux-gnu.so
touch /usr/lib/mjpg-streamer/input_memfd.so
printf '#!/bin/sh\necho K1C\n' > /usr/bin/get_sn_mac.sh; chmod 755 /usr/bin/get_sn_mac.sh
printf '#!/bin/sh\ncase "$*" in *--list-devices*) printf "CCX2F3299 (1.3):\\n\\t/dev/media0\\n";; *-l*) echo "brightness 0x00980900 (int) : min=50 max=160 step=1 default=105 value=105";; esac\n' > /usr/bin/v4l2-ctl; chmod 755 /usr/bin/v4l2-ctl
cat > /etc/init.d/S55klipper_service <<EOS
#!/bin/sh
case "\$1" in start|restart) /usr/share/klippy-env/bin/python $HERE/fake_klippy.py validate >/dev/null ;; esac
exit 0
EOS
chmod 755 /etc/init.d/S55klipper_service
/etc/init.d/S55klipper_service start
setsid /usr/share/klippy-env/bin/python "$HERE/fake_klippy.py" serve >/dev/null 2>&1 &
echo $! > /tmp/fake_klippy.pid
sleep 1
# helper checkout at the real path
rm -rf /usr/data/helper-script && cp -a "$REPO" /usr/data/helper-script
echo "sim ready: fw $FW, klippy $(cat /tmp/fake_klippy_state)"
