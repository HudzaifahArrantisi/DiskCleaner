#Requires -Version 5.0
<#
.SYNOPSIS
    Disk Cleaner Tool - Simplified Edition
.DESCRIPTION
    Scans and cleans temporary files, browser caches, dev caches, app caches, and analyzes large files.
.NOTES
    Requires Administrator privileges. Version 2.0
#>

# =============================================
# AUTO ADMIN ELEVATION
# =============================================
$currentPrincipal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if (-not $currentPrincipal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    $scriptPath = if ($PSCommandPath) { $PSCommandPath } else { $MyInvocation.MyCommand.Path }
    Start-Process PowerShell -Verb RunAs -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$scriptPath`""
    exit
}

# =============================================
# GLOBAL VARIABLES
# =============================================
$Script:ScanResults = @()
$Script:DiskBefore = $null

# =============================================
# LOGGING
# =============================================
function Write-Log {
    param([string]$Message, [string]$Level = 'INFO')
    $logDir = "$env:USERPROFILE\DiskCleaner_Log"
    if (-not (Test-Path $logDir)) { New-Item -Path $logDir -ItemType Directory -Force | Out-Null }
    $logFile = "$logDir\cleaner_$(Get-Date -Format 'yyyyMMdd').log"
    $timestamp = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    Add-Content -Path $logFile -Value "[$timestamp] [$Level] $Message" -ErrorAction SilentlyContinue
}

# =============================================
# DISK STATUS
# =============================================
function Get-DiskStatus {
    try {
        $disk = Get-Volume -DriveLetter C -ErrorAction Stop
        $totalGB = [math]::Round($disk.Size / 1GB, 2)
        $usedGB = [math]::Round(($disk.Size - $disk.SizeRemaining) / 1GB, 2)
        $freeGB = [math]::Round($disk.SizeRemaining / 1GB, 2)
        $percentFree = [math]::Round(($disk.SizeRemaining / $disk.Size) * 100, 1)
        return @{
            TotalGB = $totalGB
            UsedGB = $usedGB
            FreeGB = $freeGB
            PercentFree = $percentFree
        }
    } catch { return $null }
}

# =============================================
# HELPER FUNCTIONS
# =============================================
function Get-FolderSize {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return 0 }
    try {
        $sum = (Get-ChildItem -LiteralPath $Path -Recurse -Force -ErrorAction SilentlyContinue |
            Where-Object { -not $_.PSIsContainer } |
            Measure-Object -Property Length -Sum).Sum
        if ($sum) { return $sum } else { return 0 }
    } catch { return 0 }
}

function Format-Size {
    param([long]$Bytes)
    if ($Bytes -ge 1TB) { return "$([math]::Round($Bytes / 1TB, 2)) TB" }
    if ($Bytes -ge 1GB) { return "$([math]::Round($Bytes / 1GB, 2)) GB" }
    if ($Bytes -ge 1MB) { return "$([math]::Round($Bytes / 1MB, 2)) MB" }
    if ($Bytes -ge 1KB) { return "$([math]::Round($Bytes / 1KB, 2)) KB" }
    return "$Bytes B"
}

function Get-SafetyRating {
    param([string]$Path)
    $p = $Path.ToLowerInvariant()
    if ($p.Contains('\windows\') -or $p.Contains('\system32\') -or $p.Contains('\programdata\')) { return 'HIGH' }
    if ($p.Contains('cbs') -or $p.Contains('prefetch') -or $p.Contains('crashdump')) { return 'MEDIUM' }
    if ($p.Contains('program files')) { return 'MEDIUM' }
    return 'LOW'
}

function Resolve-WildcardPath {
    param([string]$PathPattern)
    $results = @()
    try {
        $paths = Resolve-Path -Path $PathPattern -ErrorAction SilentlyContinue
        if ($paths) {
            foreach ($p in $paths) { $results += $p.ProviderPath }
        } else {
            $parent = Split-Path -Path $PathPattern -Parent
            $child = Split-Path -Path $PathPattern -Leaf
            if ($parent -and $child) {
                $parentPaths = Resolve-WildcardPath -PathPattern $parent
                foreach ($pp in $parentPaths) {
                    $childPath = Join-Path -Path $pp -ChildPath $child
                    $childPaths = Resolve-WildcardPath -PathPattern $childPath
                    foreach ($cp in $childPaths) { $results += $cp }
                }
            }
        }
    } catch {}
    return ($results | Sort-Object -Unique)
}

function Show-ProgressBar {
    param([int]$Current, [int]$Total, [string]$Label)
    if ($Total -le 0) { return }
    $pct = [math]::Min(100, [math]::Max(0, [math]::Round(($Current / $Total) * 100)))
    Write-Progress -Activity $Label -Status "$pct% Complete" -PercentComplete $pct
}

# =============================================
# SCANNER: BROWSER CACHE
# =============================================
function Scan-BrowserCache {
    Write-Host '  [*] Scanning browser caches...' -ForegroundColor Yellow
    $targets = @(
        @{ Path = "$env:LOCALAPPDATA\Google\Chrome\User Data\Default\Cache"; Risk = 'LOW' }
        @{ Path = "$env:LOCALAPPDATA\Google\Chrome\User Data\Default\Code Cache"; Risk = 'LOW' }
        @{ Path = "$env:LOCALAPPDATA\Google\Chrome\User Data\Default\Service Worker\CacheStorage"; Risk = 'LOW' }
        @{ Path = "$env:LOCALAPPDATA\Microsoft\Edge\User Data\Default\Cache"; Risk = 'LOW' }
        @{ Path = "$env:LOCALAPPDATA\Microsoft\Edge\User Data\Default\Code Cache"; Risk = 'LOW' }
        @{ Path = "$env:LOCALAPPDATA\Microsoft\Edge\User Data\Default\Service Worker\CacheStorage"; Risk = 'LOW' }
        @{ Path = "$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\User Data\Default\Cache"; Risk = 'LOW' }
        @{ Path = "$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\User Data\Default\Code Cache"; Risk = 'LOW' }
        @{ Path = "$env:APPDATA\Opera Software\Opera Stable\Cache"; Risk = 'LOW' }
        @{ Path = "$env:LOCALAPPDATA\Opera Software\Opera Stable\Cache"; Risk = 'LOW' }
        @{ Path = "$env:APPDATA\Mozilla\Firefox\Profiles\*.default-release\cache2"; Risk = 'LOW' }
        @{ Path = "$env:APPDATA\Mozilla\Firefox\Profiles\*.default-release\startupCache"; Risk = 'LOW' }
    )
    foreach ($t in $targets) {
        $resolved = Resolve-WildcardPath -PathPattern $t.Path
        foreach ($rp in $resolved) {
            if (Test-Path -LiteralPath $rp) {
                $sizeBytes = Get-FolderSize -Path $rp
                if ($sizeBytes -gt 0) {
                    $Script:ScanResults += @{
                        Category = 'Browser'
                        Path     = $rp
                        SizeMB   = [math]::Round($sizeBytes / 1MB, 2)
                        Risk     = $t.Risk
                    }
                }
            }
        }
    }
}

# =============================================
# SCANNER: TEMP FILES
# =============================================
function Scan-TempFiles {
    Write-Host '  [*] Scanning temp files...' -ForegroundColor Yellow
    $targets = @(
        @{ Path = "$env:TEMP"; Risk = 'LOW' }
        @{ Path = "$env:SystemRoot\Temp"; Risk = 'LOW' }
        @{ Path = "$env:SystemRoot\Prefetch"; Risk = 'MEDIUM' }
        @{ Path = "$env:SystemRoot\Logs\CBS"; Risk = 'MEDIUM' }
        @{ Path = "$env:LOCALAPPDATA\CrashDumps"; Risk = 'LOW' }
        @{ Path = "$env:SystemRoot\SoftwareDistribution\Download"; Risk = 'MEDIUM' }
    )
    foreach ($t in $targets) {
        if (Test-Path -LiteralPath $t.Path) {
            $sizeBytes = Get-FolderSize -Path $t.Path
            if ($sizeBytes -gt 0) {
                $Script:ScanResults += @{
                    Category = 'Temp'
                    Path     = $t.Path
                    SizeMB   = [math]::Round($sizeBytes / 1MB, 2)
                    Risk     = $t.Risk
                }
            }
        }
    }
    try {
        $shell = New-Object -ComObject Shell.Application
        $recycleItems = $shell.NameSpace(0xa).Items()
        if ($recycleItems.Count -gt 0) {
            $recycleSize = ($recycleItems | Measure-Object -Property Size -Sum).Sum
            if (-not $recycleSize) { $recycleSize = 0 }
            $Script:ScanResults += @{
                Category = 'Temp'
                Path     = 'RECYCLE_BIN'
                SizeMB   = [math]::Round($recycleSize / 1MB, 2)
                Risk     = 'LOW'
            }
        }
    } catch {}
}

# =============================================
# SCANNER: DEV CACHES
# =============================================
function Scan-DevCaches {
    Write-Host '  [*] Scanning dev caches...' -ForegroundColor Yellow
    $targets = @(
        @{ Path = "$env:APPDATA\npm-cache"; Risk = 'LOW' }
        @{ Path = "$env:LOCALAPPDATA\Yarn\Cache"; Risk = 'LOW' }
        @{ Path = "$env:LOCALAPPDATA\pnpm\store"; Risk = 'LOW' }
        @{ Path = "$env:USERPROFILE\.nuget\packages"; Risk = 'LOW' }
        @{ Path = "$env:LOCALAPPDATA\pip\cache"; Risk = 'LOW' }
        @{ Path = "$env:USERPROFILE\.dotnet\store"; Risk = 'LOW' }
        @{ Path = "$env:APPDATA\Composer\cache"; Risk = 'LOW' }
        @{ Path = "$env:USERPROFILE\.m2\repository"; Risk = 'LOW' }
        @{ Path = "$env:USERPROFILE\.gradle\caches"; Risk = 'MEDIUM' }
        @{ Path = "$env:LOCALAPPDATA\go\pkg\mod"; Risk = 'LOW' }
        @{ Path = "$env:USERPROFILE\.platformio"; Risk = 'LOW' }
    )
    foreach ($t in $targets) {
        if (Test-Path -LiteralPath $t.Path) {
            $sizeBytes = Get-FolderSize -Path $t.Path
            if ($sizeBytes -gt 0) {
                $Script:ScanResults += @{
                    Category = 'Dev'
                    Path     = $t.Path
                    SizeMB   = [math]::Round($sizeBytes / 1MB, 2)
                    Risk     = $t.Risk
                }
            }
        }
    }
    $vsRoot = "$env:USERPROFILE\source\repos"
    if (Test-Path -LiteralPath $vsRoot) {
        Write-Host '    Scanning VS project artifacts...' -ForegroundColor DarkGray
        Get-ChildItem -LiteralPath $vsRoot -Recurse -Depth 4 -Directory -Force -ErrorAction SilentlyContinue |
            Where-Object { $_.Name -in @('bin', 'obj', '.vs') } |
            ForEach-Object {
                $sizeBytes = Get-FolderSize -Path $_.FullName
                if ($sizeBytes -gt 0) {
                    $pathStr = if ($_.Name -in @('bin', 'obj')) { 'VS_BINOBJ:' + $_.FullName } else { $_.FullName }
                    $Script:ScanResults += @{
                        Category = 'Dev'
                        Path     = $pathStr
                        SizeMB   = [math]::Round($sizeBytes / 1MB, 2)
                        Risk     = 'MEDIUM'
                    }
                }
            }
    }
    $flutterDirs = Get-ChildItem -Path "$env:USERPROFILE" -Directory -Filter 'flutter' -ErrorAction SilentlyContinue
    foreach ($fd in $flutterDirs) {
        Get-ChildItem -Path $fd.FullName -Recurse -Depth 2 -Directory -Filter 'build' -ErrorAction SilentlyContinue |
            ForEach-Object {
                $sizeBytes = Get-FolderSize -Path $_.FullName
                if ($sizeBytes -gt 0) {
                    $Script:ScanResults += @{
                        Category = 'Dev'
                        Path     = 'FLUTTER_BUILD:' + $_.FullName
                        SizeMB   = [math]::Round($sizeBytes / 1MB, 2)
                        Risk     = 'MEDIUM'
                    }
                }
            }
    }
    $androidSdkPaths = @(
        "$env:LOCALAPPDATA\Android\Sdk\build-tools"
        "$env:LOCALAPPDATA\Android\Sdk\platforms"
        "$env:APPDATA\Android\Sdk\build-tools"
        "$env:APPDATA\Android\Sdk\platforms"
    )
    foreach ($asp in $androidSdkPaths) {
        if (Test-Path -LiteralPath $asp) {
            Get-ChildItem -LiteralPath $asp -Directory -Force -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -match '^\d+' } |
                ForEach-Object {
                    $sizeBytes = Get-FolderSize -Path $_.FullName
                    if ($sizeBytes -gt 0) {
                        $Script:ScanResults += @{
                            Category = 'Dev'
                            Path     = $_.FullName
                            SizeMB   = [math]::Round($sizeBytes / 1MB, 2)
                            Risk     = 'MEDIUM'
                        }
                    }
                }
        }
    }
}

# =============================================
# SCANNER: APP CACHES
# =============================================
function Scan-AppCaches {
    Write-Host '  [*] Scanning app caches...' -ForegroundColor Yellow
    $targets = @(
        @{ Path = "$env:APPDATA\Code\Cache"; Risk = 'LOW' }
        @{ Path = "$env:APPDATA\Code\CachedData"; Risk = 'LOW' }
        @{ Path = "$env:APPDATA\Code\CachedExtensionVSIXs"; Risk = 'LOW' }
        @{ Path = "$env:LOCALAPPDATA\JetBrains"; Risk = 'MEDIUM' }
        @{ Path = "$env:LOCALAPPDATA\Canva\Cache"; Risk = 'LOW' }
        @{ Path = "$env:APPDATA\Zoom\Cache"; Risk = 'LOW' }
        @{ Path = "$env:LOCALAPPDATA\Zoom\Cache"; Risk = 'LOW' }
        @{ Path = "$env:APPDATA\Slack\Cache"; Risk = 'LOW' }
        @{ Path = "$env:LOCALAPPDATA\Slack\Cache"; Risk = 'LOW' }
        @{ Path = "$env:APPDATA\Microsoft\Teams\Cache"; Risk = 'LOW' }
        @{ Path = "$env:LOCALAPPDATA\Microsoft\Teams\Cache"; Risk = 'LOW' }
        @{ Path = "$env:APPDATA\Discord\Cache"; Risk = 'LOW' }
        @{ Path = "$env:LOCALAPPDATA\Discord\Cache"; Risk = 'LOW' }
        @{ Path = "$env:APPDATA\Spotify\Data"; Risk = 'LOW' }
        @{ Path = "$env:LOCALAPPDATA\Spotify\Cache"; Risk = 'LOW' }
        @{ Path = "$env:LOCALAPPDATA\WhatsApp\Cache"; Risk = 'LOW' }
    )
    foreach ($t in $targets) {
        if (Test-Path -LiteralPath $t.Path) {
            $sizeBytes = Get-FolderSize -Path $t.Path
            if ($sizeBytes -gt 0) {
                $Script:ScanResults += @{
                    Category = 'App'
                    Path     = $t.Path
                    SizeMB   = [math]::Round($sizeBytes / 1MB, 2)
                    Risk     = $t.Risk
                }
            }
        }
    }
}

# =============================================
# LARGE FILES SCANNER
# =============================================
function Scan-LargeFiles {
    param([long]$MinSizeMB = 100)
    Write-Host ''
    Write-Host '  [*] Scanning for large files (>= '"$MinSizeMB"' MB)...' -ForegroundColor Yellow
    $cutoffBytes = $MinSizeMB * 1MB
    $scanPaths = @(
        [Environment]::GetFolderPath('Desktop')
        [Environment]::GetFolderPath('MyDocuments')
        "$env:USERPROFILE\Downloads"
        "$env:USERPROFILE\Documents"
        "$env:USERPROFILE\Desktop"
        "$env:USERPROFILE\Videos"
        "$env:USERPROFILE\Pictures"
        "$env:USERPROFILE\Music"
        "$env:USERPROFILE\OneDrive"
    )
    $results = @()
    foreach ($sp in $scanPaths) {
        if (Test-Path -LiteralPath $sp) {
            Write-Host ('    Checking ' + $sp + '...') -ForegroundColor DarkGray
            try {
                Get-ChildItem -LiteralPath $sp -Recurse -Force -ErrorAction SilentlyContinue -File |
                    Where-Object { $_.Length -ge $cutoffBytes } |
                    ForEach-Object {
                        $results += @{
                            Path         = $_.FullName
                            SizeMB       = [math]::Round($_.Length / 1MB, 2)
                            LastModified = $_.LastWriteTime
                        }
                    }
            } catch {}
        }
    }
    $results = $results | Sort-Object -Property SizeMB -Descending
    if ($results.Count -eq 0) {
        Write-Host '  [OK] No large files found.' -ForegroundColor Green
        return
    }
    Write-Host ''
    Write-Host '  Large files found:' -ForegroundColor Yellow
    Write-Host '  +' + ('-' * 76) + '+' -ForegroundColor Cyan
    Write-Host ('  | {0,-5} {1,-45} {2,10} {3,12} |' -f 'No', 'File', 'Size', 'Modified') -ForegroundColor Cyan
    Write-Host '  +' + ('-' * 76) + '+' -ForegroundColor Cyan
    $displayCount = [math]::Min(50, $results.Count)
    for ($i = 0; $i -lt $displayCount; $i++) {
        $item = $results[$i]
        $num = $i + 1
        $name = $item.Path
        if ($name.Length -gt 43) { $name = '...' + $name.Substring($name.Length - 40) }
        $size = Format-Size -Bytes ($item.SizeMB * 1MB)
        $mod = $item.LastModified.ToString('yyyy-MM-dd')
        Write-Host ('  | {0,-5} {1,-45} {2,10} {3,12} |' -f $num, $name, $size, $mod)
    }
    if ($results.Count -gt 50) {
        Write-Host ('  | ... and ' + ($results.Count - 50) + ' more files')
    }
    Write-Host '  +' + ('-' * 76) + '+' -ForegroundColor Cyan
    Write-Host ''
    Write-Host 'Press any key to return to menu...' -ForegroundColor Gray
    $null = $Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown')
}

function Show-HugeFilesBreakdown {
    $results = $Script:ScanResults
    if ($results.Count -eq 0) {
        Write-Host '  [X] No data. Run scan first.' -ForegroundColor Red
        Write-Host ''
        Write-Host 'Press any key to return to menu...' -ForegroundColor Gray
        $null = $Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown')
        return
    }
    $groups = $results | Group-Object -Property Category
    Write-Host ''
    Write-Host '  Breakdown by category:' -ForegroundColor Yellow
    Write-Host '  +' + ('-' * 62) + '+' -ForegroundColor Cyan
    Write-Host ('  | {0,-20} {1,10} {2,14} |' -f 'Category', 'Items', 'Total Size') -ForegroundColor Cyan
    Write-Host '  +' + ('-' * 62) + '+' -ForegroundColor Cyan
    $grandTotal = 0
    foreach ($g in $groups) {
        $totalSize = ($g.Group | Measure-Object -Property SizeMB -Sum).Sum
        if (-not $totalSize) { $totalSize = 0 }
        $grandTotal += $totalSize
        Write-Host ('  | {0,-20} {1,10} {2,14} |' -f $g.Name, $g.Count, (Format-Size -Bytes ($totalSize * 1MB)))
    }
    Write-Host '  +' + ('-' * 62) + '+' -ForegroundColor Cyan
    Write-Host ('  | {0,-20} {1,10} {2,14} |' -f 'TOTAL', $results.Count, (Format-Size -Bytes ($grandTotal * 1MB))) -ForegroundColor Yellow
    Write-Host '  +' + ('-' * 62) + '+' -ForegroundColor Cyan
    Write-Host ''
    Write-Host 'Press any key to return to menu...' -ForegroundColor Gray
    $null = $Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown')
}

# =============================================
# DELETE FUNCTION
# =============================================
function Remove-SelectedItems {
    param([array]$ItemsToDelete)
    $total = $ItemsToDelete.Count
    Write-Host ''
    Write-Host ('  [*] Menghapus ' + $total + ' item(s)...') -ForegroundColor Yellow
    $deletedCount = 0
    $failedCount = 0
    $freedBytes = 0L
    for ($i = 0; $i -lt $total; $i++) {
        $item = $ItemsToDelete[$i]
        $path = $item.Path
        Show-ProgressBar -Current $i -Total $total -Label 'Menghapus...'
        Write-Host ('    [' + ($i + 1) + '/' + $total + '] ' + $path) -ForegroundColor DarkGray
        try {
            if ($path -eq 'RECYCLE_BIN') {
                $shell = New-Object -ComObject Shell.Application
                $shell.NameSpace(0xa).Items() | ForEach-Object {
                    try { $_.InvokeVerb('delete') } catch {}
                }
                $freedBytes += [long]($item.SizeMB * 1MB)
                $deletedCount++
                Write-Host '  [OK] Recycle Bin emptied' -ForegroundColor Green
                continue
            }
            if ($path.StartsWith('VS_BINOBJ:')) {
                $realPath = $path.Substring(9)
                if (Test-Path -LiteralPath $realPath) {
                    $extensions = @('.obj', '.pdb', '.log', '.tlog', '.lastbuildstate', '.unsuccessfulbuild')
                    Get-ChildItem -LiteralPath $realPath -Recurse -Force -ErrorAction SilentlyContinue -File |
                        Where-Object { $extensions -contains $_.Extension } |
                        Remove-Item -Force -ErrorAction SilentlyContinue
                }
                $freedBytes += [long]($item.SizeMB * 1MB)
                $deletedCount++
                Write-Host '  [OK] VS compiler files cleaned' -ForegroundColor Green
                continue
            }
            if ($path.StartsWith('FLUTTER_BUILD:')) {
                $realPath = $path.Substring(14)
                if (Test-Path -LiteralPath $realPath) {
                    Remove-Item -LiteralPath $realPath -Recurse -Force -ErrorAction SilentlyContinue
                }
                $freedBytes += [long]($item.SizeMB * 1MB)
                $deletedCount++
                Write-Host '  [OK] Flutter build folder removed' -ForegroundColor Green
                continue
            }
            if (Test-Path -LiteralPath $path) {
                $itemObj = Get-Item -LiteralPath $path -ErrorAction SilentlyContinue
                if ($itemObj -and $itemObj.PSIsContainer) {
                    Remove-Item -LiteralPath $path -Recurse -Force -ErrorAction SilentlyContinue
                } else {
                    Remove-Item -LiteralPath $path -Force -ErrorAction SilentlyContinue
                }
                if (Test-Path -LiteralPath $path) {
                    Write-Host '  [X] Gagal menghapus' -ForegroundColor Red
                    $failedCount++
                } else {
                    $freedBytes += [long]($item.SizeMB * 1MB)
                    $deletedCount++
                    Write-Host '  [OK] Deleted' -ForegroundColor Green
                }
            } else {
                Write-Host '  [-] Path not found' -ForegroundColor Yellow
            }
        } catch {
            Write-Host ('  [X] Error: ' + $_.Exception.Message) -ForegroundColor Red
            $failedCount++
        }
    }
    Write-Progress -Activity 'Menghapus...' -Completed
    Write-Host ''
    Write-Host '  ======== HASIL ========' -ForegroundColor Cyan
    Write-Host ('  Berhasil: ' + $deletedCount) -ForegroundColor Green
    Write-Host ('  Gagal: ' + $failedCount) -ForegroundColor Red
    Write-Host ('  Ruang dibebaskan: ' + (Format-Size -Bytes $freedBytes)) -ForegroundColor Yellow
    Write-Log -Message ("Deleted $deletedCount items, freed " + (Format-Size -Bytes $freedBytes)) -Level 'INFO'
}

# =============================================
# UI FUNCTIONS
# =============================================
function Show-Header {
    Clear-Host
    $disk = Get-DiskStatus
    Write-Host '+----------------------------------------------+' -ForegroundColor Cyan
    Write-Host '|          DISK CLEANER TOOL v2.0              |' -ForegroundColor Yellow
    Write-Host '+----------------------------------------------+' -ForegroundColor Cyan
    if ($disk) {
        $barLen = 20
        $usedPct = 100 - $disk.PercentFree
        $filled = [math]::Round($usedPct / 100 * $barLen)
        $empty = $barLen - $filled
        $bar = '[' + ('#' * $filled) + ('-' * $empty) + ']'
        Write-Host ('| [OK] C: ' + $disk.TotalGB + ' GB | Used: ' + $disk.UsedGB + ' GB | Free: ' + $disk.FreeGB + ' GB (' + $disk.PercentFree + '%)     |') -ForegroundColor Green
        Write-Host ('|      ' + $bar + ' ' + $usedPct + '% used                          |') -ForegroundColor Green
    } else {
        Write-Host '| [X] Disk status unavailable' -ForegroundColor Red
    }
    Write-Host '+----------------------------------------------+' -ForegroundColor Cyan
}

function Show-Menu {
    Show-Header
    Write-Host ''
    Write-Host '  Menu:' -ForegroundColor White
    Write-Host ''
    Write-Host '  [1] Scan and Bersihkan Sampah Besar (>= 100MB, Low Risk only)' -ForegroundColor Cyan
    Write-Host '  [2] Scan and Bersihkan Semua Sampah (>= 10MB, All items)' -ForegroundColor Cyan
    Write-Host '  [3] Analisis File Besar (Large Files Scanner)' -ForegroundColor Cyan
    Write-Host '  [0] Keluar' -ForegroundColor Cyan
    Write-Host ''
    Write-Host '+----------------------------------------------+' -ForegroundColor Cyan
}

# =============================================
# MAIN FUNCTIONS
# =============================================
function Invoke-SimpleClean {
    param([double]$MinSizeMB = 100, [string]$MaxRisk = 'LOW')
    $Script:ScanResults = @()
    Write-Host ''
    Write-Host '  Scanning...' -ForegroundColor Yellow
    Scan-BrowserCache
    Scan-TempFiles
    Scan-DevCaches
    Scan-AppCaches
    $filtered = $Script:ScanResults | Where-Object { $_.SizeMB -ge $MinSizeMB }
    if ($MaxRisk -eq 'LOW') {
        $filtered = $filtered | Where-Object { $_.Risk -eq 'LOW' }
    }
    $filtered = $filtered | Sort-Object -Property SizeMB -Descending
    if ($filtered.Count -eq 0) {
        Write-Host '  [OK] No items found to clean.' -ForegroundColor Green
        Write-Host ''
        Write-Host 'Press any key to return to menu...' -ForegroundColor Gray
        $null = $Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown')
        return
    }
    Write-Host ''
    Write-Host '  Items to clean:' -ForegroundColor Yellow
    Write-Host '  +' + ('-' * 70) + '+' -ForegroundColor Cyan
    Write-Host ('  | {0,-5} {1,-38} {2,10} {3,10} |' -f 'No', 'Path', 'Size', 'Risk') -ForegroundColor Cyan
    Write-Host '  +' + ('-' * 70) + '+' -ForegroundColor Cyan
    for ($i = 0; $i -lt $filtered.Count; $i++) {
        $item = $filtered[$i]
        $num = $i + 1
        $p = $item.Path
        if ($p.Length -gt 36) { $p = '...' + $p.Substring($p.Length - 33) }
        $size = Format-Size -Bytes ($item.SizeMB * 1MB)
        $r = switch ($item.Risk) {
            'LOW' { '[L]' }
            'MEDIUM' { '[M]' }
            'HIGH' { '[H]' }
            default { '[?]' }
        }
        Write-Host ('  | {0,-5} {1,-38} {2,10} {3,10} |' -f $num, $p, $size, $r)
    }
    Write-Host '  +' + ('-' * 70) + '+' -ForegroundColor Cyan
    $totalSize = ($filtered | Measure-Object -Property SizeMB -Sum).Sum
    if (-not $totalSize) { $totalSize = 0 }
    Write-Host ''
    Write-Host ('  Total: ' + (Format-Size -Bytes ($totalSize * 1MB))) -ForegroundColor Yellow
    Write-Host ''
    $confirm = Read-Host '  Hapus semua file di atas? (Y/N)'
    if ($confirm -eq 'Y' -or $confirm -eq 'y') {
        Remove-SelectedItems -ItemsToDelete $filtered
    } else {
        Write-Host '  [X] Dibatalkan.' -ForegroundColor Red
    }
    Write-Host ''
    Write-Host 'Press any key to return to menu...' -ForegroundColor Gray
    $null = $Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown')
}

function Invoke-MainLoop {
    do {
        Show-Menu
        $choice = Read-Host '  Pilihan'
        Write-Host ''
        switch ($choice) {
            '1' {
                Invoke-SimpleClean -MinSizeMB 100 -MaxRisk 'LOW'
            }
            '2' {
                Invoke-SimpleClean -MinSizeMB 10 -MaxRisk 'HIGH'
            }
            '3' {
                Show-Header
                Write-Host ''
                Write-Host '  [3] Analisis File Besar' -ForegroundColor Yellow
                Write-Host ''
                Write-Host '  [1] Scan for files >= 100 MB' -ForegroundColor Cyan
                Write-Host '  [2] Show breakdown by category' -ForegroundColor Cyan
                Write-Host '  [0] Back to main menu' -ForegroundColor Cyan
                Write-Host ''
                $subChoice = Read-Host '  Pilihan'
                switch ($subChoice) {
                    '1' { Scan-LargeFiles -MinSizeMB 100 }
                    '2' { Show-HugeFilesBreakdown }
                }
            }
            '0' {
                Write-Host '  [OK] Keluar aplikasi.' -ForegroundColor Green
                Write-Log -Message 'Application exited by user' -Level 'INFO'
            }
            default {
                Write-Host '  [X] Pilihan tidak valid.' -ForegroundColor Red
                Start-Sleep -Seconds 1
            }
        }
    } until ($choice -eq '0')
}

# =============================================
# ENTRY POINT
# =============================================
Write-Log -Message 'Application started' -Level 'INFO'
Invoke-MainLoop
