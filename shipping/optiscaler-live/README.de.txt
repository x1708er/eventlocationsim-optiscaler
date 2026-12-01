EVENTLOCATION SIMULATOR - OPTISCALER LIVE-PATCH

Voraussetzungen:
- Windows-Version des Spiels; unter Linux/SteamOS mit Proton starten.
- Vulkan-faehige GPU und aktueller Treiber.
- Forward+-Renderer, keine Compatibility-/OpenGL-Startoption.
- OptiScaler 0.9.5 (enthalten). DLSS benoetigt unterstuetzte Nvidia-Hardware,
  XeSS entsprechende XeSS-Unterstuetzung. Nicht jede GPU unterstuetzt jedes Backend.

Installation:
Windows: install_optiscaler.bat [Spielordner]
Linux:   ./install_optiscaler.sh [Spielordner]

Deinstallation mit uninstall_optiscaler.bat bzw. uninstall_optiscaler.sh.
Vor der Installation wird die Original-Engine lokal gesichert. Die PCK wird
nur lokal ergaenzt; keine Original-Spieldateien sind in diesem Paket enthalten.
Eine bestehende fremde OptiScaler.dll wird nicht ueberschrieben.

Steam-Startoptionen:
%command% --rendering-method forward_plus

Bedienung:
F8       Native AA / Quality / Balanced / Performance
F7       Schaerfe
Strg+F8  Upscaling/Bilinear
Shift+F8 Motion-Vector-Diagnose
Einfg    OptiScaler-Menue (Backend, Optionen und Diagnose)

VulkanUpscaler=auto in OptiScaler.ini waehlt automatisch ein Backend.
Fuer reproduzierbare Tests kann im OptiScaler-Menue FSR, XeSS oder DLSS
ausgewaehlt werden. Frame Generation ist in dieser Variante nicht aktiviert.
Nach einem Steam-Update Installation erneut ausfuehren. Nicht bei Spielen mit
Anti-Cheat oder anderen DLL-Mods kombinieren, ohne deren Kompatibilitaet zu pruefen.

Lizenzen und Quellen:
Das Gesamtpaket wird unter GNU GPL v3 angeboten. Der vollstaendige Lizenztext liegt unter Licenses/OptiScaler-GPLv3.txt.
Der zugehoerige Quelltext einschliesslich Engine-Aenderungen und Build-Rezept ist
ohne weitere Kosten im selben Release als Quellarchiv verfuegbar. OptiScaler:
https://github.com/optiscaler/OptiScaler (Commit/Release v0.9.5). Godot:
https://github.com/godotengine/godot (4.6.2, veraendert). AMD- und Intel-
Bibliotheken behalten ihre eigenen Lizenzen unter Licenses/; sie sind keine
Copyleft-Komponenten. Keine Originaldateien des Spiels werden weitergegeben.
