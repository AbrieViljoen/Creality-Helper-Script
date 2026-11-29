#!/bin/sh
# K1 Helper Script - core library (paths, logging, prompts, services, safety).
# POSIX sh / BusyBox ash. Sourced by helper.sh; never executed directly.

# ---------------------------------------------------------------- paths ---
USR_DATA="/usr/data"
INITD="/etc/init.d"
PRINTER_DATA="$USR_DATA/printer_data"
CONFIG_DIR="$PRINTER_DATA/config"
PRINTER_CFG="$CONFIG_DIR/printer.cfg"
MACROS_CFG="$CONFIG_DIR/gcode_macro.cfg"
MOONRAKER_CFG="$CONFIG_DIR/moonraker.conf"
HS_CONFIG="$CONFIG_DIR/Helper-Script"
HS_FILES="$HELPER_SCRIPT_FOLDER/files"
HS_LIB="$HELPER_SCRIPT_FOLDER/lib"
HS_DATA="$USR_DATA/helper-script-backup"
HS_STATE="$HS_DATA/state"
HS_FEATURES_FILE="$HS_STATE/features"
HS_CFG_BACKUPS="$HS_DATA/config-backups"
HS_SNAPSHOTS="$HS_DATA/snapshots"
HS_LOG="$USR_DATA/helper-script.log"
KLIPPER_DIR="/usr/share/klipper"
KLIPPER_EXTRAS="$KLIPPER_DIR/klippy/extras"
KLIPPY_PY="/usr/share/klippy-env/bin/python"
CURL="${HS_CURL:-$HS_FILES/fixes/curl}"

# ---------------------------------------------------------------- colours ---
if [ -t 1 ]; then
  C_OFF=$(printf '\033[m'); C_DIM=$(printf '\033[36m'); C_HI=$(printf '\033[1;36m')
  C_WARN=$(printf '\033[1;33m'); C_OK=$(printf '\033[01;32m'); C_ERR=$(printf '\033[01;31m')
else
  C_OFF=""; C_DIM=""; C_HI=""; C_WARN=""; C_OK=""; C_ERR=""
fi

ASSUME_YES=${ASSUME_YES:-0}

# ---------------------------------------------------------------- logging ---
_ts() { date '+%Y-%m-%d %H:%M:%S'; }
log()   { printf '%s %s\n' "$(_ts)" "$*" >> "$HS_LOG" 2>/dev/null; }
info()  { printf '%s\n' "${C_DIM}• $*${C_OFF}"; log "INFO  $*"; }
ok()    { printf '%s\n' "${C_OK}✓ $*${C_OFF}"; log "OK    $*"; }
warn()  { printf '%s\n' "${C_WARN}! $*${C_OFF}" >&2; log "WARN  $*"; }
err()   { printf '%s\n' "${C_ERR}✗ $*${C_OFF}" >&2; log "ERROR $*"; }
die()   { err "$*"; exit 1; }

# Run a command, logging its output. Shows the log tail on failure.
# usage: run "description" cmd args...
run() {
  local _desc _rc
  _desc=$1; shift
  log "RUN   $_desc: $*"
  "$@" >> "$HS_LOG" 2>&1
  _rc=$?
  [ $_rc -eq 0 ] && return 0
  err "$_desc failed (exit $_rc). Last log lines:"
  tail -n 15 "$HS_LOG" | sed 's/^/    /' >&2
  return $_rc
}

# ---------------------------------------------------------------- prompts ---
# confirm "question" -> 0 for yes. Honours ASSUME_YES=1 (CLI -y).
confirm() {
  local _ans
  [ "$ASSUME_YES" = 1 ] && return 0
  while :; do
    printf '%s' "${C_WARN}? $1 [y/n]: ${C_OFF}"
    read -r _ans || return 1
    case "$_ans" in
      y|Y|yes) return 0 ;;
      n|N|no) return 1 ;;
    esac
  done
}

# ---------------------------------------------------------------- system ---
# Firmware version from Creality's system_version.json, e.g. 1.3.5.22
firmware_version() {
  sed -n 's/.*"sys_version" *: *"\([0-9.]*\)".*/\1/p' \
    "$USR_DATA/creality/userdata/config/system_version.json" 2>/dev/null | head -n 1
}

# version_ge A B -> true if dotted version A >= B
version_ge() {
  [ "$(printf '%s\n%s\n' "$2" "$1" | sort -t. -k1,1n -k2,2n -k3,3n -k4,4n | head -n 1)" = "$2" ]
}

printer_model() { /usr/bin/get_sn_mac.sh model 2>/dev/null; }

is_k1_series() {
  printer_model | grep -qi 'K1' && return 0
  [ -f "$USR_DATA/creality/userdata/config/system_version.json" ] && \
    grep -q 'CR4CU220812' "$USR_DATA/creality/userdata/config/system_version.json"
}

ip_address() {
  local _if _ip
  for _if in eth0 wlan0; do
    _ip=$(ip -4 addr show "$_if" 2>/dev/null | sed -n 's/.*inet \([0-9.]*\).*/\1/p' | head -n 1)
    [ -n "$_ip" ] && { echo "$_ip"; return 0; }
  done
  echo "printer-ip"
}

cfgedit() { "$KLIPPY_PY" "$HS_LIB/cfgedit.py" "$@"; }

# ---------------------------------------------------------------- services ---
_svc() { [ -x "$INITD/$1" ] && "$INITD/$1" "$2" >> "$HS_LOG" 2>&1; return 0; }
restart_nginx()     { _svc S50nginx restart; }
restart_moonraker() { _svc S56moonraker_service stop; _wait_pid_gone /var/run/moonraker.pid 15; _svc S56moonraker_service start; }
restart_klipper_svc() { _svc S55klipper_service restart; }

_wait_pid_gone() {
  local _i=0
  while [ -f "$1" ] && kill -0 "$(cat "$1" 2>/dev/null)" 2>/dev/null && [ $_i -lt "$2" ]; do
    sleep 1; _i=$((_i + 1))
  done
}

# klippy_state [wait_seconds] -> prints "state<TAB>message", 0 if ready
klippy_state() { cfgedit klippy-state "${1:-0}"; }

# Refuse to touch the printer while it is printing.
require_not_printing() {
  if _st=$(cfgedit klippy-printing 2>/dev/null); then
    die "The printer is $_st. Finish or cancel the print first."
  fi
}

# ---------------------------------------------------------------- backups ---
# cfg_backup <label> -> backs up user configs; prints the backup dir.
cfg_backup() {
  local _dir _f _old
  _dir="$HS_CFG_BACKUPS/$(date +%Y%m%d-%H%M%S)-$1"
  mkdir -p "$_dir" || return 1
  for _f in printer.cfg gcode_macro.cfg printer_params.cfg moonraker.conf; do
    [ -f "$CONFIG_DIR/$_f" ] && cp -p "$CONFIG_DIR/$_f" "$_dir/"
  done
  [ -d "$HS_CONFIG" ] && tar -C "$CONFIG_DIR" -cf "$_dir/Helper-Script.tar" Helper-Script 2>/dev/null
  # keep the 25 most recent backups
  ls -1d "$HS_CFG_BACKUPS"/*/ 2>/dev/null | sort | \
    awk '{a[NR]=$0} END {for (i = 1; i <= NR - 25; i++) print a[i]}' | \
    while read -r _old; do rm -rf "$_old"; done
  echo "$_dir"
}

cfg_restore() {
  local _f
  [ -d "$1" ] || return 1
  for _f in printer.cfg gcode_macro.cfg printer_params.cfg moonraker.conf; do
    [ -f "$1/$_f" ] && cp -p "$1/$_f" "$CONFIG_DIR/$_f"
  done
  if [ -f "$1/Helper-Script.tar" ]; then
    rm -rf "$HS_CONFIG" && tar -C "$CONFIG_DIR" -xf "$1/Helper-Script.tar"
  fi
  log "RESTORED configs from $1"
}

# ---------------------------------------------------------------- state ---
state_add()    { mkdir -p "$HS_STATE"; grep -qx "$1" "$HS_FEATURES_FILE" 2>/dev/null || echo "$1" >> "$HS_FEATURES_FILE"; }
state_remove() { [ -f "$HS_FEATURES_FILE" ] && sed -i "/^$1\$/d" "$HS_FEATURES_FILE"; return 0; }
state_list()   { [ -f "$HS_FEATURES_FILE" ] && cat "$HS_FEATURES_FILE"; return 0; }

# ---------------------------------------------------------------- downloads ---
# fetch_verified <url> <sha256> <dest>: download to a temp file, verify, move.
fetch_verified() {
  local _dl _got
  _dl="$USR_DATA/.hs-dl.$$"
  rm -f "$_dl"
  if ! run "Download $1" "$CURL" -fsSL --retry 3 --connect-timeout 20 -o "$_dl" "$1"; then
    rm -f "$_dl"; return 1
  fi
  _got=$(sha256sum "$_dl" | cut -d' ' -f1)
  if [ "$_got" != "$2" ]; then
    rm -f "$_dl"
    err "Checksum mismatch for $1 (got $_got)"
    return 1
  fi
  mv "$_dl" "$3"
}

# ---------------------------------------------------------------- linking ---
# link_cfg <asset under files/> <name under Helper-Script/>
link_cfg() {
  mkdir -p "$(dirname "$HS_CONFIG/$2")"
  ln -sf "$HS_FILES/$1" "$HS_CONFIG/$2"
}

# Remove Helper-Script dir if it became empty
tidy_hs_config() { [ -d "$HS_CONFIG" ] && rmdir "$HS_CONFIG" 2>/dev/null; return 0; }
