#!/bin/sh
# Camera image controls (brightness, contrast, ...) as macros

F_TITLE_camera_settings="Camera Settings Control"
F_DESC_camera_settings="CAM_BRIGHTNESS etc. macros, matched to the camera's real ranges"
F_GROUP_camera_settings="camera"
F_DEPS_camera_settings="shell_command"
F_KLIPPER_camera_settings=1

_cam_dev() {
  _d=$(readlink -f /dev/v4l/by-id/main-video-4 2>/dev/null)
  [ -n "$_d" ] && [ -e "$_d" ] && { echo "$_d"; return 0; }
  echo /dev/video4
}

f_camera_settings_installed() { cfgedit has-include "$PRINTER_CFG" Helper-Script/camera-settings.cfg; }

f_camera_settings_install() {
  _dev=$(_cam_dev)
  _min=$(v4l2-ctl -d "$_dev" -l 2>/dev/null | sed -n 's/.*brightness.*min=\(-*[0-9]*\).*/\1/p' | head -n 1)
  # Nebula/K1C cameras (CCX2F3298, CCX2F3299) report brightness 50..160.
  # Those get the matching profile, which applies nothing at boot (the
  # generic profile's boot values clamp them to minimum = black image).
  if [ -n "$_min" ] && [ "$_min" -ge 50 ] 2>/dev/null; then _src=camera-settings-nebula.cfg
  elif v4l2-ctl --list-devices 2>/dev/null | grep -qE 'CCX2F329[89]'; then _src=camera-settings-nebula.cfg
  else _src=camera-settings.cfg
  fi
  info "Using $_src for $_dev (brightness min=${_min:-?})"
  mkdir -p "$HS_CONFIG"
  sed "s|/dev/video4|$_dev|g" "$HS_FILES/camera-settings/$_src" > "$HS_CONFIG/camera-settings.cfg"
  cfgedit add-include "$PRINTER_CFG" Helper-Script/camera-settings.cfg printer_params.cfg
}

f_camera_settings_remove() {
  cfgedit remove-include "$PRINTER_CFG" Helper-Script/camera-settings.cfg || true
  rm -f "$HS_CONFIG/camera-settings.cfg"
}
