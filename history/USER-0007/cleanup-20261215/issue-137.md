<!-- nav02-20261021 -->
**NAV-02-LIVING-TARGETS · abgeschlossen und nach main übernommen · 2026-10-21.**
[PR #288](https://github.com/MajorDragonfly/voxelverse/pull/288), Mergecommit `0b442797f1170fc55d0084380bd9d2f27cf7912f`, vollständiger Tree `f4a1cb4bef93883a48df2368344c3a1f884b9d53`.
Basis `bc024eb182b178d0dac873141a13a420e534d3a9`, geprüfter PR-Kopf `952906ae73bbb8a13daf73c9006eb36efc187c23`, inhaltsgleicher lokaler Commit `4e0c63e05ec3895337e6e0a2fc79e2a820fb6252`. Tatsächlicher Main-Mergetree und beide Eltern nach der Übernahme verifiziert; identisch zum vollständig abgenommenen CI-Mergetree.
Eigene Tiere in der Weltkarte auswählen/zentrieren/als bewegliche Ziele verfolgen; live/letzter Standort/Ausfall unterscheidbar. ID-only Save v2 erhält v1, Wegpunkte und vollständigen Save-Rollback. Pausierte Kartenquellen, Wegpunktentwurf und skalierte Ortszeile korrigiert.
**Abnahme:** 298/298 tatsächlich ausgeführte eindeutige Tests in 18 Prüfverträgen, alle acht Suite-Teile, Runtime, 68/68 Actions-Prüfungen und vier aktuelle Pflichtgates (App15368) positiv. Native UI: 243 Kontrollen / 18 gesichtete Originalbilder, echte Zähmung, Maus/Scroll, Kopie, Kaltstart und Tod. Linux und Windows jeweils 41 Exportkontrollen erfolgreich; Originaldiagnosen und Builds im PR. Kein Budget, keine Toleranz und kein Produktionsparser gelockert. Frühere Negativbelege bleiben dokumentiert.
Schreibbereiche dieses Pakets freigegeben: Navigation, Minimap/Weltkarte und enger lesender Stamm-/Kugelanschluss; bestehende Navigations-/D2-Prüfer, eigene Reviewroute, DE/EN und Paketdoku. Keine fremden Diagnosezweige oder zentralen Dashboard-Quelldaten übernommen. Ziel-PC/FPS/Spielkomfort und physischer Tiertransport zwischen Planeten bleiben außerhalb dieser Abnahme.
<!-- /nav02-20261021 -->

<!-- nav01-20261019 -->
## Folgeblock NAV-01-EXPLORATION · 19.10.2026 · abgeschlossen

Nutzerauftrag in diesem Chat: möglichst viel zusammenhängenden Fortschritt in einem Arbeitsblock umsetzen. Umgesetzt in diesem Folgechat; Dateireservierung beendet. Feste Basis `d4c5d3894bcdf6f49264200f33518e4e328c1eeb`, eigener Branch `agent/exploration-navigation-20261019`.

Neue Folgearbeit auf dem bereits integrierten Karten-/Minimapstand: körpergebundene persönliche Wegpunkte (Setzen, Name, Löschen), explizite Zielwahl für bekannte Orte, Richtungs-/Entfernungsanzeige und lesende Marker eigener gezähmter Tiere. Schreibbereich: neue Navigation-/Tiermarkerhelfer und zugehörige Tests; enge Anschlüsse in `ui/world_map/world_map_panel.gd`, `world_map_canvas.gd`, `atlas_presentation.gd`, `ui/minimap/minimap_hud.gd`, `minimap_canvas.gd`, `map_markers.gd`, `core/persistence/save_participants.gd`, zentralem Sprachkatalog, Prüfregister und der äußeren nativen Kamera-Abnahme in `tools/review_tribal_camera.py` sowie den realen Eingabe-/Arbeitswartehelfern in `tests/tribal_guidance_world_test.gd` und deren Zeitprotokoll in `tools/review_tribal_tutorial.py`. Atlasformat, Erkundungsschreiber, Wirtschaft und Tiersimulation bleiben bei ihren bestehenden Verträgen. Keine Wiederaufnahme oder Ersetzung historischer Fach-/Diagnosebranches.

Abnahme: tatsächliche Kartenbedienung, DE/EN und kleine Fenster/UI-Skalierung, unbekanntes Gelände bleibt verborgen, save/rollback/frischer Prozess/Körperwechsel, Zukunftsversionsschutz, direkte Karten-/Minimap-/Save-Verbraucher. Ziel-PC-/FPS-Abnahme bleibt separat. Abgeschlossene Übergabe: PR #287, mit Belegen und Bedienungsdokumentation.

**Abgeschlossen und integriert:** [PR #287](https://github.com/MajorDragonfly/voxelverse/pull/287) wurde nach Lars' ausdrücklicher Freigabe in `main` übernommen. Main-Mergecommit `bc024eb182b178d0dac873141a13a420e534d3a9`, geprüfter Head `dfd84452362880ef4dba4dea0e9f812040866fd6`, identischer Liefer-/Main-Tree `5d8bd4b2ac376008ff07383cc97c43c797ad8570`. Der Main-Tree und seine Eltern wurden nach der Zusammenführung erneut verifiziert. Quellenhash der aktuellen Laufbelege: `6db0d8876da099123d6956297e3e8f26cf931a887efc8e9ee0190077f7cac948`.

Alle **62 Prüfjobs** bestanden, einschließlich vollständiger Suite, nativer Windows-/Linux-Exporte und aller vier Pflichtgates (GitHub Actions, App-ID 15368):
- [Godot validation gate](https://github.com/MajorDragonfly/voxelverse/actions/runs/39336200737/job/118364080286)
- [Desktop export gate](https://github.com/MajorDragonfly/voxelverse/actions/runs/39336200603/job/118366825491)
- [Environment render gate](https://github.com/MajorDragonfly/voxelverse/actions/runs/39336200636/job/118353934211)
- [Project dashboard gate](https://github.com/MajorDragonfly/voxelverse/actions/runs/39336200656/job/118346196875)

Die drei Reviewfunde sind behoben und sämtliche Threads erledigt. Die native Kameraabnahme bestand mit allen neun Ansichten und separater Dach-/Hangprobe. Das native Tutorial bestand alle realen Meilensteine, Arbeitsphasen und erwarteten Bilder mit den ursprünglichen Arbeitszielen und Zeitgrenzen. Die drei abschließenden Prüfdatei-Korrekturen, deren Ursachen und Belege stehen im PR; Gameplay und UI sind bytegleich zum lokal abgenommenen Tree `75632ff76cada066aee1772c3aa35a3ed943731e`. Der einmalige HUD-Befund wurde im unveränderten Gegenlauf, in der unabhängigen Suite und in der endgültigen Abnahme erfolgreich gegengeprüft; ursprünglicher Lauf und Gegenbelege bleiben im PR nachvollziehbar.

Akzeptierte Pakete: [Windows](https://github.com/MajorDragonfly/voxelverse/actions/runs/39336200603/artifacts/12229916091) · [Linux](https://github.com/MajorDragonfly/voxelverse/actions/runs/39336200603/artifacts/12228871498), CI-Aufbewahrung bis 02.11.2026. Dieser Arbeitsblock und seine Dateireservierung sind beendet. Ziel-PC-Spielkomfort und Hardware-FPS bleiben als separate Abnahme offen.
<!-- /nav01-20261019 -->

<!-- r33-current-round-pointer -->
## Aktuelle Runde R33 · 07.10.2026
**Verbindliche Datei-/Besitzerliste:** [R33-Koordination](https://github.com/MajorDragonfly/voxelverse/issues/137#issuecomment-6035774590).
Basis `94de70cacd250337976b8f63031fff4afc72e2bb`; Integration `agent/integration-r33-20261007`. R32 über #249 technisch integriert; Weltkarte/#189/#246/#259 geschützt. Ältere Listen sind historische Nachweise.
<!-- /r33-current-round-pointer -->

<!-- integration-round-20260930 -->
## INT30 abgeschlossen – main-Übernahme 01.10.2026

**Abgeschlossen und in main übernommen:** [PR #245](https://github.com/MajorDragonfly/voxelverse/pull/245) wurde am 01.10.2026, 16:57:16 Uhr (Berlin), zusammengeführt. `main` zeigt auf [`6696ebbece32a3b68fbaeb7eed3d7be8f27a11a3`](https://github.com/MajorDragonfly/voxelverse/commit/6696ebbece32a3b68fbaeb7eed3d7be8f27a11a3); tatsächlicher Tree `13de36b0776c8a7c7ec28910a793f4315fda1e25` exakt identisch zum vollständig geprüften gemeinsamen Tree. Lars hat am 01.10.2026, 16:56 Uhr (Berlin), ausdrücklich die Übernahme von PR #245 nach `main` freigegeben und die Sicht-/Ziel-PC-Abnahme als Folgeprüfung bestätigt. Alle vier technischen Pflichtgates bleiben mit ihren eigenen Originalbelegen erfolgreich; es wurde keine Quelle geändert.

Die einzige Zuordnung für Chats 1–25 bleibt die [verbindliche Datei-/Branch-Tabelle](https://github.com/MajorDragonfly/voxelverse/issues/137#issuecomment-5918892397). Besitzer und Fachbasis `2b1ac023db4074c2ce6b7db8fbab09ab929a8435` bleiben erhalten. Lars' Übernahmeauftrag ist hier abgeschlossen; keine zweite Rundenliste.

**[PR #245](https://github.com/MajorDragonfly/voxelverse/pull/245), `agent/integration-int30-20261001`, Kopf `fdf014d4b39943daa8b2224a86ddbbfc4d9e847d`, Tree `13de36b0776c8a7c7ec28910a793f4315fda1e25`, Parent 9866.** Exakt geprüfter lokaler Tree `bbc5f0a8`; alle 23 Fachköpfe und #247 bleiben Vorfahren. Szenenlade-/Shutdown-Korrekturen, Stop am realen Klick, Sprung vom bestätigten aktuellen Boden, kanonische Tierplatzierung und Gebäudeeditor sind gemeinsam integriert.

Szenenladen wird in einem eigenen vor Übergabe/Shutdown gejointen Thread gehalten; Save-/Zukunftsschutz bleibt erhalten. Stop erhält individuelle Ladung/Quelle/Baustelle und identische Vorräte/Lieferzähler. Die Sprungprobe bestätigt POST-Physik-Boden/Terrain direkt vor dem Press; 180 Physikticks, zwei Signale, echte Assertion, 240 s und ERROR bleiben erhalten. Historische Windowsursache ist nicht bewiesen. [Sprung-Belege](https://github.com/MajorDragonfly/voxelverse/blob/fdf014d4b39943daa8b2224a86ddbbfc4d9e847d/docs/evidence/integration-20261001/frontend-jump-ground-boundary/README.md).

**Neu belegte Tierplatzierungsgrenze:** Der vollständige 9866-Lauf führte exakt 267 Quelltests aus; 266 bestanden, wildlife_hunting_world_test scheiterte mit zwei Spawns. Kontrollierte gleiche CI-Welt-/Tieridentitäten reproduzieren ausgelagerten ersten Datensatz und ignoriertes move=false, das auch den zweiten Move blockiert. Die Probe lädt jetzt nach allen Queries den kanonischen Datensatz, prüft Existenz und echten Move und bricht bei Fehler ab (+8/−1; keine neuen Pins/Produktions-, Kollisions- oder Budgetänderungen). Sauberer Fix 126,796 s und kontrollierte CI-Welt 122,388 s bestehen Mahlzeit, Rollback, gemeinsame Live-Needs, Unload/Respawn und frischen Neustart streng. [Originale, Rekonstruktion und Grenzen](https://github.com/MajorDragonfly/voxelverse/blob/fdf014d4b39943daa8b2224a86ddbbfc4d9e847d/docs/evidence/integration-20261001/wildlife-stage-record-boundary/README.md).

**Eigene vier Pflichtgates des gemeinsamen Trees sind abgeschlossen:**

| Pflichtgate | Tatsächlicher Nachweis |
|---|---|
| [Godot validation gate – FULL 36869203273](https://github.com/MajorDragonfly/voxelverse/actions/runs/36869203273) | Contracts und tatsächlicher Abschluss-Gate erfolgreich; exakt 267/267 disjunkte ausgeführte Quelltests, 279 korrekte Source-Loghashes, Runtime 27/27 (23 tatsächliche Godot-Läufe / 26 Loghashes). Archivierte Start-/End-JSONLs bytegleich dem neuen Golden. |
| [Desktop export gate – 36869203191](https://github.com/MajorDragonfly/voxelverse/actions/runs/36869203191) | Windows und Linux jeweils 41/41 Prüfungen plus 3/3 echte Release-Probes; tatsächliche akzeptierte Paketbytes und Original-Loghashes geprüft, tatsächlicher Gate erfolgreich. Keine Raw-Export-JSONLs archiviert; deklarierte Manifestdigests gegen die unabhängig archivierten tatsächlichen Runtime-Manifeste geprüft. |
| [Environment render gate – 36869203607](https://github.com/MajorDragonfly/voxelverse/actions/runs/36869203607) | Alle acht Jobs plus tatsächlicher Gate erfolgreich; acht Original-ZIPs, 222 gültige Bilder und 50 strenge fehler-/leakfreie Logs. Beide Environment-Manifestpaare bytegleich dem neuen Golden. Begrenzte neue Sichtstichproben ohne offensichtlichen Blocker. |
| [Project dashboard gate – 36869203507](https://github.com/MajorDragonfly/voxelverse/actions/runs/36869203507) | Erfolgreich; 27 tatsächliche Toolingtests, Original-ZIP, Checkout/Live-Snapshots und die drei archivierten Dokumente gegen das neue Golden verifiziert. Kein vollständiges Dashboard-Source-Manifest archiviert. |

Neue [Progression/Stop-](https://github.com/MajorDragonfly/voxelverse/actions/runs/36869203292), [Frontend-](https://github.com/MajorDragonfly/voxelverse/actions/runs/36869203350) und [Editorprüfungen](https://github.com/MajorDragonfly/voxelverse/actions/runs/36869203442) sind vollständig verifiziert: Progression fünf tatsächliche Headless-Tests, sechs GUI-Routen und 41 Bilder; separates Buch 1662 Kontrollen / 26 Bilder. Editor 591+2 Kontrollen / sieben Bilder / alle 5555 Source-Filehashes; kein separates Endmanifest archiviert. GUI-/Dashboard-Abnahme: vier erfolgreiche Runs, fünf Original-ZIPs, 280 gültige PNGs und 24 strenge fehler-/leakfreie Artefaktlogs. Frontend 913/617/283 Kontrollen, 206 Bilder und vier Manifestpaare bytegleich dem neuen Golden. Neue begrenzte Sichtstichproben ohne zusätzliche Layoutblockade. Technische Integration abgeschlossen; die getrennten Diagnose- und Sicht-/Ziel-PC-Abnahmen bleiben offen. Vorgängerbelege wurden nicht übertragen.

Unabhängiger vollständiger Root-Bestand: 5555 Dateien / 264852032 Bytes, Source SHA256 `2d86394fa09c94879356227a304c76da657d8c9758b8ebefb7db210f08fa3380`, tatsächliches JSONL `b1a82c29944494fa2f7a2c82b50902f986f5af48ac778ab09be67527f5f20acf`. Lokal Diff/Hygiene, 267 Registrierungen / 18 Verträge und 2596 DE/EN-Texte grün; Code-/Belegreviews ohne Blocker. Der FULL-Plan wurde durch die tatsächlichen Ausführungen dieses Trees ergänzt.

**9866 bleibt eigener Negativlauf:** Alle 267 tatsächlich ausgeführt, 266 bestanden; 279 Source-Loghashes, unveränderte Quellen, Godot-Gate/Workflow tatsächlich failure. Runtime 27/27, beide Exporte je 41+3 und Paketbytes, Render acht Fälle / 222 Bilder / 50 Logs, Dashboard sowie GUI verifiziert grün. Raw-Export-JSONLs fehlen; deklarierte Digests sind gegen tatsächliche Runtime-Manifeste verglichen. Progression fünf Headless-Tests / sechs GUI-Routen / 41 Bilder; Frontend 206 Bilder; Editor 591+2 / sieben Bilder. Fertige Hütten gehören zur flachen Testszene; tatsächliche Terrainansicht zeigt Dorfplatz und echte Holzarbeit. Keine kombinierte Sicht-/Ziel-PC-Abnahme.

E8f2 bleibt getrennt: Quell-Payloads 267/267 positiv, Source-3-Job beim Superseding cancelled und kein grüner FULL-Gate; Windows-Sprung nach 170,937 s negativ, sechs echte Logs / sieben Ergebnischecks, keine Paketfreigabe. Zufällige positive Diagnosen beweisen keine historische Windowsursache. Frühere Leaks/Frühshutdown-Fehler, Originalbranches und Referenzen bleiben erhalten.

**Gesonderte Abnahmen:** #246 bleibt separate Diagnose. 9866-Scenery negativ: Flora-Veröffentlichung über 90 s, vier Solidfamilien unvollständig, danach 360-s-Abbruch ohne finale World-JSON; keine CPU/GPU-Ursache belegt. 9866-Performance besteht zwei echte Kurzwegzyklen (je 6 s Hinweg samt Rückweg/Save/Menu/Reload) plus neun Save-Skalierungsfälle; keine Langzeit-/Ziel-PC-Abnahme. Neue Scenery-Diagnose: GL erfolgreich, Forward+ Flora über 90 s und danach 360-s-Guard / Exit 124, diesmal kein erneuter Vier-Familien-Fehler. Neue Performance-Diagnose negativ: Spielertod im zweiten Rückweg (health=0, is_dead=true, terrain_wait=false, collisions=[], drei jagende Predatoren); erster Zyklus samt Save/Menu positiv. Eigene Original-ZIPs/Negativbelege am neuen Tree gesichert, keine Langzeit-/Hardware-/CPU-GPU-Freigabe. Population-/Scanner-Spitzen, Extremsturmplanung, historische GL-Surface-Baseline und Chat 11 bleiben beim bisherigen Umfang/Besitzer. Chat 11 hat keine veröffentlichte Weltkartenlieferung.

**Abschlussstatus und Folgeprüfungen:** #247 wurde am 01.10., 10:52:44 UTC automatisch in den Integrationsbranch zusammengeführt und geschlossen; seine Lieferung ist jetzt über #245 auch in main enthalten. Fachbranch/Quellbelege bleiben erhalten. Lars hat am 01.10.2026, 16:56 Uhr (Berlin), ausdrücklich die Übernahme von PR #245 nach `main` freigegeben und die Sicht-/Ziel-PC-Abnahme als Folgeprüfung bestätigt. Die frühere main-Sperre ist für diese eine Übernahme aufgehoben. Sicht-/Ziel-PC-Prüfungen (#171/#172, Hütte/Dorfplatz/echte Vorräte, kombinierte Dorf-/Material-/Wetteransicht, #167) bleiben nicht abgenommen. Die nun ausdrücklich beauftragte Bereinigung ist separat protokolliert; #189 und #246 sowie weitere Fachbranches bleiben geschützt. #9 und #221 sind bereits früher bzw. beim Merge #245 geschlossen/gemergt.

<!-- integration-final-close-triage-20261001 -->
**Abschluss der beiden Zusatzbefunde am 01.10.2026, 16:52 Uhr (Berlin):** Keine Quelländerung ist durch die vorhandenen Originale gerechtfertigt; Head `fdf014d4` / Tree `13de36b0` bleibt unverändert. Alle vier Pflichtworkflows sind frisch erfolgreich bestätigt.

- Performance: Der zweite Rückweg endet nach 6,799 s tatsächlich mit Spielertod; normale Hunger-/Durstwerte, keine Terrainwartezeit und keine Kollision, drei jagende Predatoren nahe der Figur. Original-Save und History nach Zyklus 0 zeigen volle Gesundheit. Kein defekter Save-/Load-Gesundheitsanschluss belegt. Der Messspieler reagiert mit Bewegung/Kollisionslenkung, ohne Kampf oder Bedrohungsreaktion; die genaue einzelne Schadensfolge fehlt im Original. Die optionale Survival-/Routenabnahme bleibt negativ, keine erfundene Performance-Freigabe.
- Scenery: Der originale Forward+-Lauf nutzt Vulkan auf **llvmpipe**. Nach 90,240 s stehen 5/25 Flora-Patches; alle vier Familien und 12/12 nahe/Rebase-Kollisionsprüfungen bestehen. Publikation wächst weiter bis 341 Schritte / acht Fern-Patches vor dem 360-s-Guard. Draw/Readback der 120 Capture-Frames kosten 56,978/45,649 s; eine exklusive CPU-/GPU-/Verbraucherursache ist nicht isoliert. Die zusätzliche native Forward+-Software-Abnahme bleibt negativ, Ziel-PC/GPU-Abnahme offen.
- Keine Guards, Assertions oder Spielerschutzbedingungen verändert; keine identischen Prüfungen wiederholt. Der negative Originalstatus bleibt erhalten. Die technischen Pflichtgates, akzeptierten Exportpakete und bisherigen getrennten Belege gelten weiter ausschließlich für diesen unveränderten Tree.

Die technische Integration ist abgeschlossen und über PR #245 in main übernommen. Lars hat am 01.10.2026, 16:56 Uhr (Berlin), ausdrücklich die Übernahme von PR #245 nach `main` freigegeben und die Sicht-/Ziel-PC-Abnahme als Folgeprüfung bestätigt. Dies ist keine nachgewiesene Sicht-/Ziel-PC-Abnahme. Die beiden negativen Zusatzabnahmen bleiben als Folgearbeit erhalten. #9, #246, #221/RC1 und fremde Fachbranches bleiben geschützt.
<!-- /integration-final-close-triage-20261001 -->

**PR-Bereinigung am 01.10.2026, 17:39 Uhr (Berlin):** Von zuvor 48 offenen PRs sind 46 mit einzelnem Inhalts-/Commitabgleich, ursprünglichem Branch und Originalbelegen als überholte Übernahmepfade geschlossen: 27 exakte PR-Köpfe sind Vorfahren von main (23 INT30 #222–244 und #211/#212/#218/#220); 19 abweichende Köpfe (#213–217, #183–188, #190–197) enthalten keine offene ursprüngliche Code-/Testlieferung nach direktem Abgleich. Die Schließung ist keine zusätzliche Sicht-/Ziel-PC-Abnahme. **Offen bleiben genau #189 und #246:** Bei #189 wurde die frühere Niedrigwinkel-Kameraassertion von <0,15 auf <0,55 gelockert; Kamera-Besitzer prüft #171/#179. #246 bleibt eigener Forward+-Diagnoseentwurf ohne GPU-/Ziel-PC-Abnahme. Aktuelles main 6696ebbe / Tree 13de36b0 unverändert; keine neuen Quelltests.
<!-- /integration-round-20260930 -->

---

## Aktuelle Spieltest-Nacharbeiten – 17.09.2026
**Priorisierte Aufgabenliste: [Spieltest-Backlog #166](https://github.com/MajorDragonfly/voxelverse/issues/166), 16 einzeln abarbeitbare Teilissues #167–#182.** Ausdrücklicher Nutzerauftrag: Spieltest-Feedback als GitHub-Liste für zukünftige Chats erfassen.

Bei „nächstes Arbeitspaket“ diese neuen offenen Befunde nach Priorität und Abhängigkeiten berücksichtigen. Der vorbereitete Paketkatalog enthält auch bereits gelieferte Erstumsetzungen; die neue Liste beschreibt deren konkrete Folgearbeit/Abnahme. **Bestehende Nutzerzuweisungen behalten Vorrang.** Keine Implementierung oder Ziel-PC-Abnahme wird durch das Anlegen der Issues behauptet.

Empfohlener Anfang: #167 Bewegungsruckler messen/beheben, #171 Stufenkamera, #168 Überbelichtung, danach #169 Fernlandschaft. Weitere hohe Prioritäten: #172 Scankreis, #180 Esc-Menü, #181 Audio, #177 Entwicklungsbuch, #178 HUD, #179 Stammeskamera inklusive Minimap. Die restlichen Pakete vertiefen Nester, Sozialspiel, Emotionen, Materialien und Animationen.

**Die Zuständigkeitsliste bleibt ausschließlich dieses Issue #137.** Ein zukünftiger Fachchat prüft Belegung/Abhängigkeiten und trägt hier Paket-ID (PT17-01 bis PT17-16), Besitzer, feste Basis, Branch und Schreibbereiche ein. Die Teilissues sind offene Vorschläge, keine pauschale neue Reservierung. Gemeinsame UI-/Shader-/KI-Anschlüsse nacheinander oder mit klarer Zuständigkeit integrieren. Fehlender Zugriff auf Lars’ PC lässt andere umsetzbare Aufgaben offen; Hardwareabnahme getrennt dokumentieren.

#166 ist die fachliche Checkliste mit Reihenfolge, Beobachtungen aus drei Screenshots und Abnahmekriterien; keine zweite Runden-/Besitzerdatenbank. Bestehende Historie und laufende Aufträge folgen unverändert.

---

Dieses Ticket ist die einzige zentrale Rundenliste für Voxelverse. Aktualisiert durch den Integrationschat zum Nutzerauftrag vom 16.09.2026: neueste Änderungen einschließlich Projektverwaltung und Dashboard zusammenführen.

[Dashboard](https://github.com/MajorDragonfly/voxelverse/blob/main/docs/PROJECT_DASHBOARD.md) · [Integrations-PR #141](https://github.com/MajorDragonfly/voxelverse/pull/141) · [Feste Eingangsliste](https://github.com/MajorDragonfly/voxelverse/blob/main/docs/evidence/integration-20260916/inputs.json)

## Runde 16.09.2026

Integrationsbesitzer: dieser Zusammenführungs-Chat. **Runde abgeschlossen: #141 ist nach `main` zusammengeführt.** Gemeinsame Basis für neue, ausdrücklich zugewiesene Folgeaufträge: `7c10e7fb910566000f5bf01913396016197c8c55` auf `main`. Geprüfter PR-Kopf: `40f4fdc4d36a1723a061a22d62988b6108e42d04`; identischer Merge-Tree `7a451c424027c5c42694365ab77a0de364dbf5bd`. Alle 22 Prüfgruppen / 38 Checks einschließlich Vollsuite, Windows-/Linux-Exporten und Grafik sind grün. Die ursprünglichen festen Fachköpfe und laufenden Zuständigkeiten unten bleiben erhalten. Der Ziel-PC-Spieltest bleibt offen.

Die festen Lieferungen sind über #141 in `main` integriert. Die folgenden Chatbezeichnungen benennen den bekannten Fachauftrag, keine neu vergebenen Personen. Frühere direkte Nutzerzuweisungen gelten weiter. Eine Tabellenzeile oder ein offener PR allein reserviert keine neue Arbeit.

| Paket | Bisheriger Fachchat | Feste Basis | Branch | Gemeinsame Schreibbereiche | Status |
|---|---|---|---|---|---|
| WEATHER-02B | Klima-/Wetterchat ([#126](https://github.com/MajorDragonfly/voxelverse/pull/126)) | `d57b1ef385728728b132518a1ea05683888dcae0` | `agent/weather02-planet-climates-20260916` | Körperregister, Klima, SaveParticipant; Sprach-/Testanschlüsse soweit betroffen | In main über #141, Kopf `1ce00d33705b83643ec90ef26385a912541cd273` |
| ATMOSPHERE-SETTINGS-DETAIL | Atmosphärenchat ([#127](https://github.com/MajorDragonfly/voxelverse/pull/127)) | `d57b1ef385728728b132518a1ea05683888dcae0` | `agent/atmosphere-settings-detail-20260916` | Grafikregler, Atmosphäre, Esc-Hilfe; Sprach-/Testanschlüsse soweit betroffen | In main über #141, Kopf `97adbc1e875ca4dbd3c8b4bcfd03d9383e897319` |
| M4-SOCIAL-PLAY | Wildtierchat ([#128](https://github.com/MajorDragonfly/voxelverse/pull/128)) | `d57b1ef385728728b132518a1ea05683888dcae0` | `agent/m4-social-play-20260916` | KI, Ausdrücke, Übersetzungen; Sprach-/Testanschlüsse soweit betroffen | In main über #141, Kopf `df3aab820a92fa0f62ae52ccf557a6c70e6f1851` |
| ARCH-30-SHIP-INSTANCES | Raumfahrtchat ([#129](https://github.com/MajorDragonfly/voxelverse/pull/129)) | `d57b1ef385728728b132518a1ea05683888dcae0` | `agent/arch30-ship-instances-20260916` | Flotte, SaveService, Menüs; Sprach-/Testanschlüsse soweit betroffen | In main über #141, Kopf `9b7164fea92832fcf152b448a0f4eef5e15f40e8` |
| ARCH-26-CONSTRUCTION-CONTROL | Siedlungschat ([#130](https://github.com/MajorDragonfly/voxelverse/pull/130)) | `d57b1ef385728728b132518a1ea05683888dcae0` | `agent/arch26-construction-control-20260916` | Wirtschaft, Baustellen, Stammes-UI; Sprach-/Testanschlüsse soweit betroffen | In main über #141, Kopf `71fb50582f7783484fb34966b788a863d6d4d5c0` |
| ARCH-14-ATLAS-SEARCH | Atlas-/UI-Chat ([#131](https://github.com/MajorDragonfly/voxelverse/pull/131)) | `d57b1ef385728728b132518a1ea05683888dcae0` | `agent/arch14-atlas-search-20260916` | Atlasquelle, Weltkarte; Sprach-/Testanschlüsse soweit betroffen | In main über #141, Kopf `f51bdd023b1d239d392fa6d9bc38340d49ab406b` |
| BP-COMMUNITY-LIBRARY-FAVORITES | Vorlagen-/UI-Chat ([#132](https://github.com/MajorDragonfly/voxelverse/pull/132)) | `d57b1ef385728728b132518a1ea05683888dcae0` | `agent/community-library-favorites-20260916` | Bibliothek, Vorlagenpicker; Sprach-/Testanschlüsse soweit betroffen | In main über #141, Kopf `13ad4f33e9e93ca6a698aede54996c714c860e3e` |
| M4-RECOVERY | Kreaturen-Spielablaufchat ([#133](https://github.com/MajorDragonfly/voxelverse/pull/133)) | `d57b1ef385728728b132518a1ea05683888dcae0` | `agent/m4-recovery-20260916` | Spieler, Heimatrückkehr; Sprach-/Testanschlüsse soweit betroffen | In main über #141, Kopf `1aa1609602cededc80856c3bdc7f7ecf4b8b11ee` |
| UI-MENU-REBIND | Atlas-/UI-Chat ([#134](https://github.com/MajorDragonfly/voxelverse/pull/134)) | `f51bdd023b1d239d392fa6d9bc38340d49ab406b` | `agent/ui-menu-rebind-20260916` | Eingaben, Menüs, Hinweise; Sprach-/Testanschlüsse soweit betroffen | In main über #141, Kopf `002a63fe88c251b9acb7f86e9fb01cab672ad1bd` |
| UI-SAVE-BROWSER-SEARCH | Speicher-/UI-Chat ([#135](https://github.com/MajorDragonfly/voxelverse/pull/135)) | `d57b1ef385728728b132518a1ea05683888dcae0` | `agent/save-browser-search-20260916` | Spielstandbrowser; Sprach-/Testanschlüsse soweit betroffen | In main über #141, Kopf `7f2d4ebbf8da1af84b0ae48f93de34e817290277` |
| M10-GUIDANCE | Einführungs-Chat ([#136](https://github.com/MajorDragonfly/voxelverse/pull/136)) | `d57b1ef385728728b132518a1ea05683888dcae0` | `agent/m10-guidance-20260916` | Kapitelhilfe, Spielereignisse, Onboarding-Save; Sprach-/Testanschlüsse soweit betroffen | In main über #141, Kopf `ea14f5a704b4bf5b862d7fff7a1d5c506d15d0b4` |
| ARCH-13-SLOT-BROWSE-BUDGET | Speicher-/UI-Chat ([#138](https://github.com/MajorDragonfly/voxelverse/pull/138)) | `7f2d4ebbf8da1af84b0ae48f93de34e817290277` | `agent/slot-browse-budget-20260916` | SaveService-Leseport, Browser; Sprach-/Testanschlüsse soweit betroffen | In main über #141, Kopf `75b2656078ec80f0babbf526e41ab59a889895ca` |
| PROJECT-DASHBOARD | Dashboard-Chat ([#139](https://github.com/MajorDragonfly/voxelverse/pull/139)) | `d57b1ef385728728b132518a1ea05683888dcae0` | `agent/project-dashboard-20260916` | Statusquelle, Generator, Workflow; Sprach-/Testanschlüsse soweit betroffen | In main über #141, Kopf `d7b1c04c63e9e68142cf04df89c5db8e0e3d9b16` |
| M4-WILDLIFE-HUNTING | Wildtierchat ([#140](https://github.com/MajorDragonfly/voxelverse/pull/140)) | `df3aab820a92fa0f62ae52ccf557a6c70e6f1851` | `agent/m4-wildlife-hunting-20260916` | Jagd, Kadaver, regionale Bedürfnisse; Sprach-/Testanschlüsse soweit betroffen | In main über #141, Kopf `ad3648312ad8b33bacb872ac453bcdca906aaea1` |

## Weiterlaufende Zuständigkeiten

| Bereich | Bekannte Zuordnung | Grenze dieser Runde |
|---|---|---|
| ARCH-24 / weitere Körperteile | Bisheriger Körperteile-Chat; Nutzerzuweisung bleibt bestehen | Noch nicht übergebene Nachlieferungen bleiben dort; die früheren festen Lieferungen bis #121 sind über #125 enthalten. |
| Musik / Audio-Ausbau | Bisheriger Musik-Chat; Nutzerauftrag zum direkten Ausbau | Keine neue veröffentlichte Musiklieferung in der oben festgehaltenen Runde. |
| ARCH-27 / Fortsetzung | Bisheriger ARCH-27-Chat; Fortsetzungsauftrag vom 16.09. | #119 ist in der Basis enthalten. Weiterer Umfang und konkreter Übergabekopf bleiben beim Fachchat. |
| ARCH-13 / weitere Speicherarbeit | Bisheriger Speicher-Chat | Die feste Lieferung #138 ist integriert; daraus folgt keine Freigabe unbekannter Folgeaufträge. |

Nicht vollständig bekannte Paket-IDs/Basisstände werden nicht erfunden. Fehlende Einträge bedeuten **nicht frei**. Ein Fachchat muss keine neue globale PR-Inventur durchführen; bei einer konkreten Überschneidung die betroffenen Anschlüsse gezielt klären.

## Ablauf

1. Neue Fachaufträge erhalten eine konkrete Paket-ID, Besitzer, feste gemeinsame Basis und Schreibbereiche. Bereits laufende Aufträge werden nicht stillschweigend umgebogen.
2. Einmal diese Beschreibung und den eigenen Paketbrief lesen; bei Fortsetzung den vorhandenen Kontext nutzen.
3. Eigene Dateien bearbeiten, gemeinsame Anschlüsse benennen und passende Prüfungen aus der bestehenden Registry auswählen.
4. Im PR Basis, Commit/Tree, Ergebnis, Abhängigkeiten, unveränderte Nachweise und offene Grenzen übergeben.
5. Der Integrationschat übernimmt nur feste abgeschlossene Lieferungen und aktualisiert `project.json` plus generierte Ansichten einmal je Runde.

#131 → #134, #135 → #138 und #128 → #140 sind in #141 vollständig aufgelöst. Bereits in #125 enthaltene Lieferungen werden nicht doppelt implementiert; #122 bleibt die dokumentierte Alternative zu #120. Spätere PR-Köpfe erfordern eine eigene Nachlieferungsprüfung.

Ein Merge ist keine Ziel-PC-Abnahme. Die rund 35 % bleiben eine gewichtete Umfangsschätzung; PR-Anzahl und Tests erhöhen sie nicht automatisch.

## Neuer Fachauftrag nach abgeschlossener Runde

| Paket | Besitzer | Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| M4-WILDLIFE-NAVIGATION | Chat „setze das nächste voxelverse arbeitspaket um“ vom 16.09.2026 | `7c10e7fb910566000f5bf01913396016197c8c55` | `agent/m4-wildlife-navigation-20260916` | `creatures/ai/wildlife_steering.gd`, `wildlife_brain.gd`, neuer lokaler Navigationshelfer, Anschluss in `campaign_population.gd`; zugehöriger Test und Registry-Eintrag | Lokal umgesetzt und geprüft: 8/8 gezielte Godot-Tests bestanden, darunter 39 Navigationskontrollen. Quellcode noch nicht veröffentlicht: automatische Freigabe verlangt ausdrückliche Erlaubnis zum GitHub-Upload; Freigabe beim Nutzer ausstehend. Keine Übernahme nach main. |
| M4-GROUP-NAVIGATION | Derselbe M4-Chat; Folgeauftrag „und das nächste … projektseite … dashboard“ vom 16.09.2026 | `6d1a7d3942b6a45cb03623312ef54f60db13de13` (geprüftes lokales M4-WILDLIFE-NAVIGATION; gemeinsame main-Basis `7c10e7f`) | `agent/m4-group-navigation-20260916` | `world/home_group/home_companion.gd`, zwei eigene Tests, Registry, Paketbericht/Nachweise; gemeinsamer Navigationshelfer unverändert | Lokal umgesetzt: Folgen/Heimkehr umgehen Hindernisse, Ziel-/Befehlswechsel verwerfen alte Wege, Warten/Pause/Bodenlücken/Ursprungverschiebung geprüft. 5/5 gezielte Godot-Tests bestanden, darunter 56 neue Kontrollen. Geprüfter Code `658796c84529ce5b14a2fb79b79bcb7f8376e4a8`, lokale Lieferung mit Nachweisen `a97248551df7161ac59dff75cf45cc5634d9c279`. Keine neuen Speicherfelder, kein ARCH-27-Eingriff. Veröffentlichung wartet wie beim Vorgänger auf die vom automatischen Review verlangte ausdrückliche Upload-Freigabe; kein PR, keine Integration nach main. |


## PR-Abgleich und Bereinigung vom 16.09.2026

Nutzerauftrag: Die 29 offenen PRs mit dem gemeinsamen Stand abgleichen, nur fehlende fertige Änderungen mergen und überholte PRs schließen; laufende M4-Arbeit erhalten.

- **28 bereits integrierte PRs geschlossen:** #105, #111, #112, #113, #114, #115, #116, #117, #118, #119, #120, #121, #123, #124, #126, #127, #128, #129, #130, #131, #132, #133, #134, #135, #136, #138, #139, #140. Jeder feste PR-Kopf wurde mit `git merge-base --is-ancestor <PR-Kopf> 7c10e7fb910566000f5bf01913396016197c8c55` als vollständig in `main` enthalten bestätigt. Direkt vor jeder Schließung wurden PR-Status und unveränderter Kopf erneut abgefragt.
- **#122 als überholte Alternative geschlossen:** Kopf `3689bddb01117984e0cc5609e2958b4feb8f7b21` wurde nicht integriert. Die dokumentierte Entscheidung aus #125 zugunsten #120 mit Exportanbindung #124 bleibt bestehen; beide sind über #141 in `main` enthalten.
- **Keine weitere Codeintegration erforderlich.** Der geprüfte Spielstand aus #141 bleibt die Basis. Die 22 erfolgreichen Workflow-Gruppen dieses Stands wurden abgefragt; keine erneute Spielprüfung für reine PR-Metadatenänderungen.
- Jeder geschlossene PR enthält einen Abgleichvermerk mit Kopf, Integrationsverweis beziehungsweise dem Grund der Ablösung. Branches, ursprüngliche Beschreibungen und Nachweise bleiben erhalten.
- **M4-WILDLIFE-NAVIGATION bleibt in Arbeit** auf `agent/m4-wildlife-navigation-20260916`, mit der bestehenden Zuständigkeit und Basis aus der Tabelle oben. Dieser laufende Auftrag wurde weder gemergt noch geschlossen oder verändert. Die geschlossenen älteren M4-Lieferungen sind davon getrennt.


## Aktueller Fehlerauftrag: ISSUE-91-HUD-MODALS

| Paket | Besitzer | Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| ISSUE-91-HUD-MODALS | Dieser PR-/Issue-Abgleichchat; ausdrücklicher Nutzerauftrag zur Behebung von #91 | `7c10e7fb910566000f5bf01913396016197c8c55` | `fix/issue91-hud-modal-visibility-20260916` | `ui/hud_layout.gd`, Stammes-/Heimat-Panel, bestehender HUD-Kampagnentest und Frontend-Grafikprüfung | Lokal behoben; sechs gezielte Godot-Tests bestanden. Veröffentlicht in [PR #143](https://github.com/MajorDragonfly/voxelverse/pull/143), Kopf `ae264de4696b5efccecd85ad7eba48d1aa9744ab`. PR-CI einschließlich Buchaufnahmen in drei Größen läuft; Merge und Issue-Abschluss folgen nach erfolgreicher Prüfung. Keine Änderungen an M4-Navigation oder Spielständen. |


## DEV-WORKFLOW – Entwicklungsablauf und GitHub-Automation

Ausdrücklicher Nutzerauftrag in diesem Chat vom 16.09.2026: „ok setz das um“ zu Arbeitsrahmen, Pflichtprüfungen/Auto-Merge, schnellerer CI, vorbereiteten Paketen und automatischer Statusanzeige.

| Paket | Besitzer | Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| DEV-WORKFLOW | Projektbereinigungs-/Effizienzchat | main `c2e81883ac62855a511652fd0de47d29856491ec` mit #142/#143 | `agent/development-workflow-20260916` | CI/Tooling, Arbeitsanweisungen, Paketkatalog, Dashboard; gezielte Grafikdiagnose | **Integriert über [PR #144](https://github.com/MajorDragonfly/voxelverse/pull/144)**, main `176d088d34324de14952bc7506fe9763a22cf4b0`. Alle 25 PR-Checks grün: 210 Quelltests, Runtime, acht Grafikfälle, Linux-/Windows-Exporte und vier zentrale Gates. Merge-Tree `16b0ddfc125e0518f2603a2b9e94860d907f0b3c` exakt wie geprüft. Automatischer [Statuskommentar](https://github.com/MajorDragonfly/voxelverse/issues/137#issuecomment-5699656572) durch erfolgreichen Workflow-Lauf 35112593835 verifiziert. Sechs Folgepakete vorbereitet; Arbeitsbereiche wieder frei. GitHub-Pflichtregeln/Auto-Merge sind vorbereitet, aber wegen fehlender Administrations-Schreibfunktion des Connectors noch nicht aktiviert; [Einrichtung](https://github.com/MajorDragonfly/voxelverse/blob/main/docs/DEVELOPMENT_WORKFLOW.md#github-einmalig-einrichten). |

Freigegebener Arbeitsrahmen für ausdrücklich beauftragte Voxelverse-Pakete: selbstständig bearbeiten, testen, committen, auf eigenem Branch veröffentlichen, PR anlegen und zugehörige Prüffehler beheben. Routinemerges nur für abgeschlossene konfliktfreie Lieferungen mit erfüllten Pflichtprüfungen und aufgelösten Abhängigkeiten. Laufende fremde Aufgaben und ausdrückliche Merge-Sperren bleiben beim Besitzer. Änderungen außerhalb dieses Rahmens werden gesondert abgestimmt. Technische Berechtigungen und automatische Aktionsprüfungen bleiben wirksam.


## Stammes-Spieltest – erste Umsetzung

| Paket | Besitzer | Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| M6-ORDER-LATENCY / M6-TRIBE-HUD erste Lieferung | Dieser Stammes-Spieltest-Chat, ausdrücklicher Folgeauftrag „die ersten Umsetzungen“ | `176d088d34324de14952bc7506fe9763a22cf4b0` | `agent/m6-orders-first-20260916` · [PR #153](https://github.com/MajorDragonfly/voxelverse/pull/153) | Stammescontroller/-visuals, Stammespanel, Lokalisierung, gezielte Tests; SaveService/AtomicJson: bereits validierte Bytes wiederverwenden und Laufzeitstufen messen, Transaktions-/Präzisions-/Backup-Prüfungen bestanden | Erste Lieferung bereit: kompakte Alltagsansicht (316 px bei 1080p/3 Bewohnern), eigener Baureiter, weniger doppelte Zuweisungsarbeit. 8 gezielte Tests bestanden; Prüfbelege und Rohmessungen im PR. Vollständige CI gestartet, noch kein Merge oder Windows-/Ziel-PC-Nachweis. Kleine Kugel-Stichprobe liefert keinen belastbaren Gesamtlatenzgewinn; beide Pakete bleiben teilweise offen. Planung [#145](https://github.com/MajorDragonfly/voxelverse/pull/145); dort blockiert derzeit ein 120-s-Timeout in `site_transport_runtime_test` das Godot-Gate, keine Laufzeitänderung im Plan-PR. Andere laufende Pakete bleiben bei ihren Besitzern. |
| M6-ORDER-LATENCY-FOLLOWUP | Dieser „nächstes“-Chat; unabhängige Fortsetzung der integrierten ersten M6-Lieferung | `0e0a1cda0d645f872cecd42881b3f6e53b3ba34e` | `agent/m6-order-latency-followup-20260929` · [Entwurf PR #198](https://github.com/MajorDragonfly/voxelverse/pull/198) | `autoload/save_game_service.gd`, `tests/save_participants_test.gd`, `docs/WORK_M6_ORDER_LATENCY_FOLLOWUP.md`; keine Änderungen an parallel belegtem HUD/Visuals | Serielle Readback-Validierung einmal statt doppeltem Vollbaumdurchlauf. Drei gepaarte 100-Aufträge-Läufe: Save-Median 0,49–1,06 ms kürzer, Auftrags-Median 0,45–1,54 ms kürzer (Container); Haltbarkeit, Save-Fehler und Backup gezielt geprüft. Vollständige 236-Test-Validierung läuft; Ziel-PC-Latenz (p95/Frames), Native/Windows und Merge bleiben offen. |


## WEATHER-03-STORM-PREVIEW – neuer Folgeauftrag

| Paket | Besitzer | Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| WEATHER-03-STORM-PREVIEW | Wasserfehler-Chat; Nutzerauftrag „ok dann arbeite jetzt das nächste arbeitspaket einfach ab“ vom 16.09.2026 | `176d088d34324de14952bc7506fe9763a22cf4b0` auf main | `agent/weather03-storm-preview-20260916` | Wettermodell, Kampagnen-Wetteranschluss, bestehender Partikelpool, eigene Diagnosewarnung; zugehörige Tests/Registry und getrennte Sprachschlüssel | **Geliefert in [PR #151](https://github.com/MajorDragonfly/voxelverse/pull/151)**, Kopf `e3a4ca14af9a80622e5be408ee128ac4c9d91549`, Tree `0637e29b605c0c6f12ae5f95c72c59f7df13a789`. Sand-/Aschesturm-Vorschau mit fünf deterministischen Phasen, Vorwarncountdown DE/EN und bestehendem Partikelpool. **5/5 Wettertests bestanden**, einschließlich echter Kampagne, Pause, Save/Load, kaltem Neustart und Heimatschutz. PR-CI gestartet; noch nicht in main. Native Sturmsichtprüfung/Ziel-PC offen. Keine regulären Extremprofile, kein Schaden, kein M4-/Audio-Eingriff. Wasser-PR #148 bleibt eigenständige Lieferung. |


## M6-BUILDING-PREVIEW – Folgeauftrag

| Paket | Besitzer | Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| M6-BUILDING-PREVIEW | Dieser Stammes-Spieltest-Chat; ausdrücklicher Wunsch nach Vorschau vor dem Platzieren | `f6425e9f162f7e1ba6703b33c36fe6d2084df17e` aus #153 | Nachlieferung in `agent/m6-orders-first-20260916` / [#153](https://github.com/MajorDragonfly/voxelverse/pull/153) | Stammes-Platzierung und eigener Vorschau-Renderer, gemeinsame Hüttenmodelle, UI-/Sprachhinweise, gezielte Eingabe-/Grafikprüfungen; zusätzlich abgeschnittene Wirtschaftsaktion aus der PR-CI | **Geliefert in [#153](https://github.com/MajorDragonfly/voxelverse/pull/153)**, Kopf `0190ca599746ccf9984bb83deb0012459a9973f6`, Tree `40a4c63576bddd271e056e7cd954e83301d94935`. Acht Bauarten mit halbtransparenter Grün-/Rot-Vorschau und Eingang, gemeinsamer Klickprüfung, folgenlosem Abbruch. **Zwei neue Platzierungstests jeweils headless und nativ bestanden; sechs echte Screenshots gesichtet**, einschließlich Kugeloberfläche, Schreibfehler/Reload und Materialkosten. [Prüflauf](https://github.com/MajorDragonfly/voxelverse/actions/runs/35132285317). Abgeschnittene Wirtschaftsaktion korrigiert; beide betroffenen Tests auf `38ae9fa` grün, aktuelle Wiederholung läuft. Vollständige Pflichtgates noch laufend; nicht in main, Windows-/Ziel-PC-Abnahme offen. Keine neue Wirtschafts-/Speicherstruktur. |


## M6-STOCKPILE-VISUALS – Folgeauftrag

| Paket | Besitzer | Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| M6-STOCKPILE-VISUALS | Dieser Stammes-Spieltest-Chat; Folgeauftrag „ok mach das nächste paket“ | `0190ca599746ccf9984bb83deb0012459a9973f6` aus #153 | `agent/m6-stockpile-visuals-20260916`, auf #153 aufbauend | Eigener Lager-Renderer/lesende Bestandsaufbereitung, Anschluss in Dorfvisuals und Stammespanel, getrennte Sprachschlüssel und gezielte Tests/Grafiknachweise | [PR #156](https://github.com/MajorDragonfly/voxelverse/pull/156), gestapelt auf #153. Implementiert: wachsende echte Lagerhaufen, getrennte reservierte Bauware und Mengen-/Frachtdetails. Zur Prüfung bereit: sechs gezielte Tests und zwei native Grafikprüfungen grün auf Head `e7d6ec7e612fc84d75586995dcd0815e61b653d9` / Tree `49017f484084545c50bcaf659f5e450d3c628a3a`. Save/Load, physische Rückgabe und A–B–A bestanden; sechs Bilder erzeugt, volle Lager und Kugelansicht visuell geprüft. [Nachweise](https://github.com/MajorDragonfly/voxelverse/actions/runs/35147645481). Noch nicht in main; abhängig von #153 und den Integrationsgates. Keine neue Wirtschaft, keine Speicherfelder; M4 und ARCH-27 unverändert. |


## M6-TRIBE-CAMERA – Folgeauftrag 17.09.2026

| Paket | Besitzer | Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| M6-TRIBE-CAMERA | Dieser Stammes-Spieltest-Chat; Folgeauftrag „Ok dann weiter“ | `e7d6ec7e612fc84d75586995dcd0815e61b653d9` aus #156 | `agent/m6-tribe-camera-20260917`, auf #156 aufbauend | Eigene Kameralogik, Anschluss im Stammescontroller/-panel und in vorhandenen Esc-Einstellungen; begrenzter Sichtfokus auf der Kugel, Übersetzungen und gezielte Tests | [PR #157](https://github.com/MajorDragonfly/voxelverse/pull/157), gestapelt auf #156, zur Prüfung bereit. Implementiert: kamerabezogenes WASD bis 128 m, Drehung/Neigung, weicher Zoom, Dorf-/Auswahlfokus, kompakte Ansicht-Auswahl und gespeicherte Esc-Steuerung. Zehn gezielte Tests und zwei native Grafiktests grün auf Head `84841dd9b7b4e09bb500c5de704883606ddc4934` / Tree `c74a4a1b7759aa05b4c5c610de0a8ad0396979c6`; sechs Bilder erzeugt, drei Kugelansichten visuell geprüft. Über 100 m Schwenk, Ursprungwechsel, Live-Laden, Bodenkollision und A–B–A bestanden. [Nachweise](https://github.com/MajorDragonfly/voxelverse/actions/runs/35182583231). Noch nicht in main; Integration nach #153/#156 und Pflichtgates. Bau-/Arbeitsgrenzen, Erkundung, M4 und ARCH-27 bleiben unabhängig. |


## M4-LIVING-CREATURES – direkter Überarbeitungsauftrag 17.09.2026

| Paket | Besitzer | Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| M4-LIVING-CREATURES | Neuer Kreaturenphasen-Chat; ausdrücklicher Nutzerauftrag zu KI, fremden Nestern und aktiven Gefährten | `176d088d34324de14952bc7506fe9763a22cf4b0` auf main | `agent/m4-living-creatures-20260917` · [PR #159](https://github.com/MajorDragonfly/voxelverse/pull/159) | Neuer KI-Aufsatz, Kolonie-/Nestdarstellung und Gefährtenverhalten; kleine Anschlüsse in `campaign_population.gd` und `home_companion.gd`, optionale Gesundheitsprüfung, Lokalisierung/Tests. Navigationsalgorithmus und zentrale Statusquelle unverändert. | Veröffentlicht: Kopf `41f805ce1f4d85d08c32c40364314e42cdbc6905`, Tree `9f81d5512a868c13333e084aae9ae7629e976d12`. **13/13 gezielte Tests bestanden**, einschließlich echter Kugelwelt, Speicherung und separatem Neustart. Vollständige PR-Prüfungen angefordert; noch kein Merge oder Windows-/Ziel-PC-Nachweis. M4-WILDLIFE-NAVIGATION / M4-GROUP-NAVIGATION bleiben separate Lieferungen; Integrationsanschlüsse stehen im PR. |


## M10-TRIBE-TUTORIAL – Folgeauftrag 17.09.2026

| Paket | Besitzer | Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| M10-TRIBE-TUTORIAL | Dieser Stammes-Spieltest-Chat; Folgeauftrag „Ok nächstes Paket“ | `84841dd9b7b4e09bb500c5de704883606ddc4934` aus #157 | `agent/m10-tribe-tutorial-20260917` / [PR #160](https://github.com/MajorDragonfly/voxelverse/pull/160), auf #157 aufbauend | Bestehender Onboarding-Fortschritt und Erste-Schritte-Hilfe, eigene Stammes-Lerntexte/Beobachtung, gezielte Ereignisanschlüsse im Stammescontroller und Kamerarig, kompakte Hilfszeile im Stammespanel, Lokalisierung und Prüfungen | [PR #160](https://github.com/MajorDragonfly/voxelverse/pull/160), gestapelt auf #157, **zur Prüfung bereit**. Drei Kapitel/elf Lernziele, kompakte Dorfhinweise und Esc → Erste Schritte; DE/EN, Fortsetzen und gemeinsame Speicherung mit v1/v2-Migration/Zukunftsschutz. **Acht gezielte Tests und der native Kugeltest grün; fünf Bilder visuell geprüft**, einschließlich 720p-Hilfe, Bauvorschau und 11/11-Abschluss. Head `7edf64e694dd149b5aa4fc526540164dc64703f6` / Tree `36b66ef33533cd9f31eb0544c81b45cd925b9ac3`; [Nachweise](https://github.com/MajorDragonfly/voxelverse/actions/runs/35187639852). Echte Lieferung/Versorgung/Bauarbeit, Schreibfehler, Kopien, Neustart und bestehende Dörfer geprüft. Noch nicht in main; Integration nach #153/#156/#157 und Pflichtgates. Keine Ziel-PC-FPS-/Exportabnahme. M4, ARCH-27 und zentrale Statusdateien bleiben bei ihren Besitzern. |


## DEV-GPT-TEAM – Rollen und GitHub-Übergaben 17.09.2026

| Paket | Besitzer | Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| DEV-GPT-TEAM | GPT-Team-Einrichtungschat; ausdrücklicher Nutzerauftrag zu allen Spezialistenrollen, Spieletest-Aufnahme und Ideen/Roadmap | main `176d088d34324de14952bc7506fe9763a22cf4b0` | `agent/gpt-team-20260917` | Neue `docs/gpt-team/`, ergänzende Issue-Formulare, Verweise in AGENTS/PROJECT_TRACKING | **Auf Lars’ ausdrücklichen Wunsch vom 17.09.2026 vorerst gestrichen.** #162 und #161 sind geschlossen; Rollen, Action-Schemata und GPT-Builder-Einrichtung werden nicht integriert. Historische Lieferung `a140dbfcacf94e451c85fae0684c12f6208b033f` bleibt nachvollziehbar. Bestehende Paket-/Skillhelfer und Fachaufträge bleiben erhalten. |


## Integration für den Spieltest – 17.09.2026

**Abgeschlossen und in main übernommen:** [PR #165](https://github.com/MajorDragonfly/voxelverse/pull/165), Merge `0e0a1cda0d645f872cecd42881b3f6e53b3ba34e`. Besitzer: Zusammenführungs-Chat, ausdrücklicher Nutzerauftrag „alle offenen … Änderungen zusammen für den nächsten Spieltest“.

Alle 18 festen Lieferungen #145–#160 sowie #163/#164 sind enthalten. Geprüfter Head `7fdd58919272ad354d4348777105a88dbe1b5b45`, unveränderte Ausgangsbasis `176d088d34324de14952bc7506fe9763a22cf4b0`. Der tatsächliche main-Merge hat denselben Tree `ed0027c85cb7e5a9ed2479adb5c4118e15d96554`; alle 18 unveränderten Quellköpfe sind Vorfahren dieses Commits. GitHub schloss 14 Quell-PRs automatisch; die vier gestapelten PRs #156/#157/#158/#160 sind nach bestätigter Übernahme ebenfalls geschlossen.

**25/25 Workflowgruppen und alle vier FULL-Pflichtgates bestanden:** [Godot – 236/236 Quelltests und Laufzeit](https://github.com/MajorDragonfly/voxelverse/actions/runs/35240381252), [Desktop – Linux und Windows, jeweils 39 Prüfungen](https://github.com/MajorDragonfly/voxelverse/actions/runs/35240381241), [Umgebungsdarstellung – beide Renderer](https://github.com/MajorDragonfly/voxelverse/actions/runs/35240381109) und [Projektstatus](https://github.com/MajorDragonfly/voxelverse/actions/runs/35240381298). Godot 4.6.3. Milch-/Eierketten, Laden/Neuladen, Jagd, Wiederherstellung blockierter Tierstandorte und die übrigen Integrationsanschlüsse sind bestanden. Bestehende Identitäten, Körperrevisionen, Kollisions- und Arbeitsbudgets bleiben erhalten. Details und frühere Fehlernachweise im PR. Übernahme per regulärem Merge mit erwarteter Head-SHA; native Auto-Merge ist deaktiviert, keine Änderung der Repository-Einstellungen.

**[Windows-Paket für Lars’ Spieltest](https://github.com/MajorDragonfly/voxelverse/actions/runs/35240381241/artifacts/10507610498)** — geprüft auf demselben Head und Tree; Artefakt-Prüfsumme mit erfolgreichem Uploadprotokoll abgeglichen, verfügbar bis 01.10.2026. Downloadarchiv und enthaltene Spiel-ZIP entpacken, dann `voxelverse.exe` starten. [Spieltest-Ablauf und feste Quellstände](https://github.com/MajorDragonfly/voxelverse/blob/0e0a1cda0d645f872cecd42881b3f6e53b3ba34e/docs/PLAYTEST_20260917.md).

**Custom-GPT-Team vorerst gestrichen:** #162 und #161 auf Lars’ Wunsch geschlossen; Rollen/Action-Schemata nicht integriert. Die zwei nur lokal gemeldeten M4-Navigationslieferungen `6d1a7d3942b6a45cb03623312ef54f60db13de13` und `a97248551df7161ac59dff75cf45cc5634d9c279` waren nicht auffindbar und sind nicht enthalten. PR #9 und fremde laufende Arbeit bleiben unberührt. Community bleibt offline, Sturm bleibt Vorschau; sichtbare Wasserströmung und weitere Balancearbeit bleiben offen. Ziel-PC-Leistung, Darstellung und Spielspaß werden beim persönlichen Spieltest abgenommen.


## PT17-05 – Stufenkamera, 20.09.2026

| Paket | Besitzer | Feste Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| PT17-05 / #171 | Spieltest-Folgechat vom 20.09.2026, Nutzerauftrag „setze das nächste arbeitspaket um vom letzten spieltest“ | `0e0a1cda0d645f872cecd42881b3f6e53b3ba34e` (aktuelles main beim Start) | `agent/pt17-05-step-camera-20260920` | Aktiver Kugelspieler und dessen Kamera, nötiger Stufenanschluss, eigener Regressionstest und bestehende Testregistry; keine Stammeskamera-/M4-Navigationsänderung | Lokal umgesetzt und geprüft auf `47d130e3dae2224155a5d63a64a1d089934a1bc4`; vier gezielte Tests und nativer Kamera-Vergleich bestanden. GitHub-Veröffentlichung durch automatische Freigabeprüfung blockiert; ausdrückliche Upload-Freigabe ausstehend. Kein PR, keine CI, keine Integration. Die Fortsetzung mit PT17-06 ändert diesen Status nicht. |

PT17-01 bleibt offen: dessen Windows-/Referenz-PC-Messung ist hier nicht verfügbar. Auswahl gemäß Prioritätsfolge aus #166; keine Freigabe unbekannter Fremdarbeit.


## PT17-02 – Lichtabstimmung, 20.09.2026

| Paket | Besitzer | Feste Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| PT17-02 / #168 | Spieltest-Folgechat vom 20.09.2026; Nutzer schließt das bereits bearbeitete PT17-05 ausdrücklich aus | `0e0a1cda0d645f872cecd42881b3f6e53b3ba34e` | `agent/pt17-02-light-balance-20260920` | Atmosphären-/Lichtdefaults, bestehender Regressionstest, reproduzierbarer Bildvergleich und Grafik-CI; keine Spieler-/Stufenkamera- oder Terrainänderung | Geliefert in [PR #183](https://github.com/MajorDragonfly/voxelverse/pull/183), Head `3327beb2b86c30711050a322c4b18a3085bd8a11`, Tree `f9ed3d0cc979e969257e63f4e3527256a110c323`. 3/3 Fachtests sowie beide nativen Grafikprüfungen mit 32 Vergleichsbildern auf bytegleichem Produktionscode grün; helle Flächen ohne Reinweiß-Clipping in der Testszene, Nacht pixelgleich, Zeichenaufrufe unverändert. Aktuelle CI prüft den verbesserten Aufnahmeweg und die Integration. Noch nicht in main; gemeinsames Lichtbild mit PT17-03/#184, Ziel-PC und PT17-01-Messung bleiben offen. #168 nicht schließen. |


## PT17-03 – Fernlandschaft und Übergänge, 20.09.2026

| Paket | Besitzer | Feste Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| PT17-03 / #169 | Spieltest-Folgechat 1edce6b; Nutzer schließt PT17-05 und PT17-02 aus | `0e0a1cda0d645f872cecd42881b3f6e53b3ba34e` | `agent/pt17-03-distant-transitions-20260920` · [PR #184](https://github.com/MajorDragonfly/voxelverse/pull/184) | Aktiver Kugelterrain-/Vegetationspfad, Voxeloberseitennormalen, eigene Übergabe-/Grafikprüfung; Lichtdefaults und Spielerkamera unverändert | Geliefert auf Head `0903215ddbd5f605a65894bcaa0b42d26884fc77`, Tree `92027758fead22e638252b6d92bb6c3450cf6b09`. Vier Fachtests plus erneuter Kampagnentest nach Shaderoptimierung bestanden; [beide Grafikvergleiche](https://github.com/MajorDragonfly/voxelverse/actions/runs/35515484515) grün, 32 Aufnahmen, Bildpaare gesichtet, Kollisionsflächen bytegleich. Vollständige Integrations-CI läuft separat. Gemeinsamer Look nach PT17-02 und Referenz-PC-Abnahme PT17-01 offen; #169 bleibt offen, kein Merge dieser Fachlieferung. |


## PT17-06 – Scankreis, 20.09.2026

| Paket | Besitzer | Feste Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| PT17-06 / #172 | Spieltest-Folgechat 78fcacc14b43, Folgeauftrag „nächstes“ | `0e0a1cda0d645f872cecd42881b3f6e53b3ba34e` | `agent/pt17-06-scan-circle-20260920` | Scan-Zielauswahl und Fortschritt, Scanretikel/HUD-Anschluss, Scan-Hilfetexte, zugehörige Tests/Registry und Paketnachweise | Lokal abgeschlossen: Liefercommit `5d1f0de5e79595c5c5e2b96921d1ce4313193706`, Tree `31d42d611c9ed1a33b1ffdf223c7fe0ad66bc408`; geprüfter Code `62a25759efd2aec6056dbc4a3a14350d8323daba`. 6/6 Fachtests und beide nativen OpenGL-Scantests grün, 131 Geometriekontrollen, sieben gesichtete Bilder. Branch-Upload durch automatische Freigabeprüfung abgelehnt: ausdrückliche GitHub-Veröffentlichung nicht durch „nächstes“ autorisiert. Kein PR, keine CI, kein Merge; Upload-Freigabe ausstehend. Standardrenderer-/Windows-/Ziel-PC-Abnahme offen; #172 bleibt offen. |


## PT17-14 – Esc-Menü und Einstellungen, 20.09.2026

| Paket | Besitzer | Feste Basis | Branch | Schreibbereiche | Status |
| --- | --- | --- | --- | --- | --- |
| PT17-14 / #180 | Spieltest-Folgechat 0d3e17b8b129; Folgeauftrag „nächstes“, PT17-06 ausdrücklich bei anderem Chat | `0e0a1cda0d645f872cecd42881b3f6e53b3ba34e` | `agent/pt17-14-pause-menu-20260920` | Bestehender Session-/Einstellungsmenü-Host, nötiger Pauseanschluss im Stammespanel, Pausenmenü und Rücknavigation, eigene Menü-Sprachschlüssel, gezielte Tests und Paketnachweise; Audio nur über bestehende Einstellungsseite | Geliefert in [PR #186](https://github.com/MajorDragonfly/voxelverse/pull/186), Head `61473315b626bb877452e04b533fd9852d2b1f75`, Tree `f1221a528c7e7a0ae77799c34f9582a7f09f9dc8`. 7 unterschiedliche Fachtests grün; nach abschließender Reise-Übersetzung erneut 499 Menükontrollen und 40 Sprachkontrollen bestanden. Native [Menüprüfung](https://github.com/MajorDragonfly/voxelverse/actions/runs/35529874608) mit 283 Kontrollen/12 tatsächlichen 720p-Aufnahmen und [beide Grafik-Renderer](https://github.com/MajorDragonfly/voxelverse/actions/runs/35529874675) auf `cb6828e` grün; repräsentative Bilder gesichtet. Danach nur Reise-Sprachschlüssel/-Aufrufe und strengere Test-Abschlussprüfung geändert; 21 Runner- und 13 Export-Werkzeugtests grün. Aktuelle Bild-/Integrations-CI läuft erneut. Audio nutzt die bestehende PT17-15-API; Audiodateien unverändert, Fokusvertrag kompatibel. Noch nicht in main; gemeinsame PT17-15- und Windows-Sicht-/Ziel-PC-Abnahme offen, #180 bleibt offen. |


## PT17-15 – Audioeinstellungen, 20.09.2026

| Paket | Besitzer | Feste Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| PT17-15 / #181 | Spieltest-Folgechat 1edce6b; Nutzer schließt PT17-06 und PT17-14 ausdrücklich aus | `0e0a1cda0d645f872cecd42881b3f6e53b3ba34e` | `agent/pt17-15-audio-settings-20260920` · [PR #185](https://github.com/MajorDragonfly/voxelverse/pull/185) | `audio/ui/audio_settings.gd`, gezielte Einstellungs-/Hörprobenanschlüsse im AudioManager, eigene Audio-Sprachschlüssel, Tests und Paketnachweise | Veröffentlicht auf Head `e2cdc45656acebdeec43498aee94721d1b2c5dfb`, Tree `1aff0755f5a64d5e3b30a9d41403e698880fb6e9`. Fünf Fachtests plus korrigierte Größenprüfung grün; [native Audio-/GUI-Prüfung](https://github.com/MajorDragonfly/voxelverse/actions/runs/35528560736) mit 309 Kontrollen und 12 Aufnahmen in tatsächlich 800×600/1280×720/1920×1080, DE/EN bei 150 %, bestanden und repräsentative Bilder gesichtet. Ausgangssignal/Neustart und separate Audio-CI grün. Vollständige Integrationsgates noch ausstehend; kein Merge, #181 bleibt offen. Übersetzte Audioseite, fünf Lautstärkebusse, pro Kategorie Hörprobe, Stumm/Reset, Speicherung und Fokus/Rückkehr. PT17-14 besitzt unverändert den Session-/Esc-/Einstellungsmenü-Host; dessen bestehende Audio-API bleibt kompatibel. Kein Musikproduktions-/Musikdirektorumbau; gemeinsame Menüabnahme nach PT17-14 bleibt eigener Integrationsschritt. |


## PT17-11 – Entwicklungsbuch, 29.09.2026

| Paket | Besitzer | Feste Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| PT17-11 / #177 | Chat „setze bitte das nächste voxelverse projekt um“ vom 29.09.2026 | `0e0a1cda0d645f872cecd42881b3f6e53b3ba34e` | `agent/pt17-11-development-book-20260929` | `ui/development_path_panel.gd`, gezielte Entwicklungsbuchtests und DE/EN-Katalog; kein HUD-, Pause-Menü- oder Fortschrittsspeicher-Umbau | [PR #187](https://github.com/MajorDragonfly/voxelverse/pull/187), Head `1200e37a945bf7a91b1f125ca2cc1680fc63d625`, Tree `1ae5af0245561ecd2e0926eeaa8c696c2fcf3bcf`; drei Fachtests und [grafische UI-CI](https://github.com/MajorDragonfly/voxelverse/actions/runs/36532645735) grün; 18 Bilder erzeugt, 720p/150 % DE/EN und 1080p/100 % gesichtet. Vier vollständige Gates und Ziel-PC-Abnahme offen; nicht in main. |


## PT17-13 – Stammeskamera und Minimap, 29.09.2026

| Paket | Besitzer | Feste Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| PT17-13 / #179 | Chat „nächstes Voxelverse-Paket; PT17-11/-12 belegt“ vom 29.09.2026 | `0e0a1cda0d645f872cecd42881b3f6e53b3ba34e` | `agent/pt17-13-tribe-camera-minimap-20260929` | `world/tribe/tribe_camera.gd`, `core/input_preferences.gd`, `ui/frontend/tribe_camera_settings.gd`, `ui/minimap/minimap_canvas.gd` und enger Kartenanschluss in `ui/minimap/minimap_hud.gd`; eigene Kameraprüfungen und Sprachschlüssel. PT17-12 besitzt das übrige HUD/Stammespanel. | Geliefert in [PR #189](https://github.com/MajorDragonfly/voxelverse/pull/189), aktueller Head `ed68295fce162e2495920edd61afcf38717bf5e0`, Tree `feb4bc768995535b1f1c9a6c385d12bc9b6d251d`. Vier gezielte Godot-Tests grün, 64 m in rund 2,0 s Simulationszeit; native Kamera-/Geländeprüfung auf aktuellem Tree [grün](https://github.com/MajorDragonfly/voxelverse/actions/runs/36535453815) mit sieben Aufnahmen; vier Pflichtgates/Exporte noch ausstehend. Noch kein Merge oder Ziel-PC-Abnahme; #179 bleibt offen. |


## PT17-12 – HUD, 29.09.2026

| Paket | Besitzer | Feste Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| PT17-12 / #178 | Folgechat „bitte das nächste voxelverse paket umsetzen“, PT17-11 ausdrücklich anderweitig in Arbeit | `0e0a1cda0d645f872cecd42881b3f6e53b3ba34e` | `agent/pt17-12-hud-20260929` | `ui/progression_hud.gd`, `ui/tribe/tribe_panel.gd`, gezielte HUD-/Stammestests; Entwicklungsbuch und Sprachkatalog von PT17-11 unberührt | Geliefert in [PR #188](https://github.com/MajorDragonfly/voxelverse/pull/188), Head `ea1a77b8cbac0c94fddf6e3e88e8387e92c465e6`, Tree `1e807e1919ebbf0500d7fb09f4073f35b7b942ba`. Vier gezielte Godot-Fachtests grün, DE/EN bei 100/125/150 % und 1920×1080/1280×720/800×600 geprüft. Draft; native Sichtprüfung, Integrationsgates, Windows-/Ziel-PC-Abnahme offen. Kein Merge, #178 offen. |


## PT17-08 – Tierzustände und Emotionszeichen, 29.09.2026

| Paket | Besitzer | Feste Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| PT17-08 / #174 | Folgechat „ok nächstes paket“ vom 29.09.2026; PT17-11/-12/-13 bereits anderweitig belegt oder geliefert | `0e0a1cda0d645f872cecd42881b3f6e53b3ba34e` | `agent/pt17-08-creature-expressions-20260929` | `creatures/ai/wildlife_brain.gd`, eigener Emotionszeichen-Helfer, gezielte Kreaturen-/KI-Tests; kein Entwicklungsbuch, Stammes-HUD oder Stammeskamera-Anschluss | Geliefert in [PR #190](https://github.com/MajorDragonfly/voxelverse/pull/190), Head `8c877b21e3c58f92f2392471a1a6b92153559aed`, Tree `ac2ae320820d300027cc8bb864d8f74c6a6f8dfd`. Vier gezielte Godot-Tests und DE/EN-Katalog grün. Draft: native Symbol-/Terrain-Sichtprüfung und Integrationsgates offen; #174 bleibt offen. PT17-09/-10 auf denselben Ausdrucksanschluss abstimmen. |


## PT17-09 – Befreundung, 29.09.2026

| Paket | Besitzer | Feste Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| PT17-09 / #175 | Folgechat „ok nächstes“ vom 29.09.2026 | `0e0a1cda0d645f872cecd42881b3f6e53b3ba34e` | `agent/pt17-09-befriending-20260929` | `creatures/behavior/creature_social_component.gd`, `creatures/behavior/player_behavior_controller.gd`, enge Begegnungs-/Grafiktests und Spielanleitung; PT17-08-Emotionszeichen bleiben beim Nachbarpaket | [PR #191](https://github.com/MajorDragonfly/voxelverse/pull/191), Head `d5b44aa898e68dd0e48046cf063320606e19ed3f`, Tree `f905f785f3e3d590879155abc6db1e4ef61273fa`. Sechs gezielte Godot-Fach-/Verbrauchertests und [grafische PR-CI](https://github.com/MajorDragonfly/voxelverse/actions/runs/36536759430) grün; sechs Sozialspielbilder erzeugt, Zwischenstand/Abschluss/Ablehnung gesichtet. Desktop-Export grün; große Godot-Suite noch laufend. Draft: PT17-08-Anschluss und Ziel-PC-Abnahme offen; #175 bleibt offen. |


## PT17-07 – Nestentdeckung, 29.09.2026

| Paket | Besitzer | Feste Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| PT17-07 / #173 | Folgechat „nächstes paket“ vom 29.09.2026 | `0e0a1cda0d645f872cecd42881b3f6e53b3ba34e` | `agent/pt17-07-nest-discovery-20260929` | Fremde Nestobjekte, Scanziel und Scanfortschritt, persistente Nestentdeckung, gezielte Nestlabels, eigene Tests und Sprachschlüssel; PT17-06-Scankreis beim Integrationsschritt beachten | Geliefert in [PR #192](https://github.com/MajorDragonfly/voxelverse/pull/192), Head `1d2d4969ff3e3145c02437836b6189a009560029`, Tree `fcd6d1c9b6329e46bd16407d603698c7fa5aa22c`. Vier gezielte Godot-Fachtests und Quellverträge auf stabilem Tree grün; Draft wegen PT17-06-Scankreis-Anschluss, nativer Sichtprüfung und vier Integrationsgates. Kein Merge, #173 offen. |


## PT17-04 – Bodenmaterialien, 29.09.2026

| Paket | Besitzer | Feste Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| PT17-04 / #170 | Folgechat „nächstes“ vom 29.09.2026 | `0e0a1cda0d645f872cecd42881b3f6e53b3ba34e` | `agent/pt17-04-ground-materials-20260929` | Bestehende Terrainmaterial-/Shaderdetails und enger Grafikvergleich; PT17-02-Licht und PT17-03-Geometrie-/Übergangspfade bleiben beim jeweiligen Besitzer | Geliefert in [PR #193](https://github.com/MajorDragonfly/voxelverse/pull/193), Head `51a176476f7c33477b4eadf9a6723d0ae4b12ea7`, Tree `9323c80adf1ac4779789442a5d49ba349421280e`. Zwei Kugeloberflächen-Fachtests und Import grün; [nativer 5-Biome-/3-Distanzen-Vergleich](https://github.com/MajorDragonfly/voxelverse/actions/runs/36539782231) in Forward+ und OpenGL grün, je 30 Bilder gesichtet, Draw-Calls pro Paar gleich; [Renderzeit-Nachtrag auf aktuellem Head](https://github.com/MajorDragonfly/voxelverse/actions/runs/36540190324) in beiden Renderern grün, Forward+ Softwarevergleich 36,6→38,7 ms im Mittel der 15 Einzelbilder. Desktop, Umgebung und Dashboard grün; großes Godot-Gate läuft. Draft; gemeinsamer Look nach PT17-02/-03, Windows und Ziel-PC offen. Kein Merge, #170 offen. |


## WEATHER-05 – Wettervorhersage, 29.09.2026

| Paket | Besitzer | Feste Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| WEATHER-05-FORECAST-UI | Folgechat „nächstes“ vom 29.09.2026 | `0e0a1cda0d645f872cecd42881b3f6e53b3ba34e` | `agent/weather-05-forecast-ui-20260929` | Kompakte Wetterprognose-/Warnanzeige, zugehörige DE/EN-Texte und gezielte UI-/Wettertests; vorhandener Wetterbesitzer und Simulator bleiben beim bestehenden Paket | [PR #195](https://github.com/MajorDragonfly/voxelverse/pull/195), Head `3eb3084bb1b3040c04c534160e2d34291f51a324`, Tree `e0a5ea27e948f38f0162d374c406446448ecd2a8`. Fünf gezielte Wetter-/UI-/Sprachtests und Quellverträge grün; [grafische CI](https://github.com/MajorDragonfly/voxelverse/actions/runs/36543124346) OpenGL mit 10/10 Bildern grün, DE 800×600 auf aktuellem Tree gesichtet. Draft: Forward+ und vollständige Integrationsgates in der Runner-Warteschlange, Ziel-PC-Sichtung offen; kein Merge. |


## PT17-10 – Kreaturenanimationen, 29.09.2026

| Paket | Besitzer | Feste Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| PT17-10 / #176 | Folgechat „nächstes“ vom 29.09.2026 | `0e0a1cda0d645f872cecd42881b3f6e53b3ba34e` | `agent/pt17-10-creature-animation-20260929` · [PR #194](https://github.com/MajorDragonfly/voxelverse/pull/194) | Kreaturen-Emotionsmodell/-Treiber, Laufzeitpose und Artikulation, gezielte Animationstests und Bild-/Zeitvergleich; PT17-08/-09 bleiben Eigentümer ihrer Signalverträge | Draft auf Head `9c6ef686543ce6150311dd51a6bdab0c39fb83cd`, Tree `7363a31b75de53da036118eaa769911b1cce72a2`: vier Fach-/Verbrauchertests und Import auf stabilem Tree grün; [native Film-/Framekosten-CI](https://github.com/MajorDragonfly/voxelverse/actions/runs/36541956759) in Forward+/OpenGL grün (je 120 Bilder, Film und Standbilder gesichtet; Software-Median OpenGL 63,8→65,4 ms, Forward+ 90,6→90,7 ms, Draw-Calls unverändert). Desktop-/Umgebung-/Dashboard-Gates grün, Godot-Gate läuft. Gemeinsame Abnahme nach PT17-08/-09 und Ziel-PC offen; kein Merge, #176 offen. |

## PT17-16 – Welt- und Dorfbewegung, 29.09.2026

| Paket | Besitzer | Feste Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| PT17-16 / #182 | Folgechat „nächstes“ vom 29.09.2026; PT17-01 braucht Ziel-PC-Messung, PT17-10 bleibt beim anderen Chat | `0e0a1cda0d645f872cecd42881b3f6e53b3ba34e` | `agent/pt17-16-world-motion-20260929` | Begrenzte Bewegung in `world/visuals/scenery/` und tatsächliche Dorfaktivität in `world/tribe/village_visuals.gd`, passende gezielte Tests und Bild-/Profilvergleich; keine Kreaturenpose, kein Terrainmaterial-/Lichtumbau | Geliefert in [PR #196](https://github.com/MajorDragonfly/voxelverse/pull/196), Head `049b32a043d82956282c587bcbefb01da5e8d74a`, Tree `0f568d7819b52950aadc31be504332753c8da37c`. Vegetations-, Grafik-, Wetter- und echter Dorfwelttest grün; nativer Wind-/Arbeitsbildvergleich in Forward+ und OpenGL grün ([CI](https://github.com/MajorDragonfly/voxelverse/actions/runs/36543013299)); Software-Framezeiten im PR. Draft; PT17-01/-03/-10-Anschluss, vier Integrationsgates und Ziel-PC-Abnahme offen. #182 bleibt offen. |


## PT17-01 – Bewegungsruckler, 29.09.2026

| Paket | Besitzer | Feste Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| PT17-01 / #167 | Folgechat „nächstes“ vom 29.09.2026; Diagnose und begrenzter Codeanteil, Referenz-PC-Abnahme bleibt offen | `0e0a1cda0d645f872cecd42881b3f6e53b3ba34e` | `agent/pt17-01-motion-stutter-20260929` · [Draft-PR #202](https://github.com/MajorDragonfly/voxelverse/pull/202) | Routen-/Profilerwerkzeuge, `procedural_wildlife_v7.gd`, unveränderte Meshgeometrie in `creature_sculpt_surface.gd`, Populationsphasen-Diagnose, Test/Registry; PT17-10-Posenlogik unberührt | Veröffentlicht: Head `7c6c747c45f5f1b9ef91e36c9486b0267ceb5509`, Tree `170ce45a3943a0869c02685dd736afb697545e96` (lokal geprüfter Tree identisch). Echte 15-s-Hin-/Rückroute mit Replay: doppelter Körperbau beim Tier-Spawn beseitigt; Actor-Ready-Maximum erster/geladener Zyklus 215,7→182,5 / 176,9→99,9 ms, geladener Hinweg p99 204,2→134,8 ms und >100-ms-Frames 13→10. Erster Hinweg p95 47,6→54,6 ms und >100-ms-Frames 20→24, daher keine allgemeine Entwarnung. Sechs gezielte Godot- und sieben Tooltests grün; 13 Workflows grün, Godot-Vollgate rot wegen einer `RefCounted`-Leak-Warnung nach erreichtem `SPHERICAL_GAMEPLAY_PASSED` in `spherical_gameplay_test`. Erstmalige Regionsgenerierung/Nester, Integration mit PT17-10 und Ziel-PC-Vorher/Nachher samt 10-Minuten-Lauf offen. #167 offen, kein Merge. |


## WATER-FLOW-VISUAL – Sichtbare Wasserströmung, 29.09.2026

| Paket | Besitzer | Feste Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| WATER-FLOW-VISUAL (Folgepunkt zu #182) | Folgechat „nächstes“ vom 29.09.2026 nach PT17-16; Ziel-PC-Messung PT17-01 bleibt separat | `0e0a1cda0d645f872cecd42881b3f6e53b3ba34e` | `agent/water-flow-visual-20260929` | Aktiver Kugelwasserpfad `world/surface/visuals/living_water.gdshader`, Datenanreicherung `living_water_depth.gd`/`world/planet_lab/planet_mesh_batch.gd`, gezielte Wasser-/Renderprüfungen. Keine Hydrologie, Uferhöhe, Kollisionsfläche, Vegetations- oder Dorfbewegung aus PT17-16. | Geliefert in [Draft-PR #197](https://github.com/MajorDragonfly/voxelverse/pull/197), Head `14ef15c316f1a886a723d8ae49d939c3541f42ba`, Tree `fed342acf4d9f5f801de5c9c3123fe59da459bfb`. Drei gezielte Godot-Tests und Quellverträge grün; [nativer Meeres-/Seen-/Bewegungs-/Pausenvergleich](https://github.com/MajorDragonfly/voxelverse/actions/runs/36546188737) in Forward+ und OpenGL grün, Bilder gesichtet, kleine Software-Framezeitprobe im PR. PT17-16-Anschluss, Integrationsgates und Ziel-PC-Abnahme offen. |


## PT17 – gemeinsame Integrationsvorbereitung, 29.09.2026

| Paket | Besitzer | Feste Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| PT17-INTEGRATION-PREVIEW | Dieser Weiterlauf übernimmt die gemeinsame PT17-Integrationsvorschau; keine parallele Chat-Arbeit laut Lars | `0e0a1cda0d645f872cecd42881b3f6e53b3ba34e` auf main | `agent/pt17-integration-preview-20260929` · [Draft-PR #199](https://github.com/MajorDragonfly/voxelverse/pull/199) | Gemeinsamer Konfliktabgleich der veröffentlichten PT17-/Wetter-/Wasser-PRs, Integrationsprüfungen, befristeter Windows-Kandidat; Fachbranches unverändert, kein main-Merge vor Abhängigkeiten/Gates | 19 veröffentlichte Fach-PRs einschließlich PT17-01/#202 sowie M6 #198/#200/#201 vereint; Head `01a8dd03b92b9c3182497870c2221c74d66769c9`, Tree `5280b30f6161027c63fff98bd8264cbdb68265d2` (lokal geprüft identisch). Direkte Integrationskorrekturen und Regressionstests grün; zusätzliche sieben M6-Speicher-/Auftrags-/Lager-/Hüttenfälle sowie Import und Quellintegrität auf dem neuen Tree grün; Plan 245/245. Vollständige CI auf dem veröffentlichten Head: 28/33 Workflows grün, fünf lange Läufe ausstehend (29.09., ca. 11:00 UTC). Eigenständige PT17-01-CI scheiterte an Godot-`RefCounted`-Leak beim Beenden nach Gameplay-Erfolgsmarker; gezielter 492-s-`spherical_gameplay_test` auf dem gemeinsamen Tree bestand lokal ohne Leak und mit stabiler Quellintegrität. OpenGL-Baseline-Leak aus altem Preview ebenfalls zu prüfen. PT17-05/#171 und PT17-06/#172 nur lokal gemeldet und nicht enthalten. Vier Gates, relevante Fach-/Grafikprüfungen, kombinierte Dorf-Sichtprüfung und Windows-/Ziel-PC-Abnahme offen; Draft, kein Merge nach main. |


## M6-PLANET-PRESENTATION / Bodenhaftung – 29.09.2026

| Paket | Besitzer | Feste Basis | Branch | Schreibbereiche | Status |
|---|---|---|---|---|---|
| M6-PLANET-PRESENTATION-GROUNDING | Dieser Folgechat „ok nächstes“ nach PR #198; begrenzter Bodenhaftungsfehler im Kugeldorf | `0e0a1cda0d645f872cecd42881b3f6e53b3ba34e` | `agent/m6-planet-stockpile-ground-20260929` · [Entwurf PR #200](https://github.com/MajorDragonfly/voxelverse/pull/200) | `world/tribe/village_stockpiles.gd`, eigener Regressionstest, Prüfregister/Stockpile-Workflow und Nachweis; PT17-16-`village_visuals.gd` sowie PT17-13-Kamera bleiben beim jeweiligen Besitzer | Nachgeladener Bodenkollider wird für bisher schwebende Lagerflächen begrenzt nachgeprüft, danach endet das Polling. Reproduktion auf der Basis rot, danach grün; Lager-, Kugelwelt-, Import- und Quelltests grün. Vollständige P2-Dorfansicht mit Perspektiven/Labels/LOD, native Bildprüfung, Integrationsgates und Ziel-PC-Abnahme bleiben offen; Draft, kein Merge. |
| M6-PLANET-PRESENTATION-LABELS | Dieser Folgechat „nächstes“ nach PR #200; unabhängiger Beschriftungsanteil | `0e0a1cda0d645f872cecd42881b3f6e53b3ba34e` | `agent/m6-planet-shelter-labels-20260929` · [Entwurf PR #201](https://github.com/MajorDragonfly/voxelverse/pull/201) | `world/tribe/village_shelters.gd`, eigener Nah/Fern/Nah-Test, Prüfregister und Nachweis; PT17-16-Dorfvisuals, PT17-13-Kamera und #200-Lagerflächen bleiben bei ihren Besitzern | Ferne permanente Hütten-/Zeltbeschriftungen ab 70 m ausgeblendet, unter 60 m wieder sichtbar; 0,25-s-Abfrage nur bei vorhandenen Gebäuden. Regression auf Basis rot, danach grün; Wohngebäude-/Kollisions-Recovery und Import/Quellverträge grün. Gemeinsame P2-Sichtprüfung, Testregister-Zusammenführung mit #200, Integrationsgates und Ziel-PC-Abnahme offen; Draft, kein Merge. |
