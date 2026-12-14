# Begegnungen auf der Kugelwelt

Stand des Spielcodes auf GitHub `cc150648a7ee8e762ab10f083f15528ab2f89a3f`, lokal `3a60a9411501b4deaeda40404873752389198d7a`, gemeinsamer Tree `91b254e275e85eed72243311a721714d5741df35`. Engine 4.6.3.stable.official.7d41c59c4, Linux x86_64, isolierte Testdaten und sauberer Checkout. Die Eingabe erfolgt in der regulären Kugelkampagne mit Seed 15838 auf einer Kopie des lokalen Testspielstands. Die Hilfsprogramme im Archiv sind Prüfwerkzeuge außerhalb des Spiels. Zum Ausführen liest world.gd jeweils das gewählte Skript als world_probe.gd aus PROBE_DIR.

## Spielprüfung

1. Der Lauf ohne Grafik in aimtrace prüft die Annäherung an dasselbe Tier aus dem ersten Fehlversuch. Dazu wird nur der Spieler etwa acht Meter vor einem natürlich geladenen Pflanzenfresser platziert. Es folgen Aufmerken, Pause, Fortsetzen, Lauf per move_forward, Kameraziel und erster Kontakt.
2. gamekey.log und key_probe.gd zeigen die Wiederholung im X11-Fenster mit OpenGL über Mesa llvmpipe bei festem Zeitschritt und gezielt angeforderten Bildern. Das Spiel hat den Kamerafokus, die Sicht und die Eingabe selbst geprüft. Bei 5,52 Metern wird ein Tastendruck über Input.parse_input_event ausgelöst. Die Aufnahmen [vor F](focus.png) und [nach F](friend.png) zeigen 0 und 35 Prozent Vertrauen. Diese Bilder dienen der Funktionsprüfung. Bei flacher Kameraposition kann die eigene Figur das anvisierte Tier teilweise verdecken.
3. Ein neuer Prozess lädt dieselben Testdaten. In reload.log liefern sowohl ProgressionService als auch das wieder geladene Tier `object_853e566c0f5d45a46084d25810161efe` 35 Vertrauen. Das Tier ruht ohne laufendes Annäherungsfenster.

Der Ordner diagnosis auf der Ebene darüber zeigt die Eingrenzung des ursprünglichen Fehlers einschließlich eines absichtlich gegen den alten Auswahlcode ausgeführten Regressionstests. Der visuelle Vorher-Nachher-Vergleich im übergeordneten Archiv bezieht sich auf den vorhergehenden Stand `4b0d7bbe67393ab4e6fb7db9f9db3e48e8e7a56c`. Seitdem änderten sich nur Zielauswahl und Tests.

## Befehle des lokalen Runners

```sh
python3 tools/validate_godot.py --skip-main --skip-import --tests wildlife_vigilance_test creature_behavior_gameplay_test living_creature_ai_test creature_expression_test wildlife_ai_test creature_animation_continuity_test wildlife_hunting_test wildlife_social_play_test wildlife_foraging_test wildlife_drinking_test r32_10_state_signs_test r32_11_friendship_test living_creatures_world_test
python3 tools/validate_godot.py --skip-main --skip-import --tests creature_scan_test creature_part_articulation_test gameplay_acceptance_test player_recovery_test
```

Die Ergebnisse der beiden Läufe stehen in aimfinal/results.json und aimplayer/results.json. Das vollständige Programm für die Integration steht in latest_plan. Die lokalen Prüfungen umfassen keine Windows- oder Leistungsmessung.
