<!-- issue-triage-20261001 -->
## Stand nach der Integration vom 01.10.2026
Der technische Stand aus #199 und die späteren Lieferungen aus [#245](https://github.com/MajorDragonfly/voxelverse/pull/245) sind in `main` (`6696ebbece32a3b68fbaeb7eed3d7be8f27a11a3`). Die unten genannte #165 war die Grundlage des Spieltests am 17.09., nicht der heutige Hauptbranch. Zu jedem der 16 Teilissues #167–#182 wird der gelieferte Code vom offenen Abnahmeumfang getrennt dokumentiert. Alle 16 bleiben bis zur jeweiligen vollständigen Abnahme offen; die Checkboxen zeigen diese Abnahme an, nicht allein einen Merge. Insbesondere fehlen eine reproduzierbare Ziel-PC-Laufroute (#167), Sicht-/Interaktionstests bei Kamera und Scanner (#171/#172/#179) sowie weitere Fach- und Sichtprüfungen. [Koordination #137](https://github.com/MajorDragonfly/voxelverse/issues/137).
<!-- /issue-triage-20261001 -->

## Auftrag und Ziel
Lars’ Spieltest vom **17.09.2026** als abarbeitbarer GitHub-Backlog: Rendering insgesamt verbessert, aber Darstellung, Bedienung, Bewegung und Lebendigkeit sind noch nicht ausreichend. **Dies ist eine Planung mit offenen Abnahmen; kein Punkt ist durch das Anlegen dieses Backlogs umgesetzt.**

Die 16 Teilaufträge unten enthalten konkrete Beobachtungen, Umsetzungsschritte, Einstiegspfade, Abhängigkeiten und Abnahmekriterien. Bestehende Systeme und integrierte Lieferungen weiterführen. Die **einzige Zuständigkeits-/Rundenliste bleibt #137**; dieses Ticket ist die fachliche Aufgabenliste.

## Spielstand und Belege
- Zugehörige letzte Integration: #165, main-Merge `0e0a1cda0d645f872cecd42881b3f6e53b3ba34e`, Windows-Artefakt auf geprüftem Head `7fdd58919272ad354d4348777105a88dbe1b5b45`. Der konkrete lokal gestartete Build wurde im neuen Bericht nicht ausgelesen: vor Reproduktion verifizieren.
- Referenz-PC aus Projektstatus: Ryzen 7 9800X3D, RTX 4070 Ti, 32 GB / 5200 MT/s. Vorläufiges Ziel 1920 × 1080 bei 60 FPS. Aktuelle Auflösung, Grafikpreset, Treiber und Messwerte sind noch zu erfassen.
- Screenshot A (`bebcd5b8-b3da-4285-9508-ece27778e147.png`): heller stufiger Hang, kräftige Vegetation, rasterartige helle Linien auf dem gegenüberliegenden dunklen Hang. **Die Ursache ist aus dem Bild nicht bewiesen.**
- Screenshot B (`6b1e1204-79ae-4ea7-ad43-a4449a3749e9.png`): detaillierter Nahwald geht in fast glatte grüne Fernflächen mit weichen Bergen über; räumliche und materielle Kontinuität fehlt.
- Screenshot C (`60c86223-4416-4380-a02d-911478aa7ec8.png`): Entwicklungsbuch nimmt fast den ganzen Bildschirm mit großen Karten/langer Beschreibung ein. Das bestehende kompakte Entdeckungsbuch ist die positive Gestaltungsreferenz.
- Bilder wurden im Nutzerchat bereitgestellt; die Dateinamen hier sind Quellenkennungen, keine bereits auf GitHub hochgeladenen Bildanhänge. Die relevanten Befunde sind deshalb oben beschrieben.
- No Man’s Sky ist eine Referenz für stimmige Tiefe, Atmosphäre und Erkundungsreiz vom Boden aus; den eigenständigen Voxelstil erhalten. Keine unbelegte Behauptung über dessen Renderingtechnik.

## Priorität und sinnvolle Reihenfolge
**P1 = hohe Priorität für den nächsten Test**, **P2 = anschließender Ausbau**. Es liegt aus diesem Bericht kein belegter P0-Blocker vor.

1. Bewegung messen (PT17-01), Stufenkamera (PT17-05), Licht (PT17-02), dann Fernlandschaft (PT17-03).
2. Scankreis (PT17-06), Esc-Menü (PT17-14) und Audio (PT17-15).
3. Entwicklungsbuch (PT17-11), HUD (PT17-12), Stammeskamera/Minimap (PT17-13).
4. Nestentdeckung (PT17-07), Emotionssymbole (PT17-08), Befreunden (PT17-09), Bodenmaterialien (PT17-04).
5. Kreaturenanimation (PT17-10), anschließend zusätzliche Welt-/Dorfbewegung (PT17-16).

Die Reihenfolge ist eine Prioritätshilfe, keine neue Reservierung. Unabhängige Pakete sind nach Prüfung von #137 möglich. Fehlender Zugriff auf Lars’ PC blockiert nicht alle übrigen Umsetzungen; Hardwareabnahme separat offen halten.

## Teilaufträge
- [ ] #167 — **PT17-01 · P1** — Bewegungsruckler messen und belegte Engpässe beheben
- [ ] #168 — **PT17-02 · P1** — Überbelichtung und unnatürliche Helligkeit reduzieren
- [ ] #169 — **PT17-03 · P1** — Glaubwürdige Fernlandschaft und saubere Gelände-/Waldübergänge
- [ ] #170 — **PT17-04 · P2** — Bodenmaterialien mit mehr Struktur und Biomeigenheit
- [ ] #171 — **PT17-05 · P1** — Kamerasprünge beim Übersteigen einer Voxelstufe beheben
- [ ] #172 — **PT17-06 · P1** — Scanner: gesamten Kreis als Erfassungsfläche nutzen
- [ ] #173 — **PT17-07 · P2** — Nester erst nach Scan identifizieren; Grazer-Alttext entfernen
- [ ] #174 — **PT17-08 · P2** — Tierzustände über Symbole und erkennbare Emotionen vermitteln
- [ ] #175 — **PT17-09 · P2** — Befreunden zu einer abwechslungsreichen Interaktion ausbauen
- [ ] #176 — **PT17-10 · P2** — Kreaturen durch Körperanimationen und Reaktionen beleben
- [ ] #177 — **PT17-11 · P1** — Entwicklungsbuch kompakt und über alle Zeitalter übersichtlich gestalten
- [ ] #178 — **PT17-12 · P1** — HUD in Kreaturen- und Stammesphase vereinfachen
- [ ] #179 — **PT17-13 · P1** — Stammeskamera beschleunigen und freie Augenhöhe samt Minimap-Steuerung ermöglichen
- [ ] #180 — **PT17-14 · P1** — Esc-Menü neu ordnen und Grafik-/Einstellungszugang im Spiel herstellen
- [ ] #181 — **PT17-15 · P1** — Vollständige Audioeinstellungen im Esc-Menü nutzbar machen
- [ ] #182 — **PT17-16 · P2** — Umgebung und Dorf mit begrenzten Animationen lebendiger machen

## Arbeitsanweisung für zukünftige Chats
1. `AGENTS.md`, #137 und das konkrete Teilissue lesen. Aktuelle gemeinsame Basis einmal ermitteln; datiertes Dashboard und bereits gelieferte Katalogvorschläge nicht als neue freie Aufträge missverstehen.
2. Einen offenen Auftrag nach Priorität/Abhängigkeiten wählen und Zuordnung, Basis-SHA, Branch und Schreibbereiche **in #137** festhalten. Hier keine zweite Besitzertabelle führen.
3. Bei Überschneidungen bestehende Lieferungen erweitern. Besonders beachten: Streaming PT17-01/03/04/16; Sozial-/Ausdruckscode PT17-08/09/10; gemeinsame UI/Lokalisierung PT17-06/11/12/13/14/15.
4. Kleine, prüfbare Lieferung auf eigenem Branch. Vorhandene Testregistry und Profilwerkzeuge nutzen; relevante Verhaltenstests, gleiche Vorher/Nachher-Ansichten bzw. Framezeitdaten belegen. Keine neue Schattenplanung oder Custom-GPT-Team-Einrichtung.
5. PR mit Paket-ID, `Refs #<Teilissue>`, genauer Basis/Head/Tree, Ergebnis, Belegen und verbleibender Ziel-PC-/Sichtabnahme. Code-Lieferung und Abnahme ausdrücklich trennen; kein automatisches Schließen, solange Abnahmekriterien offen sind.
6. Erst nach erfüllter Abnahme Teilissue schließen und diese Checkbox aktualisieren. Gemeinsame Gates/Exports nach bestehendem Integrationsablauf; grüne Headless-Tests ersetzen weder Sichtprüfung noch subjektiven Spieltest.

## Gemeinsame Grenzen
- Neues Feedback ist Folgearbeit zu #165; frühere Lieferung wird nicht als vollständige visuelle Abnahme gewertet.
- Erhalten: funktionierender Zoom/Orbit, das kompakte Entdeckungsbuch, Voxelstil, Kugelkampagne, stabile IDs/Spielstände, bewusster Epochenwechsel, Pause-/Modalverhalten.
- Vorhandene Audio-/Grafikseiten sind im Code vorhanden; zuerst die fehlende Erreichbarkeit im echten Spielstart prüfen.
- Keine Laufzeitänderung und keine Leistungsfreigabe allein durch diesen Plan. Laufende Fremdaufträge und Musik-Zuständigkeiten bleiben gemäß #137 geschützt; PR #9 ist inzwischen integriert und keine offene Merge-Sperre.
