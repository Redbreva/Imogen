#!/usr/bin/env python3
"""Extracts, cleans, and normalizes 9 HiRes Cat keyframes from the uploaded video."""

from pathlib import Path
import cv2
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

VIDEO_PATH = "/Users/mark/.gemini/antigravity/brain/1b87d3e9-6f25-4542-b98c-cfbca0dc08d8/.user_uploaded/media_1796165884272_6caf35fa.mp4"
RAW_DIR = Path("/tmp/cat_raw")
MAT_DIR = Path("/tmp/cat_matted")
OUT_DIR = Path("/Users/mark/Documents/Programming Projects/Games/Imogen/reference/art_source/cat")
QA_PATH = Path("/tmp/cat_vid_frames/cat_cutouts_qa.png")

FRAME_SPEC = {
    "catIdle": 6,
    "catRun0": 46,
    "catRun1": 50,
    "catRun2": 56,
    "catRun3": 58,
    "catRun4": 62,
    "catRun5": 64,
    "catRun6": 68,
    "catRun7": 70,
    "catLeap": 98,
    "catFall": 104,
    "catSit": 186,
    "catRest": 226,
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


def keep_largest_component(arr: np.ndarray, alpha_thresh: int = 30) -> np.ndarray:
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


def defringe_white_studio_edges(arr: np.ndarray) -> np.ndarray:
    """Eliminate bright white/beige studio halo from the jet-black fur silhouette."""
    out = arr.astype(np.float32)
    a = out[:, :, 3] / 255.0
    rgb = out[:, :, :3]
    lum = 0.299 * rgb[:, :, 0] + 0.587 * rgb[:, :, 1] + 0.114 * rgb[:, :, 2]

    # Zero out faint background spill
    out[out[:, :, 3] < 24, 3] = 0

    # Decontaminate semi-transparent perimeter against white/beige studio floor & wall (~224, 221, 213)
    edge = (out[:, :, 3] >= 24) & (out[:, :, 3] < 238)
    if edge.any():
        bg = np.array([224.0, 221.0, 213.0], dtype=np.float32)
        ae = np.maximum(0.32, a[edge])[:, None]
        recovered = (rgb[edge] - (1.0 - ae) * bg) / ae
        out[edge, :3] = np.clip(recovered, 0, 255)
        # Drop neutral pale edge pixels that are clearly unremoved background spill
        neutral_edge = edge & (lum > 130.0) & (out[:, :, 3] < 195.0)
        out[neutral_edge, 3] = 0

    return np.clip(out, 0, 255).astype(np.uint8)


def clean_ground_shadow(arr: np.ndarray) -> np.ndarray:
    """Trim soft floor shadow below the paw baseline on grounded frames."""
    ys = np.where(arr[:, :, 3] > 130)[0]
    if len(ys) == 0:
        return arr
    solid_bottom = int(ys.max())
    out = arr.copy()
    if solid_bottom + 2 < out.shape[0]:
        out[solid_bottom + 2 :, :, 3] = 0
    return out


def tight_crop(arr: np.ndarray) -> np.ndarray:
    ys, xs = np.where(arr[:, :, 3] > 20)
    if len(xs) == 0:
        return arr
    return arr[ys.min() : ys.max() + 1, xs.min() : xs.max() + 1]


def fit_on_canvas(arr: np.ndarray, cw: int, ch: int, scale: float, align: str) -> Image.Image:
    im = Image.fromarray(arr, mode="RGBA")
    nw = max(1, min(cw - 4, int(round(im.width * scale))))
    nh = max(1, min(ch - 4, int(round(im.height * scale))))
    s = min(nw / im.width, nh / im.height)
    nw = max(1, int(round(im.width * s)))
    nh = max(1, int(round(im.height * s)))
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
    cw, ch = 195, 145
    rows = (len(names) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * cw + 16, rows * 2 * ch + 40), (20, 22, 26))
    dr = ImageDraw.Draw(sheet)
    dr.text((12, 10), "Extracted Cat Frames (Dungeon Stone & Magenta QA)", fill=(255, 240, 150))

    for i, name in enumerate(names):
        im = sprites[name]
        r, c = divmod(i, cols)
        x0 = 8 + c * cw
        for pass_idx, bg_col in enumerate([(82, 65, 45), (220, 40, 190)]):
            y0 = 36 + (r * 2 + pass_idx) * ch
            card = Image.new("RGBA", (cw - 8, ch - 26), (*bg_col, 255))
            sc = min((cw - 20) / im.width, (ch - 32) / im.height)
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
        arr = keep_largest_component(arr, alpha_thresh=30)
        if name not in ("catLeap", "catFall"):
            arr = clean_ground_shadow(arr)
        arr = defringe_white_studio_edges(arr)
        arr = keep_largest_component(arr, alpha_thresh=30)
        cleaned[name] = tight_crop(arr)

    max_w = max(cleaned[n].shape[1] for n in FRAME_SPEC)
    max_h = max(cleaned[n].shape[0] for n in FRAME_SPEC)
    uniform_scale = min(162.0 / max_w, 104.0 / max_h)

    final_sprites: dict[str, Image.Image] = {}
    for n in FRAME_SPEC:
        align = "center" if n in ("catLeap", "catFall") else "ground"
        final_sprites[n] = fit_on_canvas(cleaned[n], 168, 110, uniform_scale, align=align)
        final_sprites[n].save(OUT_DIR / f"{n}.png")

    build_qa_sheet(final_sprites)
    print(f"Saved {len(final_sprites)} normalized Cat cutouts -> {OUT_DIR}")


if __name__ == "__main__":
    import sys
    mode = sys.argv[1] if len(sys.argv) > 1 else "all"
    if mode in ("extract", "all"):
        extract_raw_frames()
    if mode in ("process", "all"):
        process_all()
