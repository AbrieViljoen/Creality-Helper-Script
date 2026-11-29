#!/bin/sh
# Serve Mainsail on port 80 instead of the Creality web interface

F_TITLE_web_port80="Mainsail on port 80 (replaces Creality web UI)"
F_DESC_web_port80="Serves Mainsail on http://printer/. Disables Creality's web-server, which on 1.3.5.x also closes port 9999 (Creality Print / Cloud)"
F_GROUP_web_port80="essentials"
F_DEPS_web_port80="mainsail"
F_KLIPPER_web_port80=0

_NGINX_CONF="$USR_DATA/nginx/nginx/nginx.conf"

# Also recognises the upstream helper's "listen 80;" line
f_web_port80_installed() { grep -qE '^ *listen 80;' "$_NGINX_CONF" 2>/dev/null; }

_disable_bin() { [ -f "/usr/bin/$1" ] && mv "/usr/bin/$1" "/usr/bin/$1.disabled"; killall -q "$1"; return 0; }
_enable_bin()  { [ -f "/usr/bin/$1.disabled" ] && mv "/usr/bin/$1.disabled" "/usr/bin/$1"; return 0; }

f_web_port80_install() {
  grep -q '# HS-PORT80' "$_NGINX_CONF" || { err "nginx.conf is not the helper's version, reinstall Moonraker first"; return 1; }
  _disable_bin Monitor
  _disable_bin web-server
  sleep 1
  sed -i 's|^\( *\)#listen 80; # HS-PORT80|\1listen 80; # HS-PORT80|' "$_NGINX_CONF"
  restart_nginx
  info "Mainsail: http://$(ip_address)/"
}

f_web_port80_remove() {
  sed -i 's|^\( *\)listen 80; # HS-PORT80|\1#listen 80; # HS-PORT80|' "$_NGINX_CONF"
  restart_nginx
  _enable_bin web-server
  _enable_bin Monitor
  [ -x /usr/bin/web-server ] && (/usr/bin/web-server >/dev/null 2>&1 &)
  [ -x /usr/bin/Monitor ] && (/usr/bin/Monitor >/dev/null 2>&1 &)
  return 0
}
