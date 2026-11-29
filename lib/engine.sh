#!/bin/sh
# K1 Helper Script - feature engine.
#
# Each features/<id>.sh defines:
#   F_TITLE_<id>  F_DESC_<id>  F_GROUP_<id>  F_DEPS_<id> (space separated ids)
#   F_KLIPPER_<id>=1  if Klipper must restart (and is verified) after changes
#   f_<id>_installed  -> 0 if installed
#   f_<id>_install / f_<id>_remove  (run in a subshell with set -e)
#   f_<id>_supported  (optional) -> prints reason and returns 1 if unsupported
#
# The parent shell never uses set -e; each operation runs in "( set -e; ... )"
# outside of any if/&&/|| context so that set -e is really in effect.

FEATURES="moonraker mainsail web_port80 shell_command kamp m600 save_zoffset \
useful_macros improved_shapers fans_control nozzle_cleaning internal_camera \
camera_settings buzzer screws_tilt calibration"

for _f in "$HELPER_SCRIPT_FOLDER"/features/*.sh; do . "$_f"; done

meta() { eval "printf '%s' \"\${F_$1_$2}\""; }   # meta TITLE id

feature_exists() {
  local _x
  for _x in $FEATURES; do [ "$_x" = "$1" ] && return 0; done
  return 1
}

is_installed() { "f_$1_installed" >/dev/null 2>&1; }

feature_supported() {
  command -v "f_$1_supported" >/dev/null 2>&1 || return 0
  "f_$1_supported"
}

# Installed features that list $1 as dependency
dependents_of() {
  local _x
  for _x in $FEATURES; do
    case " $(meta DEPS "$_x") " in
      *" $1 "*) is_installed "$_x" && printf '%s ' "$_x" ;;
    esac
  done
}

_verify_klipper() {
  local _res _st
  # $1 = state before the change
  info "Restarting Klipper and waiting for it to come back..."
  restart_klipper_svc
  sleep 3
  _res=$(klippy_state 90)
  _st=$(printf '%s' "$_res" | cut -f1)
  if [ "$_st" = ready ]; then
    ok "Klipper is ready"
    return 0
  fi
  if [ "$1" != ready ]; then
    warn "Klipper is '$_st' (it was '$1' before this change, so not rolling back): $(printf '%s' "$_res" | cut -f2)"
    return 0
  fi
  err "Klipper did not become ready: $(printf '%s' "$_res" | cut -f2)"
  return 1
}

_rollback() {
  local _st
  # $1 id  $2 backup dir  $3 op
  warn "Rolling back $(meta TITLE "$1")..."
  if [ "$3" = install ]; then
    ( set +e; "f_$1_remove" ) >> "$HS_LOG" 2>&1
  fi
  cfg_restore "$2"
  if [ "$(meta KLIPPER "$1")" = 1 ]; then
    restart_klipper_svc; sleep 3
    _st=$(klippy_state 90 | cut -f1)
    [ "$_st" = ready ] && ok "Previous configuration restored, Klipper is ready" || \
      err "Klipper is '$_st' after rollback. Check $HS_LOG and $2"
  fi
}

install_feature() {
  local _id _title _why _d _bdir _pre _rc
  _id=$1
  feature_exists "$_id" || { err "Unknown feature '$_id'"; return 1; }
  _title=$(meta TITLE "$_id")
  if is_installed "$_id" && [ "${FORCE:-0}" != 1 ]; then
    ok "$_title is already installed"; state_add "$_id"; return 0
  fi
  if ! _why=$(feature_supported "$_id"); then
    err "$_title is not supported here: $_why"; return 1
  fi
  for _d in $(meta DEPS "$_id"); do
    if ! is_installed "$_d"; then
      info "$_title needs $(meta TITLE "$_d")"
      install_feature "$_d" || { err "Cannot install $_title without $(meta TITLE "$_d")"; return 1; }
    fi
  done
  require_not_printing
  confirm "Install $_title?" || { info "Skipped $_title"; return 0; }
  log "==== install $_id (fw $(firmware_version))"
  _bdir=$(cfg_backup "install-$_id") || { err "Could not back up configs"; return 1; }
  _pre=$(klippy_state 0 | cut -f1)
  info "Installing $_title..."
  ( set -e; "f_${_id}_install" ); _rc=$?
  if [ $_rc -ne 0 ]; then
    err "Installing $_title failed (see $HS_LOG)"
    _rollback "$_id" "$_bdir" install; return 1
  fi
  if [ "$(meta KLIPPER "$_id")" = 1 ] && [ "${DEFER_RESTART:-0}" != 1 ]; then
    _verify_klipper "$_pre" || { _rollback "$_id" "$_bdir" install; return 1; }
  fi
  state_add "$_id"
  ok "$_title installed"
}

remove_feature() {
  local _id _title _deps _bdir _pre _rc
  _id=$1
  feature_exists "$_id" || { err "Unknown feature '$_id'"; return 1; }
  _title=$(meta TITLE "$_id")
  if ! is_installed "$_id"; then
    ok "$_title is not installed"; state_remove "$_id"; return 0
  fi
  _deps=$(dependents_of "$_id")
  if [ -n "$_deps" ]; then
    err "Remove these first, they need $_title: $_deps"; return 1
  fi
  require_not_printing
  confirm "Remove $_title?" || { info "Kept $_title"; return 0; }
  log "==== remove $_id"
  _bdir=$(cfg_backup "remove-$_id") || { err "Could not back up configs"; return 1; }
  _pre=$(klippy_state 0 | cut -f1)
  ( set -e; "f_${_id}_remove" ); _rc=$?
  if [ $_rc -ne 0 ]; then
    err "Removing $_title failed (see $HS_LOG)"
    _rollback "$_id" "$_bdir" remove; return 1
  fi
  if [ "$(meta KLIPPER "$_id")" = 1 ]; then
    _verify_klipper "$_pre" || { _rollback "$_id" "$_bdir" remove; return 1; }
  fi
  state_remove "$_id"
  tidy_hs_config
  ok "$_title removed"
}

# Print feature table: id, status, title
feature_status() {
  local _x _s
  for _x in $FEATURES; do
    if is_installed "$_x"; then _s="${C_OK}installed${C_OFF}"
    elif ! feature_supported "$_x" >/dev/null 2>&1; then _s="${C_DIM}n/a${C_OFF}      "
    else _s="-        "
    fi
    printf '  %-17s %s  %s\n' "$_x" "$_s" "$(meta TITLE "$_x")"
  done
}
