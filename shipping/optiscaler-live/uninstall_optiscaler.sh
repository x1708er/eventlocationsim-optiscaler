#!/usr/bin/env bash
set -euo pipefail

GAME_DIR="${1:-/mnt/data2/SteamLibrary/steamapps/common/EVENTLOCATION SIMULATOR}"
PACKAGE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

python3 "$PACKAGE_DIR/live_patcher.py" restore "$GAME_DIR/EventlocationSimulator.pck"
if [[ -e "$GAME_DIR/EventlocationSimulator.exe.original" ]]; then
    rm -f "$GAME_DIR/EventlocationSimulator.exe"
    mv "$GAME_DIR/EventlocationSimulator.exe.original" "$GAME_DIR/EventlocationSimulator.exe"
fi
rm -f "$GAME_DIR/OptiScaler.dll" "$GAME_DIR/OptiScaler.ini" "$GAME_DIR/amd_fidelityfx_loader_vk.dll" "$GAME_DIR/amd_fidelityfx_upscaler_vk.dll" "$GAME_DIR/libxess.dll"

echo "OptiScaler-Live-Patch deinstalliert."
