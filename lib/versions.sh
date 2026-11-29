#!/bin/sh
# Pinned, tested component versions. Change deliberately, test, then commit.

# Moonraker: commit bundled in files/moonraker/moonraker.tar.gz (v0.9.3-7,
# 2025-01-12, Python 3.8 venv). Newer Moonraker needs Python >= 3.10.
MOONRAKER_COMMIT="fccffa96c63ed77dc3953e18615e9fe9cd3d69ea"

# Mainsail (static web app). Requires Moonraker >= v0.8.0-306.
MAINSAIL_VERSION="v2.19.0"
MAINSAIL_URL="https://github.com/mainsail-crew/mainsail/releases/download/${MAINSAIL_VERSION}/mainsail.zip"
MAINSAIL_SHA256="c4d9d96f89851c6ae0709c2f20725447f3fe8c57cf193869b0083441bd93378a"

# Firmware versions this fork has been tested on
TESTED_FIRMWARE="1.3.3.46 1.3.5.22"
