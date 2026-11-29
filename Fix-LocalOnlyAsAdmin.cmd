@echo off
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo [ERROR] Please right-click this file and select "Run as administrator".
    pause
    exit /b 1
)
echo ==================================================
echo  Fix local Bluetooth / GameBar focus popup
echo ==================================================
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\Fix-LocalBluetoothGameBarPopup.ps1"
if %errorlevel% neq 0 (
    echo [WARN] Partial errors occurred. Check logs\local-fix.log
    pause
    exit /b 1
)
echo [OK] Done. Please sign out or reboot to take full effect.
pause
