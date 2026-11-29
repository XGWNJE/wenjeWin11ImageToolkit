@echo off
net session >nul 2>&1
if %errorlevel% neq 0 (
    echo [ERROR] Please right-click this file and select "Run as administrator".
    pause
    exit /b 1
)
if not exist "%~dp0local.config.json" (
    echo [ERROR] local.config.json not found. Copy config.example.json to local.config.json first.
    pause
    exit /b 1
)
echo ==================================================
echo  1/2 Fix local Bluetooth / GameBar focus popup
echo ==================================================
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\Fix-LocalBluetoothGameBarPopup.ps1"
if %errorlevel% neq 0 (
    echo [WARN] Local fix reported partial errors. Check logs\local-fix.log
) else (
    echo [OK] Local fix completed.
)
echo.
echo ==================================================
echo  2/2 Build optimized Win11 ISO
echo      (Takes 5-15 min, do not close this window)
echo ==================================================
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\Build-CustomIso.ps1"
if %errorlevel% neq 0 (
    echo [FAILED] ISO build failed. Check logs\build-iso.log
    pause
    exit /b 1
)
echo.
echo [DONE] ISO build completed. Check logs\build-iso.log for output path.
pause
