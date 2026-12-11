#!/usr/bin/env python3
"""Generate the ASTRA SWORD VER 1.2 background tile graphics (G7).

SCREEN 8 (Graphic 7) version: each tile is 8x8 dots, one byte
per dot, the byte being a palette index under EPAL=1. Indices
0-15 belong to the sprites (palette group 0); background tiles
use only indices 16-255. Every dot of every tile carries an
explicit background index -- there is no "transparent" dot in
the background, so each tile definition supplies a full
character -> index map (the '.' of the old SCREEN 5 art always
maps to the zone colour the tile sits on).

Outputs:
  tilegfx.bin   256 tiles x 64 bytes = 16 KiB, in VRAM sheet
                order (sheet at VRAM 0x20000, lines 512-767:
                32 tiles per sheet row, line by line), uploaded
                from ROM banks 4/5 at boot.
  tile_tables.inc
                attribute table (bit0 = solid) and flat table
                (0xFF = patterned / HMMM, otherwise the HMMV
                palette index of a flat tile), for data.asm.
  palette.inc   the full 256-entry EPAL palette (R, G, B byte
                triples, 5 bits each), for data.asm (bank 2).
                This file is the single source of truth for the
                palette; the table is also recorded in
                PROGRESS.md.

Design rule (user direction, VER 1.2): solid tiles (terrain
the player can stand on) use strong colours with a dark edge;
pure background tiles use paler colours.
"""

# ----------------------------------------------------------------
# Palette. Entries 0-15: sprite group 0 -- the VER 1.1 sprite
# colours, converted from 3-bit GRB by (v<<2)|(v>>1) so the
# sprites look exactly as before. Entries 16-255: background
# zones (see PROGRESS.md for the zone table).
# ----------------------------------------------------------------
PAL = {}
def pal(i, r, g, b):
    PAL[i] = (r, g, b)

# sprite group (0-15)
pal(0, 0, 0, 0)        # transparent
pal(1, 0, 0, 0)        # black
pal(2, 22, 9, 4)       # soil
pal(3, 9, 22, 9)       # grass
pal(4, 13, 22, 31)     # sky low
pal(5, 4, 13, 27)      # sky high
pal(6, 31, 31, 31)     # white
pal(7, 31, 22, 9)      # roof / pale wood
pal(8, 27, 13, 4)      # wall dark
pal(9, 31, 27, 18)     # wall cream
pal(10, 31, 9, 9)      # red accent
pal(11, 9, 9, 22)      # clothes blue
pal(12, 31, 27, 22)    # skin
pal(13, 18, 18, 18)    # gray
pal(14, 31, 31, 9)     # yellow
pal(15, 22, 22, 22)    # light gray

# background: sky / distant scenery (16-31)
pal(16, 3, 11, 26)     # sky, deepest
pal(17, 4, 13, 27)     # sky high
pal(18, 8, 17, 29)     # sky mid
pal(19, 13, 22, 31)    # sky low
pal(20, 20, 26, 31)    # horizon
pal(21, 31, 29, 14)    # sun core
pal(22, 31, 24, 7)     # sun edge
pal(23, 31, 31, 31)    # cloud
pal(24, 24, 27, 30)    # cloud shadow
pal(25, 16, 20, 22)    # distant hill
pal(26, 12, 16, 19)    # distant hill shadow
pal(27, 2, 10, 24)     # sea, dark
pal(28, 6, 18, 28)     # sea
pal(29, 18, 24, 28)    # (spare)
pal(30, 10, 14, 20)    # (spare)
pal(31, 28, 28, 28)    # (spare)

# background: ground / vegetation (32-47)
pal(32, 14, 26, 10)    # grass light
pal(33, 8, 20, 6)      # grass
pal(34, 5, 14, 4)      # grass dark / leaf shade
pal(35, 24, 16, 9)     # soil light
pal(36, 19, 11, 5)     # soil
pal(37, 12, 7, 3)      # soil dark
pal(38, 22, 22, 24)    # rock light
pal(39, 15, 15, 17)    # rock
pal(40, 8, 8, 10)      # rock dark
pal(41, 12, 24, 8)     # leaf light
pal(42, 6, 16, 5)      # leaf dark
pal(43, 26, 26, 27)    # field rock highlight
pal(44, 24, 17, 9)     # wood light
pal(45, 16, 10, 5)     # wood
pal(46, 29, 10, 10)    # flower red
pal(47, 30, 28, 10)    # flower yellow

# background: buildings (48-63)
pal(48, 30, 26, 19)    # wall cream light
pal(49, 27, 22, 15)    # wall cream
pal(50, 21, 16, 11)    # wall cream shadow
pal(51, 29, 20, 12)    # wall orange light
pal(52, 25, 15, 7)     # wall orange
pal(53, 18, 10, 4)     # wall orange shadow
pal(54, 29, 18, 12)    # roof light
pal(55, 23, 12, 8)     # roof
pal(56, 15, 8, 5)      # roof shadow
pal(57, 30, 30, 28)    # window frame
pal(58, 31, 26, 12)    # window lit
pal(59, 18, 11, 6)     # door wood
pal(60, 26, 8, 8)      # awning red
pal(61, 29, 27, 24)    # awning white
pal(62, 24, 18, 10)    # sign board
pal(63, 31, 26, 10)    # brass knob

# background: cave (64-79)
pal(64, 2, 2, 4)       # cave darkness
pal(65, 20, 20, 23)    # cave rock light
pal(66, 13, 13, 16)    # cave rock
pal(67, 6, 6, 8)       # cave rock dark
pal(68, 31, 28, 10)    # crystal yellow
pal(69, 24, 18, 4)     # crystal yellow edge
pal(70, 30, 10, 12)    # crystal red
pal(71, 20, 5, 7)      # crystal red edge
pal(72, 8, 14, 18)     # (spare)
for i in range(73, 80):
    pal(i, 4, 4, 6)    # (spare)

# background: tower (80-95)
pal(80, 24, 24, 26)    # tower wall light
pal(81, 18, 18, 21)    # tower wall
pal(82, 11, 11, 14)    # tower wall shadow
pal(83, 27, 27, 28)    # tower stone light
pal(84, 19, 19, 21)    # tower stone
pal(85, 10, 10, 12)    # tower stone dark
pal(86, 31, 25, 11)    # tower window lit
pal(87, 22, 6, 10)     # carpet
for i in range(88, 96):
    pal(i, 4, 4, 6)    # (spare)

# background: the black corridor / abyss (96-111)
pal(96, 1, 1, 2)       # void
pal(97, 14, 14, 17)    # dark stone light
pal(98, 7, 7, 9)       # dark stone
pal(99, 3, 3, 4)       # dark stone dark
pal(100, 0, 0, 0)      # the black door
pal(101, 30, 12, 6)    # ember
pal(102, 24, 8, 28)    # abyss flame
for i in range(103, 112):
    pal(i, 2, 2, 3)    # (spare)

# background: UI / title / ending (112-127)
pal(112, 3, 3, 6)      # message window body
pal(113, 31, 31, 31)   # message window frame
pal(114, 31, 31, 31)   # message text
pal(115, 31, 29, 14)   # title lettering (sun pale)
pal(116, 20, 8, 8)     # (spare)
pal(117, 10, 10, 22)   # (spare)
pal(118, 16, 16, 16)   # (spare)
pal(119, 6, 10, 24)    # dawn sky, upper
pal(120, 14, 18, 30)   # dawn sky, lower
pal(121, 26, 22, 26)   # dawn horizon / harbour light
pal(122, 31, 26, 14)   # dawn sun / ending lettering
pal(123, 4, 4, 8)      # silhouette
pal(124, 5, 5, 10)     # title menu box
pal(125, 28, 28, 28)   # (spare)
pal(126, 12, 12, 12)   # (spare)
pal(127, 24, 24, 24)   # (spare)

for i in range(128, 256):
    pal(i, 0, 0, 0)    # reserved

# ----------------------------------------------------------------
# Tile definitions. id: (name, rows, cmap). Rows keep the
# SCREEN 5 art (hex chars); cmap maps every used character to a
# background palette index (>= 16).
# ----------------------------------------------------------------
T = {}
def tile(tid, name, rows, cmap):
    assert len(rows) == 8 and all(len(r) == 8 for r in rows), (tid, name)
    used = set("".join(rows))
    assert used <= set(cmap), (tid, name, used - set(cmap))
    assert all(v >= 16 for v in cmap.values()), (tid, name)
    T[tid] = (name, rows, cmap)

def solid(ch):
    return [ch * 8] * 8

# --- sky / distant scenery (town, field) ---
tile(0,  "sky_hi",    solid('5'), {'5': 17})
tile(1,  "sky_lo",    solid('4'), {'4': 19})
tile(2,  "sun",       solid('E'), {'E': 21})
tile(3,  "cloud_a", [
    "........",
    "........",
    "..6666..",
    ".666666.",
    "66666666",
    "67777776",
    "........",
    "........"], {'.': 17, '6': 23, '7': 24})
tile(4,  "cloud_b", [
    "........",
    "........",
    "........",
    ".666666.",
    "66666666",
    ".777777.",
    "........",
    "........"], {'.': 17, '6': 23, '7': 24})
tile(5,  "cloud_c", [
    "........",
    "..6666..",
    ".666666.",
    "66666666",
    "67777776",
    "........",
    "........",
    "........"], {'.': 19, '6': 23, '7': 24})
tile(6,  "hill_up", [
    "....DDDD",
    "....DDDD",
    "...DDDDD",
    "...DDDDD",
    "..DDDDDD",
    "..DDDDDD",
    ".DDDDDDD",
    ".DDDDDDD"], {'.': 19, 'D': 25})
tile(7,  "hill_dn", [
    "DDDD....",
    "DDDD....",
    "DDDDD...",
    "DDDDD...",
    "DDDDDD..",
    "DDDDDD..",
    "DDDDDDD.",
    "DDDDDDD."], {'.': 19, 'D': 25})
tile(8,  "hill_top", solid('D'), {'D': 25})

# --- grass terrain (town / field), SOLID ---
tile(16, "grass_top", [
    "3D333D33",
    "33333333",
    "3D333D33",
    "22222222",
    "21222122",
    "22212212",
    "22122222",
    "12222221"], {'3': 33, 'D': 32, '2': 36, '1': 37})
tile(17, "soil_fill", solid('2'), {'2': 36})
tile(18, "soil_deep", [
    "22222222",
    "22122222",
    "22222212",
    "22222222",
    "21222222",
    "22221222",
    "22222222",
    "12222221"], {'2': 36, '1': 37})
tile(19, "grass_top_fy", [
    "3D3E33D3",
    "33333333",
    "3D33E333",
    "22222222",
    "21222122",
    "22212212",
    "22122222",
    "12222221"], {'3': 33, 'D': 32, 'E': 47, '2': 36, '1': 37})
tile(20, "grass_top_fr", [
    "3D3A33D3",
    "33333333",
    "3D33A333",
    "22222222",
    "21222122",
    "22212212",
    "22122222",
    "12222221"], {'3': 33, 'D': 32, 'A': 46, '2': 36, '1': 37})

# --- cave rock terrain, SOLID ---
tile(24, "rock_top", [
    "DDDDDDDD",
    "D888888D",
    "88888888",
    "81888188",
    "88818888",
    "18888818",
    "88888888",
    "88881888"], {'D': 65, '8': 66, '1': 67})
tile(25, "rock_fill", solid('8'), {'8': 66})
tile(26, "rock_deep", [
    "88888888",
    "88188888",
    "88888818",
    "88818888",
    "88888888",
    "18888888",
    "88888188",
    "88888881"], {'8': 66, '1': 67})

# --- tower stone terrain, SOLID ---
tile(32, "stone_top", [
    "FFFFFFFF",
    "FDDDDDDF",
    "DDDDDDDD",
    "DD8DD8DD",
    "DDDDDDDD",
    "D8DDD8DD",
    "DDDDDDDD",
    "DDDD8DDD"], {'F': 83, 'D': 84, '8': 85})
tile(33, "stone_fill", solid('D'), {'D': 84})

# --- final area dark stone terrain, SOLID ---
tile(40, "dark_top", [
    "DDDDDDDD",
    "D111111D",
    "11111111",
    "11D11D11",
    "11111111",
    "1D11111D",
    "11111111",
    "1111D111"], {'D': 97, '1': 98})
tile(41, "dark_fill", solid('1'), {'1': 98})

# --- cave background (non-solid) ---
tile(48, "cave_dark", solid('1'), {'1': 64})
tile(49, "ceil_rock", [
    "88888888",
    "81888188",
    "88818888",
    "18888818",
    "88888888",
    "88881888",
    "88888888",
    "11111111"], {'8': 66, '1': 67})
tile(50, "stalac_a", [
    "11111111",
    "111DD111",
    "111DD111",
    "111DD111",
    "1111D111",
    "1111D111",
    "11111111",
    "11111111"], {'1': 64, 'D': 65})
tile(51, "stalac_b", [
    "11111111",
    "111DD111",
    "1111D111",
    "11111111",
    "11111111",
    "11111111",
    "11111111",
    "11111111"], {'1': 64, 'D': 65})
tile(52, "stalag", [
    "11111111",
    "11111111",
    "11111111",
    "1111D111",
    "1111D111",
    "111DDD11",
    "11DDDDD1",
    "88888888"], {'1': 64, 'D': 65, '8': 66})
tile(53, "crystal_a", [
    "11111111",
    "111E1111",
    "111E1111",
    "11EEE111",
    "11EEE111",
    "1EEEEE11",
    "1EEEEE11",
    "88888888"], {'1': 64, 'E': 68, '8': 66})
tile(54, "crystal_b", [
    "11111111",
    "11111111",
    "111A1111",
    "111A1111",
    "11AAA111",
    "11AAA111",
    "1AAAAA11",
    "88888888"], {'1': 64, 'A': 70, '8': 66})

# --- tower background (non-solid) ---
tile(56, "tower_wall", [
    "88888888",
    "8D888D88",
    "88888888",
    "D888888D",
    "888D8888",
    "88888888",
    "8D888D88",
    "88888888"], {'8': 81, 'D': 82})
tile(57, "tower_beam", [
    "FFFFFFFF",
    "DDDDDDDD",
    "DDDDDDDD",
    "DDDDDDDD",
    "DDDDDDDD",
    "DDDDDDDD",
    "DDDDDDDD",
    "88888888"], {'F': 83, 'D': 84, '8': 85})
tile(58, "tower_window", [
    "8DDDDDD8",
    "8DEEEED8",
    "8DEEEED8",
    "8DEEEED8",
    "8DEEEED8",
    "8DEEEED8",
    "8DEEEED8",
    "8DDDDDD8"], {'8': 85, 'D': 84, 'E': 86})
tile(59, "pillar_l", [
    "8888FDDD",
    "8888FDDD",
    "8888FDDD",
    "8888FDDD",
    "8888FDDD",
    "8888FDDD",
    "8888FDDD",
    "8888FDDD"], {'8': 81, 'F': 83, 'D': 84})
tile(60, "pillar_r", [
    "DDDD8888",
    "DDDD8888",
    "DD8D8888",
    "DDDD8888",
    "DDDD8888",
    "DD8D8888",
    "DDDD8888",
    "DDDD8888"], {'D': 84, '8': 82})
tile(61, "pillar_cap_l", [
    "88FFFFFF",
    "88FDDDDD",
    "88DDDDDD",
    "8888FDDD",
    "8888FDDD",
    "8888FDDD",
    "8888FDDD",
    "8888FDDD"], {'8': 81, 'F': 83, 'D': 84})
tile(62, "pillar_cap_r", [
    "FFFFFF88",
    "DDDDDF88",
    "DDDDDD88",
    "DDDD8888",
    "DDDD8888",
    "DDDD8888",
    "DDDD8888",
    "DDDD8888"], {'F': 83, 'D': 84, '8': 82})
# tower boss door (dark wooden door in a stone frame)
tile(63, "door_frame_t", [
    "FFFFFFFF",
    "FDDDDDDF",
    "FD1111DF",
    "FD1111DF",
    "8D1111D8",
    "8D1111D8",
    "8D1111D8",
    "8D1111D8"], {'F': 83, 'D': 84, '1': 59, '8': 85})
tile(64, "door_side_l", [
    "FDD88888",
    "FDD81111",
    "FDD81118",
    "FDD81111",
    "FDD81118",
    "FDD81111",
    "FDD81118",
    "FDD81111"], {'F': 83, 'D': 84, '8': 85, '1': 59})
tile(65, "door_mid", [
    "88111188",
    "81111118",
    "81181118",
    "81111118",
    "81181118",
    "81111118",
    "81181118",
    "81111118"], {'8': 85, '1': 59})
tile(66, "door_side_r", [
    "88888DDF",
    "11118DDF",
    "81118DDF",
    "11118DDF",
    "81118DDF",
    "11118DDF",
    "81118DDF",
    "11118DDF"], {'8': 85, 'D': 84, 'F': 83, '1': 59})

# --- town buildings (non-solid, pale) ---
tile(72, "wall_cream", [
    "99999999",
    "9F999999",
    "99999999",
    "999999F9",
    "99999999",
    "99F99999",
    "99999999",
    "99999F99"], {'9': 49, 'F': 48})
tile(73, "wall_cream_win", [
    "99999999",
    "99FFFF99",
    "99FEEF99",
    "99FEEF99",
    "99FEEF99",
    "99FFFF99",
    "99999999",
    "99999999"], {'9': 49, 'F': 57, 'E': 58})
tile(74, "wall_orange", [
    "77777777",
    "77977777",
    "77777777",
    "77777977",
    "77777777",
    "97777777",
    "77777777",
    "77797777"], {'7': 52, '9': 51})
tile(75, "wall_orange_win", [
    "77777777",
    "77FFFF77",
    "77FEEF77",
    "77FEEF77",
    "77FEEF77",
    "77FFFF77",
    "77777777",
    "77777777"], {'7': 52, 'F': 57, 'E': 58})
tile(76, "roof_tile", [
    "FFFFFFFF",
    "77777777",
    "77777777",
    "77777777",
    "77777777",
    "77777777",
    "88888888",
    "88888888"], {'F': 54, '7': 55, '8': 56})
tile(77, "roof_left", [
    "FFFFFFFF",
    "77777777",
    "77777777",
    "77777777",
    "77777777",
    "77777777",
    "88888888",
    "44888888"], {'F': 54, '7': 55, '8': 56, '4': 19})
tile(78, "roof_right", [
    "FFFFFFFF",
    "77777777",
    "77777777",
    "77777777",
    "77777777",
    "77777777",
    "88888888",
    "88888844"], {'F': 54, '7': 55, '8': 56, '4': 19})
tile(79, "door_cream_t", [
    "99999999",
    "99988889",
    "99981189",
    "99988889",
    "99988889",
    "99988889",
    "99988889",
    "99988889"], {'9': 49, '8': 59, '1': 45})
tile(80, "door_cream_b", [
    "99988889",
    "99988889",
    "99988E89",
    "99988889",
    "99988889",
    "99988889",
    "99988889",
    "99988889"], {'9': 49, '8': 59, 'E': 63})
tile(81, "door_orange_t", [
    "77777777",
    "77788887",
    "77781187",
    "77788887",
    "77788887",
    "77788887",
    "77788887",
    "77788887"], {'7': 52, '8': 59, '1': 45})
tile(82, "door_orange_b", [
    "77788887",
    "77788887",
    "77788E87",
    "77788887",
    "77788887",
    "77788887",
    "77788887",
    "77788887"], {'7': 52, '8': 59, 'E': 63})
# weapon-shop stall
tile(83, "awning", [
    "AAAAAAAA",
    "A6A6A6A6",
    "AAAAAAAA",
    "A6A6A6A6",
    "AAAAAAAA",
    "88888888",
    "44444444",
    "44444444"], {'A': 60, '6': 61, '8': 56, '4': 19})
tile(84, "sign", [
    "44444444",
    "44EEEE44",
    "44E11E44",
    "44EEEE44",
    "44444444",
    "44444444",
    "44444444",
    "44444444"], {'4': 19, 'E': 44, '1': 45})
tile(85, "counter", [
    "FFFFFFFF",
    "88888888",
    "81888188",
    "88888888",
    "81888188",
    "88888888",
    "88888888",
    "33333333"], {'F': 54, '8': 59, '1': 45, '3': 33})
tile(86, "stall_pole", [
    "44488444",
    "44488444",
    "44488444",
    "44488444",
    "44488444",
    "44488444",
    "44488444",
    "44488444"], {'4': 19, '8': 59})

# --- field decoration (non-solid) ---
tile(88, "leaves_a", [
    "44444444",
    "44333344",
    "43333334",
    "33323333",
    "33333333",
    "33233323",
    "33333333",
    "33333333"], {'4': 19, '3': 34, '2': 42})
tile(89, "leaves_b", [
    "33333333",
    "32333233",
    "33333333",
    "43333334",
    "44333344",
    "44433444",
    "44444444",
    "44444444"], {'3': 34, '2': 42, '4': 19})
tile(90, "trunk", [
    "44488444",
    "44488444",
    "44488444",
    "44488444",
    "44488444",
    "44488444",
    "44488444",
    "44488444"], {'4': 19, '8': 45})
tile(91, "trunk_base", [
    "44488444",
    "44488444",
    "44888844",
    "44888844",
    "48888884",
    "48888884",
    "33333333",
    "33333333"], {'4': 19, '8': 45, '3': 33})
tile(92, "rock_field", [
    "44444444",
    "44444444",
    "44444444",
    "44DDDD44",
    "4DDDDDD4",
    "4DDFDDD4",
    "4DDDDDD4",
    "33333333"], {'4': 19, 'D': 39, 'F': 43, '3': 33})

# --- final area background (non-solid) ---
tile(96, "dark_wall", [
    "11111111",
    "1D111D11",
    "11111111",
    "D111111D",
    "111D1111",
    "11111111",
    "1D111D11",
    "11111111"], {'1': 98, 'D': 97})
tile(97, "blackdoor_frame_t", [
    "DDDDDDDD",
    "D111111D",
    "D1A11A1D",
    "D111111D",
    "11111111",
    "11111111",
    "11111111",
    "11111111"], {'D': 97, '1': 98, 'A': 101})
tile(98, "blackdoor", [
    "11111111",
    "11D11D11",
    "11111111",
    "11D11D11",
    "1111A111",
    "11D11D11",
    "11111111",
    "11D11D11"], {'1': 100, 'D': 97, 'A': 101})
tile(99, "dark_pillar", [
    "1111DDD1",
    "1111DDD1",
    "1111D8D1",
    "1111DDD1",
    "1111DDD1",
    "1111D8D1",
    "1111DDD1",
    "1111DDD1"], {'1': 98, 'D': 97, '8': 99})
tile(100, "ember", [
    "11111111",
    "11A11111",
    "11111111",
    "111111A1",
    "11111111",
    "1A111111",
    "11111111",
    "11111111"], {'1': 96, 'A': 101})

# ----------------------------------------------------------------
# Attributes: bit0 of tile_attr = solid. tile_flat: 0xFF =
# patterned (draw with HMMM), otherwise the palette index a
# flat tile is filled with (HMMV). A tile may be flat only if
# every dot has the same index.
# ----------------------------------------------------------------
SOLID = {16, 17, 18, 19, 20, 24, 25, 26, 32, 33, 40, 41}

def flat_of(tid):
    if tid not in T:
        return None
    _, rows, cmap = T[tid]
    vals = {cmap[ch] for row in rows for ch in row}
    return vals.pop() if len(vals) == 1 else None

def main():
    gfx = bytearray()
    # Sheet order: the sheet is a bitmap, so bytes run line by
    # line -- for each block of 32 tiles, for each of the 8
    # lines, the 32 tiles' line slices side by side (256 bytes
    # per sheet line, one byte per dot).
    for block in range(8):            # 8 sheet rows of 32 tiles
        for line in range(8):
            for ti in range(32):
                tid = block * 32 + ti
                if tid in T:
                    _, rows, cmap = T[tid]
                    r = rows[line]
                    gfx.extend(cmap[ch] for ch in r)
                else:
                    gfx.extend([96] * 8)   # undefined tile: void
    assert len(gfx) == 16384, len(gfx)
    with open("tilegfx.bin", "wb") as f:
        f.write(gfx)
    with open("tile_tables.inc", "w") as f:
        f.write("; generated by gen_tiles.py -- do not edit\n")
        f.write("tile_attr::\n")
        for i in range(0, 256, 16):
            vals = ", ".join(f"0x{(1 if t in SOLID else 0):02X}"
                             for t in range(i, i + 16))
            f.write(f"\t\tdefb\t\t{vals}\n")
        f.write("tile_flat::\n")
        for i in range(0, 256, 16):
            vals = ", ".join(
                f"0x{(flat_of(t) if flat_of(t) is not None else 0xFF):02X}"
                for t in range(i, i + 16))
            f.write(f"\t\tdefb\t\t{vals}\n")
    with open("palette.inc", "w") as f:
        f.write("; generated by gen_tiles.py -- do not edit\n")
        f.write("; EPAL palette: 256 entries x (R, G, B), 5 bits each\n")
        f.write("pal_data::\n")
        for i in range(0, 256, 6):
            vals = ", ".join(
                f"0x{v:02X}" for t in range(i, min(i + 6, 256))
                for v in PAL[t])
            f.write(f"\t\tdefb\t\t{vals}\n")
    print(f"tiles defined: {len(T)} (ids {min(T)}..{max(T)}), "
          f"tilegfx.bin = {len(gfx)} bytes, palette entries: {len(PAL)}")

if __name__ == "__main__":
    main()
