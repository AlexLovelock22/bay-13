@echo off
rem Starts a Bay 13 server on this computer, with no window but this one. Close it to stop the server.
rem Set GODOT to wherever Godot is if it isn't here. Options can go after it: server.bat --fill=6 --port=8442
if not defined GODOT set "GODOT=%USERPROFILE%\Downloads\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe"
"%GODOT%" --headless --path "%~dp0." res://net/server.tscn -- %*
pause
