#!/usr/bin/env python3
"""
Deterministic Pure-Geometry Vector Icon Foundry for SakuraIconKit.

Generates from a single mathematical 24x24 optical-grid source of truth:
  1. 44 standalone W3C-valid SVGs -> DesignSystem/SakuraIconKit/svg/<kebab>.svg
  2. 44 x 3 supersampled anti-aliased PNGs -> DesignSystem/SakuraIconKit/png/{24,48,96}/<kebab>.png
  3. Standalone visual catalog & multi-framework guide -> DesignSystem/SakuraIconKit/{ICON_CATALOG.html,README.md,manifest.json}
  4. iOS Xcode Asset Catalog template icons -> Sakura Guitar/Assets.xcassets/SakuraIcons/sakura_ic_<snake>.imageset
  5. Android native VectorDrawables -> android/app/src/main/res/drawable/ic_sakura_<snake>.xml
  6. 4x Supersampled Visual Audit Contact Sheet -> /tmp/sakura_icon_kit_sheet.png
"""

from __future__ import annotations

import json
import math
import re
from dataclasses import dataclass, field
from pathlib import Path
from typing import Iterable, Sequence

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFont

ROOT_DIR = Path(__file__).resolve().parent.parent
KIT_DIR = ROOT_DIR / "DesignSystem" / "SakuraIconKit"
SVG_DIR = KIT_DIR / "svg"
PNG_DIR = KIT_DIR / "png"
IOS_ICONS_DIR = ROOT_DIR / "Sakura Guitar" / "Assets.xcassets" / "SakuraIcons"
ANDROID_DRAWABLE_DIR = ROOT_DIR / "android" / "app" / "src" / "main" / "res" / "drawable"
CONTACT_SHEET_PATH = Path("/tmp/sakura_icon_kit_sheet.png")


def fmt(val: float) -> str:
    """Format coordinate to max 2 decimals with trailing zeroes stripped."""
    if abs(val) < 1e-6:
        val = 0.0
    s = f"{val:.2f}".rstrip("0").rstrip(".")
    return "0" if s == "-0" else s


# ============================================================================
# Vector Primitives
# ============================================================================


@dataclass(frozen=True, kw_only=True)
class Primitive:
    stroke: bool = True
    fill: bool = False
    stroke_width: float = 2.0
    even_odd: bool = False

    def to_svg_tag(self) -> str:
        raise NotImplementedError

    def to_path_d(self) -> str:
        raise NotImplementedError

    def _style_attrs(self) -> str:
        attrs: list[str] = []
        if self.fill and not self.stroke:
            attrs.append('fill="currentColor"')
            attrs.append('stroke="none"')
        elif self.fill and self.stroke:
            attrs.append('fill="currentColor"')
        if self.even_odd and self.fill:
            attrs.append('fill-rule="evenodd"')
        if self.stroke and abs(self.stroke_width - 2.0) > 1e-4:
            attrs.append(f'stroke-width="{fmt(self.stroke_width)}"')
        return (" " + " ".join(attrs)) if attrs else ""


@dataclass(frozen=True)
class PathPrim(Primitive):
    d: str = ""

    def to_svg_tag(self) -> str:
        return f'<path d="{self.d}"{self._style_attrs()} />'

    def to_path_d(self) -> str:
        return self.d


@dataclass(frozen=True)
class CirclePrim(Primitive):
    cx: float = 12.0
    cy: float = 12.0
    r: float = 5.0

    def to_svg_tag(self) -> str:
        return (
            f'<circle cx="{fmt(self.cx)}" cy="{fmt(self.cy)}" '
            f'r="{fmt(self.r)}"{self._style_attrs()} />'
        )

    def to_path_d(self) -> str:
        cx, cy, r = self.cx, self.cy, self.r
        return (
            f"M {fmt(cx - r)} {fmt(cy)} "
            f"A {fmt(r)} {fmt(r)} 0 1 0 {fmt(cx + r)} {fmt(cy)} "
            f"A {fmt(r)} {fmt(r)} 0 1 0 {fmt(cx - r)} {fmt(cy)} Z"
        )


@dataclass(frozen=True)
class RectPrim(Primitive):
    x: float = 3.0
    y: float = 3.0
    width: float = 18.0
    height: float = 18.0
    rx: float = 0.0

    def to_svg_tag(self) -> str:
        rx_attr = f' rx="{fmt(self.rx)}"' if self.rx > 0 else ""
        return (
            f'<rect x="{fmt(self.x)}" y="{fmt(self.y)}" '
            f'width="{fmt(self.width)}" height="{fmt(self.height)}"'
            f"{rx_attr}{self._style_attrs()} />"
        )

    def to_path_d(self) -> str:
        x, y, w, h = self.x, self.y, self.width, self.height
        r = min(self.rx, w / 2.0, h / 2.0)
        if r <= 1e-5:
            return (
                f"M {fmt(x)} {fmt(y)} H {fmt(x + w)} V {fmt(y + h)} "
                f"H {fmt(x)} Z"
            )
        return (
            f"M {fmt(x + r)} {fmt(y)} "
            f"H {fmt(x + w - r)} "
            f"A {fmt(r)} {fmt(r)} 0 0 1 {fmt(x + w)} {fmt(y + r)} "
            f"V {fmt(y + h - r)} "
            f"A {fmt(r)} {fmt(r)} 0 0 1 {fmt(x + w - r)} {fmt(y + h)} "
            f"H {fmt(x + r)} "
            f"A {fmt(r)} {fmt(r)} 0 0 1 {fmt(x)} {fmt(y + h - r)} "
            f"V {fmt(y + r)} "
            f"A {fmt(r)} {fmt(r)} 0 0 1 {fmt(x + r)} {fmt(y)} Z"
        )


@dataclass(frozen=True)
class LinePrim(Primitive):
    x1: float = 0.0
    y1: float = 0.0
    x2: float = 0.0
    y2: float = 0.0

    def to_svg_tag(self) -> str:
        return (
            f'<line x1="{fmt(self.x1)}" y1="{fmt(self.y1)}" '
            f'x2="{fmt(self.x2)}" y2="{fmt(self.y2)}"{self._style_attrs()} />'
        )

    def to_path_d(self) -> str:
        return f"M {fmt(self.x1)} {fmt(self.y1)} L {fmt(self.x2)} {fmt(self.y2)}"


# ============================================================================
# CAD / Parametric Geometry Helpers
# ============================================================================


def rounded_polygon_d(
    points: Sequence[tuple[float, float]],
    radii: float | Sequence[float],
) -> str:
    """Build a closed SVG path for a polygon with tangent-rounded quadratic corners."""
    n = len(points)
    r_list = [radii] * n if isinstance(radii, (int, float)) else list(radii)
    parts: list[str] = []
    for i in range(n):
        p_prev = points[(i - 1) % n]
        p_curr = points[i]
        p_next = points[(i + 1) % n]

        v1x, v1y = p_prev[0] - p_curr[0], p_prev[1] - p_curr[1]
        v2x, v2y = p_next[0] - p_curr[0], p_next[1] - p_curr[1]
        len1 = math.hypot(v1x, v1y)
        len2 = math.hypot(v2x, v2y)
        r = min(r_list[i], len1 * 0.45, len2 * 0.45)

        if r <= 1e-4:
            cmd = "M" if i == 0 else "L"
            parts.append(f"{cmd} {fmt(p_curr[0])} {fmt(p_curr[1])}")
            continue

        start_x = p_curr[0] + (v1x / len1) * r
        start_y = p_curr[1] + (v1y / len1) * r
        end_x = p_curr[0] + (v2x / len2) * r
        end_y = p_curr[1] + (v2y / len2) * r

        cmd = "M" if i == 0 else "L"
        parts.append(f"{cmd} {fmt(start_x)} {fmt(start_y)}")
        parts.append(
            f"Q {fmt(p_curr[0])} {fmt(p_curr[1])} {fmt(end_x)} {fmt(end_y)}"
        )

    parts.append("Z")
    return " ".join(parts)


def star_vertices(
    cx: float = 12.0,
    cy: float = 12.2,
    r_out: float = 9.4,
    r_in: float = 4.4,
    points: int = 5,
) -> list[tuple[float, float]]:
    verts: list[tuple[float, float]] = []
    for i in range(points * 2):
        angle = math.radians(-90.0 + i * (180.0 / points))
        r = r_out if i % 2 == 0 else r_in
        verts.append((cx + r * math.cos(angle), cy + r * math.sin(angle)))
    return verts


def gear_contour_d(
    cx: float = 12.0,
    cy: float = 12.0,
    r_outer: float = 9.3,
    r_inner: float = 7.1,
    teeth: int = 8,
) -> str:
    """Precision 8-tooth geometric gear with smooth rounded tips and valleys."""
    pts: list[tuple[float, float]] = []
    radii: list[float] = []
    step_deg = 360.0 / teeth  # 45 deg
    # Within each 45-deg sector centered on tooth angle theta:
    # tooth tip spans [-8.5, +8.5] at r_outer; valley spans [+14.5, +30.5] at r_inner
    offsets = [
        (-8.5, r_outer, 0.7),
        (8.5, r_outer, 0.7),
        (14.5, r_inner, 0.8),
        (30.5, r_inner, 0.8),
    ]
    for k in range(teeth):
        base = -90.0 + k * step_deg
        for deg_off, rad, corner_r in offsets:
            ang = math.radians(base + deg_off)
            pts.append((cx + rad * math.cos(ang), cy + rad * math.sin(ang)))
            radii.append(corner_r)
    return rounded_polygon_d(pts, radii)


def acoustic_guitar_primitives() -> list[Primitive]:
    """Luthier-symmetric 45-degree acoustic figure-8 guitar on 24x24 grid."""
    # Axis origin at bottom-left (3.2, 20.8), unit axis u_hat = (1/sqrt2, -1/sqrt2),
    # perpendicular v_hat = (1/sqrt2, 1/sqrt2)
    ox, oy = 3.3, 20.7
    s = math.sqrt(0.5)

    def uv(u: float, v: float) -> tuple[float, float]:
        return (ox + (u + v) * s, oy + (-u + v) * s)

    def p(u: float, v: float) -> str:
        x, y = uv(u, v)
        return f"{fmt(x)} {fmt(y)}"

    # Symmetric figure-8 acoustic body from u=0 (bottom) to u=14.2 (neck heel):
    # Right half (+v):
    #   (0, 0) -> lower bout peak at u=4.2, v=5.3 -> waist at u=8.2, v=3.2
    #   -> upper bout at u=11.4, v=4.1 -> neck heel (14.2, 0)
    body_d = " ".join(
        [
            f"M {p(0.0, 0.0)}",
            f"C {p(0.0, 3.2)} {p(1.8, 5.4)} {p(4.4, 5.4)}",
            f"C {p(6.4, 5.4)} {p(7.1, 3.3)} {p(8.4, 3.3)}",
            f"C {p(9.6, 3.3)} {p(10.1, 4.3)} {p(11.6, 4.3)}",
            f"C {p(13.3, 4.3)} {p(14.3, 2.2)} {p(14.3, 0.0)}",
            f"C {p(14.3, -2.2)} {p(13.3, -4.3)} {p(11.6, -4.3)}",
            f"C {p(10.1, -4.3)} {p(9.6, -3.3)} {p(8.4, -3.3)}",
            f"C {p(7.1, -3.3)} {p(6.4, -5.4)} {p(4.4, -5.4)}",
            f"C {p(1.8, -5.4)} {p(0.0, -3.2)} {p(0.0, 0.0)} Z",
        ]
    )
    # Soundhole centered at u=8.8, v=0
    sh_x, sh_y = uv(8.8, 0.0)
    # Neck from heel u=14.3 to headstock tip u=22.4
    n0x, n0y = uv(14.3, 0.0)
    n1x, n1y = uv(22.2, 0.0)
    # Headstock peg bar perpendicular at u=20.8
    h0x, h0y = uv(20.8, -1.7)
    h1x, h1y = uv(20.8, 1.7)
    # Bridge bar on lower bout at u=4.2
    b0x, b0y = uv(4.2, -1.7)
    b1x, b1y = uv(4.2, 1.7)

    return [
        PathPrim(body_d),
        CirclePrim(cx=sh_x, cy=sh_y, r=1.55),
        LinePrim(n0x, n0y, n1x, n1y),
        LinePrim(h0x, h0y, h1x, h1y),
        LinePrim(b0x, b0y, b1x, b1y),
    ]


# ============================================================================
# Icon Catalog Definition (Exact 44 Icons)
# ============================================================================


@dataclass(frozen=True)
class IconSpec:
    swift_name: str
    snake_name: str
    kebab_name: str
    kotlin_name: str
    category: str
    label: str
    primitives: list[Primitive] = field(default_factory=list)


def build_icon_specs() -> list[IconSpec]:
    star_pts_outline = star_vertices(cx=12.0, cy=12.2, r_out=9.3, r_in=4.45)
    star_pts_filled = star_vertices(cx=12.0, cy=12.2, r_out=10.1, r_in=4.75)
    cube_hex = [
        (12.0, 2.5),
        (20.23, 7.25),
        (20.23, 16.75),
        (12.0, 21.5),
        (3.77, 16.75),
        (3.77, 7.25),
    ]

    return [
        # ------------------------------------------------------------------
        # 1. Navigation & Chrome (7)
        # ------------------------------------------------------------------
        IconSpec(
            swift_name="learn",
            snake_name="learn",
            kebab_name="learn",
            kotlin_name="Learn",
            category="Navigation & Chrome",
            label="Open Book / Learn",
            primitives=[
                PathPrim("M 12 7 V 20"),
                PathPrim(
                    "M 12 7 A 4 4 0 0 0 8 4 H 3.5 A 1 1 0 0 0 2.5 5 V 16.5 "
                    "A 1 1 0 0 0 3.5 17.5 H 8 A 4 4 0 0 1 12 20"
                ),
                PathPrim(
                    "M 12 7 A 4 4 0 0 1 16 4 H 20.5 A 1 1 0 0 1 21.5 5 V 16.5 "
                    "A 1 1 0 0 1 20.5 17.5 H 16 A 4 4 0 0 0 12 20"
                ),
            ],
        ),
        IconSpec(
            swift_name="songs",
            snake_name="songs",
            kebab_name="songs",
            kotlin_name="Songs",
            category="Navigation & Chrome",
            label="Beamed Music Notes",
            primitives=[
                PathPrim("M 9 18 V 5.5 L 20 3.5 V 16"),
                PathPrim("M 9 9.5 L 20 7.5"),
                CirclePrim(cx=6.5, cy=18.0, r=2.5),
                CirclePrim(cx=17.5, cy=16.0, r=2.5),
            ],
        ),
        IconSpec(
            swift_name="tuner",
            snake_name="tuner",
            kebab_name="tuner",
            kotlin_name="Tuner",
            category="Navigation & Chrome",
            label="Resonating Tuning Fork",
            primitives=[
                PathPrim("M 8.5 4 V 9.5 A 3.5 3.5 0 0 0 15.5 9.5 V 4"),
                LinePrim(12.0, 13.0, 12.0, 20.5),
                PathPrim("M 4.5 6.2 A 6.5 6.5 0 0 0 4.5 11.8"),
                PathPrim("M 19.5 6.2 A 6.5 6.5 0 0 1 19.5 11.8"),
            ],
        ),
        IconSpec(
            swift_name="studio",
            snake_name="studio",
            kebab_name="studio",
            kotlin_name="Studio",
            category="Navigation & Chrome",
            label="Studio Mixing Sliders",
            primitives=[
                LinePrim(3.0, 5.0, 8.1, 5.0),
                LinePrim(11.9, 5.0, 21.0, 5.0),
                CirclePrim(cx=10.0, cy=5.0, r=1.9),
                LinePrim(3.0, 12.0, 12.1, 12.0),
                LinePrim(15.9, 12.0, 21.0, 12.0),
                CirclePrim(cx=14.0, cy=12.0, r=1.9),
                LinePrim(3.0, 19.0, 7.1, 19.0),
                LinePrim(10.9, 19.0, 21.0, 19.0),
                CirclePrim(cx=9.0, cy=19.0, r=1.9),
            ],
        ),
        IconSpec(
            swift_name="settings",
            snake_name="settings",
            kebab_name="settings",
            kotlin_name="Settings",
            category="Navigation & Chrome",
            label="Precision Gear",
            primitives=[
                PathPrim(gear_contour_d(cx=12.0, cy=12.0, r_outer=9.3, r_inner=7.1, teeth=8)),
                CirclePrim(cx=12.0, cy=12.0, r=3.0),
            ],
        ),
        IconSpec(
            swift_name="back",
            snake_name="back",
            kebab_name="back",
            kotlin_name="Back",
            category="Navigation & Chrome",
            label="Back Arrow",
            primitives=[
                LinePrim(19.0, 12.0, 5.0, 12.0),
                PathPrim("M 12 19 L 5 12 L 12 5"),
            ],
        ),
        IconSpec(
            swift_name="close",
            snake_name="close",
            kebab_name="close",
            kotlin_name="Close",
            category="Navigation & Chrome",
            label="Close X",
            primitives=[
                LinePrim(18.0, 6.0, 6.0, 18.0),
                LinePrim(6.0, 6.0, 18.0, 18.0),
            ],
        ),
        # ------------------------------------------------------------------
        # 2. Gamification & Status (9)
        # ------------------------------------------------------------------
        IconSpec(
            swift_name="flame",
            snake_name="flame",
            kebab_name="flame",
            kotlin_name="Flame",
            category="Gamification & Status",
            label="Streak Flame",
            primitives=[
                PathPrim(
                    "M 11.6 2.3 "
                    "C 13.3 4.1 14.1 6.2 13.7 8.4 "
                    "C 13.5 9.3 14.4 9.8 15.1 9.2 "
                    "C 15.8 8.6 16.3 7.7 16.5 6.7 "
                    "C 18.3 8.7 19.2 11.4 19.2 14.3 "
                    "A 7.2 7.2 0 0 1 4.8 14.3 "
                    "C 4.8 9.6 8.2 5.7 11.6 2.3 Z "
                    "M 12.0 12.2 "
                    "C 10.3 13.7 9.4 15.1 9.4 16.6 "
                    "A 2.6 2.6 0 0 0 14.6 16.6 "
                    "C 14.6 15.1 13.7 13.7 12.0 12.2 Z",
                    stroke=False,
                    fill=True,
                    even_odd=True,
                ),
            ],
        ),
        IconSpec(
            swift_name="star",
            snake_name="star",
            kebab_name="star",
            kotlin_name="Star",
            category="Gamification & Status",
            label="Star Outline",
            primitives=[
                PathPrim(rounded_polygon_d(star_pts_outline, 0.55)),
            ],
        ),
        IconSpec(
            swift_name="starFilled",
            snake_name="star_filled",
            kebab_name="star-filled",
            kotlin_name="StarFilled",
            category="Gamification & Status",
            label="Star Filled",
            primitives=[
                PathPrim(
                    rounded_polygon_d(
                        star_pts_filled,
                        [0.95 if i % 2 == 0 else 0.55 for i in range(10)],
                    ),
                    stroke=False,
                    fill=True,
                ),
            ],
        ),
        IconSpec(
            swift_name="heart",
            snake_name="heart",
            kebab_name="heart",
            kotlin_name="Heart",
            category="Gamification & Status",
            label="Heart Outline",
            primitives=[
                PathPrim(
                    "M 12 20.2 L 5.4 13.8 A 5.1 5.1 0 0 1 5.4 6.5 "
                    "A 5.0 5.0 0 0 1 12 6.8 A 5.0 5.0 0 0 1 18.6 6.5 "
                    "A 5.1 5.1 0 0 1 18.6 13.8 L 12 20.2 Z"
                ),
            ],
        ),
        IconSpec(
            swift_name="heartFilled",
            snake_name="heart_filled",
            kebab_name="heart-filled",
            kotlin_name="HeartFilled",
            category="Gamification & Status",
            label="Heart Filled",
            primitives=[
                PathPrim(
                    "M 12 21.1 "
                    "C 11.5 21.1 11.0 20.9 10.6 20.5 "
                    "L 4.7 14.6 "
                    "A 5.9 5.9 0 0 1 4.7 6.1 "
                    "A 5.7 5.7 0 0 1 12 5.9 "
                    "A 5.7 5.7 0 0 1 19.3 6.1 "
                    "A 5.9 5.9 0 0 1 19.3 14.6 "
                    "L 13.4 20.5 "
                    "C 13.0 20.9 12.5 21.1 12 21.1 Z",
                    stroke=False,
                    fill=True,
                ),
            ],
        ),
        IconSpec(
            swift_name="trophy",
            snake_name="trophy",
            kebab_name="trophy",
            kotlin_name="Trophy",
            category="Gamification & Status",
            label="Trophy Cup",
            primitives=[
                PathPrim("M 7 4 H 17 V 9 A 5 5 0 0 1 7 9 V 4 Z"),
                PathPrim("M 7 6 H 4.8 A 2 2 0 0 0 2.8 8 V 8.8 A 3.2 3.2 0 0 0 6 12 H 7.4"),
                PathPrim("M 17 6 H 19.2 A 2 2 0 0 1 21.2 8 V 8.8 A 3.2 3.2 0 0 1 18 12 H 16.6"),
                LinePrim(12.0, 14.0, 12.0, 20.0),
                LinePrim(8.0, 20.0, 16.0, 20.0),
            ],
        ),
        IconSpec(
            swift_name="crown",
            snake_name="crown",
            kebab_name="crown",
            kotlin_name="Crown",
            category="Gamification & Status",
            label="Mastery Crown",
            primitives=[
                PathPrim("M 4 16.5 L 3 7.5 L 7.8 11.3 L 12 5 L 16.2 11.3 L 21 7.5 L 20 16.5 H 4 Z"),
                LinePrim(4.5, 20.0, 19.5, 20.0),
            ],
        ),
        IconSpec(
            swift_name="check",
            snake_name="check",
            kebab_name="check",
            kotlin_name="Check",
            category="Gamification & Status",
            label="Checkmark",
            primitives=[
                PathPrim("M 20 6.5 L 9.5 17 L 4.5 12"),
            ],
        ),
        IconSpec(
            swift_name="lock",
            snake_name="lock",
            kebab_name="lock",
            kotlin_name="Lock",
            category="Gamification & Status",
            label="Padlock",
            primitives=[
                RectPrim(x=5.0, y=11.0, width=14.0, height=10.0, rx=2.5),
                PathPrim("M 8 11 V 7 A 4 4 0 0 1 16 7 V 11"),
                LinePrim(12.0, 15.2, 12.0, 16.8),
            ],
        ),
        # ------------------------------------------------------------------
        # 3. Guitar & Music Domain (13)
        # ------------------------------------------------------------------
        IconSpec(
            swift_name="hand3d",
            snake_name="hand_3d",
            kebab_name="hand-3d",
            kotlin_name="Hand3d",
            category="Guitar & Music Domain",
            label="3D Hand Coach",
            primitives=[
                # Clean 5-finger open hand silhouette (Lucide precision 3-unit finger pitch)
                PathPrim("M 16.8 14.5 V 9.2 A 1.4 1.4 0 0 0 14 9.2"),
                PathPrim("M 14 11.2 V 6.6 A 1.4 1.4 0 0 0 11.2 6.6 V 11.2"),
                PathPrim("M 11.2 10.8 V 5.4 A 1.4 1.4 0 0 0 8.4 5.4 V 11.2"),
                PathPrim(
                    "M 8.4 11 V 7.8 A 1.4 1.4 0 0 0 5.6 7.8 V 14.8 "
                    "L 4.1 13.3 A 1.45 1.45 0 0 0 2.05 15.35 L 5.8 19.3 "
                    "C 7.1 20.7 8.9 21.5 11.0 21.5 H 11.6 "
                    "A 5.2 5.2 0 0 0 16.8 16.3 V 14.5"
                ),
                # Crisp 3D XYZ isometric axis badge in top-right corner
                PathPrim("M 19.2 4.6 V 2.1"),
                PathPrim("M 19.2 4.6 L 17.0 5.9"),
                PathPrim("M 19.2 4.6 L 21.4 5.9"),
            ],
        ),
        IconSpec(
            swift_name="cameraPhoto",
            snake_name="camera_photo",
            kebab_name="camera-photo",
            kotlin_name="CameraPhoto",
            category="Guitar & Music Domain",
            label="Real Photo Camera",
            primitives=[
                PathPrim(
                    "M 14.5 4.5 H 9.5 L 7.5 7 H 4.5 A 2 2 0 0 0 2.5 9 V 17.5 "
                    "A 2 2 0 0 0 4.5 19.5 H 19.5 A 2 2 0 0 0 21.5 17.5 V 9 "
                    "A 2 2 0 0 0 19.5 7 H 16.5 L 14.5 4.5 Z"
                ),
                CirclePrim(cx=12.0, cy=13.0, r=3.4),
            ],
        ),
        IconSpec(
            swift_name="capo",
            snake_name="capo",
            kebab_name="capo",
            kotlin_name="Capo",
            category="Guitar & Music Domain",
            label="Guitar Trigger Capo",
            primitives=[
                # Upper rubber fret-clamp bar + left pad tip meeting circular hinge
                PathPrim("M 3.8 8.2 V 5.8 H 16.6"),
                # Hinge pivot ring
                CirclePrim(cx=17.0, cy=8.3, r=2.5),
                # Continuous lower guitar-neck cradle jaw sweeping into front trigger lever
                PathPrim("M 5.4 11.4 Q 10.2 13.4 14.7 9.6 L 10.4 20.4"),
                # Swept outer rear grip handle + internal spring strut
                PathPrim("M 19.1 9.7 C 19.9 13.4 19.5 17.1 17.8 20.4"),
                LinePrim(12.6, 15.2, 19.2, 14.2),
            ],
        ),
        IconSpec(
            swift_name="anchorPin",
            snake_name="anchor_pin",
            kebab_name="anchor-pin",
            kotlin_name="AnchorPin",
            category="Guitar & Music Domain",
            label="Anchor Finger Pin",
            primitives=[
                PathPrim(
                    "M 12 3 A 5.5 5.5 0 0 0 6.5 8.5 "
                    "C 6.5 12.6 12 17.8 12 17.8 "
                    "C 12 17.8 17.5 12.6 17.5 8.5 "
                    "A 5.5 5.5 0 0 0 12 3 Z"
                ),
                CirclePrim(cx=12.0, cy=8.5, r=1.9),
                LinePrim(7.0, 21.0, 17.0, 21.0),
            ],
        ),
        IconSpec(
            swift_name="guitar",
            snake_name="guitar",
            kebab_name="guitar",
            kotlin_name="Guitar",
            category="Guitar & Music Domain",
            label="Acoustic Guitar",
            primitives=acoustic_guitar_primitives(),
        ),
        IconSpec(
            swift_name="chordGrid",
            snake_name="chord_grid",
            kebab_name="chord-grid",
            kotlin_name="ChordGrid",
            category="Guitar & Music Domain",
            label="Chord Diagram Grid",
            primitives=[
                # 4 strings x 2 fret spaces with overhanging top nut & 2 interior finger dots
                RectPrim(x=4.5, y=4.5, width=15.0, height=15.5, rx=1.5),
                LinePrim(3.5, 4.5, 20.5, 4.5),
                LinePrim(9.5, 4.5, 9.5, 20.0),
                LinePrim(14.5, 4.5, 14.5, 20.0),
                LinePrim(4.5, 12.25, 19.5, 12.25),
                CirclePrim(cx=9.5, cy=8.4, r=2.2, stroke=False, fill=True),
                CirclePrim(cx=14.5, cy=16.1, r=2.2, stroke=False, fill=True),
            ],
        ),
        IconSpec(
            swift_name="tabStaff",
            snake_name="tab_staff",
            kebab_name="tab-staff",
            kotlin_name="TabStaff",
            category="Guitar & Music Domain",
            label="Tab & Staff Notation",
            primitives=[
                LinePrim(3.0, 6.0, 13.0, 6.0),
                LinePrim(3.0, 12.0, 11.5, 12.0),
                LinePrim(3.0, 18.0, 10.0, 18.0),
                CirclePrim(cx=16.0, cy=17.5, r=2.5),
                PathPrim("M 18.5 17.5 V 5.5 C 20.4 6.4 21.4 7.8 21.4 9.8"),
            ],
        ),
        IconSpec(
            swift_name="scanTab",
            snake_name="scan_tab",
            kebab_name="scan-tab",
            kotlin_name="ScanTab",
            category="Guitar & Music Domain",
            label="Scan Tab OMR",
            primitives=[
                PathPrim("M 3 8 V 5 A 2 2 0 0 1 5 3 H 8"),
                PathPrim("M 16 3 H 19 A 2 2 0 0 1 21 5 V 8"),
                PathPrim("M 21 16 V 19 A 2 2 0 0 1 19 21 H 16"),
                PathPrim("M 8 21 H 5 A 2 2 0 0 1 3 19 V 16"),
                CirclePrim(cx=10.6, cy=15.0, r=2.2),
                PathPrim("M 12.8 15 V 7.5 L 17 9.2"),
            ],
        ),
        IconSpec(
            swift_name="metronome",
            snake_name="metronome",
            kebab_name="metronome",
            kotlin_name="Metronome",
            category="Guitar & Music Domain",
            label="Metronome",
            primitives=[
                PathPrim(
                    "M 5.5 20.5 L 9.1 4.6 A 1.5 1.5 0 0 1 10.56 3.4 H 13.44 "
                    "A 1.5 1.5 0 0 1 14.9 4.6 L 18.5 20.5 H 5.5 Z"
                ),
                LinePrim(6.6, 16.2, 17.4, 16.2),
                LinePrim(12.0, 16.2, 19.5, 6.2),
            ],
        ),
        IconSpec(
            swift_name="ear",
            snake_name="ear",
            kebab_name="ear",
            kotlin_name="Ear",
            category="Guitar & Music Domain",
            label="Ear Training",
            primitives=[
                PathPrim(
                    "M 8.2 9 A 5.7 5.7 0 0 1 19.6 9 "
                    "C 19.6 12.6 17.2 14.3 16.1 16.4 "
                    "C 15.4 17.8 14.6 19.2 12.7 19.2 "
                    "A 2.6 2.6 0 0 1 10.1 16.6"
                ),
                PathPrim("M 11.3 9 A 2.6 2.6 0 0 1 16.5 9 C 16.5 10.5 15.4 11.4 14.3 12.3"),
                PathPrim("M 4.2 7.5 A 6.5 6.5 0 0 0 4.2 13.5"),
            ],
        ),
        IconSpec(
            swift_name="rotateCw",
            snake_name="rotate_cw",
            kebab_name="rotate-cw",
            kotlin_name="RotateCw",
            category="Guitar & Music Domain",
            label="Rotate Clockwise",
            primitives=[
                PathPrim("M 21 12 A 9 9 0 1 1 12 3 C 14.52 3 16.93 4 18.74 5.74 L 21 8"),
                PathPrim("M 21 3 V 8 H 16"),
            ],
        ),
        IconSpec(
            swift_name="rotateCcw",
            snake_name="rotate_ccw",
            kebab_name="rotate-ccw",
            kotlin_name="RotateCcw",
            category="Guitar & Music Domain",
            label="Rotate Counter-Clockwise",
            primitives=[
                PathPrim("M 3 12 A 9 9 0 1 0 12 3 C 9.48 3 7.07 4 5.26 5.74 L 3 8"),
                PathPrim("M 3 3 V 8 H 8"),
            ],
        ),
        IconSpec(
            swift_name="speed",
            snake_name="speed",
            kebab_name="speed",
            kotlin_name="Speed",
            category="Guitar & Music Domain",
            label="Tempo Speed Gauge",
            primitives=[
                PathPrim("M 4.2 18.5 A 9 9 0 1 1 19.8 18.5"),
                CirclePrim(cx=12.0, cy=14.5, r=2.0),
                LinePrim(13.41, 13.09, 16.8, 9.7),
            ],
        ),
        # ------------------------------------------------------------------
        # 4. Controls & Studio Views (15)
        # ------------------------------------------------------------------
        IconSpec(
            swift_name="mic",
            snake_name="mic",
            kebab_name="mic",
            kotlin_name="Mic",
            category="Controls & Studio Views",
            label="Microphone",
            primitives=[
                RectPrim(x=9.0, y=2.5, width=6.0, height=11.0, rx=3.0),
                PathPrim("M 5.5 10.5 A 6.5 6.5 0 0 0 18.5 10.5"),
                LinePrim(12.0, 17.0, 12.0, 21.0),
                LinePrim(8.5, 21.0, 15.5, 21.0),
            ],
        ),
        IconSpec(
            swift_name="micOff",
            snake_name="mic_off",
            kebab_name="mic-off",
            kotlin_name="MicOff",
            category="Controls & Studio Views",
            label="Microphone Muted",
            primitives=[
                LinePrim(3.0, 3.0, 21.0, 21.0),
                PathPrim("M 9.3 4.3 A 3 3 0 0 1 15 5.5 V 12.0"),
                PathPrim("M 9 10.6 A 3 3 0 0 0 11.2 13.4"),
                PathPrim("M 5.5 10.5 A 6.5 6.5 0 0 0 14.0 16.7"),
                PathPrim("M 18.5 10.5 C 18.5 11.5 18.28 12.45 17.88 13.3"),
                LinePrim(12.0, 17.0, 12.0, 21.0),
                LinePrim(8.5, 21.0, 15.5, 21.0),
            ],
        ),
        IconSpec(
            swift_name="speaker",
            snake_name="speaker",
            kebab_name="speaker",
            kotlin_name="Speaker",
            category="Controls & Studio Views",
            label="Audio Speaker",
            primitives=[
                PathPrim(
                    "M 11 5 L 6.5 9 H 3.5 A 1 1 0 0 0 2.5 10 V 14 "
                    "A 1 1 0 0 0 3.5 15 H 6.5 L 11 19 V 5 Z"
                ),
                PathPrim("M 15.2 8.8 A 4.8 4.8 0 0 1 15.2 15.2"),
                PathPrim("M 18.5 5.8 A 8.8 8.8 0 0 1 18.5 18.2"),
            ],
        ),
        IconSpec(
            swift_name="play",
            snake_name="play",
            kebab_name="play",
            kotlin_name="Play",
            category="Controls & Studio Views",
            label="Play",
            primitives=[
                PathPrim(
                    rounded_polygon_d([(6.2, 4.0), (20.2, 12.0), (6.2, 20.0)], 1.6),
                    stroke=False,
                    fill=True,
                ),
            ],
        ),
        IconSpec(
            swift_name="pause",
            snake_name="pause",
            kebab_name="pause",
            kotlin_name="Pause",
            category="Controls & Studio Views",
            label="Pause",
            primitives=[
                RectPrim(x=5.8, y=4.5, width=4.2, height=15.0, rx=1.5, stroke=False, fill=True),
                RectPrim(x=14.0, y=4.5, width=4.2, height=15.0, rx=1.5, stroke=False, fill=True),
            ],
        ),
        IconSpec(
            swift_name="refresh",
            snake_name="refresh",
            kebab_name="refresh",
            kotlin_name="Refresh",
            category="Controls & Studio Views",
            label="Spaced Review Refresh",
            primitives=[
                PathPrim("M 3.8 10 A 8.5 8.5 0 0 1 18.2 6.2 L 20.5 8.5"),
                PathPrim("M 20.5 4 V 8.5 H 16"),
                PathPrim("M 20.2 14 A 8.5 8.5 0 0 1 5.8 17.8 L 3.5 15.5"),
                PathPrim("M 3.5 20 V 15.5 H 8"),
            ],
        ),
        IconSpec(
            swift_name="quiz",
            snake_name="quiz",
            kebab_name="quiz",
            kotlin_name="Quiz",
            category="Controls & Studio Views",
            label="Quiz Question",
            primitives=[
                CirclePrim(cx=12.0, cy=12.0, r=9.5),
                PathPrim("M 9.4 9.2 A 2.6 2.6 0 0 1 14.5 10.0 C 14.5 11.7 12 12.2 12 13.8"),
                CirclePrim(cx=12.0, cy=17.3, r=1.15, stroke=False, fill=True),
            ],
        ),
        IconSpec(
            swift_name="theory",
            snake_name="theory",
            kebab_name="theory",
            kotlin_name="Theory",
            category="Controls & Studio Views",
            label="Music Theory Lightbulb",
            primitives=[
                PathPrim(
                    "M 15 14.2 C 15.2 13.2 15.7 12.5 16.5 11.7 "
                    "C 17.5 10.8 18 9.5 18 8.2 A 6 6 0 0 0 6 8.2 "
                    "C 6 9.5 6.5 10.8 7.5 11.7 C 8.3 12.5 8.8 13.2 9 14.2"
                ),
                LinePrim(9.0, 17.5, 15.0, 17.5),
                LinePrim(10.2, 20.8, 13.8, 20.8),
                PathPrim("M 10.6 9.2 L 12 10.8 L 13.4 9.2"),
            ],
        ),
        IconSpec(
            swift_name="eyePov",
            snake_name="eye_pov",
            kebab_name="eye-pov",
            kotlin_name="EyePov",
            category="Controls & Studio Views",
            label="Player POV Eye",
            primitives=[
                PathPrim(
                    "M 2.5 12 C 4.5 7.5 8.0 5.5 12 5.5 "
                    "C 16.0 5.5 19.5 7.5 21.5 12 "
                    "C 19.5 16.5 16.0 18.5 12 18.5 "
                    "C 8.0 18.5 4.5 16.5 2.5 12 Z"
                ),
                CirclePrim(cx=12.0, cy=12.0, r=3.0),
            ],
        ),
        IconSpec(
            swift_name="cubeAngle",
            snake_name="cube_angle",
            kebab_name="cube-angle",
            kotlin_name="CubeAngle",
            category="Controls & Studio Views",
            label="3/4 Isometric Cube",
            primitives=[
                PathPrim(rounded_polygon_d(cube_hex, 1.3)),
                PathPrim("M 3.9 7.3 L 12 12 L 20.1 7.3"),
                LinePrim(12.0, 21.3, 12.0, 12.0),
            ],
        ),
        IconSpec(
            swift_name="archTunnel",
            snake_name="arch_tunnel",
            kebab_name="arch-tunnel",
            kotlin_name="ArchTunnel",
            category="Controls & Studio Views",
            label="Finger Arch Tunnel",
            primitives=[
                LinePrim(3.0, 19.5, 21.0, 19.5),
                PathPrim("M 5 19.5 C 5 8.5 8 4.5 12 4.5 C 16 4.5 19 8.5 19 19.5"),
                CirclePrim(cx=12.0, cy=14.3, r=2.0),
            ],
        ),
        IconSpec(
            swift_name="targetFront",
            snake_name="target_front",
            kebab_name="target-front",
            kotlin_name="TargetFront",
            category="Controls & Studio Views",
            label="Front Crosshair Target",
            primitives=[
                CirclePrim(cx=12.0, cy=12.0, r=8.5),
                CirclePrim(cx=12.0, cy=12.0, r=3.0),
                LinePrim(12.0, 2.0, 12.0, 5.0),
                LinePrim(12.0, 19.0, 12.0, 22.0),
                LinePrim(2.0, 12.0, 5.0, 12.0),
                LinePrim(19.0, 12.0, 22.0, 12.0),
            ],
        ),
        IconSpec(
            swift_name="paletteBand",
            snake_name="palette_band",
            kebab_name="palette-band",
            kotlin_name="PaletteBand",
            category="Controls & Studio Views",
            label="Finger Color Swatch",
            primitives=[
                PathPrim(
                    "M 12 2.5 A 9.5 9.5 0 0 0 2.5 12 A 9.5 9.5 0 0 0 12 21.5 "
                    "C 13.4 21.5 14.5 20.4 14.5 19 "
                    "C 14.5 18.4 14.3 17.8 13.9 17.4 "
                    "C 13.5 17 13.3 16.5 13.3 15.9 "
                    "A 2.5 2.5 0 0 1 15.8 13.4 H 18 "
                    "A 3.5 3.5 0 0 0 21.5 9.9 "
                    "C 21.5 5.7 17.2 2.5 12 2.5 Z"
                ),
                CirclePrim(cx=7.3, cy=12.2, r=1.4, stroke=False, fill=True),
                CirclePrim(cx=9.8, cy=7.7, r=1.4, stroke=False, fill=True),
                CirclePrim(cx=14.8, cy=7.8, r=1.4, stroke=False, fill=True),
            ],
        ),
        IconSpec(
            swift_name="calendarPlan",
            snake_name="calendar_plan",
            kebab_name="calendar-plan",
            kotlin_name="CalendarPlan",
            category="Controls & Studio Views",
            label="Practice Roadmap Calendar",
            primitives=[
                RectPrim(x=3.0, y=4.5, width=18.0, height=17.0, rx=2.5),
                LinePrim(8.0, 2.5, 8.0, 6.5),
                LinePrim(16.0, 2.5, 16.0, 6.5),
                LinePrim(3.0, 10.0, 21.0, 10.0),
                LinePrim(7.5, 14.5, 10.5, 14.5),
                LinePrim(13.5, 14.5, 16.5, 14.5),
                LinePrim(7.5, 18.0, 12.5, 18.0),
            ],
        ),
        IconSpec(
            swift_name="sparkles",
            snake_name="sparkles",
            kebab_name="sparkles",
            kotlin_name="Sparkles",
            category="Controls & Studio Views",
            label="Sparkles Highlight",
            primitives=[
                PathPrim(
                    "M 10.5 5.2 "
                    "Q 11.7 11.8 18.3 13.0 "
                    "Q 11.7 14.2 10.5 20.8 "
                    "Q 9.3 14.2 2.7 13.0 "
                    "Q 9.3 11.8 10.5 5.2 Z"
                ),
                LinePrim(18.5, 2.8, 18.5, 8.2),
                LinePrim(15.8, 5.5, 21.2, 5.5),
            ],
        ),
    ]


# ============================================================================
# Exact W3C SVG Path Parser & Dense Geometric Sampler
# ============================================================================

TOKEN_RE = re.compile(r"[MmLlHhVvCcSsQqTtAaZz]|[-+]?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?")


def _arc_to_polyline(
    x1: float,
    y1: float,
    rx: float,
    ry: float,
    phi_deg: float,
    large_arc: int,
    sweep: int,
    x2: float,
    y2: float,
    max_step: float = 0.03,
) -> list[tuple[float, float]]:
    """W3C SVG 1.1 Appendix F.6.5 endpoint-to-center elliptical arc evaluator."""
    if math.hypot(x2 - x1, y2 - y1) < 1e-6:
        return []
    rx = abs(rx)
    ry = abs(ry)
    if rx < 1e-6 or ry < 1e-6:
        return [(x2, y2)]

    phi = math.radians(phi_deg % 360.0)
    cos_phi, sin_phi = math.cos(phi), math.sin(phi)

    dx2, dy2 = (x1 - x2) / 2.0, (y1 - y2) / 2.0
    x1p = cos_phi * dx2 + sin_phi * dy2
    y1p = -sin_phi * dx2 + cos_phi * dy2

    lam = (x1p * x1p) / (rx * rx) + (y1p * y1p) / (ry * ry)
    if lam > 1.0:
        scale = math.sqrt(lam)
        rx *= scale
        ry *= scale

    num = max(0.0, rx * rx * ry * ry - rx * rx * y1p * y1p - ry * ry * x1p * x1p)
    den = rx * rx * y1p * y1p + ry * ry * x1p * x1p
    sq = math.sqrt(num / den) if den > 1e-12 else 0.0
    if bool(large_arc) == bool(sweep):
        sq = -sq

    cxp = sq * (rx * y1p / ry)
    cyp = sq * (-ry * x1p / rx)

    cx = cos_phi * cxp - sin_phi * cyp + (x1 + x2) / 2.0
    cy = sin_phi * cxp + cos_phi * cyp + (y1 + y2) / 2.0

    def vec_angle(ux: float, uy: float, vx: float, vy: float) -> float:
        dot = ux * vx + uy * vy
        det = ux * vy - uy * vx
        return math.atan2(det, dot)

    ux = (x1p - cxp) / rx
    uy = (y1p - cyp) / ry
    vx = (-x1p - cxp) / rx
    vy = (-y1p - cyp) / ry

    theta1 = vec_angle(1.0, 0.0, ux, uy)
    dtheta = vec_angle(ux, uy, vx, vy)
    if not sweep and dtheta > 0:
        dtheta -= 2.0 * math.pi
    elif sweep and dtheta < 0:
        dtheta += 2.0 * math.pi

    arc_len = abs(dtheta) * max(rx, ry)
    steps = max(8, int(math.ceil(arc_len / max_step)))
    pts: list[tuple[float, float]] = []
    for k in range(1, steps + 1):
        t = theta1 + dtheta * (k / steps)
        ct, st = math.cos(t), math.sin(t)
        px = cos_phi * (rx * ct) - sin_phi * (ry * st) + cx
        py = sin_phi * (rx * ct) + cos_phi * (ry * st) + cy
        pts.append((px, py))
    return pts


def parse_path_subpaths(
    d: str, max_step: float = 0.03
) -> list[tuple[list[tuple[float, float]], bool]]:
    """Return list of (points, is_closed) subpaths densely sampled along curves."""
    tokens = TOKEN_RE.findall(d)
    subpaths: list[tuple[list[tuple[float, float]], bool]] = []
    curr_pts: list[tuple[float, float]] = []

    idx = 0
    cmd = ""
    cx, cy = 0.0, 0.0
    sx, sy = 0.0, 0.0
    last_ctrl: tuple[float, float] | None = None
    last_cmd = ""

    def next_float() -> float:
        nonlocal idx
        v = float(tokens[idx])
        idx += 1
        return v

    def add_line(nx: float, ny: float) -> None:
        if not curr_pts:
            curr_pts.append((cx, cy))
        dist = math.hypot(nx - cx, ny - cy)
        if dist > 1e-7:
            curr_pts.append((nx, ny))

    while idx < len(tokens):
        tok = tokens[idx]
        if tok.isalpha():
            cmd = tok
            idx += 1
        rel = cmd.islower()
        u_cmd = cmd.upper()

        if u_cmd == "M":
            if curr_pts:
                subpaths.append((curr_pts, False))
                curr_pts = []
            x = next_float() + (cx if rel else 0.0)
            y = next_float() + (cy if rel else 0.0)
            cx, cy = x, y
            sx, sy = x, y
            curr_pts = [(cx, cy)]
            cmd = "l" if rel else "L"
            last_ctrl = None
        elif u_cmd == "L":
            x = next_float() + (cx if rel else 0.0)
            y = next_float() + (cy if rel else 0.0)
            add_line(x, y)
            cx, cy = x, y
            last_ctrl = None
        elif u_cmd == "H":
            x = next_float() + (cx if rel else 0.0)
            add_line(x, cy)
            cx = x
            last_ctrl = None
        elif u_cmd == "V":
            y = next_float() + (cy if rel else 0.0)
            add_line(cx, y)
            cy = y
            last_ctrl = None
        elif u_cmd == "C":
            x1 = next_float() + (cx if rel else 0.0)
            y1 = next_float() + (cy if rel else 0.0)
            x2 = next_float() + (cx if rel else 0.0)
            y2 = next_float() + (cy if rel else 0.0)
            x = next_float() + (cx if rel else 0.0)
            y = next_float() + (cy if rel else 0.0)
            approx_len = (
                math.hypot(x1 - cx, y1 - cy)
                + math.hypot(x2 - x1, y2 - y1)
                + math.hypot(x - x2, y - y2)
            )
            steps = max(8, int(math.ceil(approx_len / max_step)))
            for k in range(1, steps + 1):
                t = k / steps
                mt = 1.0 - t
                px = (
                    mt**3 * cx
                    + 3 * mt**2 * t * x1
                    + 3 * mt * t**2 * x2
                    + t**3 * x
                )
                py = (
                    mt**3 * cy
                    + 3 * mt**2 * t * y1
                    + 3 * mt * t**2 * y2
                    + t**3 * y
                )
                curr_pts.append((px, py))
            cx, cy = x, y
            last_ctrl = (x2, y2)
        elif u_cmd == "S":
            if last_cmd in ("C", "S") and last_ctrl is not None:
                x1 = 2 * cx - last_ctrl[0]
                y1 = 2 * cy - last_ctrl[1]
            else:
                x1, y1 = cx, cy
            x2 = next_float() + (cx if rel else 0.0)
            y2 = next_float() + (cy if rel else 0.0)
            x = next_float() + (cx if rel else 0.0)
            y = next_float() + (cy if rel else 0.0)
            approx_len = (
                math.hypot(x1 - cx, y1 - cy)
                + math.hypot(x2 - x1, y2 - y1)
                + math.hypot(x - x2, y - y2)
            )
            steps = max(8, int(math.ceil(approx_len / max_step)))
            for k in range(1, steps + 1):
                t = k / steps
                mt = 1.0 - t
                px = (
                    mt**3 * cx
                    + 3 * mt**2 * t * x1
                    + 3 * mt * t**2 * x2
                    + t**3 * x
                )
                py = (
                    mt**3 * cy
                    + 3 * mt**2 * t * y1
                    + 3 * mt * t**2 * y2
                    + t**3 * y
                )
                curr_pts.append((px, py))
            cx, cy = x, y
            last_ctrl = (x2, y2)
        elif u_cmd == "Q":
            x1 = next_float() + (cx if rel else 0.0)
            y1 = next_float() + (cy if rel else 0.0)
            x = next_float() + (cx if rel else 0.0)
            y = next_float() + (cy if rel else 0.0)
            approx_len = math.hypot(x1 - cx, y1 - cy) + math.hypot(x - x1, y - y1)
            steps = max(6, int(math.ceil(approx_len / max_step)))
            for k in range(1, steps + 1):
                t = k / steps
                mt = 1.0 - t
                px = mt**2 * cx + 2 * mt * t * x1 + t**2 * x
                py = mt**2 * cy + 2 * mt * t * y1 + t**2 * y
                curr_pts.append((px, py))
            cx, cy = x, y
            last_ctrl = (x1, y1)
        elif u_cmd == "A":
            rx = next_float()
            ry = next_float()
            rot = next_float()
            large_arc = int(round(next_float()))
            sweep = int(round(next_float()))
            x = next_float() + (cx if rel else 0.0)
            y = next_float() + (cy if rel else 0.0)
            curr_pts.extend(
                _arc_to_polyline(cx, cy, rx, ry, rot, large_arc, sweep, x, y, max_step)
            )
            cx, cy = x, y
            last_ctrl = None
        elif u_cmd == "Z":
            if curr_pts:
                if math.hypot(curr_pts[-1][0] - sx, curr_pts[-1][1] - sy) > 1e-6:
                    curr_pts.append((sx, sy))
                subpaths.append((curr_pts, True))
                curr_pts = []
            cx, cy = sx, sy
            last_ctrl = None
        else:
            raise ValueError(f"Unsupported SVG path command: {cmd}")
        last_cmd = u_cmd

    if curr_pts:
        subpaths.append((curr_pts, False))
    return subpaths


# ============================================================================
# Subpixel Analytical Vector Rasterizer (NumPy SDF + Supersampled Polygon Fill)
# ============================================================================


def _min_distance_to_segments(
    px: np.ndarray, py: np.ndarray, segments: np.ndarray
) -> np.ndarray:
    """Compute exact Euclidean distance from grid (px, py) to N segments [x0, y0, x1, y1]."""
    min_d2 = np.full(px.shape, np.inf, dtype=np.float32)
    if len(segments) == 0:
        return min_d2

    # Chunk by 48 segments to stay fast and cache-friendly
    chunk_size = 48
    for start in range(0, len(segments), chunk_size):
        seg = segments[start : start + chunk_size]  # (K, 4)
        ax = seg[:, 0][None, None, :]
        ay = seg[:, 1][None, None, :]
        bx = seg[:, 2][None, None, :]
        by = seg[:, 3][None, None, :]

        abx = bx - ax
        aby = by - ay
        ab_len2 = np.maximum(abx * abx + aby * aby, 1e-10)

        apx = px[:, :, None] - ax
        apy = py[:, :, None] - ay
        t = np.clip((apx * abx + apy * aby) / ab_len2, 0.0, 1.0)

        dx = apx - t * abx
        dy = apy - t * aby
        d2 = np.min(dx * dx + dy * dy, axis=2)
        min_d2 = np.minimum(min_d2, d2)

    return np.sqrt(min_d2)


def render_icon_alpha(spec: IconSpec, size: int) -> np.ndarray:
    """
    Render an IconSpec to a float32 alpha mask in [0, 1] of shape (size, size).
    Uses 4x supersampled analytical Signed Distance Field for strokes (round caps/joins)
    and 12x supersampled polygon rasterization for fills, followed by exact 4x4 box integration.
    """
    ss = 4
    hi = size * ss
    coords = (np.arange(hi, dtype=np.float32) + 0.5) * (24.0 / hi)
    px, py = np.meshgrid(coords, coords)
    px_scale = 24.0 / hi  # size of 1 supersampled pixel in 24x24 units

    canvas = np.zeros((hi, hi), dtype=np.float32)

    for prim in spec.primitives:
        d_str = prim.to_path_d()
        subpaths = parse_path_subpaths(d_str, max_step=0.04)

        prim_alpha = np.zeros((hi, hi), dtype=np.float32)

        if prim.fill:
            fill_ss = 12
            f_hi = size * fill_ss
            f_scale = f_hi / 24.0
            accum_img = Image.new("1", (f_hi, f_hi), 0)
            for pts, _ in subpaths:
                if len(pts) < 3:
                    continue
                poly_img = Image.new("1", (f_hi, f_hi), 0)
                draw = ImageDraw.Draw(poly_img)
                scaled_pts = [(x * f_scale, y * f_scale) for x, y in pts]
                draw.polygon(scaled_pts, fill=1)
                if prim.even_odd:
                    accum_img = ImageChops.logical_xor(accum_img, poly_img)
                else:
                    accum_img = ImageChops.logical_or(accum_img, poly_img)
            fill_gray = accum_img.convert("L").resize((hi, hi), Image.Resampling.BOX)
            fill_cov = np.asarray(fill_gray, dtype=np.float32) / 255.0
            prim_alpha = np.maximum(prim_alpha, fill_cov)

        if prim.stroke:
            seg_list: list[list[float]] = []
            for pts, _ in subpaths:
                if len(pts) == 1:
                    x0, y0 = pts[0]
                    seg_list.append([x0, y0, x0, y0])
                else:
                    for i in range(len(pts) - 1):
                        x0, y0 = pts[i]
                        x1, y1 = pts[i + 1]
                        seg_list.append([x0, y0, x1, y1])
            if seg_list:
                segs = np.asarray(seg_list, dtype=np.float32)
                dist = _min_distance_to_segments(px, py, segs)
                sdf = dist - (prim.stroke_width * 0.5)
                stroke_cov = np.clip(0.5 - sdf / px_scale, 0.0, 1.0)
                prim_alpha = np.maximum(prim_alpha, stroke_cov)

        canvas = np.maximum(canvas, prim_alpha)

    # Exact 4x4 box integration downsample to (size, size)
    alpha = canvas.reshape(size, ss, size, ss).mean(axis=(1, 3))
    return np.clip(alpha, 0.0, 1.0)


def alpha_to_rgba_image(
    alpha: np.ndarray, rgb: tuple[int, int, int] = (0, 0, 0)
) -> Image.Image:
    h, w = alpha.shape
    rgba = np.zeros((h, w, 4), dtype=np.uint8)
    rgba[:, :, 0] = rgb[0]
    rgba[:, :, 1] = rgb[1]
    rgba[:, :, 2] = rgb[2]
    rgba[:, :, 3] = np.round(alpha * 255.0).astype(np.uint8)
    return Image.fromarray(rgba, mode="RGBA")


# ============================================================================
# Exporters: W3C SVG, Android VectorDrawable XML, PNGs, iOS Assets, Docs
# ============================================================================


def build_svg_string(spec: IconSpec) -> str:
    lines = [
        '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" '
        'viewBox="0 0 24 24" fill="none" stroke="currentColor" '
        'stroke-width="2" stroke-linecap="round" stroke-linejoin="round">'
    ]
    for prim in spec.primitives:
        lines.append(f"  {prim.to_svg_tag()}")
    lines.append("</svg>\n")
    return "\n".join(lines)


def build_android_vector_xml(spec: IconSpec) -> str:
    lines = [
        '<?xml version="1.0" encoding="utf-8"?>',
        '<vector xmlns:android="http://schemas.android.com/apk/res/android"',
        '    android:width="24dp"',
        '    android:height="24dp"',
        '    android:viewportWidth="24"',
        '    android:viewportHeight="24">',
    ]
    for prim in spec.primitives:
        d_str = prim.to_path_d()
        attrs = [f'android:pathData="{d_str}"']
        if prim.fill:
            attrs.append('android:fillColor="#FF000000"')
            if prim.even_odd:
                attrs.append('android:fillType="evenOdd"')
        else:
            attrs.append('android:fillColor="#00000000"')
        if prim.stroke:
            attrs.append('android:strokeColor="#FF000000"')
            attrs.append(f'android:strokeWidth="{fmt(prim.stroke_width)}"')
            attrs.append('android:strokeLineCap="round"')
            attrs.append('android:strokeLineJoin="round"')
        attr_block = "\n        ".join(attrs)
        lines.append(f"    <path\n        {attr_block} />")
    lines.append("</vector>\n")
    return "\n".join(lines)


def write_ios_asset_catalog(
    specs: Sequence[IconSpec],
    rendered: dict[tuple[str, int], Image.Image],
) -> None:
    IOS_ICONS_DIR.mkdir(parents=True, exist_ok=True)
    root_contents = {"info": {"author": "xcode", "version": 1}}
    (IOS_ICONS_DIR / "Contents.json").write_text(
        json.dumps(root_contents, indent=2) + "\n", encoding="utf-8"
    )

    for spec in specs:
        asset_name = f"sakura_ic_{spec.snake_name}"
        imageset_dir = IOS_ICONS_DIR / f"{asset_name}.imageset"
        imageset_dir.mkdir(parents=True, exist_ok=True)

        scale_map = [("1x", 24), ("2x", 48), ("3x", 96)]
        images_meta = []
        for scale_label, px in scale_map:
            fname = f"{asset_name}@{scale_label}.png"
            rendered[(spec.kebab_name, px)].save(imageset_dir / fname, format="PNG")
            images_meta.append(
                {
                    "filename": fname,
                    "idiom": "universal",
                    "scale": scale_label,
                }
            )

        contents = {
            "images": images_meta,
            "info": {"author": "xcode", "version": 1},
            "properties": {"template-rendering-intent": "template"},
        }
        (imageset_dir / "Contents.json").write_text(
            json.dumps(contents, indent=2) + "\n", encoding="utf-8"
        )


def write_catalog_and_readme(specs: Sequence[IconSpec]) -> None:
    # 1. manifest.json
    manifest = {
        "name": "SakuraIconKit",
        "version": "1.0.0",
        "grid": "24x24 (2px optical padding, 2px round stroke)",
        "count": len(specs),
        "icons": [
            {
                "kebab": s.kebab_name,
                "snake": s.snake_name,
                "swift": s.swift_name,
                "kotlin": s.kotlin_name,
                "category": s.category,
                "label": s.label,
                "svg": f"svg/{s.kebab_name}.svg",
                "png": {
                    "24": f"png/24/{s.kebab_name}.png",
                    "48": f"png/48/{s.kebab_name}.png",
                    "96": f"png/96/{s.kebab_name}.png",
                },
            }
            for s in specs
        ],
    }
    (KIT_DIR / "manifest.json").write_text(
        json.dumps(manifest, indent=2) + "\n", encoding="utf-8"
    )

    # 2. ICON_CATALOG.html (standalone interactive copy-paste catalog with inline SVGs)
    categories: dict[str, list[IconSpec]] = {}
    for s in specs:
        categories.setdefault(s.category, []).append(s)

    sections_html: list[str] = []
    for cat_name, cat_specs in categories.items():
        cards: list[str] = []
        for s in cat_specs:
            svg_code = build_svg_string(s).strip()
            escaped_svg = (
                svg_code.replace("&", "&amp;")
                .replace("<", "&lt;")
                .replace(">", "&gt;")
                .replace('"', "&quot;")
            )
            cards.append(
                f"""
        <button class="card" onclick="copySvg(this, `{s.kebab_name}`)" data-svg="{escaped_svg}" title="Click to copy SVG">
          <div class="preview">{svg_code}</div>
          <div class="name">{s.kebab_name}</div>
          <div class="meta">.{s.swift_name} · {s.kotlin_name}</div>
        </button>"""
            )
        sections_html.append(
            f"""
      <section class="group">
        <h2>{cat_name} <span>({len(cat_specs)})</span></h2>
        <div class="grid">{''.join(cards)}
        </div>
      </section>"""
        )

    html = f"""<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>SakuraIconKit — 44 Precision Geometric Vector Icons</title>
  <style>
    :root {{
      --bg: #F6F7F9;
      --surface: #FFFFFF;
      --border: #E5E7EB;
      --ink: #111827;
      --muted: #64748B;
      --accent: #16A34A;
    }}
    * {{ box-sizing: border-box; }}
    body {{
      margin: 0;
      padding: 40px 28px 72px;
      font-family: -apple-system, BlinkMacSystemFont, "Inter", "SF Pro Text", sans-serif;
      background: var(--bg);
      color: var(--ink);
    }}
    .wrap {{ max-width: 1120px; margin: 0 auto; }}
    header {{
      display: flex;
      flex-wrap: wrap;
      justify-content: space-between;
      align-items: flex-end;
      gap: 16px;
      margin-bottom: 32px;
      padding-bottom: 20px;
      border-bottom: 1px solid var(--border);
    }}
    h1 {{ margin: 0 0 6px; font-size: 26px; letter-spacing: -0.02em; }}
    .sub {{ margin: 0; color: var(--muted); font-size: 14px; }}
    .controls {{ display: flex; align-items: center; gap: 12px; }}
    .swatch {{
      width: 24px; height: 24px; border-radius: 999px; border: 2px solid #fff;
      box-shadow: 0 0 0 1px var(--border); cursor: pointer;
    }}
    .group {{ margin-bottom: 34px; }}
    h2 {{ font-size: 15px; font-weight: 600; color: var(--ink); margin: 0 0 12px; }}
    h2 span {{ color: var(--muted); font-weight: 500; }}
    .grid {{
      display: grid;
      grid-template-columns: repeat(auto-fill, minmax(148px, 1fr));
      gap: 12px;
    }}
    .card {{
      appearance: none;
      background: var(--surface);
      border: 1px solid var(--border);
      border-radius: 12px;
      padding: 18px 10px 14px;
      text-align: center;
      cursor: pointer;
      color: var(--icon-color, #111827);
      box-shadow: 0 4px 12px rgba(0, 0, 0, 0.03);
      transition: transform 0.12s ease, border-color 0.12s ease;
    }}
    .card:hover {{ transform: translateY(-1px); border-color: #CBD5E1; }}
    .preview {{
      display: flex; align-items: center; justify-content: center;
      height: 36px; margin-bottom: 10px;
    }}
    .preview svg {{ width: 26px; height: 26px; }}
    .name {{ font-size: 12.5px; font-weight: 600; color: #111827; margin-bottom: 3px; }}
    .meta {{ font-size: 10.5px; color: var(--muted); font-family: ui-monospace, SFMono-Regular, Menlo, monospace; }}
    #toast {{
      position: fixed; bottom: 24px; right: 24px;
      background: #0F172A; color: #fff; padding: 10px 16px;
      border-radius: 999px; font-size: 13px; opacity: 0;
      pointer-events: none; transition: opacity 0.18s ease;
    }}
    #toast.show {{ opacity: 1; }}
  </style>
</head>
<body>
  <div class="wrap">
    <header>
      <div>
        <h1>SakuraIconKit <span style="color:#64748B;font-weight:500;">v1.0</span></h1>
        <p class="sub">44 hand-crafted 24×24 geometric vector icons · 2px stroke · round caps &amp; joins · zero AI artifacts. Click any card to copy raw SVG.</p>
      </div>
      <div class="controls">
        <span style="font-size:12px;color:#64748B;">Live Tint:</span>
        <button class="swatch" style="background:#111827" onclick="setTint('#111827')" title="Charcoal"></button>
        <button class="swatch" style="background:#16A34A" onclick="setTint('#16A34A')" title="Brand Green"></button>
        <button class="swatch" style="background:#F59E0B" onclick="setTint('#F59E0B')" title="Amber"></button>
        <button class="swatch" style="background:#F43F5E" onclick="setTint('#F43F5E')" title="Rose"></button>
        <button class="swatch" style="background:#2563EB" onclick="setTint('#2563EB')" title="Blue"></button>
      </div>
    </header>
    {''.join(sections_html)}
  </div>
  <div id="toast">Copied SVG</div>
  <script>
    function setTint(hex) {{
      document.documentElement.style.setProperty('--icon-color', hex);
    }}
    function copySvg(btn, name) {{
      const svg = btn.getAttribute('data-svg');
      navigator.clipboard.writeText(svg);
      const t = document.getElementById('toast');
      t.textContent = 'Copied ' + name + '.svg';
      t.classList.add('show');
      setTimeout(() => t.classList.remove('show'), 1400);
    }}
  </script>
</body>
</html>
"""
    (KIT_DIR / "ICON_CATALOG.html").write_text(html, encoding="utf-8")

    # 3. README.md (cross-project drop-in reuse guide)
    readme = """# SakuraIconKit — Portable Geometric Vector Design System

`SakuraIconKit` is a standalone, reusable **44-icon geometric design system** authored mathematically on a strict US `24×24` optical grid (`2px` safe padding, `2px` uniform stroke, `round` line caps & joins, `currentColor` dynamic tinting). Every SVG, PNG (`24px`, `48px`, `96px`), iOS Xcode template imageset, and Android `VectorDrawable` XML is deterministically compiled from `Tools/build_sakura_icon_kit.py` — zero AI raster generation, zero raw Unicode emojis.

You can copy `DesignSystem/SakuraIconKit` directly into **Piano for Free**, web apps, desktop tools, or any mobile project.

---

## Directory Layout

```text
DesignSystem/SakuraIconKit/
├── ICON_CATALOG.html      # Interactive browser catalog (click any icon to copy inline SVG + test live tints)
├── README.md              # Cross-platform integration guide
├── manifest.json          # Machine-readable metadata for all 44 icons (kebab, snake, Swift, Kotlin names)
├── svg/                   # 44 W3C-valid 24x24 SVGs (stroke="currentColor", fill="none")
│   ├── learn.svg
│   ├── hand-3d.svg
│   └── ...
└── png/                   # Supersampled anti-aliased transparent template PNGs (#000000 + straight alpha)
    ├── 24/                # 1x (24×24 px)
    ├── 48/                # 2x (48×48 px)
    └── 96/                # 4x / 3x Retina (96×96 px)
```

---

## Quick Copy-Paste Integration Across Frameworks

### 1. Web (HTML / React / Next.js / Vue)

Because every SVG uses `stroke="currentColor"` (and `fill="currentColor"` on solid glyphs), icons inherit CSS `color` automatically:

```html
<!-- Inline SVG (inherits text color & scales cleanly) -->
<button class="btn" style="color: #111827;">
  <!-- Paste contents of svg/scan-tab.svg -->
  <span>Scan Tab</span>
</button>
```

With Vite / SVGR in React:

```tsx
import Hand3dIcon from './SakuraIconKit/svg/hand-3d.svg?react';

export function CoachTab() {
  return <Hand3dIcon width={18} height={18} className="text-slate-900" />;
}
```

### 2. iOS & macOS (SwiftUI)

Copy `SakuraIcons` into `Assets.xcassets` (each `.imageset` ships `1x`/`2x`/`3x` PNGs with `"template-rendering-intent": "template"`) and include `SakuraIcon.swift`:

```swift
SakuraIcon(.hand3d, size: 16)
SakuraIcon(.flame, size: 17, color: Color(hex: "#F59E0B"))
SakuraIcon(.heartFilled, size: 15, color: Color(hex: "#F43F5E"))
```

### 3. Android (Jetpack Compose)

Copy `ic_sakura_*.xml` into `app/src/main/res/drawable/` and `SakuraIcon.kt` into your UI package:

```kotlin
SakuraIcon(SakuraIconName.Hand3d, size = 16.dp)
SakuraIcon(SakuraIconName.Flame, size = 17.dp, tint = Color(0xFFF59E0B))
SakuraIcon(SakuraIconName.HeartFilled, size = 15.dp, tint = Color(0xFFF43F5E))
```

### 4. Flutter

Add `DesignSystem/SakuraIconKit/svg/` to `pubspec.yaml` assets and render with `flutter_svg`:

```dart
import 'package:flutter_svg/flutter_svg.dart';

SvgPicture.asset(
  'assets/SakuraIconKit/svg/tuner.svg',
  width: 18,
  height: 18,
  colorFilter: const ColorFilter.mode(Color(0xFF111827), BlendMode.srcIn),
);
```

*(Or use `Image.asset('assets/SakuraIconKit/png/48/tuner.png', width: 18, height: 18, color: Color(0xFF111827))` with zero packages!)*

### 5. React Native (Expo / Bare)

Using 1x/2x/3x PNGs or `react-native-svg`:

```tsx
import { Image } from 'react-native';

<Image
  source={require('./SakuraIconKit/png/48/capo.png')}
  style={{ width: 18, height: 18, tintColor: '#111827' }}
/>
```

---

## Rebuilding or Adding New Icons

Edit `build_icon_specs()` in `Tools/build_sakura_icon_kit.py` and run:

```bash
Tools/.venv/bin/python Tools/build_sakura_icon_kit.py
```

This regenerates all SVGs, `24/48/96` PNGs, `ICON_CATALOG.html`, iOS `Assets.xcassets/SakuraIcons`, Android `res/drawable/ic_sakura_*.xml`, and the `4x` visual QA sheet `/tmp/sakura_icon_kit_sheet.png`.
"""
    (KIT_DIR / "README.md").write_text(readme, encoding="utf-8")


# ============================================================================
# 4x Visual QA Contact Sheet (/tmp/sakura_icon_kit_sheet.png)
# ============================================================================


def _load_font(size: int, bold: bool = False) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = (
        [
            "/System/Library/Fonts/SFNS.ttf",
            "/System/Library/Fonts/Supplemental/Arial Bold.ttf",
            "/System/Library/Fonts/Helvetica.ttc",
        ]
        if bold
        else [
            "/System/Library/Fonts/SFNS.ttf",
            "/System/Library/Fonts/Supplemental/Arial.ttf",
            "/System/Library/Fonts/Helvetica.ttc",
        ]
    )
    for p in candidates:
        if Path(p).exists():
            try:
                return ImageFont.truetype(p, size=size)
            except Exception:
                continue
    return ImageFont.load_default()


def render_contact_sheet(
    specs: Sequence[IconSpec],
    rendered_96: dict[str, np.ndarray],
    rendered_24: dict[str, np.ndarray],
) -> None:
    cols = 8
    rows = math.ceil(len(specs) / cols)
    card_w, card_h = 188, 178
    gap = 16
    pad_x, pad_y = 32, 32
    header_h = 74

    sheet_w = pad_x * 2 + cols * card_w + (cols - 1) * gap
    sheet_h = pad_y * 2 + header_h + rows * card_h + (rows - 1) * gap

    sheet = Image.new("RGBA", (sheet_w, sheet_h), (246, 247, 249, 255))
    draw = ImageDraw.Draw(sheet)

    title_font = _load_font(26, bold=True)
    sub_font = _load_font(15, bold=False)
    label_font = _load_font(14, bold=True)
    meta_font = _load_font(11, bold=False)

    draw.text(
        (pad_x, pad_y),
        "SakuraIconKit — 44-Icon 4x Geometric Contact Sheet (96px + 24px UI Scale)",
        fill=(17, 24, 39, 255),
        font=title_font,
    )
    draw.text(
        (pad_x, pad_y + 34),
        "Strict 24x24 US Optical Grid · 2px Round Stroke · Single Mathematical Vector Source (SVG + PNG + iOS + Android)",
        fill=(100, 116, 139, 255),
        font=sub_font,
    )

    # Accent tint showcase on gamification icons so we also verify template tinting
    tint_overrides: dict[str, tuple[int, int, int]] = {
        "flame": (245, 158, 11),
        "star-filled": (245, 158, 11),
        "heart-filled": (244, 63, 94),
    }

    for idx, spec in enumerate(specs):
        r = idx // cols
        c = idx % cols
        x0 = pad_x + c * (card_w + gap)
        y0 = pad_y + header_h + r * (card_h + gap)

        # Crisp white card + hairline border
        draw.rounded_rectangle(
            (x0, y0, x0 + card_w, y0 + card_h),
            radius=14,
            fill=(255, 255, 255, 255),
            outline=(229, 231, 235, 255),
            width=1,
        )

        # Subtle 24x24 optical bounding guide behind the 96px icon
        icon_x = x0 + (card_w - 96) // 2 - 14
        icon_y = y0 + 18
        draw.rounded_rectangle(
            (icon_x, icon_y, icon_x + 96, icon_y + 96),
            radius=8,
            fill=(248, 250, 252, 255),
            outline=(241, 245, 249, 255),
            width=1,
        )

        rgb = tint_overrides.get(spec.kebab_name, (17, 24, 39))
        img96 = alpha_to_rgba_image(rendered_96[spec.kebab_name], rgb=rgb)
        sheet.alpha_composite(img96, (icon_x, icon_y))

        # 1x (24px) actual-size pill preview on the right of the 96px box
        pill_x = icon_x + 96 + 10
        pill_y = icon_y + 32
        draw.rounded_rectangle(
            (pill_x, pill_y, pill_x + 32, pill_y + 32),
            radius=8,
            fill=(241, 243, 246, 255),
        )
        img24 = alpha_to_rgba_image(rendered_24[spec.kebab_name], rgb=rgb)
        sheet.alpha_composite(img24, (pill_x + 4, pill_y + 4))

        # Icon kebab name & Swift/Kotlin case underneath
        draw.text(
            (x0 + 12, y0 + 126),
            spec.kebab_name,
            fill=(17, 24, 39, 255),
            font=label_font,
        )
        draw.text(
            (x0 + 12, y0 + 148),
            f".{spec.swift_name} / {spec.kotlin_name}",
            fill=(100, 116, 139, 255),
            font=meta_font,
        )

    sheet.convert("RGB").save(CONTACT_SHEET_PATH, format="PNG")


# ============================================================================
# Main Entrypoint
# ============================================================================


def main() -> None:
    specs = build_icon_specs()
    assert len(specs) == 44, f"Expected 44 icons, got {len(specs)}"

    SVG_DIR.mkdir(parents=True, exist_ok=True)
    ANDROID_DRAWABLE_DIR.mkdir(parents=True, exist_ok=True)
    for sz in (24, 48, 96):
        (PNG_DIR / str(sz)).mkdir(parents=True, exist_ok=True)

    rendered_images: dict[tuple[str, int], Image.Image] = {}
    rendered_96_alpha: dict[str, np.ndarray] = {}
    rendered_24_alpha: dict[str, np.ndarray] = {}

    for spec in specs:
        # 1. W3C SVG
        svg_path = SVG_DIR / f"{spec.kebab_name}.svg"
        svg_path.write_text(build_svg_string(spec), encoding="utf-8")

        # 2. Android VectorDrawable XML
        xml_path = ANDROID_DRAWABLE_DIR / f"ic_sakura_{spec.snake_name}.xml"
        xml_path.write_text(build_android_vector_xml(spec), encoding="utf-8")

        # 3. Supersampled PNGs (24, 48, 96)
        for sz in (24, 48, 96):
            alpha = render_icon_alpha(spec, sz)
            if sz == 96:
                rendered_96_alpha[spec.kebab_name] = alpha
            elif sz == 24:
                rendered_24_alpha[spec.kebab_name] = alpha
            img = alpha_to_rgba_image(alpha, rgb=(0, 0, 0))
            rendered_images[(spec.kebab_name, sz)] = img
            img.save(PNG_DIR / str(sz) / f"{spec.kebab_name}.png", format="PNG")

    # 4. iOS Asset Catalog (1x/2x/3x template imagesets)
    write_ios_asset_catalog(specs, rendered_images)

    # 5. Catalog HTML + README + Manifest
    write_catalog_and_readme(specs)

    # 6. 4x Visual QA Contact Sheet
    render_contact_sheet(specs, rendered_96_alpha, rendered_24_alpha)

    print(
        f"Built {len(specs)} SakuraIconKit icons:\n"
        f"  - SVGs:            {SVG_DIR} ({len(specs)} files)\n"
        f"  - PNGs (24/48/96): {PNG_DIR} ({len(specs) * 3} files)\n"
        f"  - iOS Imagesets:   {IOS_ICONS_DIR} ({len(specs)} template imagesets)\n"
        f"  - Android Vectors: {ANDROID_DRAWABLE_DIR} ({len(specs)} ic_sakura_*.xml files)\n"
        f"  - Contact Sheet:   {CONTACT_SHEET_PATH}"
    )


if __name__ == "__main__":
    main()
