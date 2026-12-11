#!/bin/sh
# Build the ASTRA SWORD VER 1.2 ROM (ASCII8, 512 KiB).
# zma requires relative path arguments and must run in the source directory.
set -e
cd "$(dirname "$0")"
ZMA="${ZMA:-$HOME/workspace/tools/zma/zma}"

python3 gen_tiles.py
python3 gen_maps.py
python3 gen_sprites12.py
"$ZMA" main.asm main.bin
mv -f zma.sym main.sym
"$ZMA" data.asm data.bin
mv -f zma.sym data.sym
"$ZMA" sprdata.asm sprdata.bin
mv -f zma.sym sprdata.sym
python3 build_rom.py
python3 verify_rom.py
