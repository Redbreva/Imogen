#!/usr/bin/env python3
"""
High-detail 4x-supersampled 2.5D PBR + painterly shader renderer for Imogen PS5-2027 props,
items, obstacles, and portals (used for assets not already occupied by bespoke AI studio PNGs).
Never overwrites existing studio cutouts in reference/art_source/props/.
"""

from __future__ import annotations

import math
from pathlib import Path
import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy.ndimage import distance_transform_edt, gaussian_filter

PROPS_DIR = Path("/Users/mark/Documents/Programming Projects/Games/Imogen/reference/art_source/props")
PROPS_DIR.mkdir(parents=True, exist_ok=True)


def fbm(h: int, w: int, seed: int = 1, octaves: int = 4, base_freq: int = 6) -> np.ndarray:
    rng = np.random.default_rng(seed)
    acc = np.zeros((h, w), dtype=np.float32)
    amp = 0.5
    freq = base_freq
    for _ in range(octaves):
        g = rng.uniform(-1.0, 1.0, size=(max(2, freq), max(2, freq))).astype(np.float32)
        acc += amp * cv2.resize(g, (w, h), interpolation=cv2.INTER_CUBIC)
        amp *= 0.5
        freq = min(max(w, h), freq * 2)
    return np.clip(acc * 0.5 + 0.5, 0.0, 1.0)


def shade_pbr(
    albedo: np.ndarray,
    height: np.ndarray,
    alpha: np.ndarray,
    metallic: np.ndarray | float = 0.2,
    roughness: np.ndarray | float = 0.45,
    emissive: np.ndarray | None = None,
    strength: float = 2.8,
) -> Image.Image:
    """
    Studio 3-point + warm rim PBR shading baked cleanly into 2.5D painterly RGBA,
    while SpriteBank also generates a clean tangent-space normal map for dynamic scene lights.
    """
    h_f = gaussian_filter(height.astype(np.float32), sigma=0.6)
    gy, gx = np.gradient(h_f)
    nx, ny, nz = -gx * strength, -gy * strength, np.ones_like(h_f)
    inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-8)
    N = np.dstack([nx * inv, ny * inv, nz * inv])

    def norm3(v):
        v = np.array(v, dtype=np.float32)
        return v / (np.linalg.norm(v) + 1e-8)

    L1 = norm3((-0.45, -0.75, 0.55))   # Top-left warm studio key
    C1 = np.array([1.15, 1.08, 0.96], dtype=np.float32)
    L2 = norm3((0.65, 0.25, 0.48))    # Warm amber bounce fill
    C2 = np.array([0.42, 0.34, 0.26], dtype=np.float32)
    V = norm3((0.0, 0.0, 1.0))

    ndotl1 = np.clip(np.sum(N * L1, axis=2), 0.0, 1.0)
    ndotl2 = np.clip(np.sum(N * L2, axis=2), 0.0, 1.0)
    wrap1 = np.clip((np.sum(N * L1, axis=2) + 0.35) / 1.35, 0.0, 1.0)

    # Crevice ambient occlusion from heightfield concavity
    blur_h = gaussian_filter(h_f, sigma=4.0)
    ao = np.clip(1.0 - np.maximum(0.0, blur_h - h_f) * 1.4, 0.42, 1.0)

    H1 = norm3(L1 + V)
    ndoth1 = np.clip(np.sum(N * H1, axis=2), 0.0, 1.0)
    r_arr = np.clip(roughness, 0.08, 0.95)
    shininess = 8.0 / (r_arr * r_arr + 0.02)
    spec = (ndoth1 ** np.clip(shininess, 6.0, 96.0)) * (0.35 + 0.85 * metallic) * (1.0 - 0.5 * r_arr)

    rim = np.power(1.0 - np.clip(N[..., 2], 0.0, 1.0), 2.4) * 0.45

    amb = np.array([0.32, 0.31, 0.33], dtype=np.float32)
    diffuse = (amb + C1 * (wrap1 * 0.78)[..., None] + C2 * ndotl2[..., None]) * ao[..., None]

    # Metals tint specular toward albedo; non-metals use crisp neutral-warm specular
    spec_col = (albedo * metallic[..., None] if isinstance(metallic, np.ndarray) else albedo * metallic) + \
               (1.0 - metallic)[..., None] * 255.0 if isinstance(metallic, np.ndarray) else (
                   albedo * metallic + (1.0 - metallic) * 255.0
               )
    lit = albedo.astype(np.float32) * diffuse + spec[..., None] * spec_col * 0.55 + albedo * rim[..., None] * np.array([0.95, 0.88, 0.72])
    if emissive is not None:
        lit += emissive.astype(np.float32)

    # Crisp dark silhouette outline contrast (painterly ink contour)
    edge = np.clip(distance_transform_edt(alpha > 60), 0.0, 3.0)
    contour = np.where((edge > 0) & (edge < 1.5), 0.62, 1.0)
    lit *= contour[..., None]

    a_u8 = np.clip(alpha, 0, 255).astype(np.uint8)
    rgb_u8 = np.clip(lit, 0, 255).astype(np.uint8)
    rgb_u8[a_u8 < 8] = 0
    return Image.fromarray(np.dstack([rgb_u8, a_u8]), mode="RGBA")


def save_supersampled(name: str, im_hi: Image.Image, target_w: int, target_h: int):
    out_p = PROPS_DIR / f"{name}.png"
    res = im_hi.resize((target_w, target_h), Image.Resampling.LANCZOS)
    res.save(out_p)


def new_buffers(W: int, H: int):
    albedo = np.zeros((H, W, 3), dtype=np.float32)
    height = np.zeros((H, W), dtype=np.float32)
    alpha = np.zeros((H, W), dtype=np.float32)
    metal = np.zeros((H, W), dtype=np.float32)
    rough = np.full((H, W), 0.5, dtype=np.float32)
    emissive = np.zeros((H, W, 3), dtype=np.float32)
    return albedo, height, alpha, metal, rough, emissive


def wood_texture(H: int, W: int, seed: int, tint=(118, 76, 44)) -> tuple[np.ndarray, np.ndarray]:
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    n1 = fbm(H, W, seed=seed, octaves=4)
    n2 = fbm(H, W, seed=seed + 31, octaves=3, base_freq=14)
    grain = 0.5 + 0.5 * np.sin(yy * 0.24 + n1 * 8.5 + xx * 0.025)
    t = np.array(tint, dtype=np.float32)
    col = t * (0.58 + 0.42 * grain[..., None]) * (0.85 + 0.30 * n2[..., None])
    h = 0.12 * grain + 0.08 * n2
    return col, h


def iron_texture(H: int, W: int, seed: int, tint=(88, 94, 106)) -> tuple[np.ndarray, np.ndarray]:
    n1 = fbm(H, W, seed=seed, octaves=4, base_freq=10)
    n2 = fbm(H, W, seed=seed + 53, octaves=3, base_freq=22)
    hammer = np.sin(n1 * 18.0) * 0.5 + 0.5
    col = np.array(tint, dtype=np.float32) * (0.72 + 0.34 * n1[..., None]) * (0.9 + 0.16 * n2[..., None])
    h = 0.14 * hammer + 0.08 * n2
    return col, h


def brass_texture(H: int, W: int, seed: int) -> tuple[np.ndarray, np.ndarray]:
    return iron_texture(H, W, seed=seed, tint=(212, 168, 72))


def mask_from_pil(size: tuple[int, int], draw_fn) -> np.ndarray:
    m = Image.new("L", size, 0)
    draw_fn(ImageDraw.Draw(m))
    arr = np.array(m, dtype=np.float32)
    # Anti-aliased soft edge + rounded 3D pillow height from distance transform
    edt = distance_transform_edt(arr > 128).astype(np.float32)
    return arr, edt


def render_mask_layer(albedo, height, alpha, metal, rough, m_arr, edt, tex_rgb, tex_h, base_h=0.6, ridge=14.0, mtl=0.1, rgh=0.45):
    sel = m_arr > 8
    albedo[sel] = np.clip(tex_rgb[sel], 0, 255)
    dome = np.tanh(edt / max(1.0, ridge)) * base_h
    height[sel] = np.maximum(height[sel], dome[sel] + tex_h[sel])
    alpha[sel] = np.maximum(alpha[sel], m_arr[sel])
    metal[sel] = mtl
    rough[sel] = rgh


# ---------------------------------------------------------------------------
# Individual Bespoke Painterly Dark-Fantasy Props
# ---------------------------------------------------------------------------

def make_portal_vortex(W=320, H=384):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    n1 = fbm(H, W, seed=401, octaves=4)
    n2 = fbm(H, W, seed=402, octaves=3, base_freq=14)

    # Outer carved gothic stone arch mask (pillared sides + pointed gothic arch)
    outer_m, outer_edt = mask_from_pil((W, H), lambda d: (
        d.pieslice([26, 20, W - 26, 290], 180, 360, fill=255),
        d.rectangle([26, 155, W - 26, H - 14], fill=255),
        d.rectangle([16, H - 40, W - 16, H - 8], fill=255),
    ))
    inner_m, inner_edt = mask_from_pil((W, H), lambda d: (
        d.pieslice([76, 72, W - 76, 296], 180, 360, fill=255),
        d.rectangle([76, 184, W - 76, H - 16], fill=255),
    ))
    stone_m = np.clip(outer_m - inner_m, 0, 255)
    stone_edt = distance_transform_edt(stone_m > 128).astype(np.float32)

    # Radial arch joints & mortar courses
    cx, cy_arch = W * 0.5, 184.0
    ang = np.arctan2(yy - cy_arch, xx - cx)
    rad = np.hypot(xx - cx, yy - cy_arch)
    joint_arch = np.abs(np.sin(ang * 7.0)) < 0.06
    joint_horiz = (np.abs((yy - 184) % 44) < 2.5) & (yy > 184)
    mortar = ((yy <= 184) & joint_arch) | ((yy > 184) & joint_horiz)
    moss = np.clip(1.0 - (yy - 160) / 140.0, 0.0, 1.0) * (n1 > 0.56) * 0.45
    stone_rgb = (np.array([108, 102, 98], dtype=np.float32) * (0.62 + 0.52 * n1[..., None]) * (0.85 + 0.25 * n2[..., None]))
    stone_rgb[mortar] *= 0.45
    stone_rgb = stone_rgb * (1.0 - moss[..., None]) + np.array([56, 84, 52]) * moss[..., None]
    stone_h = np.tanh(stone_edt / 18.0) * 1.1 + 0.14 * n1 - mortar.astype(np.float32) * 0.28

    render_mask_layer(albedo, height, alpha, metal, rough, stone_m, stone_edt, stone_rgb, 0.14 * n1, base_h=1.1, ridge=18.0, mtl=0.06, rgh=0.72)
    height[stone_m > 8] = stone_h[stone_m > 8]

    #Glowing etched arcane runes embedded in the stone arch ring!
    rune_ring = (rad > 106) & (rad < 126) & (stone_m > 128) & (np.sin(ang * 14.0) > 0.72)
    emissive[rune_ring] = np.array([50, 220, 255], dtype=np.float32)
    albedo[rune_ring] = np.array([130, 245, 255], dtype=np.float32)

    # Interior luminous swirling arcane vortex
    v_sel = inner_m > 128
    theta = np.arctan2(yy - (H * 0.56), xx - cx)
    dist_c = np.hypot((xx - cx) / 76.0, (yy - H * 0.56) / 118.0)
    swirl = 0.5 + 0.5 * np.sin(theta * 3.0 + dist_c * 9.0 + n1 * 4.5)
    core = np.exp(-dist_c * dist_c * 2.1)
    vortex_col = (
        np.array([18, 62, 118], dtype=np.float32) * (1.0 - swirl[..., None] * 0.4)
        + np.array([42, 205, 242], dtype=np.float32) * (swirl * 0.85)[..., None]
        + np.array([195, 252, 255], dtype=np.float32) * (core * 1.15)[..., None]
    )
    albedo[v_sel] = np.clip(vortex_col[v_sel], 0, 255)
    alpha[v_sel] = 255.0
    height[v_sel] = 0.25 + 0.15 * swirl[v_sel]
    emissive[v_sel] = np.clip(vortex_col[v_sel] * 0.42, 0, 180)
    return shade_pbr(albedo, height, alpha, metal, rough, emissive=emissive, strength=2.6)


def make_wall_torch(W=160, H=280):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    itex, ih = iron_texture(H, W, seed=412, tint=(74, 78, 88))
    btex, bh = brass_texture(H, W, seed=413)

    # Wrought-iron sconce bracket, shaft, flame cage bars
    iron_m, iron_edt = mask_from_pil((W, H), lambda d: (
        d.polygon([(70, 128), (90, 128), (85, 256), (75, 256)], fill=255),
        d.polygon([(50, 124), (110, 124), (96, 154), (64, 154)], fill=255),
        d.rectangle([48, 114, 112, 128], fill=255),
        d.rectangle([58, 196, 102, 210], fill=255),
        d.ellipse([68, 248, 92, 270], fill=255),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, iron_m, iron_edt, itex, ih, base_h=0.8, ridge=10.0, mtl=0.82, rgh=0.38)
    brass_m, brass_edt = mask_from_pil((W, H), lambda d: d.rectangle([54, 118, 106, 126], fill=255))
    render_mask_layer(albedo, height, alpha, metal, rough, brass_m, brass_edt, btex, bh, base_h=0.95, ridge=5.0, mtl=0.9, rgh=0.25)

    # Organic swirling multi-layer flame
    n_fl = fbm(H, W, seed=99, octaves=3)
    dx = (xx - 80.0 + (n_fl - 0.5) * 18.0) / 28.0
    dy = (118.0 - yy) / 86.0
    shape = np.hypot(dx * (0.75 + 0.9 * np.clip(dy, 0, 1)), (dy - 0.36) * 1.15)
    f_mask = np.clip((0.55 - shape) * 4.5, 0.0, 1.0) * (yy < 122)
    f_core = np.clip((0.30 - shape) * 5.0, 0.0, 1.0)
    f_rgb = (
        np.array([255, 110, 22], dtype=np.float32) * f_mask[..., None]
        + np.array([255, 232, 130], dtype=np.float32) * f_core[..., None]
    )
    sel_f = f_mask > 0.05
    albedo[sel_f] = np.clip(f_rgb[sel_f], 0, 255)
    emissive[sel_f] = np.clip(f_rgb[sel_f] * 0.85, 0, 240)
    alpha[sel_f] = np.maximum(alpha[sel_f], f_mask[sel_f] * 255.0)
    return shade_pbr(albedo, height, alpha, metal, rough, emissive=emissive, strength=2.4)


def make_baby_cradle(W=240, H=240):
    """Dark-fantasy carved oak nursery cradle with peacefully swaddled cherub & gilded rattle (NOT a geometric egg!)"""
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    wtex, wh = wood_texture(H, W, seed=501, tint=(104, 68, 42))
    linen_n = fbm(H, W, seed=502, octaves=4)
    linen_rgb = np.array([224, 214, 196], dtype=np.float32) * (0.78 + 0.28 * linen_n[..., None])
    itex, ih = iron_texture(H, W, seed=503, tint=(68, 72, 82))

    # Rocker runners + carved wooden bassinet tub + hood
    hood_m, hood_edt = mask_from_pil((W, H), lambda d: (
        d.pieslice([28, 34, 152, 178], 90, 270, fill=255),
        d.rectangle([80, 34, 136, 178], fill=255),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, hood_m, hood_edt, wtex * 0.82, wh, base_h=0.75, ridge=16.0, mtl=0.05, rgh=0.65)

    # Swaddled linen bundle & sleeping cherub cheek silhouette inside cradle
    cloth_m, cloth_edt = mask_from_pil((W, H), lambda d: (
        d.ellipse([88, 72, 202, 148], fill=255),
        d.ellipse([104, 52, 154, 102], fill=255),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, cloth_m, cloth_edt, linen_rgb, 0.08 * linen_n, base_h=0.92, ridge=18.0, mtl=0.0, rgh=0.8)

    # Warm peach cheek highlight on face
    face_m, face_edt = mask_from_pil((W, H), lambda d: d.ellipse([112, 60, 146, 94], fill=255))
    skin = np.array([218, 172, 148], dtype=np.float32) * (0.88 + 0.16 * linen_n[..., None])
    render_mask_layer(albedo, height, alpha, metal, rough, face_m, face_edt, skin, 0.05 * linen_n, base_h=1.05, ridge=12.0, mtl=0.0, rgh=0.65)

    # Front carved oak side rails & rockers
    body_m, body_edt = mask_from_pil((W, H), lambda d: (
        d.polygon([(38, 122), (208, 122), (190, 184), (54, 184)], fill=255),
        d.arc([24, 168, 216, 224], 8, 172, fill=255, width=18),
        d.rectangle([58, 176, 76, 206], fill=255),
        d.rectangle([164, 176, 182, 206], fill=255),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, body_m, body_edt, wtex, wh, base_h=1.18, ridge=14.0, mtl=0.08, rgh=0.58)

    # Wrought-iron straps & gold crest on cradle side
    strap_m, strap_edt = mask_from_pil((W, H), lambda d: (
        d.rectangle([66, 126, 78, 182], fill=255),
        d.rectangle([166, 126, 178, 182], fill=255),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, strap_m, strap_edt, itex, ih, base_h=1.28, ridge=4.0, mtl=0.85, rgh=0.35)
    return shade_pbr(albedo, height, alpha, metal, rough, strength=2.8)


def make_bow_and_arrow(W=224, H=224):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    wtex, wh = wood_texture(H, W, seed=510, tint=(124, 76, 38))
    itex, ih = iron_texture(H, W, seed=511, tint=(155, 168, 182))
    btex, bh = brass_texture(H, W, seed=512)

    # String
    str_m, str_edt = mask_from_pil((W, H), lambda d: (
        d.line([(96, 24), (56, 112), (96, 200)], fill=255, width=4)
    ))
    str_col = np.full((H, W, 3), 215.0, dtype=np.float32)
    render_mask_layer(albedo, height, alpha, metal, rough, str_m, str_edt, str_col, np.zeros_like(wh), base_h=0.35, ridge=2.0, mtl=0.0, rgh=0.8)

    # Yew recurve limbs + leather wrap
    bow_m, bow_edt = mask_from_pil((W, H), lambda d: (
        d.arc([44, 16, 164, 208], 278, 82, fill=255, width=16),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, bow_m, bow_edt, wtex, wh, base_h=0.85, ridge=8.0, mtl=0.05, rgh=0.5)
    grip_m, grip_edt = mask_from_pil((W, H), lambda d: d.rectangle([144, 92, 168, 132], fill=255))
    ltex, lh = wood_texture(H, W, seed=513, tint=(74, 42, 26))
    render_mask_layer(albedo, height, alpha, metal, rough, grip_m, grip_edt, ltex, lh, base_h=0.95, ridge=6.0, mtl=0.05, rgh=0.72)

    # Nocked Ash Arrow + crimson fletching + forged broadhead
    shaft_m, shaft_edt = mask_from_pil((W, H), lambda d: d.rectangle([50, 108, 188, 116], fill=255))
    render_mask_layer(albedo, height, alpha, metal, rough, shaft_m, shaft_edt, wtex * 1.15, wh, base_h=1.05, ridge=4.0, mtl=0.05, rgh=0.45)

    fletch_m, fletch_edt = mask_from_pil((W, H), lambda d: (
        d.polygon([(38, 96), (72, 108), (58, 112)], fill=255),
        d.polygon([(38, 128), (72, 116), (58, 112)], fill=255),
    ))
    f_col = np.array([168, 42, 38], dtype=np.float32) * (0.85 + 0.25 * fbm(H, W, seed=514)[..., None])
    render_mask_layer(albedo, height, alpha, metal, rough, fletch_m, fletch_edt, f_col, wh * 0.5, base_h=1.08, ridge=4.0, mtl=0.0, rgh=0.7)

    head_m, head_edt = mask_from_pil((W, H), lambda d: d.polygon([(176, 98), (214, 112), (176, 126), (184, 112)], fill=255))
    render_mask_layer(albedo, height, alpha, metal, rough, head_m, head_edt, itex, ih, base_h=1.20, ridge=7.0, mtl=0.92, rgh=0.22)
    return shade_pbr(albedo, height, alpha, metal, rough, strength=2.8)


def make_arrow_shot(W=160, H=64):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    wtex, wh = wood_texture(H, W, seed=515, tint=(142, 98, 56))
    itex, ih = iron_texture(H, W, seed=516, tint=(178, 192, 206))
    shaft_m, shaft_edt = mask_from_pil((W, H), lambda d: d.rectangle([20, 29, 130, 35], fill=255))
    render_mask_layer(albedo, height, alpha, metal, rough, shaft_m, shaft_edt, wtex, wh, base_h=0.7, ridge=3.0)
    fletch_m, fletch_edt = mask_from_pil((W, H), lambda d: (
        d.polygon([(6, 18), (38, 29), (26, 32)], fill=255),
        d.polygon([(6, 46), (38, 35), (26, 32)], fill=255),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, fletch_m, fletch_edt, np.full((H, W, 3), [182.0, 44.0, 38.0]), wh, base_h=0.75, ridge=3.0)
    head_m, head_edt = mask_from_pil((W, H), lambda d: d.polygon([(122, 21), (156, 32), (122, 43), (129, 32)], fill=255))
    render_mask_layer(albedo, height, alpha, metal, rough, head_m, head_edt, itex, ih, base_h=0.95, ridge=5.0, mtl=0.92, rgh=0.22)
    return shade_pbr(albedo, height, alpha, metal, rough, strength=2.6)


def make_axe(W=224, H=224):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    wtex, wh = wood_texture(H, W, seed=520, tint=(112, 74, 42))
    itex, ih = iron_texture(H, W, seed=521, tint=(154, 166, 182))
    btex, bh = brass_texture(H, W, seed=522)
    haft_m, haft_edt = mask_from_pil((W, H), lambda d: d.line([(38, 196), (176, 46)], fill=255, width=16))
    render_mask_layer(albedo, height, alpha, metal, rough, haft_m, haft_edt, wtex, wh, base_h=0.75, ridge=8.0, mtl=0.05, rgh=0.55)
    # Bearded medieval axe head + riveted socket
    blade_m, blade_edt = mask_from_pil((W, H), lambda d: (
        d.pieslice([104, 18, 206, 128], 310, 75, fill=255),
        d.polygon([(128, 62), (174, 34), (192, 92), (144, 134), (124, 92)], fill=255),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, blade_m, blade_edt, itex, ih, base_h=1.22, ridge=14.0, mtl=0.92, rgh=0.22)
    col_m, col_edt = mask_from_pil((W, H), lambda d: d.ellipse([130, 60, 154, 84], fill=255))
    render_mask_layer(albedo, height, alpha, metal, rough, col_m, col_edt, btex, bh, base_h=1.32, ridge=5.0, mtl=0.90, rgh=0.26)
    return shade_pbr(albedo, height, alpha, metal, rough, strength=3.4)


def make_whip(W=224, H=224):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    ltex, lh = wood_texture(H, W, seed=530, tint=(98, 56, 30))
    btex, bh = brass_texture(H, W, seed=531)
    # Tightly coiled braided leather loop + dynamic lash + turned handle
    coil_m, coil_edt = mask_from_pil((W, H), lambda d: (
        d.arc([36, 46, 178, 178], 20, 325, fill=255, width=16),
        d.arc([54, 62, 162, 162], 45, 340, fill=255, width=13),
        d.line([(164, 134), (198, 184)], fill=255, width=11),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, coil_m, coil_edt, ltex, lh, base_h=0.9, ridge=7.0, mtl=0.05, rgh=0.55)
    hdl_m, hdl_edt = mask_from_pil((W, H), lambda d: d.line([(42, 168), (82, 198)], fill=255, width=18))
    render_mask_layer(albedo, height, alpha, metal, rough, hdl_m, hdl_edt, btex, bh, base_h=1.08, ridge=7.0, mtl=0.85, rgh=0.30)
    return shade_pbr(albedo, height, alpha, metal, rough, strength=2.8)


def make_revolver(W=224, H=196):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    stex, sh = iron_texture(H, W, seed=540, tint=(124, 134, 148))
    btex, bh = brass_texture(H, W, seed=541)
    wtex, wh = wood_texture(H, W, seed=542, tint=(98, 54, 28))
    barrel_m, barrel_edt = mask_from_pil((W, H), lambda d: (
        d.rectangle([72, 50, 206, 72], fill=255),
        d.polygon([(192, 42), (204, 50), (192, 50)], fill=255),
        d.rectangle([64, 48, 126, 98], fill=255),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, barrel_m, barrel_edt, stex, sh, base_h=1.0, ridge=11.0, mtl=0.92, rgh=0.28)
    cyl_m, cyl_edt = mask_from_pil((W, H), lambda d: (
        d.rectangle([74, 58, 114, 92], fill=255),
        d.arc([78, 92, 114, 122], 0, 180, fill=255, width=6),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, cyl_m, cyl_edt, btex, bh, base_h=1.18, ridge=10.0, mtl=0.90, rgh=0.26)
    grip_m, grip_edt = mask_from_pil((W, H), lambda d: (
        d.polygon([(46, 86), (76, 86), (56, 168), (22, 162)], fill=255)
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, grip_m, grip_edt, wtex, wh, base_h=0.92, ridge=10.0, mtl=0.05, rgh=0.52)
    return shade_pbr(albedo, height, alpha, metal, rough, strength=2.9)


def make_saxophone(W=224, H=256):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    btex, bh = brass_texture(H, W, seed=550)
    horn_m, horn_edt = mask_from_pil((W, H), lambda d: (
        d.line([(54, 24), (86, 48), (104, 174)], fill=255, width=22),
        d.arc([94, 134, 172, 224], 0, 180, fill=255, width=26),
        d.polygon([(142, 186), (174, 118), (206, 122), (172, 194)], fill=255),
        d.ellipse([156, 102, 210, 132], fill=255),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, horn_m, horn_edt, btex, bh, base_h=1.05, ridge=12.0, mtl=0.92, rgh=0.22)
    # Pearl key buttons along body
    keys_m, keys_edt = mask_from_pil((W, H), lambda d: (
        [d.ellipse([86 + k*3, 76 + k*18, 96 + k*3, 86 + k*18], fill=255) for k in range(5)]
    ))
    p_col = np.full((H, W, 3), 240.0, dtype=np.float32)
    render_mask_layer(albedo, height, alpha, metal, rough, keys_m, keys_edt, p_col, bh * 0.2, base_h=1.22, ridge=4.0, mtl=0.1, rgh=0.18)
    return shade_pbr(albedo, height, alpha, metal, rough, strength=2.8)


def make_frog(W=200, H=176):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    n1 = fbm(H, W, seed=560, octaves=4)
    skin = np.array([58, 126, 54], dtype=np.float32) * (0.65 + 0.65 * n1[..., None])
    belly = np.array([154, 168, 94], dtype=np.float32) * (0.85 + 0.25 * n1[..., None])
    toad_m, toad_edt = mask_from_pil((W, H), lambda d: (
        d.ellipse([36, 46, 158, 138], fill=255),
        d.ellipse([120, 32, 174, 96], fill=255),
        d.ellipse([24, 96, 94, 148], fill=255),
        d.rectangle([130, 114, 150, 152], fill=255),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, toad_m, toad_edt, skin, 0.22 * (n1 > 0.65), base_h=1.05, ridge=18.0, mtl=0.05, rgh=0.32)
    bel_m, _ = mask_from_pil((W, H), lambda d: d.ellipse([80, 96, 152, 134], fill=255))
    albedo[bel_m > 128] = belly[bel_m > 128]
    eye_m, eye_edt = mask_from_pil((W, H), lambda d: d.ellipse([134, 34, 156, 56], fill=255))
    render_mask_layer(albedo, height, alpha, metal, rough, eye_m, eye_edt, np.full((H, W, 3), [225.0, 168.0, 42.0]), np.zeros_like(n1), base_h=1.22, ridge=6.0, mtl=0.2, rgh=0.15)
    pup_m, _ = mask_from_pil((W, H), lambda d: d.ellipse([141, 41, 151, 51], fill=255))
    albedo[pup_m > 128] = 18.0
    return shade_pbr(albedo, height, alpha, metal, rough, strength=2.6)


def make_metal_ring(W=176, H=176):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    itex, ih = iron_texture(H, W, seed=570, tint=(148, 156, 168))
    r = np.hypot(xx - W * 0.5, yy - H * 0.5)
    d_torus = 22.0 - np.abs(r - 52.0)
    mask = np.clip(d_torus * 18.0, 0, 255)
    edt = np.maximum(0.0, d_torus)
    render_mask_layer(albedo, height, alpha, metal, rough, mask, edt, itex, ih, base_h=1.1, ridge=12.0, mtl=0.92, rgh=0.28)
    return shade_pbr(albedo, height, alpha, metal, rough, strength=3.0)


def make_bell_mounted(W=224, H=256):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    btex, bh = brass_texture(H, W, seed=580)
    itex, ih = iron_texture(H, W, seed=581, tint=(74, 78, 88))
    yoke_m, yoke_edt = mask_from_pil((W, H), lambda d: (
        d.rectangle([52, 20, 172, 46], fill=255),
        d.rectangle([102, 8, 122, 46], fill=255),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, yoke_m, yoke_edt, itex, ih, base_h=0.8, ridge=10.0, mtl=0.85, rgh=0.40)
    bell_m, bell_edt = mask_from_pil((W, H), lambda d: (
        d.pieslice([62, 42, 162, 134], 180, 360, fill=255),
        d.polygon([(62, 88), (162, 88), (186, 198), (38, 198)], fill=255),
        d.rectangle([34, 186, 190, 204], fill=255),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, bell_m, bell_edt, btex, bh, base_h=1.25, ridge=22.0, mtl=0.90, rgh=0.25)
    clap_m, clap_edt = mask_from_pil((W, H), lambda d: d.ellipse([96, 198, 128, 232], fill=255))
    render_mask_layer(albedo, height, alpha, metal, rough, clap_m, clap_edt, itex, ih, base_h=1.0, ridge=10.0, mtl=0.88, rgh=0.32)
    return shade_pbr(albedo, height, alpha, metal, rough, strength=2.9)


def make_bell_hammer(W=200, H=200):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    wtex, wh = wood_texture(H, W, seed=582, tint=(118, 72, 40))
    btex, bh = brass_texture(H, W, seed=583)
    hdl_m, hdl_edt = mask_from_pil((W, H), lambda d: d.line([(36, 168), (144, 58)], fill=255, width=16))
    render_mask_layer(albedo, height, alpha, metal, rough, hdl_m, hdl_edt, wtex, wh, base_h=0.8, ridge=7.0, mtl=0.05, rgh=0.52)
    head_m, head_edt = mask_from_pil((W, H), lambda d: (
        d.polygon([(112, 34), (142, 16), (184, 58), (154, 76)], fill=255)
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, head_m, head_edt, btex, bh, base_h=1.18, ridge=14.0, mtl=0.90, rgh=0.25)
    return shade_pbr(albedo, height, alpha, metal, rough, strength=2.8)


def make_apple(W=180, H=180):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    n1 = fbm(H, W, seed=590, octaves=4)
    apple_col = np.array([178, 32, 34], dtype=np.float32) * (0.72 + 0.45 * n1[..., None])
    gold_blush = np.array([218, 148, 52], dtype=np.float32)
    m_ap, edt_ap = mask_from_pil((W, H), lambda d: (
        d.ellipse([32, 46, 114, 152], fill=255),
        d.ellipse([66, 46, 148, 152], fill=255),
    ))
    mixed = apple_col * (1.0 - 0.35 * (n1 > 0.6)[..., None]) + gold_blush * (0.35 * (n1 > 0.6)[..., None])
    render_mask_layer(albedo, height, alpha, metal, rough, m_ap, edt_ap, mixed, 0.08 * n1, base_h=1.2, ridge=22.0, mtl=0.05, rgh=0.28)
    stem_m, stem_edt = mask_from_pil((W, H), lambda d: d.line([(88, 52), (96, 22)], fill=255, width=8))
    render_mask_layer(albedo, height, alpha, metal, rough, stem_m, stem_edt, np.full((H, W, 3), [96.0, 62.0, 32.0]), n1 * 0.1, base_h=1.25, ridge=4.0)
    leaf_m, leaf_edt = mask_from_pil((W, H), lambda d: d.polygon([(94, 34), (138, 18), (144, 46), (112, 54)], fill=255))
    render_mask_layer(albedo, height, alpha, metal, rough, leaf_m, leaf_edt, np.full((H, W, 3), [66.0, 128.0, 48.0]) * (0.85 + 0.3 * n1[..., None]), n1 * 0.1, base_h=1.28, ridge=6.0, rgh=0.4)
    return shade_pbr(albedo, height, alpha, metal, rough, strength=2.6)


def make_banana(W=200, H=168):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    n1 = fbm(H, W, seed=600, octaves=4)
    btex = np.array([228, 188, 54], dtype=np.float32) * (0.76 + 0.36 * n1[..., None])
    m_b, edt_b = mask_from_pil((W, H), lambda d: (
        d.pieslice([26, 20, 182, 152], 15, 165, fill=255),
    ))
    # Carve inner crescent curve out
    cut_m, _ = mask_from_pil((W, H), lambda d: d.ellipse([48, 22, 164, 108], fill=255))
    crescent = np.clip(m_b - cut_m, 0, 255)
    c_edt = distance_transform_edt(crescent > 128).astype(np.float32)
    render_mask_layer(albedo, height, alpha, metal, rough, crescent, c_edt, btex, 0.10 * n1, base_h=1.1, ridge=14.0, rgh=0.42)
    tip_m, tip_edt = mask_from_pil((W, H), lambda d: d.rectangle([28, 80, 46, 96], fill=255))
    render_mask_layer(albedo, height, alpha, metal, rough, tip_m, tip_edt, np.full((H, W, 3), [92.0, 68.0, 32.0]), n1 * 0.05, base_h=1.0, ridge=4.0)
    return shade_pbr(albedo, height, alpha, metal, rough, strength=2.6)


def make_pocket_watch(W=196, H=224):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    btex, bh = brass_texture(H, W, seed=610)
    # Top stem & bow ring + ornate circular bezel
    case_m, case_edt = mask_from_pil((W, H), lambda d: (
        d.ellipse([78, 14, 118, 54], outline=255, width=8),
        d.rectangle([90, 48, 106, 72], fill=255),
        d.ellipse([28, 66, 168, 206], fill=255),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, case_m, case_edt, btex, bh, base_h=1.05, ridge=16.0, mtl=0.92, rgh=0.24)
    dial_m, dial_edt = mask_from_pil((W, H), lambda d: d.ellipse([44, 82, 152, 190], fill=255))
    parch = np.array([232, 222, 194], dtype=np.float32) * (0.9 + 0.15 * fbm(H, W, seed=611)[..., None])
    render_mask_layer(albedo, height, alpha, metal, rough, dial_m, dial_edt, parch, bh * 0.1, base_h=0.92, ridge=8.0, mtl=0.05, rgh=0.5)
    hands_m, _ = mask_from_pil((W, H), lambda d: (
        d.line([(98, 136), (98, 96)], fill=255, width=6),
        d.line([(98, 136), (130, 146)], fill=255, width=5),
        [d.ellipse([96 + int(44*math.cos(a)), 134 + int(44*math.sin(a)), 100 + int(44*math.cos(a)), 138 + int(44*math.sin(a))], fill=255)
         for a in [k * math.pi / 6 for k in range(12)]],
    ))
    albedo[hands_m > 128] = np.array([28.0, 34.0, 56.0])
    height[hands_m > 128] = 1.02
    return shade_pbr(albedo, height, alpha, metal, rough, strength=2.6)


def make_firework(W=180, H=224):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    wtex, wh = wood_texture(H, W, seed=620, tint=(124, 86, 48))
    stick_m, stick_edt = mask_from_pil((W, H), lambda d: d.rectangle([85, 110, 95, 214], fill=255))
    render_mask_layer(albedo, height, alpha, metal, rough, stick_m, stick_edt, wtex, wh, base_h=0.6, ridge=4.0)
    body_m, body_edt = mask_from_pil((W, H), lambda d: (
        d.polygon([(90, 14), (124, 64), (56, 64)], fill=255),
        d.rectangle([62, 62, 118, 152], fill=255),
    ))
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    stripe = (np.sin((xx + yy) * 0.14) > 0)
    col_f = np.where(stripe[..., None], np.array([178.0, 34.0, 34.0]), np.array([218.0, 174.0, 68.0]))
    render_mask_layer(albedo, height, alpha, metal, rough, body_m, body_edt, col_f, wh, base_h=1.1, ridge=16.0, mtl=0.2, rgh=0.45)
    # Glowing spark at tail
    sp_m, sp_edt = mask_from_pil((W, H), lambda d: d.ellipse([80, 156, 102, 178], fill=255))
    emissive[sp_m > 128] = np.array([255, 180, 60], dtype=np.float32)
    alpha[sp_m > 128] = 255.0
    return shade_pbr(albedo, height, alpha, metal, rough, emissive=emissive, strength=2.6)


def make_water_bucket(W=200, H=200):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    wtex, wh = wood_texture(H, W, seed=630, tint=(118, 76, 46))
    itex, ih = iron_texture(H, W, seed=631, tint=(78, 84, 96))
    bail_m, bail_edt = mask_from_pil((W, H), lambda d: d.arc([36, 16, 164, 128], 180, 360, fill=255, width=10))
    render_mask_layer(albedo, height, alpha, metal, rough, bail_m, bail_edt, itex, ih, base_h=0.55, ridge=4.0, mtl=0.88, rgh=0.35)
    tub_m, tub_edt = mask_from_pil((W, H), lambda d: d.polygon([(38, 62), (162, 62), (144, 182), (56, 182)], fill=255))
    render_mask_layer(albedo, height, alpha, metal, rough, tub_m, tub_edt, wtex, wh, base_h=1.1, ridge=20.0, mtl=0.05, rgh=0.6)
    hoops_m, hoops_edt = mask_from_pil((W, H), lambda d: (
        d.rectangle([42, 84, 158, 96], fill=255),
        d.rectangle([50, 148, 150, 160], fill=255),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, np.where(tub_m > 128, hoops_m, 0.0), hoops_edt, itex, ih, base_h=1.22, ridge=5.0, mtl=0.88, rgh=0.32)
    # Shimmering sapphire water ellipse inside top rim
    wat_m, wat_edt = mask_from_pil((W, H), lambda d: d.ellipse([44, 52, 156, 78], fill=255))
    n_w = fbm(H, W, seed=632)
    w_col = np.array([48, 138, 212], dtype=np.float32) * (0.78 + 0.45 * n_w[..., None])
    render_mask_layer(albedo, height, alpha, metal, rough, wat_m, wat_edt, w_col, n_w * 0.1, base_h=1.18, ridge=6.0, mtl=0.1, rgh=0.12)
    return shade_pbr(albedo, height, alpha, metal, rough, strength=2.8)


def make_poison_drip(W=200, H=200):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    btex, bh = iron_texture(H, W, seed=640, tint=(74, 108, 94))  # Verdigris copper-bronze
    pipe_m, pipe_edt = mask_from_pil((W, H), lambda d: (
        d.rectangle([24, 34, 132, 66], fill=255),
        d.polygon([(112, 34), (156, 42), (152, 86), (118, 72)], fill=255),
        d.rectangle([20, 26, 46, 74], fill=255),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, pipe_m, pipe_edt, btex, bh, base_h=1.05, ridge=12.0, mtl=0.82, rgh=0.38)
    drop_m, drop_edt = mask_from_pil((W, H), lambda d: (
        d.polygon([(138, 96), (154, 136), (122, 136)], fill=255),
        d.ellipse([122, 122, 154, 156], fill=255),
    ))
    v_col = np.full((H, W, 3), [52.0, 232.0, 88.0])
    render_mask_layer(albedo, height, alpha, metal, rough, drop_m, drop_edt, v_col, bh * 0.1, base_h=1.15, ridge=10.0, mtl=0.05, rgh=0.12)
    emissive[drop_m > 128] = np.array([32, 130, 48], dtype=np.float32)
    return shade_pbr(albedo, height, alpha, metal, rough, emissive=emissive, strength=2.6)


def make_dog_bowl(W=200, H=112):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    itex, ih = iron_texture(H, W, seed=650, tint=(142, 48, 44))  # Enameled crimson-iron bowl
    rim_t, rim_h = iron_texture(H, W, seed=651, tint=(168, 174, 182))
    bowl_m, bowl_edt = mask_from_pil((W, H), lambda d: d.polygon([(30, 32), (170, 32), (186, 98), (14, 98)], fill=255))
    render_mask_layer(albedo, height, alpha, metal, rough, bowl_m, bowl_edt, itex, ih, base_h=1.1, ridge=20.0, mtl=0.75, rgh=0.30)
    lip_m, lip_edt = mask_from_pil((W, H), lambda d: d.ellipse([26, 20, 174, 46], fill=255))
    render_mask_layer(albedo, height, alpha, metal, rough, lip_m, lip_edt, rim_t, rim_h, base_h=1.22, ridge=8.0, mtl=0.88, rgh=0.25)
    return shade_pbr(albedo, height, alpha, metal, rough, strength=2.8)


def make_tnt_barrel(W=200, H=224):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    wtex, wh = wood_texture(H, W, seed=660, tint=(124, 72, 42))
    itex, ih = iron_texture(H, W, seed=661, tint=(64, 68, 78))
    keg_m, keg_edt = mask_from_pil((W, H), lambda d: (
        d.ellipse([36, 18, 164, 206], fill=255),
        d.rectangle([42, 34, 158, 190], fill=255),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, keg_m, keg_edt, wtex, wh, base_h=1.15, ridge=24.0, rgh=0.58)
    hoops_m, hoops_edt = mask_from_pil((W, H), lambda d: (
        d.rectangle([40, 48, 160, 62], fill=255),
        d.rectangle([34, 104, 166, 118], fill=255),
        d.rectangle([40, 162, 160, 176], fill=255),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, hoops_m, hoops_edt, itex, ih, base_h=1.28, ridge=5.0, mtl=0.88, rgh=0.32)
    return shade_pbr(albedo, height, alpha, metal, rough, strength=2.8)


def make_powder_pile(W=200, H=120):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    n1 = fbm(H, W, seed=670, octaves=4, base_freq=22)
    col = np.array([44, 46, 52], dtype=np.float32) * (0.68 + 0.62 * n1[..., None])
    pile_m, pile_edt = mask_from_pil((W, H), lambda d: d.polygon([(16, 108), (100, 18), (184, 108)], fill=255))
    render_mask_layer(albedo, height, alpha, metal, rough, pile_m, pile_edt, col, 0.25 * n1, base_h=1.05, ridge=20.0, mtl=0.25, rgh=0.75)
    return shade_pbr(albedo, height, alpha, metal, rough, strength=2.8)


def make_brazier(W=196, H=224):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    itex, ih = iron_texture(H, W, seed=680, tint=(68, 72, 82))
    caul_m, caul_edt = mask_from_pil((W, H), lambda d: (
        d.polygon([(34, 104), (162, 104), (138, 164), (58, 164)], fill=255),
        d.line([(66, 158), (44, 212)], fill=255, width=14),
        d.line([(130, 158), (152, 212)], fill=255, width=14),
        d.line([(98, 162), (98, 212)], fill=255, width=12),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, caul_m, caul_edt, itex, ih, base_h=1.1, ridge=16.0, mtl=0.86, rgh=0.38)
    # Coals & bright flame tongues inside bowl
    yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
    n_fl = fbm(H, W, seed=681, octaves=3)
    dx = (xx - 98.0 + (n_fl - 0.5) * 22.0) / 42.0
    dy = (108.0 - yy) / 86.0
    fl = np.clip((0.55 - np.hypot(dx * (0.7 + 0.7 * np.clip(dy, 0, 1)), (dy - 0.35))) * 4.5, 0, 1) * (yy < 110)
    f_col = np.array([255, 118, 24], dtype=np.float32) * fl[..., None] + np.array([255, 224, 115], dtype=np.float32) * np.clip(fl - 0.35, 0, 1)[..., None] * 1.4
    sel = fl > 0.06
    albedo[sel] = np.clip(f_col[sel], 0, 255)
    emissive[sel] = np.clip(f_col[sel] * 0.85, 0, 240)
    alpha[sel] = np.maximum(alpha[sel], fl[sel] * 255.0)
    return shade_pbr(albedo, height, alpha, metal, rough, emissive=emissive, strength=2.6)


def make_magnet_block(W=196, H=196):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    stex, sh = iron_texture(H, W, seed=690, tint=(168, 42, 38))
    ttex, th = iron_texture(H, W, seed=691, tint=(184, 192, 204))
    mag_m, mag_edt = mask_from_pil((W, H), lambda d: (
        d.arc([34, 24, 162, 162], 180, 360, fill=255, width=28),
        d.rectangle([34, 92, 62, 164], fill=255),
        d.rectangle([134, 92, 162, 164], fill=255),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, mag_m, mag_edt, stex, sh, base_h=1.1, ridge=12.0, mtl=0.82, rgh=0.28)
    tips_m, tips_edt = mask_from_pil((W, H), lambda d: (
        d.rectangle([34, 134, 62, 166], fill=255),
        d.rectangle([134, 134, 162, 166], fill=255),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, tips_m, tips_edt, ttex, th, base_h=1.15, ridge=10.0, mtl=0.92, rgh=0.22)
    return shade_pbr(albedo, height, alpha, metal, rough, strength=2.8)


def make_vine(grown: bool, W=210, H=280):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    n1 = fbm(H, W, seed=700, octaves=4)
    pot_t, pot_h = wood_texture(H, W, seed=701, tint=(154, 86, 56))
    pot_m, pot_edt = mask_from_pil((W, H), lambda d: (
        d.polygon([(56, 206), (154, 206), (140, 266), (70, 266)], fill=255),
        d.rectangle([48, 194, 162, 212], fill=255),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, pot_m, pot_edt, pot_t, pot_h, base_h=1.0, ridge=16.0, rgh=0.65)
    leaf_t = np.array([56, 134, 52], dtype=np.float32) * (0.7 + 0.55 * n1[..., None])
    vine_m, vine_edt = mask_from_pil((W, H), lambda d: (
        d.line([(105, 198), (94, 128 if grown else 156), (114, 54 if grown else 118), (96, 16 if grown else 96)], fill=255, width=14),
        d.ellipse([66, 118, 112, 152], fill=255),
        d.ellipse([104, 102, 154, 138], fill=255),
        (d.ellipse([54, 48, 108, 92], fill=255), d.ellipse([102, 34, 156, 78], fill=255)) if grown else None,
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, vine_m, vine_edt, leaf_t, n1 * 0.14, base_h=1.05, ridge=10.0, rgh=0.42)
    return shade_pbr(albedo, height, alpha, metal, rough, strength=2.6)


def make_hook(has_ring: bool, W=176, H=200):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    itex, ih = iron_texture(H, W, seed=710, tint=(124, 134, 148))
    hk_m, hk_edt = mask_from_pil((W, H), lambda d: (
        d.rectangle([70, 16, 106, 56], fill=255),
        d.line([(88, 52), (88, 132)], fill=255, width=16),
        d.arc([62, 100, 136, 168], 350, 185, fill=255, width=16),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, hk_m, hk_edt, itex, ih, base_h=1.05, ridge=8.0, mtl=0.90, rgh=0.28)
    if has_ring:
        rg_m, rg_edt = mask_from_pil((W, H), lambda d: d.ellipse([52, 112, 124, 184], outline=255, width=16))
        render_mask_layer(albedo, height, alpha, metal, rough, rg_m, rg_edt, itex * 1.15, ih, base_h=1.25, ridge=8.0, mtl=0.92, rgh=0.24)
    return shade_pbr(albedo, height, alpha, metal, rough, strength=2.8)


def make_hamster(W=196, H=156):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    n1 = fbm(H, W, seed=720, octaves=4)
    fur = np.array([204, 146, 78], dtype=np.float32) * (0.72 + 0.48 * n1[..., None])
    belly = np.array([234, 214, 182], dtype=np.float32) * (0.9 + 0.16 * n1[..., None])
    hm_m, hm_edt = mask_from_pil((W, H), lambda d: (
        d.ellipse([26, 48, 144, 128], fill=255),
        d.ellipse([108, 36, 174, 102], fill=255),
        d.ellipse([112, 22, 136, 48], fill=255),
        d.ellipse([48, 116, 72, 138], fill=255),
        d.ellipse([128, 114, 152, 136], fill=255),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, hm_m, hm_edt, fur, n1 * 0.14, base_h=1.1, ridge=22.0, rgh=0.72)
    bel_m, _ = mask_from_pil((W, H), lambda d: d.ellipse([64, 88, 154, 124], fill=255))
    albedo[bel_m > 128] = belly[bel_m > 128]
    eye_m, _ = mask_from_pil((W, H), lambda d: d.ellipse([142, 54, 156, 68], fill=255))
    albedo[eye_m > 128] = 18.0
    nose_m, _ = mask_from_pil((W, H), lambda d: d.ellipse([166, 72, 178, 84], fill=255))
    albedo[nose_m > 128] = np.array([224.0, 144.0, 152.0])
    return shade_pbr(albedo, height, alpha, metal, rough, strength=2.6)


def make_hanging_weight(W=200, H=224):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    itex, ih = iron_texture(H, W, seed=730, tint=(88, 94, 106))
    w_m, w_edt = mask_from_pil((W, H), lambda d: (
        d.ellipse([80, 16, 120, 56], outline=255, width=10),
        d.ellipse([82, 42, 118, 82], outline=255, width=10),
        d.polygon([(46, 82), (154, 82), (174, 204), (26, 204)], fill=255),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, w_m, w_edt, itex, ih, base_h=1.2, ridge=22.0, mtl=0.90, rgh=0.32)
    return shade_pbr(albedo, height, alpha, metal, rough, strength=3.0)


def make_tulip(giant: bool, W=210, H=260 if True else 150):
    if not giant:
        H = 148
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    wtex, wh = wood_texture(H, W, seed=740, tint=(98, 62, 36))
    pot_y = H - 64
    pot_m, pot_edt = mask_from_pil((W, H), lambda d: (
        d.polygon([(36, pot_y), (174, pot_y), (160, H - 14), (50, H - 14)], fill=255),
        d.rectangle([28, pot_y - 12, 182, pot_y + 8], fill=255),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, pot_m, pot_edt, wtex, wh, base_h=1.0, ridge=14.0)
    if giant:
        n1 = fbm(H, W, seed=741)
        st_col = np.array([56, 138, 54], dtype=np.float32) * (0.75 + 0.4 * n1[..., None])
        stem_m, stem_edt = mask_from_pil((W, H), lambda d: (
            d.rectangle([97, 86, 113, pot_y + 4], fill=255),
            d.polygon([(102, 168), (44, 112), (88, 184)], fill=255),
            d.polygon([(108, 168), (166, 112), (122, 184)], fill=255),
        ))
        render_mask_layer(albedo, height, alpha, metal, rough, stem_m, stem_edt, st_col, wh * 0.4, base_h=1.05, ridge=8.0, rgh=0.45)
        pet_col = np.array([218, 48, 72], dtype=np.float32) * (0.75 + 0.4 * n1[..., None]) + np.array([242, 188, 56], dtype=np.float32) * (0.25 * (n1 > 0.55)[..., None])
        pet_m, pet_edt = mask_from_pil((W, H), lambda d: (
            d.pieslice([54, 18, 156, 116], 0, 180, fill=255),
            d.polygon([(54, 68), (74, 18), (105, 52), (136, 18), (156, 68)], fill=255),
        ))
        render_mask_layer(albedo, height, alpha, metal, rough, pet_m, pet_edt, pet_col, wh * 0.4, base_h=1.22, ridge=16.0, rgh=0.35)
    return shade_pbr(albedo, height, alpha, metal, rough, strength=2.6)


def make_sign(gnu: bool, W=230, H=224):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    wtex, wh = wood_texture(H, W, seed=750 if gnu else 751, tint=(108, 72, 44))
    post_m, post_edt = mask_from_pil((W, H), lambda d: (
        d.rectangle([102, 128, 128, 214], fill=255),
        d.polygon([(24, 34), (206, 34), (196, 134), (34, 134)], fill=255),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, post_m, post_edt, wtex, wh, base_h=1.05, ridge=16.0, rgh=0.6)
    if gnu:
        # Carved ivory/brass horned skull emblem
        sk_col = np.full((H, W, 3), [214.0, 198.0, 166.0], dtype=np.float32) * (0.88 + 0.22 * fbm(H, W, seed=752)[..., None])
        sk_m, sk_edt = mask_from_pil((W, H), lambda d: (
            d.arc([42, 18, 114, 86], 110, 310, fill=255, width=12),
            d.arc([116, 18, 188, 86], 230, 70, fill=255, width=12),
            d.polygon([(84, 52), (146, 52), (132, 114), (98, 114)], fill=255),
        ))
        render_mask_layer(albedo, height, alpha, metal, rough, sk_m, sk_edt, sk_col, wh * 0.3, base_h=1.25, ridge=10.0, mtl=0.1, rgh=0.45)
    else:
        parch_m, parch_edt = mask_from_pil((W, H), lambda d: d.rectangle([42, 48, 188, 118], fill=255))
        parch_c = np.full((H, W, 3), [224.0, 208.0, 174.0])
        render_mask_layer(albedo, height, alpha, metal, rough, parch_m, parch_edt, parch_c, wh * 0.1, base_h=1.15, ridge=6.0, rgh=0.6)
        ink_m, _ = mask_from_pil((W, H), lambda d: (
            d.line([(58, 72), (170, 72)], fill=255, width=5),
            d.line([(58, 92), (154, 92)], fill=255, width=5),
        ))
        albedo[ink_m > 128] = np.array([62.0, 42.0, 32.0])
    return shade_pbr(albedo, height, alpha, metal, rough, strength=2.6)


def make_clock_mechanism(W=224, H=224):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    btex, bh = brass_texture(H, W, seed=760)
    stex, sh = iron_texture(H, W, seed=761, tint=(144, 152, 166))
    def gear(d, cx, cy, r, teeth):
        d.ellipse([cx - r, cy - r, cx + r, cy + r], outline=255, width=16)
        d.ellipse([cx - r//3, cy - r//3, cx + r//3, cy + r//3], fill=255)
        for k in range(4):
            a = k * math.pi * 0.5 + 0.3
            d.line([(cx, cy), (cx + r * math.cos(a), cy + r * math.sin(a))], fill=255, width=8)
        for k in range(teeth):
            a = k * 2 * math.pi / teeth
            x1, y1 = cx + (r + 10) * math.cos(a), cy + (r + 10) * math.sin(a)
            d.ellipse([x1 - 7, y1 - 7, x1 + 7, y1 + 7], fill=255)
    g1_m, g1_edt = mask_from_pil((W, H), lambda d: gear(d, 86, 128, 54, 12))
    render_mask_layer(albedo, height, alpha, metal, rough, g1_m, g1_edt, btex, bh, base_h=1.0, ridge=8.0, mtl=0.92, rgh=0.25)
    g2_m, g2_edt = mask_from_pil((W, H), lambda d: gear(d, 154, 74, 38, 10))
    render_mask_layer(albedo, height, alpha, metal, rough, g2_m, g2_edt, stex, sh, base_h=1.18, ridge=8.0, mtl=0.92, rgh=0.25)
    return shade_pbr(albedo, height, alpha, metal, rough, strength=2.8)


def make_seesaw(W=320, H=112):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    wtex, wh = wood_texture(H, W, seed=770, tint=(118, 76, 44))
    itex, ih = iron_texture(H, W, seed=771, tint=(88, 94, 106))
    fulc_m, fulc_edt = mask_from_pil((W, H), lambda d: d.polygon([(134, 104), (160, 46), (186, 104)], fill=255))
    render_mask_layer(albedo, height, alpha, metal, rough, fulc_m, fulc_edt, itex, ih, base_h=0.9, ridge=12.0, mtl=0.75, rgh=0.4)
    beam_m, beam_edt = mask_from_pil((W, H), lambda d: d.polygon([(14, 24), (306, 62), (302, 82), (10, 44)], fill=255))
    render_mask_layer(albedo, height, alpha, metal, rough, beam_m, beam_edt, wtex, wh, base_h=1.18, ridge=8.0, mtl=0.08, rgh=0.55)
    return shade_pbr(albedo, height, alpha, metal, rough, strength=2.8)


def make_fuse_socket(W=196, H=120):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    stex, sh = iron_texture(H, W, seed=780, tint=(84, 88, 96))
    btex, bh = brass_texture(H, W, seed=781)
    pan_m, pan_edt = mask_from_pil((W, H), lambda d: (
        d.polygon([(26, 64), (170, 64), (156, 108), (40, 108)], fill=255),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, pan_m, pan_edt, stex, sh, base_h=1.0, ridge=14.0, mtl=0.82, rgh=0.35)
    ring_m, ring_edt = mask_from_pil((W, H), lambda d: d.ellipse([58, 44, 138, 76], fill=255))
    render_mask_layer(albedo, height, alpha, metal, rough, ring_m, ring_edt, btex, bh, base_h=1.18, ridge=8.0, mtl=0.92, rgh=0.25)
    return shade_pbr(albedo, height, alpha, metal, rough, strength=2.8)


def make_tulip_bulb(W=160, H=180):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    btex, bh = wood_texture(H, W, seed=790, tint=(142, 92, 54))
    bulb_m, bulb_edt = mask_from_pil((W, H), lambda d: (
        d.ellipse([36, 72, 124, 160], fill=255),
        d.polygon([(52, 86), (80, 44), (108, 86)], fill=255),
    ))
    render_mask_layer(albedo, height, alpha, metal, rough, bulb_m, bulb_edt, btex, bh, base_h=1.1, ridge=18.0, rgh=0.65)
    sh_m, sh_edt = mask_from_pil((W, H), lambda d: d.polygon([(70, 56), (82, 14), (92, 56)], fill=255))
    render_mask_layer(albedo, height, alpha, metal, rough, sh_m, sh_edt, np.full((H, W, 3), [96.0, 178.0, 68.0]), bh * 0.2, base_h=1.15, ridge=5.0, rgh=0.45)
    return shade_pbr(albedo, height, alpha, metal, rough, strength=2.6)


def make_sphere_relic(metallic_col, seed, W=144, H=144, mtl=0.88):
    albedo, height, alpha, metal, rough, emissive = new_buffers(W, H)
    stex, sh = iron_texture(H, W, seed=seed, tint=metallic_col)
    m, edt = mask_from_pil((W, H), lambda d: d.ellipse([18, 18, W - 18, H - 18], fill=255))
    render_mask_layer(albedo, height, alpha, metal, rough, m, edt, stex, sh, base_h=1.35, ridge=32.0, mtl=mtl, rgh=0.28)
    return shade_pbr(albedo, height, alpha, metal, rough, strength=3.0)


def main():
    builders = [
        ("portalVortex", make_portal_vortex(), 240, 296),
        ("wallTorch0", make_wall_torch(), 64, 112),
        ("babyObstacle", make_baby_cradle(), 112, 112),
        ("bowAndArrow", make_bow_and_arrow(), 104, 104),
        ("arrowShot", make_arrow_shot(), 76, 32),
        ("axe", make_axe(), 96, 96),
        ("whip", make_whip(), 96, 96),
        ("revolver", make_revolver(), 100, 88),
        ("bulletShot", make_sphere_relic((214, 172, 74), 548), 36, 36),
        ("saxophone", make_saxophone(), 96, 110),
        ("frog", make_frog(), 92, 82),
        ("metalRing", make_metal_ring(), 84, 84),
        ("bellMounted", make_bell_mounted(), 96, 112),
        ("bellHammer", make_bell_hammer(), 92, 92),
        ("apple", make_apple(), 84, 84),
        ("banana", make_banana(), 92, 78),
        ("pocketWatch", make_pocket_watch(), 88, 102),
        ("firework", make_firework(), 84, 104),
        ("fireworkRocket", make_firework(), 84, 104),
        ("cannonball", make_sphere_relic((66, 70, 78), 628, mtl=0.92), 72, 72),
        ("waterBucket", make_water_bucket(), 92, 92),
        ("poisonDrip", make_poison_drip(), 92, 92),
        ("dogBowl", make_dog_bowl(), 96, 54),
        ("tntBarrel", make_tnt_barrel(), 92, 104),
        ("powderPile", make_powder_pile(), 96, 58),
        ("brazier", make_brazier(), 88, 102),
        ("magnetBlock", make_magnet_block(), 90, 90),
        ("vineSmall", make_vine(False), 92, 120),
        ("vineGrown", make_vine(True), 96, 144),
        ("hookEmpty", make_hook(False), 78, 92),
        ("hookRing", make_hook(True), 78, 92),
        ("hamsterRunner", make_hamster(), 92, 74),
        ("hangingWeight", make_hanging_weight(), 92, 104),
        ("tulipPlot", make_tulip(False), 100, 72),
        ("tulipGiant", make_tulip(True), 100, 128),
        ("tulipBulb", make_tulip_bulb(), 76, 86),
        ("signSpeak", make_sign(False), 104, 104),
        ("signGnu", make_sign(True), 112, 108),
        ("clockMechanism", make_clock_mechanism(), 100, 100),
        ("seesawCatapult", make_seesaw(), 168, 60),
        ("fuseSocket", make_fuse_socket(), 92, 56),
    ]
    made = 0
    keep_ai = {
        "bottleEmpty", "bottleWater", "bottlePoison",
        "taperUnlit", "taperLit", "bowlEmpty", "bowlPowder",
        "spellFragment", "eggRelic", "appleTree", "balloonChair",
    }
    for name, im, tw, th in builders:
        if name in keep_ai and (PROPS_DIR / f"{name}.png").exists():
            continue
        save_supersampled(name, im, tw, th)
        made += 1
    # Also create wallTorch1 subtle flame sway from wallTorch0
    wt0 = Image.open(PROPS_DIR / "wallTorch0.png").convert("RGBA")
    wt1 = wt0.transpose(Image.Transpose.FLIP_LEFT_RIGHT)
    wt1.save(PROPS_DIR / "wallTorch1.png")
    print(f"Rendered {made} painterly 3D PBR prop/item PNGs -> {PROPS_DIR}")


if __name__ == "__main__":
    main()
