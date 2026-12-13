#!/usr/bin/env python3
"""Structural verification of the VER 1.2 MegaROM image (ASCII8).

Checks only what can be proven from the file itself:
  * total size is 512 KiB (64 x 8 KiB ASCII8 banks)
  * ROM header "AB" and INIT vector inside page 1 (0x4000-0x7FFF)
  * bank 2 starts with the "RPG1" signature and holds the tile
    attribute / flat-colour tables (VER 1.2)
  * banks 4/5 hold the 16 KiB G7 tile sheet, banks 6/7 the maps;
    sample columns decode to the expected terrain
  * bank 0 code contains the ASCII8 mapper writes, the CHGMOD
    call, the sprite mode 3 setup and the data patterns the
    earlier milestones established (tiles, songs, texts, the
    boss kind table, the VER 1.2 strings).
Exits non-zero on the first failed check.
"""
import pathlib
import struct
import sys

HERE = pathlib.Path(__file__).resolve().parent
ROM = HERE.parent / "files" / "astra_sword_ver16.rom"


def sym(name):
    """A bank-2 symbol address from data_tables.inc (data.sym)."""
    for line in (HERE / "data_tables.inc").read_text().splitlines():
        parts = line.split()
        if len(parts) == 3 and parts[0] == name and parts[1] == "equ":
            return int(parts[2].rstrip("hH"), 16)
    raise SystemExit(f"symbol {name} not found in data_tables.inc")
BANK = 8192
BANK2_OFF = 2 * BANK
BANK4_OFF = 4 * BANK
BANK6_OFF = 6 * BANK
BANK7_OFF = 7 * BANK
BANK8_OFF = 8 * BANK
PAGE1 = 2 * BANK  # banks 0+1: the assembled main code area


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

    # --- VER 1.2: tile tables in bank 2 ---
    attr = data[BANK2_OFF + 4: BANK2_OFF + 4 + 256]
    flat = data[BANK2_OFF + 4 + 256: BANK2_OFF + 4 + 512]
    check(attr[16] & 1 == 1, "tile 16 (grass surface) is solid")
    check(attr[17] & 1 == 1, "tile 17 (soil fill) is solid")
    check(attr[21] & 1 == 1, "tile 21 (path surface, VER 1.4) is solid")
    check(attr[67] & 1 == 0, "tile 67 (cave door, VER 1.4) is non-solid")
    check(attr[27] & 1 == 0, "tile 27 (water surface, VER 1.4) is non-solid")
    check(attr[72] & 1 == 0, "tile 72 (cream wall) is non-solid background")
    check(attr[0] & 1 == 0, "tile 0 (sky) is non-solid")
    check(flat[0] == 17 and flat[1] == 19, "sky tiles are flat palette 17 / 19")
    check(flat[16] == 0xFF, "grass surface is a patterned tile")
    check(flat[17] == 36, "soil fill is flat palette 36")
    check(flat[48] == 64, "cave darkness is flat palette 64")

    # --- VER 1.2 (G7): the EPAL palette in bank 2 (VER 1.5:
    # addressed by symbol -- the animation tables now sit
    # between tile_flat and pal_data) ---
    pal_off = BANK2_OFF + (sym("PAL_DATA") - 0x8000)
    pal = data[pal_off: pal_off + 768]
    def palent(i):
        return tuple(pal[i * 3: i * 3 + 3])
    check(palent(2) == (22, 9, 4), "palette 2 = sprite soil (22,9,4)")
    check(palent(6) == (31, 31, 31), "palette 6 = sprite white")
    check(palent(16) == (3, 11, 26), "palette 16 = background sky deep")
    check(palent(17) == (4, 13, 27), "palette 17 = background sky high")
    check(palent(100) == (0, 0, 0), "palette 100 = the black door")
    check(palent(114) == (31, 31, 31), "palette 114 = message text")
    check(palent(72) == (10, 20, 28), "palette 72 = water mid (VER 1.4)")
    check(palent(73) == (18, 29, 31), "palette 73 = water light (VER 1.4)")

    # --- VER 1.2 (G7): tile sheet graphics in banks 4/5 ---
    check(data[BANK4_OFF:BANK4_OFF + 32] == bytes(
              [17] * 8 + [19] * 8 + [21] * 8 + [17] * 8),
          "bank 4 starts with the tile sheet's first line (sky/sun indices)")

    # --- VER 1.2: maps in banks 6/7 (column-major, 27 rows) ---
    town0 = data[BANK6_OFF:BANK6_OFF + 27]
    check(list(town0[:11]) == list(range(101, 112)) and town0[11] == 151
          and all(t == 182 for t in town0[12:20]) and town0[20] == 187
          and town0[21] in (16, 211, 212)
          and all(t in (17, 18, 203, 204, 209, 210) for t in town0[22:]),
          f"town column 0 decodes as sky / the VER 1.5 west wall / grass / soil (got {list(town0)})")
    check(palent(128) == (2, 10, 25), "palette 128 = sky gradient top (VER 1.3)")
    check(palent(148) == (20, 26, 31), "palette 148 = sky gradient horizon (VER 1.3)")
    cave0 = data[BANK7_OFF:BANK7_OFF + 27]
    check(list(cave0[:21]) == [49, 49] + [48] * 19 and cave0[21] == 24
          and all(t in (25, 205, 206) for t in cave0[22:]),
          f"cave column 0 decodes as ceiling / dark / rock family (VER 1.3; got {list(cave0)})")
    tower_door = data[BANK7_OFF + 3456 + 90 * 27 + 13]
    check(tower_door == 65,
          f"tower boss door middle tile at col 90 row 13 (got {tower_door})")
    final0 = data[BANK7_OFF + 6048:BANK7_OFF + 6048 + 27]
    check(list(final0[:21]) == [96] * 21 and final0[21] == 40
          and all(t in (41, 208) for t in final0[22:]),
          f"final column 0 decodes as dark wall / dark stone family (VER 1.3; got {list(final0)})")

    # --- VER 1.3.1: the satellite ---
    check(palent(165) == (29, 30, 31), "palette 165 = moon bright (VER 1.3.1)")
    check(palent(169) == (11, 14, 20), "palette 169 = moon deep (VER 1.3.1)")
    town_moon = data[BANK6_OFF + 25 * 27 + 2]
    check(213 <= town_moon <= 237,
          f"town column 25 row 2 holds a big-moon tile (got {town_moon})")
    field_moon = data[BANK6_OFF + 864 + 28 * 27 + 5]
    check(field_moon == 237,
          f"field column 28 row 5 holds big-moon tile 237 (got {field_moon})")
    title_off = BANK6_OFF + 6048
    check(data[title_off + 27 * 27 + 1] == 213,
          "title map holds big-moon tile 213 at column 27 row 1")
    check(data[title_off + 5 * 27 + 17] in (79, 80),
          "title map holds the house A door at column 5")

    # --- VER 1.4: branch / side maps in bank 8 ---
    cavea0 = data[BANK8_OFF:BANK8_OFF + 27]
    check(list(cavea0[:21]) == [49, 49] + [48] * 19 and cavea0[21] == 24
          and all(t in (25, 205, 206) for t in cavea0[22:]),
          f"cavea column 0 decodes as ceiling / dark / rock family (got {list(cavea0)})")
    caveb_off = BANK8_OFF + 1728
    check(data[caveb_off + 40 * 27 + 10] == 28,
          "caveb column 40 holds the waterfall (tile 28)")
    check(data[caveb_off + 40 * 27 + 21] == 27,
          "caveb column 40 row 21 holds the lake surface (tile 27)")
    hill0 = data[BANK8_OFF + 5616:BANK8_OFF + 5616 + 27]
    check(hill0[20] == 248 and hill0[21] in (16, 211, 212),
          f"hill column 0 holds the return sign + grass (got {list(hill0)})")
    cave_door = data[BANK7_OFF + 55 * 27 + 19]
    check(cave_door == 67,
          f"cave column 55 row 19 holds door B's darkness (tile 67, got {cave_door})")
    field_path = data[BANK6_OFF + 864 + 62 * 27 + 20]
    check(field_path == 21,
          f"field column 62 row 20 holds the path surface (tile 21, got {field_path})")

    # --- sprite mode 3 setup ---
    code = data[:PAGE1]
    check(b"\xD3\x9C" in code, "code writes Port#4 (OUT (0x9C),A: LockExtReg unlock)")
    check(b"\x3E\x3A" in code, "code loads R#21 value 0x3A (V58=0, fixed bits)")
    check(b"\x3E\x08\xCD\x5F\x00" in code, "code loads A=8 and calls CHGMOD (SCREEN 8)")
    check(b"\x3E\x18" in code, "code loads R#20 value 0x18 (SP3=1, EPAL=1)")
    check(b"\x3E\x50" in code, "code loads R#6 value 0x50 (pattern base 0x28000)")
    check(b"\x3E\x06\x06\x0B" in code, "code loads R#11 value 6 (SAT base 0x30000)")
    check(b"\x3E\x03\x06\x19" in code, "code loads R#25 value 0x03 (SP2=1, MSK=1) then LD B,25")
    check(b"\x3E\x20" in code, "code loads R#2 value 0x20 (G7 ring page pair)")
    tile_row0 = bytes([0x00, 0x00, 0xAA, 0xAA, 0xAA, 0x00, 0x00, 0x00])
    check(tile_row0 in code, "mode 3 player tile row 0 bytes are present")
    check(b"\x3E\x05" in code, "code loads SNSMAT row 5 (X key) for the attack input")

    # --- enemies, songs, combat data ---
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
    check(bytes([0x06, 0x40, 0x34, 0xD5, 0x86]) in data,
          "cave song header (tempo 6, 64 steps, instruments) is present")
    check(bytes([0x05, 0x40, 0x64, 0xD5, 0x87]) in data,
          "tower song header (tempo 5, 64 steps, instruments) is present")
    sword_row = bytes([0x88, 0x88, 0xEE, 0xDD, 0xDD, 0xDD, 0xDD, 0xDD])
    check(sword_row in code, "sword tile blade row bytes are present")
    enemy_row = bytes([0x00, 0x33, 0x33, 0x33, 0x31, 0x33, 0x13, 0x00])
    check(enemy_row in code, "enemy tile eye row bytes are present")
    font0 = bytes([0x00, 0x00, 0x3C, 0x66, 0x6E, 0x76, 0x66, 0x66])
    check(font0 in code, "digit font '0' first glyph rows are present")
    check(b"\xCD\xD8\x00" in code, "code calls GTTRIG (0x00D8) for joystick trigger B")

    # --- NPC / inn, message window, sound ---
    npc_row = bytes([0x00, 0xDD, 0xDD, 0x66, 0x66, 0xDD, 0xDD, 0x00])
    check(npc_row in code, "NPC tile apron row bytes are present")
    check(b"ASTRA INN: 10G FOR FULL HP!" in data,
          "inn message text (fixed one line) is present")
    font_a = bytes([0x3C, 0x42, 0x42, 0x7E, 0x42, 0x42, 0x42, 0x00])
    check(font_a in data, "message font glyph 'A' rows are present (bank 2 since VER 1.4)")
    check(b"\xD3\xA0" in code, "code writes the PSG address port (OUT (0xA0),A)")
    check(b"\xD3\xA1" in code, "code writes the PSG data port (OUT (0xA1),A)")
    check(b"\xD3\x7C" in code, "code writes the OPLL address port (OUT (0x7C),A)")
    check(b"\xD3\x7D" in code, "code writes the OPLL data port (OUT (0x7D),A)")
    note36 = bytes([0xAC, 0x04, 0xB7, 0x04])   # note table MIDI 36/37 (LE defw)
    check(note36 in data, "OPLL note table first entries (MIDI 36-37) are present")

    # --- title screen, SRAM save ---
    magic_seq = bytes([0x36, 0x41, 0x23, 0x36, 0x53, 0x23,
                       0x36, 0x56, 0x23, 0x36, 0x31])
    check(magic_seq in code,
          "save-record magic 'ASV1' immediate stores are present")
    check(b"ASTRA INN: 10G FOR FULL HP!" in data, "inn fixed line is present (bank 2 since VER 1.6)")
    check(b"NEW GAME" in data, "menu string NEW GAME is present")
    check(b"CONTINUE" in data, "menu string CONTINUE is present")
    check(b"CLEARED!" in data, "CLEARED! badge string is present")
    check(b"RECORD SAVED" in data, "inn save lines are present")
    check(b"DOWN! SPACE:TOWN X:TITLE" in data,
          "game-over line is present")
    check(b"\x3E\x40" in code, "SRAM window select (LD A,0x40) is present")
    check(b"\xCD\xD5\x00" in code, "code calls GTSTCK (0x00D5) for the title joystick")
    check(b"VER 1.6" in data, "title version string is VER 1.6 (bank 2)")
    check(bytes([5, 0, 216, 1, 168, 0, 100, 0, 6, 1, 88, 2, 168, 1, 0, 0]) in code,
          "chest table entries #0/#1 are adjacent (8-byte stride, VER 1.4 diag7)")
    check(b"YOU GOT " in data, "chest gold line head is present (VER 1.4)")
    check(b"LIFE HERB! MAX HP +4!" in data, "chest herb line is present (VER 1.4)")
    check(b"\x3E\x03\x06\x05" in code, "code loads R#5 value 3 (SAT register base 0x30180, VER 1.2.1+)")

    # --- bosses (M8 + VER 1.2 generalisation) ---
    check(bytes([2, 240, 241, 18, 20, 22, 24, 10, 15, 20, 150, 40, 60, 0,
                 1, 2, 3, 5]) in code,
          "enemy tile table (VER 1.4: 7 kinds), gold table and sword damage table are present")
    boss_tl_row0 = bytes([0x00, 0x00, 0x00, 0x00, 0x00, 0x0E, 0x00, 0x0E])
    check(boss_tl_row0 in code, "boss tile TL row 0 bytes (crown spikes) are present")
    check(bytes([0x03, 0x40, 0x64, 0xD4, 0x85]) in data,
          "boss song header (tempo 3, 64 steps, instruments) is present")
    check(b"VALG: THE ORB IS MINE NOW!" in data,
          "boss door speech line is present")
    check(b"THE TOWER IS QUIET NOW." in data,
          "post-clear tower door line is present")
    # (VER 1.6: THE END and the ending lines are baked into
    # the ending picture; see the picture checks below)
    check(b"\x01\x98\xE8" in code,
          "code loads BC with 232 (the 29-plane SAT copy length, VER 1.6)")
    valg_rec = bytes([20, 10, 0x2C, 0x01, 1, 2, 24, 16, 30, 20, 36, 24])
    check(valg_rec in code, "boss kind record for VALG (HP 20, gold 300) is present")
    nul_rec = bytes([32, 16, 0xF4, 0x01, 2, 3, 20, 14, 26, 18, 30, 22])
    check(nul_rec in code, "boss kind record for NULGARDE (HP 32, gold 500) is present")
    check(b"NULGARDE: GIVE ME THE ORB." in data,
          "final boss door speech line is present")
    check(b"THE BLACK DOOR STANDS OPEN." in data,
          "mid-boss defeat line is present")
    # (VER 1.6: ending line 1 is baked into the ending picture)

    # --- weapon shop, enemy HP system, balance ---
    check(bytes([1, 2, 3, 5, 2, 2, 4, 12, 5, 8, 1]) in code,
          "sword damage table (1,2,3,5) + enemy HP table (VER 1.4: 7 kinds) are present")
    check(bytes([100, 0, 44, 1, 32, 3]) in code,
          "sword price table (100, 300, 800 as LE words) is present")
    check(bytes([13, 15, 6, 14]) in code,
          "sword tint table (13, 15, 6, 14) is present")
    check(b"SWORD LV2: 100G. SPC:BUY" in data,
          "shop sword line (Lv2) is present")
    check(b"SWORD LV4: 800G. SPC:BUY" in data,
          "shop sword line (Lv4) is present")
    check(b"LIFE HERB: 150G. SPC:BUY" in data,
          "shop herb line is present")
    check(b"NOT ENOUGH GOLD." in data,
          "shop denial line is present")
    shop_row = bytes([0x00, 0x00, 0xCC, 0xCC, 0xCC, 0xCC, 0x0F, 0xF0])
    check(shop_row in code, "shopkeeper tile face/hammer row bytes are present")

    # --- VER 1.5: background animation ---
    aft = BANK2_OFF + (sym("ANIM_FAST_TABLE") - 0x8000)
    check(data[aft:aft + 9] == bytes([27, 37, 38, 39, 28, 42, 43, 44, 0xFF]),
          "anim fast table (water surface / waterfall phases) is present")
    ast = BANK2_OFF + (sym("ANIM_SLOW_TABLE") - 0x8000)
    check(data[ast:ast + 21] == bytes([160, 22, 161, 23, 164, 29, 165, 30,
                                        168, 31, 169, 34, 172, 35, 173, 36,
                                        19, 45, 20, 46, 0xFF]),
          "anim slow table (leaves / flower phases) is present")
    check(attr[45] & 1 == 1 and attr[46] & 1 == 1,
          "flower sway tiles 45/46 are solid (surface tiles)")
    check(attr[37] & 1 == 0 and attr[200] & 1 == 0 and attr[249] & 1 == 0,
          "water phase / descending path / palisade tiles are non-solid")

    def tileline(t, l):
        off = BANK4_OFF + ((t // 32) * 8 + l) * 256 + (t % 32) * 8
        return data[off:off + 8]
    check(tileline(37, 3) != tileline(27, 3),
          "water surface phase 1 sparkle row differs from the base tile")
    check(tileline(42, 0) != tileline(28, 0),
          "waterfall phase 1 top row differs from the base tile")
    check(tileline(22, 1) != tileline(160, 1),
          "leaves sway variant differs from the base canopy tile")

    # --- VER 1.5: dead ends and path directions ---
    cavea_last = data[BANK8_OFF + 63 * 27: BANK8_OFF + 64 * 27]
    check(all(t == 49 for t in cavea_last[2:21]),
          "cavea east end is a rock wall face (tile 49)")
    caveb_last = data[caveb_off + 79 * 27: caveb_off + 80 * 27]
    check(all(t == 49 for t in caveb_last[2:21]),
          "caveb east end is a rock wall face (tile 49)")
    cavec_off = BANK8_OFF + 3888
    cavec_last = data[cavec_off + 63 * 27: cavec_off + 64 * 27]
    check(all(t == 49 for t in cavec_last[2:21]),
          "cavec east end is a rock wall face (tile 49)")
    hill_off = BANK8_OFF + 5616
    hill43 = data[hill_off + 43 * 27: hill_off + 44 * 27]
    check(hill43[19] == 253 and hill43[20] == 199,
          "hill east end carries the palisade (tiles 253/199)")
    hill2 = data[hill_off + 2 * 27: hill_off + 3 * 27]
    check(hill2[22] == 200 and hill2[23] == 201,
          "hill entry path descends toward the viewer (tiles 200/201)")
    valley_off = BANK8_OFF + 6804
    valley42 = data[valley_off + 42 * 27: valley_off + 43 * 27]
    check(valley42[17] == 249 and valley42[18] == 252,
          "valley east end carries the palisade (tiles 249/252)")
    valley2 = data[valley_off + 2 * 27: valley_off + 3 * 27]
    check(valley2[17] == 245 and valley2[18] == 244,
          "valley entry path climbs away (tiles 245/244)")
    check(data[BANK6_OFF + 864 + 143 * 27 + 20] == 200
          and data[BANK6_OFF + 864 + 143 * 27 + 21] == 201,
          "field path 2 steps descend toward the viewer (tiles 200/201)")
    check(bytes([16, 16, 16, 15, 15, 15, 14, 14, 14, 13, 13, 13,
                 12, 12, 12, 11]) in code,
          "warp magnification profile is present in code")
    # --- VER 1.6: the Bane Orb story line ---
    check(b"MY SWORD COULD NOT HURT HIM" in data,
          "challenger line 1 is present (bank 2)")
    check(b"ONLY A BANE ORB CAN BREAK" in data,
          "challenger line 2 is present (bank 2)")
    check(b"HIS SHELL... GHH..." in data,
          "challenger line 3 is present (bank 2)")
    check(b"YOU GOT THE BANE ORB!" in data,
          "Bane Orb acquisition line is present (bank 2)")
    # the pictures: banks 9-15 (title) and 16-22 (ending)
    pic_t = 9 * BANK
    pic_e = 16 * BANK
    pal2 = BANK2_OFF + (sym("PAL_DATA") - 0x8000)
    check(data[pic_t:pic_t + 48] == data[pal2:pal2 + 48],
          "title picture palette entries 0-15 match the game palette")
    check(data[pic_t + 48:pic_t + 51] == bytes([2, 5, 9]),
          "title picture palette entry 16 is the navy band colour")
    band = data[pic_t + 768 + 148 * 256: pic_t + 768 + 212 * 256]
    check(band.count(16) > 8000,
          "title picture band rows are mostly the navy index")
    art = data[pic_t + 768: pic_t + 768 + 148 * 256]
    check(len(set(art)) > 150,
          "title picture art uses a rich quantised palette")
    eart = data[pic_e + 768: pic_e + 768 + 212 * 256]
    check(len(set(eart)) > 150,
          "ending picture uses a rich quantised palette")
    check(data[23 * BANK:24 * BANK] == bytes(BANK),
          "bank 23 is zero (the pictures end at bank 22)")

    print("all structural checks passed")


if __name__ == "__main__":
    main()
