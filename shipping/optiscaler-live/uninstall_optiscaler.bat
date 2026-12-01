@echo off
setlocal EnableExtensions
set "GAME_DIR=%~1"
if "%GAME_DIR%"=="" set "GAME_DIR=C:\Program Files (x86)\Steam\steamapps\common\EVENTLOCATION SIMULATOR"
set "PACKAGE_DIR=%~dp0"

powershell -NoProfile -ExecutionPolicy Bypass -File "%PACKAGE_DIR%Patch-Pck.ps1" -Action restore -PckPath "%GAME_DIR%\EventlocationSimulator.pck" || exit /b 1
if exist "%GAME_DIR%\EventlocationSimulator.exe.original" (
    copy /y "%GAME_DIR%\EventlocationSimulator.exe.original" "%GAME_DIR%\EventlocationSimulator.exe" >nul || exit /b 1
    del "%GAME_DIR%\EventlocationSimulator.exe.original"
)
del "%GAME_DIR%\OptiScaler.dll" "%GAME_DIR%\OptiScaler.ini" "%GAME_DIR%\amd_fidelityfx_loader_vk.dll" "%GAME_DIR%\amd_fidelityfx_upscaler_vk.dll" "%GAME_DIR%\libxess.dll" 2>nul

echo OptiScaler-Live-Patch deinstalliert.
