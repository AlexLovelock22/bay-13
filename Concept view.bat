@echo off
rem Looks at the breaker's yard from where its concept was drawn. Space shows the concept over it, the wheel fades it, Esc closes.
rem "Concept view.bat" --shot name   saves pictures in builds\concept instead.
cd /d "%~dp0"
if not defined GODOT set "GODOT=%USERPROFILE%\Downloads\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe"
"%GODOT%" --render-thread safe --path . -s tools/concept_view.gd -- %* 2>nul | findstr /b "CONCEPT"
