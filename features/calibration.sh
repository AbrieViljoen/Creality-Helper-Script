#!/bin/sh
# Calibration helpers: firmware retraction + pressure advance tower

F_TITLE_calibration="Calibration Helpers (PA tower, firmware retraction)"
F_DESC_calibration="PA_TOWER / PA_TOWER_END macros and [firmware_retraction] (G10/G11)"
F_GROUP_calibration="calibration"
F_DEPS_calibration=""
F_KLIPPER_calibration=1

f_calibration_installed() { cfgedit has-include "$PRINTER_CFG" Helper-Script/calibration.cfg; }

f_calibration_supported() {
  if cfgedit has-section "$PRINTER_CFG" firmware_retraction; then
    echo "printer.cfg already has [firmware_retraction]; remove it first"; return 1
  fi
}

f_calibration_install() {
  link_cfg macros/calibration.cfg calibration.cfg
  cfgedit add-include "$PRINTER_CFG" Helper-Script/calibration.cfg printer_params.cfg
}

f_calibration_remove() {
  cfgedit remove-include "$PRINTER_CFG" Helper-Script/calibration.cfg || true
  rm -f "$HS_CONFIG/calibration.cfg"
}
