# Windows Maintenance Toolkit

Interaktives PowerShell-Werkzeug für Windows 10 und 11. Das Cleanup zeigt vor dem Löschen die verfügbaren Cache- und Dump-Ziele mit geschätzter Größe. Ziele lassen sich einzeln oder gesammelt auswählen.

## Cleanup

Menüpunkt **2 – Clean Up** zeigt eine Vorschau für:

- Windows- und Benutzer-Temp
- Windows Update Download-Cache
- DirectX Shader Cache
- Windows Error Reports
- Minidumps, LiveKernelReports und `MEMORY.DMP`

Gib eine Zielnummer, eine kommaseparierte Auswahl oder **A** für alle vorhandenen Ziele ein. Für jedes Ziel fragt das Programm vor dem Löschen einzeln nach. Der Windows Update-Dienst wird nur bei Bedarf angehalten und anschließend wieder gestartet. Gesperrte Dateien und Reparse Points werden übersprungen und protokolliert.

Mit **D** wird der Trockenlauf ein- oder ausgeschaltet. Im Trockenlauf werden nur die geschätzten Größen angezeigt; es werden keine Dateien entfernt. **R** wählt den Papierkorb separat aus und fordert wegen der endgültigen Löschung noch einmal zur Bestätigung auf. Der DNS-Cache wird ausschließlich über seinen eigenen Menüpunkt geleert und nie automatisch mit Cleanup verändert.

Die grafische Oberfläche (**Menüpunkt 11**) zeigt ebenfalls eine Vorschau, verlangt eine Bestätigung und fragt den Papierkorb separat ab. Im Trockenlauf bleibt auch dort alles unverändert.

## Weitere Funktionen

Das Hauptmenü enthält Systeminformationen, DNS-Cache-Bereinigung, DISM Component Cleanup, SFC, Energieprofil, Game-DVR- und Speicheroptimierungsoptionen, Laufwerksgesundheit sowie Wiederherstellungsoptionen. Die Einzelaktionen außerhalb von Clean Up besitzen ihre jeweils eigenen Abläufe.

## Voraussetzungen und Start

- Windows 10 oder Windows 11
- Windows PowerShell 5.1 oder PowerShell 7
- Administratorrechte für Systemordner und Systemaktionen

Doppelklicke auf `Start-Cleanup.bat`, um die UAC-Abfrage bei Bedarf aufzurufen. Alternativ in PowerShell:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
.\Start-Cleanup.ps1
```

Aus einer bereits erhöhten PowerShell kann das Menü direkt gestartet werden:

```powershell
.\optimize.ps1
```

## Projektstruktur

```text
windows-maintenance-toolkit/
├── Start-Cleanup.bat
├── Start-Cleanup.ps1
├── optimize.ps1
├── modules/
│   ├── Common.psm1
│   ├── Cleanup.psm1
│   └── Analysis.psm1
├── docs/
│   └── index.md
└── logs/                   # Tageslogs werden zur Laufzeit angelegt
```

## Protokollierung

Tageslogs werden unter `logs/cleanup-YYYYMMDD.log` gespeichert. Sie enthalten Aktionspfade, Ergebnisse und übersprungene Dateien. Logs können Benutzernamen und private Pfadnamen enthalten; sie sind lokal und werden nicht versioniert.

## Sicherheit

Die Cleanup-Funktion löscht ausschließlich Inhalte der fest definierten temporären, Cache-, Fehlerbericht- und Dump-Pfade. Persönliche Dateien aus Dokumenten, Downloads oder Fotos werden nicht gesucht oder entfernt. Der Papierkorb wird nur auf ausdrückliche separate Bestätigung geleert.
