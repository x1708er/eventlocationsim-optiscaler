EVENTLOCATION SIMULATOR - OPTISCALER LIVE PATCH

German version: README.de.txt

Requirements:
- Windows version of the game; use Proton on Linux/SteamOS.
- Vulkan-capable GPU and current drivers.
- Forward+ renderer; do not use the Compatibility/OpenGL renderer.
- OptiScaler 0.9.5 is included. DLSS requires supported Nvidia hardware;
  XeSS requires corresponding XeSS support. Not every GPU supports every backend.

Installation:
Windows: install_optiscaler.bat [game directory]
Linux:   ./install_optiscaler.sh [game directory]

Use uninstall_optiscaler.bat or uninstall_optiscaler.sh to uninstall.
The original engine is backed up locally. The PCK is patched locally; this
package contains no original game files. An existing foreign OptiScaler.dll
will not be overwritten.

Steam launch options:
%command% --rendering-method forward_plus

Controls:
F8       Native AA / Quality / Balanced / Performance
F7       Sharpness
Ctrl+F8  Upscaling/bilinear filtering
Shift+F8 Motion-vector diagnostics
Insert   OptiScaler menu (backend, settings, and diagnostics)

VulkanUpscaler=auto in OptiScaler.ini automatically selects a backend.
For reproducible tests, FSR, XeSS, or DLSS can be selected in the OptiScaler
menu. Frame generation is not enabled in this version. Run the installer
again after Steam updates. Do not combine with anti-cheat games or other DLL
mods without checking compatibility first.

Licenses and source:
The combined package is licensed under GNU GPL v3. The full license text is
at Licenses/OptiScaler-GPLv3.txt. Corresponding source code, including engine
changes and build instructions, is available at no additional charge as the
source archive in the same release. OptiScaler:
https://github.com/optiscaler/OptiScaler (release v0.9.5). Godot:
https://github.com/godotengine/godot (4.6.2, modified). AMD and Intel
libraries retain their respective licenses in Licenses/; they are not
copyleft components. No original game files are redistributed.
