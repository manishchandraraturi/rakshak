@echo off
setlocal
rem RAKSHAK AI backend launcher. Run this file with a double click.
cd /d "%~dp0"

where python >nul 2>nul
if errorlevel 1 (
	echo Python was not found on PATH. Install Python 3.10+ and try again.
	pause
	exit /b 1
)

if not exist ".deps_installed" (
	echo Installing backend requirements...
	python -m pip install -r requirements.txt
	if errorlevel 1 (
		echo Requirement install failed.
		pause
		exit /b 1
	)
	echo installed > ".deps_installed"
)

echo Starting RAKSHAK AI backend on http://127.0.0.1:8000
python -m uvicorn main:app --host 127.0.0.1 --port 8000
pause
