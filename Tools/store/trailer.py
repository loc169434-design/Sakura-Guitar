#!/usr/bin/env python3
"""
Commercial-Grade 1080p60 Promo Video & YouTube Thumbnail Studio for Sakura Guitar.

Renders two 42.0-second 1920x1080 @ 60fps H.264 commercial trailers (music-bed masters
ready for `narrate.py` stereo broadcast voiceover mixing), plus 1280x720 YouTube
thumbnails (`thumbnail-vi-1280x720.png`, `thumbnail-en-1280x720.png`) and
`youtube-metadata.md`.

Every single scene (8/8 scenes, 0 static slides) features real 60fps in-app motion
recordings cropped free of OS status/gesture bars, framed in sleek rounded hardware
bezels with animated kinetic callout badges and smooth camera motion.

Usage:
    Tools/.venv/bin/python Tools/store/trailer.py CAPTURE_CLIPS_DIR STEREO_SCORE.wav OUT_VIDEO_DIR
"""
from __future__ import annotations

import math
import shutil
import subprocess as sp
import sys
import tempfile
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageFont

W, H = 1920, 1080
FPS = 60

# (scene_id, dur_sec, mode, badge_vi, badge_en, h1_vi, h2_vi, h1_en, h2_en, sub_vi, sub_en, sticker_vi, sticker_en, dark_theme)
SCENES = [
    (
        "hook",
        3.5,
        "dual_hook",
        "100% OFFLINE · GIA SƯ AI TRỰC TIẾP",
        "100% OFFLINE · REAL-TIME AI TUTOR",
        "Tự Học Guitar",
        "Từ Con Số 0.",
        "Master Guitar",
        "From Day One.",
        "Lộ trình 90 ngày trực quan cho Điện thoại & Tablet Android.",
        "Visual 90-day guitar studio for Android Phone & Tablet.",
        "Không quảng cáo · Âm đàn thật",
        "Zero ads · Real acoustic sound",
        True,
    ),
    (
        "tuner",
        5.5,
        "dual_tuner",
        "BỘ LÊN DÂY PHÒNG THU · ACOUSTIC & CLASSICAL",
        "LUTHIER CHROMATIC TUNER · ACOUSTIC & CLASSICAL",
        "Gảy Nhẹ 1 Dây,",
        "Bắt Chuẩn Tức Thì.",
        "Pluck Any String,",
        "Lock Pitch Fast.",
        "Tự động nhận diện 6 dây trên cần đàn gỗ Acoustic & khoét rãnh Classical.",
        "Auto-detects all 6 strings on sculpted Acoustic & Classical headstocks.",
        "Chuẩn từng Cent · 6 hệ dây",
        "Sub-cent YIN engine · 6 tunings",
        False,
    ),
    (
        "hand3d",
        6.0,
        "wide_single",
        "MÔ PHỎNG BÀN TAY 3D · XOAY 360 ĐỘ",
        "360° BIOMECHANICAL 3D HAND COACH",
        "Xoay Bàn Tay 3D,",
        "Bấm Đúng Ngay.",
        "Rotate in 3D,",
        "Fret Every Chord.",
        "Soi rõ vòm ngón tay trái từ mọi góc nhìn · Đổi thế bấm dễ cho hợp âm chặn.",
        "Inspect finger arch from any angle · One-tap easy voicings for barre chords.",
        "18 Hợp âm cốt lõi + Capo 0–7",
        "18 Core Chords + Virtual Capo",
        True,
    ),
    (
        "aitutor",
        6.0,
        "wide_single",
        "GIA SƯ AI ĐA ÂM · CHỈ THẲNG DÂY TỊT",
        "POLYPHONIC AI TUTOR · PINPOINTS MUTED STRINGS",
        "Tịt Dây, Rè Phím?",
        "AI Chỉ Sửa Ngay.",
        "Muted String?",
        "AI Pinpoints It.",
        "Nghe trực tiếp qua micro, phát hiện chính xác dây bị tịt và nhắc dựng vuông ngón.",
        "Listens through your mic to highlight the exact muted string with posture guides.",
        "Xử lý AI 100% ngay trên máy",
        "100% On-device Chromagram AI",
        False,
    ),
    (
        "highway_tab",
        6.5,
        "split_highway_tab",
        "ĐƯỜNG BĂNG NỐT 3D & BẢN TAB 6 DÂY",
        "60FPS 3D NOTE HIGHWAY & 6-LINE TAB",
        "Nốt Chạy 3D",
        "& TAB Fingerstyle.",
        "3D Note Highway",
        "& 6-String TAB.",
        "Tập từng câu 2 ô nhịp cực cuốn · Đầy đủ kỹ thuật Slide, Hammer-on, Pull-off.",
        "Guided 2-bar phrase flow plus authentic TAB with Slide, Hammer-on & Pull-off.",
        "Chuyển 1 chạm Dễ · Chuyên nghiệp",
        "1-Tap Easy 3D · Pro TAB switch",
        True,
    ),
    (
        "rhythm",
        5.5,
        "dual_rhythm",
        "TIẾT TẤU TAY PHẢI & CHẶT DÂY X",
        "RIGHT-HAND STRUMMING & PERCUSSIVE MUTE",
        "Quạt Chả Đều Tay,",
        "Đúng Phách Nhịp.",
        "Feel the Groove,",
        "Strum on Beat.",
        "Mũi tên dẫn nhịp Ballad, Bolero, Slow Surf, Disco kèm kẹp Capo dịch tông.",
        "Visual beat arrows for Ballad, Bolero, Slow Surf & Disco with virtual Capo.",
        "6 điệu đệm hát + Spider Walk",
        "6 strumming styles + Spider Walk",
        False,
    ),
    (
        "songs",
        4.5,
        "wide_single",
        "LỘ TRÌNH 90 NGÀY · 65 BÀI HỌC · 32 BẢN NHẠC",
        "90-DAY ROADMAP · 65 LESSONS · 32 SONGS",
        "Dân Ca, Nhạc Xuân",
        "& Quét Ảnh TAB.",
        "Folk to Classical",
        "& TAB Scanner.",
        "Kho bài hát không bản quyền chọn lọc · Chụp ảnh hoặc PDF tạo bản TAB tức thì.",
        "32 curated folk & classical pieces plus instant photo/PDF to guitar TAB scan.",
        "Ôn bài cũ 30 giây mỗi ngày",
        "30-second adaptive daily warmup",
        True,
    ),
    (
        "finale",
        4.5,
        "trio_finale",
        "ĐỒNG BỘ ĐIỆN THOẠI & TABLET 7–10 INCH",
        "BUILT FOR ANDROID PHONE & 7–10\" TABLETS",
        "Tải Miễn Phí Trên",
        "Google Play.",
        "Download Free on",
        "Google Play.",
        "Đánh vang bản nhạc đầu tiên của bạn ngay hôm nay cùng Sakura Guitar.",
        "Pick up your guitar and play your very first song today with Sakura Guitar.",
        "Sakura Guitar · Miễn phí tải về",
        "Sakura Guitar · Free on Google Play",
        True,
    ),
]


def load_font(sz: int, bold: bool = True) -> ImageFont.FreeTypeFont:
    for path, idx in [
        ("/System/Library/Fonts/Avenir Next.ttc", 0 if bold else 5),
        ("/System/Library/Fonts/HelveticaNeue.ttc", 1 if bold else 0),
    ]:
        if Path(path).exists():
            return ImageFont.truetype(path, sz, index=idx)
    return ImageFont.load_default()


def ff(*args):
    sp.run(["/opt/homebrew/bin/ffmpeg", "-hide_banner", "-loglevel", "error", "-nostdin", "-y", *map(str, args)], check=True)


def rounded_rgba(im: Image.Image, radius: int) -> Image.Image:
    im = im.convert("RGBA")
    mask = Image.new("L", im.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, im.width - 1, im.height - 1), radius=radius, fill=255)
    im.putalpha(mask)
    return im


def make_rounded_alpha_mask(w: int, h: int, radius: int, path: Path):
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, w - 1, h - 1), radius=radius, fill=255)
    m.save(path)


def draw_sparkle(d: ImageDraw.ImageDraw, cx: float, cy: float, r: float, color: tuple[int, int, int, int]):
    pts = []
    for k in range(8):
        ang = k * math.pi / 4
        rad = r if k % 2 == 0 else r * 0.36
        pts.append((cx + rad * math.cos(ang), cy + rad * math.sin(ang)))
    d.polygon(pts, fill=color)


def build_scene_backdrop_and_hud(scene_idx: int, lang: str, work: Path, icon_path: Path):
    (
        sid,
        _dur,
        mode,
        b_vi,
        b_en,
        h1_vi,
        h2_vi,
        h1_en,
        h2_en,
        s_vi,
        s_en,
        st_vi,
        st_en,
        dark,
    ) = SCENES[scene_idx]

    if dark:
        bg_top, bg_bot = (14, 24, 44), (9, 15, 28)
        glow1 = (16, 185, 129, 58) if scene_idx % 2 == 0 else (244, 114, 182, 54)
        glow2 = (56, 189, 248, 48)
        ink, accent, sub_c = (248, 250, 252), (110, 231, 183) if scene_idx != 7 else (251, 191, 36), (203, 213, 225)
        pill_bg, pill_bd, pill_fg = (20, 48, 66, 235), (110, 231, 183, 255), (209, 250, 229, 255)
        str_c = (44, 72, 102, 135)
    else:
        bg_top, bg_bot = (246, 248, 250), (232, 241, 237)
        glow1, glow2 = (16, 185, 129, 44), (251, 191, 36, 40)
        ink, accent, sub_c = (15, 23, 42), (5, 150, 105), (71, 85, 105)
        pill_bg, pill_bd, pill_fg = (220, 252, 231, 245), (16, 185, 129, 255), (6, 95, 70, 255)
        str_c = (196, 210, 204, 175)

    # 1. Backdrop (W x H RGB)
    grad = Image.new("RGB", (1, H))
    for y in range(H):
        t = y / (H - 1)
        grad.putpixel(
            (0, y),
            (
                int(bg_top[0] * (1 - t) + bg_bot[0] * t),
                int(bg_top[1] * (1 - t) + bg_bot[1] * t),
                int(bg_top[2] * (1 - t) + bg_bot[2] * t),
            ),
        )
    bg = grad.resize((W, H), Image.Resampling.BILINEAR).convert("RGBA")

    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse((980, -140, 1880, 740), fill=glow1)
    gd.ellipse((-120, 420, 720, 1180), fill=glow2)
    bg = Image.alpha_composite(bg, glow.filter(ImageFilter.GaussianBlur(72)))

    sd = ImageDraw.Draw(bg)
    for j in range(6):
        pts = [
            (x, int(850 + j * 24 + 78 * math.sin(x / 290.0 + scene_idx * 0.85 + j * 0.11)))
            for x in range(-10, W + 30, 8)
        ]
        sd.line(pts, fill=str_c, width=2)

    # Subtle sakura petal accents
    for px, py, pr in [(640, 140, 11), (1830, 150, 13), (780, 910, 9), (1850, 940, 12)]:
        draw_sparkle(sd, px, py, pr, (*accent, 145))

    # Left typography column (strictly <= 662px right edge so >=64px clear air before bezels)
    x_left = 86
    max_text_w = 574

    ico = rounded_rgba(Image.open(icon_path).resize((74, 74), Image.Resampling.LANCZOS), 18)
    bg.alpha_composite(ico, (x_left, 72))
    sd.text((x_left + 92, 82), "Sakura Guitar", font=load_font(34, bold=True), fill=(*ink, 255))
    sd.text((x_left + 92, 122), "Android · Google Play", font=load_font(20, bold=False), fill=(*sub_c, 220))

    # Category Pill
    badge = b_vi if lang == "vi" else b_en
    fb = load_font(19, bold=True)
    while sd.textlength(badge, font=fb) > max_text_w - 36 and fb.size > 14:
        fb = load_font(fb.size - 1, bold=True)
    bw = int(sd.textlength(badge, font=fb)) + 34
    sd.rounded_rectangle((x_left, 186, x_left + bw, 226), radius=20, fill=pill_bg, outline=pill_bd, width=2)
    sd.text((x_left + 17, 195), badge, font=fb, fill=pill_fg)

    # Two-line high-impact commercial headline
    h1 = h1_vi if lang == "vi" else h1_en
    h2 = h2_vi if lang == "vi" else h2_en
    h_sz = 82
    while h_sz > 48:
        fh = load_font(h_sz, bold=True)
        if max(sd.textlength(h1, font=fh), sd.textlength(h2, font=fh)) <= max_text_w:
            break
        h_sz -= 2
    fh = load_font(h_sz, bold=True)
    sd.text((x_left - 2, 258), h1, font=fh, fill=(*ink, 255))
    sd.text((x_left - 2, 258 + h_sz + 12), h2, font=fh, fill=(*accent, 255))

    # Wrapped concise subtitle
    sub = s_vi if lang == "vi" else s_en
    fsub = load_font(32, bold=False)
    words = sub.split()
    lines = [""]
    for word in words:
        cand = (lines[-1] + " " + word).strip()
        if sd.textlength(cand, font=fsub) > max_text_w:
            lines.append(word)
        else:
            lines[-1] = cand
    sub_top = 258 + (h_sz + 12) * 2 + 24
    for li, ln in enumerate(lines[:3]):
        sd.text((x_left, sub_top + li * 44), ln, font=fsub, fill=(*sub_c, 255))

    # 8-scene progress indicator capsules at bottom-left
    for j in range(len(SCENES)):
        ax = x_left + j * 52
        w_cap = 40 if j == scene_idx else 32
        c_cap = (*accent, 255) if j == scene_idx else ((82, 104, 132, 180) if dark else (180, 198, 190, 210))
        sd.rounded_rectangle((ax, 984, ax + w_cap, 992), radius=4, fill=c_cap)

    # Device slot definitions: list of (slot_key, x, y, w, h, radius)
    if mode == "wide_single" or mode == "split_highway_tab":
        slots = [("main", 748, 148, 1096, 685, 34)]
    elif mode == "dual_tuner" or mode == "dual_rhythm":
        slots = [
            ("wide", 730, 146, 864, 540, 28),
            ("phone", 1474, 214, 376, 742, 34),
        ]
    elif mode == "dual_hook":
        slots = [
            ("wide", 736, 178, 900, 562, 30),
            ("phone", 1482, 250, 364, 718, 34),
        ]
    else:  # trio_finale: 10-inch Tablet + 7-inch Tablet + Android Phone
        slots = [
            ("wide10", 726, 152, 856, 535, 28),
            ("wide7", 772, 538, 624, 390, 24),
            ("phone", 1492, 232, 356, 704, 32),
        ]

    # Paint soft drop shadows for device bezels onto backdrop
    for _key, sx, sy, sw, sh, sr in slots:
        shadow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ImageDraw.Draw(shadow).rounded_rectangle(
            (sx - 12, sy - 8 + 18, sx + sw + 12, sy + sh + 24),
            radius=sr + 10,
            fill=(3, 10, 24, 120),
        )
        bg = Image.alpha_composite(bg, shadow.filter(ImageFilter.GaussianBlur(26)))
        ImageDraw.Draw(bg).rounded_rectangle(
            (sx - 10, sy - 10, sx + sw + 10, sy + sh + 10),
            radius=sr + 6,
            fill=(10, 16, 26, 255),
            outline=(*accent, 210) if _key in ("phone", "main") else (110, 128, 150, 220),
            width=3,
        )

    bg_path = work / f"bg_{lang}_{scene_idx}.png"
    bg.convert("RGB").save(bg_path)

    # 2. Floating kinetic sticker badge PNG (slides in smoothly at 60fps via ffmpeg!)
    sticker_text = st_vi if lang == "vi" else st_en
    fst = load_font(26, bold=True)
    tmp_d = ImageDraw.Draw(Image.new("RGBA", (10, 10)))
    stw = int(tmp_d.textlength(sticker_text, font=fst)) + 78
    sth = 62
    st_im = Image.new("RGBA", (stw, sth), (0, 0, 0, 0))
    std = ImageDraw.Draw(st_im)
    st_fill = (16, 185, 129, 250) if dark else (15, 23, 42, 248)
    st_fg = (6, 28, 20, 255) if dark else (248, 250, 252, 255)
    if scene_idx == 7:
        st_fill, st_fg = (251, 191, 36, 252), (24, 18, 6, 255)
    std.rounded_rectangle((0, 0, stw - 1, sth - 1), radius=31, fill=st_fill, outline=(255, 255, 255, 190), width=2)
    draw_sparkle(std, 32, sth / 2, 13, st_fg)
    std.text((54, 14), sticker_text, font=fst, fill=st_fg)
    st_path = work / f"st_{lang}_{scene_idx}.png"
    st_im.save(st_path)

    return bg_path, st_path, slots


def render_scene_mp4(scene_idx: int, lang: str, clips_dir: Path, work: Path, icon_path: Path) -> Path:
    sid, dur, mode, *_ = SCENES[scene_idx]
    bg_path, st_path, slots = build_scene_backdrop_and_hud(scene_idx, lang, work, icon_path)
    cdir = clips_dir / ("vi" if lang == "vi" else "en")
    frames = int(round(dur * FPS))
    out_mp4 = work / f"scene_{lang}_{scene_idx}.mp4"

    # Map slot keys to real captured live 60fps video files
    clip_map = {
        "hook": {"wide": cdir / "wide_highway.mp4", "phone": cdir / "phone_tuner.mp4"},
        "tuner": {"wide": cdir / "wide_tuner.mp4", "phone": cdir / "phone_tuner.mp4"},
        "hand3d": {"main": cdir / "wide_hand3d.mp4"},
        "aitutor": {"main": cdir / "wide_aitutor.mp4"},
        "highway_tab": {"main_a": cdir / "wide_highway.mp4", "main_b": cdir / "wide_tab.mp4"},
        "rhythm": {"wide": cdir / "wide_rhythm.mp4", "phone": cdir / "phone_rhythm.mp4"},
        "songs": {"main": cdir / "wide_songs.mp4"},
        "finale": {
            "wide10": cdir / "wide_hand3d.mp4",
            "wide7": cdir / "wide_tuner.mp4",
            "phone": cdir / "phone_rhythm.mp4",
        },
    }[sid]

    inputs = ["-loop", "1", "-framerate", str(FPS), "-t", f"{dur:.3f}", "-i", str(bg_path)]
    filter_parts = []
    cur_bg = "[0:v]"

    if mode == "split_highway_tab":
        # Two live clips with crisp 0.35s crossfade mid-scene at t=3.15s!
        _k, sx, sy, sw, sh, sr = slots[0]
        mask_path = work / f"mask_{sw}_{sh}_{sr}.png"
        if not mask_path.exists():
            make_rounded_alpha_mask(sw, sh, sr, mask_path)
        inputs += [
            "-i", str(clip_map["main_a"]),
            "-i", str(clip_map["main_b"]),
            "-loop", "1", "-framerate", str(FPS), "-t", f"{dur:.3f}", "-i", str(mask_path),
        ]
        filter_parts.append(
            f"[1:v]setpts=PTS-STARTPTS,fps={FPS},crop=iw:ih*0.910:0:ih*0.058,scale={sw}:{sh}:flags=lanczos,tpad=stop_mode=clone:stop_duration=5,trim=0:3.55,setpts=PTS-STARTPTS[ca];"
            f"[2:v]setpts=PTS-STARTPTS,fps={FPS},crop=iw:ih*0.910:0:ih*0.058,scale={sw}:{sh}:flags=lanczos,tpad=stop_mode=clone:stop_duration=5,trim=0:3.55,setpts=PTS-STARTPTS[cb];"
            f"[ca][cb]xfade=transition=smoothleft:duration=0.38:offset=3.12,format=rgba[cab];"
            f"[3:v]format=gray[msk];"
            f"[cab][msk]alphamerge[rounded0];"
            f"{cur_bg}[rounded0]overlay={sx}:{sy}:shortest=1[bg1]"
        )
        cur_bg = "[bg1]"
        next_in = 4
    else:
        next_in = 1
        for s_i, (s_key, sx, sy, sw, sh, sr) in enumerate(slots):
            c_path = clip_map[s_key]
            mask_path = work / f"mask_{sw}_{sh}_{sr}.png"
            if not mask_path.exists():
                make_rounded_alpha_mask(sw, sh, sr, mask_path)
            is_portrait_clip = "phone" in c_path.name
            crop_expr = "crop=iw:ih*0.924:0:ih*0.052" if is_portrait_clip else "crop=iw:ih*0.910:0:ih*0.058"
            vid_idx = next_in
            msk_idx = next_in + 1
            next_in += 2
            inputs += [
                "-i", str(c_path),
                "-loop", "1", "-framerate", str(FPS), "-t", f"{dur:.3f}", "-i", str(mask_path),
            ]
            # Subtle entrance float on secondary device
            y_expr = f"if(lt(t,0.38),{sy}+(1-t/0.38)*(1-t/0.38)*46,{sy})" if s_i > 0 else str(sy)
            out_lbl = f"[bg{s_i + 1}]"
            filter_parts.append(
                f"[{vid_idx}:v]setpts=PTS-STARTPTS,fps={FPS},{crop_expr},scale={sw}:{sh}:flags=lanczos,tpad=stop_mode=clone:stop_duration=6,format=rgba[cv{s_i}];"
                f"[{msk_idx}:v]format=gray[cm{s_i}];"
                f"[cv{s_i}][cm{s_i}]alphamerge[cr{s_i}];"
                f"{cur_bg}[cr{s_i}]overlay={sx}:'{y_expr}':shortest=1{out_lbl}"
            )
            cur_bg = out_lbl

    # Overlay kinetic sticker pill sliding up smoothly at t=0.20..0.55s + gentle 60fps camera push
    st_idx = next_in
    inputs += ["-loop", "1", "-framerate", str(FPS), "-t", f"{dur:.3f}", "-i", str(st_path)]
    st_x = 86
    st_y = 876
    fade_out_st = max(0.2, dur - 0.22)
    filter_parts.append(
        f"[{st_idx}:v]format=rgba[st];"
        f"{cur_bg}[st]overlay={st_x}:'if(lt(t,0.42),{st_y}+(1-t/0.42)*(1-t/0.42)*54,{st_y})':shortest=1,"
        f"scale=2016:1134:flags=lanczos,"
        f"crop=1920:1080:'(iw-1920)/2 + 26*sin(t*0.55)':'(ih-1080)/2 + 14*cos(t*0.55)',"
        f"fade=t=in:st=0:d=0.18,fade=t=out:st={fade_out_st:.3f}:d=0.20,"
        f"format=yuv420p,setsar=1[vout]"
    )

    graph = ";".join(filter_parts)
    ff(
        *inputs,
        "-filter_complex", graph,
        "-map", "[vout]",
        "-frames:v", str(frames),
        "-r", str(FPS),
        "-an",
        "-c:v", "libx264",
        "-profile:v", "high",
        "-level:v", "4.2",
        "-preset", "veryfast",
        "-crf", "17",
        out_mp4,
    )
    return out_mp4


def render_youtube_thumbnails_and_metadata(clips_dir: Path, out_dir: Path, icon_path: Path):
    """Render crisp 1280x720 YouTube thumbnails (VI + EN) + youtube-metadata.md."""
    TW, TH = 1280, 720
    raw_root = clips_dir.parent / "RawCaptures" / "android"

    for lang in ("vi", "en"):
        locale_folder = "vi" if lang == "vi" else "en-US"
        grad = Image.new("RGB", (1, TH))
        for y in range(TH):
            t = y / (TH - 1)
            grad.putpixel((0, y), (int(16 * (1 - t) + 9 * t), int(26 * (1 - t) + 15 * t), int(48 * (1 - t) + 30 * t)))
        canvas = grad.resize((TW, TH), Image.Resampling.BILINEAR).convert("RGBA")

        glow = Image.new("RGBA", (TW, TH), (0, 0, 0, 0))
        gd = ImageDraw.Draw(glow)
        gd.ellipse((560, -80, 1260, 620), fill=(16, 185, 129, 78))
        gd.ellipse((680, 180, 1320, 760), fill=(244, 114, 182, 62))
        canvas = Image.alpha_composite(canvas, glow.filter(ImageFilter.GaussianBlur(58)))

        d = ImageDraw.Draw(canvas)
        for j in range(6):
            pts = [(x, int(565 + j * 18 + 54 * math.sin(x / 210.0 + j * 0.14))) for x in range(-10, TW + 20, 8)]
            d.line(pts, fill=(56, 94, 128, 150), width=2)

        ico = rounded_rgba(Image.open(icon_path).resize((76, 76), Image.Resampling.LANCZOS), 18)
        canvas.alpha_composite(ico, (58, 52))
        d.text((150, 66), "SAKURA GUITAR", font=load_font(32, bold=True), fill=(110, 231, 183, 255))

        t1 = "TỰ HỌC GUITAR" if lang == "vi" else "MASTER GUITAR"
        t2 = "TRỰC QUAN 3D" if lang == "vi" else "IN REAL 3D"
        d.text((56, 166), t1, font=load_font(68, bold=True), fill=(248, 250, 252, 255))
        d.text((56, 248), t2, font=load_font(68, bold=True), fill=(251, 191, 36, 255))

        sub1 = "Tuner · Tay 3D · Gia sư AI" if lang == "vi" else "Mic Tuner · 3D Hand · AI Tutor"
        sub2 = "65 bài học · 32 bản nhạc · Offline" if lang == "vi" else "65 lessons · 32 songs · 100% Offline"
        d.text((58, 358), sub1, font=load_font(31, bold=True), fill=(110, 231, 183, 255))
        d.text((58, 404), sub2, font=load_font(25, bold=False), fill=(203, 213, 225, 255))

        cta = "TẢI MIỄN PHÍ · GOOGLE PLAY" if lang == "vi" else "FREE ON GOOGLE PLAY"
        fc = load_font(23, bold=True)
        cw = int(d.textlength(cta, font=fc)) + 48
        d.rounded_rectangle((58, 476, 58 + cw, 532), radius=28, fill=(16, 185, 129, 255))
        d.text((82, 490), cta, font=fc, fill=(6, 28, 20, 255))

        # Composite 10" Tablet 3D Hand + Phone Luthier Tuner on right side
        tab_shot = raw_root / locale_folder / "tablet-10" / "01_hand3d_studio.png"
        ph_shot = raw_root / locale_folder / "phone" / "01_tuner_acoustic.png"
        if tab_shot.exists():
            im_t = Image.open(tab_shot).convert("RGB")
            im_t = im_t.crop((0, int(im_t.height * 0.04), im_t.width, int(im_t.height * 0.97)))
            tw, th = 560, 350
            d.rounded_rectangle((658, 92, 658 + tw + 12, 92 + th + 12), radius=24, fill=(12, 18, 28, 255), outline=(110, 231, 183, 230), width=3)
            canvas.alpha_composite(rounded_rgba(im_t.resize((tw, th), Image.Resampling.LANCZOS), 18), (664, 98))
        if ph_shot.exists():
            im_p = Image.open(ph_shot).convert("RGB")
            im_p = im_p.crop((0, int(im_p.height * 0.042), im_p.width, int(im_p.height * 0.978)))
            pw, ph = 236, 464
            sh = Image.new("RGBA", (TW, TH), (0, 0, 0, 0))
            ImageDraw.Draw(sh).rounded_rectangle((980, 214, 980 + pw + 16, 214 + ph + 20), radius=28, fill=(0, 0, 0, 140))
            canvas = Image.alpha_composite(canvas, sh.filter(ImageFilter.GaussianBlur(18)))
            d = ImageDraw.Draw(canvas)
            d.rounded_rectangle((982, 206, 982 + pw + 12, 206 + ph + 12), radius=26, fill=(12, 18, 28, 255), outline=(251, 191, 36, 240), width=3)
            canvas.alpha_composite(rounded_rgba(im_p.resize((pw, ph), Image.Resampling.LANCZOS), 20), (988, 212))

        t_out = out_dir / f"thumbnail-{lang}-1280x720.png"
        canvas.convert("RGB").save(t_out, format="PNG", optimize=True)
    shutil.copyfile(out_dir / "thumbnail-vi-1280x720.png", out_dir / "thumbnail-1280x720.png")

    meta_md = """# Thông Tin Đăng YouTube — Sakura Guitar (1080p60 · Lồng Tiếng Thương Mại VI & EN)

## 1. Bản Tiếng Việt (`Sakura-Guitar-vi.mp4`)
- **Tiêu đề (72 ký tự)**: `Sakura Guitar – Tự học guitar 3D trực quan, lên dây & gia sư AI Offline`
- **Phụ đề đính kèm**: `Sakura-Guitar-vi.srt`
- **Ảnh thu nhỏ (Thumbnail)**: `thumbnail-vi-1280x720.png` (`1280 × 720`)
- **Mô tả**:
Tự học đàn guitar Acoustic & Classical bài bản từ con số 0 ngay trên điện thoại và máy tính bảng Android cùng Sakura Guitar — 100% xử lý âm thanh AI cục bộ trên máy, không quảng cáo.

Điểm nổi bật:
• Bộ lên dây Luthier chuẩn phòng thu cho cả đàn Acoustic & Classical (tự động nhận diện 6 dây).
• Bàn tay 3D xoay 360° soi rõ từng đốt ngón tay, kèm nút đổi Thế bấm dễ cho hợp âm chặn (F, Bm).
• Gia sư AI đa âm nghe trực tiếp qua micro, chỉ thẳng dây nào đang bị tịt hoặc rè phím.
• Đường băng nốt 3D 60fps & Bản TAB 6 dây chuẩn Fingerstyle (Slide, Hammer-on, Pull-off).
• 6 điệu rải âm & quạt chả tay phải (Ballad, Bolero, Slow Surf, Waltz, Disco, Fox) + Kẹp Capo ảo 0–7.
• Lộ trình 90 ngày, 65 bài học, 32 bản nhạc Dân ca / Nhạc Xuân / Cổ điển & Quét ảnh tạo TAB.

Chương trong video:
0:00 Giới thiệu Sakura Guitar
0:03 Lên dây Luthier Acoustic & Classical
0:09 Bàn tay 3D xoay 360° & Thế bấm dễ
0:15 Gia sư AI chỉ thẳng dây tịt qua Micro
0:21 Đường băng nốt 3D & Bản TAB 6 dây Fingerstyle
0:27 Tiết tấu quạt chả tay phải & Kẹp Capo
0:33 Lộ trình 90 ngày, 32 bản nhạc & Quét TAB
0:37 Tải miễn phí trên Google Play

---

## 2. English Listing (`Sakura-Guitar-en.mp4`)
- **Title (74 chars)**: `Sakura Guitar – Learn Guitar in 3D with Mic Tuner, TAB & Offline AI Tutor`
- **Subtitles**: `Sakura-Guitar-en.srt`
- **Thumbnail**: `thumbnail-en-1280x720.png` (`1280 × 720`)
- **Description**:
Master Acoustic & Classical guitar step by step on Android Phone and Tablet with Sakura Guitar — featuring 100% offline DSP & AI pitch/chord analysis, sculpted luthier tuners, 360° 3D hand coaching, 60fps 3D note highway, scrolling 6-line Fingerstyle TAB, and 32 curated songs with zero ads.
"""
    (out_dir / "youtube-metadata.md").write_text(meta_md, encoding="utf-8")


def main():
    clips_dir = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("StoreAssets/Master/TrailerSources")
    score_wav = Path(sys.argv[2]) if len(sys.argv) > 2 else clips_dir / "commercial_score_stereo.wav"
    out_dir = Path(sys.argv[3]) if len(sys.argv) > 3 else Path("StoreAssets/Google-PlayStore/Video")
    langs = sys.argv[4:] or ["vi", "en"]

    icon_path = Path("StoreAssets/Google-PlayStore/PlayStore-Icon-512x512.png")
    music_only_dir = clips_dir / "music-only"
    music_only_dir.mkdir(parents=True, exist_ok=True)
    out_dir.mkdir(parents=True, exist_ok=True)

    for lang in langs:
        with tempfile.TemporaryDirectory() as tmp:
            work = Path(tmp)
            scene_files = []
            for idx in range(len(SCENES)):
                mp4 = render_scene_mp4(idx, lang, clips_dir, work, icon_path)
                scene_files.append(mp4)
                print(f"[trailer] {lang} scene {idx + 1}/{len(SCENES)} ({SCENES[idx][0]}) rendered @ 60fps", flush=True)

            concat_txt = work / "concat.txt"
            concat_txt.write_text("".join(f"file '{p.name}'\n" for p in scene_files), encoding="utf-8")
            music_master = music_only_dir / f"Sakura-Guitar-{lang}.mp4"
            ff(
                "-f", "concat", "-safe", "0", "-i", concat_txt,
                "-i", score_wav,
                "-map", "0:v:0", "-map", "1:a:0",
                "-c:v", "copy",
                "-af", "loudnorm=I=-16:TP=-1.5:LRA=8,afade=t=out:st=40.8:d=1.2",
                "-ar", "48000", "-ac", "2",
                "-c:a", "aac", "-b:a", "256k",
                "-t", "42.0",
                "-movflags", "+faststart",
                music_master,
            )
            shutil.copyfile(music_master, out_dir / f"Sakura-Guitar-{lang}.mp4")
            print(f"[trailer] Wrote 1080p60 music-bed master -> {music_master}", flush=True)

    render_youtube_thumbnails_and_metadata(clips_dir, out_dir, icon_path)
    print("[trailer] YouTube thumbnails (1280x720) & youtube-metadata.md generated.")


if __name__ == "__main__":
    main()
