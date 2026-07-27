# ============================================================
# DISK GARBAGE CLEANER v1.2.5
# Consolidated Interactive Cleaner dengan Dry-run, Logging, Safety Rating & Analysis
# Requires: Administrator privileges (auto-elevates)
# ============================================================

#Requires -Version 5.0
[CmdletBinding()]
param()

# ============================================================
# 1. AUTO ADMIN ELEVATION
# ============================================================
if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    Write-Host "[!]  Elevating to Administrator..." -ForegroundColor Yellow
    $scriptPath = $MyInvocation.MyCommand.Path
    if (-not $scriptPath) { $scriptPath = $PSCommandPath }
    if (-not $scriptPath) { $scriptPath = $args[0] }
    Start-Process PowerShell -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$scriptPath`"" -WindowStyle Normal -Wait
    exit
}

# ============================================================
# 2. GLOBAL VARIABLES
# ============================================================
$LogFolder = "C:\Users\$env:USERNAME\DiskCleaner_Log"
$LogFile = "$LogFolder\cleaner_$(Get-Date -Format 'yyyyMMdd').log"
$ScanResults = @()
$DiskBefore = $null
$DiskAfter = $null
$LargeFilesResult = $null
$LargeFilesMinMB = 50

# Create log folder
if (-not (Test-Path $LogFolder)) {
    New-Item -Path $LogFolder -ItemType Directory -Force | Out-Null
}

# ============================================================
# 3. HELPER FUNCTIONS
# ============================================================

function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $logMessage = "[$timestamp] [$Level] $Message"
    Add-Content -Path $LogFile -Value $logMessage -ErrorAction SilentlyContinue
    Write-Host $logMessage -ForegroundColor $(if ($Level -eq "ERROR") { "Red" } elseif ($Level -eq "SUCCESS") { "Green" } else { "Gray" })
}

function Get-DiskStatus {
    try {
        $disk = Get-Volume -DriveLetter C -ErrorAction Stop
        return @{
            Total = [math]::Round($disk.Size / 1GB, 2)
            Used = [math]::Round(($disk.Size - $disk.SizeRemaining) / 1GB, 2)
            Free = [math]::Round($disk.SizeRemaining / 1GB, 2)
            PercentFull = [math]::Round((($disk.Size - $disk.SizeRemaining) / $disk.Size) * 100, 1)
            PercentFree = [math]::Round(($disk.SizeRemaining / $disk.Size) * 100, 1)
        }
    }
    catch {
        return $null
    }
}

function Get-FolderSize {
    param([string]$Path)
    try {
        if (-not (Test-Path $Path)) { return 0 }
        $size = (Get-ChildItem -Path $Path -Recurse -Force -ErrorAction SilentlyContinue |
                 Measure-Object -Property Length -Sum | Select-Object -ExpandProperty Sum)
        if ($size) { return [math]::Round($size / 1MB, 0) } else { return 0 }
    }
    catch { return 0 }
}

function Format-Size {
    param([double]$Bytes)
    if ($Bytes -gt 1GB) { return "$([math]::Round($Bytes / 1GB, 1)) GB" }
    elseif ($Bytes -gt 1MB) { return "$([math]::Round($Bytes / 1MB, 0)) MB" }
    else { return "$([math]::Round($Bytes / 1KB, 0)) KB" }
}

function Get-SafetyRating {
    param([string]$Type)
    $low = @("chrome_cache", "firefox_cache", "edge_cache", "brave_cache", "opera_cache", "browser_cache",
             "user_temp", "windows_temp", "prefetch", "cbs_logs", "crash_dumps", "windows_update", "recycle",
             "slack_cache", "teams_cache", "discord_cache", "spotify_cache", "whatsapp_cache", "app_cache", "vs_cache", "zoom")
    $medium = @("npm", "pip", "yarn", "pnpm", "nuget", "composer", "maven", "gradle", "go_modules", "platformio",
                "flutter", "flutter_build", "vs_binobj", "jetbrains_cache", "ide_cache", "vs_extensions", "bun", "gemini", "canva", "android_sdk")

    if ($Type -in $low) { return @{ Risk = "LOW"; Emoji = "[L]"; Order = 1 } }
    elseif ($Type -in $medium) { return @{ Risk = "MEDIUM"; Emoji = "[M]"; Order = 2 } }
    else { return @{ Risk = "HIGH"; Emoji = "[H]"; Order = 3 } }
}

function Resolve-WildcardPath {
    param([string]$Path)
    if ($Path -like "*`**") {
        $parts = $Path -split '\\'
        $currentPaths = @("")

        foreach ($part in $parts) {
            if (-not $part) { continue }

            $nextPaths = @()
            foreach ($curr in $currentPaths) {
                if ($curr -eq "") {
                    $currentPaths = @($part)
                    continue
                }

                $fullSearch = Join-Path $curr $part
                if ($part -like "*`**") {
                    if (Test-Path $curr) {
                        $dirs = Get-ChildItem -Path $curr -Force -ErrorAction SilentlyContinue |
                                Where-Object { $_.Name -like $part }
                        foreach ($d in $dirs) {
                            $nextPaths += $d.FullName
                        }
                    }
                } else {
                    $nextPaths += $fullSearch
                }
            }
            if ($nextPaths.Count -gt 0) {
                $currentPaths = $nextPaths
            }
        }
        return $currentPaths
    } else {
        return @($Path)
    }
}

function Show-ProgressBar {
    param([int]$Current, [int]$Total)
    $percent = [math]::Round(($Current / $Total) * 100)
    $filled = [math]::Round($percent / 5)
    $empty = 20 - $filled
    $bar = "[" + "�" * $filled + "�" * $empty + "]"
    Write-Host "`r$bar $percent% " -NoNewline
}

# ============================================================
# 4. UI FUNCTIONS
# ============================================================

function Show-Header {
    Clear-Host
    Write-Host "+----------------------------------------------------+" -ForegroundColor Cyan
    Write-Host "�         DISK GARBAGE CLEANER v1.2.5                �" -ForegroundColor Cyan
    Write-Host "�              [Administrator Mode]                  �" -ForegroundColor Cyan
    Write-Host "+----------------------------------------------------+" -ForegroundColor Cyan
    Write-Host ""

    $disk = Get-DiskStatus
    if ($disk) {
        $percent = $disk.PercentFull
        $fillCount = [math]::Round($percent / 5)
        $emptyCount = 20 - $fillCount
        $bar = "�" * $fillCount + "�" * $emptyCount

        $color = if ($percent -gt 90) { "Red" } elseif ($percent -gt 80) { "Yellow" } else { "Green" }
        Write-Host "Drive C: [$bar] $($percent)% " -ForegroundColor $color
        Write-Host "Used: $($disk.Used) GB  |  Free: $($disk.Free) GB  |  Total: $($disk.Total) GB" -ForegroundColor Gray
    }
    Write-Host ""
}

function Show-MainMenu {
    Show-Header
    Write-Host "+--- MAIN MENU -------------------------------------+" -ForegroundColor Cyan
    Write-Host "� [1] Scan All Categories                            �" -ForegroundColor Cyan
    Write-Host "� [2] Select Categories to Scan                      �" -ForegroundColor Cyan
    Write-Host "� [3] View Scan Results & Delete                     �" -ForegroundColor Cyan
    Write-Host "� [4] Quick Cleanup (Auto-select Low Risk Caches)    �" -ForegroundColor Cyan
    Write-Host "� [5] Disk Space Analysis (Large Files Scanner)      �" -ForegroundColor Cyan
    Write-Host "� [6] Disk Space Category Breakdown Chart            �" -ForegroundColor Cyan
    Write-Host "� [0] Exit                                           �" -ForegroundColor Cyan
    Write-Host "+----------------------------------------------------+" -ForegroundColor Cyan
    Write-Host ""
}

function Show-CategoryMenu {
    Write-Host "+---------------------------------------------------+" -ForegroundColor Cyan
    Write-Host "� [1] Browser Cache (Chrome, Edge, Firefox, Brave)   �" -ForegroundColor Cyan
    Write-Host "� [2] Windows Temp, SoftwareDistribution & Recycle   �" -ForegroundColor Cyan
    Write-Host "� [3] Dev Caches (npm, pip, nuget, maven, VS build)  �" -ForegroundColor Cyan
    Write-Host "� [4] App Caches (VS Code, JetBrains, Slack, Teams)  �" -ForegroundColor Cyan
    Write-Host "� [9] Scan All Selected                              �" -ForegroundColor Cyan
    Write-Host "� [0] Back to Main Menu                              �" -ForegroundColor Cyan
    Write-Host "+----------------------------------------------------+" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "Enter choices (comma-separated, e.g., '1,2,3'):"
}

# ============================================================
# 5. SCANNER FUNCTIONS
# ============================================================

function Scan-BrowserCache {
    Write-Host "Scanning Browser Caches..." -ForegroundColor Yellow
    $category = "Browser Cache"

    $browsers = @(
        @{ Name = "Chrome Cache"; Path = "$env:LOCALAPPDATA\Google\Chrome\User Data\Default\Cache"; Type = "chrome_cache" },
        @{ Name = "Chrome Code Cache"; Path = "$env:LOCALAPPDATA\Google\Chrome\User Data\Default\Code Cache"; Type = "chrome_cache" },
        @{ Name = "Chrome GPU Cache"; Path = "$env:LOCALAPPDATA\Google\Chrome\User Data\Default\GPUCache"; Type = "chrome_cache" },
        @{ Name = "Chrome Service Worker"; Path = "$env:LOCALAPPDATA\Google\Chrome\User Data\Default\Service Worker"; Type = "chrome_cache" },
        @{ Name = "Edge Cache"; Path = "$env:LOCALAPPDATA\Microsoft\Edge\User Data\Default\Cache"; Type = "edge_cache" },
        @{ Name = "Edge Code Cache"; Path = "$env:LOCALAPPDATA\Microsoft\Edge\User Data\Default\Code Cache"; Type = "edge_cache" },
        @{ Name = "Firefox Cache"; Path = "$env:LOCALAPPDATA\Mozilla\Firefox\Profiles\*\cache2"; Type = "firefox_cache" },
        @{ Name = "Brave Cache"; Path = "$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\User Data\Default\Cache"; Type = "brave_cache" },
        @{ Name = "Opera Cache"; Path = "$env:APPDATA\Opera Software\Opera Stable\Cache"; Type = "opera_cache" }
    )

    foreach ($browser in $browsers) {
        $resolved = Resolve-WildcardPath $browser.Path
        foreach ($p in $resolved) {
            $size = Get-FolderSize $p
            if ($size -gt 0) {
                $rating = Get-SafetyRating $browser.Type
                $itemName = $browser.Name
                if ($p -like "*\Mozilla\Firefox\Profiles\*") {
                    $profileName = Split-Path (Split-Path $p -Parent) -Leaf
                    $itemName = "$($browser.Name) ($profileName)"
                }
                $script:ScanResults += @{
                    No = $script:ScanResults.Count + 1
                    Category = $category
                    Item = $itemName
                    Path = $p
                    SizeMB = $size
                    SizeGB = [math]::Round($size / 1024, 2)
                    Risk = $rating.Risk
                    RiskEmoji = $rating.Emoji
                    Type = $browser.Type
                    Selected = $false
                }
                Write-Host "  ? ${itemName}: $(Format-Size ($size * 1MB))" -ForegroundColor Green
            }
        }
    }
}

function Scan-TempFiles {
    Write-Host "Scanning Temp and System Files..." -ForegroundColor Yellow
    $category = "Temp Files"

    $temps = @(
        @{ Name = "User Temp"; Path = $env:TEMP; Type = "user_temp" },
        @{ Name = "Windows Temp"; Path = "C:\Windows\Temp"; Type = "windows_temp" },
        @{ Name = "Prefetch"; Path = "C:\Windows\Prefetch"; Type = "prefetch" },
        @{ Name = "Windows Update Cache"; Path = "C:\Windows\SoftwareDistribution\Download"; Type = "windows_update" },
        @{ Name = "CBS Logs"; Path = "C:\Windows\Logs\CBS"; Type = "cbs_logs" },
        @{ Name = "Crash Dumps"; Path = "$env:LOCALAPPDATA\CrashDumps"; Type = "crash_dumps" }
    )

    foreach ($temp in $temps) {
        $resolved = Resolve-WildcardPath $temp.Path
        foreach ($p in $resolved) {
            $size = Get-FolderSize $p
            if ($size -gt 0) {
                $rating = Get-SafetyRating $temp.Type
                $script:ScanResults += @{
                    No = $script:ScanResults.Count + 1
                    Category = $category
                    Item = $temp.Name
                    Path = $p
                    SizeMB = $size
                    SizeGB = [math]::Round($size / 1024, 2)
                    Risk = $rating.Risk
                    RiskEmoji = $rating.Emoji
                    Type = $temp.Type
                    Selected = $false
                }
                Write-Host "  * $($temp.Name): $(Format-Size ($size * 1MB))" -ForegroundColor Green
            }
        }
    }

    # Recycle Bin Scanning
    try {
        $shell = New-Object -ComObject Shell.Application
        $recycle = $shell.NameSpace(0xa)
        $recycleSize = 0
        $recycleCount = 0
        foreach ($item in $recycle.Items()) { $recycleSize += [math]::Max(0, $item.Size); $recycleCount++ }
        $recycleMB = [math]::Round($recycleSize / 1MB, 1)
        if ($recycleMB -gt 0) {
            $rating = Get-SafetyRating "recycle"
            $script:ScanResults += @{
                No = $script:ScanResults.Count + 1
                Category = $category
                Item = "Recycle Bin ($($recycleCount) items)"
                Path = "::{645FF040-5081-101B-9F08-00AA002F954E}"
                SizeMB = $recycleMB
                SizeGB = [math]::Round($recycleMB / 1024, 2)
                Risk = $rating.Risk
                RiskEmoji = $rating.Emoji
                Type = "recycle"
                Selected = $false
            }
            Write-Host "  * Recycle Bin ($($recycleCount) items): $(Format-Size ($recycleSize))" -ForegroundColor Green
        }
    } catch {
        Write-Host "  ??  Could not scan Recycle Bin" -ForegroundColor Yellow
    }
}

function Scan-DevCaches {
    Write-Host "Scanning Development Caches & Repos..." -ForegroundColor Yellow
    $category = "Dev Caches"

    $devCaches = @(
        @{ Name = "npm cache (roaming)"; Path = "$env:APPDATA\npm-cache"; Type = "npm" },
        @{ Name = "npm cache (local)"; Path = "$env:LOCALAPPDATA\npm-cache"; Type = "npm" },
        @{ Name = "Yarn cache"; Path = "$env:APPDATA\Yarn\Cache"; Type = "yarn" },
        @{ Name = "pnpm store (local)"; Path = "$env:LOCALAPPDATA\pnpm\store"; Type = "pnpm" },
        @{ Name = "pnpm store (home)"; Path = "$env:USERPROFILE\.pnpm-store"; Type = "pnpm" },
        @{ Name = "NuGet Packages (global)"; Path = "$env:USERPROFILE\.nuget\packages"; Type = "nuget" },
        @{ Name = "NuGet Cache (http)"; Path = "$env:LOCALAPPDATA\NuGet\v3-cache"; Type = "nuget" },
        @{ Name = "NuGet Packages (temp)"; Path = "$env:TEMP\NuGetScratch"; Type = "nuget" },
        @{ Name = "pip cache"; Path = "$env:LOCALAPPDATA\pip\cache"; Type = "pip" },
        @{ Name = "Maven (.m2)"; Path = "$env:USERPROFILE\.m2\repository"; Type = "maven" },
        @{ Name = "Gradle caches"; Path = "$env:USERPROFILE\.gradle\caches"; Type = "gradle" },
        @{ Name = "Gradle Wrapper Dists"; Path = "$env:USERPROFILE\.gradle\wrapper\dists"; Type = "gradle" },
        @{ Name = "Gradle Daemon Logs"; Path = "$env:USERPROFILE\.gradle\daemon"; Type = "gradle" },
        @{ Name = "Composer cache"; Path = "$env:APPDATA\Composer\cache"; Type = "composer" },
        @{ Name = "Go modules cache"; Path = "$env:USERPROFILE\go\pkg\mod\cache"; Type = "go_modules" },
        @{ Name = "PlatformIO Core"; Path = "$env:USERPROFILE\.platformio"; Type = "platformio" },
        @{ Name = "PlatformIO Cache"; Path = "$env:USERPROFILE\.platformio\.cache"; Type = "platformio" },
        @{ Name = "PlatformIO Packages"; Path = "$env:USERPROFILE\.platformio\packages"; Type = "platformio" },
        @{ Name = "PlatformIO Platforms"; Path = "$env:USERPROFILE\.platformio\platforms"; Type = "platformio" }
    )

    foreach ($cache in $devCaches) {
        $resolved = Resolve-WildcardPath $cache.Path
        foreach ($p in $resolved) {
            $size = Get-FolderSize $p
            if ($size -gt 0) {
                $rating = Get-SafetyRating $cache.Type
                $script:ScanResults += @{
                    No = $script:ScanResults.Count + 1
                    Category = $category
                    Item = $cache.Name
                    Path = $p
                    SizeMB = $size
                    SizeGB = [math]::Round($size / 1024, 2)
                    Risk = $rating.Risk
                    RiskEmoji = $rating.Emoji
                    Type = $cache.Type
                    Selected = $false
                }
                Write-Host "  * $($cache.Name): $(Format-Size ($size * 1MB))" -ForegroundColor Green
            }
        }
    }

    # Android Studio Caches
    $androidStudioCaches = Resolve-WildcardPath "$env:APPDATA\Google\AndroidStudio*"
    foreach ($asc in $androidStudioCaches) {
        $size = Get-FolderSize $asc
        if ($size -gt 0) {
            $rating = Get-SafetyRating "gradle"
            $folderName = Split-Path $asc -Leaf
            $script:ScanResults += @{
                No = $script:ScanResults.Count + 1
                Category = $category
                Item = "Android Studio Cache ($folderName)"
                Path = $asc
                SizeMB = $size
                SizeGB = [math]::Round($size / 1024, 2)
                Risk = $rating.Risk
                RiskEmoji = $rating.Emoji
                Type = "gradle"
                Selected = $false
            }
            Write-Host "  ? Android Studio Cache ($folderName): $(Format-Size ($size * 1MB))" -ForegroundColor Green
        }
    }

    # Visual Studio Project bin/obj/.vs subfolders (Catastrophe Bug Fixed)
    $reposPath = "$env:USERPROFILE\source\repos"
    if (Test-Path $reposPath) {
        $projects = Get-ChildItem -Path $reposPath -Directory -Force -ErrorAction SilentlyContinue
        foreach ($proj in $projects) {
            $totalBinObj = 0
            $foundFolders = @()
            foreach ($folder in @("bin", "obj", ".vs")) {
                $p = Join-Path $proj.FullName $folder
                $sz = Get-FolderSize $p
                if ($sz -gt 0) {
                    $totalBinObj += $sz
                    $foundFolders += $folder
                }
            }
            if ($totalBinObj -gt 0) {
                $rating = Get-SafetyRating "vs_binobj"
                $foldersList = $foundFolders -join "/"
                $script:ScanResults += @{
                    No = $script:ScanResults.Count + 1
                    Category = $category
                    Item = "VS Build Artifacts ($foldersList) - $($proj.Name)"
                    Path = "VS_BINOBJ:$($proj.FullName)"
                    SizeMB = $totalBinObj
                    SizeGB = [math]::Round($totalBinObj / 1024, 2)
                    Risk = $rating.Risk
                    RiskEmoji = $rating.Emoji
                    Type = "vs_binobj"
                    Selected = $false
                }
                Write-Host "  * VS Build Artifacts - $($proj.Name) ($foldersList): $(Format-Size ($totalBinObj * 1MB))" -ForegroundColor Green
            }
        }
    }

    # Flutter project build folders (Catastrophe Bug Fixed)
    $flutterProjectsPath = "$env:USERPROFILE\Documents"
    if (Test-Path $flutterProjectsPath) {
        $flutterProj = Get-ChildItem -Path $flutterProjectsPath -Directory -Force -ErrorAction SilentlyContinue |
                       Where-Object { Test-Path (Join-Path $_.FullName "pubspec.yaml") }
        foreach ($proj in $flutterProj) {
            $buildPath = Join-Path $proj.FullName "build"
            $sz = Get-FolderSize $buildPath
            if ($sz -gt 0) {
                $rating = Get-SafetyRating "flutter_build"
                $script:ScanResults += @{
                    No = $script:ScanResults.Count + 1
                    Category = $category
                    Item = "Flutter Build Folder - $($proj.Name)"
                    Path = "FLUTTER_BUILD:$($proj.FullName)"
                    SizeMB = $sz
                    SizeGB = [math]::Round($sz / 1024, 2)
                    Risk = $rating.Risk
                    RiskEmoji = $rating.Emoji
                    Type = "flutter_build"
                    Selected = $false
                }
                Write-Host "  * Flutter Build - $($proj.Name): $(Format-Size ($sz * 1MB))" -ForegroundColor Green
            }
        }
    }

    # Android SDK old build-tools / platforms (Catastrophe Bug Fixed)
    $sdkPaths = @("$env:LOCALAPPDATA\Android\Sdk", "$env:ProgramFiles\Android\AndroidSDK", "$env:ProgramFiles(x86)\Android\android-sdk")
    foreach ($sdk in $sdkPaths) {
        if (-not (Test-Path $sdk)) { continue }

        # Build Tools
        $btPath = Join-Path $sdk "build-tools"
        if (Test-Path $btPath) {
            $versions = Get-ChildItem -Path $btPath -Directory -Force -ErrorAction SilentlyContinue | Sort-Object Name -Descending
            if ($versions.Count -gt 2) {
                for ($i = 2; $i -lt $versions.Count; $i++) {
                    $vDir = $versions[$i]
                    $sz = Get-FolderSize $vDir.FullName
                    if ($sz -gt 0) {
                        $rating = Get-SafetyRating "android_sdk"
                        $script:ScanResults += @{
                            No = $script:ScanResults.Count + 1
                            Category = $category
                            Item = "Android SDK Old Build-Tools v$($vDir.Name)"
                            Path = $vDir.FullName
                            SizeMB = $sz
                            SizeGB = [math]::Round($sz / 1024, 2)
                            Risk = $rating.Risk
                            RiskEmoji = $rating.Emoji
                            Type = "android_sdk"
                            Selected = $false
                        }
                        Write-Host "  * Android SDK Old Build-Tools v$($vDir.Name): $(Format-Size ($sz * 1MB))" -ForegroundColor Green
                    }
                }
            }
        }

        # Platforms
        $platPath = Join-Path $sdk "platforms"
        if (Test-Path $platPath) {
            $platforms = Get-ChildItem -Path $platPath -Directory -Force -ErrorAction SilentlyContinue | Sort-Object Name -Descending
            if ($platforms.Count -gt 2) {
                for ($i = 2; $i -lt $platforms.Count; $i++) {
                    $pDir = $platforms[$i]
                    $sz = Get-FolderSize $pDir.FullName
                    if ($sz -gt 0) {
                        $rating = Get-SafetyRating "android_sdk"
                        $script:ScanResults += @{
                            No = $script:ScanResults.Count + 1
                            Category = $category
                            Item = "Android SDK Old Platform $($pDir.Name)"
                            Path = $pDir.FullName
                            SizeMB = $sz
                            SizeGB = [math]::Round($sz / 1024, 2)
                            Risk = $rating.Risk
                            RiskEmoji = $rating.Emoji
                            Type = "android_sdk"
                            Selected = $false
                        }
                        Write-Host "  * Android SDK Old Platform $($pDir.Name): $(Format-Size ($sz * 1MB))" -ForegroundColor Green
                    }
                }
            }
        }
    }
}

function Scan-AppCaches {
    Write-Host "Scanning Application Caches..." -ForegroundColor Yellow
    $category = "App Caches"

    $appCaches = @(
        @{ Name = "VS Code Cache"; Path = "$env:APPDATA\Code\Cache"; Type = "vs_cache" },
        @{ Name = "VS Code CachedData"; Path = "$env:APPDATA\Code\CachedData"; Type = "vs_cache" },
        @{ Name = "VS Code Cached Extensions"; Path = "$env:APPDATA\Code\CachedExtensions"; Type = "vs_cache" },
        @{ Name = "VS Code GPUCache"; Path = "$env:APPDATA\Code\GPUCache"; Type = "vs_cache" },
        @{ Name = "VS Code Extensions"; Path = "$env:USERPROFILE\.vscode\extensions"; Type = "vs_extensions" },
        @{ Name = ".bun folder"; Path = "$env:USERPROFILE\.bun"; Type = "bun" },
        @{ Name = ".gemini folder"; Path = "$env:USERPROFILE\.gemini"; Type = "gemini" },
        @{ Name = "Canva cache"; Path = "$env:APPDATA\Canva"; Type = "canva" },
        @{ Name = "Zoom cache"; Path = "$env:APPDATA\Zoom"; Type = "zoom" },
        @{ Name = "Slack Cache"; Path = "$env:APPDATA\Slack\Cache"; Type = "slack_cache" },
        @{ Name = "Slack Code Cache"; Path = "$env:APPDATA\Slack\Code Cache"; Type = "slack_cache" },
        @{ Name = "Teams Cache"; Path = "$env:APPDATA\Microsoft\Teams\Cache"; Type = "teams_cache" },
        @{ Name = "Teams Blob Storage"; Path = "$env:APPDATA\Microsoft\Teams\blob_storage"; Type = "teams_cache" },
        @{ Name = "Teams Code Cache"; Path = "$env:APPDATA\Microsoft\Teams\Code Cache"; Type = "teams_cache" },
        @{ Name = "Discord Cache"; Path = "$env:APPDATA\discord\Cache"; Type = "discord_cache" },
        @{ Name = "Discord Code Cache"; Path = "$env:APPDATA\discord\Code Cache"; Type = "discord_cache" },
        @{ Name = "Spotify Cache"; Path = "$env:LOCALAPPDATA\Spotify\Data"; Type = "spotify_cache" },
        @{ Name = "WhatsApp Cache"; Path = "$env:LOCALAPPDATA\WhatsApp\Cache"; Type = "whatsapp_cache" }
    )

    foreach ($app in $appCaches) {
        $resolved = Resolve-WildcardPath $app.Path
        foreach ($p in $resolved) {
            $size = Get-FolderSize $p
            if ($size -gt 0) {
                $rating = Get-SafetyRating $app.Type
                $script:ScanResults += @{
                    No = $script:ScanResults.Count + 1
                    Category = $category
                    Item = $app.Name
                    Path = $p
                    SizeMB = $size
                    SizeGB = [math]::Round($size / 1024, 2)
                    Risk = $rating.Risk
                    RiskEmoji = $rating.Emoji
                    Type = $app.Type
                    Selected = $false
                }
                Write-Host "  * $($app.Name): $(Format-Size ($size * 1MB))" -ForegroundColor Green
            }
        }
    }

    # JetBrains IDE caches & logs
    $jbPaths = @("$env:LOCALAPPDATA\JetBrains", "$env:APPDATA\JetBrains")
    foreach ($jb in $jbPaths) {
        if (Test-Path $jb) {
            $products = Get-ChildItem -Path $jb -Directory -Force -ErrorAction SilentlyContinue
            foreach ($p in $products) {
                foreach ($sub in @("cache", "caches", ".cache")) {
                    $cPath = Join-Path $p.FullName $sub
                    $sz = Get-FolderSize $cPath
                    if ($sz -gt 0) {
                        $rating = Get-SafetyRating "jetbrains_cache"
                        $script:ScanResults += @{
                            No = $script:ScanResults.Count + 1
                            Category = $category
                            Item = "JetBrains $($p.Name) - $sub"
                            Path = $cPath
                            SizeMB = $sz
                            SizeGB = [math]::Round($sz / 1024, 2)
                            Risk = $rating.Risk
                            RiskEmoji = $rating.Emoji
                            Type = "jetbrains_cache"
                            Selected = $false
                        }
                        Write-Host "  * JetBrains $($p.Name) - ${sub}: $(Format-Size ($sz * 1MB))" -ForegroundColor Green
                    }
                }
                $logPath = Join-Path $p.FullName "log"
                $sz = Get-FolderSize $logPath
                if ($sz -gt 0) {
                    $rating = Get-SafetyRating "jetbrains_cache"
                    $script:ScanResults += @{
                        No = $script:ScanResults.Count + 1
                        Category = $category
                        Item = "JetBrains $($p.Name) - logs"
                        Path = $logPath
                        SizeMB = $sz
                        SizeGB = [math]::Round($sz / 1024, 2)
                        Risk = $rating.Risk
                        RiskEmoji = $rating.Emoji
                        Type = "jetbrains_cache"
                        Selected = $false
                    }
                    Write-Host "  * JetBrains $($p.Name) - logs: $(Format-Size ($sz * 1MB))" -ForegroundColor Green
                }
            }
        }
    }
}

# ============================================================
# 5b. LARGE FILES SCANNER & BREAKDOWN
# ============================================================

function Scan-LargeFiles {
    param([int]$MinSizeMB = 50)

    Write-Host "`nScanning Large Files on Drive C (>= $MinSizeMB MB)..." -ForegroundColor Yellow
    Write-Host "Note: This may take a while depending on disk size..." -ForegroundColor Yellow
    Write-Host ""

    $categoryMap = @{}
    $categoryMap[".mp4"] = "Videos"; $categoryMap[".mkv"] = "Videos"; $categoryMap[".avi"] = "Videos"
    $categoryMap[".mov"] = "Videos"; $categoryMap[".wmv"] = "Videos"; $categoryMap[".flv"] = "Videos"
    $categoryMap[".webm"] = "Videos"; $categoryMap[".m4v"] = "Videos"; $categoryMap[".mpeg"] = "Videos"
    $categoryMap[".jpg"] = "Images"; $categoryMap[".jpeg"] = "Images"; $categoryMap[".png"] = "Images"
    $categoryMap[".bmp"] = "Images"; $categoryMap[".tiff"] = "Images"; $categoryMap[".tif"] = "Images"
    $categoryMap[".raw"] = "Images"; $categoryMap[".cr2"] = "Images"; $categoryMap[".psd"] = "Images"
    $categoryMap[".gif"] = "Images"; $categoryMap[".webp"] = "Images"
    $categoryMap[".zip"] = "Archives"; $categoryMap[".rar"] = "Archives"; $categoryMap[".7z"] = "Archives"
    $categoryMap[".tar"] = "Archives"; $categoryMap[".gz"] = "Archives"; $categoryMap[".bz2"] = "Archives"
    $categoryMap[".iso"] = "ISOs"
    $categoryMap[".pdf"] = "Documents"; $categoryMap[".doc"] = "Documents"; $categoryMap[".docx"] = "Documents"
    $categoryMap[".xls"] = "Documents"; $categoryMap[".xlsx"] = "Documents"; $categoryMap[".ppt"] = "Documents"
    $categoryMap[".pptx"] = "Documents"; $categoryMap[".csv"] = "Documents"
    $categoryMap[".mp3"] = "Audio"; $categoryMap[".flac"] = "Audio"; $categoryMap[".wav"] = "Audio"
    $categoryMap[".aac"] = "Audio"; $categoryMap[".ogg"] = "Audio"; $categoryMap[".wma"] = "Audio"
    $categoryMap[".m4a"] = "Audio"; $categoryMap[".opus"] = "Audio"
    $categoryMap[".log"] = "Logs"; $categoryMap[".dmp"] = "Logs"; $categoryMap[".etl"] = "Logs"
    $categoryMap[".evtx"] = "Logs"

    $excludeDirs = @("C:\Windows", "C:\ProgramData\Package Cache", "C:`$Recycle.Bin", "C:\System Volume Information", "C:\Program Files\WindowsApps", "C:\Recovery")

    $scanRoots = @(
        "$env:USERPROFILE\Downloads", "$env:USERPROFILE\Documents", "$env:USERPROFILE\Music",
        "$env:USERPROFILE\Videos", "$env:USERPROFILE\Pictures", "$env:USERPROFILE\Desktop",
        "$env:LOCALAPPDATA", "$env:APPDATA", "$env:USERPROFILE"
    )

    $largeFiles = @()
    $counter = 0
    foreach ($root in $scanRoots) {
        if (-not (Test-Path $root)) { continue }
        $inExcluded = $false
        foreach ($ex in $excludeDirs) { if ($root -eq $ex -or $root.StartsWith("$ex\")) { $inExcluded = $true; break } }
        if ($inExcluded) { continue }
        $counter++
        Write-Host "  Scanning [$counter/$($scanRoots.Count)]: $root" -ForegroundColor DarkGray
        try {
            $files = Get-ChildItem -Path $root -File -Recurse -Force -ErrorAction SilentlyContinue | Where-Object { $_.Length -ge ($MinSizeMB * 1MB) }
            foreach ($f in $files) {
                $parentPath = Split-Path $f.FullName -Parent
                $skip = $false
                foreach ($ex in $excludeDirs) { if ($parentPath -eq $ex -or $parentPath.StartsWith("$ex\")) { $skip = $true; break } }
                if ($skip) { continue }
                $ext = [System.IO.Path]::GetExtension($f.FullName).ToLower()
                $cat = $categoryMap[$ext]
                if (-not $cat) { $cat = "Others" }
                $sizeMB = [math]::Round($f.Length / 1MB, 1)
                $sizeHuman = Format-Size $f.Length
                $largeFiles += [PSCustomObject]@{ No = 0; FileName = $f.Name; FullPath = $f.FullName; SizeMB = $sizeMB; SizeGB = [math]::Round($sizeMB / 1024, 2); SizeHuman = $sizeHuman; Category = $cat; Extension = $ext; LastWrite = $f.LastWriteTime.ToString("yyyy-MM-dd") }
            }
        } catch { }
    }

    if ($largeFiles.Count -eq 0) {
        Write-Host "`nNo large files (>= $MinSizeMB MB) found." -ForegroundColor Yellow
        Read-Host "Press Enter"
        return
    }

    $largeFiles = $largeFiles | Sort-Object SizeMB -Descending
    $idx = 1
    foreach ($f in $largeFiles) { $f.No = $idx++; $f.SizeGB = [math]::Round($f.SizeMB / 1024, 2) }

    $script:LargeFilesResult = $largeFiles
    $script:LargeFilesMinMB = $MinSizeMB

    Clear-Host
    Show-Header
    Write-Host "==== LARGE FILES SCAN RESULTS ====" -ForegroundColor Cyan
    Write-Host "Minimum: >= $MinSizeMB MB | Total: $($largeFiles.Count) files | $(($largeFiles | Measure-Object SizeMB -Sum).Sum.ToString('N0')) MB"
    Write-Host ""

    Write-Host "--- CATEGORY SUMMARY ---" -ForegroundColor Cyan
    $categories = $largeFiles | Group-Object Category | Sort-Object { ($_.Group | Measure-Object SizeMB -Sum).Sum } -Descending
    foreach ($g in $categories) {
        $sumMB = ($g.Group | Measure-Object SizeMB -Sum).Sum
        $largest = $g.Group | Sort-Object SizeMB -Descending | Select-Object -First 1
        Write-Host ("  " + $g.Name.PadRight(12) + " | " + $g.Count.ToString().PadRight(5) + " files | " + $sumMB.ToString('N0') + " MB | largest: " + $largest.SizeHuman) -ForegroundColor Green
    }
    $totalSumMB = ($largeFiles | Measure-Object SizeMB -Sum).Sum
    Write-Host ("  TOTAL".PadRight(14) + " | " + $largeFiles.Count.ToString().PadRight(5) + " files | " + $totalSumMB.ToString('N0') + " MB (" + [math]::Round($totalSumMB/1024,2) + " GB)")
    Write-Host ""

    $showCount = [math]::Min(50, $largeFiles.Count)
    Write-Host "--- TOP $showCount LARGEST FILES (sorted by size) ---" -ForegroundColor Cyan
    Write-Host (" ".PadRight(5) + "Size".PadRight(14) + "Category".PadRight(14) + "Modified".PadRight(14) + "File Name")
    Write-Host ("-" * 100)
    for ($i = 0; $i -lt $showCount; $i++) {
        $f = $largeFiles[$i]
        $nameDisplay = $f.FileName
        if ($nameDisplay.Length -gt 45) { $nameDisplay = $nameDisplay.Substring(0, 42) + "..." }
        Write-Host ($f.No.ToString().PadRight(5) + $f.SizeHuman.PadRight(14) + $f.Category.PadRight(14) + $f.LastWrite.PadRight(14) + $nameDisplay)
    }
    if ($largeFiles.Count -gt $showCount) { Write-Host "... and $($largeFiles.Count - $showCount) more files." -ForegroundColor DarkGray }
    Write-Host ""
    Write-Log "Large files scan: $($largeFiles.Count) files >= ${MinSizeMB}MB, total $totalSumMB MB" "INFO"

    Write-Host "Options: [T] Change threshold | [S] Save list to file | [Enter] Back" -ForegroundColor Yellow
    $postChoice = Read-Host "Choice"
    if ($postChoice -eq "T" -or $postChoice -eq "t") {
        $newMin = Read-Host "Enter minimum size in MB (e.g. 100, 500, 1000)"
        $newMinInt = 50
        if ([int]::TryParse($newMin, [ref]$newMinInt) -and $newMinInt -gt 0) { Scan-LargeFiles -MinSizeMB $newMinInt }
        else { Write-Host "Invalid. Using 50 MB." -ForegroundColor Red; Read-Host "Press Enter" }
    }
    elseif ($postChoice -eq "S" -or $postChoice -eq "s") {
        $savePath = "$LogFolder\LargeFiles_$(Get-Date -Format 'yyyyMMdd_HHmmss').csv"
        try {
            $largeFiles | Select-Object No, FileName, FullPath, SizeMB, SizeGB, Category, Extension, LastWrite | Export-Csv -Path $savePath -NoTypeInformation -Encoding UTF8
            Write-Host "Saved to: $savePath" -ForegroundColor Green
            Write-Log "Large files list saved to $savePath" "INFO"
        }
        catch { Write-Host "Failed to save: $_" -ForegroundColor Red }
        Read-Host "Press Enter"
    }
}

function Show-HugeFilesBreakdown {
    param($Files)
    Clear-Host
    Show-Header
    Write-Host "==== DISK SPACE BREAKDOWN BY CATEGORY ====" -ForegroundColor Cyan
    Write-Host ""
    $categories = $Files | Group-Object Category | Sort-Object { ($_.Group | Measure-Object SizeMB -Sum).Sum } -Descending
    $totalAllMB = ($Files | Measure-Object SizeMB -Sum).Sum
    foreach ($g in $categories) {
        $sumMB = ($g.Group | Measure-Object SizeMB -Sum).Sum
        $pct = [math]::Round(($sumMB / $totalAllMB) * 100, 1)
        $barLen = [math]::Round($pct / 5)
        $bar = "=" * $barLen
        $sumHuman = if ($sumMB -gt 1024) { "$([math]::Round($sumMB/1024, 1)) GB" } else { "$([math]::Round($sumMB, 0)) MB" }
        Write-Host ("  " + $g.Name.PadRight(14) + $g.Count.ToString().PadRight(6) + $sumHuman.PadRight(12) + $pct.ToString() + "% " + $bar)
    }
    Write-Host ""
    Write-Host "Total across all categories: $(Format-Size ($totalAllMB * 1MB))" -ForegroundColor Cyan
    Read-Host "Press Enter to continue"
}

# ============================================================
# 6. DISPLAY SCAN RESULTS & SELECTION MENU
# ============================================================

function Show-ScanResults {
    Show-Header

    if ($script:ScanResults.Count -eq 0) {
        Write-Host "? No items found to clean!" -ForegroundColor Yellow
        Write-Host ""
        Read-Host "Press Enter to continue"
        return
    }

    # Sort by risk level and size
    $script:ScanResults = $script:ScanResults | Sort-Object { $_.Risk }, { $_.SizeGB } -Descending

    # Re-index visual numbering for toggling
    for ($i = 0; $i -lt $script:ScanResults.Count; $i++) {
        $script:ScanResults[$i].No = $i + 1
    }

    Write-Host "+---------------------------------------------------------------------+" -ForegroundColor Cyan
    Write-Host "� SCAN RESULTS - Select items to delete (type numbers, e.g., '1 3 5')  �" -ForegroundColor Cyan
    Write-Host "+---------------------------------------------------------------------+" -ForegroundColor Cyan
    Write-Host ""

    Write-Host " # | Category             | Item                      | Size    | Risk" -ForegroundColor Cyan
    Write-Host "---+----------------------+---------------------------+---------+------" -ForegroundColor Cyan

    foreach ($item in $script:ScanResults) {
        $checkbox = if ($item.Selected) { "?" } else { " " }
        $catShort = $item.Category.Substring(0, [Math]::Min(20, $item.Category.Length)).PadRight(20)

        $itemDisplay = $item.Item
        if ($itemDisplay.Length -gt 24) {
            $itemDisplay = $itemDisplay.Substring(0, 21) + "..."
        }
        $itemShort = $itemDisplay.PadRight(24)
        $sizeStr = "$(Format-Size ($item.SizeMB * 1MB))".PadRight(7)
        Write-Host " $($item.No.ToString().PadRight(2)) [$checkbox]| $catShort | $itemShort | $sizeStr | $($item.RiskEmoji) $($item.Risk)" -ForegroundColor $(if ($item.Selected) { "Green" } else { "White" })
    }

    Write-Host ""
    $totalSelected = ($script:ScanResults | Where-Object { $_.Selected } | Measure-Object -Property SizeGB -Sum).Sum
    $allSize = ($script:ScanResults | Measure-Object -Property SizeGB -Sum).Sum
    Write-Host "TOTAL SELECTED: $($script:ScanResults | Where-Object { $_.Selected }).Count / $($script:ScanResults.Count) items | $([math]::Round($totalSelected, 2)) / $([math]::Round($allSize, 2)) GB" -ForegroundColor Cyan
    Write-Host ""
    Write-Host "+- OPTIONS ----------------------------------------------------------+" -ForegroundColor Cyan
    Write-Host "� [A] Select All Low Risk   [B] Select All   [C] Clear Selection    �" -ForegroundColor Cyan
    Write-Host "� [P] Preview (Dry-run)     [D] Delete Now   [0] Back to Menu       �" -ForegroundColor Cyan
    Write-Host "+--------------------------------------------------------------------+" -ForegroundColor Cyan
    Write-Host ""
}

function Show-SelectionMenu {
    $choice = (Read-Host "Enter choice").ToUpper()

    if ($choice -eq "A") {
        foreach ($item in $script:ScanResults | Where-Object { $_.Risk -eq "LOW" }) {
            $item.Selected = $true
        }
        Write-Host "? Selected all LOW risk items" -ForegroundColor Green
    }
    elseif ($choice -eq "B") {
        foreach ($item in $script:ScanResults) {
            $item.Selected = $true
        }
        Write-Host "? Selected all items" -ForegroundColor Green
        Write-Host "??  Warning: Includes MEDIUM risk items!" -ForegroundColor Yellow
    }
    elseif ($choice -eq "C") {
        foreach ($item in $script:ScanResults) {
            $item.Selected = $false
        }
        Write-Host "? Cleared all selections" -ForegroundColor Gray
    }
    elseif ($choice -eq "P") {
        Invoke-DryRun
        return "dryrun"
    }
    elseif ($choice -eq "D") {
        $selectedCount = ($script:ScanResults | Where-Object { $_.Selected }).Count
        if ($selectedCount -eq 0) {
            Write-Host "? No items selected!" -ForegroundColor Red
        }
        else {
            Remove-SelectedItems
            return "deleted"
        }
    }
    elseif ($choice -eq "0") {
        return "back"
    }
    else {
        $numbers = $choice -split "\s+" | Where-Object { $_ -match "^\d+$" }
        foreach ($num in $numbers) {
            $num = [int]$num
            if ($num -gt 0 -and $num -le $script:ScanResults.Count) {
                $script:ScanResults[$num - 1].Selected = -not $script:ScanResults[$num - 1].Selected
            }
        }
        Write-Host "? Selection updated" -ForegroundColor Green
    }

    Read-Host "Press Enter to continue"
}

# ============================================================
# 7. DRY RUN (PREVIEW)
# ============================================================

function Invoke-DryRun {
    Clear-Host
    Write-Host "+----------------------------------------------------+" -ForegroundColor Yellow
    Write-Host "�             DRY-RUN PREVIEW                         �" -ForegroundColor Yellow
    Write-Host "�        (NO FILES WILL BE DELETED)                   �" -ForegroundColor Yellow
    Write-Host "+----------------------------------------------------+" -ForegroundColor Yellow
    Write-Host ""

    $selected = $script:ScanResults | Where-Object { $_.Selected }
    if ($selected.Count -eq 0) {
        Write-Host "? No items selected!" -ForegroundColor Red
        Read-Host "Press Enter"
        return
    }

    $totalSize = ($selected | Measure-Object -Property SizeGB -Sum).Sum
    $totalItems = $selected.Count

    Write-Host "PREVIEW OF ITEMS TO DELETE:" -ForegroundColor Yellow
    Write-Host ""

    foreach ($item in $selected) {
        Write-Host "  ? $($item.Item)" -ForegroundColor Red
        Write-Host "    Path: $($item.Path)" -ForegroundColor Gray
        Write-Host "    Size: $($item.SizeGB) GB  |  Risk: $($item.RiskEmoji) $($item.Risk)" -ForegroundColor Gray
        Write-Host ""
    }

    Write-Host "????????????????????????????????????????????????" -ForegroundColor Yellow
    Write-Host "TOTAL: $totalItems items / $([math]::Round($totalSize, 2)) GB" -ForegroundColor Yellow
    Write-Host "Status: ?? DRY-RUN (No files deleted yet)" -ForegroundColor Green
    Write-Host "????????????????????????????????????????????????" -ForegroundColor Yellow
    Write-Host ""
    Write-Host "Type 'YES' to proceed with actual deletion, or 'NO' to cancel:"
    $confirm = (Read-Host).ToUpper()

    if ($confirm -eq "YES") {
        Write-Log "User confirmed deletion after dry-run. $totalItems items / $([math]::Round($totalSize, 2)) GB"
        Remove-SelectedItems
    }
    else {
        Write-Host "? Cancelled" -ForegroundColor Yellow
        Write-Log "User cancelled deletion"
    }

    Read-Host "Press Enter to continue"
}

# ============================================================
# 8. REMOVE SELECTED ITEMS
# ============================================================

function Remove-SelectedItems {
    $selected = $script:ScanResults | Where-Object { $_.Selected }
    $totalSize = ($selected | Measure-Object -Property SizeGB -Sum).Sum
    $totalCount = $selected.Count

    Write-Log "Starting deletion of $totalCount items / $([math]::Round($totalSize, 2)) GB" "INFO"

    Clear-Host
    Write-Host "+----------------------------------------------------+" -ForegroundColor Red
    Write-Host "�         DELETING ITEMS                              �" -ForegroundColor Red
    Write-Host "+----------------------------------------------------+" -ForegroundColor Red
    Write-Host ""

    $counter = 0
    $successCount = 0
    $failedCount = 0

    foreach ($item in $selected) {
        $counter++
        Write-Host "[$counter/$totalCount] Deleting: $($item.Item)..." -ForegroundColor Yellow
        Show-ProgressBar $counter $totalCount

        try {
            if ($item.Type -eq "recycle") {
                $shell = New-Object -ComObject Shell.Application
                $shell.NameSpace(0xa).Items() | ForEach-Object { $_.InvokeVerb("delete") }
                Write-Host "`n  ? Recycle Bin emptied" -ForegroundColor Green
                Write-Log "DELETED: Recycle Bin" "SUCCESS"
                $successCount++
            }
            elseif ($item.Path -like "VS_BINOBJ:*") {
                $projPath = $item.Path.Substring(10)
                $deletedAny = $false
                foreach ($folder in @("bin", "obj", ".vs")) {
                    $targetPath = Join-Path $projPath $folder
                    if (Test-Path $targetPath) {
                        Remove-Item -Path $targetPath -Recurse -Force -ErrorAction SilentlyContinue
                        $deletedAny = $true
                    }
                }
                if ($deletedAny) {
                    Write-Host "`n  ? Deleted VS Build Folders for: $(Split-Path $projPath -Leaf)" -ForegroundColor Green
                    Write-Log "DELETED: VS Build Folders under $projPath" "SUCCESS"
                    $successCount++
                } else {
                    Write-Host "`n  ??  No build folders found under $(Split-Path $projPath -Leaf)" -ForegroundColor Yellow
                }
            }
            elseif ($item.Path -like "FLUTTER_BUILD:*") {
                $projPath = $item.Path.Substring(14)
                $targetPath = Join-Path $projPath "build"
                if (Test-Path $targetPath) {
                    Remove-Item -Path $targetPath -Recurse -Force -ErrorAction Stop
                    Write-Host "`n  ? Deleted Flutter Build Folder for: $(Split-Path $projPath -Leaf)" -ForegroundColor Green
                    Write-Log "DELETED: Flutter Build Folder under $projPath" "SUCCESS"
                    $successCount++
                } else {
                    Write-Host "`n  ??  No build folder found under $(Split-Path $projPath -Leaf)" -ForegroundColor Yellow
                }
            }
            else {
                if (Test-Path $item.Path) {
                    Remove-Item -Path $item.Path -Recurse -Force -ErrorAction Stop
                    Write-Host "`n  ? Deleted: $($item.Item) ($($item.SizeGB) GB)" -ForegroundColor Green
                    Write-Log "DELETED: $($item.Item) - $($item.SizeGB) GB from $($item.Path)" "SUCCESS"
                    $successCount++
                }
                else {
                    Write-Host "`n  ??  Path not found: $($item.Path)" -ForegroundColor Yellow
                    Write-Log "Path not found: $($item.Path)" "WARNING"
                }
            }
        }
        catch {
            Write-Host "`n  ? Failed to delete: $($item.Item)" -ForegroundColor Red
            Write-Host "    Error: $_" -ForegroundColor Red
            Write-Log "FAILED to delete: $($item.Item) - Error: $_" "ERROR"
            $failedCount++
        }
    }

    Write-Host ""
    Write-Host "????????????????????????????????????????????????" -ForegroundColor Cyan
    Write-Host "DELETION COMPLETED" -ForegroundColor Cyan
    Write-Host "????????????????????????????????????????????????" -ForegroundColor Cyan
    Write-Host "? Successfully deleted: $successCount items" -ForegroundColor Green
    Write-Host "? Failed: $failedCount items" -ForegroundColor Red
    Write-Host ""

    # Show disk usage before/after
    $diskAfter = Get-DiskStatus
    if ($script:DiskBefore -and $diskAfter) {
        $freedGB = $script:DiskBefore.Used - $diskAfter.Used
        if ($freedGB -gt 0) {
            Write-Host "? Space freed: $([math]::Round($freedGB, 2)) GB" -ForegroundColor Green
        }
        Write-Host "Previous: $($script:DiskBefore.Used) GB used, $($script:DiskBefore.Free) GB free" -ForegroundColor Gray
        Write-Host "Now: $($diskAfter.Used) GB used, $($diskAfter.Free) GB free" -ForegroundColor Gray
    }

    Write-Log "Deletion complete: $successCount succeeded, $failedCount failed" "INFO"

    # Reset Scan results to prevent stale data
    $script:ScanResults = @()

    Write-Host ""
    Read-Host "Press Enter to continue"
}

# ============================================================
# 9. QUICK CLEANUP
# ============================================================

function Invoke-QuickCleanup {
    Write-Host "Starting Quick Cleanup (Low Risk Items Only)..." -ForegroundColor Green
    Write-Log "Quick cleanup started" "INFO"

    $script:DiskBefore = Get-DiskStatus

    # Auto-select all low risk items
    foreach ($item in $script:ScanResults | Where-Object { $_.Risk -eq "LOW" }) {
        $item.Selected = $true
    }

    if (($script:ScanResults | Where-Object { $_.Selected }).Count -eq 0) {
        Write-Host "? No LOW risk items found!" -ForegroundColor Yellow
        Read-Host "Press Enter"
        return
    }

    Remove-SelectedItems
}

# ============================================================
# 10. MAIN LOOP
# ============================================================

function Invoke-MainLoop {
    Write-Log "DiskCleaner started" "INFO"
    $script:DiskBefore = Get-DiskStatus

    while ($true) {
        Show-MainMenu
        $choice = (Read-Host "Enter choice [0-6]")

        switch ($choice) {
            "1" {
                # Scan All
                Write-Log "User selected: Scan All" "INFO"
                Write-Host ""
                $script:ScanResults = @()
                Scan-BrowserCache
                Scan-TempFiles
                Scan-DevCaches
                Scan-AppCaches
                Write-Host ""
                Write-Host "? Scan completed! Found $($script:ScanResults.Count) items to clean" -ForegroundColor Green
                Write-Log "Scan completed: $($script:ScanResults.Count) items found" "INFO"
                Write-Host ""
                Read-Host "Press Enter to view results"
            }
            "2" {
                # Select Categories
                Write-Log "User selected: Custom scan" "INFO"
                Show-CategoryMenu
                $catChoice = (Read-Host "Enter categories").Split(",").Trim()

                $script:ScanResults = @()
                foreach ($cat in $catChoice) {
                    switch ($cat) {
                        "1" { Scan-BrowserCache; Write-Log "Scanned: Browser cache" "INFO" }
                        "2" { Scan-TempFiles; Write-Log "Scanned: Temp files" "INFO" }
                        "3" { Scan-DevCaches; Write-Log "Scanned: Dev caches" "INFO" }
                        "4" { Scan-AppCaches; Write-Log "Scanned: App caches" "INFO" }
                    }
                }
                Write-Host ""
                Write-Host "? Scan completed! Found $($script:ScanResults.Count) items" -ForegroundColor Green
                Write-Host ""
                Read-Host "Press Enter to view results"
            }
            "3" {
                # View Results
                if ($script:ScanResults.Count -eq 0) {
                    Write-Host "No scan results yet. Run a scan first!" -ForegroundColor Yellow
                    Read-Host "Press Enter"
                    continue
                }

                while ($true) {
                    Show-ScanResults
                    $result = Show-SelectionMenu
                    if ($result -eq "back" -or $result -eq "deleted") {
                        break
                    }
                }
            }
            "4" {
                # Quick Cleanup
                if ($script:ScanResults.Count -eq 0) {
                    Write-Host ""
                    Write-Host "Running full scan for Quick Cleanup..." -ForegroundColor Yellow
                    $script:ScanResults = @()
                    Scan-BrowserCache
                    Scan-TempFiles
                    Scan-DevCaches
                    Scan-AppCaches
                    Write-Host ""
                    Write-Host "? Scan completed!" -ForegroundColor Green
                    Write-Host ""
                }
                Invoke-QuickCleanup
            }
            "5" {
                # Large Files Scanner
                Write-Log "User selected: Large Files Scan" "INFO"
                $minInput = Read-Host "`nEnter minimum file size in MB (default 50)"
                $minMB = 50
                if ($minInput -and [int]::TryParse($minInput, [ref]$minMB) -and $minMB -gt 0) { } else { $minMB = 50 }
                Scan-LargeFiles -MinSizeMB $minMB
            }
            "6" {
                # Disk Space Category Breakdown Chart
                Write-Log "User selected: Disk Space Breakdown" "INFO"
                if (-not $script:LargeFilesResult -or $script:LargeFilesResult.Count -eq 0) {
                    Write-Host "No large file data found. Running large file scan first..." -ForegroundColor Yellow
                    Scan-LargeFiles -MinSizeMB 50
                }
                if ($script:LargeFilesResult -and $script:LargeFilesResult.Count -gt 0) {
                    Show-HugeFilesBreakdown $script:LargeFilesResult
                }
            }
            "0" {
                # Exit
                Write-Log "User exited normally" "INFO"
                Clear-Host
                Write-Host "Thank you for using Disk Garbage Cleaner!" -ForegroundColor Green
                Write-Host "Log file: $LogFile" -ForegroundColor Gray
                exit
            }
            default {
                Write-Host "Invalid choice!" -ForegroundColor Red
                Read-Host "Press Enter"
            }
        }
    }
}

# ============================================================
# 11. MAIN ENTRY POINT
# ============================================================

try {
    Invoke-MainLoop
}
catch {
    Write-Log "Fatal error: $_" "ERROR"
    Write-Host "? Fatal error: $_" -ForegroundColor Red
    Read-Host "Press Enter"
}
