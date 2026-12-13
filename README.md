# Sarkwo für GeoWorks 1 – Version 1.0

*English edition: **Sarkwo EN** (`SARKWOEN.GEO`), see [readme.txt](readme.txt).*

Denkspiel mit Kugeln auf Bahnen als native 8086-Anwendung für das
Ensemble-1.2-Profil des [PC/GEOS 1 SDK](https://github.com/dnesbitt142/pcgeos-1-sdk-v2)
(GeoWorks 1.28). Vorbild ist **SARKWO Puzzles** fürs iPad; es ist eine eigene
Umsetzung, Code und Level wurden nicht übernommen (die ersten sechs Level
sind den ersten Rätseln des Vorbilds nachempfunden).

![Level 6](docs/level06.png)

## Spielregeln

Auf dem Spielfeld liegt eine Bahn aus geraden Linien mit Kreuzungen, Ecken
und Sackgassen. Darauf stehen bunte Kugeln, kleine Punkte in denselben
Farben zeigen ihre Ziele. Eine Kugel rollt entlang der Linien zu jedem Punkt,
den sie erreicht, ohne an einer anderen Kugel vorbeizumüssen – Kugeln können
sich nicht überholen. Ziel: jede Kugel auf den Punkt ihrer Farbe. Eine Kugel
auf ihrem Punkt bekommt eine weiße Mitte.

Ein Zug zählt, sobald eine andere Kugel losrollt als zuletzt; rollt dieselbe
Kugel mehrmals hintereinander, ist das ein Zug. Rechts stehen Züge, die
kleinste mögliche Zugzahl (*Optimal*) und der eigene *Rekord*.

![Level 6 geschafft](docs/level06_geschafft.png)

## Bedienung

| Eingabe | Wirkung |
|---|---|
| Klick auf eine Kugel | Kugel auswählen (Rahmen) |
| Klick auf die Bahn | ausgewählte Kugel rollt auf dem kürzesten freien Weg dorthin |
| Klick nach Erfolg | nächstes Level |
| Tab, Leertaste / 1–5 | nächste Kugel / Kugel direkt wählen |
| Pfeiltasten | ausgewählte Kugel einen Schritt rollen |
| **U** oder Rückschritt | Zug zurück |
| **R** | Level neu starten |
| **N** / **P** | nächstes (wenn freigeschaltet) / voriges Level |

Native GeoWorks-Menüs:

- **Spiel**: Neu starten, Zug zurück, Info über Sarkwo, Verlassen F3
- **Level**: Erstes Level, Voriges Level, Nächstes Level, Höchstes Level
- **Hilfe ▸ Hilfe zu Sarkwo**: echtes Hilfefenster (Text in
  `tools/help_de.txt` bzw. `tools/help_en.txt`), schließt mit Esc

Darunter eine Knopfleiste mit **Neu starten**, **Zug zurück** und
**Nächstes Level**.

## Level und Spielstand

80 Level, die Farben wechseln wie im Vorbild von Level zu Level (hellcyan,
dunkelcyan mit weißen Linien, weiß, dunkelblau). Level 1–6 sind von Hand
gebaut (nach den iPad-Leveln 2, 4, 6 und 7), Level 7–80 erzeugt
`tools/gen_levels.py`: zufällige Bahnen aus aneinandergehängten Linien
(Sackgassen, wenige Ringe), Ziele meist in Sackgassen, und die
Startstellung sucht `tools/solver.c` rückwärts vom Ziel aus (Breitensuche).
Dadurch ist jedes Level lösbar und die kleinste Zugzahl bekannt. Die
Schwierigkeit steigt von 2 Kugeln und 3 Zügen bis 4–5 Kugeln und 14 Zügen.

![Level 33](docs/level33.png)

Ein geschafftes Level schaltet das nächste frei. Spielstand und Rekorde
stehen in `GEOWORKS\STATE\SARKWO.SAV` (englisch `SARKWOEN.SAV`).

## Bauen

```sh
SDK=/pfad/zu/pcgeos-1-sdk-v2 sh build.sh
```

Ergebnis: `out/SARKWO.GEO` (Token `SRKW`) und `out/en/SARKWOEN.GEO`
(Token `SRKE`). Level neu erzeugen:

```sh
gcc -O2 -o out/solver tools/solver.c && python3 tools/gen_levels.py
```

## Test im Emulator

```sh
printf '[map symbols sk.map]\n%%include "sarkwo.nasm"\n' > t.nasm
nasm -f bin -I $SDK/tools/ensemble12/ -I app/ t.nasm -o sk.bin
python3 tests/run_tests.py sk.bin sk.map .
```

Geprüft werden alle 80 Level (Bahn, Kugeln, Ziele), in allen Leveln mit bis
zu 4 Kugeln (71 Stück) wird die kürzeste Lösung im Emulator durchgespielt
(Zugzahl = Optimal, Level geschafft, Rekord gespeichert), dazu Freischalten,
versperrter Weg, Zugzählung, Zug zurück und Pfeiltasten. Die Bilder in
`docs/` kommen aus diesem Test.

## Installation ohne Bauen

GeoWorks beenden, `SARKWO.GEO` (bzw. `SARKWOEN.GEO`) nach `GEOWORKS\WORLD`
kopieren, GeoWorks starten und im GeoManager **Sarkwo** bzw. **Sarkwo EN**
doppelklicken.

## Stand

Version 1.0 (Build `20261214-SRKW1`), im 8086-Emulator geprüft, in
GeoWorks 1.28 noch nicht. Annahmen im Code:

- Die Kugel rollt Bild für Bild mit eigenem GState
  (`MSG_VIS_VUP_CREATE_GSTATE`, wie in GeoArrows) und `TimerSleep`
  (2 Ticks, bei langen Wegen 1 Tick).
- Kreise werden zeilenweise mit `GrFillRect` gezeichnet.
- Tab kommt als Steuerzeichen `0x89` an; falls GeoWorks die Taste selbst
  verbraucht, gehen Leertaste und 1–5.

## Lizenz

Apache-Lizenz 2.0, Copyright 2026 Johannes Möller.
