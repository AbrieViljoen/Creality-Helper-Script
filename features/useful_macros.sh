#!/bin/sh
# Useful macros (bed leveling, PID, warmup, backup, camera reload)

F_TITLE_useful_macros="Useful Macros"
F_DESC_useful_macros="BED_LEVELING, PID_BED/HOTEND, WARMUP, BACKUP_CONFIG, RELOAD_CAMERA"
F_GROUP_useful_macros="improvements"
F_DEPS_useful_macros="shell_command"
F_KLIPPER_useful_macros=1

f_useful_macros_installed() { cfgedit has-include "$PRINTER_CFG" Helper-Script/useful-macros.cfg; }

f_useful_macros_install() {
  link_cfg macros/useful-macros.cfg useful-macros.cfg
  cfgedit add-include "$PRINTER_CFG" Helper-Script/useful-macros.cfg printer_params.cfg
}

f_useful_macros_remove() {
  cfgedit remove-include "$PRINTER_CFG" Helper-Script/useful-macros.cfg || true
  rm -f "$HS_CONFIG/useful-macros.cfg"
}
