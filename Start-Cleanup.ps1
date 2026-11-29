# Startet das Toolkit mit Administratorrechten, falls nötig.
$script = Join-Path $PSScriptRoot 'optimize.ps1'
$id = [Security.Principal.WindowsIdentity]::GetCurrent()
$isAdmin = ([Security.Principal.WindowsPrincipal]$id).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    $hostExe = Join-Path $PSHOME 'powershell.exe'
    if ($PSVersionTable.PSEdition -eq 'Core') { $hostExe = Join-Path $PSHOME 'pwsh.exe' }
    try { Start-Process -FilePath $hostExe -Verb RunAs -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-File',('"{0}"' -f $script)); exit 0 }
    catch { Write-Host "Administratorstart abgebrochen oder fehlgeschlagen: $($_.Exception.Message)" -ForegroundColor Red; exit 1 }
}
& $script
