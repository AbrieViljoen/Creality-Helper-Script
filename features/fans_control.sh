#!/bin/sh
# Fans control macros (chamber/SoC fans, M141/M191, M106 mapping)

F_TITLE_fans_control="Fans Control Macros"
F_DESC_fans_control="Automatic chamber and mainboard fans, M141/M191 chamber control"
F_GROUP_fans_control="improvements"
F_DEPS_fans_control=""
F_KLIPPER_fans_control=1

f_fans_control_installed() { cfgedit has-include "$PRINTER_CFG" Helper-Script/fans-control.cfg; }

f_fans_control_install() {
  link_cfg macros/fans-control.cfg fans-control.cfg
  cfgedit add-include "$PRINTER_CFG" Helper-Script/fans-control.cfg printer_params.cfg
  for _s in "duplicate_pin_override" "temperature_fan chamber_fan"; do
    if cfgedit has-section "$PRINTER_CFG" "$_s"; then cfgedit disable-section "$PRINTER_CFG" "$_s"; fi
  done
  for _s in "gcode_macro M106" "gcode_macro M141"; do
    if cfgedit has-section "$MACROS_CFG" "$_s"; then cfgedit disable-section "$MACROS_CFG" "$_s"; fi
  done
}

f_fans_control_remove() {
  cfgedit remove-include "$PRINTER_CFG" Helper-Script/fans-control.cfg || true
  cfgedit enable-section "$PRINTER_CFG" "duplicate_pin_override" || true
  cfgedit enable-section "$PRINTER_CFG" "temperature_fan chamber_fan" || true
  cfgedit enable-section "$MACROS_CFG" "gcode_macro M106" || true
  cfgedit enable-section "$MACROS_CFG" "gcode_macro M141" || true
  rm -f "$HS_CONFIG/fans-control.cfg"
}
