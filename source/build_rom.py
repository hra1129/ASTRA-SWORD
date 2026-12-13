#!/usr/bin/env python3
"""Assemble the 512 KiB ASCII8 MegaROM image (VER 1.6).

Layout (8 KiB banks x 64):
  main.bin is assembled for 0x4000-0x7FFF and split into
    bank 0 (0x4000-0x5FFF) and bank 1 (0x6000-0x7FFF).
  data.bin (tile tables) becomes bank 2 (0x8000-0x9FFF).
  bank 3 = sprdata.bin (VER 1.2 sprite tiles);
  banks 4/5 = tilegfx.bin (the 16 KiB G7 tile sheet),
  bank 6 = maps_a.bin (town + field), bank 7 = maps_b.bin
  (cave + tower + final), bank 8 = maps_c.bin (VER 1.4:
  the cave branches and field side paths).
  Banks 9-63 are zero filled.
"""
import pathlib
import sys

HERE = pathlib.Path(__file__).resolve().parent
OUT = HERE.parent / "files" / "astra_sword_ver16.rom"
BANK = 8192
TOTAL_BANKS = 64


def pad(data, size, name):
    if len(data) > size:
        sys.exit(f"{name}: {len(data)} bytes exceeds {size}")
    return data + bytes(size - len(data))


def main():
    main_bin = (HERE / "main.bin").read_bytes()
    if len(main_bin) > 2 * BANK:
        sys.exit(f"main.bin: {len(main_bin)} bytes exceeds the two page-1 banks (16 KiB)")
    bank0 = pad(main_bin[:BANK], BANK, "bank 0")
    bank1 = pad(main_bin[BANK:], BANK, "bank 1")
    bank2 = pad((HERE / "data.bin").read_bytes(), BANK, "data.bin")
    bank3 = pad((HERE / "sprdata.bin").read_bytes(), BANK, "sprdata.bin")
    tilegfx = (HERE / "tilegfx.bin").read_bytes()
    if len(tilegfx) != 2 * BANK:
        sys.exit(f"tilegfx.bin: {len(tilegfx)} bytes, expected {2 * BANK}")
    bank4 = tilegfx[:BANK]
    bank5 = tilegfx[BANK:]
    bank6 = pad((HERE / "maps_a.bin").read_bytes(), BANK, "maps_a.bin")
    bank7 = pad((HERE / "maps_b.bin").read_bytes(), BANK, "maps_b.bin")
    bank8 = pad((HERE / "maps_c.bin").read_bytes(), BANK, "maps_c.bin")
    pic_title = (HERE / "pic_title.bin").read_bytes()
    pic_ending = (HERE / "pic_ending.bin").read_bytes()
    if len(pic_title) != 55040 or len(pic_ending) != 55040:
        sys.exit("picture data must be 55,040 bytes each")
    pics = b""
    for pic in (pic_title, pic_ending):
        for i in range(7):
            pics += pad(pic[i * BANK:(i + 1) * BANK], BANK, "picture bank")
    image = (bank0 + bank1 + bank2 + bank3 + bank4 + bank5
             + bank6 + bank7 + bank8 + pics
             + bytes(BANK * (TOTAL_BANKS - 23)))
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_bytes(image)
    print(f"wrote {OUT} ({len(image)} bytes)")


if __name__ == "__main__":
    main()
