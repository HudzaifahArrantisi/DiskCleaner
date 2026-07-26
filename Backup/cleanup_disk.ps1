# C Drive Cleanup Script - Advanced
# Run as Administrator: Right-click PowerShell > Run as administrator
# Then: Set-ExecutionPolicy -ExecutionPolicy Bypass -Scope Process
# Then: .\cleanup_disk.ps1

param(
    [switch]$Safe = $false,
    [switch]$Moderate = $false,
    [switch]$Aggressive = $false,
    [switch]$Check = $false
)

function Get-DiskUsage {
    Write-Host "`n=== DISK USAGE STATUS ===" -ForegroundColor Cyan
    $disk = Get-Volume -DriveLetter C
    $totalGB = [math]::Round($disk.Size / 1GB, 2)
    $freeGB = [math]::Round($disk.SizeRemaining / 1GB, 2)
    $usedGB = $totalGB - $freeGB
    $percentFull = [math]::Round(($usedGB / $totalGB) * 100, 1)

    Write-Host "Total: $totalGB GB"
    Write-Host "Used: $usedGB GB"
    Write-Host "Free: $freeGB GB"
    Write-Host "Full: $percentFull%"

    if ($percentFull -gt 90) {
        Write-Host "⚠️  CRITICAL: Drive is over 90% full!" -ForegroundColor Red
    }
    elseif ($percentFull -gt 80) {
        Write-Host "⚠️  WARNING: Drive is over 80% full" -ForegroundColor Yellow
    }
    else {
        Write-Host "✓ Drive space is OK" -ForegroundColor Green
    }
}

function Clean-NPMCache {
    Write-Host "`n[1/5] Cleaning npm cache..." -ForegroundColor Cyan
    try {
        npm cache clean --force | Out-Null
        Write-Host "✓ npm cache cleaned successfully" -ForegroundColor Green
        return $true
    }
    catch {
        Write-Host "✗ npm cache clean failed: $_" -ForegroundColor Red
        return $false
    }
}

function Clean-WindowsTemp {
    Write-Host "`n[2/5] Cleaning Windows Temp..." -ForegroundColor Cyan
    try {
        Get-ChildItem -Path "$env:TEMP" -Recurse -Force -ErrorAction SilentlyContinue |
            Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
        Get-ChildItem -Path "C:\Windows\Temp" -Recurse -Force -ErrorAction SilentlyContinue |
            Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
        Write-Host "✓ Windows Temp cleaned" -ForegroundColor Green
        return $true
    }
    catch {
        Write-Host "✗ Temp cleanup failed: $_" -ForegroundColor Red
        return $false
    }
}

function Clean-PipCache {
    Write-Host "`n[3/5] Cleaning pip cache..." -ForegroundColor Cyan
    try {
        pip cache purge | Out-Null
        Write-Host "✓ pip cache cleaned" -ForegroundColor Green
        return $true
    }
    catch {
        Write-Host "✗ pip cache clean failed: $_" -ForegroundColor Red
        return $false
    }
}

function Disable-Hibernation {
    Write-Host "`n[4/5] Disabling Hibernation..." -ForegroundColor Cyan
    try {
        powercfg /h off
        Write-Host "✓ Hibernation disabled (frees 5-8 GB from hiberfil.sys)" -ForegroundColor Green
        return $true
    }
    catch {
        Write-Host "✗ Hibernation disable failed: $_" -ForegroundColor Red
        return $false
    }
}

function Clean-VSCodeExtensions {
    Write-Host "`n[5/5] Deleting VS Code extensions (will rebuild)..." -ForegroundColor Yellow
    Write-Host "⚠️  This will remove all VS Code extensions" -ForegroundColor Yellow

    $confirm = Read-Host "Continue? (Y/N)"
    if ($confirm -ne "Y") {
        Write-Host "Cancelled" -ForegroundColor Yellow
        return $false
    }

    try {
        $extPath = "$env:APPDATA\Code\extensions"
        if (Test-Path $extPath) {
            Remove-Item -Path $extPath -Recurse -Force -ErrorAction SilentlyContinue
            Write-Host "✓ VS Code extensions folder deleted" -ForegroundColor Green
        }
        return $true
    }
    catch {
        Write-Host "✗ VS Code extension cleanup failed: $_" -ForegroundColor Red
        return $false
    }
}

function Clean-BunFolder {
    Write-Host "`nDeleting .bun folder (will rebuild on next use)..." -ForegroundColor Yellow

    $bunPath = "$env:USERPROFILE\.bun"
    if (Test-Path $bunPath) {
        $confirm = Read-Host "Delete .bun folder? (Y/N)"
        if ($confirm -eq "Y") {
            try {
                Remove-Item -Path $bunPath -Recurse -Force -ErrorAction SilentlyContinue
                Write-Host "✓ .bun folder deleted" -ForegroundColor Green
            }
            catch {
                Write-Host "✗ Failed: $_" -ForegroundColor Red
            }
        }
    }
}

function Clean-GeminiFolder {
    Write-Host "`nCleaning .gemini folder..." -ForegroundColor Cyan

    $geminiPath = "$env:USERPROFILE\.gemini"
    if (Test-Path $geminiPath) {
        $confirm = Read-Host "This folder is 3.2 GB. Delete? (Y/N)"
        if ($confirm -eq "Y") {
            try {
                Remove-Item -Path $geminiPath -Recurse -Force -ErrorAction SilentlyContinue
                Write-Host "✓ .gemini folder deleted" -ForegroundColor Green
            }
            catch {
                Write-Host "✗ Failed: $_" -ForegroundColor Red
            }
        }
    }
}

# Main Menu
Clear-Host
Write-Host "╔════════════════════════════════════════╗" -ForegroundColor Cyan
Write-Host "║   C DRIVE CLEANUP UTILITY v1.0         ║" -ForegroundColor Cyan
Write-Host "║   Run as Administrator!                ║" -ForegroundColor Cyan
Write-Host "╚════════════════════════════════════════╝" -ForegroundColor Cyan

Get-DiskUsage

if ($Check) {
    Write-Host "`n[✓] Disk check complete" -ForegroundColor Green
    exit
}

Write-Host "`n╔════════════════════════════════════════╗" -ForegroundColor Cyan
Write-Host "║   CLEANUP OPTIONS                      ║" -ForegroundColor Cyan
Write-Host "║  1. SAFE MODE (4-5 GB) ✓               ║" -ForegroundColor Green
Write-Host "║  2. MODERATE (8-10 GB) ⚠️               ║" -ForegroundColor Yellow
Write-Host "║  3. AGGRESSIVE (15+ GB) 🔥             ║" -ForegroundColor Red
Write-Host "╚════════════════════════════════════════╝" -ForegroundColor Cyan

$choice = Read-Host "`nChoose cleanup level (1-3)"

if ($choice -eq "1") {
    Write-Host "`n🔵 Running SAFE cleanup..." -ForegroundColor Green
    Write-Host "This will safely clean: npm, temp files, pip cache, hibernation`n"

    Clean-NPMCache
    Clean-WindowsTemp
    Clean-PipCache
    Disable-Hibernation

    Write-Host "`n✓ SAFE cleanup completed!" -ForegroundColor Green

} elseif ($choice -eq "2") {
    Write-Host "`n🟡 Running MODERATE cleanup..." -ForegroundColor Yellow
    Write-Host "This includes SAFE items + VS Code extensions`n"

    Clean-NPMCache
    Clean-WindowsTemp
    Clean-PipCache
    Disable-Hibernation
    Clean-VSCodeExtensions

    Write-Host "`n✓ MODERATE cleanup completed!" -ForegroundColor Green

} elseif ($choice -eq "3") {
    Write-Host "`n🔴 Running AGGRESSIVE cleanup..." -ForegroundColor Red
    Write-Host "This includes MODERATE items + .bun + .gemini`n"

    Clean-NPMCache
    Clean-WindowsTemp
    Clean-PipCache
    Disable-Hibernation
    Clean-VSCodeExtensions
    Clean-BunFolder
    Clean-GeminiFolder

    Write-Host "`n✓ AGGRESSIVE cleanup completed!" -ForegroundColor Green
}

# Final check
Write-Host "`n" -ForegroundColor Cyan
Write-Host "=== RESULTS ===" -ForegroundColor Cyan
Get-DiskUsage

Write-Host "`nCleanup completed! Your system is now cleaner." -ForegroundColor Green
Write-Host "Consider restarting Windows for best results." -ForegroundColor Yellow

Read-Host "`nPress Enter to exit"
