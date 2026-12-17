#!/usr/bin/env python3
"""
Google Play Store Upload-Ready Marketing Screenshot Studio for Sakura Guitar v2.0.2.

Produces 40 crisp, policy-compliant RGB PNG Play Store screenshots across ALL 3
Google Play Console form factors in both Vietnamese (`vi`) and US English (`en-US`):
  1. Android Phone (`phone/`, 1080x1920, 9:16 portrait)        -> 8 cards x 2 = 16 PNGs
  2. Android 7-inch Tablet (`tablet-7/`, 1920x1200, 16:10)     -> 6 cards x 2 = 12 PNGs
  3. Android 10-inch Tablet (`tablet-10/`, 2560x1600, 16:10)   -> 6 cards x 2 = 12 PNGs

Design principles:
  - 100% authentic Android captures from `StoreAssets/Master/RawCaptures/android/`
  - Status-bar & gesture-bar sanitized so zero OS clock/mic-dot clutter remains
  - Slim bezel framing (>80% live Android UI visibility) for Google Play Large-Screen Boost
  - 4x-supersampled custom vector badges & icons (0 raw OS emojis, 0 broken glyph boxes)
  - Clean US Studio Daylight & Acoustic Stage palettes synced with Piano for Free ecosystem
"""
from __future__ import annotations

import math
from dataclasses import dataclass
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont

REPO_ROOT = Path(__file__).resolve().parents[2]
RAW_ROOT = REPO_ROOT / "StoreAssets" / "Master" / "RawCaptures" / "android"
OUT_ROOT = REPO_ROOT / "StoreAssets" / "Google-PlayStore" / "Screenshots"
ICON_PATH = REPO_ROOT / "StoreAssets" / "Google-PlayStore" / "PlayStore-Icon-512x512.png"


@dataclass(frozen=True)
class Palette:
    bg_top: tuple[int, int, int]
    bg_bottom: tuple[int, int, int]
    glow_a: tuple[int, int, int]
    glow_b: tuple[int, int, int]
    ink: tuple[int, int, int]
    accent: tuple[int, int, int]
    sub: tuple[int, int, int]
    pill_bg: tuple[int, int, int]
    pill_border: tuple[int, int, int]
    pill_text: tuple[int, int, int]
    sticker_bg: tuple[int, int, int]
    sticker_text: tuple[int, int, int]
    bezel_fill: tuple[int, int, int]
    bezel_rim: tuple[int, int, int]
    string_tint: tuple[int, int, int]


PAL_STUDIO_NAVY = Palette(
    bg_top=(14, 24, 44),
    bg_bottom=(9, 16, 30),
    glow_a=(16, 185, 129),
    glow_b=(56, 189, 248),
    ink=(248, 250, 252),
    accent=(110, 231, 183),
    sub=(203, 213, 225),
    pill_bg=(20, 44, 62),
    pill_border=(110, 231, 183),
    pill_text=(209, 250, 229),
    sticker_bg=(16, 185, 129),
    sticker_text=(6, 28, 20),
    bezel_fill=(12, 18, 28),
    bezel_rim=(100, 116, 139),
    string_tint=(38, 62, 88),
)

PAL_CLEAN_DAYLIGHT = Palette(
    bg_top=(246, 248, 250),
    bg_bottom=(234, 241, 238),
    glow_a=(16, 185, 129),
    glow_b=(251, 191, 36),
    ink=(15, 23, 42),
    accent=(5, 150, 105),
    sub=(71, 85, 105),
    pill_bg=(220, 252, 231),
    pill_border=(16, 185, 129),
    pill_text=(6, 95, 70),
    sticker_bg=(15, 23, 42),
    sticker_text=(248, 250, 252),
    bezel_fill=(17, 24, 39),
    bezel_rim=(148, 163, 184),
    string_tint=(203, 213, 225),
)

PAL_WARM_LUTHIER = Palette(
    bg_top=(34, 20, 18),
    bg_bottom=(17, 14, 24),
    glow_a=(245, 158, 11),
    glow_b=(244, 114, 182),
    ink=(255, 251, 235),
    accent=(251, 191, 36),
    sub=(226, 214, 198),
    pill_bg=(66, 36, 22),
    pill_border=(251, 191, 36),
    pill_text=(254, 243, 199),
    sticker_bg=(245, 158, 11),
    sticker_text=(28, 16, 8),
    bezel_fill=(18, 14, 14),
    bezel_rim=(217, 155, 38),
    string_tint=(78, 54, 42),
)

PAL_SAKURA_TUTOR = Palette(
    bg_top=(30, 18, 42),
    bg_bottom=(13, 18, 34),
    glow_a=(244, 114, 182),
    glow_b=(52, 211, 153),
    ink=(253, 242, 248),
    accent=(249, 168, 212),
    sub=(226, 232, 240),
    pill_bg=(74, 28, 64),
    pill_border=(249, 168, 212),
    pill_text=(252, 231, 243),
    sticker_bg=(244, 114, 182),
    sticker_text=(36, 10, 24),
    bezel_fill=(15, 18, 30),
    bezel_rim=(244, 114, 182),
    string_tint=(68, 46, 82),
)

PAL_EMERALD_STAGE = Palette(
    bg_top=(12, 34, 32),
    bg_bottom=(10, 18, 28),
    glow_a=(52, 211, 153),
    glow_b=(250, 204, 21),
    ink=(240, 253, 244),
    accent=(110, 231, 183),
    sub=(209, 250, 229),
    pill_bg=(16, 68, 56),
    pill_border=(110, 231, 183),
    pill_text=(209, 250, 229),
    sticker_bg=(250, 204, 21),
    sticker_text=(24, 20, 8),
    bezel_fill=(12, 20, 24),
    bezel_rim=(110, 231, 183),
    string_tint=(34, 74, 66),
)


def load_font(size: int, bold: bool = True) -> ImageFont.FreeTypeFont:
    candidates = [
        ("/System/Library/Fonts/Avenir Next.ttc", 0 if bold else 5),
        ("/System/Library/Fonts/HelveticaNeue.ttc", 1 if bold else 0),
        ("/System/Library/Fonts/Supplemental/Arial Bold.ttf" if bold else "/System/Library/Fonts/Supplemental/Arial.ttf", 0),
    ]
    for path, idx in candidates:
        if Path(path).exists():
            try:
                return ImageFont.truetype(path, size=size, index=idx)
            except Exception:
                return ImageFont.truetype(path, size=size)
    return ImageFont.load_default()


def clean_crop_android_capture(img: Image.Image) -> Image.Image:
    """Trim OS status bar (clock/mic indicator) & gesture pill bar cleanly."""
    w, h = img.size
    if h > w:
        # Portrait phone (1080x2400): top status bar + green mic pill ends at ~112px (4.7%)
        top = int(round(h * 0.050))
        bottom = int(round(h * 0.978))
    else:
        # Landscape phone / 7" (1200px) / 10" (1600px) tablet: green mic pill ends at ~68px (5.7%)
        top = int(round(h * 0.064))
        bottom = int(round(h * 0.970))
    return img.crop((0, top, w, bottom))


def rounded_rgba(img: Image.Image, radius: int) -> Image.Image:
    rgba = img.convert("RGBA")
    mask = Image.new("L", rgba.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, rgba.width - 1, rgba.height - 1), radius=radius, fill=255)
    rgba.putalpha(mask)
    return rgba


def draw_vector_badge_icon(kind: str, size: int, color: tuple[int, int, int]) -> Image.Image:
    """4x-supersampled geometric vector icon (zero OS emoji dependencies)."""
    S = size * 4
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    lw = max(6, S // 11)
    c = (*color, 255)

    if kind == "tuner":
        # Tuning fork
        d.arc((int(S * 0.24), int(S * 0.12), int(S * 0.76), int(S * 0.60)), 0, 180, fill=c, width=lw)
        d.line((int(S * 0.24), int(S * 0.14), int(S * 0.24), int(S * 0.38)), fill=c, width=lw)
        d.line((int(S * 0.76), int(S * 0.14), int(S * 0.76), int(S * 0.38)), fill=c, width=lw)
        d.line((S // 2, int(S * 0.58), S // 2, int(S * 0.88)), fill=c, width=lw)
    elif kind == "flame":
        pts = [
            (S * 0.50, S * 0.10),
            (S * 0.76, S * 0.42),
            (S * 0.80, S * 0.68),
            (S * 0.64, S * 0.88),
            (S * 0.36, S * 0.88),
            (S * 0.20, S * 0.66),
            (S * 0.28, S * 0.38),
        ]
        d.polygon(pts, fill=c)
    elif kind == "hand":
        for i, h_frac in enumerate([0.34, 0.16, 0.12, 0.18, 0.32]):
            x0 = int(S * (0.18 + i * 0.145))
            d.rounded_rectangle((x0, int(S * h_frac), x0 + int(S * 0.10), int(S * 0.62)), radius=lw, fill=c)
        d.rounded_rectangle((int(S * 0.18), int(S * 0.48), int(S * 0.82), int(S * 0.86)), radius=int(S * 0.16), fill=c)
    elif kind == "mic":
        d.rounded_rectangle((int(S * 0.35), int(S * 0.12), int(S * 0.65), int(S * 0.56)), radius=int(S * 0.15), fill=c)
        d.arc((int(S * 0.22), int(S * 0.26), int(S * 0.78), int(S * 0.74)), 0, 180, fill=c, width=lw)
        d.line((S // 2, int(S * 0.74), S // 2, int(S * 0.88)), fill=c, width=lw)
    elif kind == "note":
        d.ellipse((int(S * 0.18), int(S * 0.58), int(S * 0.48), int(S * 0.84)), fill=c)
        d.ellipse((int(S * 0.54), int(S * 0.50), int(S * 0.84), int(S * 0.76)), fill=c)
        d.line((int(S * 0.45), int(S * 0.70), int(S * 0.45), int(S * 0.22)), fill=c, width=lw)
        d.line((int(S * 0.81), int(S * 0.62), int(S * 0.81), int(S * 0.16)), fill=c, width=lw)
        d.line((int(S * 0.45), int(S * 0.22), int(S * 0.81), int(S * 0.16)), fill=c, width=lw + 2)
    elif kind == "tab":
        for r in range(4):
            y = int(S * (0.22 + r * 0.18))
            d.line((int(S * 0.14), y, int(S * 0.86), y), fill=c, width=max(4, lw - 2))
        d.ellipse((int(S * 0.30), int(S * 0.32), int(S * 0.50), int(S * 0.52)), fill=c)
        d.ellipse((int(S * 0.56), int(S * 0.50), int(S * 0.76), int(S * 0.70)), fill=c)
    else:
        # Sparkle / Star
        cx, cy = S / 2, S / 2
        pts = []
        for k in range(8):
            ang = k * math.pi / 4
            rad = S * (0.42 if k % 2 == 0 else 0.17)
            pts.append((cx + rad * math.cos(ang), cy + rad * math.sin(ang)))
        d.polygon(pts, fill=c)

    return im.resize((size, size), Image.Resampling.LANCZOS)


def make_background(w: int, h: int, pal: Palette, seed: int) -> Image.Image:
    y_grad = Image.new("RGB", (1, h))
    for y in range(h):
        t = y / max(1, h - 1)
        r = int(pal.bg_top[0] * (1 - t) + pal.bg_bottom[0] * t)
        g = int(pal.bg_top[1] * (1 - t) + pal.bg_bottom[1] * t)
        b = int(pal.bg_top[2] * (1 - t) + pal.bg_bottom[2] * t)
        y_grad.putpixel((0, y), (r, g, b))
    base = y_grad.resize((w, h), Image.Resampling.BILINEAR).convert("RGBA")

    # Soft studio ambient radial glow
    glow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    r1 = int(min(w, h) * 0.46)
    cx1, cy1 = int(w * (0.22 if seed % 2 == 0 else 0.78)), int(h * 0.20)
    gd.ellipse((cx1 - r1, cy1 - r1, cx1 + r1, cy1 + r1), fill=(*pal.glow_a, 52))
    r2 = int(min(w, h) * 0.42)
    cx2, cy2 = int(w * (0.80 if seed % 2 == 0 else 0.24)), int(h * 0.78)
    gd.ellipse((cx2 - r2, cy2 - r2, cx2 + r2, cy2 + r2), fill=(*pal.glow_b, 44))
    base = Image.alpha_composite(base, glow.filter(ImageFilter.GaussianBlur(radius=max(48, min(w, h) // 14))))

    # Six subtle acoustic guitar strings curving across background
    sd = ImageDraw.Draw(base)
    for s_idx in range(6):
        pts = [
            (
                x,
                int(
                    h * 0.74
                    + s_idx * (h * 0.018)
                    + (h * 0.045) * math.sin(x / (w * 0.24) + seed * 0.65 + s_idx * 0.11)
                ),
            )
            for x in range(-20, w + 40, 12)
        ]
        sd.line(pts, fill=(*pal.string_tint, 130), width=max(2, w // 700))

    return base


def paste_bezel_frame(
    canvas: Image.Image,
    shot: Image.Image,
    box: tuple[int, int, int, int],
    pal: Palette,
    corner_radius: int,
    bezel_px: int,
):
    x0, y0, x1, y1 = box
    fw, fh = x1 - x0, y1 - y0
    # Crop shot cleanly to match aspect ratio (cover) so there is zero distortion
    src = clean_crop_android_capture(shot)
    target_ratio = fw / fh
    src_ratio = src.width / src.height
    if src_ratio > target_ratio:
        new_w = int(round(src.height * target_ratio))
        left = (src.width - new_w) // 2
        src = src.crop((left, 0, left + new_w, src.height))
    else:
        new_h = int(round(src.width / target_ratio))
        src = src.crop((0, 0, src.width, min(src.height, new_h)))
    fitted = rounded_rgba(src.resize((fw, fh), Image.Resampling.LANCZOS), max(8, corner_radius - bezel_px))

    # Drop shadow
    sh = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle(
        (x0 - bezel_px, y0 - bezel_px + 14, x1 + bezel_px, y1 + bezel_px + 20),
        radius=corner_radius + 4,
        fill=(4, 10, 22, 105),
    )
    out = Image.alpha_composite(canvas, sh.filter(ImageFilter.GaussianBlur(24)))

    d = ImageDraw.Draw(out)
    d.rounded_rectangle(
        (x0 - bezel_px, y0 - bezel_px, x1 + bezel_px, y1 + bezel_px),
        radius=corner_radius,
        fill=(*pal.bezel_fill, 255),
        outline=(*pal.bezel_rim, 235),
        width=max(2, bezel_px // 3),
    )
    out.alpha_composite(fitted, (x0, y0))
    return out


def draw_pill_with_icon(
    canvas: Image.Image,
    center_x: int,
    top_y: int,
    text: str,
    icon_kind: str,
    pal: Palette,
    font_size: int,
    is_sticker: bool = False,
):
    f = load_font(font_size, bold=True)
    d = ImageDraw.Draw(canvas)
    tw = int(round(d.textlength(text, font=f)))
    ico_sz = int(round(font_size * 1.08))
    pad_x = int(round(font_size * 0.85))
    pad_y = int(round(font_size * 0.42))
    gap = int(round(font_size * 0.42))
    pw = pad_x * 2 + ico_sz + gap + tw
    ph = font_size + pad_y * 2
    x0 = center_x - pw // 2
    y0 = top_y

    bg = pal.sticker_bg if is_sticker else pal.pill_bg
    fg = pal.sticker_text if is_sticker else pal.pill_text
    border = pal.sticker_bg if is_sticker else pal.pill_border

    if is_sticker:
        sh = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
        ImageDraw.Draw(sh).rounded_rectangle((x0, y0 + 6, x0 + pw, y0 + ph + 8), radius=ph // 2, fill=(0, 0, 0, 95))
        canvas = Image.alpha_composite(canvas, sh.filter(ImageFilter.GaussianBlur(10)))
        d = ImageDraw.Draw(canvas)

    d.rounded_rectangle(
        (x0, y0, x0 + pw, y0 + ph),
        radius=ph // 2,
        fill=(*bg, 248),
        outline=(*border, 255),
        width=max(2, font_size // 12),
    )
    ico = draw_vector_badge_icon(icon_kind, ico_sz, fg)
    canvas.alpha_composite(ico, (x0 + pad_x, y0 + (ph - ico_sz) // 2))
    d.text((x0 + pad_x + ico_sz + gap, y0 + pad_y - 2), text, font=f, fill=(*fg, 255))
    return canvas


def render_phone_card(spec: dict, locale: str, idx: int, out_path: Path):
    W, H = 1080, 1920
    pal: Palette = spec["palette"]
    canvas = make_background(W, H, pal, idx)

    pill = spec["pill_vi"] if locale == "vi" else spec["pill_en"]
    line1 = spec["h1_vi"] if locale == "vi" else spec["h1_en"]
    line2 = spec["h2_vi"] if locale == "vi" else spec["h2_en"]
    sub = spec["sub_vi"] if locale == "vi" else spec["sub_en"]
    sticker = spec["st_vi"] if locale == "vi" else spec["st_en"]

    # Brand mini icon + pill header
    canvas = draw_pill_with_icon(canvas, W // 2, 46, pill, spec["icon"], pal, font_size=26)
    d = ImageDraw.Draw(canvas)

    # Auto-fit 2-line bold headline
    h_size = 64
    while h_size > 40:
        fh = load_font(h_size, bold=True)
        if max(d.textlength(line1, font=fh), d.textlength(line2, font=fh)) <= 980:
            break
        h_size -= 2
    fh = load_font(h_size, bold=True)
    d.text(((W - d.textlength(line1, font=fh)) / 2, 118), line1, font=fh, fill=(*pal.ink, 255))
    d.text(((W - d.textlength(line2, font=fh)) / 2, 118 + h_size + 10), line2, font=fh, fill=(*pal.accent, 255))

    fs = load_font(30, bold=False)
    while d.textlength(sub, font=fs) > 980 and fs.size > 22:
        fs = load_font(fs.size - 1, bold=False)
    sub_y = 118 + (h_size + 10) * 2 + 10
    d.text(((W - d.textlength(sub, font=fs)) / 2, sub_y), sub, font=fs, fill=(*pal.sub, 255))

    raw_dir = RAW_ROOT / locale / "phone"
    primary = Image.open(raw_dir / spec["src"]).convert("RGB")

    if spec["layout"] == "portrait":
        # Tall phone bezel occupying >80% height below header
        bx0, by0, bx1, by1 = 96, 336, W - 96, 1848
        canvas = paste_bezel_frame(canvas, primary, (bx0, by0, bx1, by1), pal, corner_radius=46, bezel_px=12)
        if spec.get("inset_src"):
            inset = Image.open(raw_dir / spec["inset_src"]).convert("RGB")
            # Crisp secondary floating card (e.g. Classical Slotted Headstock or 29k/290k Pro Card)
            crop_box = spec.get("inset_crop")
            if crop_box:
                iw, ih = inset.size
                inset = inset.crop((int(iw * crop_box[0]), int(ih * crop_box[1]), int(iw * crop_box[2]), int(ih * crop_box[3])))
            canvas = paste_bezel_frame(canvas, inset, (592, 1285, 1024, 1765), pal, corner_radius=30, bezel_px=8)
        canvas = draw_pill_with_icon(canvas, W // 2, 1824, sticker, spec["icon"], pal, font_size=27, is_sticker=True)
    else:
        # Full uncropped 20:9 panoramic landscape phone bezel on top + zoomed feature focus card below!
        canvas = paste_bezel_frame(canvas, primary, (34, 354, W - 34, 828), pal, corner_radius=30, bezel_px=9)
        clean_p = clean_crop_android_capture(primary)
        pw, ph = clean_p.size
        fx0, fy0, fx1, fy1 = spec.get("focus_crop", (0.18, 0.08, 0.96, 0.94))
        zoom_crop = clean_p.crop((int(pw * fx0), int(ph * fy0), int(pw * fx1), int(ph * fy1)))
        zw, zh = W - 104, 884
        target_ratio = zw / zh
        sr = zoom_crop.width / zoom_crop.height
        if sr > target_ratio:
            nw = int(round(zoom_crop.height * target_ratio))
            l0 = (zoom_crop.width - nw) // 2
            zoom_crop = zoom_crop.crop((l0, 0, l0 + nw, zoom_crop.height))
        else:
            nh = int(round(zoom_crop.width / target_ratio))
            t0 = (zoom_crop.height - nh) // 2
            zoom_crop = zoom_crop.crop((0, t0, zoom_crop.width, t0 + nh))

        zx0, zy0, zx1, zy1 = 52, 884, W - 52, 1768
        sh = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
        ImageDraw.Draw(sh).rounded_rectangle((zx0 - 10, zy0 + 10, zx1 + 10, zy1 + 22), radius=40, fill=(4, 10, 22, 110))
        canvas = Image.alpha_composite(canvas, sh.filter(ImageFilter.GaussianBlur(22)))
        d = ImageDraw.Draw(canvas)
        d.rounded_rectangle((zx0 - 8, zy0 - 8, zx1 + 8, zy1 + 8), radius=36, fill=(*pal.bezel_fill, 255), outline=(*pal.accent, 220), width=3)
        canvas.alpha_composite(rounded_rgba(zoom_crop.resize((zw, zh), Image.Resampling.LANCZOS), 28), (zx0, zy0))
        canvas = draw_pill_with_icon(canvas, W // 2, 1806, sticker, spec["icon"], pal, font_size=27, is_sticker=True)

    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.convert("RGB").save(out_path, format="PNG", optimize=True)


def render_tablet_card(spec: dict, locale: str, form: str, idx: int, out_path: Path):
    W, H = (1920, 1200) if form == "tablet-7" else (2560, 1600)
    scale = W / 1920.0
    pal: Palette = spec["palette"]
    canvas = make_background(W, H, pal, idx + 3)

    pill = spec["pill_vi"] if locale == "vi" else spec["pill_en"]
    headline = spec["h_vi"] if locale == "vi" else spec["h_en"]
    accent_tail = spec["ha_vi"] if locale == "vi" else spec["ha_en"]
    sticker = spec["st_vi"] if locale == "vi" else spec["st_en"]

    # Top compact header so the live Android Tablet UI fills ~83% of the 16:10 canvas!
    icon_sz = int(round(56 * scale))
    app_ico = rounded_rgba(Image.open(ICON_PATH).resize((icon_sz, icon_sz), Image.Resampling.LANCZOS), int(round(14 * scale)))
    margin_x = int(round(88 * scale))
    top_y = int(round(28 * scale))
    canvas.alpha_composite(app_ico, (margin_x, top_y + int(round(6 * scale))))

    d = ImageDraw.Draw(canvas)
    pill_font_sz = int(round(22 * scale))
    f_pill = load_font(pill_font_sz, bold=True)
    pw_txt = int(round(d.textlength(pill, font=f_pill)))
    pill_total_w = pw_txt + int(round(135 * scale))

    h_sz = int(round(46 * scale))
    full_line = f"{headline} · {accent_tail}"
    max_headline_w = W - margin_x * 2 - icon_sz - pill_total_w - int(round(56 * scale))
    while h_sz > int(26 * scale):
        fh = load_font(h_sz, bold=True)
        if d.textlength(full_line, font=fh) <= max_headline_w:
            break
        h_sz -= 2
    fh = load_font(h_sz, bold=True)
    tx = margin_x + icon_sz + int(round(20 * scale))
    ty = top_y + int(round(12 * scale))
    d.text((tx, ty), headline + " · ", font=fh, fill=(*pal.ink, 255))
    w1 = d.textlength(headline + " · ", font=fh)
    d.text((tx + w1, ty), accent_tail, font=fh, fill=(*pal.accent, 255))

    # Top-right badge pill
    canvas = draw_pill_with_icon(
        canvas,
        W - margin_x - (pw_txt // 2) - int(round(48 * scale)),
        top_y + int(round(10 * scale)),
        pill,
        spec["icon"],
        pal,
        font_size=pill_font_sz,
    )

    # Large widescreen tablet bezel (>82% canvas fill!)
    raw_dir = RAW_ROOT / locale / form
    shot = Image.open(raw_dir / spec["src"]).convert("RGB")
    bx0 = int(round(78 * scale))
    by0 = int(round(114 * scale))
    bx1 = W - bx0
    by1 = H - int(round(42 * scale))
    canvas = paste_bezel_frame(
        canvas,
        shot,
        (bx0, by0, bx1, by1),
        pal,
        corner_radius=int(round(34 * scale)),
        bezel_px=int(round(11 * scale)),
    )

    # Bottom-right floating vector sticker
    st_font_sz = int(round(23 * scale))
    f_st = load_font(st_font_sz, bold=True)
    d = ImageDraw.Draw(canvas)
    stw = int(round(d.textlength(sticker, font=f_st)))
    canvas = draw_pill_with_icon(
        canvas,
        W - bx0 - (stw // 2) - int(round(68 * scale)),
        H - int(round(74 * scale)),
        sticker,
        spec["icon"],
        pal,
        font_size=st_font_sz,
        is_sticker=True,
    )

    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.convert("RGB").save(out_path, format="PNG", optimize=True)


PHONE_SPECS = [
    {
        "slug": "01-luthier-tuner",
        "src": "01_tuner_acoustic.png",
        "inset_src": "01b_tuner_classical.png",
        "inset_crop": (0.04, 0.49, 0.96, 0.89),
        "layout": "portrait",
        "palette": PAL_STUDIO_NAVY,
        "icon": "tuner",
        "pill_vi": "BẮT MICRO CHUẨN PHÒNG THU · 100% OFFLINE",
        "pill_en": "STUDIO MIC TUNER · 100% OFFLINE",
        "h1_vi": "Lên Dây Chuẩn Xác",
        "h2_vi": "Acoustic & Classical",
        "h1_en": "Precision Mic Tuner",
        "h2_en": "Acoustic & Classical",
        "sub_vi": "Cần đàn gỗ thật trực quan · Tự động nhận diện từng dây E A D G B E",
        "sub_en": "Sculpted luthier headstocks · Auto-detects every string instantly",
        "st_vi": "Chuẩn từng Cent · 6 chế độ dây",
        "st_en": "Sub-cent accuracy · 6 tunings",
    },
    {
        "slug": "02-roadmap-90-days",
        "src": "02_learn_home.png",
        "layout": "portrait",
        "palette": PAL_CLEAN_DAYLIGHT,
        "icon": "flame",
        "pill_vi": "LỘ TRÌNH 90 NGÀY · TỪ CON SỐ 0",
        "pill_en": "90-DAY ROADMAP · ZERO TO SONGS",
        "h1_vi": "65 Bài Học Bài Bản",
        "h2_vi": "Thắp Lửa Mỗi Ngày",
        "h1_en": "65 Step-by-Step Lessons",
        "h2_en": "Build Your Daily Streak",
        "sub_vi": "Chia nhỏ 7 chương từ Hợp âm, Nhịp quạt đến Fingerstyle & Ôn 30 giây",
        "sub_en": "7 structured chapters from first chords to Fingerstyle & 30s warmups",
        "st_vi": "Học 15 phút mỗi ngày",
        "st_en": "15-minute daily sessions",
    },
    {
        "slug": "03-3d-hand-coach",
        "src": "03_hand3d_chords.png",
        "layout": "landscape_focus",
        "focus_crop": (0.37, 0.14, 0.98, 0.95),
        "palette": PAL_WARM_LUTHIER,
        "icon": "hand",
        "pill_vi": "MÔ PHỎNG BÀN TAY 3D · XOAY 360°",
        "pill_en": "360° INTERACTIVE 3D HAND COACH",
        "h1_vi": "Nhìn Rõ Từng Ngón",
        "h2_vi": "Xoay 3D Mọi Góc Độ",
        "h1_en": "See Every Finger Angle",
        "h2_en": "Rotate 360° in Real 3D",
        "sub_vi": "Tô màu từng đốt ngón tay · Cứu nguy hợp âm chặn bằng nút Thế bấm dễ",
        "sub_en": "Color-coded finger rings · One-tap easy voicings for tough barre chords",
        "st_vi": "18 hợp âm cốt lõi + Capo 0–7",
        "st_en": "18 core chords + Virtual Capo",
    },
    {
        "slug": "04-live-ai-tutor",
        "src": "04_ai_tutor_pinpoint.png",
        "layout": "landscape_focus",
        "focus_crop": (0.04, 0.24, 0.63, 0.96),
        "palette": PAL_SAKURA_TUTOR,
        "icon": "mic",
        "pill_vi": "GIA SƯ AI NGHE ĐÀN TRỰC TIẾP",
        "pill_en": "REAL-TIME OFFLINE AI GUITAR TUTOR",
        "h1_vi": "Bấm Tịt Hay Rè Phím?",
        "h2_vi": "AI Chỉ Thẳng Dây Sai",
        "h1_en": "Muted or Buzzing String?",
        "h2_en": "AI Pinpoints It Live",
        "sub_vi": "Phân tích đa âm Chromagram ngay trên máy · Hướng dẫn dựng vuông đầu ngón",
        "sub_en": "On-device polyphonic Chromagram · Instant finger-arch posture guidance",
        "st_vi": "Nhận diện cả 6 dây cùng lúc",
        "st_en": "Polyphonic 6-string analysis",
    },
    {
        "slug": "05-3d-note-highway",
        "src": "05_highway_3d.png",
        "layout": "landscape_focus",
        "focus_crop": (0.10, 0.06, 0.98, 0.95),
        "palette": PAL_EMERALD_STAGE,
        "icon": "note",
        "pill_vi": "ĐƯỜNG BĂNG NỐT 3D · 60FPS MƯỢT MÀ",
        "pill_en": "60FPS 3D NOTE HIGHWAY & PHRASE LOOP",
        "h1_vi": "Nốt Chạy 3D Sống Động",
        "h2_vi": "Tập Từng Câu Dễ Nhớ",
        "h1_en": "Play in Flow on the",
        "h2_en": "3D Note Highway",
        "sub_vi": "Chờ bạn bấm đúng mới qua câu tiếp · Điều chỉnh tốc độ & lặp đoạn khó",
        "sub_en": "Guided 2-bar phrase mode · Tempo control, loop & 3D hand picture-in-picture",
        "st_vi": "Phản hồi thời gian thực 60fps",
        "st_en": "Real-time 60fps hit feedback",
    },
    {
        "slug": "06-fingerstyle-tab",
        "src": "06_fingerstyle_tab.png",
        "layout": "landscape_focus",
        "focus_crop": (0.04, 0.12, 0.96, 0.94),
        "palette": PAL_STUDIO_NAVY,
        "icon": "tab",
        "pill_vi": "BẢN TAB 6 DÂY CHUẨN FINGERSTYLE",
        "pill_en": "AUTHENTIC 6-STRING FINGERSTYLE TAB",
        "h1_vi": "Đọc TAB 6 Dây Dễ Hiểu",
        "h2_vi": "Slide · Hammer · Pull-Off",
        "h1_en": "Scrolling 6-Line TAB",
        "h2_en": "Slide · Hammer · Pull-Off",
        "sub_vi": "Chuyển mượt giữa Chế độ Dễ 3D và Bản TAB 6 dây chuyên nghiệp một chạm",
        "sub_en": "Switch effortlessly between 3D Easy Highway and Pro 6-string TAB view",
        "st_vi": "Đầy đủ ký hiệu / H P Slap",
        "st_en": "Full / H P Slap techniques",
    },
    {
        "slug": "07-right-hand-rhythm",
        "src": "07_rhythm_capo.png",
        "layout": "portrait",
        "palette": PAL_CLEAN_DAYLIGHT,
        "icon": "note",
        "pill_vi": "TIẾT TẤU TAY PHẢI & KẸP CAPO ẢO",
        "pill_en": "RIGHT-HAND STRUMMING & VIRTUAL CAPO",
        "h1_vi": "Rải Âm & Quạt Chả",
        "h2_vi": "Ballad · Bolero · Surf",
        "h1_en": "Master Strumming",
        "h2_en": "Ballad · Bolero · Surf",
        "sub_vi": "Nhắc mũi tên lên xuống theo phách kèm chặt dây X · Dịch tông Capo tức thì",
        "sub_en": "Visual down/up beat arrows, percussive X slap mutes & instant Capo transpose",
        "st_vi": "6 điệu đệm hát + Spider Walk",
        "st_en": "6 rhythm styles + Spider Walk",
    },
    {
        "slug": "08-songs-and-pro",
        "src": "08_songs_library.png",
        "inset_src": "08b_paywall_pro.png",
        "inset_crop": (0.06, 0.20, 0.94, 0.80),
        "layout": "portrait",
        "palette": PAL_WARM_LUTHIER,
        "icon": "star",
        "pill_vi": "32 BẢN NHẠC & QUÉT ẢNH TẠO TAB",
        "pill_en": "32 MASTERPIECES & CAMERA TAB SCAN",
        "h1_vi": "Dân Ca · Nhạc Xuân",
        "h2_vi": "Cổ Điển & Quét TAB AI",
        "h1_en": "Folk · Classical Songs",
        "h2_en": "& Instant TAB Scanner",
        "sub_vi": "Học miễn phí mỗi ngày · Mở khóa Pro không giới hạn chỉ 29.000₫/tháng",
        "sub_en": "Learn free every day · Optional unlimited Pro with 7-day free trial",
        "st_vi": "Không quảng cáo · Chạy Offline",
        "st_en": "Zero ads · Works 100% Offline",
    },
]

TABLET_7_SPECS = [
    {
        "slug": "01-tablet7-luthier-tuner",
        "src": "01_tuner_split.png",
        "palette": PAL_STUDIO_NAVY,
        "icon": "tuner",
        "pill_vi": "TỐI ƯU TABLET 7 INCH",
        "pill_en": "7-INCH TABLET SPLIT VIEW",
        "h_vi": "Tuner 2 Cột Trực Quan",
        "ha_vi": "Acoustic & Classical",
        "h_en": "Split-Pane Luthier Tuner",
        "ha_en": "Acoustic & Classical",
        "st_vi": "Chuẩn từng Cent · 100% Offline",
        "st_en": "Sub-cent accuracy · Offline",
    },
    {
        "slug": "02-tablet7-3d-hand-studio",
        "src": "02_hand3d_studio.png",
        "palette": PAL_WARM_LUTHIER,
        "icon": "hand",
        "pill_vi": "BÀN TAY 3D XOAY 360°",
        "pill_en": "360° 3D HAND STUDIO",
        "h_vi": "18 Hợp Âm & Kẹp Capo",
        "ha_vi": "Nhìn Rõ Từng Đốt Ngón",
        "h_en": "18 Chords & Virtual Capo",
        "ha_en": "360° Biomechanical Hand",
        "st_vi": "Đổi thế bấm dễ 1 chạm",
        "st_en": "Easy barre chord rescue",
    },
    {
        "slug": "03-tablet7-3d-highway",
        "src": "03_highway_3d.png",
        "palette": PAL_EMERALD_STAGE,
        "icon": "note",
        "pill_vi": "SÂN KHẤU 3D 60FPS",
        "pill_en": "60FPS 3D STAGE",
        "h_vi": "Đường Băng Nốt 3D",
        "ha_vi": "Gia Sư AI Chấm Trực Tiếp",
        "h_en": "Widescreen 3D Note Highway",
        "ha_en": "Live Mic AI Feedback",
        "st_vi": "Tập từng câu 2 ô nhịp",
        "st_en": "Guided 2-bar phrase loop",
    },
    {
        "slug": "04-tablet7-roadmap-dashboard",
        "src": "04_learn_dashboard.png",
        "palette": PAL_CLEAN_DAYLIGHT,
        "icon": "flame",
        "pill_vi": "GIAO DIỆN ĐA CỘT",
        "pill_en": "MULTI-COLUMN DASHBOARD",
        "h_vi": "Lộ Trình 90 Ngày",
        "ha_vi": "65 Bài Học & Quick Tuner",
        "h_en": "90-Day Guitar Roadmap",
        "ha_en": "65 Lessons & Quick Tuner",
        "st_vi": "Ôn bài cũ 30 giây mỗi ngày",
        "st_en": "30-second daily warmups",
    },
    {
        "slug": "05-tablet7-fingerstyle-tab",
        "src": "05_fingerstyle_tab.png",
        "palette": PAL_SAKURA_TUTOR,
        "icon": "tab",
        "pill_vi": "FINGERSTYLE TAB 6 DÂY",
        "pill_en": "6-STRING FINGERSTYLE TAB",
        "h_vi": "Bản TAB 6 Dây Màn Rộng",
        "ha_vi": "Slide · Hammer · Pull-Off",
        "h_en": "Scrolling 6-Line Guitar TAB",
        "ha_en": "Slide · Hammer · Pull-Off",
        "st_vi": "Cửa sổ Tay 3D song song",
        "st_en": "Synced 3D Hand PiP view",
    },
    {
        "slug": "06-tablet7-songs-scanner",
        "src": "06_songs_library.png",
        "palette": PAL_STUDIO_NAVY,
        "icon": "star",
        "pill_vi": "32 BẢN NHẠC & QUÉT TAB",
        "pill_en": "32 SONGS & TAB SCANNER",
        "h_vi": "Dân Ca, Nhạc Xuân, Cổ Điển",
        "ha_vi": "& Quét Ảnh Tạo TAB",
        "h_en": "Folk to Classical Repertoire",
        "ha_en": "& Camera TAB Scanner",
        "st_vi": "Không quảng cáo · Offline",
        "st_en": "Ad-free · Offline DSP",
    },
]

TABLET_10_SPECS = [
    {
        "slug": "01-tablet10-3d-hand-studio",
        "src": "01_hand3d_studio.png",
        "palette": PAL_WARM_LUTHIER,
        "icon": "hand",
        "pill_vi": "STUDIO MÀN HÌNH LỚN 10 INCH",
        "pill_en": "10-INCH WIDESCREEN STUDIO",
        "h_vi": "Bàn Tay 3D Xoay 360°",
        "ha_vi": "18 Hợp Âm & Dịch Tông Capo",
        "h_en": "360° 3D Hand Studio",
        "ha_en": "18 Chords & Instant Capo",
        "st_vi": "Soi rõ vòm ngón tay trái",
        "st_en": "Inspect finger arch & posture",
    },
    {
        "slug": "02-tablet10-classical-tuner",
        "src": "02_tuner_split.png",
        "palette": PAL_STUDIO_NAVY,
        "icon": "tuner",
        "pill_vi": "CẦN ĐÀN KHOÉT RÃNH & GỖ THẬT",
        "pill_en": "CLASSICAL & ACOUSTIC HEADSTOCKS",
        "h_vi": "Lên Dây Phòng Thu 2 Cột",
        "ha_vi": "Classical & Acoustic",
        "h_en": "Dual-Column Chromatic Tuner",
        "ha_en": "Classical & Acoustic",
        "st_vi": "Bắt micro chuẩn từng Cent",
        "st_en": "Real-time YIN pitch engine",
    },
    {
        "slug": "03-tablet10-3d-highway-stage",
        "src": "03_highway_3d.png",
        "palette": PAL_EMERALD_STAGE,
        "icon": "note",
        "pill_vi": "SÂN KHẤU 3D 60FPS SẮC NÉT",
        "pill_en": "WIDESCREEN 60FPS 3D HIGHWAY",
        "h_vi": "Đường Băng Nốt 3D & Đệm Hát",
        "ha_vi": "Gia Sư AI Nghe Đàn Thật",
        "h_en": "3D Note Highway & Strumming",
        "ha_en": "Real-Time Mic AI Tutor",
        "st_vi": "Chỉ thẳng dây tịt & rè phím",
        "st_en": "Pinpoints muted strings live",
    },
    {
        "slug": "04-tablet10-curriculum-arena",
        "src": "04_learn_dashboard.png",
        "palette": PAL_CLEAN_DAYLIGHT,
        "icon": "flame",
        "pill_vi": "BẢNG HỌC ĐA CỘT 10 INCH",
        "pill_en": "10-INCH MULTI-COLUMN LEARN HUB",
        "h_vi": "7 Chương · 65 Bài Học",
        "ha_vi": "Lộ Trình Tự Học 90 Ngày",
        "h_en": "7 Chapters · 65 Lessons",
        "ha_en": "Structured 90-Day Curriculum",
        "st_vi": "Chuỗi lửa & Sao kỹ năng",
        "st_en": "Daily streak & 3-star mastery",
    },
    {
        "slug": "05-tablet10-fingerstyle-tab",
        "src": "05_fingerstyle_tab.png",
        "palette": PAL_SAKURA_TUTOR,
        "icon": "tab",
        "pill_vi": "BẢN TAB 6 DÂY ĐỘ PHÂN GIẢI CAO",
        "pill_en": "HIGH-DPI 6-LINE FINGERSTYLE TAB",
        "h_vi": "Đọc TAB 6 Dây Chuyên Nghiệp",
        "ha_vi": "Für Elise · Dân Ca · Cổ Điển",
        "h_en": "Pro 6-String Fingerstyle TAB",
        "ha_en": "Für Elise · Folk · Classical",
        "st_vi": "Hỗ trợ Slide / Hammer H / Pull P",
        "st_en": "Slide / Hammer-on / Pull-off",
    },
    {
        "slug": "06-tablet10-repertoire-pro",
        "src": "06_songs_library.png",
        "palette": PAL_STUDIO_NAVY,
        "icon": "star",
        "pill_vi": "THƯ VIỆN TÁC PHẨM & QUÉT TAB",
        "pill_en": "SONG LIBRARY & CAMERA OMR",
        "h_vi": "32 Bản Nhạc Chọn Lọc",
        "ha_vi": "& Quét Ảnh Sang TAB Guitar",
        "h_en": "32 Curated Guitar Pieces",
        "ha_en": "& Instant Photo-to-TAB Scan",
        "st_vi": "Pro chỉ 29k/tháng · 290k/năm",
        "st_en": "7-day free trial · Zero ads",
    },
]


def main():
    # Clean stale loose phone screenshots in root Screenshots/ directory
    for loose in OUT_ROOT.glob("*.png"):
        loose.unlink()

    total_written = 0
    for locale in ("vi", "en-US"):
        # Clear target subfolders so no old 5-card / unframed files linger
        for sub in ("phone", "tablet-7", "tablet-10"):
            d = OUT_ROOT / locale / sub
            d.mkdir(parents=True, exist_ok=True)
            for old in d.glob("*.png"):
                old.unlink()

        for idx, spec in enumerate(PHONE_SPECS, start=1):
            out = OUT_ROOT / locale / "phone" / f"{spec['slug']}.png"
            render_phone_card(spec, locale, idx, out)
            total_written += 1

        for idx, spec in enumerate(TABLET_7_SPECS, start=1):
            out = OUT_ROOT / locale / "tablet-7" / f"{spec['slug']}.png"
            render_tablet_card(spec, locale, "tablet-7", idx, out)
            total_written += 1

        for idx, spec in enumerate(TABLET_10_SPECS, start=1):
            out = OUT_ROOT / locale / "tablet-10" / f"{spec['slug']}.png"
            render_tablet_card(spec, locale, "tablet-10", idx, out)
            total_written += 1

        print(f"[screenshots] {locale}: 8 phone + 6 tablet-7 + 6 tablet-10 ready.")

    # Verify every single generated PNG
    for locale in ("vi", "en-US"):
        for form, expected_n, expected_sz in [
            ("phone", 8, (1080, 1920)),
            ("tablet-7", 6, (1920, 1200)),
            ("tablet-10", 6, (2560, 1600)),
        ]:
            files = sorted((OUT_ROOT / locale / form).glob("*.png"))
            assert len(files) == expected_n, f"{locale}/{form}: expected {expected_n}, got {len(files)}"
            for f in files:
                with Image.open(f) as im:
                    assert im.mode == "RGB" and im.size == expected_sz, f"{f}: {im.mode} {im.size}"
                    im.verify()

    print(f"[screenshots] All {total_written} Google Play Store screenshots verified (RGB, exact dimensions)!")


if __name__ == "__main__":
    main()
