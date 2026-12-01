#!/bin/bash
# Build the app bundle and launch it.
#
# Launching the bundle (not the raw binary) matters: without Info.plist the app
# gets a Dock icon, loses SMAppService login-item support and gets TCC prompts
# attributed to the terminal.
set -euo pipefail
cd "$(dirname "$0")/.."

bash scripts/build-app.sh
open dist/ControlMo.app
