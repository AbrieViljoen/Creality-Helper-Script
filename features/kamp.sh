#!/bin/sh
# Klipper Adaptive Meshing & Purging

F_TITLE_kamp="Adaptive Meshing & Purging (KAMP)"
F_DESC_kamp="Meshes only the print area (profile 'adaptive') and purges next to it"
F_GROUP_kamp="improvements"
F_DEPS_kamp=""
F_KLIPPER_kamp=1

f_kamp_installed() { cfgedit has-include "$PRINTER_CFG" Helper-Script/KAMP/KAMP_Settings.cfg; }

f_kamp_install() {
  rm -rf "$HS_CONFIG/KAMP"
  mkdir -p "$HS_CONFIG/KAMP"
  for _f in Adaptive_Meshing.cfg Line_Purge.cfg Prusa_Slicer.cfg Smart_Park.cfg Start_Print.cfg; do
    link_cfg "kamp/$_f" "KAMP/$_f"
  done
  # Settings are a copy so local tuning survives helper updates
  cp "$HS_FILES/kamp/KAMP_Settings.cfg" "$HS_CONFIG/KAMP/KAMP_Settings.cfg"
  ln -sf "$HS_FILES/klipper-virtual-pins/virtual_pins.py" "$KLIPPER_EXTRAS/virtual_pins.py"
  cfgedit add-line-before "$PRINTER_CFG" "[virtual_pins]" sensorless.cfg
  cfgedit add-include "$PRINTER_CFG" Helper-Script/KAMP/KAMP_Settings.cfg printer_params.cfg
  # Our START_PRINT replaces Creality's
  if cfgedit has-section "$MACROS_CFG" "gcode_macro START_PRINT"; then
    cfgedit disable-section "$MACROS_CFG" "gcode_macro START_PRINT"
  fi
}

f_kamp_remove() {
  cfgedit remove-include "$PRINTER_CFG" Helper-Script/KAMP/KAMP_Settings.cfg || true
  cfgedit remove-line "$PRINTER_CFG" "[virtual_pins]" || true
  cfgedit enable-section "$MACROS_CFG" "gcode_macro START_PRINT" || true
  rm -rf "$HS_CONFIG/KAMP"
  rm -f "$KLIPPER_EXTRAS/virtual_pins.py" "$KLIPPER_EXTRAS/virtual_pins.pyc"
}
