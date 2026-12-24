@echo off
cd /d "%~dp0"
where git >nul 2>nul || (echo Git belum dipasang. Muat turun di https://git-scm.com & pause & exit /b 1)
git pull --ff-only
echo.
echo Tutup pejabat kalau masih dibuka, kemudian buka semula dengan Buka Pejabat.bat
pause
