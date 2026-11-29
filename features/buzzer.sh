#!/bin/sh
# Buzzer support (BEEP macro)

F_TITLE_buzzer="Buzzer Support"
F_DESC_buzzer="BEEP macro using the printer's speaker"
F_GROUP_buzzer="improvements"
F_DEPS_buzzer="shell_command"
F_KLIPPER_buzzer=1

f_buzzer_installed() { cfgedit has-include "$PRINTER_CFG" Helper-Script/buzzer-support.cfg; }

f_buzzer_install() {
  link_cfg buzzer-support/buzzer-support.cfg buzzer-support.cfg
  cfgedit add-include "$PRINTER_CFG" Helper-Script/buzzer-support.cfg printer_params.cfg
}

f_buzzer_remove() {
  cfgedit remove-include "$PRINTER_CFG" Helper-Script/buzzer-support.cfg || true
  rm -f "$HS_CONFIG/buzzer-support.cfg"
}
