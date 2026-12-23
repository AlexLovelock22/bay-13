@echo off
rem Hosts a match on this computer that friends elsewhere can join (tools/host.gd). Press Enter in this window to stop it.
rem Options can go after it, such as --fill=3 for bots up to 3 a side.
title Bay 13: hosting
if not defined GODOT set "GODOT=%USERPROFILE%\Downloads\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe"
"%GODOT%" --headless --path "%~dp0." --script res://tools/host.gd -- %*
pause
