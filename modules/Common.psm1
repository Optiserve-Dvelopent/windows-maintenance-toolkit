# Shared logging, console, and safety helpers for the cleanup toolkit.
$script:ToolkitRoot = Split-Path -Parent $PSScriptRoot
$script:LogDirectory = Join-Path $script:ToolkitRoot 'logs'
$script:LogFile = Join-Path $script:LogDirectory ('cleanup-{0}.log' -f (Get-Date -Format 'yyyyMMdd'))

function Write-ToolkitLog {
    param([Parameter(Mandatory=$true)][string]$Message,
          [ValidateSet('INFO','SUCCESS','WARNING','ERROR')][string]$Level='INFO')
    try {
        if (-not (Test-Path -LiteralPath $script:LogDirectory)) {
            New-Item -ItemType Directory -Path $script:LogDirectory -Force -ErrorAction Stop | Out-Null
        }
        Add-Content -LiteralPath $script:LogFile -Encoding UTF8 -Value ('[{0}] [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message) -ErrorAction Stop
    } catch { Write-Host ('Logfehler: {0}' -f $_.Exception.Message) -ForegroundColor DarkYellow }
}

function Write-Status {
    param([string]$Message,[ValidateSet('Info','Success','Warning','Error')][string]$Kind='Info')
    $colors = @{Info='Cyan';Success='Green';Warning='Yellow';Error='Red'}
    Write-Host $Message -ForegroundColor $colors[$Kind]
}

function Test-ToolkitAdministrator {
    try {
        $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
        return ([Security.Principal.WindowsPrincipal]$identity).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
    } catch { return $false }
}

function Get-FreeSpaceSnapshot {
    $snapshot = @{}
    try {
        Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=2 OR DriveType=3 OR DriveType=4' -ErrorAction Stop | ForEach-Object {
            $snapshot[$_.DeviceID] = [int64]$_.FreeSpace
        }
    } catch { Write-ToolkitLog "Laufwerksstatus konnte nicht gelesen werden: $($_.Exception.Message)" 'WARNING' }
    return $snapshot
}

function Format-Bytes {
    param([int64]$Bytes)
    if ($Bytes -ge 1TB) { return ('{0:N2} TB' -f ($Bytes / 1TB)) }
    if ($Bytes -ge 1GB) { return ('{0:N2} GB' -f ($Bytes / 1GB)) }
    if ($Bytes -ge 1MB) { return ('{0:N2} MB' -f ($Bytes / 1MB)) }
    return ('{0:N0} KB' -f ($Bytes / 1KB))
}

function Confirm-ToolkitAction {
    param([string]$Prompt)
    $answer = Read-Host "$Prompt (J/N)"
    return ($answer -match '^(j|ja|y|yes)$')
}

Export-ModuleMember -Function Write-ToolkitLog,Write-Status,Test-ToolkitAdministrator,Get-FreeSpaceSnapshot,Format-Bytes,Confirm-ToolkitAction

