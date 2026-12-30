@echo off
rem Starts the game. Uses "godot" from PATH, else the winget install folder.
setlocal
set "GODOT="
for /f "delims=" %%G in ('where godot 2^>nul') do if not defined GODOT set "GODOT=%%G"
if not defined GODOT for /f "delims=" %%G in ('dir /b /s "%LOCALAPPDATA%\Microsoft\WinGet\Packages\Godot_v*win64.exe" 2^>nul') do if not defined GODOT set "GODOT=%%G"
if not defined GODOT (
  echo Godot 4.8 was not found. Install it with: winget install GodotEngine.GodotEngine
  pause
  exit /b 1
)
if not exist "%~dp0.godot\global_script_class_cache.cfg" "%GODOT%" --headless --path "%~dp0." --import
start "" "%GODOT%" --path "%~dp0."
