#!/usr/bin/env python3
"""Author the VER 1.2 sprite tiles: NULGARDE (the final boss,
32x32 from a character map), the player walk frames, the enemy
second frames and the abyss bolt. Existing tiles are parsed
out of main.asm so the B frames differ from the A frames only
in the rows listed here. Emits asm_tile_block.inc and a PNG
preview of NULGARDE."""
import pathlib, re

HERE = pathlib.Path(__file__).resolve().parent
MAIN = (HERE / "main.asm").read_text()
CH = {'.': 0, 'K': 1, 'D': 13, 'E': 14, 'F': 15, 'A': 10}

def parse_tile(label):
    m = re.search(rf"^{label}::\n((?:\t\tdefb\t\t[^\n]+\n){{16}})",
                  MAIN, re.M)
    assert m, label
    data = []
    for line in m.group(1).splitlines():
        vals = re.findall(r"0x([0-9A-Fa-f]{2})", line.split(";")[0])
        assert len(vals) == 8, (label, line)
        data += [int(v, 16) for v in vals]
    assert len(data) == 128
    return data

def with_rows(base, overrides):
    data = list(base)
    for row, bytes8 in overrides.items():
        assert len(bytes8) == 8
        data[row * 8:(row + 1) * 8] = bytes8
    return data

def emit(name, data, comment=""):
    lines = ([f"; {comment}"] if comment else []) + [f"{name}::"]
    for i in range(0, len(data), 8):
        chunk = ", ".join(f"0x{b:02X}" for b in data[i:i + 8])
        lines.append(f"\t\tdefb\t\t{chunk}")
    return "\n".join(lines)

# ----------------------------------------------------------------
# NULGARDE, king of the abyss: black armour (K), gray trim
# (D/F), gold horns (E), red plume and eyes (A). Facing right,
# a huge dark sword on his right side.
# ----------------------------------------------------------------
NUL = [
    "........EE......AA......EE......",
    "........EE......AA......EE......",
    ".........EE.....AA.....EE.......",
    "..........DDDDDDDDDDDD...........",
    "..........DFFFFFFFFD.............",
    "..........DFKKKKKKFD.............",
    "..........DFKAAKAKFD.............",
    "..........DFKKKKKKFD.............",
    "...........DDKKKDD...............",
    "......DDDDDDDDDDDDDDDDDD.........",
    ".....DFFDDDDDDDDDDDDDFFD...EE...",
    ".....DKKDKKKKKKKKKKDKKD...EE....",
    ".....DKKDKKAAKKAAKDKKD....DF....",
    ".....DKKDKKKKKKKKKKDKKD...DF....",
    "....DDKKDDKKKKKKKKDDKKD...DF....",
    "....DKKKKDDKKKKKKDDKKKK...DF....",
    "....DKKKKKDDDKEEDDDKKKKK...DF....",
    "....DKKKKKKDDDDDDDKKKKKK...DF....",
    "....DDKKKKKKKKKKKKKKKDD...DF....",
    ".....DKKKKKKKKKKKKKKD.....DF....",
    ".....DDDDDDDDDDDDDDDD.....DF....",
    "......DKKKKDDDDDDKKK......DF....",
    "......DKKK.DDDDDD.KKK.....DF....",
    "......DKKK.DDDDDD.KKK.....DF....",
    "......DKK..DDDDDD..KK.....DF....",
    "......DKK..D....D..KK.....D.....",
    "......DKK..D....D..KK...........",
    "......DKK..D....D..KK...........",
    "......DKK..D....D..KK...........",
    "......DKK..D....D..KK...........",
    ".....DDDD..D....D..DDDD.........",
    ".....DDDD..D....D..DDDD.........",
]
NUL = [r.ljust(32, '.')[:32] for r in NUL]

def quad_bytes(rows32):
    out = {}
    for name, (r0, c0) in {"tl": (0, 0), "tr": (0, 16),
                           "bl": (16, 0), "br": (16, 16)}.items():
        data = []
        for r in rows32[r0:r0 + 16]:
            seg = r[c0:c0 + 16]
            for x in range(0, 16, 2):
                data.append((CH[seg[x]] << 4) | CH[seg[x + 1]])
        out[name] = data
    return out

def tile16(rows, cmap):
    """16 strings of 16 chars -> 128 bytes via a char->colour map."""
    assert len(rows) == 16, len(rows)
    out = []
    for r in rows:
        assert len(r) == 16, r
        for x in range(0, 16, 2):
            out.append((cmap[r[x]] << 4) | cmap[r[x + 1]])
    assert len(out) == 128
    return out


def remap(data, table):
    out = []
    for b in data:
        out.append((table.get(b >> 4, b >> 4) << 4)
                   | table.get(b & 15, b & 15))
    return out


# ----------------------------------------------------------------
# VER 1.4 tiles: the treasure chest (closed / open), the cave
# branch GUARDIAN (a stone golem), and the elder flappy /
# strong dashhorn recolours. Colours: W pale wood 7, D dark
# wood 8, E gold 14, K black 1, S stone 13, G moss 3,
# C crystal 4, # white-hot 6.
# ----------------------------------------------------------------
_CM = {'.': 0, 'K': 1, 'W': 7, 'D': 8, 'E': 14,
       'S': 13, 'G': 3, 'C': 4, '#': 6, 'F': 15}

CHEST_CLOSED = [
    "................",
    "................",
    "................",
    "................",
    "..EEEEEEEEEEEE..",
    "..EWWWWWWWWWWE..",
    "..EWWWWKWWWWWE..",
    "..EEEEEEEEEEEE..",
    "..EWWWWWWWWWWE..",
    "..EWWDKEEKDWWE..",
    "..EWWDKEEKDWWE..",
    "..EWWWWWWWWWWE..",
    "..EEEEEEEEEEEE..",
    "................",
    "................",
    "................",
]

CHEST_OPEN = [
    "..EEEEEEEEEEEE..",
    "..EWWWWWWWWWWE..",
    "..EWWWWWWWWWWE..",
    "..EEEEEEEEEEEE..",
    "...KKKKKKKKKK...",
    "...KEKKKKKKEK...",
    "...KKKKKKKKKK...",
    "..EEEEEEEEEEEE..",
    "..EWWWWWWWWWWE..",
    "..EWWWWWWWWWWE..",
    "..EWWWWWWWWWWE..",
    "..EEEEEEEEEEEE..",
    "................",
    "................",
    "................",
    "................",
]

GUARD_A = [
    "....GGGGGG......",
    "...GSSSSSSG.....",
    "...SSSSSSSS.....",
    "...SSC##CSS.....",
    "...SSSSSSSS.....",
    "....SSSSSS......",
    "..SSSSSSSSSS....",
    "..SSSSSSSSSS....",
    ".KSSSC##CSSSK...",
    ".KSSSSSSSSSSK...",
    ".KS.SSSSSSS.K...",
    "...SSSSSSSS.....",
    "...SSSSSSSS.....",
    "...SSS..SSS.....",
    "...SSS..SSS.....",
    "..KKKK..KKKK....",
]

# The falling stalactite (VER 1.4, kind 6): a rock spike,
# broad at the ceiling, tapering to the point.
STAL = [
    "SSSSSSSSSSSSSSSS",
    "SFSSSSSSSSSSSSSS",
    ".FSSSSSSSSSSSSS.",
    ".FSSSSSSSSSSSSS.",
    "..FSSSSSSSSSSS..",
    "..FSSSSSSSSSSS..",
    "...FSSSSSSSSS...",
    "...FSSSSSSSSS...",
    "....FSSSSSSS....",
    "....FSSSSSSS....",
    ".....FSSSSS.....",
    ".....FSSSSS.....",
    "......FSSS......",
    "......FSSS......",
    ".......FS.......",
    ".......SS.......",
]

GUARD_B = [
    "....GGGGGG......",
    "...GSSSSSSG.....",
    "...SSSSSSSS.....",
    "...SSC##CSS.....",
    "...SSSSSSSS.....",
    "....SSSSSS......",
    "..SSSSSSSSSS....",
    "..SSSSSSSSSS....",
    ".KSSSC##CSSSK...",
    ".KSSSSSSSSSSK...",
    "..KSSSSSSSK.....",
    "...SSSSSSSS.....",
    "...SSSSSSSS.....",
    "...SSS...SSS....",
    "..SSS.....SSS...",
    "..KKK.....KKK...",
]

# ----------------------------------------------------------------
# VER 1.6 tiles: the dying challenger (standing / fallen), the
# light of the Bane Orb (two sparkle frames) and the Bane Orb
# itself (the HUD icon). Colours: H hood green 3, S skin 12,
# N cloak dark blue 11, W bandage white 6, D leather 8,
# F blade light 15, E gold 14, C orb light 4, B orb shade 5.
# ----------------------------------------------------------------
_CM2 = {'.': 0, 'K': 1, 'H': 3, 'C': 4, 'B': 5, 'W': 6,
        'D': 8, 'N': 11, 'S': 12, 'F': 15, 'E': 14, '#': 6}

CHAL = [
    "................",
    ".....HHHH.......",
    "....HHHHHH......",
    "....HSSSSH......",
    "....HSKSSH......",
    "...NNNNNN.......",
    "..NNWWNNN..F....",
    "..NWWNNN...F....",
    "..NNWWNNN..F....",
    "...NNNNN...E....",
    "...NDDDN...F....",
    "...NNNNN...F....",
    "...NNNNN...F....",
    "...NN.NN...F....",
    "...NN.NN...F....",
    "..DDD.DDD..F....",
]

CHAL_DOWN = [
    "................",
    "................",
    "................",
    "................",
    "................",
    "................",
    "................",
    "................",
    "................",
    "................",
    "................",
    "................",
    "..HHH...........",
    ".HSSSHNNNNNNNN..",
    ".HHHNNWWNNNNNDD.",
    "....NNNNNNNNDDDD",
]

GLOW_A = [
    ".......E........",
    ".......E........",
    ".......E........",
    ".......E........",
    "....E..E..E.....",
    ".....E.E.E......",
    "..E...EFFE...E..",
    ".EE..EF##FE..EE.",
    ".EE..EF##FE..EE.",
    "..E...EFFE...E..",
    ".....E.E.E......",
    "....E..E..E.....",
    ".......E........",
    ".......E........",
    ".......E........",
    ".......E........",
]

GLOW_B = [
    "................",
    ".......E........",
    ".......E........",
    ".....E.E.E......",
    "......EEE.......",
    "..E..EFFE..E....",
    "...E.F###F.E....",
    ".EE..F###F..EE..",
    ".EE..F###F..EE..",
    "...E.F###F.E....",
    "..E..EFFE..E....",
    "......EEE.......",
    ".....E.E.E......",
    ".......E........",
    ".......E........",
    "................",
]

BANE_ORB = [
    "................",
    ".......E........",
    "....E.....E.....",
    ".....NNNNN......",
    "...NNCCCCNN.....",
    "...NCCNNNBN..E..",
    "..E.NNENNBB.....",
    "....NNEEEBB.....",
    "....NNNENBBB....",
    ".....NBBBBB.....",
    "....E.BBBB..E...",
    ".....NNNNN......",
    ".......E........",
    "....E.....E.....",
    ".......E........",
    "................",
]


def main():
    player = parse_tile("player_tile")
    moco = parse_tile("enemy_tile")
    flappy = parse_tile("flappy_tile")
    dash = parse_tile("dash_tile")

    walk_a = with_rows(player, {
        13: [0x00, 0xBB, 0xBB, 0x00, 0x00, 0xBB, 0xBB, 0x00],
        14: [0x00, 0xBB, 0xBB, 0x00, 0x00, 0xBB, 0xBB, 0x00],
        15: [0x08, 0x88, 0x88, 0x00, 0x00, 0x88, 0x88, 0x80],
    })
    walk_b = with_rows(player, {
        11: [0x00, 0xBB, 0xBB, 0xBB, 0xBB, 0xBB, 0xEE, 0xE0],
        13: [0x00, 0x00, 0xBB, 0xBB, 0xBB, 0xBB, 0x00, 0x00],
        14: [0x00, 0x00, 0xBB, 0xBB, 0xBB, 0xBB, 0x00, 0x00],
        15: [0x00, 0x08, 0x88, 0x88, 0x08, 0x88, 0x80, 0x00],
    })
    # moco B: body rows 3-11 shifted down one row (a squash),
    # the old bottom row drops, feet land apart.
    mb = [0] * 128
    for r in range(3, 12):
        mb[(r + 1) * 8:(r + 2) * 8] = moco[r * 8:(r + 1) * 8]
    mb[13 * 8:14 * 8] = [0x0A, 0xA0, 0x00, 0x00, 0x00, 0x00, 0xAA, 0xA0]
    dash_b = with_rows(dash, {
        11: [0x00, 0x08, 0x80, 0x88, 0x08, 0x80, 0x88, 0x00],
        12: [0x00, 0x08, 0x80, 0x88, 0x08, 0x80, 0x88, 0x00],
        13: [0x00, 0x08, 0x80, 0x88, 0x08, 0x80, 0x88, 0x00],
    })
    flappy_b = with_rows(flappy, {
        7: [0x00, 0xBB, 0xBB, 0xBB, 0xBB, 0xB0, 0x00, 0x00],
        8: [0xA0, 0xBB, 0xBB, 0xBB, 0xB0, 0x00, 0x00, 0x00],
        9: [0xAA, 0x0B, 0xB0, 0x00, 0x00, 0x0B, 0xB0, 0x00],
    })
    bolt = [0] * 128
    bolt_rows = {
        5:  [0x00, 0x00, 0x00, 0x11, 0x11, 0x00, 0x00, 0x00],
        6:  [0x00, 0x00, 0x01, 0xDD, 0x11, 0x10, 0x00, 0x00],
        7:  [0x00, 0x00, 0x01, 0xDD, 0xAA, 0x11, 0x00, 0x00],
        8:  [0x00, 0x00, 0x01, 0xDA, 0xAA, 0xA1, 0x00, 0x00],
        9:  [0x00, 0x00, 0x00, 0x1A, 0xAA, 0x10, 0x00, 0x00],
        10: [0x00, 0x00, 0x00, 0x11, 0x11, 0x00, 0x00, 0x00],
    }
    bolt = with_rows(bolt, bolt_rows)

    quads = quad_bytes(NUL)
    blocks = [
        emit("nulgard_tl_tile", quads["tl"],
             "VER 1.2: NULGARDE, the final boss (written over\n"
             "; patterns 242-245 while the kind is 1). Original."),
        emit("nulgard_tr_tile", quads["tr"]),
        emit("nulgard_bl_tile", quads["bl"]),
        emit("nulgard_br_tile", quads["br"]),
        emit("player_walk_a_tile", walk_a,
             "VER 1.2: player walk frame A (pattern 250)"),
        emit("player_walk_b_tile", walk_b,
             "VER 1.2: player walk frame B (pattern 251)"),
        emit("moco_b_tile", mb,
             "VER 1.2: moco frame B, squashed (pattern 252)"),
        emit("dash_b_tile", dash_b,
             "VER 1.2: dashhorn frame B (pattern 253)"),
        emit("flappy_b_tile", flappy_b,
             "VER 1.2: flappy frame B, wings down (pattern 254)"),
        emit("tile_bolt", bolt,
             "VER 1.2: the abyss bolt (pattern 255)"),
        emit("chest_closed_tile", tile16(CHEST_CLOSED, _CM),
             "VER 1.4: treasure chest, closed (pattern 16)"),
        emit("chest_open_tile", tile16(CHEST_OPEN, _CM),
             "VER 1.4: treasure chest, open (pattern 17)"),
        emit("guardian_a_tile", tile16(GUARD_A, _CM),
             "VER 1.4: the branch guardian (pattern 18)"),
        emit("guardian_b_tile", tile16(GUARD_B, _CM),
             "VER 1.4: the branch guardian, frame B (pattern 19)"),
        emit("elder_flappy_tile",
             remap(flappy, {11: 5, 10: 14, 14: 10}),
             "VER 1.4: elder flappy (pattern 20)"),
        emit("elder_flappy_b_tile",
             remap(flappy_b, {11: 5, 10: 14, 14: 10}),
             "VER 1.4: elder flappy, frame B (pattern 21)"),
        emit("sdash_tile",
             remap(dash, {8: 10, 9: 8}),
             "VER 1.4: strong dashhorn (pattern 22)"),
        emit("sdash_b_tile",
             remap(dash_b, {8: 10, 9: 8}),
             "VER 1.4: strong dashhorn, frame B (pattern 23)"),
        emit("stalactite_tile", tile16(STAL, _CM),
             "VER 1.4: falling stalactite (pattern 24)"),
        emit("challenger_tile", tile16(CHAL, _CM2),
             "VER 1.6: the dying challenger (pattern 25)"),
        emit("challenger_down_tile", tile16(CHAL_DOWN, _CM2),
             "VER 1.6: the challenger, fallen (pattern 26)"),
        emit("glow_a_tile", tile16(GLOW_A, _CM2),
             "VER 1.6: the Bane Orb light, frame A (pattern 27)"),
        emit("glow_b_tile", tile16(GLOW_B, _CM2),
             "VER 1.6: the Bane Orb light, frame B (pattern 28)"),
        emit("bane_orb_tile", tile16(BANE_ORB, _CM2),
             "VER 1.6: the Bane Orb, HUD icon (pattern 29)"),
    ]
    out = "\n".join(blocks) + "\n"
    (HERE / "asm_tile_block.inc").write_text(out)
    print(f"asm_tile_block.inc: {len(out)} bytes")

    try:
        from PIL import Image
        pal = {0: (40, 40, 80), 1: (8, 8, 8), 13: (128, 128, 128),
               14: (224, 224, 64), 15: (176, 176, 176),
               10: (224, 64, 64)}
        img = Image.new("RGB", (32, 32), pal[0])
        px = img.load()
        for y, r in enumerate(NUL):
            for x, ch in enumerate(r):
                if ch != '.':
                    px[x, y] = pal[CH[ch]]
        img = img.resize((256, 256), Image.NEAREST)
        img.save(HERE.parent / "hidden_files/ver12_verify/nulgard_preview.png")
        print("preview saved")
    except ImportError:
        print("PIL not available, no preview")

if __name__ == "__main__":
    main()
