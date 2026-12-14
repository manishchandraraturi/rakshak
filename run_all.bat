@echo off
setlocal
cd /d "%~dp0"

echo [RAKSHAK] Starting OpenVINO CPU AI backend on http://127.0.0.1:8000 ...
start "RAKSHAK OpenVINO Backend" cmd /k "cd /d "%~dp0ai\backend" && call start_backend.bat"

timeout /t 2 /nobreak >nul

if exist "E:\Projects\Godot_Engine\Godot_v4.8-stable_win64.exe" (
	echo [RAKSHAK] Launching Godot 4.8...
	start "" "E:\Projects\Godot_Engine\Godot_v4.8-stable_win64.exe" --path "%~dp0"
) else (
	where godot >nul 2>nul
	if not errorlevel 1 (
		echo [RAKSHAK] Launching Godot from PATH...
		start "" godot --path "%~dp0"
	) else (
		echo [RAKSHAK] Backend is running. Open project.godot in Godot 4.8 and press F5.
	)
)
