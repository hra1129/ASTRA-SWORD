#!/usr/bin/env python3
"""Generate the VER 1.6 picture data: the title screen and the
ending screen as full-screen SCREEN 8 bitmaps with dedicated
256-colour EPAL palettes, reduced from the manual's key visual
(hidden_files/manual_assets, the original 1920x1280 artwork).

Layout of each .bin file (55,040 bytes, loaded by load_picture
in main.asm from consecutive ASCII8 banks):
  +0     768 bytes: palette, 256 entries x (R, G, B), 5 bits
         per component -- the same format as pal_data.
         Entries 0-15 are copied from the game palette
         (palette.inc) so mode-3 sprites (the title's sword
         cursor) keep their colours on these screens.
  +768   54,272 bytes: the bitmap, 256 x 212, one palette
         index per dot, row major.

Title screen (following the user's design sample): the key
visual large at the top with a thin gold frame, then a deep
navy band carrying the gold serif logo "ASTRA SWORD" and the
katakana subtitle, both baked in. The menu itself (NEW GAME /
CONTINUE, the CLEARED! badge and the VER stamp) is drawn by
the game at run time over the band / picture corners, using
the palette indices exported in pic_tables.inc:
  16      the navy band colour (also the menu text backdrop)
  17-30   the band's text colours (gold ramp, cream, shadow)
  32-253  the picture's own quantised colours (222 slots)
  254     the VER stamp colour (muted light steel)
  255     spare (black)

Ending screen: the key visual full-bleed, with the gold
"THE END" logo and the ending lines baked in over a soft
dark veil at the bottom. Palette: 0-15 game entries, 16-255
quantised (240 slots).

If the master artwork is not present (a release tree), the
previously generated .bin files are kept untouched.
"""
import pathlib

from PIL import Image, ImageDraw, ImageFont

HERE = pathlib.Path(__file__).resolve().parent
ROOT = HERE.parent
MASTER = (ROOT / "hidden_files" / "manual_assets" /
          "media-generation-keyvisual-0-09de95e0-921a-431e-bfe5-966309379fc7.png")
FALLBACK = ROOT / "files" / ".src" / "media" / "keyvisual.jpg"

SERIF = "/usr/share/fonts/truetype/liberation/LiberationSerif-Bold.ttf"
TOOLS = HERE.parents[2] / "tools" / "fonts" / "genjyu"
GOTHIC = str(TOOLS / "GenJyuuGothic-Bold.ttf")
GOTHIC_MED = str(TOOLS / "GenJyuuGothic-Medium.ttf")

W, H = 256, 212
PIC_H = 148                      # title: picture rows 0..147
BAND_Y = PIC_H                   # navy band rows 148..211
NAVY = (20, 38, 74)              # the manual cover's #14264a
GOLD = (255, 217, 104)           # #ffd968
GOLD_SHADOW = (122, 90, 20)      # #7a5a14
CREAM = (253, 248, 236)          # #fdf8ec
FRAME_GOLD = (201, 150, 46)      # #c9962e

SS = 4                           # supersampling for text


def snap5(rgb):
    """Snap an (r, g, b) 8-bit triple to the EPAL 5-bit grid."""
    return tuple(round(c * 31 / 255) for c in rgb)


def unsnap5(rgb5):
    return tuple(c * 255 // 31 for c in rgb5)


def game_palette16():
    """Entries 0-15 of the game palette, from palette.inc."""
    import re
    txt = (HERE / "palette.inc").read_text()
    vals = [int(x, 16) for x in re.findall(r"0x([0-9A-Fa-f]{2})", txt)]
    assert len(vals) >= 48
    return [tuple(vals[i * 3:i * 3 + 3]) for i in range(16)]


def render_text(text, font_path, target_h, fill, shadow=None,
                shadow_dy=0, tracking=0):
    """Render one line of text at 4x and downscale. Returns an
    RGBA image trimmed to the text metrics box."""
    size = 40
    while True:
        font = ImageFont.truetype(font_path, size)
        widths = []
        for ch in text:
            box = font.getbbox(ch)
            widths.append(box[2] - box[0])
        total_w = sum(widths) + tracking * (len(text) - 1) * SS
        asc, desc = font.getmetrics()
        if asc + desc >= target_h * SS or size > 400:
            break
        size += 4
    img = Image.new("RGBA", (total_w + 8 * SS, (asc + desc) + 8 * SS),
                    (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    def draw_line(yoff, colour):
        x = 4 * SS
        for ch, w in zip(text, widths):
            d.text((x, yoff + 4 * SS), ch, font=font, fill=colour)
            x += w + tracking * SS

    if shadow is not None:
        draw_line(shadow_dy * SS, shadow + (255,))
    draw_line(0, fill + (255,))
    img = img.resize((img.width // SS, img.height // SS),
                     Image.LANCZOS)
    # crop to the glyph box and fit its height to target_h
    # exactly (font line metrics leave large empty margins,
    # which the 64-row title band cannot afford)
    box = img.getbbox()
    img = img.crop(box)
    w = max(1, round(img.width * target_h / img.height))
    return img.resize((w, target_h), Image.LANCZOS)


def quantise(img_rgb, colors):
    """Median-cut quantise an RGB image whose colours are
    already snapped to the 5-bit grid. Returns (palette list
    of 5-bit triples, index bytearray row-major)."""
    q = img_rgb.quantize(colors=colors, method=Image.MEDIANCUT,
                         dither=Image.FLOYDSTEINBERG)
    pal = q.getpalette()
    pal5 = [snap5(tuple(pal[i * 3:i * 3 + 3])) for i in range(colors)]
    return pal5, bytearray(q.tobytes())


def nearest_idx(pal5, rgb, lo=0, hi=None):
    t = snap5(rgb)
    best, bestd = lo, 1 << 30
    for i in range(lo, len(pal5) if hi is None else hi):
        d = sum((a - b) ** 2 for a, b in zip(pal5[i], t))
        if d < bestd:
            best, bestd = i, d
    return best


def build_title(kv):
    # --- picture: crop inside the painted border, resize ---
    pic = kv.crop((40, 70, 1880, 1133)).resize((W, PIC_H),
                                               Image.LANCZOS)
    d = ImageDraw.Draw(pic)
    for i in range(2):  # the thin gold frame of the sample
        d.rectangle([i, i, W - 1 - i, PIC_H - 1 - i],
                    outline=FRAME_GOLD)
    canvas = Image.new("RGB", (W, H), NAVY)
    canvas.paste(pic, (0, 0))

    # --- baked band texts: logo + subtitle. The band is
    # only 64 rows and the run-time menu needs two 8-row
    # lines below the subtitle, so the placements are
    # measured from the rendered glyph boxes, and the menu
    # rows are exported (pic_tables.inc) for main.asm. ---
    logo = render_text("ASTRA SWORD", SERIF, 21, GOLD,
                       shadow=GOLD_SHADOW, shadow_dy=2, tracking=3)
    logo_top = BAND_Y + 1
    canvas.paste(logo, ((W - logo.width) // 2, logo_top), logo)
    logo_bot = logo_top + logo.getbbox()[3]
    sub = render_text(SUBTITLE, GOTHIC, 8, CREAM, tracking=6)
    sub_top = logo_bot + 3
    canvas.paste(sub, ((W - sub.width) // 2, sub_top), sub)
    sub_bot = sub_top + sub.getbbox()[3]
    menu_y1 = sub_bot + 4
    menu_y2 = menu_y1 + 11
    assert menu_y2 + 8 <= H, (menu_y1, menu_y2)

    # snap everything to the 5-bit grid before quantising
    px = canvas.load()
    for y in range(H):
        for x in range(W):
            px[x, y] = unsnap5(snap5(px[x, y]))

    pal = [(0, 0, 0)] * 256
    pal[0:16] = game_palette16()
    pal[16] = snap5(NAVY)

    # picture colours -> indices 32..253
    art = canvas.crop((0, 0, W, PIC_H))
    art_pal, art_idx = quantise(art, 222)
    for i, c in enumerate(art_pal):
        pal[32 + i] = c
    idx = bytearray(W * H)
    for i, v in enumerate(art_idx):
        idx[i] = 32 + v

    # band colours -> indices 17..30 (navy itself -> 16)
    band = canvas.crop((0, BAND_Y, W, H))
    band_pal, band_idx = quantise(band, 14)
    navy_slot = nearest_idx(band_pal, NAVY)
    remap = {}
    nxt = 17
    for i in range(14):
        if i == navy_slot:
            remap[i] = 16
        else:
            remap[i] = nxt
            pal[nxt] = band_pal[i]
            nxt += 1
    for j, v in enumerate(band_idx):
        idx[PIC_H * W + j] = remap[v]

    pal[254] = snap5((120, 135, 165))   # VER stamp
    pal[255] = (0, 0, 0)
    cream_idx = nearest_idx(pal, CREAM, lo=17, hi=31)
    gold_idx = nearest_idx(pal, GOLD, lo=17, hi=31)
    return pal, idx, cream_idx, gold_idx, menu_y1, menu_y2


def build_ending(kv):
    img = kv.crop((200, 30, 1673, 1250)).resize((W, H),
                                                Image.LANCZOS)
    # a soft dark veil over the lower third, for the text
    veil = Image.new("L", (1, H))
    for y in range(H):
        veil.putpixel((0, y), 0 if y < 148 else
                      int(150 * (y - 148) / (H - 148)))
    veil = veil.resize((W, H))
    dark = Image.new("RGB", (W, H), (8, 12, 24))
    img = Image.composite(dark, img, veil)

    logo = render_text("THE END", SERIF, 30, GOLD,
                       shadow=(16, 20, 38), shadow_dy=2, tracking=4)
    img.paste(logo, ((W - logo.width) // 2, 14), logo)

    lines = ["THE ABYSS KING HAS FALLEN.",
             "RIO BROUGHT THE ASTRA ORB",
             "BACK TO THE TOWN OF SERENA.",
             "THE LIGHTS CAME ON AGAIN,",
             "ONE BY ONE OVER THE HARBOR."]
    y = 148
    for line in lines:
        t = render_text(line, GOTHIC_MED, 8, CREAM,
                        shadow=(10, 14, 26), shadow_dy=1, tracking=1)
        img.paste(t, ((W - t.width) // 2, y), t)
        y += 10
    t = render_text("PRESS SPACE", GOTHIC_MED, 7, (188, 200, 228),
                    shadow=(10, 14, 26), shadow_dy=1, tracking=1)
    img.paste(t, ((W - t.width) // 2, y), t)

    px = img.load()
    for y in range(H):
        for x in range(W):
            px[x, y] = unsnap5(snap5(px[x, y]))

    pal = [(0, 0, 0)] * 256
    pal[0:16] = game_palette16()
    img_pal, idx = quantise(img, 240)
    for i, c in enumerate(img_pal):
        pal[16 + i] = c
    idx = bytearray(16 + v for v in idx)
    return pal, idx


def emit(name, pal, idx):
    data = bytearray()
    for c in pal:
        data += bytes(c)
    assert len(data) == 768
    data += idx
    assert len(data) == 768 + W * H, len(data)
    (HERE / name).write_bytes(bytes(data))
    # a preview for eyeballing the result
    prev = Image.new("RGB", (W, H))
    prev.putdata([unsnap5(pal[v]) for v in idx])
    prev = prev.resize((W * 3, H * 3), Image.NEAREST)
    prev.save(HERE / (name.replace(".bin", "") + "_preview.png"))


SUBTITLE = "アストラ・ソード"


def main():
    src = MASTER if MASTER.exists() else FALLBACK
    if not src.exists():
        print("gen_pictures: master artwork not found; "
              "keeping existing pic_title.bin / pic_ending.bin")
        return
    kv = Image.open(src).convert("RGB")
    if kv.size != (1920, 1280):
        kv = kv.resize((1920, 1280), Image.LANCZOS)

    pal_t, idx_t, cream_idx, gold_idx, menu_y1, menu_y2 = \
        build_title(kv)
    emit("pic_title.bin", pal_t, idx_t)
    pal_e, idx_e = build_ending(kv)
    emit("pic_ending.bin", pal_e, idx_e)

    (HERE / "pic_tables.inc").write_text(
        "; generated by gen_pictures.py -- do not edit\n"
        "PIC_TITLE_BANK equ 9\n"
        "PIC_ENDING_BANK equ 16\n"
        "TITLE_NAVY_IDX equ 16\n"
        f"TITLE_CREAM_IDX equ {cream_idx}\n"
        f"TITLE_GOLD_IDX equ {gold_idx}\n"
        "TITLE_VER_IDX equ 254\n"
        f"TITLE_MENU_Y1 equ {menu_y1}\n"
        f"TITLE_MENU_Y2 equ {menu_y2}\n")
    print("gen_pictures: wrote pic_title.bin, pic_ending.bin, "
          "pic_tables.inc")


if __name__ == "__main__":
    main()
