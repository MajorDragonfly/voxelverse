<!-- issue-triage-20261001 -->
## Stand nach der Integration vom 01.10.2026
Der damalige Vorschau-Stand aus #199 sowie die Fachlieferungen #211–#218 sind über [#245](https://github.com/MajorDragonfly/voxelverse/pull/245) in `main` (`6696ebbece32a3b68fbaeb7eed3d7be8f27a11a3`). Das Schließen der alten Fach-PRs ist keine Spieltestabnahme. Die acht Punkte unten bleiben bis zum jeweiligen Nachweis offen; Einzelstatus in #167 und #204–#210. Besonders offen sind normale bevorstehende Extremstürme (#205), das persönliche Ausrüstungsmodell (#206), frei definierbare Sammelgebiete (#208) und die dokumentierte Ziel-PC-/Sichtabnahme. [Koordination #137](https://github.com/MajorDragonfly/voxelverse/issues/137).
<!-- /issue-triage-20261001 -->

## Spieltest vom 29.09.2026

Der Spieltest beruhte damals auf dem integrierten Vorschau-Branch von PR #199 (Head `52989bf`); seit #245 liegt dieser Stand in `main`. Die zehn im Chat bereitgestellten Bilder zeigen einen aktuellen dunklen Wald, einen Durchblick unter den Kugelwelt-Rand bei flacher Stammeskamera sowie UI-Referenzen für Bewohner, Vorräte, Sammelgebiet und Bauprojekt. Die Bilder liegen im Chat, nicht als GitHub-Anhang. Der lokal gestartete Build/Seed/Ort sind bislang nicht verifiziert.

### P1 – sichtbare Fehler und Laufzeit

- [ ] **PT18-01 / #210:** Wasser-Hinweis nur bei tatsächlich erreichbarem Süßwasser; Q/E für Kameradrehung einschließlich alter Belegungen; unteren Bildrand bei flachem Blick gegen Kugelgelände/Wasser prüfen. Code aus PR #211 liegt über #245 in `main`; Sicht-/Ziel-PC-Abnahme ausstehend.
- [ ] **PT18-02 / #167 fortsetzen:** Gehroute mit p95/p99/Spitzen und Spawn-/Streaming-Stufen messen; Gegner, Nester und Beeren erscheinen vor dem nahen Blickfeld, ohne neue Ruckler. Verdacht „Kreaturenladen“ ist keine bestätigte Ursache.
- [ ] **PT18-03 / #204:** Stamm, Blätter und Stein: erkennbare Materialstruktur und kontrollierte Eigen-/Schlagschatten im selben Licht, nah/mittel/fern; gleiche Seed-/Tageslicht-Screenshots und Framezeiten.

### P2 – Wetter und Stammesmodus

- [ ] **PT18-04 / #205:** Code aus PR #212 liegt über #245 in `main`; sichtbare Tageszeit und Wetterentwicklung aus dem bestehenden Kampagnenclock und den lokalen Vorhersagen; Warnung vor einem tatsächlich bevorstehenden Sturm. Diagnose-Sturmvorschau nicht als normalen aktiven Wetterfront ausgeben.
- [ ] **PT18-05 / #206:** Auswahl-/Statusblatt aus PR #213 liegt über #245 in `main`; persönliches Inventar offen. Bewohner in der Welt anklicken → Name, Zustand, Aufgabe, Werkzeuge/Kleidung, soweit im autoritativen Bestand vorhanden; keine erfundenen Ausrüstungswerte.
- [ ] **PT18-06 / #208:** Ressourcenstellen anklicken → Typ, vor Ort verbleibende Menge und Erreichbarkeit. Definierbare Sammelgebiete mit Anzahl zugewiesener Bewohner, echte Aufträge/Transport, Save/Load und Fernsimulation.
- [ ] **PT18-07 / #207:** Baustelle in der Welt anklicken → Fortschritt, benötigte/gelieferte/unterwegs befindliche Materialien; Trägerzuweisung über bestehende Bau-/Frachtbesitzer.
- [ ] **PT18-08 / #209:** Stammes-UI mit kompakter oberer Vorrats-/Zeit-/Geschwindigkeitsleiste und unterer kontextueller Leiste für Arbeitsgebiete, Pflanzen, Bauen und Neuerungen. Bestehende Stock-, Arbeitsplatz- und Baupanels in diese Struktur überführen. Simulationsgeschwindigkeit/Pause definieren, ohne Save- oder Fernsimulationsclock zu verdoppeln.

### Gemeinsam prüfen

Bestehende Systeme: `world/surface/campaign_population.gd` (max. ein erfolgreicher Spawn je 0,25-s-Tick), `world/weather/campaign_weather.gd`, `ui/tribe/tribe_panel.gd`, `ui/tribe/construction_panel.gd`, `ui/tribe/workplace_panel.gd`. #167, #170, #178 und #179 sind Vorarbeiten/überlappende Abnahmen. `#137` bleibt die einzige Zuständigkeitsliste; Teilpakete erhalten dort vor Codeänderung Basis, Branch und Schreibbereich. Keine Checkbox wird durch reine Planung oder Headless-Tests als visuell abgenommen markiert.

Für die Ziel-PC-Abnahme fehlen noch Build-Kennung, Seed/Ort/Route, Auflösung/Preset und Frametime-Aufzeichnung des Spieltests. Die Paketannahme ist vorläufig, bis diese Daten vorliegen.