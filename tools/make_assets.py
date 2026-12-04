#!/usr/bin/env python3
"""Generates every asset catalog + the team-radio notification sound.

    python3 tools/make_assets.py

Re-run after changing a livery colour. Icons are drawn from scratch (no third-party artwork).
"""
import json, math, os, random, struct, subprocess, wave
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

LIVERIES = {
    # id: (background, primary, secondary)
    "verde":   ((0x05, 0x13, 0x0E), (0xFF, 0x8A, 0x1F), (0x2E, 0x9E, 0x72)),
    "neon":    ((0x04, 0x07, 0x0A), (0x19, 0xE3, 0xD0), (0xC8, 0xFF, 0x3D)),
    "glacier": ((0x08, 0x0D, 0x13), (0x8F, 0xD3, 0xFF), (0xE8, 0xF1, 0xF8)),
    "crimson": ((0x0D, 0x09, 0x0A), (0xFF, 0x4D, 0x63), (0xC9, 0xCE, 0xD4)),
}


def mix(a, b, t):
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))


def icon(livery, size=1024):
    bg, primary, secondary = LIVERIES[livery]
    S = size * 2  # supersample
    img = Image.new("RGB", (S, S), bg)
    d = ImageDraw.Draw(img, "RGBA")

    # Vertical sheen
    top, bottom = mix(bg, (255, 255, 255), 0.07), mix(bg, (0, 0, 0), 0.5)
    for y in range(S):
        d.line([(0, y), (S, y)], fill=mix(top, bottom, y / S))

    # Carbon twill
    t = S // 48
    for r in range(S // t + 1):
        for c in range(S // t + 1):
            x, y = c * t, r * t
            if (r + c // 2) % 2 == 0:
                tri = [(x, y), (x + t, y), (x, y + t)]
            else:
                tri = [(x + t, y), (x + t, y + t), (x, y + t)]
            d.polygon(tri, fill=(255, 255, 255, 12) if (r + c) % 2 == 0 else (0, 0, 0, 60))

    # Livery stripe: a diagonal band low across the icon
    band = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    bd = ImageDraw.Draw(band)
    w = S * 0.11
    bd.polygon([(-S * 0.1, S * 0.86), (S * 1.1, S * 0.50), (S * 1.1, S * 0.50 + w), (-S * 0.1, S * 0.86 + w)],
               fill=secondary + (235,))
    bd.polygon([(-S * 0.1, S * 0.86 + w * 1.25), (S * 1.1, S * 0.50 + w * 1.25), (S * 1.1, S * 0.50 + w * 1.45),
                (-S * 0.1, S * 0.86 + w * 1.45)], fill=primary + (200,))
    img.paste(band, (0, 0), band)

    # Speed lines
    sl = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sd = ImageDraw.Draw(sl)
    for i, (y, length) in enumerate([(0.43, 0.30), (0.52, 0.38), (0.61, 0.26)]):
        x1 = S * 0.40
        x0 = x1 - S * length
        h = S * 0.028
        sd.rounded_rectangle([x0, S * y - h / 2, x1, S * y + h / 2], radius=h / 2, fill=(255, 255, 255, 200 - i * 40))
    img.paste(sl, (0, 0), sl)

    # The drop, leaning forward (shear applied to the outline points, not the bitmap)
    cx, cy, R = S * 0.54, S * 0.58, S * 0.22
    dist = R * 2.0
    a = math.acos(R / dist)
    phi = math.radians(11)  # lean the tip forward by rotating (keeps the bulb round)

    def shear(p):
        dx, dy = p[0] - cx, p[1] - cy
        return (cx + dx * math.cos(phi) - dy * math.sin(phi), cy + dx * math.sin(phi) + dy * math.cos(phi))

    tip = (cx, cy - dist)
    start = -math.pi / 2 + a
    arc = [(cx + R * math.cos(start + (2 * math.pi - 2 * a) * k / 180),
            cy + R * math.sin(start + (2 * math.pi - 2 * a) * k / 180)) for k in range(181)]

    def shoulder(p0, p1, side):
        # Quadratic curve from the tip to a tangent point, bulging outward: a fuller, softer drop.
        mx, my = (p0[0] + p1[0]) / 2, (p0[1] + p1[1]) / 2
        ctrl = (mx + side * R * 0.28, my - R * 0.05)
        return [((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * ctrl[0] + t * t * p1[0],
                 (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * ctrl[1] + t * t * p1[1]) for t in [i / 40 for i in range(41)]]

    pts = shoulder(tip, arc[0], 1) + arc + shoulder(arc[-1], tip, -1)
    pts = [shear(p) for p in pts]

    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).polygon(pts, fill=255)

    # Soft shadow
    shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    shadow.putalpha(mask.filter(ImageFilter.GaussianBlur(S * 0.02)).point(lambda v: int(v * 0.55)))
    img = img.convert("RGBA")
    img.alpha_composite(shadow, (int(S * 0.012), int(S * 0.022)))

    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ld = ImageDraw.Draw(layer)
    # Body with a vertical sheen
    for y in range(int(cy - dist), int(cy + R) + 1):
        t = (y - (cy - dist)) / (dist + R)
        ld.line([(0, y), (S, y)], fill=mix(mix(primary, (255, 255, 255), 0.18), mix(primary, (0, 0, 0), 0.12), t) + (255,))
    # Chequered base
    sq = R * 0.2
    y0 = cy + R * 0.42
    for r in range(4):
        for c in range(-8, 8):
            x = cx + c * sq
            col = (12, 12, 12, 255) if (r + c) % 2 == 0 else (245, 245, 240, 255)
            ld.polygon([shear((x, y0 + r * sq)), shear((x + sq, y0 + r * sq)),
                        shear((x + sq, y0 + (r + 1) * sq)), shear((x, y0 + (r + 1) * sq))], fill=col)
    clipped = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    clipped.paste(layer, (0, 0), mask)
    img.alpha_composite(clipped)

    # Glossy highlight, composited (not painted) so it brightens instead of punching a hole
    hl = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    hd = ImageDraw.Draw(hl)
    hx, hy = shear((cx - R * 0.42, cy - R * 0.35))
    hd.ellipse([hx - R * 0.16, hy - R * 0.38, hx + R * 0.16, hy + R * 0.38], fill=(255, 255, 255, 110))
    hl = hl.rotate(-12, center=(hx, hy)).filter(ImageFilter.GaussianBlur(S * 0.004))
    img.alpha_composite(hl)
    img = img.convert("RGB")

    return img.resize((size, size), Image.LANCZOS)


def write_json(path, obj):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w") as f:
        json.dump(obj, f, indent=2)


def catalog(path):
    write_json(os.path.join(path, "Contents.json"), {"info": {"author": "xcode", "version": 1}})


def appiconset(path, image, platform):
    os.makedirs(path, exist_ok=True)
    image.save(os.path.join(path, "icon-1024.png"))
    write_json(os.path.join(path, "Contents.json"), {
        "images": [{"filename": "icon-1024.png", "idiom": "universal", "platform": platform, "size": "1024x1024"}],
        "info": {"author": "xcode", "version": 1},
    })


def colorset(path, rgb):
    write_json(os.path.join(path, "Contents.json"), {
        "colors": [{"idiom": "universal", "color": {"color-space": "srgb", "components": {
            "red": f"{rgb[0] / 255:.3f}", "green": f"{rgb[1] / 255:.3f}", "blue": f"{rgb[2] / 255:.3f}", "alpha": "1.000"}}}],
        "info": {"author": "xcode", "version": 1},
    })


def radio_sound(path):
    """Team-radio chirp: squelch burst, two rising beeps, squelch tail. ~0.6 s."""
    rate = 44100
    random.seed(7)
    samples = []

    def noise(ms, amp):
        n = int(rate * ms / 1000)
        for i in range(n):
            env = math.sin(math.pi * i / n)
            samples.append(random.uniform(-1, 1) * amp * env)

    def beep(freq, ms, amp=0.45):
        n = int(rate * ms / 1000)
        for i in range(n):
            env = min(1, i / 300, (n - i) / 300)
            v = math.sin(2 * math.pi * freq * i / rate) + 0.25 * math.sin(4 * math.pi * freq * i / rate)
            samples.append(v * amp * env)

    def silence(ms):
        samples.extend([0.0] * int(rate * ms / 1000))

    noise(70, 0.35)
    silence(30)
    beep(1250, 90)
    silence(55)
    beep(1650, 120)
    silence(40)
    noise(140, 0.22)
    wav = path.replace(".caf", ".wav")
    with wave.open(wav, "w") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s)) * 32000)) for s in samples))
    subprocess.run(["afconvert", "-f", "caff", "-d", "LEI16", wav, path], check=True)
    os.remove(wav)


def main():
    app = os.path.join(ROOT, "App/Assets.xcassets")
    catalog(app)
    appiconset(os.path.join(app, "AppIcon.appiconset"), icon("verde"), "ios")
    for name in ("neon", "glacier", "crimson"):
        appiconset(os.path.join(app, f"AppIcon-{name.capitalize()}.appiconset"), icon(name), "ios")
    # Preview thumbnails for the garage (alternate icons can't be loaded as images at runtime).
    for name in LIVERIES:
        p = os.path.join(app, f"IconPreview-{name}.imageset")
        os.makedirs(p, exist_ok=True)
        icon(name, 180).save(os.path.join(p, "preview.png"))
        write_json(os.path.join(p, "Contents.json"), {
            "images": [{"filename": "preview.png", "idiom": "universal", "scale": "3x"}],
            "info": {"author": "xcode", "version": 1},
        })
    colorset(os.path.join(app, "AccentColor.colorset"), LIVERIES["verde"][1])
    colorset(os.path.join(app, "LaunchBackground.colorset"), LIVERIES["verde"][0])

    widgets = os.path.join(ROOT, "Widgets/Assets.xcassets")
    catalog(widgets)
    colorset(os.path.join(widgets, "AccentColor.colorset"), LIVERIES["verde"][1])
    colorset(os.path.join(widgets, "WidgetBackground.colorset"), LIVERIES["verde"][0])

    watch = os.path.join(ROOT, "Watch/Assets.xcassets")
    catalog(watch)
    appiconset(os.path.join(watch, "AppIcon.appiconset"), icon("verde"), "watchos")
    colorset(os.path.join(watch, "AccentColor.colorset"), LIVERIES["verde"][1])

    ww = os.path.join(ROOT, "WatchWidgets/Assets.xcassets")
    catalog(ww)
    colorset(os.path.join(ww, "AccentColor.colorset"), LIVERIES["verde"][1])

    os.makedirs(os.path.join(ROOT, "Resources"), exist_ok=True)
    radio_sound(os.path.join(ROOT, "Resources/radio.caf"))
    icon("verde", 512).save(os.path.join(ROOT, "screenshots/icon-verde.png"))
    print("assets written")


if __name__ == "__main__":
    main()
