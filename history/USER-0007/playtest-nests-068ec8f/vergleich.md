# Wildnester beim Vorbeilaufen

In beiden Aufnahmen steht die Figur an derselben Stelle, 4,7 Meter vom gespeicherten Nest entfernt. Schau rechts neben den Baum zu den beiden orange gestreiften Tieren. Die Aufnahmen kommen direkt aus dem Spiel. Die Tiere können sich zwischen den Läufen unterschiedlich bewegen.

| Vorher | Mit der Änderung |
| --- | --- |
| [![Tiere auf leerer Wiese](vorher.png)](vorher.png) | [![Wildnest bei den Tieren](nachher.png)](nachher.png) |

### Was der Vergleich zeigt

In der früheren Fassung blieb dieser Standort im Kameratest leer. Jetzt war das Modell in diesem Lauf schon in 51,5 Metern Entfernung da. Auch bei der 180°-Drehung blieb es sichtbar. Dasselbe Nest war im geraden Messlauf früher erst nach dem Passieren zu sehen. Dort wurde es mit der Änderung aus 54,9 Metern Entfernung sichtbar.

| Messung | Vorher | Mit der Änderung |
| --- | ---: | ---: |
| Wildnester in 50 neu erkundeten Regionen | 48 | 34 |
| Modell am nächsten Punkt fehlt, dieselben acht Standorte | 3 | 0 |
| Vorhandene Nester am ursprünglichen Platz nach dem Laden | 24 von 24 | 24 von 24 |
| Einzelbilder über 100 ms beim Hin- und Rückweg | 5 | 0 |
| Längstes Bild beim Hin- und Rückweg | 221,4 ms | 39,0 ms |
| Längstes Bild auf dem geraden Weg | 60,1 ms | 62,2 ms |

Die Verteilung lässt je vier möglichen Standorten einen für ein Einzeltier frei. Bereits gespeicherte Nester bleiben erhalten. Die Bilder zeigen denselben Spielstand mit 24 vorhandenen Nestern. Die Messung zur Dichte verwendet frisch erkundetes Gelände.

### Prüfbedingungen

Godot 4.6.3 unter Linux, Seed 15838, unveränderte Spielbilder mit 1280 × 720 Pixeln aus dem OpenGL-Software-Renderer. Beide Bilder zeigen Physiktick 616. Die Drehung erfolgte bei Tick 744. Getrennte Läufe ohne Grafik messen die Bildzeiten ab dem Loslaufen. Auf der geraden Strecke stieg das 95. Perzentil von 12,5 auf 13,9 ms. Auf dem Hin- und Rückweg sank es von 15,0 auf 13,6 ms. Diese Einzelmessungen erlauben keine Aussage über die Bildrate am Windows-PC.

[Änderungen und laufende Prüfungen](https://github.com/MajorDragonfly/voxelverse/pull/315) · [Messdaten, Testprotokolle und Replays](messdaten.zip)

