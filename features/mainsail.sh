#!/bin/sh
# Mainsail web interface (pinned release, verified by sha256)

F_TITLE_mainsail="Mainsail (port 4409)"
F_DESC_mainsail="Mainsail web interface ${MAINSAIL_VERSION}"
F_GROUP_mainsail="essentials"
F_DEPS_mainsail="moonraker"
F_KLIPPER_mainsail=0

MAINSAIL_DIR="$USR_DATA/mainsail"

f_mainsail_installed() { [ -f "$MAINSAIL_DIR/index.html" ]; }

# Health check helper: can nginx (www-data) read Mainsail?
f_mainsail_readable() { [ "$(stat -c %a "$MAINSAIL_DIR" 2>/dev/null | cut -c3)" -ge 5 ] 2>/dev/null; }

f_mainsail_version() {
  sed -n 's/.*"version" *: *"\([^"]*\)".*/\1/p' "$MAINSAIL_DIR/release_info.json" 2>/dev/null
}

f_mainsail_install() {
  _tmp="$USR_DATA/.hs-mainsail"
  rm -rf "$_tmp"; mkdir -p "$_tmp/new"
  fetch_verified "$MAINSAIL_URL" "$MAINSAIL_SHA256" "$_tmp/mainsail.zip"
  run "Unpack Mainsail" unzip -q -o "$_tmp/mainsail.zip" -d "$_tmp/new"
  [ -f "$_tmp/new/index.html" ] || { err "Mainsail archive has no index.html"; return 1; }
  rm -rf "$MAINSAIL_DIR.old"
  [ -d "$MAINSAIL_DIR" ] && mv "$MAINSAIL_DIR" "$MAINSAIL_DIR.old"
  mv "$_tmp/new" "$MAINSAIL_DIR"
  chmod -R a+rX "$MAINSAIL_DIR"   # nginx runs as www-data
  rm -rf "$_tmp" "$MAINSAIL_DIR.old"
  cfgedit ensure-block "$MOONRAKER_CFG" "update_manager mainsail" "$HS_FILES/moonraker/um-mainsail.cfg"
  restart_nginx
  restart_moonraker
  info "Mainsail: http://$(ip_address):4409"
}

f_mainsail_remove() {
  rm -rf "$MAINSAIL_DIR"
  [ -f "$MOONRAKER_CFG" ] && cfgedit remove-section "$MOONRAKER_CFG" "update_manager mainsail"
  restart_nginx
  restart_moonraker
  return 0
}
