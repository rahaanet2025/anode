#!/usr/bin/env python3
"""Draws every icon of the app from one paper-plane mark: the launcher icons, the in-app logo,
the tray icons and the splash images, raster and vector, for every platform.

CI runs it (tool/parvaz/apply.sh) before a build, so the repository keeps no copy of the binary
images: `python3 tool/parvaz/icons.py` writes them all again.
"""
import os
import sys

from PIL import Image, ImageDraw

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))

# The mark in a 64 x 64 box: a paper plane, its two halves split by the fold.
P1, P2, P3, P4 = (6, 30), (58, 6), (38, 58), (28, 36)
LEFT = (P1, P2, P4)
RIGHT = (P2, P3, P4)

BLUE_TOP = (46, 139, 255)
BLUE_BOTTOM = (10, 63, 214)
BLUE = "#1E6BF0"
WHITE = (255, 255, 255, 255)
PALE = (205, 224, 255, 255)


def path(rel):
    full = os.path.join(ROOT, rel)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    return full


def plane(draw, box, light, dark):
    """Draws the plane into box (x, y, size)."""
    x, y, s = box
    k = s / 64.0
    pts = lambda tri: [(x + px * k, y + py * k) for px, py in tri]
    draw.polygon(pts(LEFT), fill=light)
    draw.polygon(pts(RIGHT), fill=dark)


def gradient(size):
    img = Image.new("RGBA", (size, size))
    d = ImageDraw.Draw(img)
    for i in range(size):
        t = i / max(size - 1, 1)
        c = tuple(int(BLUE_TOP[j] + (BLUE_BOTTOM[j] - BLUE_TOP[j]) * t) for j in range(3)) + (255,)
        d.line([(0, i), (size, i)], fill=c)
    return img


def app_icon(size, rounded=True, round_mask=False, margin=0.2):
    """The launcher icon: the white plane on the blue gradient."""
    ss = size * 4
    img = gradient(ss)
    d = ImageDraw.Draw(img)
    m = int(ss * margin)
    plane(d, (m, m, ss - 2 * m), WHITE, PALE)
    if rounded or round_mask:
        mask = Image.new("L", (ss, ss), 0)
        md = ImageDraw.Draw(mask)
        if round_mask:
            md.ellipse((0, 0, ss - 1, ss - 1), fill=255)
        else:
            md.rounded_rectangle((0, 0, ss - 1, ss - 1), radius=int(ss * 0.225), fill=255)
        out = Image.new("RGBA", (ss, ss), (0, 0, 0, 0))
        out.paste(img, (0, 0), mask)
        img = out
    return img.resize((size, size), Image.LANCZOS)


def glyph(size, light, dark=None, margin=0.08):
    """The plane alone on a clear background."""
    ss = size * 4
    img = Image.new("RGBA", (ss, ss), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    m = int(ss * margin)
    plane(d, (m, m, ss - 2 * m), light, dark or light)
    return img.resize((size, size), Image.LANCZOS)


def hexrgba(h, a=255):
    h = h.lstrip("#")
    return tuple(int(h[i : i + 2], 16) for i in (0, 2, 4)) + (a,)


def save_ico(img, rel, sizes=(16, 24, 32, 48, 64, 128, 256)):
    img.save(path(rel), format="ICO", sizes=[(s, s) for s in sizes if s <= img.size[0]])


def svg_logo(light="#1E6BF0", dark="#0A3FD6"):
    def poly(tri):
        return " ".join(f"{x},{y}" for x, y in tri)

    return (
        '<svg width="64" height="64" viewBox="0 0 64 64" fill="none" xmlns="http://www.w3.org/2000/svg">\n'
        f'<polygon points="{poly(LEFT)}" fill="{light}"/>\n'
        f'<polygon points="{poly(RIGHT)}" fill="{dark}"/>\n'
        "</svg>\n"
    )


def android_vector(color_light, color_dark, box=(640, 640, 768), viewport=2048, size_dp=108):
    x, y, s = box
    k = s / 64.0

    def d(tri):
        (ax, ay), (bx, by), (cx, cy) = [(x + px * k, y + py * k) for px, py in tri]
        return f"M{ax:.1f},{ay:.1f}L{bx:.1f},{by:.1f}L{cx:.1f},{cy:.1f}Z"

    return f"""<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="{size_dp}dp"
    android:height="{size_dp}dp"
    android:viewportWidth="{viewport}"
    android:viewportHeight="{viewport}">
  <path
      android:pathData="{d(LEFT)}"
      android:fillColor="{color_light}"/>
  <path
      android:pathData="{d(RIGHT)}"
      android:fillColor="{color_dark}"/>
</vector>
"""


def write(rel, text):
    with open(path(rel), "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


def main():
    res = "android/app/src/main/res"

    # Android: the adaptive icon (vector foreground on a blue background) and its raster fallbacks.
    write(f"{res}/drawable/ic_launcher_foreground.xml", android_vector("#FFFFFFFF", "#FFCDE0FF"))
    write(f"{res}/drawable/ic_banner_foreground.xml", android_vector("#FFFFFFFF", "#FFCDE0FF"))
    write(f"{res}/drawable/android12splash.xml", android_vector("#FF1E6BF0", "#FF0A3FD6"))
    write(
        f"{res}/drawable/ic_launcher_background.xml",
        """<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="2048dp"
    android:height="2048dp"
    android:viewportWidth="2048"
    android:viewportHeight="2048">
  <path
      android:pathData="M0,0 L2048,0 L2048,2048 L0,2048 Z"
      android:fillColor="#FF1E6BF0" />
</vector>
""",
    )
    for density, size in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
        app_icon(size).save(path(f"{res}/mipmap-{density}/ic_launcher.webp"), "WEBP", lossless=True)
        app_icon(size, round_mask=True).save(path(f"{res}/mipmap-{density}/ic_launcher_round.webp"), "WEBP", lossless=True)
    glyph(36, WHITE).save(path(f"{res}/drawable-hdpi/ic_stat_logo.png"))
    glyph(24, WHITE).save(path(f"{res}/drawable-mdpi/ic_stat_logo.png"))
    glyph(324, hexrgba("#1E6BF0"), hexrgba("#0A3FD6"), margin=0.22).save(path(f"{res}/drawable-xxxhdpi/splash.png"))
    banner = Image.new("RGBA", (320, 180), hexrgba("#1E6BF0"))
    banner.alpha_composite(glyph(120, WHITE, PALE), (100, 30))
    banner.save(path(f"{res}/mipmap-xhdpi/ic_banner.png"))

    # The in-app logo, and the Icon Composer layer of iOS and macOS.
    write("assets/images/logo.svg", svg_logo())
    write("ios/Runner/AppIcon.icon/Assets/logo.svg", svg_logo("#FFFFFF", "#FFFFFF"))
    write("macos/Runner/AppIcon.icon/Assets/logo.svg", svg_logo("#FFFFFF", "#FFFFFF"))
    for icon in ("ios/Runner/AppIcon.icon/icon.json", "macos/Runner/AppIcon.icon/icon.json"):
        full = path(icon)
        if os.path.exists(full):
            text = open(full, encoding="utf-8").read()
            if "display-p3:0.29348,0.36978,0.88111" not in text:
                continue  # done before
            # the background blue, the plane white
            text = text.replace('"solid" : "srgb:1.00000,1.00000,1.00000,1.00000"', '"solid" : "srgb:0.11765,0.41961,0.94118,1.00000"', 1)
            text = text.replace('"solid" : "display-p3:0.29348,0.36978,0.88111,1.00000"', '"solid" : "srgb:1.00000,1.00000,1.00000,1.00000"')
            text = text.replace('"translation-in-points" : [\n              0,\n              -14\n            ]', '"translation-in-points" : [\n              0,\n              0\n            ]')
            write(icon, text)

    # iOS launch image.
    for suffix, size in {"": 256, "@2x": 512, "@3x": 768}.items():
        glyph(size, hexrgba("#1E6BF0"), hexrgba("#0A3FD6"), margin=0.3).save(
            path(f"ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage{suffix}.png")
        )

    # Desktop: the window and installer icon, the Linux package icon, the web icon.
    big = app_icon(1024)
    save_ico(app_icon(256), "windows/runner/resources/app_icon.ico")
    save_ico(app_icon(256), "assets/images/source/hiddify.ico")
    big.save(path("assets/images/source/ic_launcher_border.png"))
    big.save(path("web/icon.png"))

    # Tray icons: the plane in the colour of the state.
    tray = {
        "tray_icon": "#0A84FF",
        "tray_icon_dark": "#5E9CFF",
        "tray_icon_connected": "#30D158",
        "tray_icon_connected_dark": "#30D158",
        "tray_icon_connected_light": "#28A745",
        "tray_icon_connected_outlined": "#28A745",
        "tray_icon_disconnected": "#FF453A",
    }
    for name, color in tray.items():
        img = glyph(128, hexrgba(color), hexrgba(color, 200))
        img.save(path(f"assets/images/{name}.png"))
        if os.path.exists(path(f"assets/images/{name}.ico")) or name in ("tray_icon", "tray_icon_dark", "tray_icon_connected", "tray_icon_disconnected"):
            save_ico(glyph(256, hexrgba(color), hexrgba(color, 200)), f"assets/images/{name}.ico")
    glyph(2048, WHITE).save(path("assets/images/source/tray_icon.png"))
    glyph(2048, hexrgba("#30D158")).save(path("assets/images/source/tray_icon_connected.png"))
    glyph(2048, hexrgba("#FF453A")).save(path("assets/images/source/tray_icon_disconnected.png"))
    glyph(2048, WHITE).save(path("assets/images/source/ic_notify.png"))
    print("icons written")


if __name__ == "__main__":
    sys.exit(main())
