#!/bin/sh
# Improved input shaper calibration (all shaper types, graphs, belt comparison)

F_TITLE_improved_shapers="Improved Shapers Calibrations"
F_DESC_improved_shapers="All shaper types, resonance graphs, belt comparison, SAVE_INPUT_SHAPER"
F_GROUP_improved_shapers="calibration"
F_DEPS_improved_shapers="shell_command"
F_KLIPPER_improved_shapers=1

_MPL="/usr/lib/python3.8/site-packages/matplotlib"
_FT2="ft2font.cpython-38-mipsel-linux-gnu.so"
_IS_BACKUP="$HS_DATA/improved-shapers"

f_improved_shapers_installed() { cfgedit has-include "$PRINTER_CFG" Helper-Script/improved-shapers/improved-shapers.cfg; }

f_improved_shapers_install() {
  # matplotlib 2.2.3 on the K1 needs a working ft2font module for PNG graphs
  if [ -d "/usr/lib/python3.8/site-packages/matplotlib-2.2.3-py3.8.egg-info" ] && [ -f "$_MPL/$_FT2" ]; then
    mkdir -p "$_IS_BACKUP"
    if [ ! -f "$_IS_BACKUP/$_FT2" ] && ! cmp -s "$_MPL/$_FT2" "$HS_FILES/improved-shapers/$_FT2"; then
      cp -p "$_MPL/$_FT2" "$_IS_BACKUP/$_FT2"
    fi
    cp "$HS_FILES/improved-shapers/$_FT2" "$_MPL/$_FT2"
  else
    warn "matplotlib 2.2.3 not found: calibration works, PNG graphs may not"
  fi
  ln -sf "$HS_FILES/improved-shapers/calibrate_shaper_config.py" "$KLIPPER_EXTRAS/calibrate_shaper_config.py"
  rm -rf "$HS_CONFIG/improved-shapers"
  mkdir -p "$HS_CONFIG/improved-shapers/scripts"
  cp "$HS_FILES/improved-shapers/scripts/"*.py "$HS_CONFIG/improved-shapers/scripts/"
  chmod 755 "$HS_CONFIG/improved-shapers/scripts/"*.py
  link_cfg improved-shapers/improved-shapers.cfg improved-shapers/improved-shapers.cfg
  cfgedit add-include "$PRINTER_CFG" Helper-Script/improved-shapers/improved-shapers.cfg printer_params.cfg
  # Allow every shaper type instead of Creality's 'ei' only, and calibrate both axes
  cfgedit sub-in-section "$MACROS_CFG" "gcode_macro AUTOTUNE_SHAPERS" '^variable_autotune_shapers:' '#HS# variable_autotune_shapers:' || true
  cfgedit sub-in-section "$MACROS_CFG" "gcode_macro INPUTSHAPER" 'SHAPER_CALIBRATE AXIS=y' 'SHAPER_CALIBRATE' || true
}

f_improved_shapers_remove() {
  cfgedit remove-include "$PRINTER_CFG" Helper-Script/improved-shapers/improved-shapers.cfg || true
  cfgedit sub-in-section "$MACROS_CFG" "gcode_macro AUTOTUNE_SHAPERS" '^#HS# variable_autotune_shapers:' 'variable_autotune_shapers:' || true
  cfgedit sub-in-section "$MACROS_CFG" "gcode_macro INPUTSHAPER" 'SHAPER_CALIBRATE$' 'SHAPER_CALIBRATE AXIS=y' || true
  if [ -f "$_IS_BACKUP/$_FT2" ]; then
    cp -p "$_IS_BACKUP/$_FT2" "$_MPL/$_FT2" && rm -rf "$_IS_BACKUP"
  fi
  rm -f "$KLIPPER_EXTRAS/calibrate_shaper_config.py" "$KLIPPER_EXTRAS/calibrate_shaper_config.pyc"
  rm -rf "$HS_CONFIG/improved-shapers"
}
