#!/usr/bin/env python3
"""Slices, Vision-mattes, cleans, and normalizes 10 dark-fantasy Wizard animation keyframes."""

import shutil
from pathlib import Path
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

WALK_SHEET = Path("/Users/mark/.gemini/antigravity/brain/1b87d3e9-6f25-4542-b98c-cfbca0dc08d8/wizard_walk_spritesheet_v3_1796206060304.jpg")
ACTION_SHEET = Path("/Users/mark/.gemini/antigravity/brain/1b87d3e9-6f25-4542-b98c-cfbca0dc08d8/wizard_action_spritesheet_1796206004944.jpg")
IDLE_CUTOUT = Path("/Users/mark/Documents/Programming Projects/Games/Imogen/reference/art_source/cutouts/wizard.png")

RAW_DIR = Path("/tmp/wizard_raw")
MAT_DIR = Path("/tmp/wizard_matted")
OUT_DIR = Path("/Users/mark/Documents/Programming Projects/Games/Imogen/reference/art_source/wizard")
QA_PATH = Path("/tmp/wizard_qa/wizard_cutouts_qa.png")

CANVAS_W = 172
CANVAS_H = 176


def slice_sheets() -> None:
    if RAW_DIR.exists():
        shutil.rmtree(RAW_DIR)
    RAW_DIR.mkdir(parents=True, exist_ok=True)

    ws = Image.open(WALK_SHEET).convert("RGB")
    ww, wh = ws.size
    col_w = ww / 3.0
    row_h = wh / 2.0
    pad = 4
    for r in range(2):
        for c in range(3):
            idx = r * 3 + c
            x0 = max(0, int(round(c * col_w)) + pad)
            y0 = max(0, int(round(r * row_h)) + pad)
            x1 = min(ww, int(round((c + 1) * col_w)) - pad)
            y1 = min(wh, int(round((r + 1) * row_h)) - pad)
            ws.crop((x0, y0, x1, y1)).save(RAW_DIR / f"wizardWalk{idx}.png")

    # Extract 3 action poses via 2D connected components so overhanging staffs & capes never clip
    ac = Image.open(ACTION_SHEET).convert("RGB")
    ac_arr = np.array(ac, dtype=np.float32)
    top_b = np.median(ac_arr[:18, :, :], axis=0)
    bot_b = np.median(ac_arr[-18:, :, :], axis=0)
    yy = np.linspace(0, 1, ac_arr.shape[0])[:, None, None]
    bg_map = top_b[None, :, :] * (1.0 - yy) + bot_b[None, :, :] * yy
    dist = np.linalg.norm(ac_arr - bg_map, axis=2)
    fg = ndimage.binary_dilation(dist > 20.0, iterations=2)
    lbl, _ = ndimage.label(fg)
    counts = np.bincount(lbl.ravel())
    counts[0] = 0
    top3 = sorted(np.argsort(counts)[-3:], key=lambda cid: float(np.where(lbl == cid)[1].mean()))

    names = ["wizardJump", "wizardCast", "wizardTurn"]
    pad_box = 28
    for cid, name in zip(top3, names):
        ys, xs = np.where(lbl == cid)
        x0 = max(0, int(xs.min()) - pad_box)
        y0 = max(0, int(ys.min()) - pad_box)
        x1 = min(ac_arr.shape[1], int(xs.max()) + 1 + pad_box)
        y1 = min(ac_arr.shape[0], int(ys.max()) + 1 + pad_box)
        # Mask out any neighbor component pixels inside bbox using smooth studio bg_map
        panel = bg_map[y0:y1, x0:x1].copy()
        local_keep = ndimage.binary_dilation(lbl[y0:y1, x0:x1] == cid, iterations=1)
        panel[local_keep] = ac_arr[y0:y1, x0:x1][local_keep]
        Image.fromarray(np.clip(panel, 0, 255).astype(np.uint8)).save(RAW_DIR / f"{name}.png")

    print(f"Sliced 9 clean raw Wizard panels -> {RAW_DIR}")


def keep_wizard_and_staff(arr: np.ndarray, alpha_thresh: int = 24) -> np.ndarray:
    """Keep main wizard body plus any nearby disconnected staff tip/crystal (>0.3% area)."""
    mask = arr[:, :, 3] >= alpha_thresh
    lbl, n = ndimage.label(mask)
    if n <= 1:
        return arr
    counts = np.bincount(lbl.ravel())
    counts[0] = 0
    best = int(np.argmax(counts))
    min_area = max(18, int(counts[best] * 0.0025))
    keep_ids = {best}
    ys_b, xs_b = np.where(lbl == best)
    bx0, by0, bx1, by1 = xs_b.min() - 48, ys_b.min() - 48, xs_b.max() + 48, ys_b.max() + 48
    for cid in range(1, n + 1):
        if cid == best or counts[cid] < min_area:
            continue
        ys, xs = np.where(lbl == cid)
        if xs.mean() >= bx0 and xs.mean() <= bx1 and ys.mean() >= by0 and ys.mean() <= by1:
            keep_ids.add(cid)
    out = arr.copy()
    keep_mask = np.isin(lbl, list(keep_ids))
    out[~keep_mask, 3] = 0
    return out


def recover_flat_bg_staff_and_glow(mat_arr: np.ndarray, raw_path: Path) -> np.ndarray:
    """Recover thin staff tips & cyan magic glow that neural masking can drop against grey studio bg."""
    raw = np.array(Image.open(raw_path).convert("RGB"), dtype=np.float32)
    bg = np.median(raw[:24, :24], axis=(0, 1))
    dist = np.linalg.norm(raw - bg, axis=2)

    # Smooth alpha ramp from flat grey studio background for staff wood & glowing cyan magic
    key_alpha = np.clip((dist - 10.0) / 16.0 * 255.0, 0.0, 255.0).astype(np.uint8)
    vis_alpha = mat_arr[:, :, 3]

    # Combine Vision silhouette with studio-key foreground, keeping only connected body/staff components
    merged = mat_arr.copy()
    merged[:, :, :3] = raw.astype(np.uint8)
    merged[:, :, 3] = np.maximum(vis_alpha, key_alpha)

    # Slightly dilate connectivity check (1px) so glowing crystal tips right next to staff bridge cleanly
    fg_bridge = ndimage.binary_dilation(merged[:, :, 3] >= 24, iterations=1)
    lbl, n = ndimage.label(fg_bridge)
    if n > 1:
        counts = np.bincount(lbl.ravel())
        counts[0] = 0
        best = int(np.argmax(counts))
        keep_mask = (lbl == best)
        merged[~keep_mask, 3] = 0
    return merged


def defringe_studio_grey(arr: np.ndarray, bg_rgb: tuple[float, float, float]) -> np.ndarray:
    """Decontaminate neutral studio grey fringe around cloak/staff edges."""
    out = arr.astype(np.float32)
    a = out[:, :, 3] / 255.0
    rgb = out[:, :, :3]
    out[out[:, :, 3] < 22, 3] = 0

    edge = (out[:, :, 3] >= 22) & (out[:, :, 3] < 232)
    if edge.any():
        bg = np.array(bg_rgb, dtype=np.float32)
        ae = np.maximum(0.30, a[edge])[:, None]
        recovered = (rgb[edge] - (1.0 - ae) * bg) / ae
        out[edge, :3] = np.clip(recovered, 0, 255)
    return np.clip(out, 0, 255).astype(np.uint8)


def tight_crop(arr: np.ndarray) -> np.ndarray:
    ys, xs = np.where(arr[:, :, 3] > 20)
    if len(xs) == 0:
        return arr
    return arr[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1]


def fit_on_canvas(arr: np.ndarray, cw: int, ch: int, scale: float, align: str) -> Image.Image:
    im = Image.fromarray(arr, mode="RGBA")
    nw = max(1, int(round(im.width * scale)))
    nh = max(1, int(round(im.height * scale)))
    # Preserve aspect if wider or taller than canvas
    if nw > cw - 2 or nh > ch - 4:
        s2 = min((cw - 2) / im.width, (ch - 4) / im.height)
        nw = max(1, int(round(im.width * s2)))
        nh = max(1, int(round(im.height * s2)))
    resized = im.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    px = (cw - nw) // 2
    py = (ch - nh - 2) if align == "ground" else (ch - nh) // 2
    canvas.alpha_composite(resized, (px, py))
    return canvas


def build_qa_sheet(sprites: dict[str, Image.Image]) -> None:
    QA_PATH.parent.mkdir(parents=True, exist_ok=True)
    names = list(sprites.keys())
    cols = 5
    cw, ch = 172, 210
    rows = (len(names) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * cw + 16, rows * 2 * ch + 40), (20, 22, 26))
    dr = ImageDraw.Draw(sheet)
    dr.text((12, 10), "Extracted Wizard Frames (Dungeon Stone & Magenta QA)", fill=(255, 240, 150))

    for i, name in enumerate(names):
        im = sprites[name]
        r, c = divmod(i, cols)
        x0 = 8 + c * cw
        for pass_idx, bg_col in enumerate([(82, 65, 45), (220, 40, 190)]):
            y0 = 36 + (r * 2 + pass_idx) * ch
            card = Image.new("RGBA", (cw - 8, ch - 26), (*bg_col, 255))
            sc = min((cw - 16) / im.width, (ch - 32) / im.height)
            nw, nh = int(round(im.width * sc)), int(round(im.height * sc))
            card.alpha_composite(im.resize((nw, nh), Image.Resampling.LANCZOS), ((cw - 8 - nw) // 2, (ch - 26 - nh) // 2))
            sheet.paste(card.convert("RGB"), (x0 + 4, y0))
            dr.text((x0 + 8, y0 + ch - 22), name, fill=(225, 230, 240))
    sheet.save(QA_PATH)


def process_all() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    cleaned: dict[str, np.ndarray] = {}

    # Existing hero idle cutout from wizard.jpg
    idle_arr = np.array(Image.open(IDLE_CUTOUT).convert("RGBA"))
    cleaned["wizardIdle"] = tight_crop(keep_wizard_and_staff(idle_arr))

    # Measure background color from raw walk/action corners
    ws_bg = tuple(float(v) for v in np.median(np.array(Image.open(WALK_SHEET).convert("RGB"))[:20, :20], axis=(0, 1)))
    ac_bg = tuple(float(v) for v in np.median(np.array(Image.open(ACTION_SHEET).convert("RGB"))[:20, :20], axis=(0, 1)))

    names = [f"wizardWalk{i}" for i in range(6)] + ["wizardJump", "wizardCast", "wizardTurn"]
    for name in names:
        arr = np.array(Image.open(MAT_DIR / f"{name}.png").convert("RGBA"))
        if name in ("wizardJump", "wizardCast"):
            arr = recover_flat_bg_staff_and_glow(arr, RAW_DIR / f"{name}.png")
        bg = ws_bg if name.startswith("wizardWalk") else ac_bg
        arr = keep_wizard_and_staff(arr)
        arr = defringe_studio_grey(arr, bg)
        arr = keep_wizard_and_staff(arr)
        cleaned[name] = tight_crop(arr)

    # Compute uniform height scale across standing poses (hat top to boot bottom -> ~168px)
    stand_names = ["wizardIdle"] + [f"wizardWalk{i}" for i in range(6)] + ["wizardTurn"]
    # Use per-pose natural height vs canvas target
    final_sprites: dict[str, Image.Image] = {}
    for name in ["wizardIdle", "wizardWalk0", "wizardWalk1", "wizardWalk2", "wizardWalk3", "wizardWalk4", "wizardWalk5", "wizardJump", "wizardCast", "wizardTurn"]:
        arr = cleaned[name]
        h_nat = arr.shape[0]
        target_h = 166.0 if name == "wizardCast" else (162.0 if name == "wizardJump" else 170.0)
        scale = target_h / max(1, h_nat)
        align = "center" if name == "wizardJump" else "ground"
        final_sprites[name] = fit_on_canvas(arr, CANVAS_W, CANVAS_H, scale, align=align)
        final_sprites[name].save(OUT_DIR / f"{name}.png")

    build_qa_sheet(final_sprites)
    print(f"Saved {len(final_sprites)} normalized Wizard cutouts -> {OUT_DIR}")


if __name__ == "__main__":
    import sys
    mode = sys.argv[1] if len(sys.argv) > 1 else "all"
    if mode in ("slice", "all"):
        slice_sheets()
    if mode in ("process", "all"):
        process_all()
