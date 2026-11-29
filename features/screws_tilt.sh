#!/bin/sh
# Screws tilt adjust (bed tramming helper)

F_TITLE_screws_tilt="Screws Tilt Adjust"
F_DESC_screws_tilt="SCREWS_CALIBRATION: how far to turn each bed screw"
F_GROUP_screws_tilt="calibration"
F_DEPS_screws_tilt=""
F_KLIPPER_screws_tilt=1

_STA_BACKUP="$HS_DATA/screws-tilt-adjust"

f_screws_tilt_installed() { cfgedit has-include "$PRINTER_CFG" Helper-Script/screws-tilt-adjust.cfg; }

f_screws_tilt_install() {
  mkdir -p "$_STA_BACKUP"
  for _e in py pyc; do
    if [ -f "$KLIPPER_EXTRAS/screws_tilt_adjust.$_e" ] && [ ! -L "$KLIPPER_EXTRAS/screws_tilt_adjust.$_e" ] && [ ! -f "$_STA_BACKUP/screws_tilt_adjust.$_e" ]; then
      cp -p "$KLIPPER_EXTRAS/screws_tilt_adjust.$_e" "$_STA_BACKUP/"
    fi
  done
  rm -f "$KLIPPER_EXTRAS/screws_tilt_adjust.pyc"
  ln -sf "$HS_FILES/screws-tilt-adjust/screws_tilt_adjust.py" "$KLIPPER_EXTRAS/screws_tilt_adjust.py"
  if printer_model | grep -qi 'max'; then
    link_cfg screws-tilt-adjust/screws-tilt-adjust-k1max.cfg screws-tilt-adjust.cfg
  else
    link_cfg screws-tilt-adjust/screws-tilt-adjust-k1.cfg screws-tilt-adjust.cfg
  fi
  cfgedit add-include "$PRINTER_CFG" Helper-Script/screws-tilt-adjust.cfg printer_params.cfg
}

f_screws_tilt_remove() {
  cfgedit remove-include "$PRINTER_CFG" Helper-Script/screws-tilt-adjust.cfg || true
  rm -f "$KLIPPER_EXTRAS/screws_tilt_adjust.py" "$HS_CONFIG/screws-tilt-adjust.cfg"
  for _e in py pyc; do
    if [ -f "$_STA_BACKUP/screws_tilt_adjust.$_e" ]; then cp -p "$_STA_BACKUP/screws_tilt_adjust.$_e" "$KLIPPER_EXTRAS/"; fi
  done
  rm -rf "$_STA_BACKUP"
}
