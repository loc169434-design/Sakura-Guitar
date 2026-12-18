#!/usr/bin/env python3
"""
Google Play Store Single-Screen Clean US Minimalist Screenshot Studio for Sakura Guitar 1.0.

Produces 40 crisp, policy-compliant RGB PNG Play Store screenshots across all 3
Google Play Console form factors in Vietnamese (`vi`) and US English (`en-US`):
  1. Android Phone (`phone/`):
       - Cards 01..04: 1080x1920 (9:16 portrait, 1 uncropped phone screen each)
       - Cards 05..08: 1920x1080 (16:9 landscape, 1 uncropped horizontal phone screen each)
  2. Android 7-inch Tablet (`tablet-7/`, 1920x1200, 16:10)   -> 6 single-screen cards x 2
  3. Android 10-inch Tablet (`tablet-10/`, 2560x1600, 16:10) -> 6 single-screen cards x 2

Design rules:
  - Strictly 1 authentic device screen per image (0 PiP insets, 0 double-stacked crops)
  - Zero-crop aspect-preserving fit: 100% of app UI & bottom nav visible, 0 overlapping stickers
  - Clean US Minimalist Daylight backdrops + Be Vietnam Pro typography (flawless VI/EN glyphs)
"""
from __future__ import annotations

from dataclasses import dataclass
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont

REPO_ROOT = Path(__file__).resolve().parents[2]
RAW_ROOT = REPO_ROOT / "StoreAssets" / "Master" / "RawCaptures" / "android"
OUT_ROOT = REPO_ROOT / "StoreAssets" / "Google-PlayStore" / "Screenshots"
ICON_PATH = REPO_ROOT / "StoreAssets" / "Google-PlayStore" / "PlayStore-Icon-512x512.png"
STUDIO_FONTS = REPO_ROOT / "Tools" / "store" / "studio"


@dataclass(frozen=True)
class DaylightTheme:
    bg_top: tuple[int, int, int]
    bg_bottom: tuple[int, int, int]
    glow_a: tuple[int, int, int]
    glow_b: tuple[int, int, int]
    ink: tuple[int, int, int]
    accent: tuple[int, int, int]
    sub: tuple[int, int, int]
    bezel_fill: tuple[int, int, int]
    bezel_rim: tuple[int, int, int]


THEME_MINT_STUDIO = DaylightTheme(
    bg_top=(238, 249, 243),
    bg_bottom=(225, 241, 233),
    glow_a=(16, 185, 129),
    glow_b=(56, 189, 248),
    ink=(15, 23, 42),
    accent=(21, 128, 61),
    sub=(71, 85, 105),
    bezel_fill=(17, 24, 39),
    bezel_rim=(148, 163, 184),
)

THEME_ALABASTER = DaylightTheme(
    bg_top=(244, 246, 250),
    bg_bottom=(231, 236, 244),
    glow_a=(14, 165, 233),
    glow_b=(22, 163, 74),
    ink=(15, 23, 42),
    accent=(3, 105, 161),
    sub=(71, 85, 105),
    bezel_fill=(17, 24, 39),
    bezel_rim=(148, 163, 184),
)

THEME_WARM_IVORY = DaylightTheme(
    bg_top=(250, 246, 240),
    bg_bottom=(239, 232, 222),
    glow_a=(245, 158, 11),
    glow_b=(22, 163, 74),
    ink=(17, 24, 39),
    accent=(180, 83, 9),
    sub=(87, 83, 78),
    bezel_fill=(20, 18, 16),
    bezel_rim=(168, 162, 158),
)

THEME_SAKURA_BLUSH = DaylightTheme(
    bg_top=(251, 243, 246),
    bg_bottom=(241, 230, 236),
    glow_a=(244, 63, 94),
    glow_b=(16, 185, 129),
    ink=(17, 24, 39),
    accent=(190, 24, 93),
    sub=(71, 85, 105),
    bezel_fill=(17, 24, 39),
    bezel_rim=(161, 161, 170),
)


def load_font(size: int, weight: str = "heavy") -> ImageFont.FreeTypeFont:
    font_map = {
        "heavy": STUDIO_FONTS / "heavy.ttf",
        "bold": STUDIO_FONTS / "bold.ttf",
        "medium": STUDIO_FONTS / "medium.ttf",
    }
    primary = font_map.get(weight, STUDIO_FONTS / "bold.ttf")
    if primary.is_file():
        return ImageFont.truetype(str(primary), size=size)
    fallback = "/System/Library/Fonts/Supplemental/Arial Bold.ttf" if weight != "medium" else "/System/Library/Fonts/Supplemental/Arial.ttf"
    return ImageFont.truetype(fallback, size=size)


def make_clean_background(w: int, h: int, theme: DaylightTheme, seed: int) -> Image.Image:
    grad = Image.new("RGB", (1, h))
    for y in range(h):
        t = y / max(1, h - 1)
        r = int(theme.bg_top[0] * (1 - t) + theme.bg_bottom[0] * t)
        g = int(theme.bg_top[1] * (1 - t) + theme.bg_bottom[1] * t)
        b = int(theme.bg_top[2] * (1 - t) + theme.bg_bottom[2] * t)
        grad.putpixel((0, y), (r, g, b))
    base = grad.resize((w, h), Image.Resampling.BILINEAR).convert("RGBA")

    glow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    r1 = int(min(w, h) * 0.45)
    cx1 = int(w * (0.18 if seed % 2 == 0 else 0.82))
    cy1 = int(h * 0.14)
    gd.ellipse((cx1 - r1, cy1 - r1, cx1 + r1, cy1 + r1), fill=(*theme.glow_a, 24))

    r2 = int(min(w, h) * 0.42)
    cx2 = int(w * (0.84 if seed % 2 == 0 else 0.16))
    cy2 = int(h * 0.86)
    gd.ellipse((cx2 - r2, cy2 - r2, cx2 + r2, cy2 + r2), fill=(*theme.glow_b, 20))
    return Image.alpha_composite(base, glow.filter(ImageFilter.GaussianBlur(radius=max(60, min(w, h) // 10))))


def clean_crop_capture(img: Image.Image, form: str) -> Image.Image:
    """Remove only Android status bar, bottom home pill, and camera-cutout dead margin."""
    w, h = img.size
    if form == "phone_portrait":
        # 1080x2400 -> keep 100% of app header through bottom navigation bar
        return img.crop((0, int(round(h * 0.049)), w, int(round(h * 0.976))))
    if form == "phone_landscape":
        # 1920x1080 (16:9) has no camera-cutout margin; 2400x1080 (20:9) trims left cutout margin
        if w / max(1, h) < 2.0:
            return img.crop((0, int(round(h * 0.082)), w, int(round(h * 0.958))))
        return img.crop((int(round(w * 0.0575)), int(round(h * 0.084)), int(round(w * 0.992)), int(round(h * 0.960))))
    # 7-inch (1920x1200) and 10-inch (2560x1600) tablets
    return img.crop((0, int(round(h * 0.064)), w, int(round(h * 0.968))))


def rounded_rgba(img: Image.Image, radius: int) -> Image.Image:
    rgba = img.convert("RGBA")
    mask = Image.new("L", rgba.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, rgba.width - 1, rgba.height - 1), radius=radius, fill=255)
    rgba.putalpha(mask)
    return rgba


def paste_single_uncropped_device(
    canvas: Image.Image,
    clean_screen: Image.Image,
    bounds: tuple[int, int, int, int],
    theme: DaylightTheme,
    corner_radius: int,
    bezel_px: int,
) -> Image.Image:
    """Fit 100% of `clean_screen` inside `bounds` without cropping a single pixel of app UI."""
    bx0, by0, bx1, by1 = bounds
    avail_w = (bx1 - bx0) - bezel_px * 2
    avail_h = (by1 - by0) - bezel_px * 2

    src_ratio = clean_screen.width / clean_screen.height
    if avail_w / avail_h > src_ratio:
        fh = avail_h
        fw = int(round(fh * src_ratio))
    else:
        fw = avail_w
        fh = int(round(fw / src_ratio))

    x0 = bx0 + ((bx1 - bx0) - fw) // 2
    y0 = by0 + ((by1 - by0) - fh) // 2
    x1 = x0 + fw
    y1 = y0 + fh

    inner_radius = max(10, corner_radius - bezel_px)
    fitted = rounded_rgba(clean_screen.resize((fw, fh), Image.Resampling.LANCZOS), inner_radius)

    # Soft realistic studio shadow
    sh = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle(
        (x0 - bezel_px, y0 - bezel_px + 18, x1 + bezel_px, y1 + bezel_px + 26),
        radius=corner_radius + 4,
        fill=(15, 23, 42, 46),
    )
    out = Image.alpha_composite(canvas, sh.filter(ImageFilter.GaussianBlur(28)))

    d = ImageDraw.Draw(out)
    d.rounded_rectangle(
        (x0 - bezel_px - 2, y0 - bezel_px - 2, x1 + bezel_px + 2, y1 + bezel_px + 2),
        radius=corner_radius + 2,
        fill=(*theme.bezel_rim, 235),
    )
    d.rounded_rectangle(
        (x0 - bezel_px, y0 - bezel_px, x1 + bezel_px, y1 + bezel_px),
        radius=corner_radius,
        fill=(*theme.bezel_fill, 255),
    )
    out.alpha_composite(fitted, (x0, y0))
    return out


def fit_single_line(draw: ImageDraw.ImageDraw, text: str, start_size: int, min_size: int, max_w: int, weight: str):
    sz = start_size
    while sz > min_size:
        f = load_font(sz, weight=weight)
        if draw.textlength(text, font=f) <= max_w:
            return f
        sz -= 2
    return load_font(min_size, weight=weight)


def render_phone_card(spec: dict, locale: str, idx: int, out_path: Path):
    orientation = spec["orientation"]
    theme: DaylightTheme = spec["theme"]
    title = spec["title_vi"] if locale == "vi" else spec["title_en"]
    sub = spec["sub_vi"] if locale == "vi" else spec["sub_en"]

    raw_path = RAW_ROOT / locale / "phone" / spec["src"]
    raw_img = Image.open(raw_path).convert("RGB")

    if orientation == "portrait":
        W, H = 1080, 1920
        canvas = make_clean_background(W, H, theme, idx)
        d = ImageDraw.Draw(canvas)

        f_title = fit_single_line(d, title, start_size=58, min_size=40, max_w=960, weight="heavy")
        f_sub = fit_single_line(d, sub, start_size=30, min_size=22, max_w=960, weight="medium")

        tw = d.textlength(title, font=f_title)
        sw = d.textlength(sub, font=f_sub)
        d.text(((W - tw) / 2, 72), title, font=f_title, fill=(*theme.ink, 255))
        d.text(((W - sw) / 2, 72 + f_title.size + 16), sub, font=f_sub, fill=(*theme.sub, 255))

        clean_screen = clean_crop_capture(raw_img, "phone_portrait")
        canvas = paste_single_uncropped_device(
            canvas,
            clean_screen,
            bounds=(84, 246, W - 84, H - 56),
            theme=theme,
            corner_radius=48,
            bezel_px=14,
        )
    else:
        W, H = 1920, 1080
        canvas = make_clean_background(W, H, theme, idx)
        d = ImageDraw.Draw(canvas)

        f_title = fit_single_line(d, title, start_size=52, min_size=36, max_w=1720, weight="heavy")
        f_sub = fit_single_line(d, sub, start_size=28, min_size=21, max_w=1720, weight="medium")

        tw = d.textlength(title, font=f_title)
        sw = d.textlength(sub, font=f_sub)
        d.text(((W - tw) / 2, 42), title, font=f_title, fill=(*theme.ink, 255))
        d.text(((W - sw) / 2, 42 + f_title.size + 12), sub, font=f_sub, fill=(*theme.sub, 255))

        clean_screen = clean_crop_capture(raw_img, "phone_landscape")
        canvas = paste_single_uncropped_device(
            canvas,
            clean_screen,
            bounds=(88, 190, W - 88, H - 44),
            theme=theme,
            corner_radius=40,
            bezel_px=13,
        )

    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.convert("RGB").save(out_path, format="PNG", optimize=True)


def render_tablet_card(spec: dict, locale: str, form: str, idx: int, out_path: Path):
    W, H = (1920, 1200) if form == "tablet-7" else (2560, 1600)
    scale = W / 1920.0
    theme: DaylightTheme = spec["theme"]

    title = spec["title_vi"] if locale == "vi" else spec["title_en"]
    sub = spec["sub_vi"] if locale == "vi" else spec["sub_en"]

    canvas = make_clean_background(W, H, theme, idx + 4)
    icon_sz = int(round(54 * scale))
    margin_x = int(round(88 * scale))
    top_y = int(round(32 * scale))
    app_ico = rounded_rgba(
        Image.open(ICON_PATH).resize((icon_sz, icon_sz), Image.Resampling.LANCZOS),
        int(round(13 * scale)),
    )
    canvas.alpha_composite(app_ico, (margin_x, top_y))

    d = ImageDraw.Draw(canvas)
    max_text_w = W - margin_x * 2 - icon_sz - int(round(24 * scale))
    full_line = f"{title}  —  {sub}"
    f_head = fit_single_line(
        d,
        full_line,
        start_size=int(round(40 * scale)),
        min_size=int(round(24 * scale)),
        max_w=max_text_w,
        weight="heavy",
    )
    f_sub = load_font(max(int(round(22 * scale)), int(round(f_head.size * 0.78))), weight="medium")

    tx = margin_x + icon_sz + int(round(20 * scale))
    ty = top_y + max(0, (icon_sz - f_head.size) // 2 - int(round(2 * scale)))
    d.text((tx, ty), title, font=f_head, fill=(*theme.ink, 255))
    w_title = d.textlength(title, font=f_head)
    ty_sub = ty + (f_head.size - f_sub.size)
    d.text((tx + w_title, ty_sub), f"  ·  {sub}", font=f_sub, fill=(*theme.sub, 255))

    raw_img = Image.open(RAW_ROOT / locale / form / spec["src"]).convert("RGB")
    clean_screen = clean_crop_capture(raw_img, form)
    canvas = paste_single_uncropped_device(
        canvas,
        clean_screen,
        bounds=(
            int(round(72 * scale)),
            int(round(112 * scale)),
            W - int(round(72 * scale)),
            H - int(round(38 * scale)),
        ),
        theme=theme,
        corner_radius=int(round(34 * scale)),
        bezel_px=int(round(12 * scale)),
    )

    out_path.parent.mkdir(parents=True, exist_ok=True)
    canvas.convert("RGB").save(out_path, format="PNG", optimize=True)


PHONE_SPECS = [
    {
        "slug": "01-luthier-tuner",
        "src": "01_tuner_acoustic.png",
        "orientation": "portrait",
        "theme": THEME_MINT_STUDIO,
        "title_vi": "Lên Dây Chuẩn Từng Cent",
        "sub_vi": "Nhận diện tự động 6 dây Acoustic & Classical qua micro",
        "title_en": "Precision Guitar Tuner",
        "sub_en": "Auto-detects all 6 Acoustic & Classical strings via mic",
    },
    {
        "slug": "02-roadmap-90-days",
        "src": "02_learn_home.png",
        "orientation": "portrait",
        "theme": THEME_ALABASTER,
        "title_vi": "Lộ Trình 65 Bài Học Từ Số 0",
        "sub_vi": "Từ hợp âm mở đầu tiên đến đệm hát & Fingerstyle",
        "title_en": "65 Step-by-Step Lessons",
        "sub_en": "Structured path from your first open chords to Fingerstyle",
    },
    {
        "slug": "03-right-hand-rhythm",
        "src": "07_rhythm_capo.png",
        "orientation": "portrait",
        "theme": THEME_WARM_IVORY,
        "title_vi": "Đệm Hát Rải Âm & Quạt Chả",
        "sub_vi": "Mũi tên dẫn phách lên xuống, chặt dây X & dịch tông Capo",
        "title_en": "Strumming & Rhythm Coach",
        "sub_en": "Visual beat arrows, percussive X mutes & virtual Capo",
    },
    {
        "slug": "04-songs-and-scanner",
        "src": "08_songs_library.png",
        "orientation": "portrait",
        "theme": THEME_SAKURA_BLUSH,
        "title_vi": "32 Bản Nhạc & Quét Ảnh TAB",
        "sub_vi": "Dân ca Việt Nam, nhạc cổ điển & nhập ảnh/PDF bản nhạc",
        "title_en": "32 Songs & TAB Scanner",
        "sub_en": "Folk, classical studies & on-device photo/PDF TAB import",
    },
    {
        "slug": "05-live-ai-tutor",
        "src": "04_ai_tutor_pinpoint.png",
        "orientation": "landscape",
        "theme": THEME_SAKURA_BLUSH,
        "title_vi": "AI Nghe Đàn · Chỉ Rõ Dây Bị Tịt",
        "sub_vi": "Phân tích cả 6 dây trực tiếp trên máy và nhắc cách dựng ngón",
        "title_en": "Pinpoints Muted Strings Live",
        "sub_en": "On-device polyphonic mic analysis with instant finger-arch tips",
    },
    {
        "slug": "06-3d-note-highway",
        "src": "05_highway_3d.png",
        "orientation": "landscape",
        "theme": THEME_MINT_STUDIO,
        "title_vi": "Đường Chạy Nốt 3D · Tập Từng Câu",
        "sub_vi": "Chờ bạn gảy đúng mới chạy tiếp, chỉnh tốc độ & chấm độ mượt",
        "title_en": "60fps 3D Note Highway",
        "sub_en": "Wait Mode, 2-bar phrase loops, tempo control & smoothness score",
    },
    {
        "slug": "07-3d-hand-coach",
        "src": "03_hand3d_chords.png",
        "orientation": "landscape",
        "theme": THEME_WARM_IVORY,
        "title_vi": "Bàn Tay 3D Xoay 360° Trực Quan",
        "sub_vi": "Soi rõ góc bấm 18 hợp âm cốt lõi, ảnh tay thật & kẹp Capo",
        "title_en": "360° Interactive 3D Hand",
        "sub_en": "Inspect finger angles across 18 core chords, real photos & Capo",
    },
    {
        "slug": "08-fingerstyle-tab",
        "src": "06_fingerstyle_tab.png",
        "orientation": "landscape",
        "theme": THEME_ALABASTER,
        "title_vi": "Đọc TAB Guitar 6 Dây Chuẩn Xác",
        "sub_vi": "Đầy đủ kỹ thuật Slide, Hammer-on, Pull-off kèm tay 3D song song",
        "title_en": " Authentic 6-String Guitar TAB".strip(),
        "sub_en": "Scrolling TAB with Slide, Hammer-on, Pull-off & synced 3D hand",
    },
]

TABLET_7_SPECS = [
    {
        "slug": "01-tablet7-luthier-tuner",
        "src": "01_tuner_split.png",
        "theme": THEME_MINT_STUDIO,
        "title_vi": "Tuner 2 Cột Trực Quan",
        "sub_vi": "Chuẩn từng Cent cho Acoustic & Classical",
        "title_en": "Split-View Guitar Tuner",
        "sub_en": "Cent-level accuracy for Acoustic & Classical",
    },
    {
        "slug": "02-tablet7-3d-hand-studio",
        "src": "02_hand3d_studio.png",
        "theme": THEME_WARM_IVORY,
        "title_vi": "Bàn Tay 3D Xoay 360°",
        "sub_vi": "18 hợp âm cốt lõi, ảnh tay thật & dịch tông Capo",
        "title_en": "360° 3D Chord Hand Studio",
        "sub_en": "18 core chords, real photos & virtual Capo",
    },
    {
        "slug": "03-tablet7-3d-highway",
        "src": "03_highway_3d.png",
        "theme": THEME_MINT_STUDIO,
        "title_vi": "Đường Chạy Nốt 3D 60fps",
        "sub_vi": "Phản hồi tiếng đàn qua micro & tập từng câu 2 ô nhịp",
        "title_en": "Widescreen 3D Note Highway",
        "sub_en": "Live mic feedback & guided 2-bar phrase practice",
    },
    {
        "slug": "04-tablet7-roadmap-dashboard",
        "src": "04_learn_dashboard.png",
        "theme": THEME_ALABASTER,
        "title_vi": "Lộ Trình 65 Bài Học Đa Cột",
        "sub_vi": "Tối ưu màn hình lớn với lên dây nhanh & nhắc tập",
        "title_en": "65-Lesson Multi-Column Hub",
        "sub_en": "Built for tablets with quick tuner & daily reminders",
    },
    {
        "slug": "05-tablet7-fingerstyle-tab",
        "src": "05_fingerstyle_tab.png",
        "theme": THEME_SAKURA_BLUSH,
        "title_vi": "Bản TAB 6 Dây Màn Hình Rộng",
        "sub_vi": "Ký hiệu Fingerstyle rõ nét kèm cửa sổ tay 3D",
        "title_en": "Widescreen 6-String Guitar TAB",
        "sub_en": "Crisp Fingerstyle notation with synced 3D hand",
    },
    {
        "slug": "06-tablet7-songs-scanner",
        "src": "06_songs_library.png",
        "theme": THEME_WARM_IVORY,
        "title_vi": "32 Bản Nhạc & Quét Ảnh TAB",
        "sub_vi": "Dân ca, nhạc cổ điển & nhận diện TAB ngay trên máy",
        "title_en": "32 Songs & On-Device TAB Scan",
        "sub_en": "Folk, classical pieces & offline photo/PDF TAB import",
    },
]

TABLET_10_SPECS = [
    {
        "slug": "01-tablet10-3d-hand-studio",
        "src": "01_hand3d_studio.png",
        "theme": THEME_WARM_IVORY,
        "title_vi": "Phòng Tập Hợp Âm 3D 10 Inch",
        "sub_vi": "Xoay 360° soi rõ từng đốt ngón tay & kẹp Capo",
        "title_en": "10-Inch 3D Chord Hand Studio",
        "sub_en": "Rotate 360° to inspect finger arch & Capo voicings",
    },
    {
        "slug": "02-tablet10-classical-tuner",
        "src": "02_tuner_split.png",
        "theme": THEME_MINT_STUDIO,
        "title_vi": "Tuner Đầu Đàn Classical & Acoustic",
        "sub_vi": "Giao diện 2 cột sắc nét, bắt micro ngoại tuyến",
        "title_en": "Classical & Acoustic Split Tuner",
        "sub_en": "Dual-column luthier headstocks with offline mic DSP",
    },
    {
        "slug": "03-tablet10-3d-highway-stage",
        "src": "03_highway_3d.png",
        "theme": THEME_MINT_STUDIO,
        "title_vi": "Sân Khấu Nốt Chạy 3D Màn Rộng",
        "sub_vi": "Chấm nhịp trực tiếp qua micro & báo ô nhịp cần sửa",
        "title_en": "10-Inch 3D Note Highway Stage",
        "sub_en": "Real-time mic timing grades & bar-by-bar focus tips",
    },
    {
        "slug": "04-tablet10-curriculum-arena",
        "src": "04_learn_dashboard.png",
        "theme": THEME_ALABASTER,
        "title_vi": "7 Chương · 65 Bài Học Bài Bản",
        "sub_vi": "Bố cục đa cột thoáng mắt từ nhập môn đến độc tấu",
        "title_en": "7 Chapters · 65 Guitar Lessons",
        "sub_en": "Spacious multi-column curriculum from basics to solos",
    },
    {
        "slug": "05-tablet10-fingerstyle-tab",
        "src": "05_fingerstyle_tab.png",
        "theme": THEME_SAKURA_BLUSH,
        "title_vi": "Bản TAB Fingerstyle Độ Phân Giải Cao",
        "sub_vi": "Đọc thoải mái trên giá nhạc cùng mô hình tay 3D",
        "title_en": "Music-Stand 6-String Guitar TAB",
        "sub_en": "Easy-to-read notation with live 3D hand coaching",
    },
    {
        "slug": "06-tablet10-repertoire-pro",
        "src": "06_songs_library.png",
        "theme": THEME_WARM_IVORY,
        "title_vi": "Thư Viện 32 Bản Nhạc & Quét TAB",
        "sub_vi": "Không quảng cáo, xử lý âm thanh 100% trên thiết bị",
        "title_en": "32 Curated Songs & TAB Scanner",
        "sub_en": "Ad-free practice with 100% on-device audio analysis",
    },
]


def main():
    for loose in OUT_ROOT.glob("*.png"):
        loose.unlink()

    total_written = 0
    for locale in ("vi", "en-US"):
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

        print(f"[screenshots] {locale}: 8 phone (single-screen) + 6 tablet-7 + 6 tablet-10 ready.")

    for locale in ("vi", "en-US"):
        for form, expected_n, valid_sizes in [
            ("phone", 8, {(1080, 1920), (1920, 1080)}),
            ("tablet-7", 6, {(1920, 1200)}),
            ("tablet-10", 6, {(2560, 1600)}),
        ]:
            files = sorted((OUT_ROOT / locale / form).glob("*.png"))
            assert len(files) == expected_n, f"{locale}/{form}: expected {expected_n}, got {len(files)}"
            for f in files:
                with Image.open(f) as im:
                    assert im.mode == "RGB" and im.size in valid_sizes, f"{f}: {im.mode} {im.size}"
                    im.verify()

    print(f"[screenshots] All {total_written} single-screen Google Play screenshots verified!")


if __name__ == "__main__":
    main()
