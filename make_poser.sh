#!/bin/sh
# Rebuild poser_src from source/ plus the pose cycler, with a suffixed bundleID
# so the poser can never touch the real datastore. The default build is CLEAN
# (SKILL 9c/11): only the 1.2 s pose barcode. `debug` adds FPS and a label.
set -e
cd "$(dirname "$0")"
python3 build_sorties.py
rm -rf poser_src && cp -r source poser_src
sed -i '' 's/^bundleID=de.kaikunze.crankronos$/bundleID=de.kaikunze.crankronos.poser/; s/^name=CranKronos$/name=CranKronosPoser/' poser_src/pdxinfo
printf '\n' >> poser_src/main.lua
if [ "$1" = "debug" ]; then
  sed -e 's/^local DEBUG <const> = false$/local DEBUG <const> = true/' poser_cycler.lua >> poser_src/main.lua
else
  cat poser_cycler.lua >> poser_src/main.lua
fi
pdc source CranKronos.pdx
pdc poser_src CranKronosPoser.pdx
echo "built CranKronos.pdx and CranKronosPoser.pdx"
