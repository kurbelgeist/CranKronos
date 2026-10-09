#!/bin/sh
# Build the shipping pdx and zip it into the outer directory as
# CranKronos.vX.Y.Z.pdx.zip. Runs the compiler's tests and the three suites
# first; a clean pdx so nothing stale ships.
set -e
cd "$(dirname "$0")"
V=$(grep '^version=' source/pdxinfo | cut -d= -f2)
[ -n "$V" ] || { echo "no version= in pdxinfo"; exit 1; }
python3 test_build_sorties.py
python3 build_sorties.py
python3 make_art.py export >/dev/null
[ -f source/images/launcher/card.png ] || { echo "no launcher art: run ../art/finish_art.py"; exit 1; }
lua tests/test_model.lua && lua tests/test_game.lua && lua tests/test_render.lua
rm -rf CranKronos.pdx
pdc source CranKronos.pdx
rm -f "../CranKronos.v$V.pdx.zip"
zip -qr "../CranKronos.v$V.pdx.zip" CranKronos.pdx
echo "wrote ../CranKronos.v$V.pdx.zip"
