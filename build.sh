#!/bin/sh
# Sarkwo fuer das Ensemble-1.2-Profil bauen.
# Aufruf: SDK=/pfad/zu/pcgeos-1-sdk-v2 sh build.sh
#   -> out/SARKWO.GEO (deutsch) und out/en/SARKWOEN.GEO (englisch)
# Die Level (app/levels.inc) liegen fertig bei; neu erzeugen mit
#   gcc -O2 -o out/solver tools/solver.c && python3 tools/gen_levels.py
set -eu
cd "$(dirname "$0")"
HERE=$(pwd)
SDK=${SDK:-"$HERE/../pcgeos-1-sdk-v2"}
if [ ! -f "$SDK/sdk.pl" ]; then
    echo "SDK nicht gefunden: $SDK" >&2
    echo "SDK auf das pcgeos-1-sdk-v2-Verzeichnis setzen." >&2
    exit 2
fi
mkdir -p "$HERE/out"
python3 "$HERE/tools/build_icon.py" "$HERE/icon/icon_sarkwo.pcx" "$HERE/out/icon"
# ---- deutsch: Sarkwo -----------------------------------------------------
: > "$HERE/app/lang.inc"
(cd "$SDK" && perl sdk.pl check --project "$HERE/app" && perl sdk.pl build --project "$HERE/app" >/dev/null)
# Hilfetext und Formatlaeufe fuer das echte Hilfefenster (Chunks 0x8a/0x8e).
GA_LANG=de python3 "$HERE/tools/gen_helptext.py" 8a 8e "$HERE/out"
SDK="$SDK" perl "$HERE/tools/postbuild.pl" \
    "$SDK/build/sarkwo/sarkwo.geo" "$HERE/out/SARKWO.GEO" "$HERE/out/icon" 640 360 de
echo "Gebaut: $HERE/out/SARKWO.GEO"

# ---- englisch: Sarkwo EN -------------------------------------------------
EN="$HERE/out/app_en"
rm -rf "$EN"
mkdir -p "$EN" "$HERE/out/en"
cp "$HERE"/app/*.nasm "$HERE"/app/*.inc "$EN"/
echo '%define LANG_EN 1' > "$EN/lang.inc"
sed -e 's/"name": "sarkwo"/"name": "sarkwoen"/' \
    -e 's/"long_name": "Sarkwo"/"long_name": "Sarkwo EN"/' \
    -e 's/"token": "SRKW"/"token": "SRKE"/' "$HERE/app/project.json" > "$EN/project.json"
(cd "$SDK" && perl sdk.pl check --project "$EN" && perl sdk.pl build --project "$EN" >/dev/null)
GA_LANG=en python3 "$HERE/tools/gen_helptext.py" 8a 8e "$HERE/out/en"
SDK="$SDK" perl "$HERE/tools/postbuild.pl" \
    "$SDK/build/sarkwoen/sarkwoen.geo" "$HERE/out/en/SARKWOEN.GEO" "$HERE/out/icon" 640 360 en
echo "Gebaut: $HERE/out/en/SARKWOEN.GEO"
