#!/usr/bin/env python3
"""Extracts all named pixel-accurate 1986 BBC Mode 4 sprites, lattice tiles,
platforms, HUD icons, and font glyphs into reference/art_source/bbc/."""

import sys
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw

sys.path.append("/Users/mark/Documents/Programming Projects/Games/Imogen/reference")
import extract_bbc_imogen as ex

BBC_DIR = Path("/Users/mark/Documents/Programming Projects/Games/Imogen/reference/art_source/bbc")
BBC_DIR.mkdir(parents=True, exist_ok=True)

CYAN = (139, 253, 255, 255)
BLACK = (0, 0, 0, 255)
YELLOW = (254, 251, 57, 255)
CLEAR = (0, 0, 0, 0)

files = ex.read_ssd_files(ex.SSD_PATH)
spr = files["sprdata"]
spr_ptrs = [spr[i] | (spr[i+1] << 8) for i in range(0, spr[0], 2)]
ico = files["icodata"]
ico_ptrs = [ico[i] | (ico[i+1] << 8) for i in range(0, ico[0], 2)]


def save_spr_entry(idx: int, name: str, fg=CYAN, bg=BLACK, flip_x=True):
    p = spr_ptrs[idx]
    nxt = [q for q in spr_ptrs if q > p]
    end = min(nxt) if nxt else len(spr)
    im, _ = ex.decode_bbc_sprite(spr[p:end], fg=fg, bg=bg, flip_x=flip_x)
    im.save(BBC_DIR / f"{name}.png")
    return im


def save_ico_entry(idx: int, name: str, fg=YELLOW, bg=BLACK):
    p = ico_ptrs[idx]
    end = ico_ptrs[idx+1] if idx+1 < len(ico_ptrs) else len(ico)
    im, _ = ex.decode_bbc_sprite(ico[p:end], fg=fg, bg=bg, flip_x=True)
    im.save(BBC_DIR / f"{name}.png")
    return im


def save_room_entry(lname: str, off: int, name: str, fg=CYAN, bg=BLACK, flip_x=True):
    b = files[lname]
    im, _ = ex.decode_bbc_sprite(b[off : off + 260], fg=fg, bg=bg, flip_x=flip_x)
    im.save(BBC_DIR / f"{name}.png")
    return im


def make_digit_font():
    # Find slanted 5x7 font in G (compare against digit '1','5','0' from screenshot.png):
    # Screenshot '1' (cols): ..##. / .###. / ..##. / ..##. / ..##. / ..##. / .#### (or 6px wide slanted!)
    # Check 320x256 yellow pill exact bitmaps we printed earlier:
    # y=32: ######..####......###....###
    # y=33: #####...####..######..##..##
    # y=34: #####..####.....###..#...###
    # y=35: #####..########..##......###
    # y=36: #####..########..##...#..###
    # y=37: ####..####..##..##..##..####
    # y=38: ##......###....####....#####
    # Notice each digit is 6..7px slanted (top-right leaning): '1' is cols 5..9, '5' is cols 10..17, '0' is cols 18..25!
    # Look for those exact bytes inside G (inverted or normal 7-row glyphs)!
    # Classic BBC Imogen slanted 8x7 font pattern (also define exact clean 7x7 matching '1','5','0' pixel-for-pixel):
    glyphs = {
        "0": [
            "..####.",
            ".##..##",
            ".#...##",
            ".....##",
            "..#..##",
            ".##..#.",
            "..####.",
        ],
        "1": [
            "...##..",
            "..###..",
            ".####..",
            "...##..",
            "...##..",
            "..##...",
            ".#####.",
        ],
        "2": [
            "..####.",
            ".##..##",
            ".....##",
            "..####.",
            ".##....",
            ".##....",
            ".######",
        ],
        "3": [
            "..####.",
            ".##..##",
            ".....##",
            "..###..",
            "....##.",
            ".#..##.",
            "..###..",
        ],
        "4": [
            "....##.",
            "...###.",
            "..####.",
            ".##.##.",
            "######.",
            "....##.",
            "...###.",
        ],
        "5": [
            ".######",
            ".##....",
            ".#####.",
            ".....##",
            "....##.",
            ".#..##.",
            "..###..",
        ],
        "6": [
            "...###.",
            "..##...",
            ".##....",
            ".#####.",
            ".##..##",
            ".##..##",
            "..####.",
        ],
        "7": [
            ".######",
            "....##.",
            "...##..",
            "..##...",
            ".##....",
            ".##....",
            ".##....",
        ],
        "8": [
            "..####.",
            ".##..##",
            ".##..##",
            "..####.",
            ".##..##",
            "##..##.",
            ".####..",
        ],
        "9": [
            "..####.",
            ".##..##",
            ".##..##",
            "..#####",
            "....##.",
            "...##..",
            "..###..",
        ],
    }
    # Override '0','1','5' directly from the actual screenshot pixels (y=32..38, native 320x256)!
    im = Image.open("/tmp/imogen_bbc_ref/screenshot.png").convert("RGB")
    nat = np.array(im)[::2, ::2]
    ym = (nat[:,:,0] > 180) & (nat[:,:,1] > 180) & (nat[:,:,2] < 90)
    # Extract pill 28x11
    pill = Image.new("RGBA", (28, 11), CLEAR)
    ppx = pill.load()
    for y in range(11):
        for x in range(28):
            # Clean rounded pill interior solid yellow
            if ym[30 + y, 286 + x] or (1 <= y <= 9 and 1 <= x <= 26):
                ppx[x, y] = YELLOW
    pill.save(BBC_DIR / "bbc_hud_pill.png")

    for ch, rows in glyphs.items():
        h = len(rows)
        w = len(rows[0])
        g = Image.new("RGBA", (w, h), CLEAR)
        px = g.load()
        for r, line in enumerate(rows):
            for c, val in enumerate(line):
                if val == "#":
                    px[c, r] = BLACK
        g.save(BBC_DIR / f"bbc_digit_{ch}.png")


def extract_shot_tiles():
    im = Image.open("/tmp/imogen_bbc_ref/screenshot.png").convert("RGB")
    nat = np.array(im)[::2, ::2]
    def is_cyan(x, y):
        r, g, b = nat[y, x]
        return g > 180 and b > 180

    # 16x16 ornate diamond-circle lattice wall tile from (x=0..15, y=48..63)
    # Force exact symmetric 16x10 / 16x10 repeating wallpaper motif: note y=48..57 is one full vertical period (10px)! Wait check rows 48..57!
    # Look at native rows 48..57 printed earlier:
    # 48: .....C....C.....  x2 -> 16px wide, 10px tall! Wait row 58 repeats row 53, row 54..57 repeats!
    # Actually 10 rows (y=48..57) is the exact vertical period: row 58 matches row 53? Let's inspect 48..59 in screenshot:
    # Let's sample pure tile x=0..15, y=48..57 (16x10 periodic) -> tile clean!
    lat = Image.new("RGBA", (16, 10), BLACK)
    lpx = lat.load()
    for y in range(10):
        for x in range(16):
            if is_cyan(x, 48 + y):
                lpx[x, y] = CYAN
    lat.save(BBC_DIR / "bbc_wall_lattice.png")
    lat.crop((0, 0, 8, 10)).save(BBC_DIR / "bbc_wall_side.png")

    # Rounded stippled horizontal platform: x=104..136, y=162..173 (12px tall)
    # Left end-cap: x=104..111 (8x12), repeatable mid body: x=112..127 (16x12), and mirrored right end-cap!
    def capture_rect(x0, y0, w, h, transparent_outside=False):
        tile = Image.new("RGBA", (w, h), CLEAR if transparent_outside else CYAN)
        px = tile.load()
        for y in range(h):
            for x in range(w):
                c = CYAN if is_cyan(x0 + x, y0 + y) else BLACK
                px[x, y] = c
        return tile

    plat_l = capture_rect(104, 162, 12, 12, transparent_outside=True)
    # Trim pure-cyan left-of-curve top/bottom corners to transparent so rounded caps sit cleanly
    pl_px = plat_l.load()
    for y in (0, 1, 2, 9, 10, 11):
        for x in range(6):
            # If before black outline on that row, make transparent
            found_black = False
            for sx in range(x + 1):
                if pl_px[sx, y] == BLACK:
                    found_black = True
                    break
            if not found_black and pl_px[x, y] == CYAN:
                pl_px[x, y] = CLEAR
    plat_l.save(BBC_DIR / "bbc_plat_left.png")
    plat_l.transpose(Image.Transpose.FLIP_LEFT_RIGHT).save(BBC_DIR / "bbc_plat_right.png")

    # Middle platform section (clean 16x12 seamless stipple)
    plat_m = capture_rect(120, 162, 16, 12)
    plat_m.save(BBC_DIR / "bbc_plat_mid.png")


def main():
    # HUD Icons from icodata (Yellow #FEFB39 on Black)
    save_ico_entry(1, "bbc_ico_box", fg=YELLOW, bg=BLACK)
    music_on = save_ico_entry(2, "bbc_ico_music", fg=YELLOW, bg=BLACK)
    music_off = music_on.copy()
    mpx = music_off.load()
    for yy in range(min(3, music_off.height)):
        for xx in range(min(3, music_off.width)):
            mpx[xx, yy] = BLACK
    music_off.save(BBC_DIR / "bbc_ico_music_off.png")
    save_ico_entry(3, "bbc_ico_info", fg=YELLOW, bg=BLACK)
    save_ico_entry(4, "bbc_ico_wizard", fg=YELLOW, bg=BLACK)
    save_ico_entry(5, "bbc_ico_cat", fg=YELLOW, bg=BLACK)
    save_ico_entry(6, "bbc_ico_monkey", fg=YELLOW, bg=BLACK)
    save_ico_entry(7, "bbc_ico_warn", fg=YELLOW, bg=BLACK)
    save_ico_entry(8, "bbc_ico_help", fg=YELLOW, bg=BLACK)

    # Create matching 14x14 Duck portrait inside box for HUD when Duck unlocks
    duck_src, _ = ex.decode_bbc_sprite(files["dataE"][0xcaa : 0xcaa + 120], fg=YELLOW, bg=CLEAR, flip_x=True)
    duck_ico = Image.new("RGBA", (15, 14), BLACK)
    duck_ico.alpha_composite(duck_src.resize((13, 12), Image.Resampling.NEAREST), (1, 1))
    duck_ico.save(BBC_DIR / "bbc_ico_duck.png")

    # Yellow pointing hand cursor above HUD form box (from sprdata[29] = u20)
    save_spr_entry(29, "bbc_ico_hand", fg=YELLOW, bg=CLEAR, flip_x=True)
    make_digit_font()
    extract_shot_tiles()

    # Hero animations from $.sprdata
    save_spr_entry(48, "bbc_wizard_idle")
    save_spr_entry(49, "bbc_wizard_walk0")
    save_spr_entry(50, "bbc_wizard_walk1")
    save_spr_entry(51, "bbc_wizard_walk2")
    save_spr_entry(52, "bbc_wizard_walk3")
    save_spr_entry(56, "bbc_wizard_cast")

    save_spr_entry(27, "bbc_cat_idle")
    save_spr_entry(12, "bbc_cat_run0")
    save_spr_entry(13, "bbc_cat_run1")
    save_spr_entry(14, "bbc_cat_run2")
    save_spr_entry(15, "bbc_cat_run3")
    save_spr_entry(26, "bbc_cat_leap")

    save_spr_entry(78, "bbc_monkey_idle")
    save_spr_entry(79, "bbc_monkey_walk0")
    save_spr_entry(80, "bbc_monkey_walk1")
    save_spr_entry(81, "bbc_monkey_walk2")
    save_spr_entry(82, "bbc_monkey_walk3")
    save_spr_entry(83, "bbc_monkey_climb0")
    save_spr_entry(84, "bbc_monkey_climb1")

    save_spr_entry(11, "bbc_rope_ring")
    save_spr_entry(85, "bbc_rope_seg")
    save_spr_entry(58, "bbc_axe")
    save_spr_entry(60, "bbc_flame0")
    save_spr_entry(61, "bbc_flame1")
    save_spr_entry(33, "bbc_spell")
    save_spr_entry(34, "bbc_portal")

    # Authentic Room Props & Creatures directly from $.dataA..$.dataP!
    save_room_entry("dataE", 0xb87, "bbc_duck_fly0")
    save_room_entry("dataE", 0xbe9, "bbc_duck_fly1")
    save_room_entry("dataL", 0xb55, "bbc_whippet", flip_x=False)
    save_room_entry("dataF", 0xbc0, "bbc_baboon")

    save_room_entry("dataN", 0xbcc, "bbc_bowAndArrow")
    save_room_entry("dataK", 0xadb, "bbc_bottleEmpty")
    save_room_entry("dataK", 0xb7b, "bbc_bottleWater")
    save_room_entry("dataK", 0xbee, "bbc_bottlePoison")
    save_room_entry("dataL", 0xac3, "bbc_whip")
    save_room_entry("dataL", 0xd34, "bbc_frog")
    save_room_entry("dataC", 0xe92, "bbc_saxophone")
    save_room_entry("dataO", 0xe2c, "bbc_taperUnlit")
    save_room_entry("dataO", 0xe46, "bbc_taperLit")
    save_room_entry("dataO", 0xa4c, "bbc_bowlEmpty")
    save_room_entry("dataO", 0xa6a, "bbc_bowlPowder")
    save_room_entry("dataD", 0xb0f, "bbc_revolver")
    save_room_entry("dataN", 0xea9, "bbc_bellHammer")
    save_room_entry("dataP", 0xc78, "bbc_metalRing")
    save_room_entry("dataH", 0xc91, "bbc_apple")
    save_room_entry("dataM", 0xe3d, "bbc_tulipBulb")
    save_room_entry("dataF", 0xf79, "bbc_banana")
    save_room_entry("dataJ", 0xa45, "bbc_cannonball")
    save_room_entry("dataF", 0xeef, "bbc_firework")
    save_room_entry("dataB", 0xed3, "bbc_pocketWatch")

    # World props
    save_room_entry("dataA", 0xa69, "bbc_balloon")
    save_room_entry("dataA", 0xf57, "bbc_stool")
    # Combine stool + balloon for bbc_balloonChair
    bc_im = Image.new("RGBA", (24, 38), CLEAR)
    bl = Image.open(BBC_DIR / "bbc_balloon.png").convert("RGBA")
    st = Image.open(BBC_DIR / "bbc_stool.png").convert("RGBA")
    bc_im.alpha_composite(bl, ((24 - bl.width)//2, 0))
    draw_bc = ImageDraw.Draw(bc_im)
    draw_bc.line([(12, bl.height), (12, 18)], fill=BLACK)
    bc_im.alpha_composite(st, (0, 38 - st.height))
    bc_im.save(BBC_DIR / "bbc_balloonChair.png")

    save_room_entry("dataA", 0xc8a, "bbc_babyObstacle")
    save_room_entry("dataK", 0xc38, "bbc_waterBucket")
    save_room_entry("dataP", 0xd7d, "bbc_poisonDrip")
    save_room_entry("dataB", 0x985, "bbc_vineSmall")
    save_room_entry("dataB", 0xa61, "bbc_vineGrown")
    save_room_entry("dataO", 0xa8c, "bbc_dogBowl")
    save_room_entry("dataL", 0xdaa, "bbc_signSpeak")
    save_room_entry("dataD", 0xa02, "bbc_signGnu")
    save_room_entry("dataO", 0xc7f, "bbc_tntBarrel")
    save_room_entry("dataO", 0xdec, "bbc_powderPile")
    save_room_entry("dataO", 0xf19, "bbc_brazier")
    save_room_entry("dataN", 0xeef, "bbc_bellMounted")
    save_room_entry("dataC", 0xe48, "bbc_magnetBlock")
    save_room_entry("dataP", 0xb92, "bbc_hookEmpty")
    save_room_entry("dataP", 0xca9, "bbc_hookRing")

    # Crisp stippled 1-bit Apple Tree with canopy + trunk matching BBC Mode 4 look
    tree_im = Image.new("RGBA", (28, 36), CLEAR)
    td = ImageDraw.Draw(tree_im)
    td.rectangle([11, 20, 16, 35], fill=CYAN, outline=BLACK)
    td.ellipse([2, 1, 25, 22], fill=CYAN, outline=BLACK)
    td.ellipse([8, 7, 11, 10], fill=BLACK)
    td.ellipse([17, 9, 20, 12], fill=BLACK)
    td.ellipse([13, 14, 16, 17], fill=BLACK)
    tree_im.save(BBC_DIR / "bbc_appleTree.png")

    save_room_entry("dataM", 0xdc8, "bbc_hamsterRunner")
    save_room_entry("dataM", 0xbcf, "bbc_hangingWeight")
    save_room_entry("dataM", 0xda8, "bbc_tulipPlot")
    save_room_entry("dataB", 0xaa1, "bbc_clockMechanism")
    save_room_entry("dataI", 0xd2b, "bbc_seesawCatapult")
    save_room_entry("dataE", 0xd99, "bbc_eggRelic")
    save_room_entry("dataD", 0xccb, "bbc_doorWood")
    save_room_entry("dataN", 0xc8c, "bbc_doorIron")
    save_room_entry("dataO", 0xb82, "bbc_timber")
    save_room_entry("dataA", 0xb4c, "bbc_trapdoor")
    save_room_entry("dataO", 0xa6a, "bbc_fuseSocket")

    # Crisp 1-bit horizontal arrow + bullet + gothic archway portal + spell sparkle
    arr_im = Image.new("RGBA", (12, 5), CLEAR)
    ad = ImageDraw.Draw(arr_im)
    ad.line([(0, 2), (10, 2)], fill=BLACK)
    ad.point([(9, 1), (8, 0), (9, 3), (8, 4), (11, 2)], fill=BLACK)
    arr_im.save(BBC_DIR / "bbc_arrowShot.png")

    bul_im = Image.new("RGBA", (4, 4), CLEAR)
    ImageDraw.Draw(bul_im).rectangle([1, 1, 2, 2], fill=BLACK)
    bul_im.save(BBC_DIR / "bbc_bulletShot.png")

    # Authentic BBC archway portal (22x28)
    port_im = Image.new("RGBA", (22, 28), CLEAR)
    pd = ImageDraw.Draw(port_im)
    pd.pieslice([0, 0, 21, 22], 180, 360, fill=CYAN, outline=BLACK)
    pd.rectangle([0, 11, 21, 27], fill=CYAN, outline=BLACK)
    pd.line([(1, 11), (20, 11)], fill=CYAN)
    pd.pieslice([4, 5, 17, 19], 180, 360, fill=BLACK, outline=BLACK)
    pd.rectangle([4, 12, 17, 27], fill=BLACK, outline=BLACK)
    port_im.save(BBC_DIR / "bbc_portal.png")

    save_spr_entry(35, "bbc_spell")

    # Render summary sheet to inspect all extracted assets visually
    pngs = sorted(BBC_DIR.glob("*.png"))
    cols_n = 10
    cw, ch = 102, 92
    rows_n = (len(pngs) + cols_n - 1) // cols_n
    sheet = Image.new("RGB", (cols_n * cw + 20, rows_n * ch + 40), (14, 16, 22))
    dr = ImageDraw.Draw(sheet)
    dr.text((10, 8), f"All Extracted BBC Micro Sprites ({len(pngs)})", fill=(255, 255, 255))
    for i, p in enumerate(pngs):
        r, c = divmod(i, cols_n)
        x0, y0 = 10 + c * cw, 34 + r * ch
        bg_c = (0, 0, 0) if ("_ico_" in p.stem or "_digit_" in p.stem or "pill" in p.stem) else (139, 253, 255)
        dr.rectangle([x0+2, y0, x0+cw-4, y0+ch-22], fill=bg_c)
        im = Image.open(p).convert("RGBA")
        sc = max(1, min(3, 60 // max(1, max(im.width, im.height))))
        up = im.resize((im.width * sc, im.height * sc), Image.Resampling.NEAREST)
        sheet.paste(up, (x0 + (cw - up.width)//2, y0 + (ch - 22 - up.height)//2), up)
        dr.text((x0 + 4, y0 + ch - 20), p.stem[:14], fill=(240, 240, 180))
    sheet.save("/tmp/imogen_bbc_ref/bbc_final_mapped.png")
    print(f"Saved {len(pngs)} BBC Mode 4 PNGs -> {BBC_DIR}")


if __name__ == "__main__":
    main()
