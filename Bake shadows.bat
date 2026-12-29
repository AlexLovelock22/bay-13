@echo off
rem Bakes the sun's shadows on both maps again, after moving anything that stands on them. A small window opens while it does.
rem For just one, without waiting at the end: "Bake shadows.bat" yard
setlocal
cd /d "%~dp0"
set "GODOT=C:\Users\kloak\Downloads\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe"
"%GODOT%" --render-thread safe --windowed --resolution 640x360 --path . -s tools/bake_sun.gd -- %1 2>nul | findstr /b "SUN"
if "%~1"=="" pause
