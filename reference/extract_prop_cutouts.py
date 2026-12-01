#!/usr/bin/env python3
"""Cuts out studio #FFFFFF-background dark-fantasy assets with clean edge matting (zero white fringe)."""

from pathlib import Path
import cv2
import numpy as np
from PIL import Image

PROPS_DIR = Path("/Users/mark/Documents/Programming Projects/Games/Imogen/reference/art_source/props")
PROPS_DIR.mkdir(parents=True, exist_ok=True)


def cutout_white_bg(rgb: np.ndarray, bg_thresh: int = 238, sat_thresh: int = 18, remove_interior_white: bool = False) -> Image.Image:
    """Flood-fill connected near-white studio background (and optional interior rope holes) & de-fringe edges."""
    h, w = rgb.shape[:2]
    maxc = rgb.max(axis=2)
    minc = rgb.min(axis=2)
    is_whiteish = (minc >= bg_thresh) | ((minc >= 216) & ((maxc - minc) <= sat_thresh))

    ff = is_whiteish.astype(np.uint8).copy()
    mask = np.zeros((h + 2, w + 2), dtype=np.uint8)
    for x in range(w):
        if ff[0, x] == 1:
            cv2.floodFill(ff, mask, (x, 0), 2)
        if ff[h - 1, x] == 1:
            cv2.floodFill(ff, mask, (x, h - 1), 2)
    for y in range(h):
        if ff[y, 0] == 1:
            cv2.floodFill(ff, mask, (0, y), 2)
        if ff[y, w - 1] == 1:
            cv2.floodFill(ff, mask, (w - 1, y), 2)

    fg_mask = (ff != 2)
    if remove_interior_white:
        interior_white = (minc >= 232) & ((maxc - minc) <= 18)
        fg_mask = fg_mask & (~interior_white)
    # Anti-aliased soft edge distance + de-halo near white edge pixels
    dist = cv2.distanceTransform(fg_mask.astype(np.uint8), cv2.DIST_L2, 5)
    alpha = np.clip(dist / 1.4, 0.0, 1.0)
    # Softly attenuate residual bright halo on 1.5px fringe where brightness > 205
    lum = (0.299 * rgb[..., 0] + 0.587 * rgb[..., 1] + 0.114 * rgb[..., 2])
    fringe = (dist > 0) & (dist < 2.2) & (lum > 200) & ((maxc - minc) < 28)
    out_rgb = rgb.astype(np.float32).copy()
    # Unmix white background on semi-transparent border pixels
    a_safe = np.maximum(alpha, 0.12)
    border = (alpha > 0.02) & (alpha < 0.98)
    for c in range(3):
        unmixed = (out_rgb[..., c] - 255.0 * (1.0 - alpha)) / a_safe
        out_rgb[..., c] = np.where(border, np.clip(unmixed, 0, 255), out_rgb[..., c])
    alpha[fringe] *= 0.65

    rgba = np.dstack([np.clip(out_rgb, 0, 255).astype(np.uint8), (np.clip(alpha, 0, 1) * 255).astype(np.uint8)])
    ys, xs = np.where(rgba[..., 3] > 16)
    if len(ys) == 0:
        return Image.new("RGBA", (32, 32), (0, 0, 0, 0))
    rgba = rgba[max(0, ys.min()-2):min(h, ys.max()+3), max(0, xs.min()-2):min(w, xs.max()+3)]
    return Image.fromarray(rgba, mode="RGBA")


def main():
    grid_path = Path("/Users/mark/.gemini/antigravity/brain/1b87d3e9-6f25-4542-b98c-cfbca0dc08d8/alchemy_relic_grid_3x3_1796161232653.jpg")
    grid = np.array(Image.open(grid_path).convert("RGB"))
    gh, gw = grid.shape[:2]
    names = [
        ["bottleEmpty", "bottleWater", "bottlePoison"],
        ["taperUnlit", "taperLit", "bowlEmpty"],
        ["bowlPowder", "spellFragment", "eggRelic"],
    ]
    cw, ch = gw // 3, gh // 3
    for r in range(3):
        for c in range(3):
            cell = grid[r*ch:(r+1)*ch, c*cw:(c+1)*cw]
            cut = cutout_white_bg(cell, bg_thresh=235, sat_thresh=20)
            cut.save(PROPS_DIR / f"{names[r][c]}.png")
            print(f"Saved {names[r][c]}.png {cut.size}")

    tree_path = Path("/Users/mark/.gemini/antigravity/brain/1b87d3e9-6f25-4542-b98c-cfbca0dc08d8/medieval_orchard_apple_tree_1796161235940.jpg")
    tree = np.array(Image.open(tree_path).convert("RGB"))
    cut_tree = cutout_white_bg(tree, bg_thresh=235, sat_thresh=20)
    cut_tree.save(PROPS_DIR / "appleTree.png")
    print(f"Saved appleTree.png {cut_tree.size}")

    bc_path = Path("/Users/mark/.gemini/antigravity/brain/1b87d3e9-6f25-4542-b98c-cfbca0dc08d8/tavern_chair_balloon_asset_1796161251870.jpg")
    bc = np.array(Image.open(bc_path).convert("RGB"))
    cut_bc = cutout_white_bg(bc, bg_thresh=232, sat_thresh=20, remove_interior_white=True)
    cut_bc.save(PROPS_DIR / "balloonChair.png")
    print(f"Saved balloonChair.png {cut_bc.size}")


if __name__ == "__main__":
    main()
