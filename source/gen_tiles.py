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
pal(72, 10, 20, 28)    # VER 1.4: water, mid
pal(73, 18, 29, 31)    # VER 1.4: water, light
pal(74, 26, 31, 31)    # VER 1.4: water foam
pal(75, 6, 13, 23)     # VER 1.4: water, deep
for i in range(76, 80):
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
# VER 1.3 additions (indices 128-255 were reserved in VER 1.2).
# Sprite entries 0-15 and every VER 1.2 background entry keep
# their values; only new entries are defined here.
# ----------------------------------------------------------------
# sky gradient, one entry per map row 0..20 (indices 128..148):
# deep blue at the top easing into the pale horizon colour.
def _lerp(a, b, t):
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))

_SKY_KEYS = [(0, (2, 10, 25)), (6, (5, 14, 28)), (12, (9, 19, 30)),
             (17, (14, 23, 31)), (20, (20, 26, 31))]
for _r in range(21):
    for _i in range(len(_SKY_KEYS) - 1):
        _r0, _c0 = _SKY_KEYS[_i]
        _r1, _c1 = _SKY_KEYS[_i + 1]
        if _r0 <= _r <= _r1:
            pal(128 + _r, *_lerp(_c0, _c1, (_r - _r0) / (_r1 - _r0)))
            break

pal(149, 24, 19, 13)   # cream brick, dark shade
pal(150, 31, 28, 21)   # cream brick, lightest
pal(151, 17, 13, 9)    # cream edge, deep shadow line
pal(152, 21, 12, 5)    # orange brick, dark shade
pal(153, 31, 24, 16)   # orange brick, light shade
pal(154, 14, 8, 3)     # orange edge, deep shadow line
pal(155, 28, 20, 12)   # soil strata, light band
pal(156, 9, 5, 2)      # soil strata, deep band
pal(157, 24, 24, 27)   # cave rock facet light
pal(158, 13, 13, 16)   # tower ashlar mortar
pal(159, 5, 5, 7)      # dark stone mortar
pal(160, 11, 7, 3)     # wood plank dark
pal(161, 18, 28, 12)   # leaf bright
pal(162, 31, 18, 6)    # ember glow
pal(163, 26, 21, 14)   # cream brick, mid-dark shade
pal(164, 23, 14, 6)    # orange brick, mid-dark shade

# ----------------------------------------------------------------
# VER 1.3.1 additions: the satellite (a pale moon visible in the
# daytime sky -- this is not Earth). Silvery blue-white body,
# lit from the upper left, shading falling off to the lower
# right, with maria and craters. Indices 165-172 were reserved.
# ----------------------------------------------------------------
pal(165, 29, 30, 31)   # moon bright (lit limb)
pal(166, 25, 26, 29)   # moon light
pal(167, 20, 22, 27)   # moon mid
pal(168, 15, 18, 24)   # moon shade
pal(169, 11, 14, 20)   # moon deep (terminator)
pal(170, 17, 19, 25)   # crater floor
pal(171, 12, 15, 21)   # crater shadow
pal(172, 27, 28, 30)   # crater rim light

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
    "3D33D3D3",
    "D333D333",
    "33333333",
    "22222222",
    "21222122",
    "22212212",
    "22122222",
    "12222221"], {'3': 33, 'D': 32, '2': 36, '1': 37})
tile(17, "soil_fill", solid('2'), {'2': 36})
tile(18, "soil_deep", [
    "22222222",
    "22122222",
    "22222222",
    "22212222",
    "22222222",
    "22122222",
    "22222122",
    "22222222"], {'2': 36, '1': 37})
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
    "DFF8888D",
    "8FF88818",
    "88888188",
    "88188888",
    "18888F88",
    "88888888",
    "88881888"], {'D': 65, '8': 66, '1': 67, 'F': 157})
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
    "FDD8DDDF",
    "DDD8DDDD",
    "DDD8DD8D",
    "88888888",
    "FDD8DDDF",
    "DDD8DDDD",
    "DDD8DD8D"], {'F': 83, 'D': 84, '8': 158})
tile(33, "stone_fill", solid('D'), {'D': 84})

# --- final area dark stone terrain, SOLID ---
tile(40, "dark_top", [
    "DDDDDDDD",
    "D118111D",
    "11181111",
    "1118111D",
    "88888888",
    "D118111D",
    "11181111",
    "1118111D"], {'D': 97, '1': 98, '8': 159})
tile(41, "dark_fill", solid('1'), {'1': 98})

# --- cave background (non-solid) ---
tile(48, "cave_dark", solid('1'), {'1': 64})
tile(49, "ceil_rock", [
    "F8888888",
    "88818888",
    "881888F8",
    "18888888",
    "888F8888",
    "88888818",
    "88888888",
    "11111111"], {'8': 66, '1': 67, 'F': 157})
tile(50, "stalac_a", [
    "11111111",
    "111FD111",
    "111FD111",
    "111FD111",
    "1111D111",
    "1111D111",
    "11111111",
    "11111111"], {'1': 64, 'D': 65, 'F': 157})
tile(51, "stalac_b", [
    "11111111",
    "111FD111",
    "1111D111",
    "11111111",
    "11111111",
    "11111111",
    "11111111",
    "11111111"], {'1': 64, 'D': 65, 'F': 157})
tile(52, "stalag", [
    "11111111",
    "11111111",
    "11111111",
    "1111D111",
    "111FD111",
    "111FDD11",
    "11FDDDD1",
    "88888888"], {'1': 64, 'D': 65, '8': 66, 'F': 157})
tile(53, "crystal_a", [
    "11111111",
    "111E1111",
    "111W1111",
    "11EWE111",
    "11EEE111",
    "1EEEEE11",
    "1EEEEE11",
    "88888888"], {'1': 64, 'E': 68, '8': 66, 'W': 23})
tile(54, "crystal_b", [
    "11111111",
    "11111111",
    "111A1111",
    "111W1111",
    "11AWA111",
    "11AAA111",
    "1AAAAA11",
    "88888888"], {'1': 64, 'A': 70, '8': 66, 'W': 23})

# --- VER 1.4: cave doors, water, field paths (non-solid
# except the path surface) ---
tile(67, "cave_door_dark", [
    "11111111",
    "11111111",
    "11111111",
    "111D1111",
    "11111111",
    "111111D1",
    "11D11111",
    "11111111"], {'1': 64, 'D': 67})
tile(68, "cave_door_top", [
    "DFF8888D",
    "8FF88818",
    "88888188",
    "88188888",
    "18881F81",
    "11111111",
    "11111111",
    "11111111"], {'D': 65, '8': 66, '1': 64, 'F': 157})
tile(27, "water_surf", [
    "FFFFFFFF",
    "FAFAFAFA",
    "AAAAAAAA",
    "AA1AAAAA",
    "AAAAAAA1",
    "AAA1AAAA",
    "AAAA1AAA",
    "AAAAAAAA"], {'F': 74, 'A': 72, '1': 73})
tile(28, "water_fall", [
    "A1AA1AA1",
    "A1AA1AA1",
    "AA1AA1A1",
    "AA1AAA11",
    "A1AA1AA1",
    "A1A1AA11",
    "AA1AA1A1",
    "AA11AA11"], {'A': 72, '1': 73})
tile(21, "path_surf", [
    "LDDDDDDL",
    "DDDDDDDD",
    "D1DDDD1D",
    "DDDDDDDD",
    "22222222",
    "22122212",
    "22222222",
    "12222221"], {'L': 33, 'D': 35, '1': 37, '2': 36})

# --- tower background (non-solid) ---
tile(56, "tower_wall", [
    "88888888",
    "8D888D88",
    "88888888",
    "DDDDDDDD",
    "888D8888",
    "88888888",
    "8D888D88",
    "88888888"], {'8': 81, 'D': 158})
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
    "99FEFF99",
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
    "77FEFF77",
    "77FEEF77",
    "77FFFF77",
    "77777777",
    "77777777"], {'7': 52, 'F': 57, 'E': 58})
tile(76, "roof_tile", [
    "FFFFFFFF",
    "77777777",
    "78787878",
    "77777777",
    "77777777",
    "78787878",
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
    "99981889",
    "99988889",
    "99981889",
    "99988889",
    "99981889",
    "99988889"], {'9': 49, '8': 59, '1': 160})
tile(80, "door_cream_b", [
    "99981889",
    "99988889",
    "99988E89",
    "99981889",
    "99988889",
    "99981889",
    "99988889",
    "99988889"], {'9': 49, '8': 59, 'E': 63, '1': 160})
tile(81, "door_orange_t", [
    "77777777",
    "77788887",
    "77781887",
    "77788887",
    "77781887",
    "77788887",
    "77781887",
    "77788887"], {'7': 52, '8': 59, '1': 160})
tile(82, "door_orange_b", [
    "77781887",
    "77788887",
    "77788E87",
    "77781887",
    "77788887",
    "77781887",
    "77788887",
    "77788887"], {'7': 52, '8': 59, 'E': 63, '1': 160})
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
    "18888881",
    "33333333"], {'F': 54, '8': 59, '1': 160, '3': 33})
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
# VER 1.3: procedural tiles. ptile() takes a pixel function
# fn(x, y) -> palette index (16-255) and registers the tile.
# A tiny deterministic hash provides per-dot / per-brick
# variation so repeated tiles do not look stamped.
# ----------------------------------------------------------------
def _hash(x, y, seed):
    v = (x * 374761393 + y * 668265263 + seed * 974634211) & 0xFFFFFFFF
    v = ((v ^ (v >> 13)) * 1274126177) & 0xFFFFFFFF
    return (v ^ (v >> 16)) & 0xFF


def ptile(tid, name, fn):
    rows = []
    cmap = {}
    chars = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"
    rev = {}
    for y in range(8):
        row = ""
        for x in range(8):
            v = fn(x, y)
            assert 16 <= v <= 255, (tid, name, x, y, v)
            if v not in rev:
                rev[v] = chars[len(rev)]
                cmap[rev[v]] = v
            row += rev[v]
        rows.append(row)
    tile(tid, name, rows, cmap)


def sky_grad(row):
    return 128 + row


# --- sky gradient flats: tile 101+r is the flat sky of row r ---
for _r in range(21):
    ptile(101 + _r, f"sky_grad_{_r}", lambda x, y, r=_r: sky_grad(r))


# --- clouds keyed to their map row (dot colour = that row) ---
def _cloud(rows_art, bg):
    def fn(x, y):
        ch = rows_art[y][x]
        if ch == '.':
            return bg
        return 23 if ch == '6' else 24
    return fn

_CLOUD_A = ["........", "........", "..6666..", ".666666.",
            "66666666", "67777776", "........", "........"]
_CLOUD_B = ["........", "........", "........", ".666666.",
            "66666666", ".777777.", "........", "........"]
ptile(122, "cloud_a_r4", _cloud(_CLOUD_A, sky_grad(4)))
ptile(123, "cloud_a_r6", _cloud(_CLOUD_A, sky_grad(6)))
ptile(124, "cloud_b_r3", _cloud(_CLOUD_B, sky_grad(3)))
ptile(125, "cloud_b_r5", _cloud(_CLOUD_B, sky_grad(5)))


# --- VER 1.4: a dirt path receding into the distance, keyed
# to its map row (the strip narrows as it climbs), and a
# wooden signpost, also row-keyed. Field path 1 stands on
# the row-20 ground (steps at rows 19/18), path 2 on the
# row-19 ground (steps at rows 18/17). ---
def _path_step(r, wide):
    def fn(x, y):
        if wide:
            inside = 1 <= x <= 6
        else:
            inside = 2 <= x <= 5
        if not inside:
            return sky_grad(r)
        if x in (1, 6) or (not wide and x in (2, 5)):
            return 36                    # trampled edge
        if (x * 3 + y * 5 + r) % 7 == 0:
            return 37                    # a darker print
        return 35                        # packed dirt
    return fn

ptile(242, "path_wide_r19", _path_step(19, True))
ptile(243, "path_far_r18", _path_step(18, False))
ptile(244, "path_wide_r18", _path_step(18, True))
ptile(245, "path_far_r17", _path_step(17, False))


def _signpost(r):
    def fn(x, y):
        if 1 <= y <= 3 and 1 <= x <= 6:
            if y == 1 or y == 3 or x == 1 or x == 6:
                return 45                # board frame
            return 44 if (x, y) != (4, 2) else 35   # board + nail
        if y >= 3 and x in (3, 4):
            return 45                    # post
        return sky_grad(r)
    return fn

ptile(246, "sign_r19", _signpost(19))
ptile(247, "sign_r18", _signpost(18))
ptile(248, "sign_r20", _signpost(20))


# --- distant hills keyed to their map row ---
def _hill(art):
    def make(r):
        def fn(x, y):
            ch = art[y][x]
            if ch == '.':
                return sky_grad(r)
            # hill body: lit near the top, shaded lower
            return 25 if y < 5 else 26
        return fn
    return make

_HILL_UP = ["....DDDD", "....DDDD", "...DDDDD", "...DDDDD",
            "..DDDDDD", "..DDDDDD", ".DDDDDDD", ".DDDDDDD"]
_HILL_DN = ["DDDD....", "DDDD....", "DDDDD...", "DDDDD...",
            "DDDDDD..", "DDDDDD..", "DDDDDDD.", "DDDDDDD."]
_HILL_TOP = ["DDDDDDDD"] * 8
# ids: top 126+r (r 13..20), up 134+r, dn 142+r
for _r in range(13, 21):
    ptile(126 + (_r - 13), f"hill_top_r{_r}", _hill(_HILL_TOP)(_r))
    ptile(134 + (_r - 13), f"hill_up_r{_r}", _hill(_HILL_UP)(_r))
    ptile(142 + (_r - 13), f"hill_dn_r{_r}", _hill(_HILL_DN)(_r))


# --- roof edge tiles keyed to their map row (sky corner) ---
def _roof_edge(left, r):
    def fn(x, y):
        # body of the VER 1.2 roof tile
        if y == 0:
            return 54
        if y < 6:
            return 55
        if y < 8 and not (y == 7 and ((left and x < 2) or
                                      (not left and x > 5))):
            return 56
        return sky_grad(r)
    return fn

for _i, _r in enumerate((10, 11, 12)):
    ptile(150 + _i, f"roof_l_r{_r}", _roof_edge(True, _r))
    ptile(153 + _i, f"roof_r_r{_r}", _roof_edge(False, _r))


# --- weapon stall tiles keyed to their map row ---
def _awning(r):
    def fn(x, y):
        if y < 5:
            return 60 if (x + (y % 2)) % 2 == 0 else 61
        if y == 5:
            return 56
        return sky_grad(r)
    return fn

ptile(156, "awning_r16", _awning(16))


def _sign(r):
    def fn(x, y):
        if 1 <= y <= 3 and 2 <= x <= 5:
            if y == 2 and x == 3:
                return 45
            return 44
        return sky_grad(r) if y < 4 else 62
    return fn

ptile(157, "sign_r17", _sign(17))


def _pole(r):
    def fn(x, y):
        if x in (3, 4):
            return 59
        return sky_grad(r)
    return fn

ptile(158, "pole_r17", _pole(17))
ptile(159, "pole_r18", _pole(18))


# --- trees keyed to the surface row sr of their site ---
_LEAVES_A = ["........", "...DDDD.", ".DDDDDD.", "DDDDDDDD",
             "DDDDDDDD", "DD.DDDDD", "DDDDDDDD", "DDDDDDDD"]
_LEAVES_B = ["DDDDDDDD", "D.DDDDDD", "DDDDDDDD", "DDDDDDDD",
             "DDDDD.DD", "DDDDDDDD", "........", "........"]


def _leaves(art, r, seed):
    def fn(x, y):
        ch = art[y][x]
        if ch == '.':
            return sky_grad(r)
        h = _hash(x, y, seed)
        if h < 22:
            return 161          # bright leaf fleck
        if h > 228:
            return 42           # deep leaf shade
        return 34
    return fn


def _trunk(r, base):
    def fn(x, y):
        if base and y >= 6:
            return 33
        if x in (3, 4) or (base and y >= 4 and 2 <= x <= 5):
            return 45 if x == 3 else 160
        return sky_grad(r)
    return fn


# ids: for sr in (17,18,19,21): a=160+k*4, b=+1, trunk=+2, base=+3
for _k, _sr in enumerate((17, 18, 19, 21)):
    _b = 160 + _k * 4
    ptile(_b, f"leaves_a_sr{_sr}", _leaves(_LEAVES_A, _sr - 4, _sr))
    ptile(_b + 1, f"leaves_b_sr{_sr}", _leaves(_LEAVES_B, _sr - 3, _sr + 7))
    ptile(_b + 2, f"trunk_sr{_sr}", _trunk(_sr - 2, False))
    ptile(_b + 3, f"trunk_base_sr{_sr}", _trunk(_sr - 1, True))


# --- field boulders keyed to the row above the surface ---
def _rock_field(r):
    def fn(x, y):
        if y == 7:
            return 33
        if y >= 3 and 2 <= x <= 6 and (y > 3 or 3 <= x <= 5):
            if (x, y) == (4, 4):
                return 43
            return 39 if y < 6 else 40
        return sky_grad(r)
    return fn

for _i, _r in enumerate((20, 16, 15)):
    ptile(176 + _i, f"rock_field_r{_r}", _rock_field(_r))


# --- brickwork (VER 1.3 buildings) ---
# An 8x8 tile holds two 4-dot courses. Running bond: course 0
# has its vertical joint at x=7, course 1 at x=3, so bricks
# read 8 dots long with 1-dot mortar lines. Each brick face
# takes one of three shades by hash; sparse speckle breaks
# the repetition. Edge tiles shade the outer columns
# (shadow on the left, light on the right) and the bottom
# row tiles carry a dark base line.

_NOISE_CACHE = {}


def _noise_tab(seed):
    """64 deterministic pseudo-random bytes (LCG), one per dot
    of an 8x8 tile. Used for speckle so the dots do not form
    correlated bands the way a cheap arithmetic hash does at
    small coordinate ranges."""
    if seed not in _NOISE_CACHE:
        v = (seed * 2654435761 + 97) & 0xFFFFFFFF
        tab = []
        for _ in range(64):
            v = (v * 1664525 + 1013904223) & 0xFFFFFFFF
            tab.append((v >> 24) & 0xFF)
        _NOISE_CACHE[seed] = tab
    return _NOISE_CACHE[seed]

def _brick(palset, variant, edge=0, base=False):
    light, mid, dark, mortar, eline = palset

    def fn(x, y):
        course = y // 4
        ly = y % 4
        if ly == 3:
            c = mortar
        else:
            bx = (x + (4 if course else 0)) // 8
            shade = _hash(bx + course * 3, variant, 51) % 3
            c = (light, mid, dark)[shade]
            h = _hash(x, y, 77 + variant)
            if h < 22:
                c = dark if c != dark else mid
            elif h > 232:
                c = light if c != light else mid
            joint = 7 if course == 0 else 3
            if x == joint:
                c = mortar
        if edge < 0:            # left edge: falling into shadow
            if x == 0:
                c = eline
            elif x == 1:
                c = dark
        elif edge > 0:          # right edge: catching the light
            if x == 7:
                c = light
            elif x == 6:
                c = light if c == dark else c
        if base and y >= 6:
            c = dark if y == 6 else eline
        return c
    return fn

_CREAM = (48, 49, 163, 50, 151)
_ORANGE = (51, 52, 164, 53, 154)
# cream: 179-181 fills, 182 edge_l, 183 edge_r,
#        184-186 bottom fills, 187 bottom_l, 188 bottom_r
for _v in range(3):
    ptile(179 + _v, f"brick_cr_{_v}", _brick(_CREAM, _v))
    ptile(184 + _v, f"brick_cr_bot_{_v}", _brick(_CREAM, _v, base=True))
ptile(182, "brick_cr_l", _brick(_CREAM, 3, edge=-1))
ptile(183, "brick_cr_r", _brick(_CREAM, 4, edge=1))
ptile(187, "brick_cr_bot_l", _brick(_CREAM, 5, edge=-1, base=True))
ptile(188, "brick_cr_bot_r", _brick(_CREAM, 6, edge=1, base=True))
# orange: 189-191 fills, 192 edge_l, 193 edge_r,
#         194-196 bottom fills, 197 bottom_l, 198 bottom_r
for _v in range(3):
    ptile(189 + _v, f"brick_or_{_v}", _brick(_ORANGE, _v))
    ptile(194 + _v, f"brick_or_bot_{_v}", _brick(_ORANGE, _v, base=True))
ptile(192, "brick_or_l", _brick(_ORANGE, 3, edge=-1))
ptile(193, "brick_or_r", _brick(_ORANGE, 4, edge=1))
ptile(197, "brick_or_bot_l", _brick(_ORANGE, 5, edge=-1, base=True))
ptile(198, "brick_or_bot_r", _brick(_ORANGE, 6, edge=1, base=True))


# --- solid fill variants (texture only; same attributes) ---
def _soil_var(seed):
    dash_y = (seed * 3 + 2) % 8
    dash_x = (seed * 5 + 1) % 5

    tab = _noise_tab(seed + 300)

    def fn(x, y):
        h = tab[y * 8 + x]
        c = 36
        if h < 55:
            c = 37              # dark speckle
        elif h > 225:
            c = 35              # light speckle
        if y == dash_y and dash_x <= x <= dash_x + 2:
            c = 155             # one short strata dash per tile
        if y == (dash_y + 4) % 8 and x == (dash_x + 3) % 8:
            c = 156             # and a single deep dot
        return c
    return fn

ptile(203, "soil_fill_b", _soil_var(1))
ptile(204, "soil_fill_c", _soil_var(2))


def _rock_var(seed):
    tab = _noise_tab(seed + 320)

    def fn(x, y):
        c = 66
        h = tab[y * 8 + x]
        if h < 26:
            c = 157             # facet light
        elif h > 224:
            c = 67              # facet dark
        if (x + y + seed) % 7 == 0:
            c = 67              # crack flecks
        return c
    return fn

ptile(205, "rock_fill_b", _rock_var(3))
ptile(206, "rock_fill_c", _rock_var(4))


def _stone_var(seed):
    def fn(x, y):
        # ashlar: wide blocks, mortar every 4 rows, joints offset
        if y % 4 == 3:
            return 158
        joint = 5 if (y // 4) % 2 == 0 else 1
        if x == joint:
            return 158
        h = _hash(x, y, seed)
        if h < 20:
            return 83
        if h > 235:
            return 85
        return 84
    return fn

ptile(207, "stone_fill_b", _stone_var(5))


def _dark_var(seed):
    def fn(x, y):
        if y % 4 == 3:
            return 159
        joint = 2 if (y // 4) % 2 == 0 else 6
        if x == joint:
            return 159
        return 97 if _hash(x, y, seed) < 30 else 98
    return fn

ptile(208, "dark_fill_b", _dark_var(6))


def _soil_deep_var(seed):
    tab = _noise_tab(seed + 340)

    def fn(x, y):
        h = tab[y * 8 + x]
        c = 36
        if h < 70:
            c = 37
        elif h > 232:
            c = 156
        return c
    return fn

ptile(209, "soil_deep_b", _soil_deep_var(1))
ptile(210, "soil_deep_c", _soil_deep_var(2))


def _grass_top_var(seed):
    def fn(x, y):
        if y == 0:
            return 32 if (x + seed) % 3 == 0 else 33
        if y == 1:
            return 32 if (x * 2 + seed) % 5 == 0 else 33
        if y == 2:
            return 33
        if y == 3:
            return 36
        h = _noise_tab(seed + 360)[y * 8 + x]
        return 37 if h < 48 else 36
    return fn

ptile(211, "grass_top_b", _grass_top_var(1))
ptile(212, "grass_top_c", _grass_top_var(2))


# --- the satellite (VER 1.3.1) ---
# The daytime moon of this world, drawn on a virtual canvas
# and cut into row-keyed tiles: dots outside the disc take the
# sky gradient colour of the tile's own map row, like the
# clouds and hills, so the disc sits seamlessly in the sky.
# Big moon: 40x40 canvas, placed at map cols 24-28, rows 1-5
# (tile ids 213-237). Small companion moon: 16x16 at map
# rows 2-3 (ids 238-241). Light falls from the upper left.
import math as _math


def _moon_dot(gx, gy, size, maria, craters):
    """Moon palette index at canvas dot (gx, gy), or None
    for sky."""
    c = (size - 1) / 2.0
    R = size / 2.0 - 1.5
    dx, dy = gx - c, gy - c
    d = _math.hypot(dx, dy)
    if d > R + 0.9:
        return None
    if d > R - 0.4:
        # soft limb: dither the edge against the sky
        return 167 if _hash(gx, gy, 913) < 150 else None
    s = (dx + dy) / (2.0 * R)      # -1 lit side .. +1 dark side
    if s < -0.30:
        col = 165
    elif s < 0.22:
        col = 166
    elif s < 0.55:
        col = 167
    elif s < 0.82:
        col = 168
    else:
        col = 169
    # craters: the floor is darker on the side away from the
    # light; a broken bright rim arc catches light on that
    # same outer edge
    for cx, cy, cr in craters:
        cd = _math.hypot(gx - cx, gy - cy)
        t = (gx - cx) + (gy - cy)
        if cd < cr:
            return 170 if t < 0 else 171
        if cd < cr + 1.1 and t >= 0 and _hash(gx, gy, 733) < 190:
            return 172
    # maria: broad soft patches, one shade step down
    for mx, my, mr in maria:
        md = _math.hypot(gx - mx, gy - my)
        if md < mr:
            if md < mr * 0.7 or _hash(gx, gy, 517) < 170:
                col = {165: 166, 166: 167, 167: 168,
                       168: 169, 169: 169}[col]
            break
    return col


def _moon_tile(size, ox, oy, row, maria, craters):
    def fn(x, y):
        v = _moon_dot(ox + x, oy + y, size, maria, craters)
        return sky_grad(row) if v is None else v
    return fn


_BIG_MARIA = [(13, 12, 7.5), (26, 27, 6.5), (29, 13, 4.5)]
_BIG_CRATERS = [(11, 24, 3.2), (24, 9, 2.6), (17, 30, 2.2),
                (30, 21, 1.8), (13, 7, 1.6)]
for _r in range(1, 6):
    for _dc in range(5):
        ptile(213 + (_r - 1) * 5 + _dc, f"moon_r{_r}c{_dc}",
              _moon_tile(40, _dc * 8, (_r - 1) * 8, _r,
                         _BIG_MARIA, _BIG_CRATERS))

_SMALL_MARIA = [(6, 5, 3.6)]
_SMALL_CRATERS = [(5, 10, 1.9), (10, 5, 1.5)]
for _r in range(2, 4):
    for _dc in range(2):
        ptile(238 + (_r - 2) * 2 + _dc, f"moon2_r{_r}c{_dc}",
              _moon_tile(16, _dc * 8, (_r - 2) * 8, _r,
                         _SMALL_MARIA, _SMALL_CRATERS))

# ----------------------------------------------------------------
# VER 1.5: background animation phase variants, the wooden
# palisade for outdoor dead ends, and the descending path
# steps. The animator in main.asm keeps the base tiles in the
# maps and re-copies the phase variant over each animated
# cell of the scroll ring when the phase advances (fast
# family: 8 frames per phase, 4 phases; slow family: 16
# frames per phase, 2 phases). ANIM_FAST / ANIM_SLOW below
# are emitted into tile_tables.inc as anim_fast_table /
# anim_slow_table (bank 2, read via data.sym).
# ----------------------------------------------------------------
# water surface (base tile 27): the foam line and the
# sparkles drift right as the phase advances.
_WSURF = [[74, 74, 74, 74, 74, 74, 74, 74],
          [74, 72, 74, 72, 74, 72, 74, 72],
          [72, 72, 72, 72, 72, 72, 72, 72],
          [72, 72, 73, 72, 72, 72, 72, 72],
          [72, 72, 72, 72, 72, 72, 72, 73],
          [72, 72, 72, 73, 72, 72, 72, 72],
          [72, 72, 72, 72, 72, 73, 72, 72],
          [72, 72, 72, 72, 72, 72, 72, 72]]


def _water_surf(k):
    def fn(x, y):
        if y < 2:
            return _WSURF[y][(x - 2 * k) % 8]
        return _WSURF[y][(x - k) % 8]
    return fn


for _k in (1, 2, 3):
    ptile(36 + _k, f"water_surf_p{_k}", _water_surf(_k))

# waterfall (base tile 28): the streaks roll downward.
_WFALL = ["A1AA1AA1", "A1AA1AA1", "AA1AA1A1", "AA1AAA11",
          "A1AA1AA1", "A1A1AA11", "AA1AA1A1", "AA11AA11"]


def _water_fall(k):
    def fn(x, y):
        return 73 if _WFALL[(y - 2 * k) % 8][x] == '1' else 72
    return fn


for _k in (1, 2, 3):
    ptile(41 + _k, f"water_fall_p{_k}", _water_fall(_k))

# tree canopies swaying: the art rolls one dot right and the
# fleck pattern is re-rolled (different hash seed), so the
# leaves seem to rustle. One variant per canopy tile.
_LEAF_VAR = {160: 22, 161: 23, 164: 29, 165: 30,
             168: 31, 169: 34, 172: 35, 173: 36}


def _leaves_sway(art, r, seed):
    def fn(x, y):
        ch = art[y][(x - 1) % 8]
        if ch == '.':
            return sky_grad(r)
        h = _hash(x, y, seed)
        if h < 22:
            return 161
        if h > 228:
            return 42
        return 34
    return fn


for _k, _sr in enumerate((17, 18, 19, 21)):
    _b = 160 + _k * 4
    ptile(_LEAF_VAR[_b], f"leaves_a_sr{_sr}_sway",
          _leaves_sway(_LEAVES_A, _sr - 4, _sr + 61))
    ptile(_LEAF_VAR[_b + 1], f"leaves_b_sr{_sr}_sway",
          _leaves_sway(_LEAVES_B, _sr - 3, _sr + 68))

# flowered grass swaying: the flower dots lean one dot right.
tile(45, "grass_top_fy_sway", [
    "3D33E3D3",
    "33333333",
    "3D333E33",
    "22222222",
    "21222122",
    "22212212",
    "22122222",
    "12222221"], {'3': 33, 'D': 32, 'E': 47, '2': 36, '1': 37})
tile(46, "grass_top_fr_sway", [
    "3D33A3D3",
    "33333333",
    "3D333A33",
    "22222222",
    "21222122",
    "22212212",
    "22122222",
    "12222221"], {'3': 33, 'D': 32, 'A': 46, '2': 36, '1': 37})

# the wooden palisade (dead-end barrier for the outdoor
# areas), keyed to its map row like the signposts: pointed
# logs side by side with one cross rail. ids: top/bot pairs
# for rows 17, 18, 19, 20.
_FENCE_ID = {17: (249, 250), 18: (251, 252),
             19: (253, 254), 20: (255, 199)}


def _fence(r, top):
    def fn(x, y):
        pair = (x // 2) % 2
        log = 45 if pair == 0 else 44
        if top:
            if y == 0:
                return log if x % 4 == 1 else sky_grad(r)
            if y == 1:
                return log if x % 4 != 3 else sky_grad(r)
            if y == 5:
                return 44                    # the cross rail
            return log
        if y == 2:
            return 44                        # the cross rail
        return log
    return fn


for _r, (_t, _b) in _FENCE_ID.items():
    ptile(_t, f"fence_top_r{_r}", _fence(_r, True))
    ptile(_b, f"fence_bot_r{_r}", _fence(_r, False))

# descending path steps: the dirt strip comes TOWARD the
# viewer (and widens) over the soil below a path surface.
# Not row-keyed: the background is plain soil everywhere.
def _path_desc(level):
    def fn(x, y):
        if level == 0:
            inside = 1 <= x <= 6
            edge = x in (1, 6)
        else:
            inside = True
            edge = x in (0, 7) and y % 2 == 0
        if not inside:
            return 36                    # soil
        if edge:
            return 37                    # trampled edge
        if (x * 3 + y * 5 + level) % 7 == 0:
            return 37                    # a darker print
        return 35                        # packed dirt
    return fn


ptile(200, "path_desc_0", _path_desc(0))
ptile(201, "path_desc_1", _path_desc(1))

# animation families (base tile -> phase variants)
ANIM_FAST = [(27, 37, 38, 39), (28, 42, 43, 44)]
ANIM_SLOW = [(160, 22), (161, 23), (164, 29), (165, 30),
             (168, 31), (169, 34), (172, 35), (173, 36),
             (19, 45), (20, 46)]

# ----------------------------------------------------------------
# Attributes: bit0 of tile_attr = solid. tile_flat: 0xFF =
# patterned (draw with HMMM), otherwise the palette index a
# flat tile is filled with (HMMV). A tile may be flat only if
# every dot has the same index.
# ----------------------------------------------------------------
SOLID = {16, 17, 18, 19, 20, 21, 24, 25, 26, 32, 33, 40, 41,
         45, 46,
         203, 204, 205, 206, 207, 208, 209, 210, 211, 212}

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
        # VER 1.5: background animation families. Fast:
        # (base, phase1, phase2, phase3) per entry, 0xFF
        # end. Slow: (base, phase1) per entry, 0xFF end.
        f.write("anim_fast_table::\n")
        for e in ANIM_FAST:
            vals = ", ".join(str(v) for v in e)
            f.write(f"\t\tdefb\t\t{vals}\n")
        f.write("\t\tdefb\t\t0xFF\n")
        f.write("anim_slow_table::\n")
        for e in ANIM_SLOW:
            vals = ", ".join(str(v) for v in e)
            f.write(f"\t\tdefb\t\t{vals}\n")
        f.write("\t\tdefb\t\t0xFF\n")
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
