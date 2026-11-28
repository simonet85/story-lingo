"""Generate Storylingo launcher icons from a single drawn master.

Flat open book in cream on the Storylingo green, with an amber bookmark.
Run from the repo root: python tools/brand/generate_app_icons.py
"""

from pathlib import Path

from PIL import Image, ImageDraw

GREEN = (0x2F, 0x5D, 0x50, 255)
CREAM = (0xF7, 0xF1, 0xE6, 255)
AMBER = (0xE4, 0xA2, 0x3C, 255)

S = 4096  # supersampled master; all art coordinates are in 1024 space
K = S / 1024

ROOT = Path(__file__).resolve().parents[2]
RES = ROOT / "android/app/src/main/res"
IOS = ROOT / "ios/Runner/Assets.xcassets/AppIcon.appiconset"
IOS_LAUNCH = ROOT / "ios/Runner/Assets.xcassets/LaunchImage.imageset"
WEB = ROOT / "web"


def q(points, r):
    """Closed rounded polygon via quadratic fillets through each vertex."""
    n = len(points)
    path = []
    for i, v in enumerate(points):
        p = points[i - 1]
        nx = points[(i + 1) % n]
        ux, uy = p[0] - v[0], p[1] - v[1]
        wx, wy = nx[0] - v[0], nx[1] - v[1]
        lu = max((ux * ux + uy * uy) ** 0.5, 1e-6)
        lw = max((wx * wx + wy * wy) ** 0.5, 1e-6)
        t1 = (v[0] + ux / lu * r, v[1] + uy / lu * r)
        t2 = (v[0] + wx / lw * r, v[1] + wy / lw * r)
        for step in range(17):
            t = step / 16
            a = (1 - t) ** 2
            b = 2 * (1 - t) * t
            c = t ** 2
            path.append((a * t1[0] + b * v[0] + c * t2[0],
                         a * t1[1] + b * v[1] + c * t2[1]))
    return path


def draw_art(draw, dx=0, dy=0, scale=1.0):
    def pt(x, y):
        return ((512 + (x - 512) * scale + dx) * K,
                (512 + (y - 512) * scale + dy) * K)

    def poly(points, r, fill):
        draw.polygon([pt(x, y) for x, y in q(points, r)], fill=fill)

    poly([(262, 400), (492, 458), (492, 662), (262, 606)], 34, CREAM)
    poly([(762, 400), (532, 458), (532, 662), (762, 606)], 34, CREAM)
    # Bookmark flush with the right page's top edge, V notch at the bottom.
    poly([(632, 433), (706, 414), (706, 596), (669, 632), (632, 596)], 8, AMBER)


def master(with_bg, corner=0.22, art_scale=1.04, size=S):
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    if with_bg:
        if corner:
            mask = Image.new("L", (size, size), 0)
            ImageDraw.Draw(mask).rounded_rectangle(
                (0, 0, size - 1, size - 1), radius=int(size * corner), fill=255)
            img.paste(Image.new("RGBA", (size, size), GREEN), (0, 0), mask)
        else:
            img.paste(Image.new("RGBA", (size, size), GREEN), (0, 0))
    draw_art(ImageDraw.Draw(img), dy=-19, scale=art_scale)
    return img


def save(img, path, px, opaque=False):
    out = img.resize((px, px), Image.LANCZOS)
    if opaque:
        out = Image.alpha_composite(Image.new("RGBA", out.size, GREEN), out).convert("RGB")
    out.save(path)


def main():
    legacy = master(with_bg=True)
    adaptive = master(with_bg=False)
    ios = master(with_bg=True, corner=0)
    maskable = master(with_bg=True, corner=0, art_scale=0.82)

    for dpi, px in {"mdpi": 48, "hdpi": 72, "xhdpi": 96,
                    "xxhdpi": 144, "xxxhdpi": 192}.items():
        save(legacy, RES / f"mipmap-{dpi}/ic_launcher.png", px)
        save(adaptive, RES / f"mipmap-{dpi}/ic_launcher_foreground.png", px * 108 // 48)

    save(legacy, ROOT / "tools/brand/app_icon_1024.png", 1024)

    for name, px in {
        "Icon-App-20x20@1x": 20, "Icon-App-20x20@2x": 40, "Icon-App-20x20@3x": 60,
        "Icon-App-29x29@1x": 29, "Icon-App-29x29@2x": 58, "Icon-App-29x29@3x": 87,
        "Icon-App-40x40@1x": 40, "Icon-App-40x40@2x": 80, "Icon-App-40x40@3x": 120,
        "Icon-App-60x60@2x": 120, "Icon-App-60x60@3x": 180,
        "Icon-App-76x76@1x": 76, "Icon-App-76x76@2x": 152,
        "Icon-App-83.5x83.5@2x": 167,
        "Icon-App-1024x1024@1x": 1024,
    }.items():
        save(ios, IOS / f"{name}.png", px, opaque=True)

    save(ios, WEB / "favicon.png", 32, opaque=True)
    save(ios, WEB / "icons/Icon-192.png", 192, opaque=True)
    save(ios, WEB / "icons/Icon-512.png", 512, opaque=True)
    save(maskable, WEB / "icons/Icon-maskable-192.png", 192, opaque=True)
    save(maskable, WEB / "icons/Icon-maskable-512.png", 512, opaque=True)

    # Splash logo: the bare book mark on a transparent canvas. It sits on the
    # brand green native launch screen, so no background is baked in.
    splash = master(with_bg=False, corner=0, art_scale=1.35)
    (RES / "drawable-nodpi").mkdir(parents=True, exist_ok=True)
    save(splash, RES / "drawable-nodpi/splash_logo.png", 512)
    save(splash, IOS_LAUNCH / "LaunchImage.png", 128)
    save(splash, IOS_LAUNCH / "LaunchImage@2x.png", 256)
    save(splash, IOS_LAUNCH / "LaunchImage@3x.png", 384)

    print("icons and splash logo written")


if __name__ == "__main__":
    main()