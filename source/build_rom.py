#!/usr/bin/env python3
"""Assemble the 512 KiB ASCII8 MegaROM image.

Layout (8 KiB banks x 64):
  main.bin is assembled for 0x4000-0x7FFF and split into
    bank 0 (0x4000-0x5FFF) and bank 1 (0x6000-0x7FFF).
  data.bin becomes bank 2 (0x8000-0x9FFF).
  bank 3 and banks 4-63 are empty (zero filled).
"""
import pathlib
import sys

HERE = pathlib.Path(__file__).resolve().parent
OUT = HERE / "astra_sword.rom"  # release layout: output next to the sources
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
    image = bank0 + bank1 + bank2 + bytes(BANK * (TOTAL_BANKS - 3))
    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_bytes(image)
    print(f"wrote {OUT} ({len(image)} bytes)")


if __name__ == "__main__":
    main()
