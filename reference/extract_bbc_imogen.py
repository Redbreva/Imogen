#!/usr/bin/env python3
"""
Decodes pixel-exact 1986 BBC Micro Mode 4 sprites from Disc029-ImogenSTDP.ssd
($.icodata and $.sprdata) using the exact 6502 column-stream format:
  Header: [ox(i8), oy(i8), ncols(u8), maxh(u8)]
  Stream (MSB-first 2-bit pairs):
    00 -> clear pixel (0: black line / mask)
    01 -> set pixel   (1: cyan / yellow fill)
    10 -> transparent (skip)
    11 -> end of column (advance X, reset Y to oy bottom)
"""

from pathlib import Path
from PIL import Image, ImageDraw

SSD_PATH = Path("/tmp/imogen_bbc_ref/imogen.ssd")
OUT_DIR = Path("/tmp/imogen_bbc_ref")


def read_ssd_files(path: Path) -> dict[str, bytes]:
    data = path.read_bytes()
    nfiles = data[261] // 8
    out = {}
    for i in range(nfiles):
        o = 8 + i * 8
        o2 = 256 + 8 + i * 8
        name = data[o:o+7].decode("ascii", errors="replace").strip()
        length = data[o2+4] | (data[o2+5] << 8) | (((data[o2+6] >> 4) & 3) << 16)
        sec = data[o2+7] | ((data[o2+6] & 3) << 8)
        out[name] = data[sec*256 : sec*256 + length]
    return out


def decode_bbc_sprite(blob: bytes, fg=(0, 255, 255, 255), bg=(0, 0, 0, 255), flip_x=False) -> tuple[Image.Image, dict]:
    ox = blob[0] - 256 if blob[0] >= 128 else blob[0]
    oy = blob[1] - 256 if blob[1] >= 128 else blob[1]
    ncols = blob[2]
    maxh = blob[3]
    if ncols == 0 or maxh == 0 or ncols > 80:
        return Image.new("RGBA", (1, 1), (0, 0, 0, 0)), {"ox": ox, "oy": oy, "w": ncols, "h": maxh}

    cols: list[list[int]] = []
    cur: list[int] = []
    for by in blob[4:]:
        for shift in (6, 4, 2, 0):
            code = (by >> shift) & 3
            if code == 3:
                cols.append(cur)
                cur = []
                if len(cols) >= ncols:
                    break
            else:
                cur.append(code)
        if len(cols) >= ncols:
            break
    while len(cols) < ncols:
        cols.append(cur)
        cur = []

    h = max([maxh] + [len(c) for c in cols])
    w = ncols
    # In $.G ($160d), normal orientation steps X right-to-left (DEY from col w-1 down to 0)
    # and steps Y bottom-to-top (from row h-1 up to 0).
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = im.load()
    for ci, col_pixels in enumerate(cols):
        x = ci if flip_x else (w - 1 - ci)
        for ri, code in enumerate(col_pixels):
            y = h - 1 - ri
            if 0 <= x < w and 0 <= y < h:
                if code == 0:
                    px[x, y] = bg
                elif code == 1:
                    px[x, y] = fg
    return im, {"ox": ox, "oy": oy, "w": w, "h": h}


def main():
    files = read_ssd_files(SSD_PATH)

    # 1. Decode icodata (indices 1..9, yellow on black)
    ico = files["icodata"]
    iptrs = [ico[i] | (ico[i+1] << 8) for i in range(0, ico[0], 2)]
    sheet_ico = Image.new("RGB", (5 * 110 + 20, 2 * 110 + 40), (18, 18, 28))
    dr = ImageDraw.Draw(sheet_ico)
    dr.text((10, 8), "Decoded $.icodata (Yellow #FF0 / Black)", fill=(255, 255, 0))
    for idx in range(1, len(iptrs)):
        p = iptrs[idx]
        end = iptrs[idx+1] if idx+1 < len(iptrs) else len(ico)
        spr_im, meta = decode_bbc_sprite(ico[p:end], fg=(254, 251, 57, 255), bg=(0, 0, 0, 255), flip_x=False)
        r, c = divmod(idx - 1, 5)
        x0, y0 = 10 + c * 110, 34 + r * 110
        up = spr_im.resize((spr_im.width * 3, spr_im.height * 3), Image.Resampling.NEAREST)
        sheet_ico.paste(up, (x0 + (100 - up.width)//2, y0 + (82 - up.height)//2), up)
        dr.text((x0 + 4, y0 + 84), f"ico[{idx}] {meta['w']}x{meta['h']}", fill=(255, 255, 160))
    sheet_ico.save(OUT_DIR / "decoded_ico.png")

    # 2. Decode all unique sprdata entries (black lines on bright BBC cyan)
    spr = files["sprdata"]
    raw_ptrs = [spr[i] | (spr[i+1] << 8) for i in range(0, spr[0], 2)]
    uniq = sorted(set(raw_ptrs))
    ptr_to_indices = {p: [i for i, rp in enumerate(raw_ptrs) if rp == p] for p in uniq}

    cols_n = 10
    cw, ch = 108, 112
    rows_n = (len(uniq) + cols_n - 1) // cols_n
    sheet_spr = Image.new("RGB", (cols_n * cw + 20, rows_n * ch + 40), (0, 120, 128))
    sdr = ImageDraw.Draw(sheet_spr)
    sdr.text((10, 8), f"Decoded $.sprdata ({len(uniq)} unique / {len(raw_ptrs)} entries)", fill=(255, 255, 255))
    for u_i, p in enumerate(uniq):
        end = uniq[u_i + 1] if u_i + 1 < len(uniq) else len(spr)
        spr_im, meta = decode_bbc_sprite(spr[p:end], fg=(139, 253, 255, 255), bg=(0, 0, 0, 255), flip_x=True)
        r, c = divmod(u_i, cols_n)
        x0, y0 = 10 + c * cw, 34 + r * ch
        sc = min(3, max(1, 86 // max(1, max(spr_im.width, spr_im.height))))
        up = spr_im.resize((spr_im.width * sc, spr_im.height * sc), Image.Resampling.NEAREST)
        sheet_spr.paste(up, (x0 + (cw - 8 - up.width)//2, y0 + (ch - 26 - up.height)//2), up)
        ids_str = ",".join(str(k) for k in ptr_to_indices[p][:2])
        sdr.text((x0 + 2, y0 + ch - 24), f"u{u_i}[{ids_str}] {meta['w']}x{meta['h']}", fill=(255, 255, 0))
    sheet_spr.save(OUT_DIR / "decoded_spr.png")
    print("Wrote decoded_ico.png and decoded_spr.png")


if __name__ == "__main__":
    main()
