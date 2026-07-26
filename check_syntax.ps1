$scriptPath = Join-Path $PSScriptRoot "DiskCleaner.ps1"
if (Test-Path $scriptPath) {
    $content = Get-Content $scriptPath -Raw
    [System.IO.File]::WriteAllText($scriptPath, $content, [System.Text.Encoding]::UTF8)
    Write-Host "Saved DiskCleaner.ps1 with UTF8 BOM"
    $sb = [ScriptBlock]::Create($content)
    Write-Host "OK - No syntax errors in DiskCleaner.ps1" -ForegroundColor Green
} else {
    Write-Host "Error: DiskCleaner.ps1 not found at $scriptPath" -ForegroundColor Red
}
