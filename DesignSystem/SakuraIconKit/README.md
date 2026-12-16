# SakuraIconKit — Portable Geometric Vector Design System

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
