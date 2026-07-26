$scriptPath = Join-Path $PSScriptRoot "DiskCleaner.ps1"
if (Test-Path $scriptPath) {
    $content = Get-Content $scriptPath -Raw
    # Save with BOM (UTF8 encoding with BOM is default for Out-File on PS5.1+ but let's force it)
    [System.IO.File]::WriteAllText($scriptPath, $content, [System.Text.Encoding]::UTF8)
    Write-Host "Done - saved DiskCleaner.ps1 with UTF8 BOM"
} else {
    Write-Host "Error: DiskCleaner.ps1 not found at $scriptPath" -ForegroundColor Red
}
