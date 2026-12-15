# Voxelverse

<!-- PROJECT-DASHBOARD:START -->
### Projekt-Dashboard

**[Dashboard öffnen](docs/PROJECT_DASHBOARD.md)** · [Aufgaben & Zuständigkeiten](https://github.com/MajorDragonfly/voxelverse/issues/137) · [Offene Änderungen](https://github.com/MajorDragonfly/voxelverse/pulls)

[![Geschätzter Entwicklungsumfang](docs/dashboard/progress.svg)](docs/PROJECT_DASHBOARD.md)

**Rund 35 % entwickelt** · Schätzkorridor 30–39,5 % · Bewertet am 2026-12-15 · Zielumfang v1.

Datierter Planungsstand, keine Live-Fertigquote. Integration und Spieltest-Abnahme werden separat geführt. Aktuelle Arbeit steht in der zentralen Aufgabenliste.
<!-- PROJECT-DASHBOARD:END -->

In Voxelverse gestaltest du eine eigene Kreatur und begleitest ihre Spezies über mehrere Epochen. Die Kampagne beginnt auf einem begehbaren Voxelplaneten.

## Was du spielen kannst

- **Kreatur** – Scanne Tiere und Nester, schalte Körperteile frei, entwickle Talente und geh mit befreundeten Tieren auf Streifzug.
- **Stamm** – Weise Bewohnern Aufgaben zu, versorge dein Dorf und halte Tiere. Für Gebäude kannst du eine der 16 Vorlagen anpassen oder selbst bauen.
- **Antike und Neuzeit** – Entwickle Siedlungen und Warenketten. Du bestätigst beide Epochenwechsel selbst. Der Langzeittest über beide Wechsel und der Ausbau zur Weltmacht stehen noch aus.

Die Weltraumexpeditionen sind geplant. Im separaten Planetenlabor kannst du bereits Himmelskörper erkunden und den [Galaxiekatalog](docs/GALAXY_CATALOG_AND_DISTANCE.md) ausprobieren.

## Projekt starten

`project.godot` mit Godot 4.6.3 öffnen und **F5 / Projekt ausführen** wählen. Das konfigurierte Startmenü `ui/frontend/main_menu.tscn` führt in die Kampagne. Die einzige reguläre Spielwelt ist `main/spherical_campaign.tscn`. Die alte Ebene liegt ausschließlich als historische Prüfszene unter `core/diagnostics/legacy_world.tscn`. Windows-/Linux-Exporte und ihre Prüfung sind in [DESKTOP_EXPORT.md](docs/DESKTOP_EXPORT.md) beschrieben.

**Kugelkampagne spielen:** „Neues Spiel“ startet direkt auf dem Kugelplaneten. Der frühere Auswahlhaken entfällt. Beim Fortsetzen unterstützter Flachweltstände entsteht eine geprüfte Kugelkopie; das Original bleibt erhalten. [Umstellung und offene Abnahmen](docs/WORK_SPHERE_ONLY_ENTRY.md). **Pause → „Reiseziel wählen“** öffnet die Planeten desselben Systems. Für den Skalierungstest ein Dorf aufbauen, einen Gefährten arbeiten lassen, den Planeten wechseln und zurückkehren; Aufträge, Fracht und Bedürfnisse bleiben erhalten. Im Pausenmenü und bei geschlossener Anwendung läuft keine Fernproduktion.

**Einstellungen und Pause:** **Esc** oder **F8** öffnet das mit Maus bedienbare Menü. Bildschirmmodus, Fensterauflösung, Oberflächengröße und VSync lassen sich übernehmen und speichern. „Zurück zum Spiel“ stellt den vorherigen Mausmodus wieder her; „Speichern & beenden“ beendet erst nach erfolgreicher Sicherung.

**M1 ausprobieren:** Im Spiel **F4** drücken oder im Esc-Menü **„Planetenlabor öffnen“** wählen. WASD/Maus bewegen die Kreatur; Tab wechselt zwischen Oberfläche und Orbit, M zum nächsten Körper, B zwischen einer und zwei Sonnen und T durch die Zeitstufen. **„Terra · 12.742 km“** öffnet den erdgroßen Referenzkörper; M wechselt dort zu Neris (100 km) und Orin (1.000 km). **„Aster · 8 km“** führt zum kleinen Testsystem zurück. F5/F9 sichern/laden Ort und Systemzeit. Das Labor benutzt eine eigene Sicherung; der vorhandene Kampagnenstand bleibt auf seiner bisherigen Landschaft. [M1-Grundlagen](docs/PLANET_M1.md) · [Ausbau, Bedienung und Grenzen](docs/PLANET_LOD_AND_MENU.md) · [Unterwasseransicht und Voxelplaneten](docs/UNDERWATER_VOXEL_PLANETS.md) · [Reale Größen: Testbuild, Messungen und Ladegrenzen](docs/REAL_SCALE_PLANETS.md).

**Grafik-Spieltest:** Unter Wasser begrenzt eine eigene Kameraatmosphäre die Sicht; die Wasserunterseite verdeckt Himmel und Wolken. Im Labor besitzen die vier kleinen Testkörper und die drei realgroßen Referenzen adaptive Voxelstufen. Die Durchmesser der kleinen Testkörper sind Lune 1,024 km, Ember 3,072 km, Haven 4,096 km und Aster 8,192 km; alte Labor-Orte werden an die neue Geländeoberfläche angepasst.

**M1c ausprobieren:** Im Planetenlabor **„Galaxiekatalog“** anklicken. Zentrum, Innenarm und Außenrand zeigen verschiedene Sektoren; eigene Sektorkoordinaten sind ebenfalls möglich. Ein System auswählen, Name/Notiz bearbeiten und speichern. Esc führt zum Planeten zurück. Die Einträge bleiben nach Neustart erhalten. Die Referenzgalaxie hat 100.000 Lichtjahre Durchmesser; die Ansicht zeigt ihren Datenkatalog. Galaxiekarte, Systemreisen und Kampagnenintegration folgen in späteren Arbeitspaketen. [Zielmaßstab und offene Nachweise](docs/PLANET_SCALE_AND_GALAXY.md).

## Entwicklung und Prüfnachweise

[Projektstand](docs/PROJECT_STATUS.md) · [Roadmap](ROADMAP.md) · [Zusammenarbeit](AGENTS.md) · [Prüfarchiv](docs/evidence/README.md)

Neue Aufgaben und Zuständigkeiten stehen in [Issue #137](https://github.com/MajorDragonfly/voxelverse/issues/137). Der Befehl `python3 tools/work_packet.py list` zeigt vorbereitete Arbeitspakete.

- [Kreatureneditor](creatures/editor/README.md)
- [Kreatur im Spiel](creatures/runtime/README.md)
- [Gemeinsames Bauplansystem und Gebäudeeditor](assembly/README.md)
- [Grafik und Gewässertiefe](art/VOXEL_STYLE_DEPTH_REPORT.md)
- [Umgebungs- und Assetplanung](art/FINAL_PRODUCTION_ROADMAP.md)
- [Projektpflege vom 9. September 2026](docs/WORK_PROJECT_MAINTENANCE.md)

Entwicklung der Kreatur erfolgt über Entdecken und bewusstes Gestalten. Ein Genom-/Mutationsspielsystem ist nicht Teil des aktuellen Projekts. Ältere versionierte Dateien und Berichte können historische Ansätze enthalten; für den aktiven Stand gelten die Szenenreferenzen und die zentrale Roadmap.
