# Prüfberichte und Testdaten

Der [vollständige Stand vom 15. Dezember 2026](https://github.com/MajorDragonfly/voxelverse/tree/6d7a6c38317485618b44f54df3478e04e7210da1/docs/evidence) enthält die bisherigen Aufnahmen, Rohwerte, Prüfprotokolle und Anhänge. Sie bleiben im Git-Verlauf erhalten. Die Ergebnisse beziehen sich auf die im jeweiligen Bericht genannte Version.

| Ablage | Inhalt |
|---|---|
| [docs/evidence](https://github.com/MajorDragonfly/voxelverse/tree/6d7a6c38317485618b44f54df3478e04e7210da1/docs/evidence) | Messreihen, Bilder, Videos und Übergaben für die einzelnen Entwicklungsrunden |
| [evidence](https://github.com/MajorDragonfly/voxelverse/tree/6d7a6c38317485618b44f54df3478e04e7210da1/evidence) | Jagd und Einführung ins Spiel |
| [validation](https://github.com/MajorDragonfly/voxelverse/tree/6d7a6c38317485618b44f54df3478e04e7210da1/validation) | Frühe Integrationsläufe, Kreaturen, Tierhaltung und Bedienung |

## Was weiterhin im Projekt liegt

Die Ordner hier enthalten Eingaben für die laufenden Prüfungen. Dazu zählen die gespeicherte Testwelt in [r32-09/fixture](r32-09/fixture), Übersetzungstabellen, Ergänzungen für isolierte Tests sowie die Skripte für Weltkarte, Bibliothek, Galerie und Galaxiekatalog. Das [Beispiel für den Körpervertrag](../../validation/creature-body-contract-example.json) bleibt ebenfalls verfügbar.

## Einen alten Nachweis wiederherstellen

Für einzelne Dateien genügt der jeweilige Archivlink. Mit einem Klon samt Historie lässt sich ein beliebiger Unterordner separat entpacken. Dieses Beispiel holt die Messungen der Kameraführung aus R33-04 in ein neues Verzeichnis neben dem Projekt.

```sh
mkdir ../voxelverse-archiv &&
git archive 6d7a6c38317485618b44f54df3478e04e7210da1 docs/evidence/r33-04 | tar -x -C ../voxelverse-archiv
```

## Neue Prüfläufe

Für neue Läufe ein frisches Ausgabeverzeichnis außerhalb des Projekts verwenden. In den Pull Request gehören der geprüfte Commit, der Befehl, das Ergebnis und der Link zum Prüflauf. Reproduzierbare Eingabedaten bleiben bei den zugehörigen Tests. Für dauerhaft benötigte Vergleichsdaten Quelle und Zweck dokumentieren.
