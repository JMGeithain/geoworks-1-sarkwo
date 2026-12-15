# Sarkwo für GeoWorks 1 – Version 1.1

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
Farben zeigen ihre Ziele. Ziel: jede Kugel auf den Punkt ihrer Farbe; eine
Kugel auf ihrem Punkt bekommt eine weiße Mitte.

Man schiebt immer **alle Kugeln gleichzeitig** in eine Richtung, und jede
rollt so weit sie kann:

- Eine Kugel rollt nur los, wenn an ihrer Stelle eine Linie in die
  Schieberichtung führt.
- Unterwegs nimmt sie die Schieberichtung, wenn möglich, sonst geradeaus,
  in einer Ecke folgt sie der Linie; zurück rollt sie nie. An einer
  Kreuzung ohne passende Linie und am Ende einer Sackgasse bleibt sie stehen.
- Sie hält vor einer stehenden Kugel und vor einer entgegenkommenden;
  wollen zwei auf dieselbe Stelle, hat die erste Kugel Vorrang. Hinter einer
  rollenden Kugel darf sie folgen.
- In einem Ring hält sie, bevor sie eine Stelle zum zweiten Mal erreicht.

Jeder Schub, der etwas bewegt, ist ein Zug. Rechts stehen Züge, die
kleinste mögliche Zugzahl (*Optimal*) und der eigene *Rekord*. Die Regeln
stehen als Referenz in `tools/rules.py`; Löser (`tools/solver.c`), Tests
und das Spiel (`push_dir` in `app/sarkwo.nasm`) halten sich genau daran.

![Level 6 geschafft](docs/level06_geschafft.png)

## Bedienung

| Eingabe | Wirkung |
|---|---|
| Pfeiltasten | alle Kugeln in diese Richtung schieben |
| Pfeilknöpfe rechts unten | ebenso |
| Klick auf das Spielfeld | Schub zur geklickten Seite (von der Mitte der Bahn aus) |
| Klick / Leertaste / Eingabe nach Erfolg | nächstes Level |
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
dunkelcyan mit weißen Linien, weiß, dunkelblau). Level 1–6 nutzen die Bahnen
der iPad-Level 2, 4, 6 und 7. Level 7–80 erzeugt `tools/gen_levels.py`:
zufällige Bahnen aus aneinandergehängten Linien (Sackgassen, wenige Ringe),
Ziele meist in Sackgassen. `tools/solver.c` berechnet für jede Stellung alle
vier Schübe und sucht rückwärts vom Ziel aus; so ist jedes Level lösbar und
die kleinste Zugzahl bekannt. Die Schwierigkeit steigt von 2 Kugeln und
3 Zügen bis 4 Kugeln und 16 Zügen.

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

Geprüft werden alle 80 Level (Bahn wie in den Leveldaten), 960 zufällige
Schübe werden mit den Regeln in `tools/rules.py` verglichen, und in jedem
Level wird die kürzeste Lösung im Emulator durchgespielt (Zugzahl =
Optimal, Level geschafft, Rekord gespeichert); dazu Zug zurück, Schübe ohne
Wirkung (zählen nicht) und Freischalten. Die Bilder in `docs/` kommen aus
diesem Test.

## Installation ohne Bauen

GeoWorks beenden, `SARKWO.GEO` (bzw. `SARKWOEN.GEO`) nach `GEOWORKS\WORLD`
kopieren, GeoWorks starten und im GeoManager **Sarkwo** bzw. **Sarkwo EN**
doppelklicken.

## Stand

Version 1.1 (Build `20261215-SRKW2`): Spielprinzip auf Anschieben aller
Kugeln umgestellt, neue Level, Pfeilknöpfe. Im 8086-Emulator geprüft, in
GeoWorks 1.28 noch nicht. Annahmen im Code:

- Die Kugeln rollen Bild für Bild mit eigenem GState
  (`MSG_VIS_VUP_CREATE_GSTATE`, wie in GeoArrows) und `TimerSleep` (2 Ticks).
- Kreise werden zeilenweise mit `GrFillRect` gezeichnet.

## Lizenz

Apache-Lizenz 2.0, Copyright 2026 Johannes Möller.
