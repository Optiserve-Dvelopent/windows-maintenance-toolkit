# Windows Cleanup Toolkit

Ein konservatives, interaktives PowerShell-Wartungswerkzeug für Windows 10 und 11. Es analysiert Laufwerke und entfernt auf Wunsch Windows- und Anwendungscaches. Persönliche Dateien wie Dokumente, Downloads und Fotos werden nicht als Bereinigungsziele verwendet.

## Funktionen

- Windows-Temp und Benutzer-Temp gezielt bereinigen
- Windows Update Download-Cache bereinigen (Windows Update-Dienst wird bei Bedarf angehalten und anschließend wieder gestartet)
- DirectX Shader Cache bereinigen
- Windows Error Reports und bekannte Crash-Dump-Ordner bereinigen
- Papierkorb optional und nach expliziter Rückfrage leeren
- DISM Component Cleanup nach expliziter Rückfrage ausführen
- Trockenlauf für alle löschenden Aktionen
- Alle verfügbaren Fest-, Wechsel- und Netzlaufwerke anzeigen, große Dateien ab 1 GB finden und die 20 größten Ordner nach rekursiver Größe auflisten
- Freien Speicher vor und nach dem Sammellauf anzeigen
- Detailliertes Tages-Log und Sitzungszusammenfassung

Es gibt keine Registry-Cleaner, Leistungs-Tweaks oder automatischen Änderungen an Systemkonfigurationen.

## Voraussetzungen

- Windows 10 oder Windows 11
- Windows PowerShell 5.1 oder PowerShell 7
- Administratorrechte für Systemordner und DISM

## Start / Installation

Es ist keine Installation oder Drittsoftware erforderlich. Projektordner an einen gewünschten Ort kopieren und `Start-Cleanup.bat` doppelklicken. Windows zeigt die normale UAC-Abfrage, wenn noch keine Administratorrechte vorliegen.

Alternativ in PowerShell:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
.\Start-Cleanup.ps1
```

## Included maintenance tasks

### Temporary cleanup

Before removing files from common temp folders, shows the number of temporary
files found and the estimated space that will be recovered. Cleanup proceeds
only after confirmation; declining leaves the temp files, Recycle Bin, and DNS
cache unchanged.

### Graphical interface

Menu option 11 opens a native Windows interface for common maintenance,
cleanup, drive-health, and recovery actions. Clean Up keeps its preview and
explicit confirmation in the GUI.
### Recovery options

The recovery menu can create a Windows restore point, return to the Balanced
power plan, re-enable Game DVR, or disable Storage Sense.
### SMART drive health

Shows each detected physical drive's Windows health and operational status, plus
SMART failure-prediction state when the device and its driver make that data
available. This check is read-only.
### DNS cache reset

Uses:

```powershell
.\optimize.ps1
```

## Menü

- **1** scannt alle verfügbaren Fest-, Wechsel- und Netzlaufwerke. Alle gefundenen Dateien ab 1 GB werden aufgelistet; die 20 größten Verzeichnisse werden mit Unterordnergrößen berechnet. Der Scan kann je nach Laufwerksgröße und Berechtigungen längere Zeit dauern.
- **2–6** starten einzelne Bereinigungsgruppen.
- **7** leert den Papierkorb nach Bestätigung.
- **8** startet `DISM /Online /Cleanup-Image /StartComponentCleanup` nach Bestätigung. DISM kann einige Minuten laufen.
- **9** führt die Datei-Cache-Aktionen gesammelt mit Einzelbestätigung aus und zeigt freien Speicher davor und danach.
- **D** schaltet den Trockenlauf um. In diesem Modus werden Dateien nicht gelöscht; DISM und Papierkorb werden ebenfalls nicht ausgeführt.
- **S** zeigt die bisherige Sitzungszusammenfassung.

## Sicherheit und Grenzen

Die Bereinigung löscht nur Inhalte bekannter temporärer Cache-, Fehlerbericht- und Dump-Pfade. Verzeichnisse selbst bleiben erhalten. Gesperrte Dateien werden protokolliert und übersprungen. Bei der Update-Cache-Bereinigung wird `wuauserv` nur dann gestoppt, wenn er zuvor lief, und danach wieder gestartet. Der Papierkorb ist eine endgültige Löschung. DISM verändert den Windows-Komponentenspeicher; beide Aktionen benötigen eine ausdrückliche Rückfrage.

Die Ordneranalyse liest Verzeichnisinhalte rekursiv, folgt keinen absichtlichen Umwegen über Reparse Points, und zeigt wegen fehlender Leserechte eventuell unvollständige Werte. Die Analyse löscht nichts. Laufwerks- und Größenangaben sind Momentaufnahmen; während paralleler Systemaktivität können Werte abweichen.

## Projektstruktur

```text
windows-maintenance-toolkit/
├── Start-Cleanup.bat       # einfacher Start mit UAC-Elevation
├── Start-Cleanup.ps1       # Elevation und Start
├── optimize.ps1            # interaktives Menü
├── modules/
│   ├── Common.psm1         # Logging, Admin, Ausgabe, Speicherwerte
│   ├── Cleanup.psm1        # sichere Zielpfade und Bereinigungsaktionen
│   └── Analysis.psm1       # Laufwerks-, Datei- und Ordneranalyse
├── logs/                   # wird bei erster Protokollierung angelegt
└── README.md
```

## Protokoll

Pro Sitzung wird unter `logs/cleanup-YYYYMMDD.log` protokolliert. Das Log enthält Pfade, Ergebnisse, übersprungene/gesperrte Dateien und Fehler. Logs können Pfad- und Systeminformationen enthalten.
