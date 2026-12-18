#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
RELEASE_DIR="$ROOT_DIR/build/optiscaler-release/extracted"
PACKAGE_DIR="$ROOT_DIR/shipping/optiscaler-live"
ENGINE_DIR="$ROOT_DIR/engine/godot"
export FSR4_SDK_PATH="$ROOT_DIR/vendor/FidelityFX-SDK"
export PATH="$ROOT_DIR/tools/llvm-mingw/llvm-mingw-20261117-ucrt-ubuntu-22.04-x86_64/bin:$ROOT_DIR/.venv/bin:$PATH"

if [[ ! -f "$RELEASE_DIR/OptiScaler.dll" ]]; then
    echo "OptiScaler 0.9.5 zuerst nach build/optiscaler-release/extracted entpacken." >&2
    exit 1
fi

cd "$ENGINE_DIR"
scons platform=windows target=template_release arch=x86_64 use_llvm=yes debug_symbols=no d3d12=no -j"$(nproc)"
mkdir -p "$PACKAGE_DIR/Licenses"
install -m 0755 bin/godot.windows.template_release.x86_64.llvm.exe "$PACKAGE_DIR/EventlocationSimulator.exe"
install -m 0644 "$RELEASE_DIR/OptiScaler.dll" "$PACKAGE_DIR/OptiScaler.dll"
install -m 0644 "$RELEASE_DIR/OptiScaler.ini" "$PACKAGE_DIR/OptiScaler.ini"
install -m 0644 "$RELEASE_DIR/amd_fidelityfx_vk.dll" "$PACKAGE_DIR/amd_fidelityfx_loader_vk.dll"
install -m 0644 "$RELEASE_DIR/amd_fidelityfx_upscaler_vk.dll" "$PACKAGE_DIR/amd_fidelityfx_upscaler_vk.dll"
install -m 0644 "$RELEASE_DIR/libxess.dll" "$PACKAGE_DIR/libxess.dll"
install -m 0644 "$RELEASE_DIR"/Licenses/* "$PACKAGE_DIR/Licenses/"
cd "$ROOT_DIR"
tools/gdre/gdre_tools.x86_64 --headless --compile=src/display_settings.gd --bytecode=4.8.0 --output=build/optiscaler-live
install -m 0644 build/optiscaler-live/display_settings.gdc "$PACKAGE_DIR/display_settings.gdc"
install -m 0644 tools/live_patcher.py "$PACKAGE_DIR/live_patcher.py"
install -m 0644 tools/Patch-Pck.ps1 "$PACKAGE_DIR/Patch-Pck.ps1"
install -m 0644 tools/Update-EngineBackup.ps1 "$PACKAGE_DIR/Update-EngineBackup.ps1"
chmod +x "$PACKAGE_DIR"/*.sh
