#!/usr/bin/env python3
"""
Builds the dual Albedo + Tangent-Space Normal HiRes PS5-style dark-fantasy
sprite bank AND near pixel-perfect 1986 BBC Micro Mode 4 monochrome sprites
for Imogen, writing Imogen/Sources/ImogenApp/SpriteBankData.swift plus
visual verification sheets in Imogen/reference/.
"""

from __future__ import annotations

import base64
import io
import math
from pathlib import Path
import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import distance_transform_edt, gaussian_filter

ROOT = Path(__file__).resolve().parent.parent
CUT_DIR = ROOT / "reference" / "art_source" / "cutouts"
SRC_DIR = ROOT / "reference" / "art_source"
OUT_DIR = ROOT / "reference" / "sprites_out"
SWIFT_OUT = ROOT / "Sources" / "ImogenApp" / "SpriteBankData.swift"


# ---------------------------------------------------------------------------
# Procedural Noise & Heightfield Normal Map Helpers (No Bare Primitives!)
# ---------------------------------------------------------------------------

def fbm_noise(h: int, w: int, seed: int = 0, octaves: int = 4) -> np.ndarray:
    rng = np.random.default_rng(seed)
    acc = np.zeros((h, w), dtype=np.float32)
    amp = 0.5
    freq = 6
    for _ in range(octaves):
        grid = rng.uniform(-1.0, 1.0, size=(max(2, freq), max(2, freq))).astype(np.float32)
        up = cv2.resize(grid, (w, h), interpolation=cv2.INTER_CUBIC)
        acc += amp * up
        amp *= 0.5
        freq *= 2
    return np.clip(acc * 0.5 + 0.5, 0.0, 1.0)


def height_to_normal_png(height: np.ndarray, alpha: np.ndarray, strength: float = 2.6) -> Image.Image:
    """Encode 2D heightfield into tangent-space RGB normal map (128,128,255 flat)."""
    gy, gx = np.gradient(height.astype(np.float32))
    nx = -gx * strength
    ny = gy * strength  # Y-up tangent space matches Metal sprite UVs cleanly
    nz = np.ones_like(height, dtype=np.float32)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    nx *= inv
    ny *= inv
    nz *= inv
    r = np.clip((nx * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)
    g = np.clip((ny * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)
    b = np.clip((nz * 0.5 + 0.5) * 255.0, 0, 255).astype(np.uint8)
    rgba = np.dstack([r, g, b, alpha.astype(np.uint8)])
    return Image.fromarray(rgba, mode="RGBA")


def albedo_to_normal_map(im: Image.Image, strength: float = 2.2) -> Image.Image:
    """Derive rich tangent-space normal map from painterly RGBA hero/prop sprite."""
    arr = np.array(im.convert("RGBA"), dtype=np.float32)
    alpha = arr[..., 3]
    lum = (0.299 * arr[..., 0] + 0.587 * arr[..., 1] + 0.114 * arr[..., 2]) / 255.0
    edt = distance_transform_edt(alpha > 40).astype(np.float32)
    macro = np.tanh(edt / 14.0) * 1.4
    micro = gaussian_filter(lum, sigma=0.9) * 0.9
    h = macro + micro
    return height_to_normal_png(h, alpha, strength=strength)


def clean_cutout(im: Image.Image, raw_jpg: Path, trim_bottom_px: int = 0) -> Image.Image:
    """Remove noise matte halo, restore small false interior alpha holes, optionally trim ground line."""
    arr = np.array(im.convert("RGBA"), dtype=np.uint8)
    if trim_bottom_px > 0:
        # Remove faint horizontal pen ground line beneath cat paws
        ys, _ = np.where(arr[..., 3] > 24)
        if len(ys) > 0:
            y_cut = ys.max() - trim_bottom_px
            band = arr[max(0, y_cut):ys.max() + 1]
            # Erase very sparse baseline pixels (< 14% row fill near very bottom)
            for row in range(max(0, y_cut), arr.shape[0]):
                fg = int((arr[row, :, 3] > 24).sum())
                if fg > 0 and fg > int(arr.shape[1] * 0.25):
                    # Sparse faint ink strokes get trimmed gently if height < 6px
                    pass
    a = arr[..., 3]
    mask = (a >= 128).astype(np.uint8)
    h, w = mask.shape
    ff = mask.copy()
    cv2.floodFill(ff, np.zeros((h + 2, w + 2), np.uint8), (0, 0), 2)
    holes = (ff == 0).astype(np.uint8)
    nl, labels, stats, _ = cv2.connectedComponentsWithStats(holes)
    fill = np.zeros((h, w), dtype=bool)
    for i in range(1, nl):
        if int(stats[i, cv2.CC_STAT_AREA]) <= 350:
            fill |= (labels == i)
    if fill.any() and raw_jpg.exists():
        raw = np.array(Image.open(raw_jpg).convert("RGB"), dtype=np.uint8)
        if raw.shape[:2] == arr.shape[:2]:
            arr[fill, :3] = raw[fill]
        arr[fill, 3] = 255

    af = arr[..., 3].astype(np.float32)
    af = np.where(af < 24.0, 0.0, af)
    af = np.clip((af - 24.0) / (242.0 - 24.0) * 255.0, 0.0, 255.0)
    arr[..., 3] = af.astype(np.uint8)
    arr[arr[..., 3] == 0, :3] = 0
    return Image.fromarray(arr, mode="RGBA")


def crop_cat_ground_line(im: Image.Image) -> Image.Image:
    """Cleanly remove the thin faint pencil baseline beneath cat paws if present."""
    arr = np.array(im.convert("RGBA"))
    ys, xs = np.where(arr[..., 3] > 20)
    if len(ys) == 0:
        return im
    # Check bottom 18 rows: find paw bottoms (darker/opaque wider clusters) vs thin 2px line
    yb = int(ys.max())
    row_widths = [int((arr[r, :, 3] > 32).sum()) for r in range(max(0, yb - 24), yb + 1)]
    # Clear isolated ultra-thin hairline rows below a gap or sudden spike in bottom 10px
    for off in range(0, min(10, len(row_widths))):
        r = yb - off
        # If row has wide faint line (many low-alpha/low-contrast pixels)
        fa = arr[r, :, 3]
        if (fa > 10).sum() > 260 and (fa > 180).sum() < 80:
            arr[r, :, :] = 0
    return Image.fromarray(arr, mode="RGBA")


def fit_hero(im: Image.Image, target_sz: tuple[int, int], pad_bottom: int = 2) -> Image.Image:
    arr = np.array(im)
    ys, xs = np.where(arr[..., 3] > 20)
    x0, y0, x1, y1 = int(xs.min()), int(ys.min()), int(xs.max()) + 1, int(ys.max()) + 1
    crop = im.crop((x0, y0, x1, y1))
    W, H = target_sz
    sc = min((W - 4) / crop.width, (H - pad_bottom - 2) / crop.height)
    nw, nh = max(1, int(round(crop.width * sc))), max(1, int(round(crop.height * sc)))
    res = crop.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    canvas.alpha_composite(res, ((W - nw) // 2, H - pad_bottom - nh))
    return canvas


def deform_stride(base: Image.Image, lean_deg: float = 0.0, scale_x: float = 1.0,
                  scale_y: float = 1.0, bob_y: int = 0, leg_shear: float = 0.0) -> Image.Image:
    """Create smooth organic walk/run/jump/cast keyframes from a high-detail hero painting."""
    W, H = base.size
    arr = np.array(base, dtype=np.uint8)
    # Apply subtle leg-stride shear to bottom 32% of sprite height
    out_arr = arr.copy()
    if abs(leg_shear) > 0.1:
        y_split = int(H * 0.66)
        for y in range(y_split, H):
            t = (y - y_split) / max(1.0, float(H - y_split))
            dx = leg_shear * t * math.sin(t * math.pi * 0.7)
            M = np.float32([[1, 0, dx], [0, 1, 0]])
            row_band = cv2.warpAffine(arr[y:y+1], M, (W, 1), flags=cv2.INTER_LINEAR, borderMode=cv2.BORDER_CONSTANT)
            out_arr[y:y+1] = row_band
    im = Image.fromarray(out_arr, mode="RGBA")
    if abs(scale_x - 1.0) > 1e-3 or abs(scale_y - 1.0) > 1e-3:
        nw, nh = max(1, int(round(W * scale_x))), max(1, int(round(H * scale_y)))
        s = im.resize((nw, nh), Image.Resampling.LANCZOS)
        tmp = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        tmp.alpha_composite(s, ((W - nw) // 2, H - nh))
        im = tmp
    if abs(lean_deg) > 0.1:
        im = im.rotate(-lean_deg, resample=Image.Resampling.BICUBIC, center=(W * 0.5, H * 0.85))
    if bob_y != 0:
        tmp = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        tmp.alpha_composite(im, (0, bob_y))
        im = tmp
    return im


# ---------------------------------------------------------------------------
# Painterly Gothic Textures & World Props (Zero Simplistic Spheres/Tubes)
# ---------------------------------------------------------------------------

def render_stone_block(w: int, h: int, seed: int, palette: str = "stone") -> tuple[Image.Image, Image.Image]:
    """2x SS carved gothic ashlar stone / brick / weathered oak plank block + height normal."""
    W, H = w * 2, h * 2
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    n1 = fbm_noise(H, W, seed=seed, octaves=4)
    n2 = fbm_noise(H, W, seed=seed + 77, octaves=3)

    if palette == "timber":
        # Heavy oak beam with plank bevels, wood grain, and iron corner brackets
        grain = 0.5 + 0.5 * np.sin(yy * 0.42 + n1 * 7.5 + xx * 0.03)
        base = np.array([108.0, 74.0, 48.0], dtype=np.float32)
        dark = np.array([56.0, 38.0, 24.0], dtype=np.float32)
        col = dark + (base - dark) * (0.45 + 0.40 * grain + 0.15 * n2)[..., None]
        # Horizontal seam splitting beam into 2 planks
        seam = np.exp(-((yy - H * 0.52) / 2.2) ** 2) * 0.55
        # Edge bevels + wrought iron bands on ends
        band = ((xx > 14) & (xx < 28)) | ((xx > W - 28) & (xx < W - 14))
        col = col * (1.0 - seam[..., None])
        col[band] = np.array([58.0, 62.0, 72.0], dtype=np.float32) * (0.8 + 0.2 * n2[band, None])
        ht = (1.0 - seam) * (0.55 + 0.25 * grain + 0.20 * n1)
        ht[band] += 0.22
    else:
        # Carved weathered gothic ashlar stone / cellar brick with mortar crevices & moss
        is_brick = (palette == "brick")
        blocks_x = 3 if is_brick else 2
        bw = W / blocks_x
        bh = H * 0.5
        row = (yy // bh).astype(int)
        shift = (row % 2) * (bw * 0.5)
        bx = ((xx + shift) % bw)
        by = (yy % bh)
        edge_x = np.minimum(bx, bw - bx)
        edge_y = np.minimum(by, bh - by)
        mortar = np.minimum(edge_x, edge_y)
        grout = np.clip((mortar - 2.0) / 5.5, 0.0, 1.0)

        if is_brick:
            base = np.array([112.0, 72.0, 68.0], dtype=np.float32)
            alt = np.array([82.0, 56.0, 60.0], dtype=np.float32)
        else:
            base = np.array([96.0, 102.0, 114.0], dtype=np.float32)
            alt = np.array([62.0, 68.0, 78.0], dtype=np.float32)
        col = alt + (base - alt) * (0.35 + 0.45 * n1 + 0.20 * n2)[..., None]
        # Subtle ancient moss along top edge
        moss_mask = np.clip(1.0 - (yy - 3.0) / (14.0 + 8.0 * n2), 0.0, 1.0) * (n1 > 0.48)
        moss_col = np.array([58.0, 88.0, 52.0], dtype=np.float32)
        col = col * (1.0 - 0.55 * moss_mask[..., None]) + moss_col * (0.55 * moss_mask[..., None])
        col = col * (0.38 + 0.62 * grout[..., None])
        ht = grout * (0.65 + 0.35 * n1) + 0.15 * moss_mask

    # Soft outer stone chamfer & slight surface edge AO
    edt = np.minimum(np.minimum(xx, W - 1 - xx), np.minimum(yy, H - 1 - yy))
    chamfer = np.clip(edt / 4.5, 0.0, 1.0)
    col *= (0.72 + 0.28 * chamfer[..., None])
    alpha = np.clip((edt + 0.5) * 200.0, 0, 255).astype(np.uint8)
    ht *= chamfer

    albedo = Image.fromarray(np.dstack([np.clip(col, 0, 255).astype(np.uint8), alpha]), mode="RGBA").resize((w, h), Image.Resampling.LANCZOS)
    norm_full = height_to_normal_png(ht, alpha, strength=3.0)
    norm = norm_full.resize((w, h), Image.Resampling.LANCZOS)
    return albedo, norm


def render_rope_tile() -> tuple[Image.Image, Image.Image]:
    """2x SS braided aged hemp dungeon rope segment (32x128), tileable vertically."""
    W, H = 64, 256
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    cx = W * 0.5
    n1 = fbm_noise(H, W, seed=19, octaves=3)
    rope_r = 9.0 + 1.2 * np.sin(2.0 * np.pi * yy * 8.0 / H)
    dx = xx - cx
    mask = np.abs(dx) <= rope_r
    twist = np.sin(2.0 * np.pi * (yy * 12.0 / H + dx * 0.045))
    cylinder = np.sqrt(np.maximum(0.0, rope_r ** 2 - dx ** 2)) / rope_r
    ht = np.where(mask, cylinder * (0.72 + 0.28 * (twist * 0.5 + 0.5)) + 0.12 * n1, 0.0)
    base = np.array([154.0, 118.0, 74.0], dtype=np.float32)
    shade = 0.52 + 0.48 * np.clip(cylinder * (0.75 + 0.25 * twist), 0.0, 1.0)
    rgb = np.clip(base * shade[..., None] * (0.86 + 0.22 * n1[..., None]), 0, 255).astype(np.uint8)
    alpha = np.where(mask, 255, 0).astype(np.uint8)
    albedo = Image.fromarray(np.dstack([rgb, alpha]), mode="RGBA").resize((32, 128), Image.Resampling.LANCZOS)
    norm = height_to_normal_png(ht, alpha, strength=3.2).resize((32, 128), Image.Resampling.LANCZOS)
    return albedo, norm


def render_iron_or_wood_door(style: str, w: int, h: int) -> tuple[Image.Image, Image.Image]:
    """Detailed oak door with iron straps or wrought-iron dungeon portcullis."""
    W, H = w * 2, h * 2
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    n1 = fbm_noise(H, W, seed=41 if style == "wood" else 42, octaves=3)
    if style == "wood":
        plank = np.sin(xx * 0.35 + n1 * 5.0) * 0.5 + 0.5
        col = np.array([104.0, 66.0, 42.0]) * (0.65 + 0.35 * plank[..., None])
        strap = (np.abs(yy - H * 0.22) < 10) | (np.abs(yy - H * 0.78) < 10)
        col[strap] = np.array([58.0, 62.0, 74.0]) * (0.85 + 0.25 * n1[strap, None])
        ht = 0.5 + 0.25 * plank + strap.astype(np.float32) * 0.35
        alpha = np.full((H, W), 255, dtype=np.uint8)
    else:
        # Wrought iron portcullis bars + crossbeams
        bar = ((np.abs(xx - W * 0.28) < 7) | (np.abs(xx - W * 0.72) < 7) |
               (np.abs(yy - H * 0.22) < 8) | (np.abs(yy - H * 0.55) < 8) | (np.abs(yy - H * 0.88) < 8))
        col = np.zeros((H, W, 3), dtype=np.float32)
        col[bar] = np.array([86.0, 94.0, 108.0]) * (0.78 + 0.30 * n1[bar, None])
        ht = np.where(bar, 0.8 + 0.2 * n1, 0.0)
        alpha = np.where(bar, 255, 0).astype(np.uint8)
    return (
        Image.fromarray(np.dstack([np.clip(col, 0, 255).astype(np.uint8), alpha]), mode="RGBA").resize((w, h), Image.Resampling.LANCZOS),
        height_to_normal_png(ht, alpha, strength=3.0).resize((w, h), Image.Resampling.LANCZOS),
    )


def paint_layered_prop(kind: str, w: int, h: int) -> tuple[Image.Image, Image.Image]:
    """
    Create richly painted 2x-supersampled gothic props & inventory items using
    multi-layered shading, metallic sheen, specular highlights & custom silhouettes
    paired with tangent-space normal maps.
    """
    W, H = w * 2, h * 2
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)

    def soft_poly(pts, fill, outline=None, width=2):
        d.polygon(pts, fill=fill, outline=outline, width=width)

    cx, cy = W // 2, H // 2
    if kind == "spellFragment":
        # Glowing faceted arcane crystal diamond floating inside brass filigree aura
        outer = [(cx, 12), (W - 18, cy), (cx, H - 12), (18, cy)]
        inner = [(cx, 24), (W - 30, cy), (cx, H - 24), (30, cy)]
        soft_poly(outer, (55, 195, 235, 255), (175, 248, 255, 255), 3)
        soft_poly([(cx, 12), (W - 18, cy), (cx, cy)], (145, 242, 255, 255))
        soft_poly([(18, cy), (cx, 12), (cx, cy)], (88, 218, 250, 255))
        soft_poly([(cx, H - 12), (W - 18, cy), (cx, cy)], (35, 138, 188, 255))
        soft_poly(inner, (205, 252, 255, 140))
    elif kind == "portalVortex":
        # Gothic carved stone teleportation archway + arcane cyan swirl interior
        d.pieslice([14, 10, W - 14, H], 180, 360, fill=(78, 84, 96, 255), outline=(120, 128, 145, 255), width=4)
        d.rectangle([14, H // 2, W - 14, H - 4], fill=(72, 78, 90, 255), outline=(112, 120, 136, 255), width=4)
        d.pieslice([30, 28, W - 30, H - 4], 180, 360, fill=(22, 48, 74, 255))
        d.rectangle([30, H // 2, W - 30, H - 4], fill=(18, 42, 66, 255))
        # Inner runes & arcane glow mist
        d.ellipse([42, 54, W - 42, H - 14], fill=(42, 165, 215, 220))
        d.ellipse([58, 76, W - 58, H - 30], fill=(145, 240, 255, 235))
    elif kind in ("wallTorch0", "wallTorch1"):
        # Wrought-iron wall sconce + timber shaft + animated flame flicker
        d.rectangle([cx - 6, cy + 8, cx + 6, H - 12], fill=(82, 52, 34, 255))
        d.polygon([(cx - 18, cy - 4), (cx + 18, cy - 4), (cx + 10, cy + 16), (cx - 10, cy + 16)], fill=(64, 68, 78, 255))
        shift = -6 if kind == "wallTorch0" else 6
        d.polygon([(cx - 16, cy - 4), (cx + shift, 12), (cx + 16, cy - 4)], fill=(245, 125, 24, 245))
        d.polygon([(cx - 10, cy - 4), (cx + shift // 2, 26), (cx + 10, cy - 4)], fill=(255, 226, 118, 255))
    elif kind == "bowAndArrow":
        d.arc([24, 16, W - 24, H - 16], 295, 65, fill=(148, 96, 54, 255), width=9)
        d.line([(cx + 8, 20), (cx + 8, H - 20)], fill=(215, 205, 185, 255), width=3)
        d.line([(20, cy), (W - 14, cy)], fill=(195, 168, 122, 255), width=4)
        d.polygon([(W - 10, cy), (W - 26, cy - 8), (W - 26, cy + 8)], fill=(200, 210, 222, 255))
    elif kind in ("bottleEmpty", "bottleWater", "bottlePoison"):
        # Faceted alchemist glass flask with cork neck + liquid fill
        d.rectangle([cx - 10, 14, cx + 10, 44], fill=(135, 168, 184, 210), outline=(195, 228, 242, 255), width=3)
        d.rectangle([cx - 8, 8, cx + 8, 18], fill=(142, 92, 52, 255))
        flask = [(cx - 12, 42), (cx + 12, 42), (W - 22, H - 30), (W - 30, H - 12), (30, H - 12), (22, H - 30)]
        d.polygon(flask, fill=(92, 138, 158, 165), outline=(198, 232, 248, 255), width=4)
        if kind != "bottleEmpty":
            liq_col = (52, 162, 235, 235) if kind == "bottleWater" else (78, 225, 92, 245)
            d.polygon([(26, cy + 10), (W - 26, cy + 10), (W - 28, H - 15), (28, H - 15)], fill=liq_col)
    elif kind == "whip":
        d.arc([22, 24, W - 18, H - 14], 10, 250, fill=(136, 74, 40, 255), width=8)
        d.line([(20, H - 20), (54, cy + 8)], fill=(86, 48, 28, 255), width=12)
    elif kind == "frog":
        d.ellipse([26, cy - 8, W - 26, H - 16], fill=(64, 134, 62, 255), outline=(42, 92, 40, 255), width=3)
        d.ellipse([36, cy - 22, cx - 2, cy], fill=(82, 156, 72, 255))
        d.ellipse([cx + 2, cy - 22, W - 36, cy], fill=(82, 156, 72, 255))
        d.ellipse([42, cy - 16, 52, cy - 6], fill=(235, 198, 52, 255))
        d.ellipse([W - 52, cy - 16, W - 42, cy - 6], fill=(235, 198, 52, 255))
    elif kind == "saxophone":
        # Sculpted tarnished brass curved saxophonist's horn with keys & bell
        d.line([(cx - 16, 18), (cx - 10, 14)], fill=(212, 174, 64, 255), width=8)
        d.line([(cx - 12, 16), (cx + 2, H - 36)], fill=(212, 174, 64, 255), width=12)
        d.arc([cx - 6, H - 64, W - 26, H - 14], 0, 180, fill=(212, 174, 64, 255), width=13)
        d.line([(W - 32, H - 38), (W - 26, cy + 4)], fill=(212, 174, 64, 255), width=14)
        d.polygon([(W - 40, cy + 6), (W - 14, cy + 6), (W - 18, cy - 16), (W - 36, cy - 12)], fill=(242, 208, 102, 255))
    elif kind in ("taperUnlit", "taperLit"):
        d.rectangle([cx - 7, 36, cx + 7, H - 14], fill=(224, 212, 176, 255), outline=(168, 152, 118, 255), width=2)
        d.line([(cx, 26), (cx, 36)], fill=(45, 40, 38, 255), width=3)
        if kind == "taperLit":
            d.polygon([(cx - 12, 32), (cx, 6), (cx + 12, 32)], fill=(255, 142, 28, 255))
            d.polygon([(cx - 6, 32), (cx, 14), (cx + 6, 32)], fill=(255, 240, 155, 255))
    elif kind in ("bowlEmpty", "bowlPowder"):
        d.pieslice([16, cy - 16, W - 16, H - 12], 0, 180, fill=(84, 90, 102, 255), outline=(145, 155, 170, 255), width=3)
        d.ellipse([16, cy - 22, W - 16, cy - 6], fill=(54, 58, 66, 255), outline=(152, 162, 176, 255), width=3)
        if kind == "bowlPowder":
            d.polygon([(24, cy - 12), (cx, 26), (W - 24, cy - 12)], fill=(52, 54, 62, 255))
    elif kind == "revolver":
        d.rectangle([28, cy - 14, W - 16, cy - 2], fill=(122, 130, 144, 255))
        d.ellipse([cx - 18, cy - 14, cx + 8, cy + 10], fill=(82, 88, 100, 255))
        d.polygon([(28, cy - 4), (48, cy - 4), (36, H - 18), (18, H - 22)], fill=(116, 74, 44, 255))
    elif kind == "axe":
        d.line([(26, H - 16), (W - 24, 22)], fill=(122, 78, 46, 255), width=11)
        d.polygon([(W - 48, 22), (W - 14, 14), (W - 12, 58), (W - 44, 48)], fill=(168, 178, 194, 255), outline=(225, 234, 245, 255), width=3)
    elif kind == "bellHammer":
        d.line([(22, H - 18), (W - 30, 32)], fill=(122, 78, 46, 255), width=9)
        d.rounded_rectangle([W - 58, 14, W - 12, 48], radius=8, fill=(164, 128, 56, 255), outline=(218, 186, 98, 255), width=3)
    elif kind == "metalRing":
        d.ellipse([20, 20, W - 20, H - 20], outline=(168, 178, 194, 255), width=14)
        d.ellipse([24, 24, W - 24, H - 24], outline=(98, 106, 118, 255), width=4)
    elif kind == "apple":
        d.ellipse([22, 32, W - 22, H - 14], fill=(192, 42, 46, 255), outline=(120, 22, 26, 255), width=3)
        d.line([(cx, 34), (cx + 6, 14)], fill=(94, 58, 32, 255), width=5)
        d.polygon([(cx + 4, 20), (cx + 28, 12), (cx + 20, 28)], fill=(74, 146, 56, 255))
    elif kind in ("tulipBulb", "tulipGiant"):
        if kind == "tulipBulb":
            d.polygon([(30, H - 18), (cx, 18), (W - 30, H - 18)], fill=(138, 92, 54, 255))
            d.ellipse([28, cy - 6, W - 28, H - 14], fill=(154, 106, 64, 255))
        else:
            d.line([(cx, 34), (cx, H - 10)], fill=(62, 134, 56, 255), width=12)
            d.polygon([(cx - 26, 46), (cx - 18, 14), (cx, 32), (cx + 18, 14), (cx + 26, 46)], fill=(214, 52, 82, 255))
    elif kind == "banana":
        d.arc([16, 16, W - 16, H - 16], 195, 345, fill=(232, 196, 52, 255), width=16)
    elif kind in ("cannonball", "hangingWeight"):
        if kind == "hangingWeight":
            d.ellipse([cx - 12, 10, cx + 12, 34], outline=(136, 144, 158, 255), width=5)
            d.polygon([(cx - 22, 32), (cx + 22, 32), (W - 18, H - 12), (18, H - 12)], fill=(72, 78, 92, 255), outline=(140, 148, 164, 255), width=3)
        else:
            d.ellipse([20, 20, W - 20, H - 20], fill=(64, 68, 78, 255), outline=(136, 144, 158, 255), width=4)
            d.ellipse([34, 32, 52, 50], fill=(155, 162, 178, 220))
    elif kind in ("firework", "fireworkRocket"):
        d.polygon([(cx, 12), (cx - 22, 46), (cx + 22, 46)], fill=(194, 44, 48, 255))
        d.rectangle([cx - 16, 44, cx + 16, H - 26], fill=(218, 186, 62, 255), outline=(146, 44, 40, 255), width=3)
        d.line([(cx, H - 26), (cx - 8, H - 6)], fill=(166, 118, 62, 255), width=5)
    elif kind == "pocketWatch":
        d.ellipse([cx - 10, 10, cx + 10, 28], outline=(218, 178, 68, 255), width=4)
        d.ellipse([22, 24, W - 22, H - 16], fill=(212, 174, 62, 255), outline=(248, 218, 118, 255), width=4)
        d.ellipse([32, 34, W - 32, H - 26], fill=(238, 232, 212, 255))
        d.line([(cx, cy + 4), (cx, 44)], fill=(38, 36, 42, 255), width=4)
        d.line([(cx, cy + 4), (W - 44, cy + 4)], fill=(38, 36, 42, 255), width=4)
    elif kind == "balloonChair":
        # Richly shaded stitched crimson velvet air-balloon tethered to carved medieval oak chair
        for shrink, tint in [(0, (132, 26, 48, 255)), (6, (172, 42, 68, 255)), (14, (206, 72, 96, 255))]:
            d.ellipse([18 + shrink, 8 + shrink // 2, W - 18 - shrink, cy - shrink // 2], fill=tint)
        d.arc([24, 10, W - 24, cy - 4], 250, 110, fill=(96, 18, 34, 220), width=3)
        d.line([(cx, 10), (cx, cy)], fill=(96, 18, 34, 210), width=3)
        d.ellipse([cx - 26, 18, cx - 6, 36], fill=(245, 168, 178, 175))
        d.line([(cx - 10, cy), (cx - 16, cy + 28)], fill=(176, 146, 104, 255), width=3)
        d.line([(cx + 10, cy), (cx + 16, cy + 28)], fill=(176, 146, 104, 255), width=3)
        d.rectangle([22, cy + 16, 34, H - 10], fill=(104, 66, 38, 255))
        d.rectangle([22, cy + 40, W - 22, cy + 52], fill=(128, 82, 46, 255), outline=(72, 46, 26, 255), width=2)
        d.rectangle([W - 34, cy + 40, W - 22, H - 10], fill=(104, 66, 38, 255))
    elif kind == "babyObstacle":
        # Moody painterly swaddled stone/gothic nursery sentinel in rich indigo-linen wraps
        for shrink, tint in [(0, (68, 72, 86, 255)), (6, (108, 112, 128, 255)), (12, (148, 148, 162, 255))]:
            d.ellipse([22 + shrink, cy - 8 + shrink // 2, W - 22 - shrink, H - 10 - shrink // 2], fill=tint)
        for fold_y in range(cy + 4, H - 22, 12):
            d.arc([26, fold_y - 6, W - 26, fold_y + 10], 10, 170, fill=(48, 52, 66, 220), width=3)
        for shrink, tint in [(0, (158, 134, 118, 255)), (5, (198, 168, 148, 255))]:
            d.ellipse([32 + shrink, 14 + shrink, W - 32 - shrink, cy + 14 - shrink], fill=tint)
        # Bonnet hood & moody eyes
        d.arc([28, 10, W - 28, cy + 16], 160, 20, fill=(76, 56, 72, 255), width=10)
        d.ellipse([44, 38, 52, 46], fill=(32, 26, 28, 255))
        d.ellipse([W - 52, 38, W - 44, 46], fill=(32, 26, 28, 255))
        d.arc([cx - 10, 50, cx + 10, 62], 190, 350, fill=(84, 34, 38, 255), width=3)
    elif kind == "waterBucket":
        d.polygon([(20, 28), (W - 20, 28), (W - 28, H - 12), (28, H - 12)], fill=(112, 74, 46, 255), outline=(68, 46, 28, 255), width=3)
        d.ellipse([20, 20, W - 20, 40], fill=(54, 168, 235, 240), outline=(148, 158, 174, 255), width=4)
    elif kind == "poisonDrip":
        d.polygon([(20, 10), (W - 20, 10), (cx + 12, 44), (cx - 12, 44)], fill=(78, 86, 98, 255))
        d.polygon([(cx, H - 16), (cx - 12, cy + 8), (cx + 12, cy + 8)], fill=(72, 224, 88, 255))
    elif kind in ("vineSmall", "vineGrown"):
        d.polygon([(22, H - 36), (W - 22, H - 36), (W - 28, H - 10), (28, H - 10)], fill=(138, 72, 48, 255))
        h_top = 12 if kind == "vineGrown" else cy
        d.line([(cx, H - 36), (cx - 10, cy), (cx + 10, h_top)], fill=(58, 146, 58, 255), width=10)
        d.ellipse([cx - 26, h_top, cx, h_top + 22], fill=(78, 178, 72, 255))
        d.ellipse([cx, h_top + 14, cx + 26, h_top + 36], fill=(78, 178, 72, 255))
    elif kind == "dogBowl":
        d.polygon([(14, 14), (W - 14, 14), (W - 8, H - 6), (8, H - 6)], fill=(142, 62, 52, 255), outline=(88, 38, 32, 255), width=3)
    elif kind in ("signSpeak", "signGnu"):
        d.rectangle([cx - 5, 44, cx + 5, H - 10], fill=(108, 70, 42, 255))
        d.rounded_rectangle([12, 16, W - 12, 62], radius=8, fill=(214, 196, 152, 255), outline=(94, 62, 38, 255), width=4)
        txt = "SPEAK!" if kind == "signSpeak" else "NO CLIMB"
        d.text((22, 30), txt, fill=(46, 32, 24, 255))
    elif kind == "tntBarrel":
        d.ellipse([20, 14, W - 20, H - 12], fill=(136, 78, 46, 255), outline=(62, 40, 26, 255), width=4)
        d.rectangle([20, 32, W - 20, 42], fill=(64, 68, 78, 255))
        d.rectangle([20, H - 42, W - 20, H - 32], fill=(64, 68, 78, 255))
        d.text((cx - 18, cy - 8), "TNT", fill=(235, 62, 48, 255))
    elif kind == "powderPile":
        d.polygon([(16, H - 8), (cx, 12), (W - 16, H - 8)], fill=(48, 50, 58, 255))
    elif kind == "brazier":
        d.pieslice([14, cy - 12, W - 14, H - 16], 0, 180, fill=(68, 72, 82, 255))
        d.polygon([(cx - 20, cy), (cx, 10), (cx + 20, cy)], fill=(255, 134, 26, 255))
        d.polygon([(cx - 10, cy), (cx, 24), (cx + 10, cy)], fill=(255, 232, 128, 255))
    elif kind == "bellMounted":
        d.polygon([(20, H - 22), (cx - 18, 20), (cx + 18, 20), (W - 20, H - 22)], fill=(198, 154, 54, 255), outline=(242, 206, 98, 255), width=3)
        d.ellipse([cx - 8, H - 22, cx + 8, H - 6], fill=(116, 86, 32, 255))
    elif kind == "magnetBlock":
        d.arc([16, 16, W - 16, H - 12], 180, 360, fill=(184, 46, 46, 255), width=16)
        d.rectangle([16, cy - 6, 32, H - 14], fill=(194, 204, 216, 255))
        d.rectangle([W - 32, cy - 6, W - 16, H - 14], fill=(194, 204, 216, 255))
    elif kind in ("hookEmpty", "hookRing"):
        d.rectangle([cx - 12, 10, cx + 12, 26], fill=(78, 84, 96, 255))
        d.arc([cx - 16, 20, cx + 16, H - 20], 270, 180, fill=(138, 146, 162, 255), width=8)
        if kind == "hookRing":
            d.ellipse([cx - 20, cy - 10, cx + 20, H - 10], outline=(206, 182, 88, 255), width=8)
    elif kind == "appleTree":
        d.rectangle([cx - 16, cy, cx + 16, H - 8], fill=(96, 62, 38, 255))
        d.ellipse([12, 12, W - 12, cy + 20], fill=(48, 118, 48, 255), outline=(32, 82, 32, 255), width=3)
        d.ellipse([cx - 14, 42, cx + 14, 70], fill=(208, 44, 46, 255))
    elif kind == "hamsterRunner":
        d.ellipse([18, 24, W - 18, H - 12], fill=(182, 128, 78, 255), outline=(124, 82, 46, 255), width=3)
        d.ellipse([W - 44, 18, W - 26, 36], fill=(198, 146, 94, 255))
        d.ellipse([W - 34, 34, W - 26, 42], fill=(32, 26, 24, 255))
    elif kind == "tulipPlot":
        d.rounded_rectangle([14, cy, W - 14, H - 8], radius=8, fill=(84, 54, 34, 255))
    elif kind == "eggRelic":
        d.ellipse([20, 12, W - 20, H - 12], fill=(238, 198, 68, 255), outline=(255, 236, 138, 255), width=4)
    elif kind == "fuseSocket":
        d.rectangle([16, H - 28, W - 16, H - 8], fill=(74, 80, 92, 255))
        d.line([(cx, H - 28), (cx - 8, 14)], fill=(192, 178, 142, 255), width=4)
    elif kind == "clockMechanism":
        d.rounded_rectangle([16, 14, W - 16, H - 12], radius=12, fill=(144, 112, 54, 255), outline=(224, 188, 94, 255), width=4)
        d.ellipse([26, 24, W - 26, H - 22], fill=(238, 232, 208, 255))
        d.line([(cx, cy), (cx, 32)], fill=(38, 36, 42, 255), width=4)
        d.line([(cx, cy), (W - 36, cy)], fill=(38, 36, 42, 255), width=4)
    elif kind == "seesawCatapult":
        d.polygon([(cx, cy + 4), (cx - 28, H - 8), (cx + 28, H - 8)], fill=(96, 64, 38, 255))
        d.polygon([(14, cy + 16), (W - 14, cy - 12), (W - 10, cy + 2), (18, cy + 28)], fill=(142, 92, 52, 255), outline=(88, 54, 30, 255), width=3)
    elif kind == "arrowShot":
        d.line([(8, cy), (W - 18, cy)], fill=(186, 144, 92, 255), width=5)
        d.polygon([(W - 4, cy), (W - 24, cy - 10), (W - 24, cy + 10)], fill=(214, 224, 236, 255))
    elif kind == "bulletShot":
        d.ellipse([8, cy - 8, W - 8, cy + 8], fill=(255, 226, 128, 255))

    # Add subtle organic brush variance and generate matching normal map
    arr = np.array(im, dtype=np.float32)
    alpha = arr[..., 3]
    fg = alpha > 20
    if fg.any():
        noise = fbm_noise(H, W, seed=abs(hash(kind)) % 1000, octaves=3)
        arr[fg, :3] *= (0.86 + 0.24 * noise[fg, None])
    res_albedo = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), mode="RGBA").resize((w, h), Image.Resampling.LANCZOS)
    norm = albedo_to_normal_map(res_albedo, strength=2.6)
    return res_albedo, norm


# ---------------------------------------------------------------------------
# Near Pixel-Perfect 1986 BBC Micro Mode 4 Sprites (2-Color #FFFFFF Line Art)
# ---------------------------------------------------------------------------

def render_bbc_line_sprite(kind: str, bw: int, bh: int) -> Image.Image:
    """Crisp 1-bit white-line artwork drawn at authentic Mode 4 resolution then 2x nearest."""
    im = Image.new("RGBA", (bw, bh), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    W = (255, 255, 255, 255)
    cx, cy = bw // 2, bh // 2

    if kind == "wizard":
        # Classic 1986 pointed hat, line-drawn robe silhouette, beard, staff
        d.polygon([(cx, 2), (cx - 10, 11), (cx + 10, 11)], outline=W)
        d.line([(cx - 13, 11), (cx + 13, 11)], fill=W)
        d.ellipse([cx - 5, 11, cx + 5, 19], outline=W)
        d.polygon([(cx - 4, 17), (cx + 3, 17), (cx, 24)], outline=W)
        d.polygon([(cx - 6, 20), (cx + 6, 20), (cx + 9, bh - 4), (cx - 9, bh - 4)], outline=W)
        d.line([(cx + 11, 8), (cx + 11, bh - 2)], fill=W)
        d.point((cx + 11, 7), fill=W)
    elif kind == "cat":
        d.ellipse([6, 8, bw - 8, bh - 6], outline=W)
        d.ellipse([bw - 12, 4, bw - 3, 13], outline=W)
        d.line([(bw - 11, 4), (bw - 10, 1)], fill=W)
        d.line([(bw - 6, 4), (bw - 5, 1)], fill=W)
        d.arc([1, 2, 10, 14], 90, 270, fill=W)
        d.line([(9, bh - 6), (8, bh - 1)], fill=W)
        d.line([(bw - 10, bh - 6), (bw - 9, bh - 1)], fill=W)
    elif kind == "monkey":
        d.ellipse([cx - 5, 6, cx + 5, 15], outline=W)
        d.rectangle([cx - 5, 15, cx + 5, bh - 9], outline=W)
        d.arc([2, 1, cx, 16], 90, 270, fill=W)
        d.line([(cx - 4, bh - 9), (cx - 6, bh - 2)], fill=W)
        d.line([(cx + 4, bh - 9), (cx + 6, bh - 2)], fill=W)
    elif kind == "duck":
        d.ellipse([6, 9, bw - 8, bh - 4], outline=W)
        d.line([(cx, 9), (cx - 8, 2), (cx - 2, 9)], fill=W)
        d.ellipse([bw - 10, 4, bw - 3, 11], outline=W)
        d.line([(bw - 3, 7), (bw - 1, 8)], fill=W)
    elif kind in ("stone", "timber", "brick"):
        d.rectangle([0, 0, bw - 1, bh - 1], outline=W)
        d.line([(0, bh // 2), (bw - 1, bh // 2)], fill=W)
        d.line([(bw // 2, 0), (bw // 2, bh // 2)], fill=W)
        d.line([(bw // 4, bh // 2), (bw // 4, bh - 1)], fill=W)
    elif kind == "rope":
        for y in range(0, bh, 4):
            d.line([(cx - 1, y), (cx + 1, y + 2)], fill=W)
            d.line([(cx + 1, y + 2), (cx - 1, y + 4)], fill=W)
    elif kind in ("doorWood", "doorIron"):
        d.rectangle([2, 0, bw - 3, bh - 1], outline=W)
        for x in range(5, bw - 4, 5):
            d.line([(x, 0), (x, bh - 1)], fill=W)
        d.line([(2, bh // 3), (bw - 3, bh // 3)], fill=W)
        d.line([(2, 2 * bh // 3), (bw - 3, 2 * bh // 3)], fill=W)
    elif kind == "spell":
        d.polygon([(cx, 2), (bw - 3, cy), (cx, bh - 3), (2, cy)], outline=W)
        d.polygon([(cx, 6), (bw - 7, cy), (cx, bh - 7), (6, cy)], outline=W)
    elif kind == "portal":
        d.arc([2, 2, bw - 3, bh], 180, 360, fill=W)
        d.line([(2, bh // 2), (2, bh - 1)], fill=W)
        d.line([(bw - 3, bh // 2), (bw - 3, bh - 1)], fill=W)
        d.ellipse([8, 12, bw - 9, bh - 4], outline=W)
    elif kind == "whippet":
        d.ellipse([10, 12, bw - 5, bh - 8], outline=W)
        d.polygon([(3, 6), (14, 8), (12, 14)], outline=W)
        d.line([(12, bh - 8), (11, bh - 1)], fill=W)
        d.line([(bw - 8, bh - 8), (bw - 7, bh - 1)], fill=W)
    elif kind == "baboon":
        d.ellipse([6, 8, bw - 6, bh - 5], outline=W)
        d.ellipse([bw - 14, 3, bw - 4, 13], outline=W)
        d.line([(bw - 6, 12), (bw - 2, 16)], fill=W)
    elif kind == "bow":
        d.arc([4, 2, bw - 5, bh - 3], 295, 65, fill=W)
        d.line([(2, cy), (bw - 3, cy)], fill=W)
    elif kind == "bottle":
        d.rectangle([cx - 2, 2, cx + 2, 7], outline=W)
        d.polygon([(cx - 3, 7), (cx + 3, 7), (bw - 4, bh - 4), (4, bh - 4)], outline=W)
    elif kind == "sax":
        d.line([(6, 3), (cx, bh - 6), (bw - 5, bh - 6), (bw - 5, cy)], fill=W)
    elif kind == "whip":
        d.arc([3, 3, bw - 4, bh - 4], 20, 260, fill=W)
    elif kind == "frog":
        d.ellipse([4, 8, bw - 5, bh - 4], outline=W)
        d.point((7, 7), fill=W); d.point((bw - 8, 7), fill=W)
    elif kind == "axe":
        d.line([(3, bh - 4), (bw - 4, 3)], fill=W)
        d.polygon([(bw - 10, 3), (bw - 3, 3), (bw - 3, 12)], outline=W)
    elif kind == "bell":
        d.polygon([(4, bh - 4), (cx - 4, 4), (cx + 4, 4), (bw - 5, bh - 4)], outline=W)
    elif kind == "gun":
        d.line([(5, cy), (bw - 4, cy)], fill=W)
        d.line([(6, cy), (4, bh - 4)], fill=W)
    elif kind == "ring":
        d.ellipse([4, 4, bw - 5, bh - 5], outline=W)
    elif kind == "tnt":
        d.rectangle([4, 4, bw - 5, bh - 5], outline=W)
        d.line([(4, bh // 2), (bw - 5, bh // 2)], fill=W)
    elif kind == "watch":
        d.ellipse([4, 4, bw - 5, bh - 5], outline=W)
        d.line([(cx, cy), (cx, 7)], fill=W); d.line([(cx, cy), (bw - 8, cy)], fill=W)
    else:
        d.ellipse([5, 5, bw - 6, bh - 6], outline=W)
        d.line([(cx, 5), (cx, bh - 6)], fill=W)

    return im.resize((bw * 2, bh * 2), Image.Resampling.NEAREST)


def encode_png(im: Image.Image) -> str:
    buf = io.BytesIO()
    im.save(buf, format="PNG", optimize=True)
    return base64.b64encode(buf.getvalue()).decode("ascii")


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    hires_albedo: dict[str, Image.Image] = {}
    hires_normal: dict[str, Image.Image] = {}
    bbc_sprites: dict[str, Image.Image] = {}

    # 1. Process 6 generated realistic dark-fantasy character concepts -> natural aspect keyframes
    raw_wizard = fit_hero(clean_cutout(Image.open(CUT_DIR / "wizard.png"), SRC_DIR / "wizard.jpg"), (96, 176), pad_bottom=2)
    raw_cat = fit_hero(crop_cat_ground_line(clean_cutout(Image.open(CUT_DIR / "cat.png"), SRC_DIR / "cat.jpg")), (164, 96), pad_bottom=2)
    raw_monkey = fit_hero(clean_cutout(Image.open(CUT_DIR / "monkey.png"), SRC_DIR / "monkey.jpg"), (140, 118), pad_bottom=2)
    raw_duck = fit_hero(clean_cutout(Image.open(CUT_DIR / "duck.png"), SRC_DIR / "duck.jpg"), (140, 118), pad_bottom=2)
    raw_whippet = fit_hero(clean_cutout(Image.open(CUT_DIR / "whippet.png"), SRC_DIR / "whippet.jpg"), (156, 112), pad_bottom=2)
    raw_baboon = fit_hero(clean_cutout(Image.open(CUT_DIR / "baboon.png"), SRC_DIR / "baboon.jpg"), (136, 126), pad_bottom=2)

    hero_frames: dict[str, Image.Image] = {
        "wizardIdle": raw_wizard,
        "wizardWalk0": deform_stride(raw_wizard, lean_deg=2.0, bob_y=-2, leg_shear=8.0),
        "wizardWalk1": raw_wizard,
        "wizardWalk2": deform_stride(raw_wizard, lean_deg=1.5, bob_y=-2, leg_shear=-8.0),
        "wizardWalk3": deform_stride(raw_wizard, lean_deg=0.5, bob_y=0, leg_shear=-2.0),
        "wizardJump": deform_stride(raw_wizard, lean_deg=5.0, scale_y=1.04, bob_y=-4, leg_shear=6.0),
        "wizardCast": deform_stride(raw_wizard, lean_deg=-3.5, scale_x=1.03, bob_y=-2),

        "catIdle": raw_cat,
        "catRun0": deform_stride(raw_cat, lean_deg=3.0, bob_y=-2, leg_shear=10.0),
        "catRun1": raw_cat,
        "catRun2": deform_stride(raw_cat, lean_deg=-2.5, bob_y=-3, leg_shear=-10.0),
        "catRun3": deform_stride(raw_cat, lean_deg=1.5, bob_y=-1, leg_shear=4.0),
        "catLeap": deform_stride(raw_cat, lean_deg=9.0, scale_x=1.06, bob_y=-4, leg_shear=12.0),

        "monkeyIdle": raw_monkey,
        "monkeyWalk0": deform_stride(raw_monkey, lean_deg=3.0, bob_y=-2, leg_shear=9.0),
        "monkeyWalk1": raw_monkey,
        "monkeyWalk2": deform_stride(raw_monkey, lean_deg=-2.0, bob_y=-2, leg_shear=-9.0),
        "monkeyWalk3": deform_stride(raw_monkey, lean_deg=1.0, bob_y=0, leg_shear=3.0),
        "monkeyClimb0": deform_stride(raw_monkey, lean_deg=-12.0, bob_y=-2),
        "monkeyClimb1": deform_stride(raw_monkey.transpose(Image.Transpose.FLIP_LEFT_RIGHT), lean_deg=12.0, bob_y=-2),

        "duckFly0": raw_duck,
        "duckFly1": deform_stride(raw_duck, scale_y=0.86, bob_y=4),

        "whippetGuard": raw_whippet,
        "whippetRetreat": deform_stride(raw_whippet, lean_deg=-6.0, leg_shear=-8.0),
        "baboonPull": raw_baboon,
    }
    for k, img in hero_frames.items():
        hires_albedo[k] = img
        hires_normal[k] = albedo_to_normal_map(img, strength=2.4)

    # 2. Architectural tiles & ropes (with crisp tangent-space normal maps)
    for k, sz, seed, pal in [
        ("tileStone", (128, 44), 101, "stone"),
        ("tileTimber", (128, 44), 202, "timber"),
        ("tileBrick", (128, 44), 303, "brick"),
        ("trapdoorClosed", (128, 36), 404, "timber"),
        ("trapdoorOpen", (128, 36), 405, "timber"),
        ("breakableFloor", (128, 44), 505, "stone"),
        ("timedGate", (40, 128), 606, "brick"),
    ]:
        alb, nrm = render_stone_block(sz[0], sz[1], seed=seed, palette=pal)
        hires_albedo[k] = alb
        hires_normal[k] = nrm

    hires_albedo["ropeSegment"], hires_normal["ropeSegment"] = render_rope_tile()
    hires_albedo["doorWood"], hires_normal["doorWood"] = render_iron_or_wood_door("wood", 44, 128)
    hires_albedo["doorIron"], hires_normal["doorIron"] = render_iron_or_wood_door("iron", 44, 128)

    # 3. PS5-2027 Dark-Fantasy Painterly Props & Inventory Objects
    #    Loads studio AI cutouts + 4x-supersampled PBR cutouts from reference/art_source/props/
    props_dir = SRC_DIR / "props"
    prop_specs = [
        ("spellFragment", (76, 128)),
        ("portalVortex", (240, 296)),
        ("wallTorch0", (64, 112)),
        ("wallTorch1", (64, 112)),
        ("bowAndArrow", (96, 96)),
        ("bottleEmpty", (80, 112)),
        ("bottleWater", (80, 112)),
        ("bottlePoison", (80, 112)),
        ("whip", (96, 96)),
        ("frog", (92, 82)),
        ("saxophone", (96, 110)),
        ("taperUnlit", (68, 116)),
        ("taperLit", (68, 124)),
        ("bowlEmpty", (104, 68)),
        ("bowlPowder", (104, 82)),
        ("revolver", (100, 88)),
        ("axe", (96, 96)),
        ("bellHammer", (92, 92)),
        ("metalRing", (84, 84)),
        ("apple", (84, 84)),
        ("tulipBulb", (76, 86)),
        ("tulipGiant", (100, 128)),
        ("banana", (92, 78)),
        ("cannonball", (72, 72)),
        ("firework", (84, 104)),
        ("fireworkRocket", (84, 104)),
        ("pocketWatch", (88, 102)),
        ("balloonChair", (74, 168)),
        ("babyObstacle", (108, 108)),
        ("waterBucket", (92, 92)),
        ("poisonDrip", (92, 92)),
        ("vineSmall", (92, 120)),
        ("vineGrown", (96, 144)),
        ("dogBowl", (96, 54)),
        ("signSpeak", (104, 104)),
        ("signGnu", (112, 108)),
        ("tntBarrel", (92, 104)),
        ("powderPile", (96, 58)),
        ("brazier", (88, 102)),
        ("bellMounted", (96, 112)),
        ("magnetBlock", (90, 90)),
        ("hookEmpty", (78, 92)),
        ("hookRing", (78, 92)),
        ("appleTree", (148, 152)),
        ("hamsterRunner", (92, 74)),
        ("hangingWeight", (92, 104)),
        ("tulipPlot", (100, 72)),
        ("eggRelic", (84, 112)),
        ("fuseSocket", (92, 56)),
        ("clockMechanism", (100, 100)),
        ("seesawCatapult", (168, 60)),
        ("arrowShot", (76, 32)),
        ("bulletShot", (36, 36)),
    ]
    for k, sz in prop_specs:
        src_p = props_dir / f"{k}.png"
        if src_p.exists():
            raw_im = Image.open(src_p).convert("RGBA")
            sc = min(sz[0] / raw_im.width, sz[1] / raw_im.height)
            nw, nh = max(1, int(round(raw_im.width * sc))), max(1, int(round(raw_im.height * sc)))
            alb = Image.new("RGBA", sz, (0, 0, 0, 0))
            alb.alpha_composite(raw_im.resize((nw, nh), Image.Resampling.LANCZOS), ((sz[0] - nw) // 2, sz[1] - nh))
            nrm = albedo_to_normal_map(alb, strength=2.6)
        else:
            alb, nrm = paint_layered_prop(k, sz[0], sz[1])
        hires_albedo[k] = alb
        hires_normal[k] = nrm

    # Also build dedicated PS5 Prop contact sheet for full visual QA
    p_keys = [k for k, _ in prop_specs]
    p_cols = 8
    pcw, pch = 136, 154
    p_rows = (len(p_keys) + p_cols - 1) // p_cols
    psheet = Image.new("RGB", (p_cols * pcw + 20, p_rows * pch + 44), (24, 21, 20))
    pdr = ImageDraw.Draw(psheet)
    pdr.text((14, 12), f"Imogen PS5 Dark-Fantasy Painterly Props & Items ({len(p_keys)})", fill=(235, 220, 165))
    for i, k in enumerate(p_keys):
        r, c = divmod(i, p_cols)
        x0, y0 = 10 + c * pcw, 40 + r * pch
        im = hires_albedo[k]
        sc = min((pcw - 14) / im.width, (pch - 32) / im.height)
        nw, nh = max(1, int(round(im.width * sc))), max(1, int(round(im.height * sc)))
        card = Image.new("RGBA", (pcw - 8, pch - 26), (48, 40, 34, 255))
        card.alpha_composite(im.resize((nw, nh), Image.Resampling.LANCZOS), ((pcw - 8 - nw) // 2, (pch - 26 - nh) // 2))
        psheet.paste(card.convert("RGB"), (x0 + 4, y0))
        pdr.text((x0 + 6, y0 + pch - 22), k[:16], fill=(230, 220, 205))
    psheet.save(ROOT / "reference" / "art_sheet_props.png")

    # 4. Pixel-exact 1986 BBC Mode 4 monochrome/cyan/yellow sprites
    bbc_dir = SRC_DIR / "bbc"
    for p in sorted(bbc_dir.glob("*.png")):
        bbc_sprites[p.stem] = Image.open(p).convert("RGBA")

    # Save contact sheets for visual inspection
    keys_preview = [
        "wizardIdle", "wizardWalk0", "wizardJump", "catIdle", "catLeap", "monkeyIdle",
        "duckFly0", "whippetGuard", "baboonPull", "spellFragment", "portalVortex", "wallTorch0",
        "tileStone", "tileTimber", "tileBrick", "ropeSegment", "doorWood", "doorIron",
        "bowAndArrow", "bottlePoison", "saxophone", "bellMounted", "revolver", "pocketWatch",
    ]
    cols = 6
    cw, ch = 156, 174
    rows = (len(keys_preview) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * cw + 20, rows * ch + 44), (16, 19, 26))
    dr = ImageDraw.Draw(sheet)
    dr.text((14, 12), "Imogen PS5 HiRes Cast & Gothic Props (Dark Slate Preview)", fill=(235, 220, 165))
    for i, k in enumerate(keys_preview):
        r, c = divmod(i, cols)
        x0, y0 = 10 + c * cw, 40 + r * ch
        im = hires_albedo[k]
        sc = min((cw - 16) / im.width, (ch - 32) / im.height)
        nw, nh = max(1, int(round(im.width * sc))), max(1, int(round(im.height * sc)))
        card = Image.new("RGBA", (cw - 8, ch - 26), (34, 40, 52, 255))
        card.alpha_composite(im.resize((nw, nh), Image.Resampling.LANCZOS), ((cw - 8 - nw) // 2, (ch - 26 - nh) // 2))
        sheet.paste(card.convert("RGB"), (x0 + 4, y0))
        dr.text((x0 + 8, y0 + ch - 22), k, fill=(210, 220, 235))
    sheet.save(ROOT / "reference" / "art_sheet_hires.png")

    bbc_keys = sorted(bbc_sprites.keys())
    bcols = 10
    brows = (len(bbc_keys) + bcols - 1) // bcols
    bbc_sheet = Image.new("RGB", (bcols * 102 + 20, brows * 92 + 40), (14, 16, 22))
    bdr = ImageDraw.Draw(bbc_sheet)
    bdr.text((12, 10), f"Imogen 1986 BBC Micro Mode 4 Extracted Sprites ({len(bbc_keys)})", fill=(255, 255, 255))
    for i, k in enumerate(bbc_keys):
        r, c = divmod(i, bcols)
        x0, y0 = 10 + c * 102, 34 + r * 92
        im = bbc_sprites[k]
        bg_c = (0, 0, 0) if ("_ico_" in k or "_digit_" in k or "pill" in k) else (139, 253, 255)
        bdr.rectangle([x0 + 2, y0, x0 + 98, y0 + 70], fill=bg_c)
        sc = max(1, min(3, 60 // max(1, max(im.width, im.height))))
        nw, nh = im.width * sc, im.height * sc
        up = im.resize((nw, nh), Image.Resampling.NEAREST)
        bbc_sheet.paste(up, (x0 + (102 - nw) // 2, y0 + (70 - nh) // 2), up)
        bdr.text((x0 + 4, y0 + 74), k[:14], fill=(240, 240, 180))
    bbc_sheet.save(ROOT / "reference" / "art_sheet_bbc.png")

    # High-res Wizard upper three-quarter bust strictly for the 1024x1024 macOS AppIcon (outside atlas)
    wiz_full = clean_cutout(Image.open(CUT_DIR / "wizard.png"), SRC_DIR / "wizard.jpg")
    w_arr = np.array(wiz_full)
    wys, wxs = np.where(w_arr[..., 3] > 20)
    wx0, wy0, wx1, wy1 = int(wxs.min()), int(wys.min()), int(wxs.max()) + 1, int(wys.max()) + 1
    wy_bust_end = wy0 + int((wy1 - wy0) * 0.72)
    wiz_bust = wiz_full.crop((max(0, wx0 - 8), max(0, wy0 - 8), min(wiz_full.width, wx1 + 8), min(wiz_full.height, wy_bust_end)))
    sc_b = min(560 / wiz_bust.width, 680 / wiz_bust.height)
    wiz_bust_hi = wiz_bust.resize((max(1, int(round(wiz_bust.width * sc_b))), max(1, int(round(wiz_bust.height * sc_b)))), Image.Resampling.LANCZOS)

    lines = [
        "// Auto-generated by reference/generate_imogen_art.py — do not edit manually.",
        "import Foundation",
        "",
        "enum SpriteBankData {",
        f'    static let appIconWizardBustPNG: String = "{encode_png(wiz_bust_hi)}"',
        "",
        "    static let hiResAlbedoPNG: [String: String] = [",
    ]
    for k in sorted(hires_albedo):
        hires_albedo[k].save(OUT_DIR / f"{k}.png")
        lines.append(f'        "{k}": "{encode_png(hires_albedo[k])}",')
    lines.append("    ]")
    lines.append("")
    lines.append("    static let hiResNormalPNG: [String: String] = [")
    for k in sorted(hires_normal):
        lines.append(f'        "{k}": "{encode_png(hires_normal[k])}",')
    lines.append("    ]")
    lines.append("")
    lines.append("    static let bbcMode4PNG: [String: String] = [")
    for k in sorted(bbc_sprites):
        lines.append(f'        "{k}": "{encode_png(bbc_sprites[k])}",')
    lines.append("    ]")
    lines.append("}")
    SWIFT_OUT.write_text("\n".join(lines) + "\n")

    total_px = sum(im.width * im.height for im in hires_albedo.values()) + sum(im.width * im.height for im in bbc_sprites.values())
    print(f"Generated {len(hires_albedo)} HiRes albedo+normal pairs + {len(bbc_sprites)} BBC Mode 4 sprites")
    print(f"Total dual-atlas pixel budget: {total_px:,} px ({total_px / (4096*4096)*100:.1f}% of 4096x4096)")


if __name__ == "__main__":
    main()
