# K1 Helper Script (hardened fork)

A stable, K1-series-only fork of [Guilouz's Creality Helper Script](https://github.com/Guilouz/Creality-Helper-Script)
for rooted **Creality K1 / K1C / K1 Max** printers. Upstream has been unmaintained since May 2025.

Tested on a K1C: read-only on firmware **1.3.3.46**, full install, restore and reboot on **1.3.5.22**.

> If you don't know what rooting your printer means or how to recover it, don't use this.

## What is different from upstream

**Safety**
- Every install/remove backs up `printer.cfg`, `gcode_macro.cfg`, `printer_params.cfg` and `moonraker.conf` first,
  restarts Klipper, checks that it comes back **ready**, and rolls back automatically if it doesn't.
- Config edits go through `lib/cfgedit.py` instead of sed one-liners: atomic writes, the SAVE_CONFIG block is never
  touched, and disabled stock sections are marked `#HS#` so removing a feature restores them byte for byte.
- Nothing runs while a print is printing or paused.
- A failed download, unpack or install can't leave a half-installed feature behind. Downloads are verified by sha256.
- TLS is never turned off (upstream ran `git config --global http.sslVerify false`).
- No hidden boot service that wipes `/usr/data` when a USB stick holds a `factory_reset` file.

**Fixes**
- Moonraker is pinned to v0.9.3-131, which works with the bundled Python 3.8 environment. Upstream pulled the
  latest Moonraker, which needs Python >= 3.10, so fresh installs broke.
- Firmware 1.3.5.x: new internal-camera service (`S59internal_camera`) restores the :8080 stream. Camera settings use
  the camera's real value ranges, so the image no longer goes black.
- KAMP: adaptive meshes go to profile `adaptive` and no longer overwrite `default`. Explicit `BED_MESH_CALIBRATE`
  parameters are passed through. The purge line really runs at the configured flow, and firmware retraction works in it.
- M600 RESUME refuses to move when the printer isn't paused (upstream could drive the nozzle down into the part).
- Save Z-Offset only saves when you run `SAVE_ZOFFSET`, and the saved value is limited to ±1 mm when loaded.
- Macros no longer leave `ACCEL_TO_DECEL` lowered. M191 is capped below the chamber fan's limit and restores the bed
  target. `SAVE_INPUT_SHAPER` no longer zeroes the axis you didn't pass.
- Nozzle Cleaning Fan Control is now readable source (upstream shipped compiled bytecode only).
- Shell-command macros (backup, camera restart) refuse to run mid-print, because they block G-code while running.

**New**
- Command line (`helper -y install kamp m600`), plus `status`, `health`, `snapshot`, `reinstall-all`,
  `restore-calibration`, `backup`/`restore-backup`, `update` and `logs-clean`.
- Calibration helpers: `PA_TOWER` and `[firmware_retraction]`. KAMP gains an optional bed heat-soak.
- CI: ShellCheck, a BusyBox syntax check and end-to-end tests on a simulated K1C with Creality's stock configs.

**Removed**: other printer models; Fluidd (use Mainsail); GuppyScreen, GuppyFLO, OctoEverywhere, Obico, OctoApp,
Mobileraker and SimplyPrint; Timelapse; Entware; Git Backup; USB camera; boot logos and dynamic logos; the
gcode.py swap; "prevent updating Klipper files"; "restore previous firmware".

## Install

Root the printer (Settings → Root account information), then over SSH:

```sh
git clone -b k1-stable https://github.com/AbrieViljoen/Creality-Helper-Script.git /usr/data/helper-script
sh /usr/data/helper-script/helper.sh            # menu
helper -y install moonraker mainsail web_port80 kamp m600 save_zoffset useful_macros \
                  improved_shapers fans_control nozzle_cleaning internal_camera camera_settings calibration
```

It must live in `/usr/data/helper-script`, because macros reference that path.

## Features

| id | what it does |
|---|---|
| `moonraker` | Moonraker (pinned) + Nginx, LAN-only trusted clients |
| `mainsail` | Mainsail (pinned release, sha256-verified) on port 4409 |
| `web_port80` | Mainsail on port 80 instead of Creality's web UI (on 1.3.5.x this also closes port 9999, so Creality Print/Cloud can't connect) |
| `shell_command` | G-code shell commands (dependency of some features) |
| `kamp` | Adaptive meshing & purging |
| `m600` | Filament change / runout with a safe RESUME |
| `save_zoffset` | `SAVE_ZOFFSET` / `CLEAR_ZOFFSET` |
| `useful_macros` | `BED_LEVELING`, `PID_BED`, `PID_HOTEND`, `WARMUP`, `BACKUP_CONFIG`, `RELOAD_CAMERA` |
| `improved_shapers` | All shaper types, graphs, belt comparison |
| `fans_control` | Chamber/mainboard fan control, M141/M191 |
| `nozzle_cleaning` | Caps the part fan during the nozzle wipe |
| `internal_camera` | :8080 camera stream on firmware 1.3.5+ |
| `camera_settings` | `CAM_BRIGHTNESS` and friends |
| `buzzer` | `BEEP` |
| `screws_tilt` | `SCREWS_CALIBRATION` |
| `calibration` | `PA_TOWER`, `PA_TOWER_END`, firmware retraction |

## Firmware update workflow

1. `helper snapshot`, then copy the `.tar.gz` it prints to your PC (a factory reset deletes `/usr/data`).
2. `helper factory-reset`, flash the new firmware from USB, run the Self-Check, re-enable root.
3. Clone the helper again, then:
   `helper -y reinstall-all --from snapshot.tar.gz`, `helper restore-calibration snapshot.tar.gz` and, optionally,
   `helper restore-database snapshot.tar.gz` (Mainsail settings, print history).

`restore-calibration` carries over the SAVE_CONFIG block (input shaper, PID, meshes, prtouch), gear ratios, rotation
distances, pressure advance, motion limits, bed mesh settings, the saved Z-offset and KAMP settings. It shows what it
will change and asks before writing.

## Development

`sh tests/sim/run_tests.sh` runs the end-to-end suite in a disposable Linux container (it writes to `/usr/data`).
Pinned versions live in `lib/versions.sh`.

## Credits

Guilouz (original Helper Script and wiki), Kyle Hacker (KAMP), destinal (supervisorctl shim), the Klipper, Moonraker and
Mainsail projects, and the Creality forum users who found the 1.3.5.22 camera fix. Licence: GPL-3.0.
