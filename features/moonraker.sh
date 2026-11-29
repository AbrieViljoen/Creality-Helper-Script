#!/bin/sh
# Moonraker + Nginx (API server and web server for Mainsail)

F_TITLE_moonraker="Moonraker and Nginx"
F_DESC_moonraker="API server for Mainsail/slicers, plus the Nginx web server"
F_GROUP_moonraker="essentials"
F_DEPS_moonraker=""
F_KLIPPER_moonraker=0

MOONRAKER_DIR="$USR_DATA/moonraker"
NGINX_DIR="$USR_DATA/nginx"

f_moonraker_installed() {
  [ -f "$MOONRAKER_DIR/moonraker/moonraker/moonraker.py" ] && \
  [ -x "$NGINX_DIR/sbin/nginx" ] && [ -x "$INITD/S56moonraker_service" ] && [ -x "$INITD/S50nginx" ]
}

# LAN of the printer in CIDR form, e.g. 192.168.10.0/24
lan_cidr() {
  for _if in eth0 wlan0; do
    _c=$(ip -4 addr show "$_if" 2>/dev/null | sed -n 's/.*inet \([0-9.]*\/[0-9]*\).*/\1/p' | head -n 1)
    if [ -n "$_c" ]; then
      "$KLIPPY_PY" -c "import ipaddress,sys; print(ipaddress.ip_interface(sys.argv[1]).network)" "$_c"
      return 0
    fi
  done
  echo "192.168.0.0/16"
}

render_moonraker_conf() {
  _origin=$(git -C "$HELPER_SCRIPT_FOLDER" remote get-url origin 2>/dev/null || echo "https://github.com/AbrieViljoen/Creality-Helper-Script.git")
  _branch=$(git -C "$HELPER_SCRIPT_FOLDER" rev-parse --abbrev-ref HEAD 2>/dev/null || echo k1-stable)
  sed -e "s|#HS-AUTO-LAN|$(lan_cidr)|" \
      -e "s|#HS-AUTO-PATH|$HELPER_SCRIPT_FOLDER|" \
      -e "s|#HS-AUTO-ORIGIN|$_origin|" \
      -e "s|#HS-AUTO-BRANCH|$_branch|" \
      "$HS_FILES/moonraker/moonraker.conf" > "$MOONRAKER_CFG.hs-new"
  mv "$MOONRAKER_CFG.hs-new" "$MOONRAKER_CFG"
}

wait_moonraker() {
  _i=0
  while [ $_i -lt "${1:-60}" ]; do
    "$CURL" -fs -o /dev/null --max-time 2 http://127.0.0.1:7125/server/info && return 0
    sleep 2; _i=$((_i + 2))
  done
  return 1
}

f_moonraker_install() {
  [ -x "$INITD/S56moonraker_service" ] && "$INITD/S56moonraker_service" stop >/dev/null 2>&1
  [ -x "$INITD/S50nginx" ] && "$INITD/S50nginx" stop >/dev/null 2>&1
  rm -rf "$MOONRAKER_DIR" "$NGINX_DIR"
  info "Extracting Moonraker (pinned $(printf '%.8s' "$MOONRAKER_COMMIT"))..."
  run "Extract Moonraker" tar -xzf "$HS_FILES/moonraker/moonraker.tar.gz" -C "$USR_DATA"
  run "Extract Nginx" tar -xzf "$HS_FILES/moonraker/nginx.tar.gz" -C "$USR_DATA"
  if ! git -C "$MOONRAKER_DIR/moonraker" cat-file -e "$MOONRAKER_COMMIT^{commit}" 2>/dev/null || \
     ! git -C "$MOONRAKER_DIR/moonraker" rev-parse -q --verify refs/remotes/origin/master >/dev/null; then
    run "Fetch pinned Moonraker" git -C "$MOONRAKER_DIR/moonraker" fetch -q origin master
  fi
  # Keep the pinned commit on branch master (a bare commit checkout shows as
  # "detached" in Mainsail's update manager); pinned_commit stops updates.
  run "Check out pinned Moonraker" git -C "$MOONRAKER_DIR/moonraker" checkout -q -B master "$MOONRAKER_COMMIT"
  run "Track origin/master" git -C "$MOONRAKER_DIR/moonraker" branch -q -u origin/master master
  cp "$HS_FILES/moonraker/nginx.conf" "$NGINX_DIR/nginx/nginx.conf"
  for _s in S50nginx S56moonraker_service; do
    cp "$HS_FILES/services/$_s" "$INITD/$_s"; chmod 755 "$INITD/$_s"
  done
  mkdir -p "$CONFIG_DIR"
  render_moonraker_conf
  printf 'klipper_mcu\ninternal_camera\nnginx\n' > "$PRINTER_DATA/moonraker.asvc"
  info "Installing service shims (supervisorctl, sudo, systemctl)..."
  for _b in supervisorctl sudo systemctl; do
    chmod 755 "$HS_FILES/fixes/$_b"
    if [ -e "/usr/bin/$_b" ] && [ ! -L "/usr/bin/$_b" ]; then
      warn "/usr/bin/$_b is a real file, leaving it alone"
    else
      ln -sf "$HS_FILES/fixes/$_b" "/usr/bin/$_b"
    fi
  done
  chmod 755 "$CURL"
  "$INITD/S50nginx" start >> "$HS_LOG" 2>&1
  "$INITD/S56moonraker_service" start >> "$HS_LOG" 2>&1
  info "Waiting for Moonraker..."
  wait_moonraker 90 || { err "Moonraker did not start (see $PRINTER_DATA/logs/moonraker.log)"; return 1; }
}

f_moonraker_remove() {
  [ -x "$INITD/S56moonraker_service" ] && "$INITD/S56moonraker_service" stop >/dev/null 2>&1
  [ -x "$INITD/S50nginx" ] && "$INITD/S50nginx" stop >/dev/null 2>&1
  rm -f "$INITD/S50nginx" "$INITD/S56moonraker_service"
  rm -f "$MOONRAKER_CFG" "$CONFIG_DIR/.moonraker.conf.bkp" "$PRINTER_DATA/.moonraker.uuid" "$PRINTER_DATA/moonraker.asvc"
  rm -rf "$PRINTER_DATA/comms" "$NGINX_DIR" "$MOONRAKER_DIR"
  for _b in supervisorctl sudo systemctl; do
    [ -L "/usr/bin/$_b" ] && rm -f "/usr/bin/$_b"
  done
  return 0
}
