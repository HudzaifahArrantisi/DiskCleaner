@echo off
REM C Drive Cleanup Commands - Run as Administrator
REM Generated: 14 June 2026

setlocal enabledelayedexpansion

echo ============================================
echo C DRIVE CLEANUP UTILITY
echo ============================================
echo.
echo Current Status:
for /f "tokens=3" %%A in ('dir C:\ ^| find "bytes free"') do set free=%%A
echo Free Space: %free%
echo.

echo.
echo CLEANUP OPTIONS:
echo 1. Clean npm cache (1.5 GB) - LOW RISK
echo 2. Clear Windows Temp (1 GB) - LOW RISK
echo 3. Clear Browser cache - LOW RISK
echo 4. Run Windows Disk Cleanup - LOW RISK
echo 5. Disable Hibernation (5-8 GB) - LOW RISK
echo 6. Delete all temp files (Aggressive) - MEDIUM RISK
echo 7. Clear pip/Python cache (500 MB) - LOW RISK
echo 8. ALL SAFE CLEANUPS (1-5) - RECOMMENDED
echo 9. Check disk usage
echo 0. Exit
echo.

set /p choice="Enter your choice (0-9): "

if "%choice%"=="1" goto npm_clean
if "%choice%"=="2" goto temp_clean
if "%choice%"=="3" goto browser_cache
if "%choice%"=="4" goto disk_cleanup
if "%choice%"=="5" goto hibernation
if "%choice%"=="6" goto aggressive
if "%choice%"=="7" goto pip_clean
if "%choice%"=="8" goto all_safe
if "%choice%"=="9" goto check_disk
if "%choice%"=="0" goto end
goto invalid

:npm_clean
echo.
echo [1] Cleaning npm cache...
call npm cache clean --force
echo Done! Cleaned npm cache
timeout /t 3
cls
goto menu

:temp_clean
echo.
echo [2] Clearing Windows Temp...
REM Run as admin required
del /s /q "%TEMP%\*.*" 2>nul
del /s /q "C:\Windows\Temp\*.*" 2>nul
echo Done! Cleared temp files
timeout /t 3
cls
goto menu

:browser_cache
echo.
echo [3] Browser Cache - Manual Step Required
echo.
echo FIREFOX: Open Firefox, press Ctrl+H, delete everything
echo CHROME: Open Chrome, press Ctrl+H, delete everything
echo.
echo Press any key when done...
pause
cls
goto menu

:disk_cleanup
echo.
echo [4] Running Windows Disk Cleanup...
cleanmgr
cls
goto menu

:hibernation
echo.
echo [5] Disabling Hibernation (frees 5-8 GB)...
powercfg /h off
echo Done! Hibernation disabled (frees hiberfil.sys)
timeout /t 3
cls
goto menu

:pip_clean
echo.
echo [7] Clearing Python pip cache...
pip cache purge
echo Done! Cleared pip cache
timeout /t 3
cls
goto menu

:all_safe
echo.
echo Running ALL SAFE CLEANUPS...
echo.
echo Step 1/4: npm cache...
call npm cache clean --force
echo.
echo Step 2/4: Windows Temp...
del /s /q "%TEMP%\*.*" 2>nul
echo.
echo Step 3/4: Python pip...
pip cache purge
echo.
echo Step 4/4: Disable Hibernation...
powercfg /h off
echo.
echo All safe cleanups done!
timeout /t 3
cls
goto menu

:aggressive
echo.
echo WARNING: Aggressive cleanup - may break some apps!
echo This will delete VS Code extensions folder
echo.
set /p confirm="Continue? (Y/N): "
if /i "%confirm%"=="Y" (
    rmdir /s /q "%APPDATA%\Code\extensions" 2>nul
    echo Done! VS Code will reinstall extensions on next launch
) else (
    echo Cancelled
)
timeout /t 3
cls
goto menu

:check_disk
echo.
echo C Drive Usage:
wmic logicaldisk get name,size,freespace,freespace | find "C:"
echo.
powershell -Command "Get-ChildItem -Path 'C:\Users\DELL' -Directory | ForEach-Object { @{Folder=\$_.Name; SizeGB=[math]::Round((Get-ChildItem -Path \$_.FullName -Recurse -File -ErrorAction SilentlyContinue | Measure-Object -Property Length -Sum).Sum / 1GB, 2) } } | Sort-Object SizeGB -Descending | Format-Table @{Name='Folder';Expression={[string]\$_.Folder}}, @{Name='Size(GB)';Expression={\$_.SizeGB}} | Out-String"
echo.
pause
cls
goto menu

:invalid
echo Invalid choice. Please try again.
timeout /t 2
cls
goto menu

:menu
goto option_menu

:option_menu
cls
echo.
echo CLEANUP OPTIONS:
echo 1. Clean npm cache (1.5 GB) - LOW RISK
echo 2. Clear Windows Temp (1 GB) - LOW RISK
echo 3. Clear Browser cache - LOW RISK
echo 4. Run Windows Disk Cleanup - LOW RISK
echo 5. Disable Hibernation (5-8 GB) - LOW RISK
echo 6. Delete VS Code extensions - MEDIUM RISK
echo 7. Clear pip/Python cache (500 MB) - LOW RISK
echo 8. RUN ALL SAFE CLEANUPS (1,2,5,7) - RECOMMENDED
echo 9. Check disk usage
echo 0. Exit
echo.
set /p choice="Enter your choice (0-9): "
if "%choice%"=="1" goto npm_clean
if "%choice%"=="2" goto temp_clean
if "%choice%"=="3" goto browser_cache
if "%choice%"=="4" goto disk_cleanup
if "%choice%"=="5" goto hibernation
if "%choice%"=="6" goto aggressive
if "%choice%"=="7" goto pip_clean
if "%choice%"=="8" goto all_safe
if "%choice%"=="9" goto check_disk
if "%choice%"=="0" goto end
goto invalid

:end
echo.
echo Thank you for using C Drive Cleanup Utility!
echo Please run again in the future to maintain disk space.
echo.
pause
exit /b 0
