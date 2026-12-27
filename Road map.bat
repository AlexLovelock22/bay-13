@echo off
rem Opens ROADMAP.html so that its boxes save themselves when they're clicked. Close the "Bay 13 road map" window when you're done.
start "Bay 13 road map" /min powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\road_map.ps1"
