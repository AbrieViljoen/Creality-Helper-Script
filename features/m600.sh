#!/bin/sh
# M600 filament change support

F_TITLE_m600="M600 Filament Change"
F_DESC_m600="Filament change (M600) and runout handling with a safe RESUME"
F_GROUP_m600="improvements"
F_DEPS_m600=""
F_KLIPPER_m600=1

f_m600_installed() { cfgedit has-include "$PRINTER_CFG" Helper-Script/M600-support.cfg; }

f_m600_install() {
  link_cfg macros/M600-support.cfg M600-support.cfg
  cfgedit add-include "$PRINTER_CFG" Helper-Script/M600-support.cfg printer_params.cfg
  # These sections are redefined in M600-support.cfg
  for _s in "idle_timeout" "filament_switch_sensor filament_sensor"; do
    if cfgedit has-section "$PRINTER_CFG" "$_s"; then cfgedit disable-section "$PRINTER_CFG" "$_s"; fi
  done
  if cfgedit has-section "$MACROS_CFG" "gcode_macro RESUME"; then
    cfgedit disable-section "$MACROS_CFG" "gcode_macro RESUME"
  fi
}

f_m600_remove() {
  cfgedit remove-include "$PRINTER_CFG" Helper-Script/M600-support.cfg || true
  cfgedit enable-section "$PRINTER_CFG" "idle_timeout" || true
  cfgedit enable-section "$PRINTER_CFG" "filament_switch_sensor filament_sensor" || true
  cfgedit enable-section "$MACROS_CFG" "gcode_macro RESUME" || true
  rm -f "$HS_CONFIG/M600-support.cfg"
}
