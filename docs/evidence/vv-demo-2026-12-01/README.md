# Voxelverse · Prüfläufe vom 1. Dezember 2026

| Datei | Gegenstand |
| --- | --- |
| `expeditionschecks.json` | Früher Weltlauf, acht Prüfungen auf dem Zwischenstand und sieben auf dem späteren Herausgabebaum. Der integrierte Weltlauf bestätigt alle acht Schritte, drei Baumkronen im Kamerabild und Holz im Lager. |
| `lauf-und-spielstand.json` | Physischer Erstweg vom Nest über Wald und Trinkstelle, Stocken auf dem Heimweg, Fortsetzen vom letzten Speicherpunkt und eigenständige Wiederholung vom siebten Autosave. |
| `laufskripte.md` | Die drei damals verwendeten Bewegungsproben und der Starter für isolierte Spielstände, im Originalwortlaut. |
| `performance-pck.json` | Frametimes zweier Windows-Release-PCKs bei derselben gespeicherten Ausgangslage und denselben 51 Wegpunkten. Zwei Ladezyklen je PCK auf Linux headless. Die RTX-4070-Ti-Messung am Ziel-PC steht aus. |
| `ki-regressionen.json` | Gezielte Rot-Grün-Läufe zum Angriffssignal eines Räubers und zum Beginn der Besiedlung frisch gestreamter Wildtierhabitate. |

Die Git-Bäume stammen aus `MajorDragonfly/voxelverse`. `source.commit` bezeichnet den beim jeweiligen Lauf ausgecheckten Commit. `published_commit` bezeichnet den veröffentlichten Commit mit gleichem Git-Baum. SHA-256-Werte binden Zusammenfassungen an die Originalprotokolle, Skripte und binären Prüfgegenstände. Der physische Erstweg lief auf dem Performance-Kandidaten vor Einbau der Expeditionskarte. Erst der spätere integrierte Weltlauf prüfte die acht geführten Schritte. Er platzierte die Figur zwischen Stationen und prüfte den tatsächlichen Scan, die aktive Dorfkamera und die erste Holzlieferung. Die Frametimes stammen von den beiden in `performance-pck.json` bezeichneten PCKs.

## Integrierte Expedition prüfen

Die folgenden Shell-Beispiele setzen Linux, Python 3, Git und Godot 4.6.3 voraus. `GODOT` enthält den Pfad zur standardmäßigen Godot-4.6.3-Editorbinary. Ausgehend von einem Voxelverse-Checkout mit den veröffentlichten Quellen und diesem Nachweisordner in einer Shell ausführen. Die Prüfläufe brauchen einen freien Engine-Slot und eigene Arbeitsverzeichnisse.

```sh
VV_PROJECT=$(git rev-parse --show-toplevel)
VV_REPORTS="$VV_PROJECT/docs/evidence/vv-demo-2026-12-01"
VV_WORK=$(mktemp -d)
VV_RELEASE=e6bee1dcfd94f069790f4394bdbe8f006ed0d036
git -C "$VV_PROJECT" worktree add --quiet --detach "$VV_WORK/release" "$VV_RELEASE"
git -C "$VV_WORK/release" rev-parse 'HEAD^{tree}'
python3 "$VV_WORK/release/tools/validate_godot.py" --project "$VV_WORK/release" --godot "$GODOT" --output "$VV_WORK/expedition" --skip-main --tests onboarding_test surface_population_budget_test creature_expedition_world_test
```

Für die früheren acht Prüfungen den veröffentlichten Commit `27fa46b8dbb24a7d620560b6e53987a9e87f7fba` verwenden und `--tests onboarding_test surface_population_budget_test tribal_guidance_test save_participants_test` wählen. Ergebnisse stehen in `results.json`, die Expeditionsbelege in den Logzeilen `EXPEDITION_STAGE`, `EXPEDITION_WOODLAND`, `EXPEDITION_VILLAGE_VIEW` und `CREATURE_EXPEDITION_WORLD_PASSED` des späteren Weltlaufs.

## Den Weg mit Spielphysik wiederholen

Die mitgelieferten Quellen zuerst in drei Testordner auspacken. Dabei werden die SHA-256-Werte der Bewegungsproben geprüft.

```sh
python3 - "$VV_REPORTS" "$VV_WORK" <<'PY'
import hashlib, json, pathlib, re, sys
reports, work = map(pathlib.Path, sys.argv[1:])
text = (reports / 'laufskripte.md').read_text(encoding='utf-8')
parts = dict(re.findall(r'^## ([\w-]+)\n\n```\w+\n(.*?)^```$', text, re.M | re.S))
runs = json.loads((reports / 'lauf-und-spielstand.json').read_bytes())['runs']
for name, record in runs.items():
    out = work / name
    out.mkdir()
    gd = parts[name].encode()
    assert hashlib.sha256(gd).hexdigest() == record['source']['probe_sha256']
    (out / 'walk_expedition.gd').write_bytes(gd)
    (out / 'walk_expedition.py').write_bytes(parts['starter'].encode())
PY
VV_BASE=18b292205a8671ad5af86247d491b54ca5abc693
git -C "$VV_PROJECT" worktree add --quiet --detach "$VV_WORK/physical" "$VV_BASE"
"$GODOT" --headless --path "$VV_WORK/physical" --import
python3 "$VV_WORK/expedition-walk-run/walk_expedition.py" "$VV_WORK/physical" "$VV_WORK/out-first" --godot "$GODOT"
```

Der dokumentierte erste Lauf beendete sich beim Stillstand mit Status 1. Durch echtes Speichern entstanden trotzdem acht Sicherungen. Für beide Folgeläufe kopiert der Starter unabhängig die Daten desselben Erstversuchs. Der Lauf ab Sicherung 7 stellt über die Spieloberfläche einen neuen Slot her. Das Log enthält den Vergleich der gespeicherten und neu geladenen Position. Bei einer Wiederholung können sich Timing, Sicherungszeitpunkte und Dateihashes ändern.

```sh
python3 "$VV_WORK/expedition-recover/walk_expedition.py" "$VV_WORK/physical" "$VV_WORK/out-resume" --godot "$GODOT" --resume-userdata "$VV_WORK/out-first/userdata"
VV_SNAPSHOT=$(find "$VV_WORK/out-first/userdata" -name 'snapshot_0000000000000007_*.json' -printf '%f\n' | head -n 1)
test -n "$VV_SNAPSHOT" && python3 "$VV_WORK/expedition-history-west/walk_expedition.py" "$VV_WORK/physical" "$VV_WORK/out-history" --godot "$GODOT" --resume-userdata "$VV_WORK/out-first/userdata" --history-snapshot "$VV_SNAPSHOT"
```

## Release-PCKs vergleichen

Das separate Paket `Voxelverse_Messvergleich_18b2922_Win64.zip` enthält beide PCKs, den aufgezeichneten Startzustand und den gemeinsamen Probelauf. Den Archivhash mit `comparison_kit_sha256` vergleichen. Auf Windows entpacken und `Messung_starten.cmd` ausführen. Für dieselbe Headless-Messung unter Linux im entpackten Messordner `python3 support/vergleich.py --headless --godot "$GODOT"` ausführen. Es entsteht jeweils ein neuer lokaler Ergebnisordner mit `Ergebnis.json`, den beiden `frames.csv` und den Messberichten sowie ein Ergebnis-ZIP. In jeder Zeile von `segments` steht `cycle` 0 für das erste Laden und 1 für den Wiederholungslauf nach dem Speichern.

## Die beiden KI-Befunde prüfen

Ausgangsstand ist `18b292205a8671ad5af86247d491b54ca5abc693`. Der veröffentlichte kombinierte Fix ist `a9b09344a425d91ddc37bfc31e838948be9d873c`. Für den Angriffstest laufen zuerst die Originaldateien und danach derselbe Ausgangsstand mit korrigiertem Test. Für den Bodentest bleibt der verschärfte Test in beiden Fällen identisch. Nur im für diesen Vergleich angelegten Testcheckout ausführen. Jeder Aufruf von `vv_ai_run` verwendet eigene Nutzerdaten. Erwartete Fehler und deren Häufigkeit stehen im JSON.

```sh
VV_FIX=a9b09344a425d91ddc37bfc31e838948be9d873c
VV_AI="$VV_WORK/ai"
git -C "$VV_PROJECT" worktree add --quiet --detach "$VV_AI" "$VV_BASE"
"$GODOT" --headless --path "$VV_AI" --import
vv_ai_run() {
    vv_data=$(mktemp -d "$VV_WORK/ai-user-XXXXXXXX")
    XDG_DATA_HOME="$vv_data/data" XDG_CONFIG_HOME="$vv_data/config" XDG_CACHE_HOME="$vv_data/cache" "$GODOT" --headless --path "$VV_AI" "$@"
}
vv_ai_run --fixed-fps 60 --script res://tests/living_creature_ai_test.gd
git -C "$VV_AI" restore --source "$VV_FIX" -- tests/living_creature_ai_test.gd
vv_ai_run --fixed-fps 60 --script res://tests/living_creature_ai_test.gd
vv_ai_run --fixed-fps 120 --script res://tests/living_creature_ai_test.gd
vv_ai_run --script res://tests/living_creature_ai_test.gd
git -C "$VV_AI" restore --source "$VV_FIX" -- tests/wildlife_ai_world_test.gd
vv_ai_run --script res://tests/wildlife_ai_world_test.gd
git -C "$VV_AI" restore --source "$VV_FIX" -- world/world_manager.gd world/fauna/fauna_streamer_v7.gd
vv_ai_run --script res://tests/wildlife_ai_world_test.gd
```

## Stand der Windows-Ausgabe und der Spielbilder

Der integrierte Weltlauf mit allen acht Expeditionsschritten lief auf dem Quellbaum `4c1f9247099324a5dcd07f195a3f12e8382850e5`, veröffentlicht als `e6bee1dcfd94f069790f4394bdbe8f006ed0d036`. Bis zum Windows-Paket `ea578808a96ae991bb82a3b1f10ce6806d595503` änderten sich ausschließlich die zwei vom Spielpaket ausgeschlossenen Werkzeuge `tools/performance_route_probe.gd` und `tools/profile_performance.py`. Die Laufzeitskripte, Szenen und Inhalte für die Spieler blieben in diesen beiden Git-Bäumen gleich. Dieses Windows-Paket lud seinen eigenen, neu angelegten Expeditionsslot über „Fortsetzen“ wieder.

`gefuehrter-fussweg.json` dokumentiert den separaten Versuch, den gesamten Weg in einem neuen Expeditionsspielstand bei normaler Spielgeschwindigkeit zu Fuß zurückzulegen. Die Eingaben, der Zustand der geladenen Geländekacheln und das Ende jedes Laufs sind dort einzeln ausgewiesen.

`messroute-rueckweg.json` dokumentiert die getrennte ungeführte Messroute. Im ursprünglich fehlgeschlagenen GitHub-Lauf erreichten drei verfolgende Räuber die Spielfigur am Wegpunkt. Beide lokalen Wiederholungen mit der alten Eingabefolge überlebten. Die überarbeitete Steuerung setzte einmal einen normalen Sprung ein. In beiden Ladezyklen erreichte die Figur wieder den Start innerhalb der ursprünglichen Grenze von 0,65 m.

## Spielbare Fassung mit gelöstem Editor- und Geländerückweg

Der Windows-Build nach den beiden Spielkorrekturen verwendet `9afc21bd08721e37b372dcd1b742d2a34132fad6` mit dem Quellbaum `50d2e379756ed1ce7896ad43a0800eb22a8dff77`. Das ZIP hat 45.830.497 Bytes und den SHA-256-Wert `d15278d6ec04905617519f1e66e682b5d850ae2b11fc373d7bd7cb57ac47febf`. Der normale Menüstart und das Weiterladen wurden mit dem tatsächlich exportierten PCK unter Linux ausgeführt. Eine Windows-Messung am Referenz-PC mit RTX 4070 Ti ist offen.

`gelaendekante.json` enthält den alten und den korrigierten Lauf an derselben Kante sowie den zusätzlichen Umkehrtest. `stammesbestaetigung.json` dokumentiert, dass sich ein deaktivierter Knopf bei der echten Mauseingabe nicht als bestätigt verbuchen lässt.

Die neun Bilder unter `spielbilder/` sind Originalaufnahmen aus Godot bei 1280 × 720 im deutschen Spiel. Die ersten sechs stammen aus einem frischen Expeditionsslot. Die letzten drei zeigen die reguläre Fortsetzung aus dem tatsächlichen Heimkehr-Spielstand der zu Fuß zurückgekehrten Figur. Im ersten Aufnahmeversuch führte eine gültige Scanfarbe namens `paint_crystal_bloom` im Prüfskript zum Abbruch. Die Holz- und Speicherabnahme am Dorf wurde separat aufgenommen. `spielbilder/capture.json` und `spielbilder/dorfspielstand.json` halten Quellen und Prüfsummen getrennt fest. Den Aufnahmeaufruf dokumentiert `spielbilder-wiederholen.md`.

Am Dorfplatz erschien eine echte Stammeskamera mit drei Bewohnern. Nach 6,98 Physiksekunden hatte der ausgewählte Bewohner Holz geholt und abgegeben. Der Quellbestand sank von 48 auf 47 Einheiten, der Lagerbestand stieg von 0 auf 1. Beim Neuladen desselben Slots zeigten Dorflager und Spielstand weiterhin die drei Bewohner, eine Einheit Holz und alle acht Quittungen. Die gesicherte Eingabedatei blieb bei diesem Test bytegleich.

## Gründung nach direktem Heimweg

Der Quellstand `d3ebb92e26f090a38ab785941174938094f9b401` enthält die Korrektur des warm erreichten Dorfplatzes und die neuen Speicher- und Studioprüfungen. In dem zuvor gesperrten Fall standen beide Gefährten bereits in Heimreichweite, während die physischen Bodenflächen unter ihnen noch geladen wurden. Die Bestätigung wartet jetzt mit pausierter Kampagne auf begehbare Wege und erfordert anschließend einen Klick. Der wiederholte echte Anflug begann 172 m vor dem Nest. Während 13,918 Sekunden Ladezeit vergingen null Sekunden Kampagnenzeit. Position, Gesundheit, Hunger, Durst und Verhaltenszustand blieben gleich. Am Ende des Laufs standen drei Bewohner, ein Holz und alle acht Ziele im erneut geladenen Spielstand. Die einzelnen Fahrten und ihre SHA-256-Werte stehen in `gruendung-bei-heimkehr.json`.

`scanfarbe.json` dokumentiert den separaten Nachweis für die im Aufnahmeversuch betroffene Farbe. Der reguläre Scanner lernte sie von der vorhandenen Art mit Seed 47130977. Die Kreatur trug sie nach Auswahl im Studio und erneutem Laden. `koerpernachweis.json` belegt an einer Koordinate eines tatsächlich gespeicherten Balance-Schwanzes die Kompatibilität historischer Körpernachweise und die beibehaltene Koordinatengenauigkeit.

Die ausgelieferte Endfassung dieser Etappe heißt `Voxelverse_Kreaturenexpedition_Windows.zip`. Sie hat 45.831.485 Bytes und den SHA-256-Wert `aacfcb2ca8bbe26eb7f3ca896c67d5c8fe5d83195d6e560a2063fc37a47a92f9`. `windows-ausgabe.json` enthält Commit, Quellbaum und Prüfsummen aller fünf Archivdateien. Der tatsächliche PCK enthielt 1.467 geprüfte Einträge. Nach dem Start aus dem deutschen Hauptmenü wurde „Fortsetzen“ an derselben gespeicherten neuen Expedition geprüft.
