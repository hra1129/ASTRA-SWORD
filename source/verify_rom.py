#!/usr/bin/env python3
"""Structural verification of the milestone-10 MegaROM image (ASCII8).

Checks only what can be proven from the file itself:
  * total size is 512 KiB (64 x 8 KiB ASCII8 banks)
  * ROM header "AB" and INIT vector inside page 1 (0x4000-0x7FFF)
  * bank 2 starts with the "RPG1" signature at file offset 0x4000
  * bank 0 code contains all four ASCII8 mapper writes
    (LD [0x6000],A / LD [0x6800],A / LD [0x7000],A / LD [0x7800],A)
  * bank 0 code calls CHGMOD (SCREEN mode set through BIOS)
  * the first background rect record in bank 2 decodes to the expected values
  * M2 / sprite mode 3:
      - Port#4 unlock write exists (OUT (0x9C),A = D3 9C)
      - R#21 value load (LD A,0x3A = 3E 3A; V58=0 with fixed bits)
      - R#20 value load (LD A,0x08 = 3E 08; SP3=1)
      - R#5 value load (LD A,0xED = 3E ED; SAT base 0x7600)
      - R#6 value load (LD A,0x0F = 3E 0F; pattern base 0x7800)
      - the building box table bytes are present in page 1
        (M3.1: body left/right, roof left/right, top per building)
      - the mode 3 player tile's first row bytes are present in page 1
  * M3 / world, camera, terrain:
      - the terrain segment table bytes are present in page 1
        (first, hill and jump-step entries plus the 0xFFFF terminator;
        M3.1: walkable slopes cut into 8-dot steps)
      - the second world rect record decodes as sky chunk 1
        (DX=256 in world coordinates)
      - a field terrain record (hill 2 soil) is present in bank 2
  * M3.1 / SP2 hardware scroll:
      - R#25 value load (LD A,0x03 = 3E 03; SP2=1 + MSK=1)
      - R#2 value load (LD A,0x3F = 3E 3F; display page base = page 1)
  * M4 / combat, enemies, HUD:
      - the enemy placement table bytes are present in page 1
      - the sword / enemy tile first data rows are present in page 1
      - the digit font '0' first glyph rows are present in page 1
      - GTTRIG is called (CD D8 00) for the joystick attack input
Exits non-zero on the first failed check.
"""
import pathlib
import struct
import sys

HERE = pathlib.Path(__file__).resolve().parent
ROM = HERE / "astra_sword.rom"  # release layout: ROM sits next to the sources
BANK2_OFF = 2 * 8192
PAGE1 = 2 * 8192  # banks 0+1: the assembled main code area


def check(cond, msg):
    print(("OK  " if cond else "FAIL") + "  " + msg)
    if not cond:
        sys.exit(1)


def main():
    data = ROM.read_bytes()
    check(len(data) == 524288, f"size is 524288 bytes (got {len(data)})")
    check(data[0:2] == b"AB", 'header ID is "AB"')
    init = struct.unpack_from("<H", data, 2)[0]
    check(0x4000 <= init < 0x8000, f"INIT vector 0x{init:04X} is in 0x4000-0x7FFF")
    check(data[BANK2_OFF:BANK2_OFF + 4] == b"RPG1",
          'bank 2 signature "RPG1" at file offset 0x4000')
    for reg, pat in ((0x6000, b"\x32\x00\x60"), (0x6800, b"\x32\x00\x68"),
                     (0x7000, b"\x32\x00\x70"), (0x7800, b"\x32\x00\x78")):
        check(pat in data[:8192], f"bank 0 writes bank register 0x{reg:04X}")
    check(b"\xCD\x5F\x00" in data[:8192], "bank 0 calls CHGMOD (0x005F)")
    # M7: bank 2 offset 4 is the rect-table directory (4 defw);
    # the town table follows it, so the first rect record sits
    # at bank2 offset 12: flag, DX, DY, NX, NY, color, ARG, CMD
    dirent = struct.unpack_from("<HHHH", data, BANK2_OFF + 4)
    check(all(0x8000 <= p < 0xA000 for p in dirent),
          f"rect directory points inside bank 2 (got {dirent})")
    rec = data[BANK2_OFF + 12:BANK2_OFF + 24]
    flag, dx, dy, nx, ny, color, arg, cmd = (
        rec[0], *struct.unpack_from("<HHHH", rec, 1), rec[9], rec[10], rec[11])
    check(flag == 0 and (dx, dy, nx, ny) == (0, 0, 256, 100) and color == 0x55 and cmd == 0xC0,
          f"town first rect record decodes as sky band (got flag={flag} dx={dx} dy={dy} "
          f"nx={nx} ny={ny} color_byte=0x{color:02X} cmd=0x{cmd:02X})")
    # --- M2: sprite mode 3 setup ---
    code = data[:PAGE1]
    check(b"\xD3\x9C" in code, "code writes Port#4 (OUT (0x9C),A: LockExtReg unlock)")
    check(b"\x3E\x3A" in code, "code loads R#21 value 0x3A (V58=0, fixed bits)")
    check(b"\x3E\x08" in code, "code loads R#20 value 0x08 (SP3=1)")
    check(b"\x3E\xED" in code, "code loads R#5 value 0xED (SAT base 0x7600)")
    check(b"\x3E\x0F" in code, "code loads R#6 value 0x0F (pattern base 0x7800)")
    boxes = bytes([16, 64, 12, 68, 80, 88, 128, 84, 132, 96,
                   160, 216, 156, 220, 88, 0xFF])
    check(boxes in code, "building box table (body/roof A/B/C + terminator) is present")
    check(b"\x3E\x03\x06\x19" in code, "code loads R#25 value 0x03 (SP2=1, MSK=1) then LD B,25")
    check(b"\x3E\x3F" in code, "code loads R#2 value 0x3F (display page 1)")
    tile_row0 = bytes([0x00, 0x00, 0xAA, 0xAA, 0xAA, 0x00, 0x00, 0x00])
    check(tile_row0 in code, "mode 3 player tile row 0 bytes are present")
    check(b"\x3E\x05" in code, "code loads SNSMAT row 5 (X key) for the attack input")
    # --- M7: per-area terrain segment tables (start u16 LE + top) ---
    seg_town = bytes([0x00, 0x00, 168, 0xFF, 0xFF])              # town (0,168) + terminator
    check(seg_town in code, "town segment (0,168) + terminator is present")
    seg_field = bytes([0x00, 0x00, 168, 0xC0, 0x00, 160])        # field (0,168), (192,160)
    check(seg_field in code, "field segments (0,168) and (192,160) are present")
    seg_fhill = bytes([0x80, 0x02, 128, 0x00, 0x03, 136])        # field (640,128), (768,136)
    check(seg_fhill in code, "field segments (640,128) and (768,136) are present")
    seg_cave = bytes([0x60, 0x02, 152, 0xA0, 0x02, 136])         # cave (608,152), (672,136)
    check(seg_cave in code, "cave segments (608,152) and (672,136) are present")
    seg_tower = bytes([0x40, 0x02, 168, 0xFF, 0xFF])             # tower (576,168) + terminator
    check(seg_tower in code, "tower segment (576,168) + terminator is present")
    # Town second rect record: sky lower band (0,100,256,112), color 0x44
    rec = data[BANK2_OFF + 12 + 12:BANK2_OFF + 12 + 24]
    flag, dx, dy, nx, ny, color, arg, cmd = (
        rec[0], *struct.unpack_from("<HHHH", rec, 1), rec[9], rec[10], rec[11])
    check(flag == 0 and (dx, dy, nx, ny) == (0, 100, 256, 112) and color == 0x44 and cmd == 0xC0,
          f"town second rect record decodes as sky lower band (got flag={flag} dx={dx} dy={dy} "
          f"nx={nx} ny={ny} color_byte=0x{color:02X} cmd=0x{cmd:02X})")
    # Field hill 2 soil record in bank 2: flag, DX=640, DY=128, NX=128, NY=84, color 0x22
    hill2_soil = bytes([0, 0x80, 0x02, 0x80, 0x00, 0x80, 0x00, 0x54, 0x00, 0x22, 0, 0xC0])
    check(hill2_soil in data[BANK2_OFF:BANK2_OFF + 8192],
          "field hill 2 soil record (DX=640, DY=128, 128x84) is present in bank 2")
    # --- M7: enemies (placement tables, new tiles, new songs) ---
    en_field = bytes([
        0x08,                                            # field enemy count
        0x68, 0x00, 152, 0, 0x2C, 0x00, 0xA4, 0x00,      # #0 moco X=104 Y=152 type 0
        168, 0, 0, 1, 2, 0,                              # top 168, dir L, HP 2 (M9)
    ])
    check(en_field in code, "field enemy table (count + moco record #0) is present")
    flappy_row = bytes([0x00, 0xBB, 0xBB, 0xBB, 0xBB, 0xBB, 0x0E, 0xE0])
    check(flappy_row in code, "flappy tile beak row bytes are present")
    dash_row = bytes([0x00, 0x00, 0x88, 0x88, 0x88, 0x81, 0x88, 0x80])
    check(dash_row in code, "dashhorn tile eye row bytes are present")
    check(bytes([0x06, 0x40, 0x34, 0xD5, 0x86]) in code,
          "cave song header (tempo 6, 64 steps, instruments) is present")
    check(bytes([0x05, 0x40, 0x64, 0xD5, 0x87]) in code,
          "tower song header (tempo 5, 64 steps, instruments) is present")
    # --- M4: combat, HUD (the placement-table check moved to M7) ---
    sword_row = bytes([0x88, 0x88, 0xEE, 0xDD, 0xDD, 0xDD, 0xDD, 0xDD])
    check(sword_row in code, "sword tile blade row bytes are present")
    enemy_row = bytes([0x00, 0x33, 0x33, 0x33, 0x31, 0x33, 0x13, 0x00])
    check(enemy_row in code, "enemy tile eye row bytes are present")
    font0 = bytes([0x00, 0x00, 0x3C, 0x66, 0x6E, 0x76, 0x66, 0x66])
    check(font0 in code, "digit font '0' first glyph rows are present")
    check(b"\xCD\xD8\x00" in code, "code calls GTTRIG (0x00D8) for joystick trigger B")
    # --- M5: NPC / inn, message window, PSG effects, OPLL BGM ---
    npc_row = bytes([0x00, 0xDD, 0xDD, 0x66, 0x66, 0xDD, 0xDD, 0x00])
    check(npc_row in code, "NPC tile apron row bytes are present")
    check(b"ASTRA INN: 10G FOR FULL HP!" in code,
          "inn message text (fixed one line) is present")
    font_a = bytes([0x3C, 0x42, 0x42, 0x7E, 0x42, 0x42, 0x42, 0x00])
    check(font_a in code, "message font glyph 'A' rows are present")
    check(b"\xD3\xA0" in code, "code writes the PSG address port (OUT (0xA0),A)")
    check(b"\xD3\xA1" in code, "code writes the PSG data port (OUT (0xA1),A)")
    check(b"\xD3\x7C" in code, "code writes the OPLL address port (OUT (0x7C),A)")
    check(b"\xD3\x7D" in code, "code writes the OPLL data port (OUT (0x7D),A)")
    note36 = bytes([0xAC, 0x04, 0xB7, 0x04])   # note table MIDI 36/37 (LE defw)
    check(note36 in code, "OPLL note table first entries (MIDI 36-37) are present")
    # --- M6: title screen, game states, SRAM save ---
    magic_seq = bytes([0x36, 0x41, 0x23, 0x36, 0x53, 0x23,
                       0x36, 0x56, 0x23, 0x36, 0x31])
    check(magic_seq in code,
          "M6 save-record magic 'ASV1' immediate stores are present")
    check(b"ASTRA SWORD" in code, "M6 title string is present")
    check(b"NEW GAME" in code, "M6 menu string NEW GAME is present")
    check(b"CONTINUE" in code, "M6 menu string CONTINUE is present")
    check(b"CLEARED!" in code, "M6 CLEARED! badge string is present")
    check(b"RECORD SAVED" in code, "M6 inn save lines are present")
    check(b"DOWN! SPACE:TOWN X:TITLE" in code,
          "M6 game-over line is present")
    check(b"\x3E\x40" in code, "M6 SRAM window select (LD A,0x40) is present")
    check(b"\xCD\xD5\x00" in code, "M6 code calls GTSTCK (0x00D5) for the title joystick")
    # --- M8: boss fight, ending, tile-sheet fix ---
    check(bytes([2, 240, 241, 10, 15, 20, 1, 2, 3, 5]) in code,
          "M8 enemy tile table (2, 240, 241), gold table and sword damage table are present")
    boss_tl_row0 = bytes([0x00, 0x00, 0x00, 0x00, 0x00, 0x0E, 0x00, 0x0E])
    check(boss_tl_row0 in code, "M8 boss tile TL row 0 bytes (crown spikes) are present")
    check(bytes([0x03, 0x40, 0x64, 0xD4, 0x85]) in code,
          "M8 boss song header (tempo 3, 64 steps, instruments) is present")
    check(b"VALG: THE ORB IS MINE NOW!" in code,
          "M8 boss door speech line is present")
    check(b"THE TOWER IS QUIET NOW." in code,
          "M8 post-clear door line is present")
    check(b"THE END" in code, "M8 ending title string is present")
    check(b"ONE BY ONE OVER THE HARBOR." in code,
          "M8 ending last text line is present")
    check(b"\x01\x98\xD8" in code,
          "M8 code loads BC with 216 (the 27-plane SAT copy length)")
    # --- M9: weapon shop, enemy HP system, balance ---
    check(bytes([1, 2, 3, 5, 2, 2, 4]) in code,
          "M9 sword damage table (1,2,3,5) + enemy HP table (2,2,4) are present")
    check(bytes([100, 0, 44, 1, 32, 3]) in code,
          "M9 sword price table (100, 300, 800 as LE words) is present")
    check(bytes([13, 15, 6, 14]) in code,
          "M9 sword tint table (13, 15, 6, 14) is present")
    check(b"SWORD LV2: 100G. SPC:BUY" in code,
          "M9 shop sword line (Lv2) is present")
    check(b"SWORD LV4: 800G. SPC:BUY" in code,
          "M9 shop sword line (Lv4) is present")
    check(b"LIFE HERB: 150G. SPC:BUY" in code,
          "M9 shop herb line is present")
    check(b"NOT ENOUGH GOLD." in code,
          "M9 shop denial line is present")
    shop_row = bytes([0x00, 0x00, 0xCC, 0xCC, 0xCC, 0xCC, 0x0F, 0xF0])
    check(shop_row in code, "M9 shopkeeper tile face/hammer row bytes are present")
    stall = bytes([0, 64, 0, 132, 0, 24, 0, 6, 0, 0xAA, 0, 0xC0])
    check(stall in data[BANK2_OFF:BANK2_OFF + 8192],
          "M9 town stall awning record (DX=64, DY=132, 24x6) is present in bank 2")
    print("all structural checks passed")


if __name__ == "__main__":
    main()
