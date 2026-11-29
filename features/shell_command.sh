#!/bin/sh
# Klipper G-code Shell Command extension

F_TITLE_shell_command="Klipper G-code Shell Command"
F_DESC_shell_command="Lets macros run helper commands (backup, camera restart)"
F_GROUP_shell_command="utilities"
F_DEPS_shell_command=""
F_KLIPPER_shell_command=1

f_shell_command_installed() { [ -L "$KLIPPER_EXTRAS/gcode_shell_command.py" ] || [ -f "$KLIPPER_EXTRAS/gcode_shell_command.py" ]; }

f_shell_command_install() {
  ln -sf "$HS_FILES/gcode-shell-command/gcode_shell_command.py" "$KLIPPER_EXTRAS/gcode_shell_command.py"
}

f_shell_command_remove() {
  rm -f "$KLIPPER_EXTRAS/gcode_shell_command.py" "$KLIPPER_EXTRAS/gcode_shell_command.pyc"
}
