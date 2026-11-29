# Disk inventory and bounded-result analysis helpers.
function Get-AvailableVolumes {
    try {
        return @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=2 OR DriveType=3 OR DriveType=4' -ErrorAction Stop | Where-Object { $_.Size -gt 0 } | ForEach-Object {
            [pscustomobject]@{Drive=$_.DeviceID;Label=$_.VolumeName;Size=[int64]$_.Size;Free=[int64]$_.FreeSpace}
        })
    } catch { Write-ToolkitLog "Laufwerke konnten nicht ermittelt werden: $($_.Exception.Message)" 'ERROR'; return @() }
}

function Invoke-DriveAnalysis {
    param([int]$TopFolderCount=20,[int64]$LargeFileThreshold=1GB)
    $volumes = Get-AvailableVolumes
    $folderSizes = @{}
    $largeFiles = New-Object System.Collections.Generic.List[object]
    foreach ($volume in $volumes) {
        Write-Status ("Analysiere {0} ({1}) …" -f $volume.Drive,(Format-Bytes $volume.Size)) 'Info'
        Write-ToolkitLog "Laufwerksanalyse gestartet: $($volume.Drive)"
        $stack = New-Object System.Collections.Stack
        $stack.Push($volume.Drive + '\')
        while ($stack.Count -gt 0) {
            $dir = [string]$stack.Pop()
            try {
                $files = Get-ChildItem -LiteralPath $dir -File -Force -ErrorAction SilentlyContinue
                [int64]$localBytes = 0
                foreach ($file in $files) {
                    $localBytes += $file.Length
                    if ($file.Length -ge $LargeFileThreshold) {
                        $largeFiles.Add([pscustomobject]@{Drive=$volume.Drive;Size=[int64]$file.Length;Path=$file.FullName})
                    }
                }
                $folderSizes[$dir] = [int64]$localBytes
                $children = Get-ChildItem -LiteralPath $dir -Directory -Force -ErrorAction SilentlyContinue
                foreach ($child in $children) {
                    # Do not follow junctions/symlinks or volume mount points.
                    if (($child.Attributes -band [IO.FileAttributes]::ReparsePoint) -eq 0) {
                        $stack.Push($child.FullName)
                    }
                }
            } catch { Write-ToolkitLog "Analyse übersprungen: $dir – $($_.Exception.Message)" 'WARNING' }
        }
    }
    # Accumulate each directory's own files into its ancestors, so the ranking represents total subtree size.
    foreach ($path in @($folderSizes.Keys | Sort-Object Length -Descending)) {
        $parent = Split-Path -Parent $path
        while ($parent -and $folderSizes.ContainsKey($parent)) {
            $folderSizes[$parent] = [int64]$folderSizes[$parent] + [int64]$folderSizes[$path]
            $next = Split-Path -Parent $parent
            if ($next -eq $parent) { break }
            $parent = $next
        }
    }
    $topFolders = @($folderSizes.GetEnumerator() | Where-Object { $_.Key -notmatch '^[A-Za-z]:\\$' } | Sort-Object Value -Descending | Select-Object -First $TopFolderCount | ForEach-Object {
        [pscustomobject]@{Path=$_.Key;Size=[int64]$_.Value}
    })
    $big = @($largeFiles | Sort-Object Size -Descending)
    Write-Host ''
    Write-Status 'Laufwerksübersicht' 'Info'
    foreach ($v in $volumes) {
        Write-Host ('  {0} {1,-20} Gesamt {2,10} | Frei {3,10} ({4:N1}%)' -f $v.Drive,$v.Label,(Format-Bytes $v.Size),(Format-Bytes $v.Free),(100*$v.Free/$v.Size))
    }
    Write-Host ''
    Write-Status ("Dateien ab {0} GB: {1}" -f ([math]::Round($LargeFileThreshold/1GB,1)),$big.Count) 'Info'
    foreach ($f in $big) { Write-Host ('  {0,10}  {1}' -f (Format-Bytes $f.Size),$f.Path) }
    foreach ($f in $big) { Write-ToolkitLog ("Große Datei: {0} – {1}" -f $f.Path,(Format-Bytes $f.Size)) }
    Write-Host ''
    Write-Status ("{0} größte Ordner (Unterordnergrößen eingerechnet)" -f $TopFolderCount) 'Info'
    foreach ($f in $topFolders) { Write-Host ('  {0,10}  {1}' -f (Format-Bytes $f.Size),$f.Path) }
    Write-ToolkitLog "Laufwerksanalyse abgeschlossen: $($volumes.Count) Laufwerke; $($big.Count) Dateien über Schwelle."
    return [pscustomobject]@{Volumes=$volumes;LargeFiles=$big;TopFolders=$topFolders}
}

Export-ModuleMember -Function Get-AvailableVolumes,Invoke-DriveAnalysis

