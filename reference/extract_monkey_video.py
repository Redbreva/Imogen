#!/usr/bin/env python3
"""Extracts, cleans, and normalizes 10 HiRes Monkey keyframes from the uploaded video."""

import os
import subprocess
from pathlib import Path
import cv2
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

VIDEO_PATH = "/Users/mark/.gemini/antigravity/brain/1b87d3e9-6f25-4542-b98c-cfbca0dc08d8/.user_uploaded/media_1796164692025_463e8c8e.mp4"
RAW_DIR = Path("/tmp/monkey_raw")
MAT_DIR = Path("/tmp/monkey_matted")
OUT_DIR = Path("/Users/mark/Documents/Programming Projects/Games/Imogen/reference/art_source/monkey")
QA_PATH = Path("/tmp/monkey_vid_frames/monkey_cutouts_qa.png")

FRAME_SPEC = {
    "monkeyIdle": 6,
    "monkeyWalk0": 36,
    "monkeyWalk1": 42,
    "monkeyWalk2": 45,
    "monkeyWalk3": 51,
    "monkeyJump": 78,
    "monkeyClimb0": 135,
    "monkeyClimb1": 144,
    "monkeyClimb2": 153,
    "monkeyClimb3": 159,
}


def extract_raw_frames() -> None:
    RAW_DIR.mkdir(parents=True, exist_ok=True)
    cap = cv2.VideoCapture(VIDEO_PATH)
    for name, idx in FRAME_SPEC.items():
        cap.set(cv2.CAP_PROP_POS_FRAMES, idx)
        ok, fr = cap.read()
        if not ok:
            raise RuntimeError(f"Could not read frame {idx} ({name})")
        rgb = cv2.cvtColor(fr, cv2.COLOR_BGR2RGB)
        Image.fromarray(rgb).save(RAW_DIR / f"{name}.png")
    cap.release()


def keep_largest_component(arr: np.ndarray, alpha_thresh: int = 24) -> np.ndarray:
    mask = arr[:, :, 3] >= alpha_thresh
    lbl, n = ndimage.label(mask)
    if n <= 1:
        return arr
    counts = np.bincount(lbl.ravel())
    counts[0] = 0
    best = int(np.argmax(counts))
    out = arr.copy()
    out[lbl != best, 3] = 0
    return out


def defringe_edges(arr: np.ndarray) -> np.ndarray:
    """Clean neutral grey/beige background fringe from semi-transparent fur perimeter pixels."""
    out = arr.astype(np.float32)
    a = out[:, :, 3] / 255.0
    rgb = out[:, :, :3]
    # Softly suppress pixels with very low opacity
    low = out[:, :, 3] < 20
    out[low, 3] = 0
    # Color-decontaminate semi-transparent rim toward neutral background (~105, 100, 92)
    edge = (out[:, :, 3] >= 20) & (out[:, :, 3] < 230)
    if edge.any():
        bg = np.array([104.0, 100.0, 91.0], dtype=np.float32)
        ae = np.maximum(0.28, a[edge])[:, None]
        recovered = (rgb[edge] - (1.0 - ae) * bg) / ae
        out[edge, :3] = np.clip(recovered, 0, 255)
    return np.clip(out, 0, 255).astype(np.uint8)


def clean_climb_rope(arr: np.ndarray) -> np.ndarray:
    """Remove the video's external and floating rope cord while keeping gripping paws intact."""
    a = arr[:, :, 3] > 28
    ys, xs = np.where(a)
    if len(xs) == 0:
        return arr
    x_max = int(xs.max())
    y_min, y_max = int(ys.min()), int(ys.max())
    out = arr.copy()

    # Estimate rope x from the top 20 rows where only the top rope enters the frame
    top_xs = []
    for y in range(y_min, min(y_max, y_min + 20)):
        rxs = np.where(out[y, :, 3] > 28)[0]
        if len(rxs) > 0 and (rxs.max() - rxs.min()) <= 30:
            top_xs.append(float(rxs.mean()))
    rope_x_top = float(np.median(top_xs)) if top_xs else float(x_max - 20)

    # Estimate bottom rope x from bottom rows if narrow
    bot_xs = []
    for y in range(max(y_min, y_max - 25), y_max + 1):
        rxs = np.where(out[y, :, 3] > 28)[0]
        if len(rxs) > 0 and (rxs.max() - rxs.min()) <= 52:
            bot_xs.append(float(rxs.mean()))
    rope_x_bot = float(np.median(bot_xs)) if bot_xs else rope_x_top

    # 1. Trim continuous rope protruding above highest hand and below lowest foot
    cur_rx = rope_x_top
    for y in range(y_min, min(y_max, y_min + 260)):
        rxs = np.where(out[y, :, 3] > 28)[0]
        if len(rxs) == 0:
            continue
        span = int(rxs.max() - rxs.min())
        cx = float(rxs.mean())
        if span <= 32 and abs(cx - cur_rx) < 35:
            out[y, :, 3] = 0
            cur_rx = cx
        else:
            break

    cur_bx = rope_x_bot
    for y in range(y_max, max(y_min, y_max - 220), -1):
        rxs = np.where(out[y, :, 3] > 28)[0]
        if len(rxs) == 0:
            continue
        span = int(rxs.max() - rxs.min())
        cx = float(rxs.mean())
        if span <= 54 and abs(cx - cur_bx) < 42 and cx > x_max - 150:
            out[y, :, 3] = 0
            cur_bx = cx
        else:
            break

    # 2. Trim exposed hemp/tan rope runs that are separated from the monkey's body/limbs by transparent air
    rgb = out[:, :, :3].astype(np.float32)
    lum = 0.299 * rgb[:, :, 0] + 0.587 * rgb[:, :, 1] + 0.114 * rgb[:, :, 2]
    sat = rgb.max(axis=2) - rgb.min(axis=2)
    h, w = out.shape[:2]
    yy = np.arange(h)[:, None]
    rx_line = rope_x_top + (rope_x_bot - rope_x_top) * (yy / max(1.0, float(h - 1)))

    for y in range(h):
        rx = float(rx_line[y, 0])
        row_fg = (out[y, :, 3] > 28).astype(np.uint8)
        if not row_fg.any():
            continue
        padded = np.pad(row_fg, (1, 1))
        diffs = np.diff(padded.astype(np.int8))
        starts = np.where(diffs == 1)[0]
        ends = np.where(diffs == -1)[0]
        for s_x, e_x in zip(starts, ends):
            seg_w = int(e_x - s_x)
            seg_cx = 0.5 * (s_x + e_x)
            if seg_w <= 24 and abs(seg_cx - rx) <= 36:
                seg_lum = float(lum[y, s_x:e_x].mean())
                seg_sat = float(sat[y, s_x:e_x].mean())
                if seg_lum > 68.0 and seg_sat < 72.0:
                    out[y, s_x:e_x, 3] = 0

    # 3. Erase pale hemp rope cord (lum>104, R-G<=32, G-B>=13) across grip column
    #    while preserving dark fur (lum<=104), warmer pink knuckles/toes (R-G>32 or G-B<13), and face/torso (left of band)
    xx = np.arange(w)[None, :]
    cord_band = (xx >= np.maximum(rx_line - 28.0, float(x_max - 85))) & (xx <= rx_line + 28.0)
    r_minus_g = rgb[:, :, 0] - rgb[:, :, 1]
    g_minus_b = rgb[:, :, 1] - rgb[:, :, 2]
    cord_mask = cord_band & (out[:, :, 3] > 16) & (lum > 104.0) & (r_minus_g <= 32.0) & (g_minus_b >= 13.0)
    out[cord_mask, 3] = 0
    # Clean 2px anti-aliased hemp rope rim bordering the erased cord
    rim = ndimage.binary_dilation(cord_mask, iterations=2) & ~cord_mask
    rim_mask = rim & cord_band & (lum > 72.0) & (r_minus_g <= 34.0) & (g_minus_b >= 7.0)
    out[rim_mask, 3] = 0

    return keep_largest_component(out, alpha_thresh=36)


def clean_ground_shadow(arr: np.ndarray) -> np.ndarray:
    """Trim soft faint floor shadow halos below the paws on grounded frames."""
    a = arr[:, :, 3]
    ys = np.where(a > 120)[0]
    if len(ys) == 0:
        return arr
    # Only zero out faint wisps >2 px below the solid paw contact line
    solid_bottom = int(ys.max())
    out = arr.copy()
    if solid_bottom + 3 < out.shape[0]:
        out[solid_bottom + 3 :, :, 3] = 0
    return out


def tight_crop(arr: np.ndarray) -> np.ndarray:
    ys, xs = np.where(arr[:, :, 3] > 16)
    if len(xs) == 0:
        return arr
    return arr[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1]


def fit_on_canvas(arr: np.ndarray, cw: int, ch: int, scale: float, align: str) -> Image.Image:
    im = Image.fromarray(arr, mode="RGBA")
    nw = max(1, min(cw - 4, int(round(im.width * scale))))
    nh = max(1, min(ch - 4, int(round(im.height * scale))))
    # Keep uniform aspect if one dimension hit max
    s = min(nw / im.width, nh / im.height)
    nw = max(1, int(round(im.width * s)))
    nh = max(1, int(round(im.height * s)))
    resized = im.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    if align == "ground":
        px = (cw - nw) // 2
        py = ch - nh - 2
    elif align == "center":
        px = (cw - nw) // 2
        py = (ch - nh) // 2
    elif align == "climb":
        px = max(2, cw - nw - 10)
        py = (ch - nh) // 2
    else:
        px, py = (cw - nw) // 2, (ch - nh) // 2
    canvas.alpha_composite(resized, (px, py))
    return canvas


def build_qa_sheet(sprites: dict[str, Image.Image]) -> None:
    QA_PATH.parent.mkdir(parents=True, exist_ok=True)
    names = list(sprites.keys())
    cols = 5
    cw, ch = 190, 175
    rows = (len(names) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * cw + 16, rows * 2 * ch + 40), (20, 22, 26))
    dr = ImageDraw.Draw(sheet)
    dr.text((12, 10), "Extracted Monkey Frames (Top row bg: Dungeon Stone, Bottom row bg: Magenta QA)", fill=(255, 240, 150))

    for i, name in enumerate(names):
        im = sprites[name]
        r, c = divmod(i, cols)
        x0 = 8 + c * cw
        for pass_idx, bg_col in enumerate([(76, 60, 42), (220, 40, 190)]):
            y0 = 36 + (r * 2 + pass_idx) * ch
            card = Image.new("RGBA", (cw - 8, ch - 26), (*bg_col, 255))
            sc = min((cw - 24) / im.width, (ch - 36) / im.height)
            nw, nh = int(round(im.width * sc)), int(round(im.height * sc))
            card.alpha_composite(im.resize((nw, nh), Image.Resampling.LANCZOS), ((cw - 8 - nw) // 2, (ch - 26 - nh) // 2))
            sheet.paste(card.convert("RGB"), (x0 + 4, y0))
            dr.text((x0 + 8, y0 + ch - 22), name, fill=(225, 230, 240))
    sheet.save(QA_PATH)


def process_all() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    cleaned: dict[str, np.ndarray] = {}
    for name in FRAME_SPEC:
        arr = np.array(Image.open(MAT_DIR / f"{name}.png").convert("RGBA"))
        arr = keep_largest_component(arr)
        if name.startswith("monkeyClimb"):
            arr = clean_climb_rope(arr)
        elif name != "monkeyJump":
            arr = clean_ground_shadow(arr)
        arr = defringe_edges(arr)
        cleaned[name] = tight_crop(arr)

    # Compute uniform scale across walk/idle frames so monkey size is locked across frames
    ground_names = ["monkeyIdle", "monkeyWalk0", "monkeyWalk1", "monkeyWalk2", "monkeyWalk3", "monkeyJump"]
    max_gw = max(cleaned[n].shape[1] for n in ground_names)
    max_gh = max(cleaned[n].shape[0] for n in ground_names)
    ground_scale = min(142.0 / max_gw, 108.0 / max_gh)

    climb_names = ["monkeyClimb0", "monkeyClimb1", "monkeyClimb2", "monkeyClimb3"]
    max_cw = max(cleaned[n].shape[1] for n in climb_names)
    max_ch = max(cleaned[n].shape[0] for n in climb_names)
    climb_scale = min(104.0 / max_cw, 138.0 / max_ch)

    final_sprites: dict[str, Image.Image] = {}
    for n in ground_names:
        align = "center" if n == "monkeyJump" else "ground"
        final_sprites[n] = fit_on_canvas(cleaned[n], 148, 114, ground_scale, align=align)
    for n in climb_names:
        final_sprites[n] = fit_on_canvas(cleaned[n], 120, 144, climb_scale, align="climb")

    for n, im in final_sprites.items():
        im.save(OUT_DIR / f"{n}.png")
    build_qa_sheet(final_sprites)
    print(f"Saved {len(final_sprites)} normalized Monkey cutouts -> {OUT_DIR}")


if __name__ == "__main__":
    import sys
    mode = sys.argv[1] if len(sys.argv) > 1 else "all"
    if mode in ("extract", "all"):
        extract_raw_frames()
    if mode in ("process", "all"):
        process_all()
