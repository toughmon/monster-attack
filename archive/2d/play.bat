@echo off
for /f "delims=" %%i in ('where godot') do (
  start "" "%%~dpiGodot_v4.8-stable_win64.exe" --path "%~dp0."
  exit /b
)
echo Godot 4.8 was not found on PATH.
pause
