# Conservative cleanup actions. Each target is a known cache/temp location.
function Get-CleanupTargets {
    $windir = $env:WINDIR
    $targets = @(
        [pscustomobject]@{Id='1'; Name='Windows-Temp'; Path=(Join-Path $windir 'Temp'); Type='Files'; Critical=$false},
        [pscustomobject]@{Id='2'; Name='Benutzer-Temp'; Path=$env:TEMP; Type='Files'; Critical=$false},
        [pscustomobject]@{Id='3'; Name='Windows Update Download-Cache'; Path=(Join-Path $windir 'SoftwareDistribution\Download'); Type='Update'; Critical=$true},
        [pscustomobject]@{Id='4'; Name='DirectX Shader Cache'; Path=(Join-Path $env:LOCALAPPDATA 'D3DSCache'); Type='Files'; Critical=$false},
        [pscustomobject]@{Id='5'; Name='Windows Error Reports'; Path=(Join-Path $env:ProgramData 'Microsoft\Windows\WER'); Type='Files'; Critical=$false},
        [pscustomobject]@{Id='6'; Name='Crash-Dumps'; Path=(Join-Path $windir 'Minidump'); Type='Files'; Critical=$false},
        [pscustomobject]@{Id='7'; Name='Crash-Dumps (LiveKernelReports)'; Path=(Join-Path $windir 'LiveKernelReports'); Type='Files'; Critical=$false},
        [pscustomobject]@{Id='8'; Name='Vollständiger Speicherabbild-Dump'; Path=(Join-Path $windir 'MEMORY.DMP'); Type='File'; Critical=$false}
    )
    return $targets
}

function Get-TargetSize {
    param([string]$Path)
    [int64]$total = 0
    if (-not (Test-Path -LiteralPath $Path)) { return $total }
    try {
        if ((Get-Item -LiteralPath $Path -Force -ErrorAction Stop).PSIsContainer) {
            Get-ChildItem -LiteralPath $Path -Force -File -Recurse -ErrorAction SilentlyContinue | ForEach-Object { $total += $_.Length }
        } else { $total = (Get-Item -LiteralPath $Path -Force -ErrorAction Stop).Length }
    } catch { }
    return $total
}

function Invoke-PathCleanup {
    param([Parameter(Mandatory=$true)]$Target,[switch]$DryRun)
    if (-not (Test-Path -LiteralPath $Target.Path)) {
        Write-ToolkitLog "Nicht vorhanden, übersprungen: $($Target.Path)" 'WARNING'
        return [pscustomobject]@{Name=$Target.Name;Status='Nicht vorhanden';Bytes=0}
    }
    $bytes = Get-TargetSize -Path $Target.Path
    if ($DryRun) {
        Write-Status ("Trockenlauf: {0} – {1} potenziell entfernbar" -f $Target.Name,(Format-Bytes $bytes)) 'Warning'
        Write-ToolkitLog "Trockenlauf: $($Target.Name), $bytes Bytes würden geprüft/entfernt."
        return [pscustomobject]@{Name=$Target.Name;Status='Trockenlauf';Bytes=$bytes}
    }
    $stopped = $false
    try {
        if ($Target.Type -eq 'Update') {
            $service = Get-Service -Name wuauserv -ErrorAction Stop
            if ($service.Status -eq 'Running') { Stop-Service -Name wuauserv -Force -ErrorAction Stop; $stopped = $true }
        }
        # Delete children only; preserve the well-known root directory itself.
        if ($Target.Type -eq 'File') {
            Remove-Item -LiteralPath $Target.Path -Force -ErrorAction Stop
            Write-ToolkitLog "Entfernt: $($Target.Path)"
        } else { Get-ChildItem -LiteralPath $Target.Path -Force -ErrorAction SilentlyContinue | ForEach-Object {
            try {
                if (($_.Attributes -band [IO.FileAttributes]::ReparsePoint) -ne 0) {
                    Write-ToolkitLog "Reparse Point übersprungen: $($_.FullName)" 'WARNING'
                    return
                }
                Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction Stop
                Write-ToolkitLog "Entfernt: $($_.FullName)"
            } catch { Write-ToolkitLog "Übersprungen/gesperrt: $($_.FullName) – $($_.Exception.Message)" 'WARNING' }
        } }
        Write-Status ("Bereinigung abgeschlossen: {0} (vorher {1})" -f $Target.Name,(Format-Bytes $bytes)) 'Success'
        Write-ToolkitLog "Bereinigt: $($Target.Name), vorher $bytes Bytes." 'SUCCESS'
        return [pscustomobject]@{Name=$Target.Name;Status='Ausgeführt';Bytes=$bytes}
    } catch {
        Write-Status ("Fehler bei {0}: {1}" -f $Target.Name,$_.Exception.Message) 'Error'
        Write-ToolkitLog "Fehler bei $($Target.Name): $($_.Exception.Message)" 'ERROR'
        return [pscustomobject]@{Name=$Target.Name;Status='Fehler';Bytes=$bytes}
    } finally {
        if ($stopped) {
            try { Start-Service -Name wuauserv -ErrorAction Stop; Write-ToolkitLog 'Windows Update-Dienst wieder gestartet.' 'SUCCESS' }
            catch { Write-ToolkitLog "Windows Update-Dienst konnte nicht gestartet werden: $($_.Exception.Message)" 'ERROR' }
        }
    }
}

function Invoke-RecycleBinCleanup {
    param([switch]$DryRun)
    if ($DryRun) {
        Write-Status 'Trockenlauf: Der Papierkorb würde geleert (Größe nicht zuverlässig ermittelbar).' 'Warning'
        Write-ToolkitLog 'Trockenlauf: Papierkorb würde geleert.'
        return [pscustomobject]@{Name='Papierkorb';Status='Trockenlauf';Bytes=0}
    }
    if (-not (Confirm-ToolkitAction 'Papierkorb wirklich endgültig leeren?')) {
        Write-ToolkitLog 'Papierkorb-Aktion vom Benutzer abgebrochen.' 'WARNING'
        return [pscustomobject]@{Name='Papierkorb';Status='Abgebrochen';Bytes=0}
    }
    try {
        Clear-RecycleBin -Force -ErrorAction Stop
        Write-Status 'Papierkorb geleert.' 'Success'
        Write-ToolkitLog 'Papierkorb geleert.' 'SUCCESS'
        return [pscustomobject]@{Name='Papierkorb';Status='Ausgeführt';Bytes=0}
    } catch {
        Write-Status "Papierkorb konnte nicht geleert werden: $($_.Exception.Message)" 'Warning'
        Write-ToolkitLog "Papierkorbfehler: $($_.Exception.Message)" 'WARNING'
        return [pscustomobject]@{Name='Papierkorb';Status='Fehler';Bytes=0}
    }
}

function Invoke-DismComponentCleanup {
    param([switch]$DryRun)
    if ($DryRun) {
        Write-Status 'Trockenlauf: DISM /StartComponentCleanup würde ausgeführt.' 'Warning'
        Write-ToolkitLog 'Trockenlauf: DISM Component Cleanup übersprungen.'
        return [pscustomobject]@{Name='DISM Component Cleanup';Status='Trockenlauf';Bytes=0}
    }
    if (-not (Confirm-ToolkitAction 'DISM Component Cleanup jetzt ausführen? Dies kann einige Minuten dauern.')) {
        Write-ToolkitLog 'DISM-Aktion vom Benutzer abgebrochen.' 'WARNING'
        return [pscustomobject]@{Name='DISM Component Cleanup';Status='Abgebrochen';Bytes=0}
    }
    try {
        Write-Status 'DISM wird ausgeführt; bitte warten …' 'Warning'
        & dism.exe /Online /Cleanup-Image /StartComponentCleanup
        $code = $LASTEXITCODE
        if ($code -eq 0) { Write-Status 'DISM Component Cleanup abgeschlossen.' 'Success'; Write-ToolkitLog 'DISM erfolgreich.' 'SUCCESS'; $status='Ausgeführt' }
        else { Write-Status "DISM meldete Exitcode $code." 'Error'; Write-ToolkitLog "DISM Exitcode $code." 'ERROR'; $status='Fehler' }
        return [pscustomobject]@{Name='DISM Component Cleanup';Status=$status;Bytes=0}
    } catch {
        Write-Status "DISM-Fehler: $($_.Exception.Message)" 'Error'
        Write-ToolkitLog "DISM-Fehler: $($_.Exception.Message)" 'ERROR'
        return [pscustomobject]@{Name='DISM Component Cleanup';Status='Fehler';Bytes=0}
    }
}

Export-ModuleMember -Function Get-CleanupTargets,Get-TargetSize,Invoke-PathCleanup,Invoke-RecycleBinCleanup,Invoke-DismComponentCleanup
