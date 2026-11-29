#!/bin/sh
# Save Z-Offset macros

F_TITLE_save_zoffset="Save Z-Offset"
F_DESC_save_zoffset="SAVE_ZOFFSET / CLEAR_ZOFFSET: keep baby-stepping across restarts"
F_GROUP_save_zoffset="improvements"
F_DEPS_save_zoffset=""
F_KLIPPER_save_zoffset=1

f_save_zoffset_installed() { cfgedit has-include "$PRINTER_CFG" Helper-Script/save-zoffset.cfg; }

f_save_zoffset_install() {
  link_cfg macros/save-zoffset.cfg save-zoffset.cfg
  cfgedit add-include "$PRINTER_CFG" Helper-Script/save-zoffset.cfg printer_params.cfg
}

f_save_zoffset_remove() {
  cfgedit remove-include "$PRINTER_CFG" Helper-Script/save-zoffset.cfg || true
  rm -f "$HS_CONFIG/save-zoffset.cfg"
  # variables.cfg is kept: it may hold other saved variables
}
