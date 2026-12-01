#!/bin/sh
# K1 Helper Script - maintenance tools (backup, snapshot, restore, health, update)

HS_UI_BACKUPS="$CONFIG_DIR/helper-backups"

# Options in printer.cfg that hold personal calibration and are carried over
# by restore-calibration (section|key). Keep related options together: e.g.
# a 7x7 probe_count is only valid with algorithm: bicubic.
# stepper_x/y gear_ratio is deliberately NOT carried over: on CoreXY each motor
# drives a diagonal, so per-motor ratios cause skew. Use skew_correction
# (machine) and filament shrinkage (size) instead.
CALIBRATION_OPTIONS="stepper_x|rotation_distance stepper_y|rotation_distance
extruder|rotation_distance extruder|pressure_advance extruder|pressure_advance_smooth_time
printer|max_velocity printer|max_accel printer|max_accel_to_decel printer|square_corner_velocity
bed_mesh|algorithm bed_mesh|bicubic_tension bed_mesh|mesh_min bed_mesh|mesh_max bed_mesh|speed
bed_mesh|probe_count bed_mesh|fade_start bed_mesh|fade_end bed_mesh|move_check_distance bed_mesh|split_delta_z"

# ------------------------------------------------------------------ backup ---
# backup [--quiet]: config + Moonraker database -> config/helper-backups/
cmd_backup() {
  mkdir -p "$HS_UI_BACKUPS"
  _out="$HS_UI_BACKUPS/backup-$(date +%Y%m%d-%H%M%S).tar.gz"
  _items="config"
  [ -d "$PRINTER_DATA/database" ] && _items="$_items database"
  # shellcheck disable=SC2086
  if tar -C "$PRINTER_DATA" -czf "$_out.tmp" --exclude=config/helper-backups $_items 2>>"$HS_LOG"; then
    mv "$_out.tmp" "$_out"
  else
    rm -f "$_out.tmp"; err "Backup failed"; return 1
  fi
  ls -1 "$HS_UI_BACKUPS"/backup-*.tar.gz 2>/dev/null | sort | \
    awk '{a[NR]=$0} END {for (i = 1; i <= NR - 5; i++) print a[i]}' | while read -r _o; do rm -f "$_o"; done
  ok "Backup written: $_out (also downloadable in Mainsail under config/helper-backups)"
}

# restore-backup <file>: stop services, extract to temp, swap, restart
cmd_restore_backup() {
  [ -f "$1" ] || die "Usage: helper restore-backup <backup-*.tar.gz>"
  require_not_printing
  confirm "Replace the current config (and Moonraker database, if in the backup) with $1?" || return 0
  cfg_backup "before-restore" >/dev/null
  _tmp="$USR_DATA/.hs-restore"; rm -rf "$_tmp"; mkdir -p "$_tmp"
  run "Extract backup" tar -C "$_tmp" -xzf "$1" || { rm -rf "$_tmp"; return 1; }
  [ -f "$_tmp/config/printer.cfg" ] || { rm -rf "$_tmp"; die "Backup has no config/printer.cfg"; }
  _svc S56moonraker_service stop
  _svc S55klipper_service stop
  for _d in config database; do
    if [ -d "$_tmp/$_d" ]; then
      rm -rf "$PRINTER_DATA/$_d.hs-old"
      [ -d "$PRINTER_DATA/$_d" ] && mv "$PRINTER_DATA/$_d" "$PRINTER_DATA/$_d.hs-old"
      mv "$_tmp/$_d" "$PRINTER_DATA/$_d"
    fi
  done
  # keep the backups folder that lived in the old config
  [ -d "$PRINTER_DATA/config.hs-old/helper-backups" ] && mv "$PRINTER_DATA/config.hs-old/helper-backups" "$CONFIG_DIR/" 2>/dev/null
  rm -rf "$_tmp"
  _svc S55klipper_service start
  _svc S56moonraker_service start
  _res=$(klippy_state 90)
  if [ "$(printf '%s' "$_res" | cut -f1)" = ready ]; then
    rm -rf "$PRINTER_DATA/config.hs-old" "$PRINTER_DATA/database.hs-old"
    ok "Restored $1"
  else
    err "Klipper not ready after restore: $(printf '%s' "$_res" | cut -f2)"
    err "The previous files are in $PRINTER_DATA/config.hs-old and database.hs-old"
    return 1
  fi
}

# --------------------------------------------------------------- snapshot ---
# snapshot: everything needed to rebuild after a factory reset / firmware update
cmd_snapshot() {
  mkdir -p "$HS_SNAPSHOTS"
  _fw=$(firmware_version)
  _name="snapshot-fw${_fw:-unknown}-$(date +%Y%m%d-%H%M%S)"
  _tmp="$USR_DATA/.hs-$_name"; rm -rf "$_tmp"; mkdir -p "$_tmp"
  {
    echo "firmware=$_fw"
    echo "model=$(printer_model)"
    echo "helper=$(helper_version)"
    echo "date=$(date)"
  } > "$_tmp/info.txt"
  state_list > "$_tmp/features.list"
  for _x in $FEATURES; do is_installed "$_x" && echo "$_x"; done > "$_tmp/features.detected"
  find /overlay/upper \( -type f -o -type l \) 2>/dev/null | sort > "$_tmp/overlay-files.txt"
  cp -p "$USR_DATA/creality/userdata/config/system_version.json" "$_tmp/" 2>/dev/null
  _items="config"
  [ -d "$PRINTER_DATA/database" ] && _items="$_items database"
  # shellcheck disable=SC2086
  tar -C "$PRINTER_DATA" -cf "$_tmp/printer_data.tar" --exclude=config/helper-backups $_items 2>>"$HS_LOG"
  tar -C "$USR_DATA" -czf "$HS_SNAPSHOTS/$_name.tar.gz" ".hs-$_name" && rm -rf "$_tmp"
  ok "Snapshot: $HS_SNAPSHOTS/$_name.tar.gz"
  warn "A factory reset deletes /usr/data - copy this file to your PC first."
  echo "$HS_SNAPSHOTS/$_name.tar.gz"
}

# reinstall-all [--from snapshot.tar.gz|features.list]
cmd_reinstall_all() {
  _list=""
  case "$1" in
    *.tar.gz)
      _t="$USR_DATA/.hs-ra"; rm -rf "$_t"; mkdir -p "$_t"
      tar -C "$_t" -xzf "$1" 2>/dev/null
      _list=$(cat "$_t"/.hs-snapshot-*/features.detected 2>/dev/null); rm -rf "$_t" ;;
    ?*) [ -f "$1" ] && _list=$(cat "$1") ;;
    *) _list=$(state_list) ;;
  esac
  [ -n "$_list" ] || die "No feature list (use: helper reinstall-all --from <snapshot.tar.gz|features.list>)"
  info "Features to install: $(echo $_list)"
  confirm "Install all of them?" || return 0
  _fail=""
  # install in registry order so dependencies come first
  for _ra in $FEATURES; do
    echo "$_list" | grep -qx "$_ra" || continue
    ASSUME_YES=1 install_feature "$_ra" || _fail="$_fail $_ra"
  done
  [ -z "$_fail" ] && ok "All features installed" || { err "Failed:$_fail"; return 1; }
}

# restore-calibration <snapshot.tar.gz|printer.cfg>
cmd_restore_calibration() {
  [ -f "$1" ] || die "Usage: helper restore-calibration <snapshot.tar.gz | old printer.cfg>"
  _tmp="$USR_DATA/.hs-cal"; rm -rf "$_tmp"; mkdir -p "$_tmp"
  case "$1" in
    *.tar.gz)
      tar -C "$_tmp" -xzf "$1" && tar -C "$_tmp" -xf "$_tmp"/.hs-snapshot-*/printer_data.tar config || { rm -rf "$_tmp"; die "Cannot read snapshot"; }
      _old="$_tmp/config" ;;
    *) mkdir -p "$_tmp/config"; cp "$1" "$_tmp/config/printer.cfg"; _old="$_tmp/config" ;;
  esac
  [ -f "$_old/printer.cfg" ] || { rm -rf "$_tmp"; die "No printer.cfg in $1"; }
  require_not_printing
  info "Calibration values to carry over:"
  _changes=""
  for _o in $CALIBRATION_OPTIONS; do
    _s=${_o%%|*}; _k=${_o#*|}
    _v=$(cfgedit get-option "$_old/printer.cfg" "$_s" "$_k") || continue
    _c=$(cfgedit get-option "$PRINTER_CFG" "$_s" "$_k" 2>/dev/null)
    if [ "$_v" != "$_c" ]; then
      printf '    [%s] %s: %s -> %s\n' "$_s" "$_k" "${_c:-<unset>}" "$_v"
      _changes="$_changes $_o"
    fi
  done
  printf '    SAVE_CONFIG block (input shaper, PID, bed mesh, prtouch):\n'
  cfgedit saveconfig-get "$_old/printer.cfg" | grep '^#\*# \[' | sed 's/^/      /'
  [ -f "$_old/Helper-Script/variables.cfg" ] && echo "    Helper-Script/variables.cfg (saved Z-offset)"
  [ -f "$_old/Helper-Script/KAMP/KAMP_Settings.cfg" ] && [ -d "$HS_CONFIG/KAMP" ] && echo "    KAMP_Settings.cfg"
  confirm "Apply these to the current printer.cfg?" || { rm -rf "$_tmp"; return 0; }
  _bdir=$(cfg_backup restore-calibration)
  _pre=$(klippy_state 0 | cut -f1)
  for _o in $_changes; do
    _s=${_o%%|*}; _k=${_o#*|}
    cfgedit set-option "$PRINTER_CFG" "$_s" "$_k" "$(cfgedit get-option "$_old/printer.cfg" "$_s" "$_k")" || \
      warn "Section [$_s] not found in current printer.cfg, skipped $_k"
  done
  cfgedit saveconfig-restore "$PRINTER_CFG" "$_old/printer.cfg"
  # saved skew profiles live in SAVE_CONFIG but need the [skew_correction] section
  if cfgedit has-section "$_old/printer.cfg" skew_correction; then
    printf '[skew_correction]\n' > "$USR_DATA/.hs-skew.cfg"
    cfgedit ensure-block "$PRINTER_CFG" skew_correction "$USR_DATA/.hs-skew.cfg"
    rm -f "$USR_DATA/.hs-skew.cfg"
  fi
  if [ -f "$_old/Helper-Script/variables.cfg" ]; then mkdir -p "$HS_CONFIG"; cp "$_old/Helper-Script/variables.cfg" "$HS_CONFIG/"; fi
  if [ -f "$_old/Helper-Script/KAMP/KAMP_Settings.cfg" ] && [ -d "$HS_CONFIG/KAMP" ]; then
    cp "$_old/Helper-Script/KAMP/KAMP_Settings.cfg" "$HS_CONFIG/KAMP/KAMP_Settings.cfg"
  fi
  rm -rf "$_tmp"
  if _verify_klipper "$_pre"; then
    ok "Calibration restored"
  else
    cfg_restore "$_bdir"; restart_klipper_svc
    err "Klipper rejected the restored calibration; previous config put back ($_bdir)"
    return 1
  fi
}

# restore-database <snapshot.tar.gz | backup-*.tar.gz>: Moonraker DB only
# (Mainsail settings, macros layout, print history). Configs are untouched.
cmd_restore_database() {
  [ -f "$1" ] || die "Usage: helper restore-database <snapshot.tar.gz | backup-*.tar.gz>"
  [ -x "$INITD/S56moonraker_service" ] || die "Install Moonraker first"
  _tmp="$USR_DATA/.hs-db"; rm -rf "$_tmp"; mkdir -p "$_tmp"
  tar -C "$_tmp" -xzf "$1" 2>>"$HS_LOG" || { rm -rf "$_tmp"; die "Cannot read $1"; }
  if ls "$_tmp"/.hs-snapshot-*/printer_data.tar >/dev/null 2>&1; then
    tar -C "$_tmp" -xf "$_tmp"/.hs-snapshot-*/printer_data.tar database 2>>"$HS_LOG"
  fi
  [ -d "$_tmp/database" ] || { rm -rf "$_tmp"; die "No Moonraker database in $1"; }
  confirm "Replace the Moonraker database with the one from $1?" || { rm -rf "$_tmp"; return 0; }
  _svc S56moonraker_service stop
  rm -rf "$PRINTER_DATA/database.hs-old"
  [ -d "$PRINTER_DATA/database" ] && mv "$PRINTER_DATA/database" "$PRINTER_DATA/database.hs-old"
  mv "$_tmp/database" "$PRINTER_DATA/database"
  rm -rf "$_tmp"
  _svc S56moonraker_service start
  if wait_moonraker 90; then
    rm -rf "$PRINTER_DATA/database.hs-old"; ok "Moonraker database restored"
  else
    err "Moonraker did not start; putting the previous database back"
    _svc S56moonraker_service stop
    rm -rf "$PRINTER_DATA/database"; mv "$PRINTER_DATA/database.hs-old" "$PRINTER_DATA/database"
    _svc S56moonraker_service start; return 1
  fi
}

# ------------------------------------------------------------------ health ---
_mark() { if [ "$1" = 0 ]; then printf '%s' "${C_OK}ok${C_OFF}"; else printf '%s' "${C_ERR}$2${C_OFF}"; fi; }

cmd_health() {
  echo "${C_HI}K1 Helper Script health check${C_OFF}"
  printf '  Model / firmware   : %s / %s\n' "$(printer_model)" "$(firmware_version)"
  printf '  Helper             : %s\n' "$(helper_version)"
  printf '  IP                 : %s\n' "$(ip_address)"
  _k=$(klippy_state 0); printf '  Klipper            : %s %s\n' "$(printf '%s' "$_k" | cut -f1)" "$(printf '%s' "$_k" | cut -f2 | cut -c1-60)"
  "$CURL" -fs -o /dev/null --max-time 3 http://127.0.0.1:7125/server/info; _r=$?
  printf '  Moonraker :7125    : %s\n' "$(_mark $_r down)"
  if [ -d "$USR_DATA/moonraker/moonraker" ]; then
    _h=$(git -C "$USR_DATA/moonraker/moonraker" rev-parse HEAD 2>/dev/null)
    [ "$_h" = "$MOONRAKER_COMMIT" ]; _r=$?
    printf '  Moonraker version  : %s %s\n' "$(printf '%.8s' "$_h")" "$(_mark $_r "NOT the pinned $(printf '%.8s' "$MOONRAKER_COMMIT")")"
    [ "$(git -C "$USR_DATA/moonraker/moonraker" rev-parse --abbrev-ref HEAD 2>/dev/null)" != HEAD ]; _r=$?
    printf '  Moonraker branch   : %s\n' "$(_mark $_r 'detached (reinstall: helper -f install moonraker)')"
  fi
  if [ -f "$USR_DATA/mainsail/index.html" ]; then
    f_mainsail_readable; _r=$?
    printf '  Mainsail           : %s %s\n' "$(f_mainsail_version)" "$(_mark $_r 'NOT readable by nginx (403) - reinstall: helper -f install mainsail')"
  fi
  netstat -ltn 2>/dev/null | grep -q ':8080 '; _r=$?
  printf '  Camera :8080       : %s\n' "$(_mark $_r 'no stream')"
  _ma=$(sed -n 's/MemAvailable: *\([0-9]*\).*/\1/p' /proc/meminfo); _mt=$(sed -n 's/MemTotal: *\([0-9]*\).*/\1/p' /proc/meminfo)
  printf '  Memory available   : %s MB of %s MB\n' "$((_ma / 1024))" "$((_mt / 1024))"
  printf '  /usr/data          : %s\n' "$(df -h "$USR_DATA" | awk 'NR==2 {print $3 " used, " $4 " free"}')"
  printf '  Logs               : %s\n' "$(du -sh "$PRINTER_DATA/logs" 2>/dev/null | cut -f1)"
  _tc=$(grep -c 'Timer too close' "$PRINTER_DATA/logs/klippy.log" 2>/dev/null); printf '  Timer too close    : %s\n' "${_tc:-0}"
  _rt=$(grep 'Stats' "$PRINTER_DATA/logs/klippy.log" 2>/dev/null | tail -n 1 | sed -n 's/.* mcu: .*bytes_retransmit=\([0-9]*\).*/\1/p')
  printf '  MCU retransmits    : %s\n' "${_rt:-n/a}"
  _sv=$(git config --global http.sslverify 2>/dev/null)
  [ "$_sv" != false ]; _r=$?
  printf '  git TLS checks     : %s\n' "$(_mark $_r 'DISABLED (run: git config --global --unset http.sslverify)')"
  echo "  Features:"
  feature_status
}

# ------------------------------------------------------------------ update ---
helper_version() {
  _v=$(git -C "$HELPER_SCRIPT_FOLDER" describe --tags --always --dirty 2>/dev/null)
  _b=$(git -C "$HELPER_SCRIPT_FOLDER" rev-parse --abbrev-ref HEAD 2>/dev/null)
  echo "${_v:-unknown} (${_b:-?})"
}

cmd_update() {
  cd "$HELPER_SCRIPT_FOLDER" || return 1
  if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
    die "Local changes in $HELPER_SCRIPT_FOLDER - commit or discard them first (git status)"
  fi
  _b=$(git rev-parse --abbrev-ref HEAD)
  run "Fetch updates" git fetch --tags origin "$_b" || return 1
  _new=$(git rev-list --count "HEAD..origin/$_b")
  [ "$_new" = 0 ] && { ok "Already up to date ($(helper_version))"; return 0; }
  git log --oneline "HEAD..origin/$_b"
  confirm "Apply $_new update(s)?" || return 0
  run "Update" git merge --ff-only "origin/$_b" || die "Cannot fast-forward (history diverged). Nothing was changed."
  chmod 755 "$HELPER_SCRIPT_FOLDER/helper.sh"
  ok "Updated to $(helper_version). Installed features use the new files right away; restart Klipper to load macro changes."
}

# -------------------------------------------------------------- misc tools ---
cmd_restart() {
  case "$1" in
    klipper) restart_klipper_svc; klippy_state 60 ;;
    moonraker) restart_moonraker ;;
    nginx) restart_nginx ;;
    camera) if [ -x "$INITD/S59internal_camera" ]; then "$INITD/S59internal_camera" restart; else echo "Internal camera service not installed"; fi ;;
    *) die "Usage: helper restart klipper|moonraker|nginx|camera" ;;
  esac
}

cmd_logs_clean() {
  _before=$(du -sh "$PRINTER_DATA/logs" 2>/dev/null | cut -f1)
  rm -f "$PRINTER_DATA"/logs/*.log.20* "$PRINTER_DATA"/logs/*.log.[0-9]* 2>/dev/null
  rm -f "$USR_DATA"/creality/userdata/log/*.gz 2>/dev/null
  ok "Rotated logs removed ($_before -> $(du -sh "$PRINTER_DATA/logs" 2>/dev/null | cut -f1)); current logs kept"
}

cmd_factory_reset() {
  require_not_printing
  warn "Factory reset deletes EVERYTHING in /usr/data except Wi-Fi and Creality's device data:"
  warn "configs, calibration, gcodes, Moonraker, Mainsail, this helper and its snapshots."
  warn "Make a snapshot and copy it to your PC first (helper snapshot)."
  if [ "$ASSUME_YES" != 1 ]; then
    printf '%s' "Type RESET to continue: "; read -r _a; [ "$_a" = RESET ] || { info "Cancelled"; return 0; }
  fi
  cp "$HS_FILES/services/S58factoryreset" /tmp/hs-factoryreset && sh /tmp/hs-factoryreset reset
}
