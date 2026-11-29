#!/bin/sh
# Pinned, tested component versions. Change deliberately, test, then commit.

# Moonraker v0.9.3-131 (2026-01-06). Runs with the Python 3.8 venv bundled in
# files/moonraker/moonraker.tar.gz (which itself is at v0.9.3-7, fccffa96);
# verified on a K1C since 2026-01. Moonraker v0.10+ needs Python >= 3.10.
MOONRAKER_COMMIT="b3f9566b8b8863ec85a00ce424d77c8e19576c44"
MOONRAKER_BUNDLED_COMMIT="fccffa96c63ed77dc3953e18615e9fe9cd3d69ea"

# Mainsail (static web app). Requires Moonraker >= v0.8.0-306.
MAINSAIL_VERSION="v2.19.0"
MAINSAIL_URL="https://github.com/mainsail-crew/mainsail/releases/download/${MAINSAIL_VERSION}/mainsail.zip"
MAINSAIL_SHA256="c4d9d96f89851c6ae0709c2f20725447f3fe8c57cf193869b0083441bd93378a"

# Firmware versions this fork has been tested on
TESTED_FIRMWARE="1.3.3.46 1.3.5.22"
