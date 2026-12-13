#!/usr/bin/env python3
"""Generate the ASTRA SWORD VER 1.2 tile maps.

Maps are column-major: each column is 27 cells (rows 0..26 cover
screen lines 0..215; the visible height is 212). One byte per
cell = tile id (see gen_tiles.py). The script emits:

  maps_a.bin    town + field maps, then the title picture
                (bank 6; VER 1.3.1)
  maps_b.bin    cave + tower + final maps (bank 7)
  map_layout.inc
                zma include with each map's bank / offset /
                column count, in area order.

Validation: for every column of every area, the top of the first
solid tile must equal the legacy VER 1.1 segment top at that
column (the legacy tables are kept below). Any mismatch aborts.
"""

ROWS = 27

# tile ids used here (see gen_tiles.py)
SKY_HI, SKY_LO, SUN = 0, 1, 2
CLOUD_A, CLOUD_B, CLOUD_C = 3, 4, 5
HILL_UP, HILL_DN, HILL_TOP = 6, 7, 8
GRASS, SOIL, SOIL_DEEP = 16, 17, 18
GRASS_FY, GRASS_FR = 19, 20
ROCK_T, ROCK_F, ROCK_DEEP = 24, 25, 26
STONE_T, STONE_F = 32, 33
DARK_T, DARK_F = 40, 41
CAVE_DARK, CEIL_ROCK = 48, 49
STALAC_A, STALAC_B, STALAG = 50, 51, 52
CRYSTAL_A, CRYSTAL_B = 53, 54
TOWER_WALL, BEAM, TOWER_WIN = 56, 57, 58
PIL_L, PIL_R, PILC_L, PILC_R = 59, 60, 61, 62
DFRAME_T, DOOR_L, DOOR_M, DOOR_R = 63, 64, 65, 66
WALL_CR, WALL_CR_W = 72, 73
WALL_OR, WALL_OR_W = 74, 75
ROOF, ROOF_L, ROOF_R = 76, 77, 78
DOOR_CR_T, DOOR_CR_B = 79, 80
DOOR_OR_T, DOOR_OR_B = 81, 82
AWNING, SIGN, COUNTER, POLE = 83, 84, 85, 86
LEAVES_A, LEAVES_B, TRUNK, TRUNK_B = 88, 89, 90, 91
ROCK_FIELD = 92
DARK_WALL, BFRAME_T, BLACKDOOR = 96, 97, 98
DARK_PIL, EMBER = 99, 100
# VER 1.4 tiles (see gen_tiles.py / SPEC2 section 13)
PATH_S = 21
WATER_S, WATER_F = 27, 28
DOOR_D, DOOR_T = 67, 68
PATH_W19, PATH_F18, PATH_W18, PATH_F17 = 242, 243, 244, 245
SIGN19, SIGN18, SIGN20 = 246, 247, 248
# VER 1.5 tiles: descending path steps and the palisade
PATH_DESC0, PATH_DESC1 = 200, 201
FENCE_TOP_ID = {17: 249, 18: 251, 19: 253, 20: 255}
FENCE_BOT_ID = {17: 250, 18: 252, 19: 254, 20: 199}


def palisade(a, c):
    """VER 1.5: a wooden palisade two rows tall standing on
    the surface of column c -- the unmistakable end of an
    outdoor dead end. Background only (non-solid), so the
    column top is unchanged."""
    sr = a.surf_row(c)
    a.set(c, sr - 2, FENCE_TOP_ID[sr - 2])
    a.set(c, sr - 1, FENCE_BOT_ID[sr - 1])


def rock_wall(a):
    """VER 1.5: fill the last two columns of a cave area
    with rock face from below the ceiling to the surface --
    a dead end nobody can mistake for a passage."""
    for c in (a.cols - 2, a.cols - 1):
        sr = a.surf_row(c)
        for r in range(2, sr):
            a.set(c, r, CEIL_ROCK)

# VER 1.3 tiles (see gen_tiles.py)
def GRAD(r):
    return 101 + r            # flat sky gradient tile of row r


def HILL_TOP_ID(r):
    return 126 + (r - 13)


def HILL_UP_ID(r):
    return 134 + (r - 13)


def HILL_DN_ID(r):
    return 142 + (r - 13)


def ROOF_L_ID(r):
    return 150 + (r - 10)


def ROOF_R_ID(r):
    return 153 + (r - 10)


CLOUD_A_ID = {4: 122, 6: 123}
CLOUD_B_ID = {3: 124, 5: 125}
AWNING_V, SIGN_V = 156, 157
POLE_V = {17: 158, 18: 159}
TREE_BASE = {17: 160, 18: 164, 19: 168, 21: 172}
ROCK_FIELD_ID = {20: 176, 16: 177, 15: 178}
# the satellite (VER 1.3.1): big moon tiles are keyed by their
# absolute map row (sky colour), ids 213-237; the small
# companion moon at rows 2-3, ids 238-241 (see gen_tiles.py)
def MOON_ID(r, dc):
    return 213 + (r - 1) * 5 + dc


def MOON2_ID(r, dc):
    return 238 + (r - 2) * 2 + dc


def place_moons(a, big_c=24, small_c=4):
    """The satellite (cols big_c..big_c+4, rows 1-5) and its
    small companion (cols small_c..small_c+1, rows 2-3).
    Outdoor areas use the defaults -- where the square sun
    used to be; the title picture shifts both right/left so
    the logo text never overprints the discs."""
    for r in range(1, 6):
        for dc in range(5):
            a.set(big_c + dc, r, MOON_ID(r, dc))
    for r in range(2, 4):
        for dc in range(2):
            a.set(small_c + dc, r, MOON2_ID(r, dc))
# brick sets: (fills[3], edge_l, edge_r, bottom fills[3], bot_l, bot_r)
BRICK_CR = ((179, 180, 181), 182, 183, (184, 185, 186), 187, 188)
BRICK_OR = ((189, 190, 191), 192, 193, (194, 195, 196), 197, 198)
SOIL_VARS = (17, 203, 204)
DEEP_VARS = (18, 209, 210)
GRASS_VARS = (16, 211, 212)
ROCK_VARS = (25, 205, 206)
STONE_VARS = (33, 207)
DARK_VARS = (41, 208)


def _cellhash(c, r):
    """Strong integer mix so neighbouring cells decorrelate
    (a linear (c*A + r*B) % n hash cycles visibly)."""
    v = ((c * 0x9E3779B1) ^ (r * 0x85EBCA6B) ^ 0x27D4EB2F) & 0xFFFFFFFF
    v ^= v >> 15
    v = (v * 0x2C1B3C6D) & 0xFFFFFFFF
    v ^= v >> 12
    v = (v * 0x297A2D39) & 0xFFFFFFFF
    v ^= v >> 15
    return v


def vary(a, src, variants):
    """Replace src cells with hashed texture variants (same
    solidity), so large fills do not repeat visibly."""
    n = len(variants)
    for c in range(a.cols):
        for r in range(ROWS):
            if a.grid[c][r] == src:
                a.grid[c][r] = variants[_cellhash(c, r) % n]


def sky_gradient(a):
    """VER 1.3: every remaining plain-sky cell takes the flat
    gradient tile of its own row."""
    for c in range(a.cols):
        for r in range(21):
            if a.grid[c][r] in (SKY_HI, SKY_LO):
                a.grid[c][r] = GRAD(r)


def house(a, c0, c1, r0, r1, bricks):
    """Paint a house body in brickwork: shaded edge columns,
    hashed fill variants, dark base row."""
    fills, el, er, bfills, bl, br = bricks
    for c in range(c0, c1 + 1):
        for r in range(r0, r1 + 1):
            if r == r1:
                t = bl if c == c0 else br if c == c1 else \
                    bfills[(c * 7 + r * 13) % 3]
            elif c == c0:
                t = el
            elif c == c1:
                t = er
            else:
                t = fills[(c * 7 + r * 13) % 3]
            a.set(c, r, t)

SOLID = {16, 17, 18, 19, 20, 21, 24, 25, 26, 32, 33, 40, 41,
         203, 204, 205, 206, 207, 208, 209, 210, 211, 212}

# legacy VER 1.1 terrain profiles: (start_x, top) segments
LEGACY = {
    "town":  [(0, 168)],
    "field": [(0, 168), (192, 160), (240, 152), (288, 144),
              (336, 136), (416, 144), (448, 152), (480, 160),
              (512, 168), (576, 160), (608, 152), (640, 128),
              (768, 136), (800, 144), (832, 152), (864, 160),
              (896, 168), (1088, 160), (1136, 152), (1184, 144),
              (1232, 152), (1280, 160), (1328, 168), (1408, 160),
              (1456, 152), (1488, 160), (1512, 168)],
    # VER 1.4: the cave main hall is redesigned around three
    # door landings (x 360-519 and 712-871 flat at 168, the
    # x 232-295 rock shelf at 152); see SPEC2 section 13.
    "cave":  [(0, 168), (168, 160), (232, 152), (296, 160),
              (360, 168), (520, 160), (584, 152), (648, 160),
              (712, 168), (872, 160), (936, 152), (1000, 168)],
    "tower": [(0, 168), (256, 160), (320, 152), (384, 144),
              (448, 152), (512, 160), (576, 168)],
    "final": [(0, 168)],
    "title": [(0, 168)],
    # VER 1.4 branch / side areas
    "cavea": [(0, 168), (128, 160), (192, 152), (256, 160),
              (320, 168), (416, 160), (472, 168)],
    "caveb": [(0, 168), (256, 176), (448, 176), (512, 168)],
    "cavec": [(0, 168)],
    "hill":  [(0, 168), (64, 160), (128, 152), (176, 144),
              (264, 152), (312, 160), (344, 168)],
    "valley": [(0, 152), (64, 160), (128, 168), (256, 160),
               (312, 152)],
}


def legacy_top(area, x):
    top = None
    for sx, t in LEGACY[area]:
        if x >= sx:
            top = t
    return top


class Area:
    def __init__(self, name, cols, sky, surf, fill, deep=None):
        self.name = name
        self.cols = cols
        self.grid = [[sky] * ROWS for _ in range(cols)]
        self.surf, self.fill, self.deep = surf, fill, deep
        for c in range(cols):
            top = legacy_top(name, c * 8)
            sr = top // 8
            self.grid[c][sr] = surf
            for r in range(sr + 1, ROWS):
                self.grid[c][r] = fill
            if deep is not None and c % 7 == 3:
                for r in range(sr + 2, ROWS - 1):
                    if (r + c) % 3 == 0:
                        self.grid[c][r] = deep

    def set(self, c, r, t):
        if 0 <= c < self.cols and 0 <= r < ROWS:
            self.grid[c][r] = t

    def fill_rect(self, c0, r0, c1, r1, t):
        for c in range(c0, c1 + 1):
            for r in range(r0, r1 + 1):
                self.set(c, r, t)

    def surf_row(self, c):
        return legacy_top(self.name, c * 8) // 8

    def column_top(self, c):
        for r in range(ROWS):
            if self.grid[c][r] in SOLID:
                return r * 8
        return 0xFF

    def bytes(self):
        out = bytearray()
        for c in range(self.cols):
            out += bytes(self.grid[c])
        return bytes(out)


# ----------------------------------------------------------------
# Town (32 columns): flat ground, three houses, the weapon stall.
# Buildings are background only (non-solid) -- the player walks
# in front of them (VER 1.2 direction).
# ----------------------------------------------------------------
def build_town():
    a = Area("town", 32, SKY_LO, GRASS, SOIL, SOIL_DEEP)
    for c in range(32):                       # high sky band
        for r in range(0, 12):
            a.set(c, r, SKY_HI)
    place_moons(a)
    # VER 1.5: the town's west wall at cols 0-1 (brick, with
    # a roof cap) -- the world clearly ends here.
    a.set(0, 11, ROOF_L_ID(11))
    a.set(1, 11, ROOF_R_ID(11))
    for r in range(12, 20):
        a.set(0, r, BRICK_CR[1])
        a.set(1, r, BRICK_CR[2])
    a.set(0, 20, BRICK_CR[4])
    a.set(1, 20, BRICK_CR[5])
    # house A (cream): body cols 2-7 rows 11-20, roof row 10
    house(a, 2, 7, 11, 20, BRICK_CR)
    a.set(1, 10, ROOF_L_ID(10))
    for c in range(2, 8):
        a.set(c, 10, ROOF)
    a.set(8, 10, ROOF_R_ID(10))
    a.set(3, 13, WALL_CR_W)
    a.set(5, 13, WALL_CR_W)
    a.set(3, 16, WALL_CR_W)
    a.set(4, 17, DOOR_CR_T)
    a.set(4, 18, DOOR_CR_T)
    a.set(4, 19, DOOR_CR_B)
    a.set(4, 20, DOOR_CR_B)
    # house B (cream): body cols 11-15 rows 13-20, roof row 12
    house(a, 11, 15, 13, 20, BRICK_CR)
    a.set(10, 12, ROOF_L_ID(12))
    for c in range(11, 16):
        a.set(c, 12, ROOF)
    a.set(16, 12, ROOF_R_ID(12))
    a.set(12, 15, WALL_CR_W)
    a.set(14, 15, WALL_CR_W)
    # house C (orange): body cols 20-26 rows 12-20, roof row 11
    house(a, 20, 26, 12, 20, BRICK_OR)
    a.set(19, 11, ROOF_L_ID(11))
    for c in range(20, 27):
        a.set(c, 11, ROOF)
    a.set(27, 11, ROOF_R_ID(11))
    a.set(21, 14, WALL_OR_W)
    a.set(24, 14, WALL_OR_W)
    a.set(21, 17, WALL_OR_W)
    # weapon stall: cols 8-10
    for c in (8, 9, 10):
        a.set(c, 16, AWNING_V)
    a.set(10, 17, SIGN_V)
    a.set(8, 17, POLE_V[17])
    a.set(8, 18, POLE_V[18])
    a.set(8, 19, COUNTER)
    a.set(9, 19, COUNTER)
    a.set(8, 20, COUNTER)
    a.set(9, 20, COUNTER)
    vary(a, SOIL, SOIL_VARS)
    vary(a, SOIL_DEEP, DEEP_VARS)
    vary(a, GRASS, GRASS_VARS)
    sky_gradient(a)
    return a


# ----------------------------------------------------------------
# Field (192 columns): rolling grass, hills, clouds, trees.
# ----------------------------------------------------------------
def build_field():
    a = Area("field", 192, SKY_LO, GRASS, SOIL, SOIL_DEEP)
    for c in range(192):
        for r in range(0, 12):
            a.set(c, r, SKY_HI)
    place_moons(a)
    # clouds (legacy positions, snapped to the grid)
    def cloud(c0, r):
        a.set(c0 + 1, r, CLOUD_B_ID[r])
        a.set(c0 + 2, r, CLOUD_B_ID[r])
        a.set(c0, r + 1, CLOUD_A_ID[r + 1])
        a.set(c0 + 1, r + 1, CLOUD_A_ID[r + 1])
        a.set(c0 + 2, r + 1, CLOUD_A_ID[r + 1])
        a.set(c0 + 3, r + 1, CLOUD_A_ID[r + 1])
    cloud(20, 3)      # x ~164, y ~30
    cloud(62, 5)      # x ~504, y ~44
    cloud(99, 3)      # x ~794, y ~26
    cloud(156, 3)     # x ~1250, y ~30
    # distant hills: stepped silhouettes resting on the local
    # ground line (never covering the surface cell itself)
    def hill(c0, c1, peak):
        n = c1 - c0 + 1
        for i, c in enumerate(range(c0, c1 + 1)):
            base = a.surf_row(c)
            h = min(i + 1, n - i, peak)
            for r in range(base - h, base):
                a.set(c, r, HILL_TOP_ID(r))
            if i == 0:
                a.set(c, base - h, HILL_UP_ID(base - h))
            if i == n - 1:
                a.set(c, base - h, HILL_DN_ID(base - h))
    hill(26, 45, 4)   # x 214-374, y ~108
    hill(84, 106, 4)  # x 680-870, y ~110
    hill(133, 152, 4)  # x 1074-1244, y ~104
    # trees: canopy 3 wide x 2 tall, trunk 2 tall, base at surface
    def tree(c):
        sr = a.surf_row(c + 1)
        tb = TREE_BASE[sr]
        for dc in (-1, 0, 1):
            a.set(c + dc, sr - 4, tb)
            a.set(c + dc, sr - 3, tb + 1)
        a.set(c, sr - 2, tb + 2)
        a.set(c, sr - 1, tb + 3)
    for x in (52, 370, 550, 908, 1006, 1246):
        tree(x // 8)
    # boulders on the ground line
    for x in (164, 404, 724, 1350):
        c = x // 8
        a.set(c, a.surf_row(c) - 1, ROCK_FIELD_ID[a.surf_row(c) - 1])
    # flowered surface patches
    for c, t in ((11, GRASS_FY), (55, GRASS_FR), (118, GRASS_FY),
                 (150, GRASS_FR)):
        a.set(c, a.surf_row(c), t)
    vary(a, SOIL, SOIL_VARS)
    vary(a, SOIL_DEEP, DEEP_VARS)
    vary(a, GRASS, GRASS_VARS)
    sky_gradient(a)
    # VER 1.4: two side paths (SPEC2 section 13.2). A dirt
    # surface, two perspective steps climbing away, and a
    # signpost. Path 1 (cols 61-63, ground row 20) leads UP
    # to the hilltop; path 2 (cols 142-144, ground row 19)
    # leads DOWN to the valley. Painted last so the steps
    # cut through the distant-hill silhouette behind path 2.
    for c in (61, 62, 63):
        a.set(c, a.surf_row(c), PATH_S)
    a.set(62, 19, PATH_W19)
    a.set(62, 18, PATH_F18)
    a.set(60, 19, SIGN19)
    for c in (142, 143, 144):
        a.set(c, a.surf_row(c), PATH_S)
    # VER 1.5: path 2 leads DOWN toward the viewer, so its
    # steps descend over the soil in front of the path
    # (widening as they come) instead of climbing away --
    # the picture now matches the DOWN key.
    a.set(143, 20, PATH_DESC0)
    a.set(143, 21, PATH_DESC1)
    a.set(145, 18, SIGN18)
    return a


def cave_door(a, c):
    """VER 1.4: a two-wide cave door standing on the local
    ground at columns c..c+1: a rock lintel three rows above
    the surface, darkness below it."""
    sr = a.surf_row(c)
    for dc in (0, 1):
        a.set(c + dc, sr - 3, DOOR_T)
        a.set(c + dc, sr - 2, DOOR_D)
        a.set(c + dc, sr - 1, DOOR_D)


# ----------------------------------------------------------------
# Cave (128 columns): dark, ceiling rock, crystals.
# ----------------------------------------------------------------
def build_cave():
    a = Area("cave", 128, CAVE_DARK, ROCK_T, ROCK_F, ROCK_DEEP)
    for c in range(128):
        a.set(c, 0, CEIL_ROCK)
        a.set(c, 1, CEIL_ROCK)
    # stalactites (x / length, snapped)
    for x, ln in ((60, 22), (210, 16), (420, 28), (620, 18),
                  (700, 24), (900, 15), (980, 20)):
        c = x // 8
        rows = max(1, ln // 8)
        for i in range(rows):
            a.set(c, 2 + i, STALAC_A if i < rows - 1 else STALAC_B)
    # stalagmites and crystals stand on the surface
    for x in (120, 560, 700, 940):
        c = x // 8
        sr = a.surf_row(c)
        a.set(c, sr - 1, STALAG)
    for x, t in ((160, CRYSTAL_B), (640, CRYSTAL_A),
                 (880, CRYSTAL_B)):
        c = x // 8
        a.set(c, a.surf_row(c) - 1, t)
    # VER 1.4: the three branch doors (SPEC2 section 13.2),
    # each with its own surroundings so the player can tell
    # them apart: A on the rock shelf under a stalactite
    # cluster, B beside a crystal pair, C between two
    # stalagmites.
    cave_door(a, 32)          # door A (x 256, shelf top 152)
    for c in (30, 31, 34, 35):
        a.set(c, 2, STALAC_A)
        a.set(c, 3, STALAC_B)
    cave_door(a, 55)          # door B (x 440, flat top 168)
    a.set(59, a.surf_row(59) - 1, CRYSTAL_A)
    a.set(60, a.surf_row(60) - 1, CRYSTAL_B)
    cave_door(a, 99)          # door C (x 792, flat top 168)
    a.set(96, a.surf_row(96) - 1, STALAG)
    a.set(103, a.surf_row(103) - 1, STALAG)
    vary(a, ROCK_F, ROCK_VARS)
    return a


# ----------------------------------------------------------------
# VER 1.4 branch A (64 columns): the crystal grotto. A return
# door at the west end, a crystal cluster mid-way, the chest
# flat at the east end.
# ----------------------------------------------------------------
def build_cavea():
    a = Area("cavea", 64, CAVE_DARK, ROCK_T, ROCK_F, ROCK_DEEP)
    for c in range(64):
        a.set(c, 0, CEIL_ROCK)
        a.set(c, 1, CEIL_ROCK)
    for x, ln in ((100, 18), (300, 24), (430, 16)):
        c = x // 8
        rows = max(1, ln // 8)
        for i in range(rows):
            a.set(c, 2 + i, STALAC_A if i < rows - 1 else STALAC_B)
    cave_door(a, 1)           # return door (west end)
    # the landmark: a three-crystal cluster on the mid flat
    for c, t in ((30, CRYSTAL_A), (31, CRYSTAL_B),
                 (32, CRYSTAL_A)):
        a.set(c, a.surf_row(c) - 1, t)
    a.set(8, a.surf_row(8) - 1, CRYSTAL_B)
    a.set(50, a.surf_row(50) - 1, STALAG)
    rock_wall(a)              # VER 1.5: dead-end rock face
    vary(a, ROCK_F, ROCK_VARS)
    return a


# ----------------------------------------------------------------
# VER 1.4 branch B (80 columns): the underground lake. The
# floor dips one tile between x 256 and x 447; a waterfall
# pours into it at column 40 and the dip cells carry a water
# surface at row 21 (the player wades through at floor 176).
# ----------------------------------------------------------------
def build_caveb():
    a = Area("caveb", 80, CAVE_DARK, ROCK_T, ROCK_F, ROCK_DEEP)
    for c in range(80):
        a.set(c, 0, CEIL_ROCK)
        a.set(c, 1, CEIL_ROCK)
    for x, ln in ((120, 20), (560, 18)):
        c = x // 8
        rows = max(1, ln // 8)
        for i in range(rows):
            a.set(c, 2 + i, STALAC_A if i < rows - 1 else STALAC_B)
    cave_door(a, 1)           # return door (west end)
    for c in range(32, 56):   # the lake surface over the dip
        a.set(c, 21, WATER_S)
    for r in range(2, 21):    # the waterfall, ceiling to lake
        a.set(40, r, WATER_F)
    a.set(70, a.surf_row(70) - 1, CRYSTAL_A)
    a.set(20, a.surf_row(20) - 1, STALAG)
    rock_wall(a)              # VER 1.5: dead-end rock face
    vary(a, ROCK_F, ROCK_VARS)
    return a


# ----------------------------------------------------------------
# VER 1.4 branch C (64 columns): the hall of fallen pillars.
# Broken tower-stone stubs of different heights (an older
# structure's remains), one column toppled on the floor, the
# guardian's flat arena, and the best chest at the east end.
# ----------------------------------------------------------------
def build_cavec():
    a = Area("cavec", 64, CAVE_DARK, ROCK_T, ROCK_F, ROCK_DEEP)
    for c in range(64):
        a.set(c, 0, CEIL_ROCK)
        a.set(c, 1, CEIL_ROCK)
    cave_door(a, 1)           # return door (west end)

    def stub(c, h):
        sr = a.surf_row(c)
        a.set(c, sr - h, PILC_L)
        a.set(c + 1, sr - h, PILC_R)
        for r in range(sr - h + 1, sr):
            a.set(c, r, PIL_L)
            a.set(c + 1, r, PIL_R)
    stub(10, 3)
    stub(18, 1)
    stub(26, 4)
    stub(34, 2)
    stub(44, 3)
    for c in (48, 49, 50):    # a toppled column on the floor
        a.set(c, a.surf_row(c) - 1, BEAM)
    rock_wall(a)              # VER 1.5: dead-end rock face
    vary(a, ROCK_F, ROCK_VARS)
    return a


# ----------------------------------------------------------------
# VER 1.4 field side path: the hilltop (44 columns). A path
# at the west end (the way back down), a tree on the summit
# plateau, the chest at the summit.
# ----------------------------------------------------------------
def build_hill():
    a = Area("hill", 44, SKY_LO, GRASS, SOIL, SOIL_DEEP)
    for c in range(44):
        for r in range(0, 12):
            a.set(c, r, SKY_HI)
    a.set(30, 3, CLOUD_B_ID[3])
    a.set(31, 3, CLOUD_B_ID[3])
    for cc in range(29, 33):
        a.set(cc, 4, CLOUD_A_ID[4])
    # the summit tree (same construction as the field trees)
    c = 24
    sr = a.surf_row(c + 1)
    tb = TREE_BASE[sr]
    for dc in (-1, 0, 1):
        a.set(c + dc, sr - 4, tb)
        a.set(c + dc, sr - 3, tb + 1)
    a.set(c, sr - 2, tb + 2)
    a.set(c, sr - 1, tb + 3)
    vary(a, SOIL, SOIL_VARS)
    vary(a, SOIL_DEEP, DEEP_VARS)
    vary(a, GRASS, GRASS_VARS)
    sky_gradient(a)
    # the way back down: path surface + signpost at the entry
    for c in (1, 2, 3):
        a.set(c, a.surf_row(c), PATH_S)
    a.set(0, 20, SIGN20)
    # VER 1.5: the way back is DOWN toward the viewer, so
    # the entry path gets descending steps over the soil.
    a.set(2, 22, PATH_DESC0)
    a.set(2, 23, PATH_DESC1)
    # VER 1.5: the summit plateau ends at a palisade.
    palisade(a, 42)
    palisade(a, 43)
    return a


# ----------------------------------------------------------------
# VER 1.4 field side path: the valley shore (44 columns).
# The entry path at the west end (top 152), a pond at the
# valley bottom, the chest on the east rise.
# ----------------------------------------------------------------
def build_valley():
    a = Area("valley", 44, SKY_LO, GRASS, SOIL, SOIL_DEEP)
    for c in range(44):
        for r in range(0, 12):
            a.set(c, r, SKY_HI)
    a.set(8, 3, CLOUD_B_ID[3])
    a.set(9, 3, CLOUD_B_ID[3])
    for cc in range(7, 11):
        a.set(cc, 4, CLOUD_A_ID[4])
    # the pond: water surface cells at the valley bottom
    for c in range(20, 24):
        a.set(c, 20, WATER_S)
    vary(a, SOIL, SOIL_VARS)
    vary(a, SOIL_DEEP, DEEP_VARS)
    vary(a, GRASS, GRASS_VARS)
    sky_gradient(a)
    for c in (1, 2, 3):
        a.set(c, a.surf_row(c), PATH_S)
    a.set(0, 18, SIGN18)
    # VER 1.5: the way back is UP away from the viewer, so
    # the entry path gets climbing steps (the field path-2
    # tiles, keyed to the same sky rows).
    a.set(2, 18, PATH_W18)
    a.set(2, 17, PATH_F17)
    # VER 1.5: the east rise ends at a palisade.
    palisade(a, 42)
    palisade(a, 43)
    return a


# ----------------------------------------------------------------
# Tower (96 columns): stone walls, beams, windows, pillars, and
# the boss door at the east end (cols 89-95, rows 12-20).
# ----------------------------------------------------------------
def build_tower():
    a = Area("tower", 96, TOWER_WALL, STONE_T, STONE_F)
    for c in range(96):
        for r in (7, 15):
            a.set(c, r, BEAM)
    for x in (60, 300, 540):                  # windows
        c = x // 8
        for dc in range(3):
            for r in range(3, 7):
                a.set(c + dc, r, TOWER_WIN)
    for x in (150, 390, 630):                 # pillars
        c = x // 8
        a.set(c, 8, PILC_L)
        a.set(c + 1, 8, PILC_R)
        for cc in (c, c + 1):
            for r in range(9, a.surf_row(cc)):
                a.set(cc, r, PIL_L if cc == c else PIL_R)
    # boss door: frame cols 89 and 95, dark door between
    for c in range(89, 96):
        a.set(c, 12, DFRAME_T)
    for r in range(13, 21):
        a.set(89, r, DOOR_L)
        a.set(95, r, DOOR_R)
        for c in range(90, 95):
            a.set(c, r, DOOR_M)
    vary(a, STONE_F, STONE_VARS)
    return a


# ----------------------------------------------------------------
# Final area "the black corridor" (64 columns): dark brick,
# the entry black door at the west end, the true boss door at
# the east end (cols 59-62).
# ----------------------------------------------------------------
def build_final():
    a = Area("final", 64, DARK_WALL, DARK_T, DARK_F)
    for c in (12, 30, 48):                    # dark pillars
        for r in range(8, 21):
            a.set(c, r, DARK_PIL)
    for c, r in ((20, 6), (36, 10), (52, 5), (8, 14), (44, 16)):
        a.set(c, r, EMBER)
    # entry door (west, cols 1-4)
    for c in range(1, 5):
        a.set(c, 12, BFRAME_T)
    for r in range(13, 21):
        for c in range(1, 5):
            a.set(c, r, BLACKDOOR)
    # the true boss door (east, cols 59-62)
    for c in range(59, 63):
        a.set(c, 12, BFRAME_T)
    a.set(60, 11, EMBER)
    a.set(61, 11, EMBER)
    for r in range(13, 21):
        for c in range(59, 63):
            a.set(c, r, BLACKDOOR)
    vary(a, DARK_F, DARK_VARS)
    return a


AREAS = [build_town(), build_field(), build_cave(), build_tower(),
         build_final(), build_cavea(), build_caveb(), build_cavec(),
         build_hill(), build_valley()]
BANK_A = ["town", "field"]
BANK_B = ["cave", "tower", "final"]
BANK_C = ["cavea", "caveb", "cavec", "hill", "valley"]


# ----------------------------------------------------------------
# Title picture (VER 1.3.1): a tile scene in the game's own art,
# painted by title_backdrop in main.asm. Not a playable area:
# it lives in bank 6 after the field map and is emitted by
# main() only. The composition keeps the VER 1.0-1.3 layout --
# brick houses flanking the central menu, the ground line at
# row 21 -- with the gradient sky and the satellite above.
# ----------------------------------------------------------------
def build_title():
    a = Area("title", 32, SKY_HI, GRASS, SOIL, SOIL_DEEP)
    place_moons(a, big_c=27, small_c=2)
    # one low cloud cluster (kept clear of the logo band)
    a.set(10, 5, CLOUD_B_ID[5])
    a.set(11, 5, CLOUD_B_ID[5])
    for c in range(9, 13):
        a.set(c, 6, CLOUD_A_ID[6])
    # house A (cream): body cols 3-8 rows 13-20, roof row 12
    house(a, 3, 8, 13, 20, BRICK_CR)
    a.set(2, 12, ROOF_L_ID(12))
    for c in range(3, 9):
        a.set(c, 12, ROOF)
    a.set(9, 12, ROOF_R_ID(12))
    a.set(4, 15, WALL_CR_W)
    a.set(6, 15, WALL_CR_W)
    a.set(5, 17, DOOR_CR_T)
    a.set(5, 18, DOOR_CR_T)
    a.set(5, 19, DOOR_CR_B)
    a.set(5, 20, DOOR_CR_B)
    # house C (orange): body cols 23-28 rows 12-20, roof row 11
    house(a, 23, 28, 12, 20, BRICK_OR)
    a.set(22, 11, ROOF_L_ID(11))
    for c in range(23, 29):
        a.set(c, 11, ROOF)
    a.set(29, 11, ROOF_R_ID(11))
    a.set(24, 14, WALL_OR_W)
    a.set(27, 14, WALL_OR_W)
    a.set(24, 17, WALL_OR_W)
    vary(a, SOIL, SOIL_VARS)
    vary(a, SOIL_DEEP, DEEP_VARS)
    vary(a, GRASS, GRASS_VARS)
    # the version stamp sits on a smooth patch of soil
    for c in range(22, 32):
        for r in (24, 25):
            a.set(c, r, SOIL)
    sky_gradient(a)
    return a


def main():
    # ---- validation: column tops must match the legacy terrain
    bad = 0
    for a in AREAS:
        for c in range(a.cols):
            want = legacy_top(a.name, c * 8)
            got = a.column_top(c)
            if got != want:
                print(f"MISMATCH {a.name} col {c} (x={c*8}): "
                      f"tile top {got} != legacy {want}")
                bad += 1
    if bad:
        raise SystemExit(f"{bad} column top mismatches -- abort")
    print("column tops: all areas match the VER 1.1 terrain")

    by_name = {a.name: a for a in AREAS}
    for label, names in (("maps_a", BANK_A), ("maps_b", BANK_B),
                         ("maps_c", BANK_C)):
        blob = bytearray()
        for n in names:
            blob += by_name[n].bytes()
        with open(f"{label}.bin", "wb") as f:
            f.write(blob)
        print(f"{label}.bin = {len(blob)} bytes")
    # the title picture rides at the end of bank 6 (maps_a)
    title = build_title()
    with open("maps_a.bin", "ab") as f:
        f.write(title.bytes())
    print(f"maps_a.bin += title map ({len(title.bytes())} bytes)")
    # VER 1.5.2: per-area animated-column lists for the
    # background animator. Fixed 32-byte stride: a count
    # byte followed by up to 31 column indices (rest zero).
    # load_area copies the current area's list out of bank
    # 2; the sweep then only ever visits listed columns.
    # The base set mirrors ANIM_FAST / ANIM_SLOW in
    # gen_tiles.py (water, waterfall, tree crowns, flowers).
    ANIM_BASE = {27, 28, 160, 161, 164, 165, 168, 169,
                 172, 173, 19, 20}
    with open("anim_cols.inc", "w") as f:
        f.write("; generated by gen_maps.py -- do not edit\n")
        f.write("anim_cols_table::\n")
        for a in AREAS:
            cols = [c for c in range(a.cols)
                    if any(a.grid[c][r] in ANIM_BASE
                           for r in range(ROWS))]
            assert len(cols) <= 31, (a.name, len(cols))
            row = [len(cols)] + cols
            row += [0] * (32 - len(row))
            vals = ", ".join(str(v) for v in row)
            f.write(f"\t\tdefb\t\t{vals}\n")
    print("anim_cols.inc written")
    with open("map_layout.inc", "w") as f:
        f.write("; generated by gen_maps.py -- do not edit\n")
        off = {"maps_a": 0, "maps_b": 0, "maps_c": 0}
        bank = {"maps_a": 6, "maps_b": 7, "maps_c": 8}
        for a in AREAS:
            if a.name in BANK_A:
                label = "maps_a"
            elif a.name in BANK_B:
                label = "maps_b"
            else:
                label = "maps_c"
            f.write(f"MAP_{a.name.upper()}_BANK\tequ\t\t{bank[label]}\n")
            f.write(f"MAP_{a.name.upper()}_OFFS\tequ\t\t{off[label]}\n")
            f.write(f"MAP_{a.name.upper()}_COLS\tequ\t\t{a.cols}\n")
            off[label] += a.cols * ROWS
        f.write(f"MAP_TITLE_BANK\tequ\t\t{bank['maps_a']}\n")
        f.write(f"MAP_TITLE_OFFS\tequ\t\t{off['maps_a']}\n")
        f.write(f"MAP_TITLE_COLS\tequ\t\t{title.cols}\n")
    print("map_layout.inc written")


if __name__ == "__main__":
    main()
