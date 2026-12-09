@echo off
setlocal
pushd "%~dp0"
set "GODOT_DL=C:\Users\admin\Downloads\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe"
set "GODOT_WG=%LOCALAPPDATA%\Microsoft\WinGet\Packages\GodotEngine.GodotEngine_Microsoft.Winget.Source_8wekyb3d8bbwe\Godot_v4.7.2-stable_win64.exe"

if exist "%GODOT_WG%" (
    start "" "%GODOT_WG%" --path "%CD%"
) else if exist "%GODOT_DL%" (
    start "" "%GODOT_DL%" --path "%CD%"
) else (
    start "" godot --path "%CD%"
)
popd
