#!/usr/bin/env python3
"""Draws every icon of AnodE from one picture, tool/anode/icon.webp.b64 (the artwork, square and
full bleed, 640 px, as base64 so the repository holds text only): the launcher icons of every
platform, the in-app logo, the tray icons, the splash images and the icons of AnodE TV.

CI runs it (tool/anode/apply.sh) before a build; `python3 tool/anode/icons.py` writes them all
again.
"""
import base64
import io
import json
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
HERE = os.path.dirname(os.path.abspath(__file__))


def path(rel):
    full = os.path.join(ROOT, rel)
    os.makedirs(os.path.dirname(full), exist_ok=True)
    return full


def remove(rel):
    full = os.path.join(ROOT, rel)
    if os.path.exists(full):
        os.remove(full)


def write(rel, text):
    with open(path(rel), "w", encoding="utf-8", newline="\n") as f:
        f.write(text)


with open(os.path.join(HERE, "icon.webp.b64"), encoding="ascii") as f:
    ART = Image.open(io.BytesIO(base64.b64decode("".join(f.read().split())))).convert("RGBA")
ART.load()


def art(size):
    return ART.resize((size, size), Image.LANCZOS)


def edge_color():
    """The colour of the artwork's border: the background behind it."""
    small = ART.convert("RGB").resize((64, 64), Image.LANCZOS)
    px = [small.getpixel((x, y)) for x in range(64) for y in range(64) if x in (0, 63) or y in (0, 63)]
    return tuple(sum(p[i] for p in px) // len(px) for i in range(3))


BG = edge_color()
BG_HEX = "#{:02X}{:02X}{:02X}".format(*BG)


def masked(img, shape="rounded", radius=0.225):
    """img with its corners cut: a rounded square, as iOS and macOS draw icons, or a circle."""
    ss = img.size[0] * 4
    mask = Image.new("L", (ss, ss), 0)
    d = ImageDraw.Draw(mask)
    if shape == "circle":
        d.ellipse((0, 0, ss - 1, ss - 1), fill=255)
    else:
        d.rounded_rectangle((0, 0, ss - 1, ss - 1), radius=int(ss * radius), fill=255)
    mask = mask.resize(img.size, Image.LANCZOS)
    out = img.copy()
    out.putalpha(mask)
    return out


def on_canvas(img, size, bg=(0, 0, 0, 0)):
    canvas = Image.new("RGBA", (size, size), bg)
    canvas.alpha_composite(img, ((size - img.size[0]) // 2, (size - img.size[1]) // 2))
    return canvas


def with_dot(img, color):
    """img with a dot in the corner: the state of the connection in the tray."""
    out = img.copy()
    d = ImageDraw.Draw(out)
    s = out.size[0]
    r = s * 0.2
    d.ellipse((s - 2 * r - 1, s - 2 * r - 1, s - 1, s - 1), fill=color, outline=(0, 0, 0, 255), width=max(1, s // 40))
    return out


def letter_a(size, color=(255, 255, 255, 255)):
    """A plain A, for the places that take a one-colour silhouette (Android's status bar)."""
    ss = size * 4
    img = Image.new("RGBA", (ss, ss), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    w = ss * 0.16
    top, bottom = (ss * 0.5, ss * 0.1), ss * 0.9
    d.line([(ss * 0.14, bottom), top, (ss * 0.86, bottom)], fill=color, width=int(w), joint="curve")
    d.line([(ss * 0.08, ss * 0.66), (ss * 0.92, ss * 0.5)], fill=color, width=int(w * 0.6))
    return img.resize((size, size), Image.LANCZOS)


def save_ico(img, rel, sizes=(16, 24, 32, 48, 64, 128, 256)):
    img.save(path(rel), format="ICO", sizes=[(s, s) for s in sizes if s <= img.size[0]])


def png_data_uri(img):
    buf = io.BytesIO()
    img.save(buf, "PNG", optimize=True)
    return "data:image/png;base64," + base64.b64encode(buf.getvalue()).decode()


def main():
    res = "android/app/src/main/res"

    # Android: the adaptive icon. The artwork fills 84% of the 108 dp layer, so the 72 dp a
    # launcher shows holds all of it but its border, which is the background colour anyway.
    for gone in ("drawable/ic_launcher_foreground.xml", "drawable/ic_launcher_background.xml",
                 "drawable/android12splash.xml", "mipmap-anydpi-v26/ic_banner.xml"):
        remove(f"{res}/{gone}")
    fg = on_canvas(art(363), 432)
    fg.save(path(f"{res}/drawable-xxxhdpi/ic_launcher_foreground.png"))
    write(
        f"{res}/values/ic_launcher_background.xml",
        f'<?xml version="1.0" encoding="utf-8"?>\n<resources>\n    <color name="ic_launcher_background">{BG_HEX}</color>\n</resources>\n',
    )
    for density, size in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
        masked(art(size)).save(path(f"{res}/mipmap-{density}/ic_launcher.webp"), "WEBP", lossless=True)
        masked(art(size), "circle").save(path(f"{res}/mipmap-{density}/ic_launcher_round.webp"), "WEBP", lossless=True)
    # the splash of Android 12+: the icon in the middle of its 240 dp, inside the 160 dp it shows
    on_canvas(masked(art(600)), 960).save(path(f"{res}/drawable-xxxhdpi/android12splash.png"))
    masked(art(324)).save(path(f"{res}/drawable-xxxhdpi/splash.png"))
    letter_a(36).save(path(f"{res}/drawable-hdpi/ic_stat_logo.png"))
    letter_a(24).save(path(f"{res}/drawable-mdpi/ic_stat_logo.png"))
    # Android TV: the banner
    banner = Image.new("RGBA", (320, 180), BG + (255,))
    banner.alpha_composite(art(180), (70, 0))
    banner.save(path(f"{res}/mipmap-xhdpi/ic_banner.png"))

    # The in-app logo (an SVG for the app's own code, holding the picture).
    logo = masked(art(256))
    write(
        "assets/images/logo.svg",
        '<svg width="64" height="64" viewBox="0 0 64 64" xmlns="http://www.w3.org/2000/svg" '
        'xmlns:xlink="http://www.w3.org/1999/xlink">\n'
        f'<image x="0" y="0" width="64" height="64" xlink:href="{png_data_uri(logo)}"/>\n</svg>\n',
    )

    # iOS and macOS: the Icon Composer icon, one picture layer, no glass over it.
    icon_json = {
        "fill": {"solid": "srgb:{:.5f},{:.5f},{:.5f},1.00000".format(*(c / 255 for c in BG))},
        "groups": [
            {
                "layers": [
                    {
                        "image-name": "anode.png",
                        "name": "anode",
                        "glass": False,
                        "position": {"scale": 1, "translation-in-points": [0, 0]},
                    }
                ],
                "shadow": {"kind": "neutral", "opacity": 0.5},
                "translucency": {"enabled": False, "value": 0.5},
                "specular": False,
            }
        ],
        "supported-platforms": {"circles": ["watchOS"], "squares": "shared"},
    }
    for platform in ("ios", "macos"):
        base = f"{platform}/Runner/AppIcon.icon"
        if not os.path.isdir(os.path.join(ROOT, base)):
            continue
        remove(f"{base}/Assets/logo.svg")
        # 1024 px: a layer is drawn at its picture's size on the 1024 pt canvas, and a smaller one
        # leaves a border of the background around it
        art(1024).convert("RGB").save(path(f"{base}/Assets/anode.png"))
        write(f"{base}/icon.json", json.dumps(icon_json, indent=2) + "\n")

    # iOS launch screen: the artwork's background behind the launch image.
    Image.new("RGB", (8, 8), BG).save(path("ios/Runner/Assets.xcassets/LaunchBackground.imageset/background.png"))
    # iOS launch image.
    for suffix, size in {"": 200, "@2x": 400, "@3x": 600}.items():
        masked(art(size)).save(path(f"ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage{suffix}.png"))

    # Desktop: the window and installer icon, the Linux package icon, the web icon.
    rounded = masked(art(1024))
    save_ico(masked(art(256)), "windows/runner/resources/app_icon.ico")
    save_ico(masked(art(256)), "assets/images/source/hiddify.ico")
    rounded.save(path("assets/images/source/ic_launcher_border.png"))
    rounded.save(path("web/icon.png"))

    # Tray: the icon, with a green dot connected and a red one disconnected.
    tray = masked(art(128))
    states = {
        "tray_icon": None,
        "tray_icon_dark": None,
        "tray_icon_connected": (48, 209, 88, 255),
        "tray_icon_connected_dark": (48, 209, 88, 255),
        "tray_icon_connected_light": (40, 167, 69, 255),
        "tray_icon_connected_outlined": (40, 167, 69, 255),
        "tray_icon_disconnected": (255, 69, 58, 255),
    }
    for name, dot in states.items():
        img = with_dot(tray, dot) if dot else tray
        img.save(path(f"assets/images/{name}.png"))
        big = masked(art(256))
        save_ico(with_dot(big, dot) if dot else big, f"assets/images/{name}.ico")
    masked(art(1024)).save(path("assets/images/source/tray_icon.png"))
    with_dot(masked(art(1024)), (48, 209, 88, 255)).save(path("assets/images/source/tray_icon_connected.png"))
    with_dot(masked(art(1024)), (255, 69, 58, 255)).save(path("assets/images/source/tray_icon_disconnected.png"))
    letter_a(512).save(path("assets/images/source/ic_notify.png"))

    # AnodE TV (webOS): the launcher icons and the splash.
    if os.path.isdir(os.path.join(ROOT, "webos", "app")):
        masked(art(80), radius=0.18).save(path("webos/app/icon.png"))
        masked(art(130), radius=0.18).save(path("webos/app/largeIcon.png"))
        splash = Image.new("RGBA", (1920, 1080), BG + (255,))
        splash.alpha_composite(masked(art(420)), (750, 330))
        splash.convert("RGB").save(path("webos/app/splash.png"))
        logo.save(path("webos/app/logo.png"))
    print("icons written")


if __name__ == "__main__":
    sys.exit(main())
