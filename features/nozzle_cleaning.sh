#!/bin/sh
# Nozzle cleaning fan limit (rebuilt from source)

F_TITLE_nozzle_cleaning="Nozzle Cleaning Fan Control"
F_DESC_nozzle_cleaning="Limits the part fan during Creality's nozzle wipe (max_speed 0.5)"
F_GROUP_nozzle_cleaning="improvements"
F_DEPS_nozzle_cleaning=""
F_KLIPPER_nozzle_cleaning=1

f_nozzle_cleaning_installed() { cfgedit has-include "$PRINTER_CFG" Helper-Script/nozzle-cleaning-fan-control.cfg; }

f_nozzle_cleaning_supported() {
  [ -f "$KLIPPER_EXTRAS/prtouch_v2.py" ] || [ -f "$KLIPPER_EXTRAS/prtouch_v2.pyc" ] || { echo "no prtouch_v2 in this firmware"; return 1; }
}

f_nozzle_cleaning_install() {
  rm -rf "$KLIPPER_EXTRAS/prtouch_v2_fan"   # old compiled package from upstream helper
  ln -sf "$HS_FILES/nozzle-cleaning-fan-control/prtouch_v2_fan.py" "$KLIPPER_EXTRAS/prtouch_v2_fan.py"
  link_cfg nozzle-cleaning-fan-control/nozzle-cleaning-fan-control.cfg nozzle-cleaning-fan-control.cfg
  cfgedit add-include "$PRINTER_CFG" Helper-Script/nozzle-cleaning-fan-control.cfg printer_params.cfg
}

f_nozzle_cleaning_remove() {
  cfgedit remove-include "$PRINTER_CFG" Helper-Script/nozzle-cleaning-fan-control.cfg || true
  rm -rf "$KLIPPER_EXTRAS/prtouch_v2_fan"
  rm -f "$KLIPPER_EXTRAS/prtouch_v2_fan.py" "$KLIPPER_EXTRAS/prtouch_v2_fan.pyc" "$HS_CONFIG/nozzle-cleaning-fan-control.cfg"
}
