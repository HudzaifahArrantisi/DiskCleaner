# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

A standalone Windows disk-cleanup utility written in PowerShell. No build system, no dependencies, no tests — the deliverables are single scripts that end users run directly. Documentation is bilingual (English + Indonesian).

## Running & Development Commands

### Running the Interactive Tools
Both scripts require Administrator privileges (they check and self-elevate via `Start-Process -Verb RunAs`).
If execution policy blocks running scripts, run: `Set-ExecutionPolicy -ExecutionPolicy Bypass -Scope Process`.

```powershell
# Run the original interactive script (v1.0)
.\DiskCleaner.ps1

# Run the updated, feature-rich interactive tool (v1.2.0)
.\DiskCleaner_Tool.ps1
```

### Syntax Validation & File Encoding Check
Before proposing edits or committing, validate script syntax and ensure proper UTF-8 BOM encoding:

```powershell
# Run syntax validation on DiskCleaner_Tool.ps1
powershell -ExecutionPolicy Bypass -File .\check_syntax.ps1

# Fix file encoding for DiskCleaner_Tool.ps1 (forces UTF-8 BOM)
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

There are two interactive cleaner implementations in the root directory:

### 1. DiskCleaner_Tool.ps1 (v1.2.0 - Active / Main Tool)
This is the newer, feature-rich version. It uses a category-based selection menu (0-14 choices) separating scanning and deletion by target category or executing all at once.
- **Scanners**: 12 modular scanners (e.g., `Scan-VisualStudio`, `Scan-AndroidGradle`, `Scan-AndroidSdk`, `Scan-Flutter`, `Scan-NpmYarnPnpm`, `Scan-NuGet`, `Scan-PlatformIO`, `Scan-IdeCaches`, `Scan-WindowsTempRecycle`, `Scan-BrowserCaches`, `Scan-AppCaches`, `Scan-LargeFiles`).
- **Data flow**: Scans append item details directly to the script-scoped `$script:ScanResults`. Deletions confirm via `Invoke-DeleteItems` using `YES` prompt confirmation.
- **Disk Analysis**: Option 13 executes `Scan-LargeFiles` mapping files above a threshold (default 50MB) and stores findings in `$script:LargeFilesResult`. Option 14 renders `Show-HugeFilesBreakdown` analyzing space by category.

### 2. DiskCleaner.ps1 (v1.0 - Alternate Tool)
This is the older version structured into 11 numbered sections. It uses a single unified scan flow where items are rated by safety risk.
- **Safety Rating**: `Get-SafetyRating` categorizes items as LOW, MEDIUM, or HIGH based on their types. Unrecognized types default to HIGH risk.
- **Scanners**: 4 coarse categories (`Scan-BrowserCache`, `Scan-TempFiles`, `Scan-DevCaches`, `Scan-AppCaches`).
- **Data flow**: Scan outputs append to `$ScanResults`. Selection and dry-run are managed interactively through `Show-ScanResults` / `Show-SelectionMenu` / `Invoke-DryRun`.

## Known Issues & Quirks to be Aware of

- **UTF-8 BOM Requirement**: PowerShell 5.1 console output for ASCII boxes and emojis requires scripts to be encoded in UTF-8 with BOM. If emojis show up corrupted or syntax checks fail, run `fix_encoding.ps1`.
- **Scoping Issues**: In `DiskCleaner.ps1`, `$ScanResults += ...` inside scanner functions appends to a local copy because the variable is not explicitly qualified. When writing to script-level results, use `$script:ScanResults` (as done in `DiskCleaner_Tool.ps1`).
- **Conditional Return Syntax**: PowerShell does not support returning conditional constructs directly (e.g. `return if ($cond) { val }`). Rewrite conditional returns as standard `if/else` statements.
- **Paths**: Paths are dynamically resolved using environment variables (`$env:LOCALAPPDATA`, `$env:APPDATA`, `$env:USERPROFILE`, `$env:TEMP`).

## Editing Conventions

- **Console Output**: User-facing output uses colored `Write-Host` (cyan/yellow/green/red) and must preserve structural ASCII borders and emojis.
- **Logging**: Write log entries to the daily file via `Write-Log`. Keep logs consistent with console outputs. Daily logs are written to `C:\Users\<user>\DiskCleaner_Log\cleaner_YYYYMMDD.log`.
- **Documentation**: If changing scan categories or adding files, update the text manuals under `Documentation/` and the root `README.txt` and `FOLDER_STRUCTURE.txt`.
