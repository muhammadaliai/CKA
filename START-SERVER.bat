@echo off
echo ==========================================
echo   CKA Study Guide Server (this PC only)
echo   Open:  http://localhost:8000
echo ==========================================
start "" http://localhost:8000
python -m http.server 8000 --directory "%~dp0" --bind 127.0.0.1 2>nul
if errorlevel 1 echo Server is already running - browser opened. You can close this window.
pause