@echo off
cd /d "%~dp0"
where node >nul 2>nul || (echo Node.js belum dipasang. Muat turun di https://nodejs.org & pause & exit /b 1)
node server.js --buka
pause
