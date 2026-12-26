@echo off
rem Runs everything on this computer: the database, accounts and a match server (tools/dev.ps1). None of it is the live server.
rem The first time, it fetches PostgreSQL. Options can go after it, such as --fill=3 for bots up to 3 a side.
title Bay 13: development server
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\dev.ps1" %*
pause
