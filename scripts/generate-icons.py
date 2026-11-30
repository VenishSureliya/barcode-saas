#!/usr/bin/env python3
"""Regenerate every app icon from `branding/app-icon.png`.

One source, five platforms. Hand-editing the generated PNGs drifts them apart,
so change the source and run this again:

    pip install pillow
    python scripts/generate-icons.py

The source art is a 2:1 mark on white. Each target gets the mark scaled to a
share of the canvas, because the platforms crop differently:

  legacy launcher / iOS / web  80%  - nothing masks a legacy icon
  adaptive foreground          56%  - must sit inside Android's 66 dp safe zone
  maskable web icon            68%  - inside the 80% circle the platform keeps
  round launcher               68%  - inside the white disc
  favicon                      92%  - a 64 px icon has no room for margins

Backgrounds stay white: the supplied art is navy-and-red on white, and a
launcher tile is not the place to restyle it.
"""

from __future__ import annotations

import json
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "branding" / "app-icon.png"
BACKGROUND = (255, 255, 255)
WHITE = BACKGROUND + (255,)

# A pixel this far from white counts as artwork, not as a compression artefact.
CONTENT_THRESHOLD = 24

ANDROID_RES = ROOT / "apps/mobile/android/app/src/main/res"
IOS_SET = ROOT / "apps/mobile/ios/Runner/Assets.xcassets/AppIcon.appiconset"
WEB_ICONS = ROOT / "apps/web/web/icons"
WEB_ROOT = ROOT / "apps/web/web"


def content_box(image: Image.Image) -> tuple[int, int, int, int]:
    """The artwork's tight bounds, so the source's white margin is dropped."""
    diff = ImageChops.difference(image, Image.new("RGB", image.size, BACKGROUND))
    ink = diff.convert("L").point(lambda value: 255 if value > CONTENT_THRESHOLD else 0)
    box = ink.getbbox()
    if box is None:
        raise SystemExit(f"{SOURCE} is blank")
    return box


def scaled(art: Image.Image, size: int, ratio: float) -> Image.Image:
    """The art at `ratio` of `size`, in the art's own proportions."""
    width = max(1, round(size * ratio))
    height = max(1, round(width * art.height / art.width))
    return art.resize((width, height), Image.Resampling.LANCZOS)


def draw(art: Image.Image, size: int, ratio: float) -> Image.Image:
    """The art centred on a white square, its width set by `ratio`."""
    canvas = Image.new("RGB", (size, size), BACKGROUND)
    marker = scaled(art, size, ratio)
    canvas.paste(marker, ((size - marker.width) // 2, (size - marker.height) // 2))
    return canvas


def draw_round(art: Image.Image, size: int, ratio: float) -> Image.Image:
    """A white disc on transparent corners, for launchers older than Android 8."""
    canvas = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    # Supersample the ellipse so its edge is smooth at every size.
    disc = Image.new("L", (size * 4, size * 4), 0)
    ImageDraw.Draw(disc).ellipse((0, 0, size * 4 - 1, size * 4 - 1), fill=255)
    disc = disc.resize((size, size), Image.Resampling.LANCZOS)

    canvas.paste(Image.new("RGBA", (size, size), WHITE), (0, 0), disc)
    marker = scaled(art, size, ratio).convert("RGBA")
    canvas.paste(marker, ((size - marker.width) // 2, (size - marker.height) // 2), marker)
    return canvas


def save(image: Image.Image, path: Path) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path, "PNG", optimize=True)
    return path


def save_text(path: Path, text: str) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    # Always LF: Android's resource merger and git both expect it, and a
    # CRLF working copy otherwise rewrites the file on the next checkout.
    path.write_text(text, encoding="utf-8", newline="\n")
    return path


def android(art: Image.Image) -> list[Path]:
    written: list[Path] = []
    # 48 dp legacy icon, and the 108 dp adaptive layers at the same densities.
    densities = {
        "mdpi": (48, 108),
        "hdpi": (72, 162),
        "xhdpi": (96, 216),
        "xxhdpi": (144, 324),
        "xxxhdpi": (192, 432),
    }
    for density, (legacy, adaptive) in densities.items():
        folder = ANDROID_RES / f"mipmap-{density}"
        written.append(save(draw(art, legacy, 0.80), folder / "ic_launcher.png"))
        written.append(save(draw_round(art, legacy, 0.68), folder / "ic_launcher_round.png"))
        written.append(
            save(draw(art, adaptive, 0.56), folder / "ic_launcher_foreground.png")
        )

    for name in ("ic_launcher", "ic_launcher_round"):
        written.append(
            save_text(
                ANDROID_RES / "mipmap-anydpi-v26" / f"{name}.xml",
                '<?xml version="1.0" encoding="utf-8"?>\n'
                '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
                '    <background android:drawable="@color/ic_launcher_background" />\n'
                '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
                "</adaptive-icon>\n",
            )
        )
    written.append(
        save_text(
            ANDROID_RES / "values" / "ic_launcher_background.xml",
            '<?xml version="1.0" encoding="utf-8"?>\n'
            "<resources>\n"
            "    <!-- The adaptive icon's back layer; matches the art's white. -->\n"
            '    <color name="ic_launcher_background">#FFFFFF</color>\n'
            "</resources>\n",
        )
    )
    return written


def ios(art: Image.Image) -> list[Path]:
    contents = json.loads((IOS_SET / "Contents.json").read_text(encoding="utf-8"))
    written: list[Path] = []
    seen: set[str] = set()
    for image in contents.get("images", []):
        name = image.get("filename")
        # Phone, pad and store entries share files, so the same name repeats.
        if not name or name in seen:
            continue
        seen.add(name)
        side, _, _ = image["size"].partition("x")
        pixels = round(float(side) * float(image.get("scale", "1x").rstrip("x")))
        written.append(save(draw(art, pixels, 0.80), IOS_SET / name))
    return written


def web(art: Image.Image) -> list[Path]:
    return [
        save(draw(art, 192, 0.80), WEB_ICONS / "Icon-192.png"),
        save(draw(art, 512, 0.80), WEB_ICONS / "Icon-512.png"),
        save(draw(art, 192, 0.68), WEB_ICONS / "Icon-maskable-192.png"),
        save(draw(art, 512, 0.68), WEB_ICONS / "Icon-maskable-512.png"),
        save(draw(art, 64, 0.92), WEB_ROOT / "favicon.png"),
    ]


def main() -> None:
    source = Image.open(SOURCE).convert("RGB")
    if source.width != source.height:
        raise SystemExit(f"{SOURCE} should be square, is {source.size}")

    art = source.crop(content_box(source))
    if art.width / art.height < 1.2:
        raise SystemExit(
            f"The artwork is {art.width}x{art.height}; this script assumes a "
            "wide mark and would squeeze a square one."
        )

    written = [*android(art), *ios(art), *web(art)]
    for path in written:
        print(f"{path.relative_to(ROOT)}  {path.stat().st_size:,} B")


if __name__ == "__main__":
    main()
