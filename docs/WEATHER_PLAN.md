# Planetenwetter – WEATHER-01 bis WEATHER-05

## R33-07 – erster normaler Sandsturm mit begrenzten Folgen

Fachlieferung auf `94de70cacd250337976b8f63031fff4afc72e2bb`; Integration benötigt
engen Save-/Arbeits-/Register-/Sprachpatch bei R33-01. [Wahl, Ablauf, Schutz,
Persistenz, Nachweise und offene Grenzen](https://github.com/MajorDragonfly/voxelverse/blob/6d7a6c38317485618b44f54df3478e04e7210da1/docs/evidence/r33-07/README.md).

Nur gespeichertes ungeschütztes `arid` mit Atmosphäre und **realer** trockener
sandiger warmer Landfläche erhält einen normalen Sandzyklus: 30–36 min Ruhe →
180 s Vorwarnung → 45 s Eintritt → 90 s Höhepunkt → 60 s Abklingen. Körperfeste
kompakte Regionen, ein gemeinsamer Kampagnenclock und identischer Forecast.
Sand/Sichtverlust teilen den vorhandenen Darstellungs-Pool. Der normale
schadensfreie Regensturm und die schadensfreie Diagnose bleiben erhalten.
`*_extreme` bleiben reserviert/unimplementiert; andere Familien bleiben offen.

`extreme_storm_schema = 1`, `hazard_kind = sandstorm` und Intensität gelten nur
für diesen normalen Ablauf. Echte Actor-Exposition verwendet Terrain und
Dach + Windschutz bzw. tatsächliches Unterwasser. Über den vorhandenen
Gesundheitsport maximal 15 % Maximalgesundheit pro Ereignis, kein Sandabzug
unter 25 % Restgesundheit. Neue optionale Körperquittung `weather_exposure`
verhindert doppelte Ereigniszahlung; Ankunft setzt nur den Live-Cursor zurück,
keine Abwesenheits- oder Offlinefolgen. Zukunftsdaten bleiben schreibgeschützt.
Exponierte nahe Außenarbeit wird vor jeglicher Arbeits-/Frachtmutation gehalten
und danach mit vorhandener Arbeit/Fracht fortgesetzt. Kamera und neue
Ausrüstungswerte verleihen keinen Schutz. Gebäude-/Tier-/ferne Dorf-Folgen,
weitere Familien, Audio und Ziel-PC/Balancing sind weiter offen.

Die historischen WEATHER-01–03-Abschnitte unten beschreiben ihre damaligen
schadensfreien Lieferungen. R33-07 erweitert nur den hier genannten Normalpfad;
Diagnosebehauptungen und deren `hazard_kind = none` bleiben gültig.

## R32-18 – reguläre schadensfreie Regenfront

Der normale Regionalanschluss erweitert das milde Basiswetter auf explizit
gespeicherten, ungeschützten gemäßigten Körpern um eine Regensturmfront.
Heimat, historische Schutzreferenzen, fehlende/ungültige Referenzen, Vakuum,
Kälte/Trockenheit sowie andere Basis- und reservierte Extremprofile sind
ausgeschlossen. Sand/Asche/Feuer/Blizzard und WEATHER-04-Schaden bleiben gesperrt.

Körper-ID, Seed, gespeicherte Kampagnenclock und körperfester Ort bestimmen
30–36 min Ruhe → 180 s Vorlauf → 45 s Anstieg → 90 s Höhepunkt → 60 s Abklingen.
Stetige, kompakt begrenzte Regionen: 1,6-km-Kern bis 2,8-km-Rand, 6,4-km-Raster.
Regen höchstens 0,9, Wind unter 9,4 m/s, Sichtweitenwunsch mindestens 6 km;
keine zusätzlichen Partikel, Strahlen oder Schadens-/Produktionsereignisse.
Winddrift bleibt periodisch begrenzt, auch nach langem Spiel und Regionswechsel.

Snapshot-Ergänzungen: `normal_storm_schema = 1`,
`storm_event_id`, `storm_kind = rainstorm`, `storm_phase`, `storm_intensity`,
`storm_region_strength`, `storm_phase_remaining`, `storm_start_in_seconds`,
`storm_warning`. Nur der tatsächliche 180-s-Vorlauf erzeugt eine Warnung;
normaler Regen, aktive Stürme und Diagnose erzeugen keine normale Vorwarnung.
Forecast transportiert Schema, Ereignis-ID, Art, Phase, Intensität und Eintrittsrestzeit.
Alle Werte sind reine Ableitungen; kein SaveParticipant, zweiter Clock oder
persistierter Ereigniszähler. Nativer Windows-/Ziel-PC- und Extremwettertest offen.

Auftrag von Lars, 15.09.2026: wechselndes Wetter auf Kugelplaneten, ein friedlicher,
erdähnlicher Startplanet und später gefährliche Extremplaneten mit Feuer- und
Sandstürmen. Keine Veränderung der laufenden ARCH-13/-17/-24/-26/-27-Pakete.

## WEATHER-01 – mildes Wetter in der Kugelkampagne

**Fachlieferung im [Entwurfs-PR #118](https://github.com/MajorDragonfly/voxelverse/pull/118), noch nicht in main integriert.** Basis:
`1d6573d9551c3f24bf1dd6fa64e5c301583a26c8` aus
`agent/integration-vegetation-nest-20260915`.

- Grundtakt vor regionaler Anpassung: Ein neues Spiel beginnt mit leichtem
  Wolkenbesatz und schwachem Wind.
  Nach 3,5–5 Kampagnenminuten zieht im Grundtakt Bewölkung auf, nach 7–10 Minuten folgt der
  erste Niesel-/Regenschauer. Danach wechseln klare, windige, bedeckte und nasse
  Fronten deterministisch. Übergänge dauern 35 Sekunden; Restnässe klingt langsamer ab.
- Der Grundtakt liefert 1,2–4,8 m/s Wind; Regen höchstens 0,65 der Darstellungsintensität.
  Kein Blitz, Feuer, Sandsturm, Temperaturstress oder Wetterschaden. In dieser
  Lieferung verwenden **alle** regulären Kampagnenkörper dieses milde Profil; WEATHER-02A passt die Niederschlagsart an die örtliche Kälte an.
  Die vorhandene Flora-/Farbklimazahl aktiviert keine Gefahren.
- Voxelwolken und schräg fallender Regen folgen der lokalen radialen Ausrichtung
  und der aktiven Kamera; dadurch auch mit Stammeskamera und Floating Origin nutzbar.
  Unter Wasser werden beide ausgeblendet. Ein Dach über der Kamera unterdrückt
  Regen; Boden-/Dachproben begrenzen fallende Tropfen im Nahbereich.
- Ein zusätzlicher `Weather`-Knoten in `main/spherical_campaign.tscn` ist der
  einzige Anschluss im Szenenhost. `spherical_campaign.gd`, Terrain, Shader,
  Welt-/Kamera-Environment, Sonne und Audio bleiben bei ihren vorhandenen Besitzern.

## WEATHER-02A – regionale Fronten, Schnee und Windböen

**Vertiefung auf Nutzerfreigabe vom 15.09.2026.** Der vorhandene Temperatur-/
Feuchtewert der Kugeloberfläche steuert die örtliche Niederschlagsstärke und -art.
Feuchte Gebiete bekommen Schauer; sehr trockene Regionen bleiben niederschlagsarm
oder trocken. In kalten Regionen fällt sanfter Schnee, im Übergang Schneeregen.
Alle Varianten bleiben ohne Wetterschaden, Feuer- oder Sandsturm.

Ein bewegtes dreidimensionales Feld mit etwa 3,2 km Rasterweite verschiebt
Wetterfronten regional um bis zu 95 Sekunden und formt Wolken-/Schauerbänder.
Es wird in körperfesten Double-Koordinaten auf Meereshöhe ausgewertet, nicht in
lokalen Welt-X/Z- oder flächenweisen Cube-Rastern. Damit bleiben Übergänge über
Cube-Kanten und Pole stetig; die Kamerahöhe verschiebt keine Front. Temperatur
und Feuchte kommen weiter aus dem vorhandenen Landschaftsgenerator.

Der Wind wird körperfest auf die lokale Tangentialebene projiziert. Sanfte Böen
variieren ihn kontinuierlich (höchstens knapp 5,4 m/s); natürliche ruhige Punkte
sind erlaubt. Die Darstellung nutzt einen analytischen Driftversatz, damit
wechselnde Böen nach langen Spielsitzungen keine Wolken-/Partikelsprünge erzeugen.
Weiße, langsam taumelnde Voxel-Schneeflocken teilen sich den bestehenden
384-Instanzen-Pool mit Regen. Die Zahl der Zeichenbatches wächst dadurch nicht.
Bei Kameratausch oder mehr als 3 m Entfernung von der letzten Bodenprobe werden
alte Dach-/Bodenwerte verworfen, bis der begrenzte Prüfzyklus neue Werte liefert.

Der Leseanschluss `forecast()` liefert drei lokale Prognosen für +60/+120/+180
Kampagnensekunden, jeweils mit Regen-/Schneestärke und Wind. Es ist eine Abfrage
am aktuellen Ort mit dessen gegenwärtiger Temperatur/Feuchte, keine neue Uhr
oder Simulation. Eine spätere UI kann diese Werte darstellen. Die Diagnose-
Vorschau überschreibt die Anzeige, nicht die normale Prognose.

WEATHER-05 zeigt diese drei Fenster als kleine DE/EN-Karte oben rechts im
Kampagnenspiel. Sie liest ausschließlich den vorhandenen Leseanschluss, erneuert
die Anzeige höchstens einmal pro Sekunde und löscht sie beim Verlassen des
Wetterbesitzers. Während Pause oder Inspektion verschwindet sie. Die vorhandene
Diagnose-Sturmwarnung hat bei aktiver Vorschau Vorrang; die gewöhnliche Prognose
bleibt dabei verborgen, weil die Diagnose den echten Wetterverlauf nicht ändert.
Die Darstellung besitzt weder Uhr noch Speicherformat, simuliert keine Stürme
und verspricht keine Wettergefahren im regulären Kampagnenverlauf.

Atmosphärenlose Deskriptoren unterdrücken Wolken, Wind und Niederschlag auch in
der Diagnosevorschau. Der aktuelle Kampagnengenerator liefert noch durchgehend
`temperate`; die Auswahl echter Vakuum-/Extremkörper und die dauerhafte
Herkunftsplanet-Kennung bleiben WEATHER-02. Es wird keine neue Save-Struktur
angelegt und kein Startplanet anhand von Listenposition oder Seed erraten.

## WEATHER-02B – gespeicherte Klimaprofile und geschützte Heimat

Fachlieferung auf der Basis von Spieltest-PR #125. Neue Kampagnen speichern den
Herkunftsplaneten bei seiner erfolgreichen Anlage. Versionierte, körpergebundene
Profile steuern gemäßigtes, trockenes, eisiges, vulkanisches oder atmosphärenloses
Basiswetter; die Heimat bleibt dauerhaft mild. Bestehende Kampagnen behalten
mildes Wetter auf allen bereits besuchten Körpern und markieren die historische
Herkunft ausdrücklich als unbekannt. Reise, Slotkopie, Kugelmigration und Neustart
erhalten diese Referenzen. Unbekannte Versionen und Profile sperren den Writer
vor Backup-Rückfall. [Vertrag und Integrationsübergabe](WORK_WEATHER02_PLANET_CLIMATES.md).

Terrain-/Biome-/Biosphärengeneration und die vollständige Vakuum-Himmelsdarstellung
bleiben bei ihren Fachbesitzern. Diese Lieferung aktiviert keine Extremstürme
oder Schäden. Die begrenzte Diagnosevorschau aus WEATHER-03 folgt unten;
reguläre Extremstürme und WEATHER-04 bleiben offen.

## WEATHER-03-STORM-PREVIEW – Sand und Asche als Diagnosevorschau

Die expliziten Startparameter `--weather-preview=sandstorm` bzw.
`--weather-preview=ashstorm` zeigen auf **ungeschützten** Körpern mit gespeichertem
Profil `arid` bzw. `volcanic` einen deterministischen Sturmzyklus. Heimat,
historisch geschützte Planeten, Vakuum und unpassende Profile bleiben ausgeschlossen.
Ohne Parameter bleibt das normale Wetter aktiv. Es werden keine regulären
Extremprofile freigeschaltet und keine Vorschauwerte gespeichert.

Ruhe (75–105 s) → Vorwarnung (30 s) → Anstieg (30 s) → Höhepunkt (45–60 s) →
Abklingen (45 s). Körper-ID, Seed, Sturmart und gespeicherte Kampagnenzeit bestimmen
die Phase. Ein analytisch integrierter Windversatz hält Partikelbewegungen auch
nach langen Sitzungen stetig. Der Sichtweitenwunsch sinkt im Höhepunkt auf
500 m für Sand bzw. 700 m für Asche; Wind erreicht vor Tangentialprojektion
höchstens 18 bzw. 12 m/s. Der vorhandene Atmosphärenbesitzer liest diese Werte.

Ockerfarbene Sand- und graue Aschepartikel teilen sich den bestehenden
384-Instanzen-Pool; im Höhepunkt werden 346 Instanzen eingereicht, zusätzlich
durch Boden, Dach und Kameranähe begrenzt. Unter Wasser bleibt die Darstellung
ausgeblendet. Die reine Diagnoseanzeige benennt Vorschau, Sturmart und Phase
auf Deutsch/Englisch, mit Countdown während der Vorwarnung. Sie verdeckt keine
Pausenmenüs oder Inspektionsansicht. Ein reguläres Prognose-HUD bleibt WEATHER-05.

`hazard_kind = none` und `hazard_intensity = 0` bleiben erhalten. Asche bedeutet
hier weder Feuer, Glut noch Hitze-/Atemschaden. Schutzmechanik, Audio, räumlich
begrenzte Sturmfronten und reguläre Freigabe bleiben Folgearbeit.
[Schnittstelle und Prüfumfang](WORK_WEATHER03_STORM_PREVIEW.md).

## Daten- und Darstellungsvertrag

`world/weather/weather_model.gd` und `regional_weather.gd` sind reine Ableitungen. Eingaben sind stabile
`body_id`, Planetenseed, gespeicherte Klimareferenz und die bereits gespeicherte
`campaign.elapsed_seconds`. Keine neue Save-Datei, kein Timer mit Echtzeitdatum,
keine Offlineproduktion und kein zweiter autoritativer Kampagnenzustand. Die
additive Klimamigration gehört zum vorhandenen Registerimport, nicht zur Wetterabfrage. Laden und
Wiederbesuch rekonstruieren das Wetter zur gemeinsamen Spielzeit; Abwesenheit
bei weiterlaufender Kampagne darf somit eine andere Front ergeben. Pause,
Geschwindigkeit null, Menü und geschlossenes Spiel erzeugen keine zusätzliche Zeit.

Die Gruppe `campaign_weather` enthält genau den aktiven Szenenbesitzer.
`snapshot()` liefert eine Kopie; `weather_changed(snapshot)` liefert beim
Frontwechsel und höchstens etwa viermal pro Sekunde fortlaufende Werte. Das
Signal ist ein Darstellungsupdate, kein einmaliges Schadens-/Belohnungsereignis.
Während des Ladens ist der Snapshot leer; Verbraucher müssen leere/fehlende
Besitzer akzeptieren und sich nach Szenenwechsel neu binden.

| Feld | Bedeutung / Einheit |
|---|---|
| `schema`, `climate_id`, `climate_revision` | Darstellungsvertrag 1; versioniertes Basisprofil (`earth_temperate`, `arid`, `frozen`, `volcanic`, `airless`) |
| `home_protected` | Gespeicherter milder Schutz für Heimat bzw. historische besuchte Körper |
| `body_id`, `seed`, `elapsed_seconds` | Körperbindung und gespeicherte Kampagnenzeit |
| `condition`, `previous_condition`, `transition` | Zielzustand, vorige Front und weicher Fortschritt 0–1 |
| `cloud_cover`, `precipitation`, `wetness` | Normierte Bewölkung, gesamte Niederschlagsstärke, abklingende Oberflächennässe |
| `wind_mps`, `wind_bearing` | Windgeschwindigkeit und Winkel in Radiant im lokalen `Cube.frame(up)`; Richtung `frame.x*cos(bearing) + frame.z*sin(bearing)` |
| `visibility_m` | Sichtweitenwunsch für den Rendering-Besitzer; WEATHER-01 schreibt keinen Nebelwert |
| `front_index`, `seconds_to_next_front` | Deterministische Frontnummer und Restzeit im örtlichen Grundtakt; konkrete Prognosen über `forecast()` |
| `hazard_kind`, `hazard_intensity` | Aktuell immer `none` / `0.0`; keine wirksame Schadensberechnung |
| `preview` | Nur lokale Startparameter-Vorschau; wird nicht gespeichert |
| `storm_preview_schema`, `storm_kind`, `storm_phase` | Nur in freigegebener Diagnose: Version 1, `sandstorm`/`ashstorm`, `calm`/`warning`/`rising`/`peak`/`falling` |
| `storm_intensity`, `storm_particle_intensity`, `storm_particle_color` | Glatte normierte Sturmstärke, Staubanteil im bestehenden Pool, Godot-Color; kein Regen-/Schneeanteil |
| `storm_warning`, `storm_phase_remaining`, `storm_phase_progress`, `storm_cycle` | Vorwarnflag, verbleibende Kampagnensekunden, Phasenfortschritt 0–1, Zyklusnummer |
| `wind_projection_strength` | Länge des körperfesten Windes nach Tangentialprojektion, 0–1 |
| `regional_schema`, `regional_seconds`, `region_strength` | Additiver Regionalvertrag 1, örtliche Frontzeit, Stärke des lokalen Wolkenbandes |
| `rain_intensity`, `snow_intensity`, `snow_fraction` | Regen-/Schneeanteile; beide Intensitäten zusammen ergeben `precipitation` |
| `wind_velocity`, `wind_offset`, `gust_strength` | Körperfester Windvektor in m/s, analytischer Versatz in lokalen Tangentialmetern, Böenstärke 0–1 |
| `temperature_factor`, `moisture_factor` | Gelesene normierte Landschaftswerte; keine Celsiuswerte |
| `atmosphere_present`, `sheltered`, `underwater` | Atmosphären-/Sichtkontext; keine autoritative Schadens- oder Schutzbewertung |

**Anschluss für Rendering/Shader:** `clouds_enabled = false` schaltet nur die
mitgelieferten Wolken ab, wenn der Rendering-Chat eigene Wolken übernimmt.
`precipitation_enabled` erlaubt ebenso die Übernahme der Regenvisualisierung.
Himmel-/Nebelverdichtung, Sonnenlicht, nasse Materialien und Vegetationsbewegung
können die oben genannten Werte lesen. Genau ein System komponiert dabei das
Environment; das Wettersystem schreibt weder Shader-Globals noch Kameraressourcen.
Audio kann Wind/Regen aus demselben Snapshot ableiten; wetterabhängiger Ton ist
noch offen und ersetzt keine bestehenden Wind-/Wasserklänge.

**Budget:** zwei MultiMeshes, 384 vorallozierte Regen-/Schneeinstanzen und 96 Wolkenblöcke;
keine einzelnen Tropfen-Nodes, Physikkörper oder zusätzlichen Schatten. Pro
Sekunde höchstens 52 Dach-/Bodenstrahlen bei Regen (5×5 Raster plus Kameradach,
2 Hz), dazu eine radiale Wasser-/Klimaprobe je Physiktick und zwei
konstante Feldabfragen je sichtbarem Frame. Die Renderübergabe hält zusätzlich
höchstens 384 Transform-/Farbwerte für Diagnose und Headless-Prüfung vor. Unbekannter Boden
unterdrückt Tropfen bis zur nächsten gültigen Probe. Rasterabstand 6 m,
Dachprüfhöhe 22 m: kleine Dachkanten und sehr hohe Höhlen sind noch keine präzise
Einzeltropfen-Kollisionssimulation. Wolken sind eine kameraumgebende lokale Darstellung. Ihre Wetterwerte stammen
aus dem regionalen Feld; sie sind keine einzeln gespeicherten Weltobjekte.

## Folgepakete und Grenzen

| Paket | Lieferung | Abnahme vor Freigabe |
|---|---|---|
| WEATHER-02 – planetare Klimazonen (teilweise: 02A geliefert) | **02A:** regionale Fronten, Regen/Schnee, Böen und Prognose. **02B geliefert:** versionierte körpergebundene Basisprofile, explizite Herkunft neuer Kampagnen und konservativer Heimatschutz alter Stände; Wetter für trockene/eisige/vulkanische/atmosphärenlose Körper. **Offen:** passende Terrain-/Biosphären- und Vakuum-Himmelsdarstellung | Startplanet bleibt bei allen Seeds, Migration, Körperreise und Neustart ungefährlich; kein Regen im Vakuum; kein Wetterwechsel an Cube-Nähten; unbekannte Save-Version geschützt |
| WEATHER-03 – Extremstürme | Sandstürme mit Staub/Sichtverlust/Wind, Feuerstürme mit Hitze/Asche/Glut, danach Schneestürme; Ablauf Ruhe → Vorwarnung → Anstieg → Sturm → Abklingen | Keine Extremprofile auf dem Startplaneten; Sturm vor Eintritt erkennbar; passende Farbe/Partikel/Audio; keine blinkenden Vollbildblitze; klare räumliche Grenzen und begrenzte Last |
| WEATHER-04 – Schutz und Auswirkungen | Gemeinsamer Expositions-/Schutzvertrag für Kreaturen, Bewohner, Gebäude und Ausrüstung; Tiere suchen Deckung; Arbeit/Transport können pausieren; sichere Landestelle; keine pauschale Terrainzerstörung | Schaden/Verbrauch genau einmal über bestehende Besitzer; Dach/Höhle/Schiff schützen nachvollziehbar; Save während Vorwarnung/Sturm und A–B–A ohne doppelten Schaden oder gefangene Bewohner; Rückkehr/Erholung möglich |
| WEATHER-05 – Inszenierung und Abnahme | Shader für Nässe/Staub, Wolken-/Nebel-/Lichtkomposition, Wetterklänge, UI-Warnung DE/EN, Intensitäts-/Qualitätsregler, Ziel-PC-Balancing | Gemeinsamer Rendering-/Shader-/Audio-Stand, Unterwasser und Kameras geprüft; Windows-Spieltest und 1080p60 auf Ziel-PC; keine ungemessenen FPS-Versprechen |

`arid_extreme`, `volcanic_extreme` und `frozen_extreme` sind im lesbaren Katalog
reserviert und ausdrücklich `implemented: false`. Die Modellabfrage lehnt sie
ab. Das Vorhandensein eines Profilnamens ist keine fertige Sturmimplementierung.
Extremwetter folgt der sicheren Planetenreise und Schutzmechanik; spätere
Weltraumexpeditionen führen auf entsprechende Planeten. Es ist keine zusätzliche
Epoche und kein Pflicht-Hindernis auf der friedlichen Heimatwelt.

## Spieltest

Normal starten und in einem feuchten Gebiet ungefähr 6–12 Kampagnenminuten spielen; trockene Regionen können regenfrei bleiben. Für unmittelbare Sichtprüfung
kann der native Build mit `-- --weather-preview=rain` gestartet werden, zum
Beispiel `Voxelverse.exe -- --weather-preview=rain`. Erlaubte Vorschauen:
`clear`, `breeze`, `overcast`, `drizzle`, `rain`, `snow`, zusätzlich die oben
beschränkten `sandstorm` und `ashstorm`. Schneevorschau:
`Voxelverse.exe -- --weather-preview=snow`. Unbekannte Namen werden ignoriert.
Eine Sturmvorschau startet am gespeicherten Zykluszeitpunkt, nicht automatisch
am Höhepunkt. Auf der geschützten Heimat ist sie absichtlich nicht sichtbar.
Die Vorschau endet beim Neustart ohne Parameter und verändert
weder Save noch Wetterzeit. Kamera nach oben drehen, freies Feld, Dach,
Wasserlinie, Pause und Stammeskamera prüfen.

Automatisierte Nachweise: Vertrag `weather` in
`tools/validation/contracts.json`; Wettermodell einschließlich frischem Prozess,
sechs Kugelrichtungen, Regen-/Bodenbegrenzung, Unterwasser-/Schutz-Unterdrückung,
Renderer-Unabhängigkeit und echte Kampagne mit Pause, Save/Load und Rebase.
WEATHER-02A ergänzt Kanten-/Poltests, regionale Vielfalt, feucht/trocken/kalt/Vakuum,
Böen nach langen Sitzungen, Prognosevergleich und einen weiteren frischen Prozess.
Die grafische Abnahme im nativen Windows-Build und Ziel-PC-Leistung bleiben offen.
