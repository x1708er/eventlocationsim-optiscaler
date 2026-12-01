# EVENTLOCATION SIMULATOR – OptiScaler Live Patch

**[Deutsche Version](README.de.md)**

Vendor-neutral upscaling mod for the Windows version of EVENTLOCATION SIMULATOR. The modified Godot 4.6.2 engine provides OptiScaler 0.9.5 with color, depth, jitter, and motion vectors through the FidelityFX Vulkan API. OptiScaler can then use FSR, XeSS, or DLSS. The original game does not support any of these upscalers.

## Installation

The package contains no original game files. The installer only modifies the local installation and backs up the original engine.

- `install_optiscaler.sh` / `install_optiscaler.bat` install the mod.
- `uninstall_optiscaler.sh` / `uninstall_optiscaler.bat` restore the engine and PCK entry.
- Steam launch option: `%command% --rendering-method forward_plus`
- On Linux and SteamOS, run the Windows version through Proton.

OptiScaler is loaded explicitly as `OptiScaler.dll`, because Proton may substitute its built-in system module for a local `winmm.dll`.

## Controls

- **F8:** Native AA, Quality, Balanced, or Performance
- **F7:** Sharpness
- **Ctrl+F8:** Toggle upscaling/bilinear filtering
- **Shift+F8:** Motion-vector diagnostics
- **Insert:** OptiScaler menu for backend selection and diagnostics

Frame generation is not enabled: the old AMD-specific Vulkan path was rejected by the provider under Proton/RADV, and OptiScaler's OptiFG only supports DirectX 12.

## Verification

OptiScaler and Vulkan hooks and creation of the upscaling context were confirmed under Proton with an AMD RX 9070 XT. The Nvidia and Intel backends could not be tested without the corresponding hardware.

## Build

`tools/build_optiscaler_live.sh` builds the engine and package. Requirements include the Godot build dependencies, SCons, LLVM-MinGW, GDRE Tools, and the extracted OptiScaler 0.9.5 release at `build/optiscaler-release/extracted/`. The required tools and inputs are included in the separately provided source archive or available from their linked upstream projects.

## License

The combined package is licensed under **GPL-3.0-only**. See `LICENSE` for the license text and `shipping/optiscaler-live/Licenses/` for component licenses. OptiScaler: <https://github.com/optiscaler/OptiScaler>. Godot: <https://github.com/godotengine/godot>. AMD and Intel libraries retain their respective licenses.

This is an unofficial mod and is not affiliated with the game developer, Godot, OptiScaler, AMD, Intel, or Nvidia.
