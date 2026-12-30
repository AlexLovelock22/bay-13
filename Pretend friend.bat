@echo off
rem Somebody to be friends with, to try it out alone: another test player on this computer's development server (tools/pretend_friend.gd).
rem Start "Development server.bat" first, or run the game from Godot. Close this window to stop them. --who=3 after it is a different one.
title Bay 13: pretend friend
if not defined GODOT set "GODOT=%USERPROFILE%\Downloads\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe"
"%GODOT%" --headless --path "%~dp0." --script res://tools/pretend_friend.gd -- %*
pause
