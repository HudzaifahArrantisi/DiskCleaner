# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A standalone Windows disk-cleanup utility written in PowerShell. No build system, no dependencies, no tests — the deliverable is a single script `DiskCleaner.ps1` that end users run directly. Documentation is bilingual (English + Indonesian).

## Running & Development Commands

### Running the interactive tool
The script requires Administrator privileges (it checks and self-elevates via `Start-Process -Verb RunAs`).
If execution policy blocks running scripts, run: `Set-ExecutionPolicy -ExecutionPolicy Bypass -Scope Process`.

```powershell
# Run the interactive script (v1.3.0)
.\DiskCleaner.ps1
```

### Syntax Validation & File Encoding Check
Before proposing edits or committing, validate script syntax and ensure proper UTF-8 BOM encoding:

```powershell
# Run syntax validation on DiskCleaner.ps1
powershell -ExecutionPolicy Bypass -File .\check_syntax.ps1

# Fix file encoding for DiskCleaner.ps1 (forces UTF-8 BOM)
powershell -ExecutionPolicy Bypass -File .\fix_encoding.ps1
```

### Running Alternative/Legacy Non-Interactive Scripts
```powershell
# Run legacy CLI scripts from elevated shell
.\Backup\cleanup_disk.ps1 -Safe        # npm/temp/pip/hibernation
.\Backup\cleanup_disk.ps1 -Moderate    # + VS Code extensions
.\Backup\cleanup_disk.ps1 -Aggressive  # + .bun + .gemini
.\Backup\cleanup_disk.ps1 -Check       # disk usage report only
```

## Architecture

`DiskCleaner.ps1` (v1.3.0) is a consolidated interactive script designed for ease of use with a direct, streamlined flow:

### 1. Main Menu Options
- **[1] Pembersihan Cepat & Aman**: Runs all scanners but filters for `Risk -eq "LOW"` items. Displays preview and asks "Apakah Anda ingin menghapus semua file sampah di atas? (Y/N)".
- **[2] Pembersihan Mendalam**: Runs all scanners and includes both `LOW` and `MEDIUM` risk items. Displays preview and asks "Apakah Anda ingin menghapus semua file sampah di atas? (Y/N)".
- **[3] Analisis Disk**: Opens a submenu to walk the drive for large files (`Scan-LargeFiles`) or display the ASCII breakdown chart (`Show-HugeFilesBreakdown`).
- **[0] Keluar Aplikasi**: Exits the script.

### 2. Scanner Categories
Scanners append hashtable rows to `$script:ScanResults`. Target paths are built using env vars (e.g. `$env:LOCALAPPDATA`, `$env:APPDATA`, `$env:USERPROFILE`, `$env:TEMP`).
- **Scan-BrowserCache**: Chrome, Edge, Firefox, Brave, and Opera caches.
- **Scan-TempFiles**: User/System temp, Prefetch, CBS Logs, Crash Dumps, Windows Update Cache, and Recycle Bin.
- **Scan-DevCaches**: npm/Yarn/pnpm caches, NuGet cache, pip cache, dotnet scratch, Composer cache, Maven repository, Gradle caches, Go modules, PlatformIO caches, VS projects build directories (`bin/obj/.vs`), Flutter build directories, and old Android SDK build-tools/platforms.
- **Scan-AppCaches**: VS Code caches & extensions, JetBrains caches & logs, Canva/Zoom caches, and messaging caches (Slack, Teams, Discord, Spotify, WhatsApp).

### 3. Deletion (`Remove-SelectedItems`)
Funnels deletion of items passed via parameter `-ItemsToDelete`. It handles:
- Recycle Bin purging using a COM Application Namespace `0xa` shell object.
- Safe compiler folder cleanups: VS compiler folders (path prefixed with `VS_BINOBJ:`) and Flutter build folders (prefixed with `FLUTTER_BUILD:`) are cleaned safely to protect project source files.
- Default path purges using recursive force deletion.

## Known Issues & Quirks to be Aware of

- **UTF-8 BOM Requirement**: PowerShell 5.1 console output for ASCII boxes and emojis requires scripts to be encoded in UTF-8 with BOM. If emojis show up corrupted or syntax checks fail, run `fix_encoding.ps1`.
- **Scoping**: All scanning variables (`$script:ScanResults`, `$script:DiskBefore`, etc.) must use `$script:` scope to propagate properly from functions to the main loop.
- **Conditional Return Syntax**: PowerShell does not support returning conditional constructs directly (e.g. `return if ($cond) { val }`). Use standard `if/else` statements.
- **Paths**: Paths are dynamically resolved using environment variables (`$env:LOCALAPPDATA`, `$env:APPDATA`, `$env:USERPROFILE`, `$env:TEMP`).

## Editing Conventions

- **Console Output**: User-facing output uses colored `Write-Host` (cyan/yellow/green/red) and must preserve structural ASCII borders and emojis.
- **Logging**: Write log entries to the daily file via `Write-Log`. Daily logs are written to `C:\Users\<user>\DiskCleaner_Log\cleaner_YYYYMMDD.log`.
- **Documentation**: If changing scan categories or menus, update the text manuals under `Documentation/` and the root `README.txt` and `FOLDER_STRUCTURE.txt`.
