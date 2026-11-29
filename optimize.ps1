[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost','',Justification='Interaktives Konsolenmenü mit farbiger Statusanzeige.')]
param()

$ErrorActionPreference = 'Continue'
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
Import-Module (Join-Path $root 'modules\Common.psm1') -Force
Import-Module (Join-Path $root 'modules\Cleanup.psm1') -Force
Import-Module (Join-Path $root 'modules\Analysis.psm1') -Force

if (-not (Test-ToolkitAdministrator)) {
    Write-Status 'Administratorrechte erforderlich. Das Startskript fordert sie automatisch an.' 'Error'
    Write-Status 'Bitte Start-Cleanup.bat oder Start-Cleanup.ps1 verwenden.' 'Warning'
    exit 1
}

Write-ToolkitLog 'Cleanup Toolkit gestartet.'
$script:DryRun = $false
$script:RunSummary = New-Object System.Collections.Generic.List[object]

function Show-Header {
    Clear-Host
    Write-Host '============================================================' -ForegroundColor Cyan
    Write-Host ' Windows Cleanup Toolkit  |  Windows 10/11' -ForegroundColor Cyan
    Write-Host '============================================================' -ForegroundColor Cyan
    $mode = if ($script:DryRun) { 'TROCKENLAUF – es wird nichts gelöscht' } else { 'Bereinigungsmodus' }
    Write-Host ("Modus: {0}" -f $mode) -ForegroundColor $(if ($script:DryRun) {'Yellow'} else {'Green'})
    Write-Host ("Log:   {0}" -f (Join-Path $root ('logs\cleanup-{0}.log' -f (Get-Date -Format 'yyyyMMdd')))) -ForegroundColor DarkGray
    Write-Host ''
}

function Add-Summary($Result) { if ($null -ne $Result) { $script:RunSummary.Add($Result) } }
function Invoke-OneTarget([string]$Id) {
    $target = Get-CleanupTargets | Where-Object Id -eq $Id | Select-Object -First 1
    if (-not $target) { return }
    Write-Host ("`n{0}: {1}" -f $target.Name,$target.Path) -ForegroundColor Cyan
    if (-not $script:DryRun -and -not (Confirm-ToolkitAction "Aktion '$($target.Name)' ausführen?")) {
        Write-ToolkitLog "Aktion abgebrochen: $($target.Name)" 'WARNING'
        Add-Summary ([pscustomobject]@{Name=$target.Name;Status='Abgebrochen';Bytes=0})
        return
    }
    Add-Summary (Invoke-PathCleanup -Target $target -DryRun:$script:DryRun)
}
function Invoke-AllCleanup {
    $before = Get-FreeSpaceSnapshot
    Write-Host 'Speicherplatz vor Bereinigung:' -ForegroundColor Cyan
    foreach ($drive in ($before.Keys | Sort-Object)) { Write-Host ("  {0} {1} frei" -f $drive,(Format-Bytes $before[$drive])) }
    foreach ($target in Get-CleanupTargets) {
        Write-Host ("`n{0}: {1}" -f $target.Name,$target.Path) -ForegroundColor Cyan
        if (-not $script:DryRun -and -not (Confirm-ToolkitAction "Aktion '$($target.Name)' ausführen?")) {
            Write-ToolkitLog "Aktion abgebrochen: $($target.Name)" 'WARNING'
            Add-Summary ([pscustomobject]@{Name=$target.Name;Status='Abgebrochen';Bytes=0})
            continue
        }
        Add-Summary (Invoke-PathCleanup -Target $target -DryRun:$script:DryRun)
    }
    Write-Host ''
    if ($script:DryRun) { Write-Status 'Trockenlauf: Speicherplatz wurde nicht verändert.' 'Warning' }
    else {
        $after = Get-FreeSpaceSnapshot
        Write-Status 'Speicherplatz nach Bereinigung:' 'Info'
        foreach ($drive in ($after.Keys | Sort-Object)) {
            $delta = [int64]0
            if ($before.ContainsKey($drive)) { $delta = $after[$drive] - $before[$drive] }
            Write-Host ("  {0} {1} frei (Veränderung {2})" -f $drive,(Format-Bytes $after[$drive]),(Format-Bytes $delta))
        }
    }
}
function Show-RunSummary {
    if ($script:RunSummary.Count -eq 0) { return }
    Write-Host ''
    Write-Status 'Zusammenfassung dieser Sitzung' 'Info'
    foreach ($item in $script:RunSummary) {
        $amount = if ($item.Bytes -gt 0) { Format-Bytes $item.Bytes } else { '–' }
        Write-Host ("  {0,-34} {1,-16} {2}" -f $item.Name,$item.Status,$amount)
    }
    Write-ToolkitLog ("Sitzungszusammenfassung: {0} Aktionen." -f $script:RunSummary.Count)
}

$exit = $false
while (-not $exit) {
    Show-Header
    Write-Host '[1] Laufwerke analysieren (große Dateien und 20 größte Ordner)'
    Write-Host '[2] Windows-Temp bereinigen'
    Write-Host '[3] Benutzer-Temp bereinigen'
    Write-Host '[4] Windows Update Download-Cache bereinigen'
    Write-Host '[5] DirectX Shader Cache bereinigen'
    Write-Host '[6] Error Reports und Crash Dumps bereinigen'
    Write-Host '[7] Papierkorb leeren'
    Write-Host '[8] DISM Component Cleanup ausführen'
    Write-Host '[9] Alle Dateicaches bereinigen'
    Write-Host ('[D] Trockenlauf umschalten (aktuell: {0})' -f $(if($script:DryRun){'AN'}else{'AUS'}))
    Write-Host '[S] Sitzung zusammenfassen'
    Write-Host '[0] Beenden'
    Write-Host ''
    $choice = (Read-Host 'Auswahl').Trim().ToUpperInvariant()
    Write-ToolkitLog "Menüauswahl: $choice"
    switch ($choice) {
        '1' { $null = Invoke-DriveAnalysis; Read-Host 'Enter zum Fortfahren' | Out-Null }
        '2' { Invoke-OneTarget '1'; Read-Host 'Enter zum Fortfahren' | Out-Null }
        '3' { Invoke-OneTarget '2'; Read-Host 'Enter zum Fortfahren' | Out-Null }
        '4' { Invoke-OneTarget '3'; Read-Host 'Enter zum Fortfahren' | Out-Null }
        '5' { Invoke-OneTarget '4'; Read-Host 'Enter zum Fortfahren' | Out-Null }
        '6' {
            Invoke-OneTarget '5'; Invoke-OneTarget '6'; Invoke-OneTarget '7'; Invoke-OneTarget '8'
            Read-Host 'Enter zum Fortfahren' | Out-Null
        }
        '7' { Add-Summary (Invoke-RecycleBinCleanup -DryRun:$script:DryRun); Read-Host 'Enter zum Fortfahren' | Out-Null }
        '8' { Add-Summary (Invoke-DismComponentCleanup -DryRun:$script:DryRun); Read-Host 'Enter zum Fortfahren' | Out-Null }
        '9' { Invoke-AllCleanup; Read-Host 'Enter zum Fortfahren' | Out-Null }
        'D' { $script:DryRun = -not $script:DryRun; Write-ToolkitLog "Trockenlauf: $($script:DryRun)"; }
        'S' { Show-RunSummary; Read-Host 'Enter zum Fortfahren' | Out-Null }
        '0' { $exit = $true }
        default { Write-Status 'Ungültige Auswahl.' 'Error'; Start-Sleep -Seconds 1 }
    }
}
Show-RunSummary
Write-ToolkitLog 'Cleanup Toolkit beendet.' 'SUCCESS'
Write-Status "Logdatei: $(Join-Path $root ('logs\cleanup-{0}.log' -f (Get-Date -Format 'yyyyMMdd')))" 'Info'
