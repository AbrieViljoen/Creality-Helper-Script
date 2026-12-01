#!/bin/sh
# End-to-end tests on the simulated K1C. Run as root in a disposable container:
#   sh tests/sim/run_tests.sh
HERE=$(cd "$(dirname "$0")" && pwd)
export PATH=/opt/bb:$PATH HS_CURL=${HS_CURL:-/usr/bin/curl}
H="busybox sh /usr/data/helper-script/helper.sh"
C=/usr/data/printer_data/config
PASS=0; FAIL=0
t() { if eval "$2" >/tmp/t.out 2>&1; then PASS=$((PASS+1)); echo "ok   - $1"; else FAIL=$((FAIL+1)); echo "FAIL - $1"; sed 's/^/       /' /tmp/t.out | tail -n 15; fi; }
KLIPPER_FEATURES="kamp m600 save_zoffset useful_macros improved_shapers fans_control nozzle_cleaning camera_settings buzzer screws_tilt calibration"

sh "$HERE/setup.sh" 1.3.5.22 >/dev/null 2>&1 || { echo "setup failed"; exit 1; }
mkdir -p /tmp/stock && cp $C/printer.cfg $C/gcode_macro.cfg /tmp/stock/

t "status runs"                         "$H status"
t "install all Klipper features"        "$H -y install $KLIPPER_FEATURES"
t "all reported installed"              "for f in $KLIPPER_FEATURES shell_command; do $H status | grep -E \"^  \$f +.*installed\" >/dev/null || { echo missing \$f; exit 1; }; done"
t "fake Klipper accepts the result"     "grep -q ready /tmp/fake_klippy_state"
t "includes in install order"           "grep -n 'include Helper-Script' $C/printer.cfg | head -1 | grep -q KAMP"
t "install is idempotent"               "cp $C/printer.cfg /tmp/p1; $H -y install kamp m600 && cmp $C/printer.cfg /tmp/p1"
t "fans control leaves the monitored mainboard fan alone" "! grep -q soc_fan $C/Helper-Script/fans-control.cfg && grep -q '^pins: PC0, PC5$' $C/Helper-Script/fans-control.cfg"
t "camera settings: nebula profile"     "grep -q 'min=50' $C/Helper-Script/camera-settings.cfg"
t "remove refuses with dependents"      "! $H -y remove shell_command"
t "snapshot"                            "$H snapshot > /tmp/snap.out && ls /usr/data/helper-script-backup/snapshots/*.tar.gz"
t "snapshot lists features"             "tar -xzOf \$(ls /usr/data/helper-script-backup/snapshots/*.tar.gz | tail -1) | grep -q kamp || (mkdir -p /tmp/sx && tar -C /tmp/sx -xzf \$(ls /usr/data/helper-script-backup/snapshots/*.tar.gz | tail -1) && grep -q kamp /tmp/sx/.hs-snapshot-*/features.detected)"
REV=""; for f in $KLIPPER_FEATURES; do REV="$f $REV"; done
t "remove everything"                   "$H -y remove $REV shell_command"
t "printer.cfg back to stock (byte-identical)"    "cmp $C/printer.cfg /tmp/stock/printer.cfg"
t "gcode_macro.cfg back to stock (byte-identical)" "cmp $C/gcode_macro.cfg /tmp/stock/gcode_macro.cfg"
t "no helper links left in extras"      "! ls -la /usr/share/klipper/klippy/extras | grep -q helper-script"
t "reinstall-all from snapshot"         "$H -y reinstall-all --from \$(ls /usr/data/helper-script-backup/snapshots/*.tar.gz | tail -1)"
t "reinstall restored the same set"     "for f in $KLIPPER_FEATURES; do $H status | grep -E \"^  \$f +.*installed\" >/dev/null || { echo missing \$f; exit 1; }; done"

# rollback: break the module of a feature so Klipper rejects the config
$H -y remove calibration >/dev/null 2>&1
mv /usr/share/klipper/klippy/extras/firmware_retraction.py /tmp/fr.py
cp $C/printer.cfg /tmp/before_bad
t "broken install is rejected"          "! $H -y install calibration"
t "config rolled back after rejection"  "cmp $C/printer.cfg /tmp/before_bad"
t "Klipper ready again after rollback"  "grep -q ready /tmp/fake_klippy_state"
mv /tmp/fr.py /usr/share/klipper/klippy/extras/firmware_retraction.py

# calibration carry-over
cat > /tmp/old_printer.cfg <<EOC
[stepper_x]
gear_ratio:1.008724468:1
[stepper_y]
gear_ratio:0.999270401:1
[extruder]
rotation_distance: 6.839784 #default:6.9
pressure_advance: 0.022
[printer]
max_accel: 9000
#*# <---------------------- SAVE_CONFIG ---------------------->
#*# DO NOT EDIT THIS BLOCK OR BELOW. The contents are auto-generated.
#*#
#*# [input_shaper]
#*# shaper_type_x = mzv
#*# shaper_freq_x = 61.0
EOC
t "restore-calibration"                 "$H -y restore-calibration /tmp/old_printer.cfg"
t "calibration values applied"          "grep -q '^pressure_advance: 0.022' $C/printer.cfg && grep -q 'shaper_freq_x = 61.0' $C/printer.cfg"
t "CoreXY gear ratios not carried over" "! grep -q '^gear_ratio: 1.008724468' $C/printer.cfg"

# refuse while printing
echo printing > /tmp/fake_print_state
t "refuses to install while printing"   "! $H -y install calibration"
rm -f /tmp/fake_print_state

# firmware gating
t "internal camera n/a on 1.3.3.46"     "sed -i 's/1.3.5.22/1.3.3.46/' /usr/data/creality/userdata/config/system_version.json && ! $H -y install internal_camera"

# legacy (upstream helper) commented section can be re-enabled
t "legacy section re-enable"            "printf '[a]\nx: 1\n\n#[gcode_macro RESUME]\n#gcode:\n#  G1\n\n[b]\n' > /tmp/l.cfg && /usr/share/klippy-env/bin/python /usr/data/helper-script/lib/cfgedit.py enable-section /tmp/l.cfg 'gcode_macro RESUME' && grep -q '^\[gcode_macro RESUME\]' /tmp/l.cfg && grep -q '^  G1' /tmp/l.cfg"

# regression: helpers must not clobber the caller's variables (mainsail bug)
cat > /tmp/fv.sh <<'EOS'
HELPER_SCRIPT_FOLDER=/usr/data/helper-script
. $HELPER_SCRIPT_FOLDER/lib/common.sh
echo hello > /tmp/fv-src
SHA=$(sha256sum /tmp/fv-src | cut -d' ' -f1)
_tmp=/tmp/caller-dir; _dir=keep; _desc=keep2
fetch_verified file:///tmp/fv-src "$SHA" /tmp/fv-dst || exit 1
[ "$_tmp" = /tmp/caller-dir ] && [ "$_dir" = keep ] && [ "$_desc" = keep2 ] && cmp /tmp/fv-src /tmp/fv-dst || exit 1
! fetch_verified file:///tmp/fv-src 0000 /tmp/fv-dst2 && [ ! -e /tmp/fv-dst2 ]
EOS
t "fetch_verified keeps caller vars, rejects bad checksum" "busybox sh /tmp/fv.sh"
t "run() reports the real exit code"   "busybox sh -c '. /usr/data/helper-script/lib/common.sh; run x sh -c \"exit 3\"; [ \$? -eq 3 ]'"

echo "passed $PASS, failed $FAIL"
[ $FAIL -eq 0 ]
