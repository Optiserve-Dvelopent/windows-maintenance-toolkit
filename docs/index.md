---
layout: default
title: Windows Maintenance Toolkit
---

# Windows Maintenance Toolkit

Ein PowerShell-Werkzeug für vorsichtige Wartung und Bereinigung unter Windows 10 und Windows 11.

## Funktionen

- Temp-, Windows-Update-, Shader- und Fehlerbericht-Caches nach Vorschau bereinigen
- Laufwerke und große Dateien analysieren
- Speicherplatz und Ergebnisse protokollieren
- Papierkorb nur nach separater Bestätigung leeren
- Änderungen im Trockenlauf vorab prüfen

Persönliche Ordner wie Dokumente, Downloads und Fotos sind keine Bereinigungsziele. Es gibt keine Registry-Cleaner oder automatischen Leistungs-Tweaks.

## Start

Projekt herunterladen und `Start-Cleanup.bat` ausführen. Für Systemordner fragt Windows über UAC nach Administratorrechten. Alternativ in einer erhöhten PowerShell:

```powershell
.\optimize.ps1
```

Wähle im Konsolenmenü **D**, um den Trockenlauf ein- oder auszuschalten, und **2**, um eine Cleanup-Vorschau mit einzeln auswählbaren Zielen zu öffnen. Die grafische Oberfläche ist unter Menüpunkt **11** erreichbar.

## Dokumentation

Die vollständige Anleitung, Sicherheitshinweise und Projektstruktur stehen in der [README](https://github.com/Optiserve-Dvelopent/windows-maintenance-toolkit/blob/main/README.md). Der Quellcode liegt im [GitHub-Repository](https://github.com/Optiserve-Dvelopent/windows-maintenance-toolkit).
