@echo off
rem Rebuilds the breaker's yard's ground, after changing tools\shape_yard.py where its bridges go in build\yard.gd,
rem or what stands on it, with E in the test area.
setlocal
cd /d "%~dp0"
set "GODOT=C:\Users\kloak\Downloads\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe"
set "PYTHON=C:\Program Files\Blender Foundation\Blender 5.0\5.0\python\bin\python.exe"
if not exist builds mkdir builds
"%PYTHON%" tools\shape_yard.py builds || goto failed
"%GODOT%" --headless --path . -s tools/build_canyon.gd -- builds/yard_height_2048.r16 builds/yard_rockmask_2048.png 140 20 10 yard 2>nul | findstr /b "CANYON" > "%TEMP%\bay13_yard.txt"
type "%TEMP%\bay13_yard.txt"
findstr /c:"CANYON scene OK" "%TEMP%\bay13_yard.txt" >nul || goto failed
echo Pressing wheels into its roads...
"%PYTHON%" tools\make_yard_roads.py >nul || goto failed
"%GODOT%" --headless --path . --import >nul 2>nul
echo Placing its grass and stones...
"%GODOT%" --headless --path . -s tools/scatter.gd 2>nul | findstr /b "SCATTER"
echo Baking its shadows...
call "Bake shadows.bat" yard
echo Done. Restart the game and press Shift+Y.
if "%~1"=="" pause
exit /b 0

:failed
echo That didn't work, so see the message above.
if "%~1"=="" pause
exit /b 1
