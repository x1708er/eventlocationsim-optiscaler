# EVENTLOCATION SIMULATOR – OptiScaler Live-Patch

**[English version](README.md)**

Herstellerunabhängige Upscaling-Mod für die Windows-Version von EVENTLOCATION SIMULATOR. Die angepasste Godot-4.6.2-Engine stellt OptiScaler 0.9.5 Farbe, Tiefe, Jitter und Motion Vektoren über die FidelityFX-Vulkan-API bereit. OptiScaler wählt daraus FSR, XeSS oder DLSS. Das Spiel selbst unterstützt diese Upscaler ursprünglich nicht.

## Installation

Das Paket enthält keine Original-Spieldateien. Der Installer verändert nur die lokale Installation und sichert die Original-Engine.

- `install_optiscaler.sh` / `install_optiscaler.bat` installieren die Mod.
- `uninstall_optiscaler.sh` / `uninstall_optiscaler.bat` stellen Engine und PCK-Eintrag wieder her.
- Steam-Startoption: `%command% --rendering-method forward_plus`
- Unter Linux und SteamOS wird die Windows-Version mit Proton verwendet.

OptiScaler wird explizit als `OptiScaler.dll` geladen, da Proton eine lokale `winmm.dll` durch sein eingebautes Systemmodul ersetzen kann.

## Bedienung

- **F8:** Native AA, Quality, Balanced oder Performance
- **F7:** Schärfe
- **Strg+F8:** Upscaling/Bilinear
- **Shift+F8:** Motion-Vector-Diagnose
- **Einfg:** OptiScaler-Menü zur Backend-Auswahl und Diagnose

Frame Generation ist nicht aktiviert: Der alte AMD-spezifische Vulkan-Pfad wurde unter Proton/RADV vom Provider abgelehnt, und OptiScalers OptiFG unterstützt nur DirectX 12.

## Verifizierung

Unter Proton mit AMD RX 9070 XT wurden OptiScaler- und Vulkan-Hooks sowie die Erstellung des Upscaling-Kontexts bestätigt. Nvidia- und Intel-Backends wurden mangels entsprechender Hardware nicht ausgeführt.

## Build

`tools/build_optiscaler_live.sh` baut die Engine und das Paket. Vorausgesetzt werden Godot-Build-Abhängigkeiten, SCons, LLVM-MinGW, GDRE Tools und das entpackte OptiScaler-0.9.5-Release unter `build/optiscaler-release/extracted/`. Die vollständigen Werkzeuge und Eingabedateien sind Bestandteil des separat angebotenen Quellarchivs beziehungsweise über ihre verlinkten Originalprojekte verfügbar.

## Lizenz

Das Gesamtpaket steht unter **GPL-3.0-only**. Der Lizenztext liegt in `LICENSE`; Komponentenlizenzen liegen in `shipping/optiscaler-live/Licenses/`. OptiScaler: <https://github.com/optiscaler/OptiScaler>. Godot: <https://github.com/godotengine/godot>. AMD- und Intel-Bibliotheken behalten ihre eigenen Lizenzen.

Dieses Projekt ist eine inoffizielle Mod und nicht mit den Herstellern des Spiels, Godot, OptiScaler, AMD, Intel oder Nvidia verbunden. Die Berechtigung zur Weitergabe des veränderten Spiel-Scripts muss vor einer öffentlichen Distribution geklärt sein.
