#!/bin/sh
# K1 Helper Script - hardened fork of Guilouz's Creality Helper Script for the
# Creality K1 series (K1, K1C, K1 Max). Run without arguments for the menu,
# or "helper help" for the command line.

# The K1's root shell has umask 077; files we create must be readable by
# nginx (www-data) and other services.
umask 022

HELPER_SCRIPT_FOLDER="$(dirname "$(readlink -f "$0")")"
export HELPER_SCRIPT_FOLDER

. "$HELPER_SCRIPT_FOLDER/lib/common.sh"
. "$HELPER_SCRIPT_FOLDER/lib/versions.sh"
. "$HELPER_SCRIPT_FOLDER/lib/engine.sh"
. "$HELPER_SCRIPT_FOLDER/lib/tools.sh"

usage() {
  cat <<EOF
K1 Helper Script $(helper_version)

Usage: helper [-y] <command> [args]

  status                      features and their state
  health                      services, versions, memory, logs, warnings
  install <feature...>        install features (dependencies come first)
  remove <feature...>         remove features
  reinstall-all [--from F]    install a saved feature set (snapshot or list)
  backup [--quiet]            config + Moonraker DB -> config/helper-backups
  restore-backup <file>       restore such a backup
  snapshot                    full pre-update snapshot (features, configs, DB)
  restore-calibration <file>  carry calibration over from a snapshot/printer.cfg
  restore-database <file>     Moonraker DB (Mainsail settings, history) from snapshot/backup
  restart <service>           klipper | moonraker | nginx | camera
  logs-clean                  delete rotated logs
  update                      update this helper (fast-forward only)
  factory-reset               wipe /usr/data (asks you to type RESET)
  help                        this text

  -y   answer yes to all questions (non-interactive)

Features: $(echo $FEATURES)
EOF
}

preflight() {
  [ "$(id -u)" = 0 ] || die "Run as root"
  [ -x "$KLIPPY_PY" ] || die "Klipper's Python ($KLIPPY_PY) not found - is this a Creality K1?"
  is_k1_series || die "This fork supports the Creality K1 series only"
  mkdir -p "$HS_DATA" 2>/dev/null
  if [ "$HELPER_SCRIPT_FOLDER" != "/usr/data/helper-script" ]; then
    warn "Expected at /usr/data/helper-script (macros reference that path); running from $HELPER_SCRIPT_FOLDER"
  fi
  _fw=$(firmware_version)
  case " $TESTED_FIRMWARE " in
    *" $_fw "*) : ;;
    *) warn "Firmware $_fw has not been tested with this helper (tested: $TESTED_FIRMWARE)" ;;
  esac
  [ -L /usr/bin/helper ] || ln -sf "$HELPER_SCRIPT_FOLDER/helper.sh" /usr/bin/helper 2>/dev/null
  chmod 755 "$HELPER_SCRIPT_FOLDER/helper.sh" "$CURL" 2>/dev/null
}

# --------------------------------------------------------------------- menu ---
pause() { printf '%s' "${C_DIM}Press Enter...${C_OFF}"; read -r _x; }

pick_features() {
  # $1 = install|remove ; prints numbered list, returns chosen ids
  _i=0
  for _x in $FEATURES; do
    _i=$((_i + 1))
    if is_installed "$_x"; then _s="${C_OK}[installed]${C_OFF}"; else _s="           "; fi
    printf ' %2d) %s %s\n' "$_i" "$_s" "$(meta TITLE "$_x")" >&2
  done
  printf '%s' "Numbers to $1 (e.g. '3 5 7'), Enter to go back: " >&2
  read -r _sel
  for _n in $_sel; do
    _j=0
    for _x in $FEATURES; do _j=$((_j + 1)); [ "$_j" = "$_n" ] && printf '%s ' "$_x"; done
  done
}

menu() {
  while :; do
    clear 2>/dev/null
    echo "${C_HI}K1 Helper Script${C_OFF}  $(helper_version)   fw $(firmware_version)   $(ip_address)"
    echo
    echo "  1) Status and health check"
    echo "  2) Install features"
    echo "  3) Remove features"
    echo "  4) Backup config + database"
    echo "  5) Snapshot before a firmware update"
    echo "  6) Reinstall saved feature set"
    echo "  7) Restore calibration from snapshot"
    echo "  8) Restart a service"
    echo "  9) Clean old logs"
    echo " 10) Update helper"
    echo " 11) Factory reset"
    echo "  q) Quit"
    printf '%s' "Choice: "
    read -r _c || exit 0
    case "$_c" in
      1) cmd_health; pause ;;
      2) _ids=$(pick_features install); for _f in $_ids; do install_feature "$_f"; done; [ -n "$_ids" ] && pause ;;
      3) _ids=$(pick_features remove); for _f in $_ids; do remove_feature "$_f"; done; [ -n "$_ids" ] && pause ;;
      4) cmd_backup; pause ;;
      5) cmd_snapshot >/dev/null; pause ;;
      6) printf 'Snapshot or list file (Enter = saved list): '; read -r _p; cmd_reinstall_all "$_p"; pause ;;
      7) printf 'Snapshot .tar.gz or old printer.cfg: '; read -r _p; cmd_restore_calibration "$_p"; pause ;;
      8) printf 'klipper / moonraker / nginx / camera: '; read -r _p; cmd_restart "$_p"; pause ;;
      9) cmd_logs_clean; pause ;;
      10) cmd_update; pause ;;
      11) cmd_factory_reset; pause ;;
      q|Q) exit 0 ;;
    esac
  done
}

# ---------------------------------------------------------------------- main ---
while [ $# -gt 0 ]; do
  case "$1" in
    -y|--yes) ASSUME_YES=1; shift ;;
    -f|--force) FORCE=1; shift ;;
    *) break ;;
  esac
done
export ASSUME_YES FORCE

preflight
log "==== helper $* (v$(helper_version), fw $(firmware_version))"

[ $# -eq 0 ] && { [ -t 0 ] && menu; usage; exit 0; }

_cmd=$1; shift
case "$_cmd" in
  status) feature_status ;;
  health) cmd_health ;;
  install) [ $# -gt 0 ] || die "Usage: helper install <feature...>"
    _rc=0; for _f in "$@"; do install_feature "$_f" || _rc=1; done; exit $_rc ;;
  remove) [ $# -gt 0 ] || die "Usage: helper remove <feature...>"
    _rc=0; for _f in "$@"; do remove_feature "$_f" || _rc=1; done; exit $_rc ;;
  reinstall-all) [ "$1" = "--from" ] && shift; cmd_reinstall_all "$1" ;;
  backup) [ "$1" = "--quiet" ] && ASSUME_YES=1; cmd_backup ;;
  restore-backup) cmd_restore_backup "$1" ;;
  snapshot) cmd_snapshot ;;
  restore-calibration) cmd_restore_calibration "$1" ;;
  restore-database) cmd_restore_database "$1" ;;
  restart) cmd_restart "$1" ;;
  logs-clean) cmd_logs_clean ;;
  update) cmd_update ;;
  factory-reset) cmd_factory_reset ;;
  version) helper_version ;;
  help|-h|--help) usage ;;
  *) usage; exit 1 ;;
esac
