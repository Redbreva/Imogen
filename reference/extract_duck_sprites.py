#!/usr/bin/env python3
"""Slices, Vision-mattes, cleans, and normalizes 6 dark-fantasy Mallard wingbeat keyframes."""

import shutil
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

FLY_SHEET = Path("/Users/mark/.gemini/antigravity/brain/1b87d3e9-6f25-4542-b98c-cfbca0dc08d8/mallard_fly_spritesheet_v3_1796207307507.jpg")

RAW_DIR = Path("/tmp/duck_raw")
MAT_DIR = Path("/tmp/duck_matted")
OUT_DIR = Path("/Users/mark/Documents/Programming Projects/Games/Imogen/reference/art_source/duck")
QA_PATH = Path("/tmp/duck_qa/duck_cutouts_qa.png")

CANVAS_W = 172
CANVAS_H = 160
NAMES = [f"duckFly{i}" for i in range(6)]
# Subtle aerodynamic body lift/dip through the wingbeat cycle (downstroke lifts body slightly, upstroke dips)
BODY_HEAVE_Y = [2.5, 1.0, -1.0, -2.5, -1.0, 1.0]


def slice_sheet() -> None:
    if RAW_DIR.exists():
        shutil.rmtree(RAW_DIR)
    RAW_DIR.mkdir(parents=True, exist_ok=True)

    im = Image.open(FLY_SHEET).convert("RGB")
    arr = np.array(im, dtype=np.float32)

    top_b = np.median(arr[:18, :, :], axis=0)
    bot_b = np.median(arr[-18:, :, :], axis=0)
    yy = np.linspace(0, 1, arr.shape[0])[:, None, None]
    bg_map = top_b[None, :, :] * (1.0 - yy) + bot_b[None, :, :] * yy

    dist = np.linalg.norm(arr - bg_map, axis=2)
    fg = ndimage.binary_dilation(dist > 18.0, iterations=2)
    lbl, _ = ndimage.label(fg)
    counts = np.bincount(lbl.ravel())
    counts[0] = 0
    if len(counts) < 7:
        raise RuntimeError(f"Expected 6 birds in sprite sheet, found {len(counts) - 1} components")

    top6 = list(np.argsort(counts)[-6:])
    # Split into top row (3 smallest mean Y) and bottom row (3 largest mean Y), each sorted left-to-right
    comps = []
    for cid in top6:
        ys, xs = np.where(lbl == cid)
        comps.append((cid, float(ys.mean()), float(xs.mean()), xs, ys))
    by_y = sorted(comps, key=lambda t: t[1])
    top_row = sorted(by_y[:3], key=lambda t: t[2])
    bot_row = sorted(by_y[3:], key=lambda t: t[2])
    ordered = top_row + bot_row

    pad_box = 28
    for name, (cid, _, _, xs, ys) in zip(NAMES, ordered):
        x0 = max(0, int(xs.min()) - pad_box)
        y0 = max(0, int(ys.min()) - pad_box)
        x1 = min(arr.shape[1], int(xs.max()) + 1 + pad_box)
        y1 = min(arr.shape[0], int(ys.max()) + 1 + pad_box)
        panel = bg_map[y0:y1, x0:x1].copy()
        local_keep = ndimage.binary_dilation(lbl[y0:y1, x0:x1] == cid, iterations=1)
        panel[local_keep] = arr[y0:y1, x0:x1][local_keep]
        Image.fromarray(np.clip(panel, 0, 255).astype(np.uint8)).save(RAW_DIR / f"{name}.png")

    print(f"Sliced 6 clean raw Duck panels -> {RAW_DIR}")


def keep_main_duck_component(arr: np.ndarray, alpha_thresh: int = 20) -> np.ndarray:
    """Keep largest connected foreground bird component (bridging 1px for crisp feather/toe tips)."""
    fg_bridge = ndimage.binary_dilation(arr[:, :, 3] >= alpha_thresh, iterations=1)
    lbl, n = ndimage.label(fg_bridge)
    if n <= 1:
        return arr
    counts = np.bincount(lbl.ravel())
    counts[0] = 0
    best = int(np.argmax(counts))
    out = arr.copy()
    out[lbl != best, 3] = 0
    return out


def recover_flat_bg_feathers_and_feet(mat_arr: np.ndarray, raw_path: Path) -> np.ndarray:
    """Combine Vision matte with flat studio-grey key so delicate feather tips and webbed toes never vanish."""
    raw = np.array(Image.open(raw_path).convert("RGB"), dtype=np.float32)
    corners = np.concatenate([
        raw[:22, :22].reshape(-1, 3),
        raw[:22, -22:].reshape(-1, 3),
        raw[-22:, :22].reshape(-1, 3),
        raw[-22:, -22:].reshape(-1, 3),
    ], axis=0)
    bg = np.median(corners, axis=0)
    dist = np.linalg.norm(raw - bg, axis=2)

    key_alpha = np.clip((dist - 9.0) / 15.0 * 255.0, 0.0, 255.0).astype(np.uint8)
    vis_alpha = mat_arr[:, :, 3]

    merged = mat_arr.copy()
    merged[:, :, :3] = raw.astype(np.uint8)
    merged[:, :, 3] = np.maximum(vis_alpha, key_alpha)
    return keep_main_duck_component(merged)


def defringe_studio_grey(arr: np.ndarray, bg_rgb: tuple[float, float, float]) -> np.ndarray:
    """Decontaminate neutral studio grey fringe around feather and foot edges."""
    out = arr.astype(np.float32)
    a = out[:, :, 3] / 255.0
    rgb = out[:, :, :3]
    out[out[:, :, 3] < 20, 3] = 0

    edge = (out[:, :, 3] >= 20) & (out[:, :, 3] < 235)
    if edge.any():
        bg = np.array(bg_rgb, dtype=np.float32)
        ae = np.maximum(0.30, a[edge])[:, None]
        recovered = (rgb[edge] - (1.0 - ae) * bg) / ae
        out[edge, :3] = np.clip(recovered, 0, 255)
    return np.clip(out, 0, 255).astype(np.uint8)


def measure_body_anchor(arr: np.ndarray) -> tuple[float, float, int, int, int, int]:
    """Find emerald-head / dense-torso anchor and tight alpha bbox so flapping wings never jitter body height."""
    a = arr[:, :, 3]
    ys, xs = np.where(a > 16)
    x0, y0, x1, y1 = int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1

    # Rigid anatomical landmark: iridescent emerald head in the anterior half of the bird
    rgb = arr[:, :, :3].astype(np.float32)
    head_mask = (a > 160) & ((rgb[:, :, 1] - rgb[:, :, 0]) > 14.0) & ((rgb[:, :, 1] - rgb[:, :, 2]) > 4.0)
    hys, hxs = np.where(head_mask)
    if len(hxs) >= 20:
        # Anchor X near center of full torso-to-beak line; anchor Y directly to emerald head centroid
        anchor_y = float(np.median(hys))
        # Distance transform inside alpha mask locates true torso center away from thin wingtips
        edt = ndimage.distance_transform_edt(a > 128)
        ty, tx = np.unravel_index(np.argmax(edt), edt.shape)
        anchor_x = 0.60 * float(tx) + 0.40 * float(np.median(hxs)) - 22.0
    else:
        anchor_x = 0.5 * (x0 + x1)
        anchor_y = 0.5 * (y0 + y1)
    return anchor_x, anchor_y, x0, y0, x1, y1


def build_qa_sheet(sprites: dict[str, Image.Image]) -> None:
    QA_PATH.parent.mkdir(parents=True, exist_ok=True)
    names = list(sprites.keys())
    cols = 3
    cw, ch = 188, 196
    rows = (len(names) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * cw + 16, rows * 2 * ch + 44), (20, 22, 26))
    dr = ImageDraw.Draw(sheet)
    dr.text((12, 10), "Extracted 6-Frame Mallard Wingbeat (Dungeon Stone & Magenta QA)", fill=(255, 240, 150))

    for i, name in enumerate(names):
        im = sprites[name]
        r, c = divmod(i, cols)
        x0 = 8 + c * cw
        for pass_idx, bg_col in enumerate([(82, 65, 45), (220, 40, 190)]):
            y0 = 36 + (r * 2 + pass_idx) * ch
            card = Image.new("RGBA", (cw - 8, ch - 28), (*bg_col, 255))
            # Draw horizontal mid-reference line across the card so torso alignment & zero clipping are obvious
            cd = ImageDraw.Draw(card)
            ox = (cw - 8 - im.width) // 2
            oy = (ch - 28 - im.height) // 2
            cd.rectangle([ox, oy, ox + im.width - 1, oy + im.height - 1], outline=(255, 255, 255, 70))
            cd.line([(ox, oy + im.height // 2), (ox + im.width - 1, oy + im.height // 2)], fill=(120, 240, 255, 110))
            card.alpha_composite(im, (ox, oy))
            sheet.paste(card.convert("RGB"), (x0 + 4, y0))
            dr.text((x0 + 8, y0 + ch - 24), name, fill=(225, 230, 240))
    sheet.save(QA_PATH)


def process_all() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    sheet_rgb = np.array(Image.open(FLY_SHEET).convert("RGB"))
    bg_rgb = tuple(float(v) for v in np.median(sheet_rgb[:20, :20], axis=(0, 1)))

    cleaned: dict[str, np.ndarray] = {}
    anchors: dict[str, tuple[float, float, int, int, int, int]] = {}
    for name in NAMES:
        arr = np.array(Image.open(MAT_DIR / f"{name}.png").convert("RGBA"))
        arr = recover_flat_bg_feathers_and_feet(arr, RAW_DIR / f"{name}.png")
        arr = defringe_studio_grey(arr, bg_rgb)
        arr = keep_main_duck_component(arr)
        cleaned[name] = arr
        anchors[name] = measure_body_anchor(arr)

    # Choose ONE uniform scale factor so every frame's beak, tail, upstroke wingtips & downstroke wingtips/feet
    # stay strictly inside safe padding [8..CANVAS_W-8] x [8..CANVAS_H-10] when aligned by torso/head anchor.
    target_cx = CANVAS_W * 0.56
    # Place head slightly below vertical center (y=82 on 160px canvas) so upstroke high-V wings & downstroke trough balance evenly
    target_head_y = 82.0
    max_allowed_scales = []
    for idx, name in enumerate(NAMES):
        ax, ay, x0, y0, x1, y1 = anchors[name]
        heave = BODY_HEAVE_Y[idx]
        left_span = max(1.0, ax - x0)
        right_span = max(1.0, x1 - ax)
        up_span = max(1.0, ay - y0)
        down_span = max(1.0, y1 - ay)
        s_x = min((target_cx - 8.0) / left_span, (CANVAS_W - 8.0 - target_cx) / right_span)
        s_y = min((target_head_y + heave - 8.0) / up_span, (CANVAS_H - 10.0 - (target_head_y + heave)) / down_span)
        max_allowed_scales.append(min(s_x, s_y))

    uniform_scale = min(max_allowed_scales) * 0.96
    print(f"Uniform Duck scale across all 6 frames: {uniform_scale:.4f}")

    final_sprites: dict[str, Image.Image] = {}
    for idx, name in enumerate(NAMES):
        arr = cleaned[name]
        ax, ay, x0, y0, x1, y1 = anchors[name]
        crop = Image.fromarray(arr[y0:y1, x0:x1], mode="RGBA")
        nw = max(1, int(round(crop.width * uniform_scale)))
        nh = max(1, int(round(crop.height * uniform_scale)))
        resized = crop.resize((nw, nh), Image.Resampling.LANCZOS)

        local_ax = (ax - x0) * uniform_scale
        local_ay = (ay - y0) * uniform_scale
        px = int(round(target_cx - local_ax))
        py = int(round((target_head_y + BODY_HEAVE_Y[idx]) - local_ay))

        canvas = Image.new("RGBA", (CANVAS_W, CANVAS_H), (0, 0, 0, 0))
        canvas.alpha_composite(resized, (px, py))

        # Programmatic zero-clipping guard: verify feet, tail, bill, and wingtips stay cleanly inside frame
        ca = np.array(canvas)[:, :, 3]
        cys, cxs = np.where(ca > 10)
        if not (cys.min() >= 6 and cys.max() <= CANVAS_H - 7 and cxs.min() >= 6 and cxs.max() <= CANVAS_W - 7):
            raise AssertionError(
                f"{name} clipped! bbox=({cxs.min()},{cys.min()})..({cxs.max()},{cys.max()}) on {CANVAS_W}x{CANVAS_H}"
            )
        print(f"  {name}: bbox=({cxs.min()},{cys.min()})..({cxs.max()},{cys.max()}) OK")

        final_sprites[name] = canvas
        canvas.save(OUT_DIR / f"{name}.png")

    build_qa_sheet(final_sprites)
    print(f"Saved 6 normalized Duck cutouts -> {OUT_DIR}")


if __name__ == "__main__":
    import sys
    mode = sys.argv[1] if len(sys.argv) > 1 else "all"
    if mode in ("slice", "all"):
        slice_sheet()
    if mode in ("process", "all"):
        process_all()
