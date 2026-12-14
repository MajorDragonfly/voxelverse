# CREATURE-STUDIO-02 · Direkter Kreaturenbau

[Auftrag](https://github.com/MajorDragonfly/voxelverse/issues/137#issuecomment-7706111084) · feature/kreaturenbau-direkt-20261214

## Geprüfter Quellstand

- Basis und Vergleichsbilder stammen von `33d14ea0a42d06595612049634614a102e4e45a2`.
- GitHub `a817e29a100082211adaba31ef918dc01221dcaf` und lokal `04e17961eca72b8e3b18c4b96d90f7d74abad743` enthalten denselben Tree `021280b4e8c10454b17eecc4dbbd0c77681e6951`. Der Vergleich mit dem nach der Veröffentlichung zurückgelesenen Git-Stand ergab keine Dateidifferenz. Alle vier finalen Laufprotokolle weisen denselben sauberen Stand aus.
- Der vorherige Messstand auf GitHub `2f56912531ee9d5c3a69dbb4cabb7af2eb5267c7` entspricht lokal `1126c1fb1ad99bd7e8bd37e18a5ab43a200784e8` mit Tree `184d310d7a706df01b419b46fe385de56bf555a5`. Der einzige nachfolgende Unterschied betrifft Tiefe und Drehung der Augen des neuen Startentwurfs und einen Kommentar. Die älteren Ordner bodycheck, editorcheck und worldcheck dokumentieren diese Vorstufe einschließlich der zusätzlichen Start-, Shutdown- und Streamingtests.
- Godot 4.6.3.stable.official.7d41c59c4, Linux, isolierte Nutzerdaten. Vor dem Test wurde das Projekt in der jeweiligen Arbeitskopie importiert. Die Bilder stammen aus der laufenden Editor-Szene mit GL Compatibility und Mesa llvmpipe über X11. Der Softwaretreiber unterstützt keinen V-Sync. Der Referenz-PC, Forward+ und der Windows-Export bleiben gesonderte Abnahmen.

## Neu und vorher

| Modus | Bisher | Jetzt |
| --- | --- | --- |
| Formen | [Start](before/start.png) | [Fenn](finalshots/start.png) |
| Teile | [Auswahl](before/parts.png) | [Kategorien, Filter und Werkzeuge](finalshots/parts.png) |
| Farbe | [Langhals](before/paint.png) | [Farbpaletten und Hauttyp](finalshots/paint.png) |
| Testen | [Laufprobe](before/test.png) | [Laufprobe](finalshots/test.png) |

Die Vergleiche zeigen denselben Einstieg mit einem neuen Spielstand und dieselben Aktionen bei 1600 × 900. Pro Aufnahme lief der Editor einige Bilder lang, damit die sichtbaren Vorschauen fertig waren. Zusätzlich wurden [Profil](finalshots/profile.png) und [aufrechte Haltung](finalshots/upright.png) bei 1280 × 720 geprüft. Die 13 Ansichten unter [verifiedStudio](verifiedStudio) enthalten auch Gelenke, Teilspiegelung, Schuppen, Fell, Treppe und Steigung. Alle 13 Bild-Hashes stimmen mit [review.json](verifiedStudio/review.json) überein.

## 38 bestandene Tests am finalen Tree

Die ersten beiden Gruppen decken zusammen alle 27 registrierten Fälle aus `creature_body` ohne Doppelung ab. Geprüft wurden insbesondere Ziehen auf der Haut, minimale Mausbewegungen, gespiegelte Drehungen, Esc nach Undo mit erhaltener Wiederholung, zusammengefasste Mausradbewegungen, endgültige Auflösung nach Freigabe, alte Entwürfe, Speichern und Rückkehr in die Welt.

- [verifiedA mit 12 Tests](verifiedA/results.json)
- [verifiedB mit 15 Tests](verifiedB/results.json)
- [verifiedEditor mit 7 Tests](verifiedEditor/results.json)
- [verifiedGame mit 4 Tests](verifiedGame/results.json)

```bash
python3 tools/validate_godot.py --godot "$GODOT" --output ../verifiedA --skip-main --skip-import --tests creature_mouth_refresh_test creature_animal_feet_test creature_animation_continuity_test creature_body_contract_test creature_body_fit_test creature_builder_v7_test creature_editor_v7_runtime_test creature_eye_expression_test creature_foot_provider_test creature_hand_provider_test creature_joint_studio_test creature_mouth_provider_test
python3 tools/validate_godot.py --godot "$GODOT" --output ../verifiedB --skip-main --skip-import --tests creature_ear_family_test creature_fin_family_test creature_ornament_families_test creature_part_articulation_test creature_part_revisions_test creature_parts_studio_test creature_seat_fit_test creature_snout_family_test creature_studio_test creature_tail_family_test creature_trunk_provider_test creature_v5_smoke_test creature_wing_family_test int30_creature_appearance_test runtime_geometry_batch_test
python3 tools/validate_godot.py --godot "$GODOT" --output ../verifiedEditor --skip-main --skip-import --tests editor_localization_test creature_design_library_test creature_library_ui_test creature_library_favorites_test blueprint_contract_test discovery_journal_test modular_assembly_framework_test
python3 tools/validate_godot.py --godot "$GODOT" --output ../verifiedGame --skip-main --skip-import --tests creature_expedition_world_test spherical_creature_test creature_expression_test creature_behavior_gameplay_test
python3 tools/review_creature_studio.py --godot "$GODOT" --output ../verifiedStudio
python3 tools/localization/catalog.py --check
python3 tools/check_project_hygiene.py
python3 tools/work_packet.py check
git diff --check 33d14ea0a42d06595612049634614a102e4e45a2
```

[Änderungsplan](selection-final.txt) mit 325 Tests und Einstieg ist die Auswahlinformation für die vollständige Integration. Das lokale Ergebnis gilt für den beschriebenen Umfang.

## Reaktionszeiten im Editor

Die sechs unabhängigen Starts (ref1/new1 bis ref3/new3, in dieser Reihenfolge abwechselnd) verwenden [denselben Messablauf](bench_same.gd.txt) in der echten Editor-Szene, dieselbe neutrale Basis `create_default()` mit denselben Ankern, ohne Bildausgabe. Die Messung fand am obigen Messstand vor der abschließenden Augenanpassung von Fenn statt. Bei jeder Aktion bilden 15 Änderungen pro Start und drei Starts pro Variante den Median über 45 Werte. Die Zeit beim Loslassen ist ein eigener Median aus drei Werten. [Rohdatenübersicht](timings.json).

| Editoraktion | Bisher pro Eingabe | Jetzt pro Eingabe | Jetzt beim Loslassen |
| --- | ---: | ---: | ---: |
| Breite eines Körperpunkts ändern | 41,502 ms | 7,107 ms | 48,332 ms |
| Ein Teil drehen | 44,345 ms | 0,374 ms | 10,901 ms |
| Zwischen Auge und Maul wechseln | 33,056 ms | 5,028 ms | entfällt |

Beim Wechsel werden sichtbare Karten später aufgebaut. Die Zeit zum Anzeigen aller Miniaturen wurde nicht gemessen. Die Messwerte erlauben keine Aussage über FPS. Erhalten bleiben die vollständige Geometrie im Spiel, vorhandene Freischaltungen und gespeicherte Bauteile. Die niedrigere Auflösung greift nur bei der Arbeit am Modell und in den kleinen Maulkarten.
