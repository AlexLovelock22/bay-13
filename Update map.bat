@echo off
rem Rebuilds the river map from the World Machine heightmap. Double-click it and answer, or: "Update map.bat" 100 20 5
setlocal
cd /d "%~dp0"
set "GODOT=C:\Users\kloak\Downloads\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe"
set "FROM=C:\Users\kloak\Work\da3\terrain\wm_v2"
set "HEIGHTS=%FROM%\dam_wm_height_2048.r16"
set "ROCK=%FROM%\dam_wm_rockmask_2048.png"
set "LAST=builds\last_map.txt"
set "TALL=70"
set "WATER=20"
set "SMOOTH=10"
if exist "%LAST%" for /f "usebackq tokens=1-3" %%a in ("%LAST%") do (
	set "TALL=%%a"
	set "WATER=%%b"
	if not "%%c"=="" set "SMOOTH=%%c"
)

for %%f in ("%GODOT%" "%HEIGHTS%" "%ROCK%") do if not exist "%%~f" (echo Can't find %%~f & goto failed)

if not "%~1"=="" (
	set "TALL=%~1"
	if not "%~2"=="" set "WATER=%~2"
	if not "%~3"=="" set "SMOOTH=%~3"
	goto build
)
echo.
echo  This rebuilds the river map from your World Machine heightmap.
echo  The map before it is kept in builds\map_before.
echo  Press Enter to keep the number in brackets.
echo.
set /p "TALL=  How tall, in metres, lowest to highest [%TALL%]: "
set /p "WATER=  Water level, 0 to 90, higher is wetter [%WATER%]: "
set /p "SMOOTH=  Smoothness of the driving ground, 0 to 20, cliffs stay rough [%SMOOTH%]: "

:build
if not exist builds mkdir builds
if not exist builds\map_before mkdir builds\map_before
if exist maps\canyon.scn copy /y maps\canyon.* builds\map_before\ >nul
echo.
echo  Building...
"%GODOT%" --headless --path . -s tools/build_canyon.gd -- "%HEIGHTS%" "%ROCK%" "%TALL%" "%WATER%" "%SMOOTH%" 2>nul | findstr /b "CANYON" > "%TEMP%\bay13_map.txt"
type "%TEMP%\bay13_map.txt"
findstr /c:"CANYON scene OK" "%TEMP%\bay13_map.txt" >nul || goto failed
echo  Baking its shadows...
call "Bake shadows.bat" river
>"%LAST%" echo %TALL% %WATER% %SMOOTH%
echo.
echo  Done: %TALL% m tall, water at %WATER%, smoothness %SMOOTH%. Restart the game and press Shift+T.
if "%~1"=="" pause
exit /b 0

:failed
echo.
echo  That didn't work, so see the message above.
if "%~1"=="" pause
exit /b 1
