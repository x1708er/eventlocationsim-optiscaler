#!/usr/bin/env bash
set -euo pipefail

GAME_DIR="${1:-/mnt/data2/SteamLibrary/steamapps/common/EVENTLOCATION SIMULATOR}"
PACKAGE_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

if [[ ! -f "$GAME_DIR/EventlocationSimulator.pck" ]]; then
    echo "Spielordner nicht gefunden: $GAME_DIR" >&2
    exit 1
fi
if [[ -e "$GAME_DIR/OptiScaler.dll" && ! -e "$GAME_DIR/EventlocationSimulator.pck.fsr4-backup.json" ]]; then
    echo "Abbruch: Im Spielordner existiert bereits OptiScaler.dll. Anderen DLL-Mod zuerst entfernen." >&2
    exit 1
fi
if ! command -v python3 >/dev/null 2>&1; then
    echo "python3 wird für den Live-Patch benötigt." >&2
    exit 1
fi
for file in EventlocationSimulator.exe OptiScaler.dll OptiScaler.ini amd_fidelityfx_loader_vk.dll amd_fidelityfx_upscaler_vk.dll libxess.dll display_settings.gdc live_patcher.py; do
    if [[ ! -f "$PACKAGE_DIR/$file" ]]; then
        echo "Fehlende Paketdatei: $PACKAGE_DIR/$file" >&2
        exit 1
    fi
done

python3 - "$GAME_DIR" <<'PY'
import re
import shutil
import sys
from pathlib import Path

game_dir = Path(sys.argv[1])
exe = game_dir / "EventlocationSimulator.exe"
backup = game_dir / "EventlocationSimulator.exe.original"


def inspect_engine(path):
    data = path.read_bytes()
    match = re.search(rb"Godot Engine v([0-9]+\.[0-9]+(?:\.[0-9]+)?)\.", data)
    version = match.group(1).decode("ascii") if match else None
    return version, b"FSR4: AMD FidelityFX API" in data


if not backup.exists():
    shutil.copy2(exe, backup)
else:
    current_version, current_is_mod = inspect_engine(exe)
    backup_version, _ = inspect_engine(backup)
    if current_version is not None and current_version != backup_version and not current_is_mod:
        temporary = backup.with_name(backup.name + ".new")
        shutil.copy2(exe, temporary)
        temporary.replace(backup)
PY

install -m 0755 "$PACKAGE_DIR/EventlocationSimulator.exe" "$GAME_DIR/EventlocationSimulator.exe"
for file in OptiScaler.dll amd_fidelityfx_loader_vk.dll amd_fidelityfx_upscaler_vk.dll libxess.dll; do
    install -m 0644 "$PACKAGE_DIR/$file" "$GAME_DIR/$file"
done
if [[ ! -e "$GAME_DIR/OptiScaler.ini" ]]; then
    install -m 0644 "$PACKAGE_DIR/OptiScaler.ini" "$GAME_DIR/OptiScaler.ini"
fi
python3 "$PACKAGE_DIR/live_patcher.py" patch "$GAME_DIR/EventlocationSimulator.pck" "$PACKAGE_DIR/display_settings.gdc"

cat <<'EOF'
OptiScaler-Live-Patch installiert.

Steam-Startoptionen:
%command% --rendering-method forward_plus

F8: Qualität, F7: Schärfe, Strg+F8: Upscaling aus/an
Einfg: OptiScaler-Menü mit Backend-Auswahl für FSR, XeSS oder DLSS
EOF
