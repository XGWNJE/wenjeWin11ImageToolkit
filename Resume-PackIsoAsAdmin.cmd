@echo off
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo [ERROR] Please right-click this file and select "Run as administrator".
    pause
    exit /b 1
)
echo ==================================================
echo  Resume: Export WIMs + Pack ISO
echo ==================================================
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\Build-CustomIso.ps1" -ResumeFromExport
if %errorlevel% neq 0 (
    echo [FAILED] Resume failed. Check logs\build-iso.log
    pause
    exit /b 1
)
echo.
echo [DONE] ISO build completed. Check logs\build-iso.log for output path.
pause
