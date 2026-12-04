#!/usr/bin/env python3
"""WCAG contrast check for every livery (python3 tools/contrast.py). Mirrors Shared/UI/Theme.swift."""
LIVERIES = {
    "verde":   dict(background=0x05130E, surface=0x0C211A, primary=0xFF8A1F, secondary=0x2E9E72, onPrimary=0x1A0D00),
    "neon":    dict(background=0x04070A, surface=0x0D151C, primary=0x19E3D0, secondary=0xC8FF3D, onPrimary=0x00201D),
    "glacier": dict(background=0x080D13, surface=0x131B24, primary=0x8FD3FF, secondary=0xE8F1F8, onPrimary=0x00243A),
    "crimson": dict(background=0x0D090A, surface=0x1C1416, primary=0xFF4D63, secondary=0xC9CED4, onPrimary=0x1F0005),
}
TIMING = dict(purple=0xB866FF, green=0x2BE36B, yellow=0xFFD60A)

def rgb(h): return [(h >> s & 0xFF) / 255 for s in (16, 8, 0)]
def lum(c):
    f = lambda v: v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4
    r, g, b = map(f, c)
    return 0.2126 * r + 0.7152 * g + 0.0722 * b
def ratio(a, b):
    la, lb = sorted([lum(a), lum(b)], reverse=True)
    return (la + 0.05) / (lb + 0.05)
def over(fg, alpha, bg): return [f * alpha + b * (1 - alpha) for f, b in zip(fg, bg)]

ok = True
for name, l in LIVERIES.items():
    bg, sf = rgb(l["background"]), rgb(l["surface"])
    checks = {
        "primary on background": (ratio(rgb(l["primary"]), bg), 4.5),
        "primary on surface": (ratio(rgb(l["primary"]), sf), 4.5),
        "onPrimary on primary": (ratio(rgb(l["onPrimary"]), rgb(l["primary"])), 4.5),
        "white on surface": (ratio([1, 1, 1], sf), 7),
        "dim text (55% white) on surface": (ratio(over([1, 1, 1], 0.55, sf), sf), 4.5),
        **{f"{k} on surface": (ratio(rgb(v), sf), 3) for k, v in TIMING.items()},
    }
    for label, (r, need) in checks.items():
        flag = "ok " if r >= need else "LOW"
        ok &= r >= need
        print(f"{name:8} {label:34} {r:5.1f}:1  (need {need}) {flag}")
print("ALL PASS" if ok else "SOME BELOW TARGET")
