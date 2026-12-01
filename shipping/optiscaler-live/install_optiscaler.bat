@echo off
setlocal EnableExtensions

set "GAME_DIR=%~1"
if "%GAME_DIR%"=="" set "GAME_DIR=C:\Program Files (x86)\Steam\steamapps\common\EVENTLOCATION SIMULATOR"
set "PACKAGE_DIR=%~dp0"

if not exist "%GAME_DIR%\EventlocationSimulator.pck" (
    echo Spielordner nicht gefunden: %GAME_DIR%
    exit /b 1
)
if exist "%GAME_DIR%\OptiScaler.dll" (
    echo Abbruch: Im Spielordner existiert bereits OptiScaler.dll.
    echo Diese Datei wird nicht ueberschrieben. Entferne zuerst den anderen DLL-Mod.
    exit /b 1
)

for %%F in (EventlocationSimulator.exe OptiScaler.dll OptiScaler.ini amd_fidelityfx_loader_vk.dll amd_fidelityfx_upscaler_vk.dll libxess.dll display_settings.gdc Patch-Pck.ps1) do (
    if not exist "%PACKAGE_DIR%%%F" (
        echo Fehlende Paketdatei: %PACKAGE_DIR%%%F
        exit /b 1
    )
)

if not exist "%GAME_DIR%\EventlocationSimulator.exe.original" (
    mklink /h "%GAME_DIR%\EventlocationSimulator.exe.original" "%GAME_DIR%\EventlocationSimulator.exe" >nul 2>&1
    if errorlevel 1 copy /y "%GAME_DIR%\EventlocationSimulator.exe" "%GAME_DIR%\EventlocationSimulator.exe.original" >nul || exit /b 1
)

copy /y "%PACKAGE_DIR%EventlocationSimulator.exe" "%GAME_DIR%\EventlocationSimulator.exe" >nul || exit /b 1
copy /y "%PACKAGE_DIR%OptiScaler.dll" "%GAME_DIR%\OptiScaler.dll" >nul || exit /b 1
copy /y "%PACKAGE_DIR%OptiScaler.ini" "%GAME_DIR%\OptiScaler.ini" >nul || exit /b 1
copy /y "%PACKAGE_DIR%amd_fidelityfx_loader_vk.dll" "%GAME_DIR%\amd_fidelityfx_loader_vk.dll" >nul || exit /b 1
copy /y "%PACKAGE_DIR%amd_fidelityfx_upscaler_vk.dll" "%GAME_DIR%\amd_fidelityfx_upscaler_vk.dll" >nul || exit /b 1
copy /y "%PACKAGE_DIR%libxess.dll" "%GAME_DIR%\libxess.dll" >nul || exit /b 1

powershell -NoProfile -ExecutionPolicy Bypass -File "%PACKAGE_DIR%Patch-Pck.ps1" -Action patch -PckPath "%GAME_DIR%\EventlocationSimulator.pck" -GdcPath "%PACKAGE_DIR%display_settings.gdc" || exit /b 1

echo.
echo OptiScaler-Live-Patch installiert.
echo.
echo Steam-Startoptionen:
echo %%command%% --rendering-method forward_plus
echo.
echo F8: Qualitaet, F7: Schaerfe, Strg+F8: Upscaling aus/an
echo Einfg: OptiScaler-Menue mit Backend-Auswahl fuer FSR, XeSS oder DLSS
exit /b 0
