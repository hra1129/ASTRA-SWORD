#!/bin/sh
# Build the ASTRA SWORD VER 1.1 ROM (ASCII8, 512 KiB).
# zma requires relative path arguments and must run in the source directory.
# Set the ZMA environment variable to the zma executable if it is not
# installed at the default location below.
set -e
cd "$(dirname "$0")"
ZMA="${ZMA:-$HOME/workspace/tools/zma/zma}"

"$ZMA" main.asm main.bin
mv -f zma.sym main.sym
"$ZMA" data.asm data.bin
mv -f zma.sym data.sym
python3 build_rom.py
python3 verify_rom.py
