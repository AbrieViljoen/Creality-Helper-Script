#!/bin/sh
# Internal camera stream for firmware 1.3.5.x

F_TITLE_internal_camera="Internal Camera Stream (firmware 1.3.5+)"
F_DESC_internal_camera="Restores the :8080 camera stream for Mainsail/slicers on 1.3.5.x"
F_GROUP_internal_camera="camera"
F_DEPS_internal_camera=""
F_KLIPPER_internal_camera=0

f_internal_camera_installed() { [ -x "$INITD/S59internal_camera" ]; }

f_internal_camera_supported() {
  _fw=$(firmware_version)
  if [ -n "$_fw" ] && ! version_ge "$_fw" 1.3.5.0; then
    echo "firmware $_fw still has Creality's own stream"; return 1
  fi
  [ -f /usr/lib/mjpg-streamer/input_memfd.so ] || { echo "input_memfd.so not found"; return 1; }
}

f_internal_camera_install() {
  cp "$HS_FILES/services/S59internal_camera" "$INITD/S59internal_camera"
  chmod 755 "$INITD/S59internal_camera"
  "$INITD/S59internal_camera" restart
  info "Waiting for the stream on :8080..."
  _i=0
  while [ $_i -lt 40 ]; do
    netstat -ltn 2>/dev/null | grep -q ':8080 ' && break
    sleep 2; _i=$((_i + 2))
  done
  netstat -ltn 2>/dev/null | grep -q ':8080 ' || { err "No stream on :8080 (see /tmp/internal_camera.log)"; return 1; }
  if [ -f "$MOONRAKER_CFG" ]; then
    cfgedit ensure-block "$MOONRAKER_CFG" "webcam Camera" "$HS_FILES/moonraker/webcam.cfg"
    restart_moonraker
  fi
  info "Camera: http://$(ip_address):8080/?action=stream"
}

f_internal_camera_remove() {
  if [ -x "$INITD/S59internal_camera" ]; then "$INITD/S59internal_camera" stop; fi
  rm -f "$INITD/S59internal_camera"
  if [ -f "$MOONRAKER_CFG" ] && cfgedit remove-section "$MOONRAKER_CFG" "webcam Camera"; then
    restart_moonraker
  fi
  return 0
}
