#!/bin/sh
# Fans control macros (chamber/SoC fans, M141/M191, M106 mapping)

F_TITLE_fans_control="Fans Control Macros"
F_DESC_fans_control="Automatic chamber fan, M141/M191; mainboard fan only where Creality does not monitor it"
F_GROUP_fans_control="improvements"
F_DEPS_fans_control=""
F_KLIPPER_fans_control=1

f_fans_control_installed() { cfgedit has-include "$PRINTER_CFG" Helper-Script/fans-control.cfg; }

# Firmware 1.3.5.x monitors the mainboard ("backplane") fan through Creality's
# [fan_feedback] module on PC6 and raises CF0502 if it stops. Then the helper
# must not control that fan (soc_fan on PB2 with a tachometer on PC6).
_creality_fan_feedback() {
  grep -qE '^fan[0-9]_pin: *PC6' "$CONFIG_DIR/printer_params.cfg" 2>/dev/null
}

f_fans_control_install() {
  mkdir -p "$HS_CONFIG"
  rm -f "$HS_CONFIG/fans-control.cfg"
  if _creality_fan_feedback; then
    info "Creality monitors the mainboard fan on this firmware: leaving it always-on (stock)"
    awk '
      /^\[temperature_fan soc_fan\]/ {skip=1; next}
      skip && /^\[/ {skip=0}
      skip {next}
      /^pins: PC0, PC5, PB2, PC6, ADC_TEMPERATURE/ {print "pins: PC0, PC5"; next}
      {print}
    ' "$HS_FILES/macros/fans-control.cfg" > "$HS_CONFIG/fans-control.cfg"
    if grep -q 'soc_fan\|PC6' "$HS_CONFIG/fans-control.cfg"; then
      err "Could not strip the mainboard fan section"; return 1
    fi
  else
    link_cfg macros/fans-control.cfg fans-control.cfg
  fi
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
