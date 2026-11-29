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

# ============================================================
# 2. Clean Up
# ============================================================

function Format-DataSize {

    param(
        [Parameter(Mandatory = $true)]
        [double]$Bytes
    )

    $units = @("B", "KB", "MB", "GB", "TB")
    $unitIndex = 0

    while ($Bytes -ge 1024 -and $unitIndex -lt ($units.Count - 1)) {

        $Bytes = $Bytes / 1024
        $unitIndex++
    }

    return ("{0:N2} {1}" -f $Bytes, $units[$unitIndex])
}
function Invoke-Cleanup {
    Clear-Host
    Write-Host '========================================' -ForegroundColor Cyan
    Write-Host ' Clean Up – Vorschau' -ForegroundColor Cyan
    Write-Host '========================================' -ForegroundColor Cyan
    Write-Host ''

    $targets = @(Get-CleanupTargets)
    foreach ($target in $targets) {
        if (Test-Path -LiteralPath $target.Path) {
            $size = Get-TargetSize -Path $target.Path
            $fileCount = 0
            if ((Get-Item -LiteralPath $target.Path -Force).PSIsContainer) {
                $fileCount = @(Get-ChildItem -LiteralPath $target.Path -File -Force -Recurse -ErrorAction SilentlyContinue).Count
            } else { $fileCount = 1 }
            Write-Host ('[{0}] {1,-38} {2,8} Dateien  {3,10}' -f $target.Id,$target.Name,$fileCount,(Format-Bytes $size))
        } else {
            Write-Host ('[{0}] {1,-38} nicht vorhanden' -f $target.Id,$target.Name) -ForegroundColor DarkGray
        }
    }
    Write-Host '[A] Alle vorhandenen Cache- und Dump-Ziele'
    Write-Host '[R] Papierkorb (separate Bestätigung)'
    Write-Host '[0] Zurück'
    Write-Host ''
    Write-Host 'Hinweis: DNS-Cache wird über den eigenen Menüpunkt geleert.' -ForegroundColor DarkGray
    Write-ToolkitLog 'Cleanup-Vorschau angezeigt.'

    $before = Get-FreeSpaceSnapshot
    Write-Host ''
    Write-Host 'Freier Speicher vor der Bereinigung:' -ForegroundColor Cyan
    foreach ($drive in ($before.Keys | Sort-Object)) {
        Write-Host ('  {0}: {1}' -f $drive,(Format-Bytes $before[$drive]))
    }
    $selection = (Read-Host 'Ziel(e) wählen (z. B. 1,2 oder A)').Trim().ToUpperInvariant()
    if ($selection -eq '0' -or [string]::IsNullOrWhiteSpace($selection)) {
        Write-ToolkitLog 'Cleanup abgebrochen; keine Änderungen vorgenommen.' 'WARNING'
        return
    }

    $selected = @()
    if ($selection -eq 'A') {
        $selected = @($targets | Where-Object { Test-Path -LiteralPath $_.Path })
    } else {
        foreach ($id in ($selection -split '[,; ]+' | Where-Object { $_ })) {
            $target = $targets | Where-Object { $_.Id -eq $id } | Select-Object -First 1
            if ($target -and (Test-Path -LiteralPath $target.Path)) { $selected += $target }
            elseif ($id -ne 'R') { Write-Host "Ungültiges oder nicht verfügbares Ziel: $id" -ForegroundColor DarkYellow }
        }
    }

    if ($selected.Count -eq 0 -and $selection -ne 'R') {
        Write-Host 'Keine verfügbaren Ziele ausgewählt.' -ForegroundColor Yellow
        return
    }

    foreach ($target in $selected) {
        if ($script:DryRun) {
            $null = Invoke-PathCleanup -Target $target -DryRun
            continue
        }
        if (Confirm-ToolkitAction ("{0} bereinigen?" -f $target.Name)) {
            $null = Invoke-PathCleanup -Target $target
        } else {
            Write-ToolkitLog "Bereinigung abgebrochen: $($target.Name)" 'WARNING'
        }
    }

    if ($selection -eq 'R' -or ($selection -match '(^|[,; ])R($|[,; ])')) {
        $null = Invoke-RecycleBinCleanup -DryRun:$script:DryRun
    }

    if (-not $script:DryRun) {
        $after = Get-FreeSpaceSnapshot
        Write-Host ''
        Write-Host 'Freier Speicherplatz:' -ForegroundColor Cyan
        foreach ($drive in ($after.Keys | Sort-Object)) {
            $delta = [int64]0
            if ($before.ContainsKey($drive)) { $delta = $after[$drive] - $before[$drive] }
            Write-Host ('  {0}: {1} (Änderung: {2})' -f $drive,(Format-Bytes $after[$drive]),(Format-Bytes $delta))
        }
    } else { Write-Status 'Trockenlauf aktiv: Es wurden keine Dateien gelöscht.' 'Warning' }
    Write-ToolkitLog 'Cleanup-Vorgang abgeschlossen.' 'SUCCESS'
    Write-Host ''
    Read-Host 'Enter zum Fortfahren' | Out-Null
}
# 3. DNS Cache
# ============================================================

function Clear-DNSCache {

    Clear-Host

    Write-Host `
        "========================================" `
        -ForegroundColor Cyan

    Write-Host `
        " DNS Cache" `
        -ForegroundColor Cyan

    Write-Host `
        "========================================" `
        -ForegroundColor Cyan

    Write-Host ""

    Write-ToolkitLog `
        "Manuelle DNS-Cache-Bereinigung gestartet."

    try {

        Clear-DnsClientCache `
            -ErrorAction Stop

        Write-Host `
            "DNS-Cache erfolgreich geleert." `
            -ForegroundColor Green

        Write-ToolkitLog `
            "DNS-Cache erfolgreich geleert." `
            "SUCCESS"
    }
    catch {

        Write-Host `
            "DNS-Cache konnte nicht geleert werden." `
            -ForegroundColor Red

        Write-ToolkitLog `
            "DNS-Cache konnte nicht geleert werden: $($_.Exception.Message)" `
            "ERROR"
    }

    Write-Host ""
    Read-Host "Enter drücken"
}

# ============================================================
# 4. Component Store
# ============================================================

function Invoke-ComponentCleanup {

    Clear-Host

    Write-Host `
        "========================================" `
        -ForegroundColor Cyan

    Write-Host `
        " Windows Component Store" `
        -ForegroundColor Cyan

    Write-Host `
        "========================================" `
        -ForegroundColor Cyan

    Write-Host ""

    Write-ToolkitLog `
        "Component Store Bereinigung gestartet."

    Write-Host `
        "Komponentenbereinigung wird gestartet..." `
        -ForegroundColor Yellow

    DISM.exe `
        /Online `
        /Cleanup-Image `
        /StartComponentCleanup

    if ($LASTEXITCODE -eq 0) {

        Write-Host ""

        Write-Host `
            "Komponentenbereinigung abgeschlossen." `
            -ForegroundColor Green

        Write-ToolkitLog `
            "Component Store erfolgreich bereinigt." `
            "SUCCESS"
    }
    else {

        Write-Host ""

        Write-Host `
            "DISM meldete einen Fehler. Exit Code: $LASTEXITCODE" `
            -ForegroundColor Red

        Write-ToolkitLog `
            "DISM Fehler. Exit Code: $LASTEXITCODE" `
            "ERROR"
    }

    Write-Host ""
    Read-Host "Enter drücken"
}

# ============================================================
# 5. Systemdateien prüfen
# ============================================================

function Invoke-SystemRepair {

    Clear-Host

    Write-Host `
        "========================================" `
        -ForegroundColor Cyan

    Write-Host `
        " Systemdateien prüfen" `
        -ForegroundColor Cyan

    Write-Host `
        "========================================" `
        -ForegroundColor Cyan

    Write-Host ""

    Write-ToolkitLog `
        "SFC Systemdateiprüfung gestartet."

    Write-Host `
        "SFC wird gestartet..." `
        -ForegroundColor Yellow

    Write-Host ""

    sfc.exe /scannow

    Write-Host ""

    if ($LASTEXITCODE -eq 0) {

        Write-Host `
            "Systemdateiprüfung abgeschlossen." `
            -ForegroundColor Green

        Write-ToolkitLog `
            "SFC erfolgreich abgeschlossen." `
            "SUCCESS"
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

function New-SystemRestorePoint {
    [CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
    param()

    Clear-Host
    Write-Host "Erstelle Systemwiederherstellungspunkt..." -ForegroundColor Yellow

    try {

        if ($PSCmdlet.ShouldProcess('Windows-System', 'Systemwiederherstellungspunkt erstellen')) {
            Checkpoint-Computer `
                -Description "Windows Maintenance Toolkit" `
                -RestorePointType "MODIFY_SETTINGS" `
                -ErrorAction Stop
        } else { return }

        Write-Host "Wiederherstellungspunkt wurde erstellt." -ForegroundColor Green
        Write-ToolkitLog "Systemwiederherstellungspunkt erstellt." "SUCCESS"
    }
    catch {

        Write-Host "Wiederherstellungspunkt konnte nicht erstellt werden." -ForegroundColor DarkYellow
        Write-ToolkitLog "Wiederherstellungspunkt fehlgeschlagen: $($_.Exception.Message)" "WARNING"
    }

    Write-Host ""
    Read-Host "Enter drücken"
}

function Restore-BalancedPowerPlan {

    Clear-Host
    Write-Host "Aktiviere das ausgewogene Energieprofil..." -ForegroundColor Yellow

    powercfg /setactive SCHEME_BALANCED

    if ($LASTEXITCODE -eq 0) {

        Write-Host "Ausgewogenes Energieprofil aktiviert." -ForegroundColor Green
        Write-ToolkitLog "Ausgewogenes Energieprofil wiederhergestellt." "SUCCESS"
    }
    else {

        Write-Host "Energieprofil konnte nicht wiederhergestellt werden." -ForegroundColor Red
        Write-ToolkitLog "Wiederherstellung des Energieprofils fehlgeschlagen. Exit Code: $LASTEXITCODE" "ERROR"
    }

    Write-Host ""
    Read-Host "Enter drücken"
}

function Enable-GameDVR {

    Clear-Host
    Write-Host "Aktiviere Hintergrundaufnahme..." -ForegroundColor Yellow

    try {

        $gameConfig = "HKCU:\System\GameConfigStore"
        $gameDvr = "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\GameDVR"

        if (-not (Test-Path $gameConfig)) {
            New-Item -Path $gameConfig -Force -ErrorAction Stop | Out-Null
        }

        if (-not (Test-Path $gameDvr)) {
            New-Item -Path $gameDvr -Force -ErrorAction Stop | Out-Null
        }

        Set-ItemProperty -Path $gameConfig -Name "GameDVR_Enabled" -Type DWord -Value 1 -ErrorAction Stop
        Set-ItemProperty -Path $gameDvr -Name "AppCaptureEnabled" -Type DWord -Value 1 -ErrorAction Stop

        Write-Host "Hintergrundaufnahme aktiviert." -ForegroundColor Green
        Write-ToolkitLog "Game DVR wieder aktiviert." "SUCCESS"
    }
    catch {

        Write-Host "Hintergrundaufnahme konnte nicht aktiviert werden." -ForegroundColor Red
        Write-ToolkitLog "Wiederherstellung von Game DVR fehlgeschlagen: $($_.Exception.Message)" "ERROR"
    }

    Write-Host ""
    Read-Host "Enter drücken"
}

function Disable-StorageOptimization {

    Clear-Host
    Write-Host "Deaktiviere Speicheroptimierung..." -ForegroundColor Yellow

    try {

        Disable-StorageSense -ErrorAction Stop

        Write-Host "Speicheroptimierung deaktiviert." -ForegroundColor Green
        Write-ToolkitLog "Speicheroptimierung deaktiviert." "SUCCESS"
    }
    catch {

        Write-Host "Speicheroptimierung konnte nicht deaktiviert werden." -ForegroundColor DarkYellow
        Write-ToolkitLog "Deaktivierung der Speicheroptimierung fehlgeschlagen: $($_.Exception.Message)" "WARNING"
    }

    Write-Host ""
    Read-Host "Enter drücken"
}

function Show-RecoveryMenu {

    do {

        Clear-Host

        Write-Host "========================================" -ForegroundColor Cyan
        Write-Host " Wiederherstellung" -ForegroundColor Cyan
        Write-Host "========================================" -ForegroundColor Cyan
        Write-Host ""
        Write-Host "[1] Wiederherstellungspunkt erstellen"
        Write-Host "[2] Ausgewogenes Energieprofil wiederherstellen"
        Write-Host "[3] Game DVR wieder aktivieren"
        Write-Host "[4] Speicheroptimierung deaktivieren"
        Write-Host "[0] Zurück"
        Write-Host ""

        $recoveryChoice = Read-Host "Auswahl"

        switch ($recoveryChoice) {

            "1" { New-SystemRestorePoint }
            "2" { Restore-BalancedPowerPlan }
            "3" { Enable-GameDVR }
            "4" { Disable-StorageOptimization }
            "0" { }
            default {
                Write-Host "Ungültige Auswahl." -ForegroundColor Red
                Start-Sleep -Seconds 1
            }
        }
    } while ($recoveryChoice -ne "0")
}
function Show-DriveHealth {

    Clear-Host

    Write-Host `
        "========================================" `
        -ForegroundColor Cyan

    Write-Host `
        " SMART-/Laufwerksgesundheit" `
        -ForegroundColor Cyan

    Write-Host `
        "========================================" `
        -ForegroundColor Cyan

    Write-Host ""
    Write-ToolkitLog "Laufwerksgesundheit wird abgefragt."

    try {

        $physicalDisks = Get-PhysicalDisk -ErrorAction Stop

        foreach ($disk in $physicalDisks) {

            Write-Host "Laufwerk: $($disk.FriendlyName)" -ForegroundColor Yellow
            Write-Host "  Gesundheit: $($disk.HealthStatus)"
            Write-Host "  Betriebsstatus: $($disk.OperationalStatus -join ', ')"
            Write-Host "  Medium: $($disk.MediaType)"
            Write-Host "  Größe: $(Format-DataSize ([double]$disk.Size))"
            Write-Host ""
        }
    }
    catch {

        Write-Host "Physische Laufwerke konnten nicht ermittelt werden." -ForegroundColor DarkYellow
        Write-ToolkitLog "Laufwerksgesundheit nicht verfügbar: $($_.Exception.Message)" "WARNING"
    }

    try {

        $smartStates = Get-CimInstance `
            -Namespace "root\wmi" `
            -ClassName "MSStorageDriver_FailurePredictStatus" `
            -ErrorAction Stop

        if ($smartStates) {

            Write-Host "SMART-Status" -ForegroundColor Cyan

            foreach ($smartState in $smartStates) {

                $status = if ($smartState.PredictFailure) { "Warnung" } else { "OK" }
                $color = if ($smartState.PredictFailure) { "Red" } else { "Green" }

                Write-Host `
                    "  $($smartState.InstanceName): $status" `
                    -ForegroundColor $color
            }
        }
        else {

            Write-Host "Keine SMART-Daten verfügbar." -ForegroundColor DarkYellow
        }
    }
    catch {

        Write-Host "SMART-Daten werden von diesem System oder Laufwerk nicht bereitgestellt." -ForegroundColor DarkYellow
        Write-ToolkitLog "SMART-Daten nicht verfügbar: $($_.Exception.Message)" "WARNING"
    }

    Write-ToolkitLog "Laufwerksgesundheit abgefragt." "SUCCESS"
    Write-Host ""
    Read-Host "Enter drücken"
}
function Write-GuiStatus {

    param(
        [Parameter(Mandatory = $true)]
        [System.Windows.Forms.TextBox]$StatusBox,

        [Parameter(Mandatory = $true)]
        [string]$Message
    )

    $timestamp = Get-Date -Format "HH:mm:ss"
    $StatusBox.AppendText("[$timestamp] $Message`r`n")
    $StatusBox.SelectionStart = $StatusBox.TextLength
    $StatusBox.ScrollToCaret()
}

function Invoke-GuiCleanup {
    param(
        [Parameter(Mandatory = $true)][System.Windows.Forms.TextBox]$StatusBox,
        [Parameter(Mandatory = $true)][System.Windows.Forms.Form]$Form
    )

    $targets = @(Get-CleanupTargets | Where-Object { Test-Path -LiteralPath $_.Path })
    if ($targets.Count -eq 0) {
        Write-GuiStatus $StatusBox 'Keine bekannten Cleanup-Ziele vorhanden.'
        return
    }

    [int64]$totalBytes = 0
    $preview = New-Object System.Collections.Generic.List[string]
    foreach ($target in $targets) {
        $bytes = Get-TargetSize -Path $target.Path
        $totalBytes += $bytes
        $preview.Add(('{0}: {1}' -f $target.Name,(Format-Bytes $bytes)))
    }
    $modeText = if ($script:DryRun) { 'TROCKENLAUF – es werden keine Dateien gelöscht.' } else { 'Ausgewählte Cache- und Dump-Dateien werden gelöscht.' }
    $message = "Vorschau:`r`n$($preview -join "`r`n")`r`n`r`nGeschätzte Gesamtmenge: $(Format-Bytes $totalBytes)`r`n$modeText`r`n`r`nFortfahren?"
    $answer = [System.Windows.Forms.MessageBox]::Show(
        $Form,$message,'Clean Up – Vorschau',
        [System.Windows.Forms.MessageBoxButtons]::YesNo,
        [System.Windows.Forms.MessageBoxIcon]::Question
    )
    if ($answer -ne [System.Windows.Forms.DialogResult]::Yes) {
        Write-GuiStatus $StatusBox 'Bereinigung abgebrochen; keine Änderungen vorgenommen.'
        Write-ToolkitLog 'GUI-Cleanup nach Vorschau abgebrochen.' 'WARNING'
        return
    }

    $before = Get-FreeSpaceSnapshot
    foreach ($drive in ($before.Keys | Sort-Object)) {
        Write-GuiStatus $StatusBox ('Vorher {0} frei: {1}' -f $drive,(Format-Bytes $before[$drive]))
    }
    foreach ($target in $targets) {
        $result = Invoke-PathCleanup -Target $target -DryRun:$script:DryRun
        Write-GuiStatus $StatusBox ('{0}: {1} ({2})' -f $result.Name,$result.Status,(Format-Bytes $result.Bytes))
    }

    if (-not $script:DryRun) {
        $recycleAnswer = [System.Windows.Forms.MessageBox]::Show(
            $Form,'Soll der Papierkorb endgültig geleert werden? Diese Aktion kann nicht rückgängig gemacht werden.',
            'Papierkorb leeren?',
            [System.Windows.Forms.MessageBoxButtons]::YesNo,
            [System.Windows.Forms.MessageBoxIcon]::Warning
        )
        if ($recycleAnswer -eq [System.Windows.Forms.DialogResult]::Yes) {
            $result = Invoke-RecycleBinCleanup
            Write-GuiStatus $StatusBox ('Papierkorb: {0}' -f $result.Status)
        } else { Write-GuiStatus $StatusBox 'Papierkorb unverändert gelassen.' }

        $after = Get-FreeSpaceSnapshot
        foreach ($drive in ($after.Keys | Sort-Object)) {
            $delta = [int64]0
            if ($before.ContainsKey($drive)) { $delta = $after[$drive] - $before[$drive] }
            Write-GuiStatus $StatusBox ('{0} frei: {1} (Änderung {2})' -f $drive,(Format-Bytes $after[$drive]),(Format-Bytes $delta))
        }
    } else { Write-GuiStatus $StatusBox 'Trockenlauf beendet: Es wurden keine Dateien gelöscht.' }

    Write-GuiStatus $StatusBox 'Cleanup abgeschlossen. DNS-Cache wurde nicht verändert.'
    Write-ToolkitLog 'GUI-Cleanup abgeschlossen.' 'SUCCESS'
}
function Show-MaintenanceGui {

    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
    [System.Windows.Forms.Application]::EnableVisualStyles()

    $form = New-Object System.Windows.Forms.Form
    $form.Text = "Windows Maintenance Toolkit"
    $form.Size = New-Object System.Drawing.Size(760, 620)
    $form.MinimumSize = New-Object System.Drawing.Size(760, 620)
    $form.StartPosition = "CenterScreen"
    $form.BackColor = [System.Drawing.Color]::FromArgb(30, 34, 43)
    $form.ForeColor = [System.Drawing.Color]::White

    $title = New-Object System.Windows.Forms.Label
    $title.Text = "Windows Maintenance Toolkit"
    $title.Font = New-Object System.Drawing.Font("Segoe UI", 18, [System.Drawing.FontStyle]::Bold)
    $title.ForeColor = [System.Drawing.Color]::FromArgb(92, 200, 255)
    $title.AutoSize = $true
    $title.Location = New-Object System.Drawing.Point(24, 18)
    $form.Controls.Add($title)

    $subtitle = New-Object System.Windows.Forms.Label
    $subtitle.Text = "Wartung, Bereinigung und Wiederherstellung"
    $subtitle.Font = New-Object System.Drawing.Font("Segoe UI", 10)
    $subtitle.ForeColor = [System.Drawing.Color]::LightGray
    $subtitle.AutoSize = $true
    $subtitle.Location = New-Object System.Drawing.Point(27, 55)
    $form.Controls.Add($subtitle)

    $statusBox = New-Object System.Windows.Forms.TextBox
    $statusBox.Multiline = $true
    $statusBox.ReadOnly = $true
    $statusBox.ScrollBars = "Vertical"
    $statusBox.BackColor = [System.Drawing.Color]::FromArgb(20, 23, 30)
    $statusBox.ForeColor = [System.Drawing.Color]::Gainsboro
    $statusBox.BorderStyle = "FixedSingle"
    $statusBox.Font = New-Object System.Drawing.Font("Consolas", 9)
    $statusBox.Location = New-Object System.Drawing.Point(24, 405)
    $statusBox.Size = New-Object System.Drawing.Size(695, 135)
    $form.Controls.Add($statusBox)

    function Add-MaintenanceButton {

        param(
            [string]$Text,
            [int]$X,
            [int]$Y,
            [scriptblock]$Action
        )

        $button = New-Object System.Windows.Forms.Button
        $button.Text = $Text
        $button.Size = New-Object System.Drawing.Size(330, 48)
        $button.Location = New-Object System.Drawing.Point($X, $Y)
        $button.BackColor = [System.Drawing.Color]::FromArgb(48, 58, 76)
        $button.ForeColor = [System.Drawing.Color]::White
        $button.FlatStyle = "Flat"
        $button.Font = New-Object System.Drawing.Font("Segoe UI", 10)
        $button.Add_Click($Action)
        $form.Controls.Add($button)
    }

    Add-MaintenanceButton "Systeminformationen" 24 100 {
        try {
            $os = Get-CimInstance Win32_OperatingSystem -ErrorAction Stop
            $disk = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='C:'" -ErrorAction Stop
            Write-GuiStatus $statusBox "Windows: $($os.Caption)"
            Write-GuiStatus $statusBox "C: $(Format-DataSize ([double]$disk.FreeSpace)) frei von $(Format-DataSize ([double]$disk.Size))"
        }
        catch {
            Write-GuiStatus $statusBox "Systeminformationen konnten nicht ermittelt werden."
        }
    }

    Add-MaintenanceButton "Clean Up" 365 100 {
        Invoke-GuiCleanup $statusBox $form
    }

    Add-MaintenanceButton "DNS-Cache leeren" 24 160 {
        try {
            Clear-DnsClientCache -ErrorAction Stop
            Write-GuiStatus $statusBox "DNS-Cache geleert."
        }
        catch {
            Write-GuiStatus $statusBox "DNS-Cache konnte nicht geleert werden."
        }
    }

    Add-MaintenanceButton "SMART-/Laufwerksgesundheit" 365 160 {
        try {
            Get-PhysicalDisk -ErrorAction Stop | ForEach-Object {
                Write-GuiStatus $statusBox "$($_.FriendlyName): Gesundheit $($_.HealthStatus), Status $($_.OperationalStatus -join ', ')"
            }
        }
        catch {
            Write-GuiStatus $statusBox "Laufwerksgesundheit konnte nicht ermittelt werden."
        }
    }

    Add-MaintenanceButton "Wiederherstellungspunkt erstellen" 24 220 {
        try {
            Checkpoint-Computer -Description "Windows Maintenance Toolkit" -RestorePointType "MODIFY_SETTINGS" -ErrorAction Stop
            Write-GuiStatus $statusBox "Wiederherstellungspunkt erstellt."
        }
        catch {
            Write-GuiStatus $statusBox "Wiederherstellungspunkt konnte nicht erstellt werden."
        }
    }

    Add-MaintenanceButton "Ausgewogenes Energieprofil" 365 220 {
        powercfg /setactive SCHEME_BALANCED
        if ($LASTEXITCODE -eq 0) {
            Write-GuiStatus $statusBox "Ausgewogenes Energieprofil aktiviert."
        }
        else {
            Write-GuiStatus $statusBox "Energieprofil konnte nicht geändert werden."
        }
    }

    Add-MaintenanceButton "Game DVR deaktivieren" 24 280 {
        try {
            Set-ItemProperty -Path "HKCU:\System\GameConfigStore" -Name "GameDVR_Enabled" -Type DWord -Value 0 -ErrorAction Stop
            Set-ItemProperty -Path "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\GameDVR" -Name "AppCaptureEnabled" -Type DWord -Value 0 -ErrorAction Stop
            Write-GuiStatus $statusBox "Game DVR deaktiviert."
        }
        catch {
            Write-GuiStatus $statusBox "Game DVR konnte nicht deaktiviert werden."
        }
    }

    Add-MaintenanceButton "Game DVR aktivieren" 365 280 {
        try {
            $gameConfig = "HKCU:\System\GameConfigStore"
            $gameDvr = "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\GameDVR"

            if (-not (Test-Path $gameConfig)) {
                New-Item -Path $gameConfig -Force -ErrorAction Stop | Out-Null
            }

            if (-not (Test-Path $gameDvr)) {
                New-Item -Path $gameDvr -Force -ErrorAction Stop | Out-Null
            }

            Set-ItemProperty -Path $gameConfig -Name "GameDVR_Enabled" -Type DWord -Value 1 -ErrorAction Stop
            Set-ItemProperty -Path $gameDvr -Name "AppCaptureEnabled" -Type DWord -Value 1 -ErrorAction Stop
            Write-GuiStatus $statusBox "Game DVR aktiviert."
        }
        catch {
            Write-GuiStatus $statusBox "Game DVR konnte nicht aktiviert werden."
        }
    }

    Add-MaintenanceButton "Speicheroptimierung aktivieren" 24 340 {
        try {
            Enable-StorageSense -ErrorAction Stop
            Write-GuiStatus $statusBox "Speicheroptimierung aktiviert."
        }
        catch {
            Write-GuiStatus $statusBox "Speicheroptimierung konnte nicht aktiviert werden."
        }
    }

    Add-MaintenanceButton "Fenster schließen" 365 340 {
        $form.Close()
    }

    Write-GuiStatus $statusBox "GUI bereit. Wähle eine Aktion aus."
    [void]$form.ShowDialog()
}

# ============================================================
# Hauptmenü
# ============================================================

do {

    Clear-Host

    Write-Host `
        "========================================" `
        -ForegroundColor Cyan

    Write-Host `
        " Windows Maintenance Toolkit v1.1" `
        -ForegroundColor Cyan

    Write-Host `
        "========================================" `
        -ForegroundColor Cyan

    Write-Host ""

    Write-Host "[1] Systeminformationen"
    Write-Host "[2] Clean Up"
    Write-Host "[3] DNS Cache"
    Write-Host "[4] Component Store"
    Write-Host "[5] Systemdateien prüfen"
    Write-Host "[6] Energieprofil"
    Write-Host "[7] Game DVR deaktivieren"
    Write-Host "[8] Speicheroptimierung"
    Write-Host "[9] SMART-/Laufwerksgesundheit"
    Write-Host "[10] Wiederherstellung"
    Write-Host "[11] Grafische Oberfläche"
    Write-Host ("[D] Trockenlauf umschalten (aktuell: {0})" -f $(if ($script:DryRun) { 'AN' } else { 'AUS' }))
    Write-Host "[0] Beenden"

    Write-Host ""

    $choice = (Read-Host "Auswahl").Trim().ToUpperInvariant()

    Write-ToolkitLog `
        "Menüauswahl: $choice"

    switch ($choice) {

        "1" {
            Show-SystemInfo
        }

        "2" {
            Invoke-Cleanup
        }

        "3" {
            Clear-DNSCache
        }

        "4" {
            Invoke-ComponentCleanup
        }

        "5" {
            Invoke-SystemRepair
        }

        "6" {
            Set-HighPerformance
        }

        "7" {
            Disable-GameDVR
        }

        "8" {
            Enable-StorageOptimization
        }

        "9" {
            Show-DriveHealth
        }

        "10" {
            Show-RecoveryMenu
        }

        "11" {
            Show-MaintenanceGui
        }

        "D" {
            $script:DryRun = -not $script:DryRun
            Write-ToolkitLog "Trockenlauf umgeschaltet: $($script:DryRun)"
        }

        "0" {

            Write-ToolkitLog `
                "Windows Maintenance Toolkit beendet." `
                "SUCCESS"

            Clear-Host

            Write-Host ""

            Write-Host `
                "Windows Maintenance Toolkit beendet." `
                -ForegroundColor Cyan

            Write-Host ""
        }

        default {

            Write-Host ""

            Write-Host `
                "Ungültige Auswahl." `
                -ForegroundColor Red

            Write-ToolkitLog `
                "Ungültige Menüauswahl: $choice" `
                "WARNING"

            Start-Sleep -Seconds 1
        }
    }

} while ($choice -ne "0")
# Ende des Hauptmenüs
