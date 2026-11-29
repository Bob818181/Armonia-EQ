"""Genera l'icona iPhone di Yaris Fuel (1024x1024, opaca, a tutto campo: iOS applica da sé gli angoli).
Uso: python3 tools/make_icon_ios.py   (richiede Pillow)"""
import pathlib
from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parent.parent
S = 1024
img = Image.new("RGB", (S, S))
d = ImageDraw.Draw(img)
top, bottom = (22, 138, 121), (9, 78, 70)
for y in range(S):
    t = y / (S - 1)
    d.line([(0, y), (S, y)], fill=tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)))
white, teal = (255, 255, 255), (14, 110, 98)
# Goccia più grande rispetto all'icona Mac (iOS ritaglia gli angoli, nessun margine trasparente).
cx, cy, r = S / 2, 590, 250
d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=white)
d.polygon([(cx, 140), (cx - r * 0.93, cy - r * 0.37), (cx + r * 0.93, cy - r * 0.37)], fill=white)
d.arc([cx - 128, cy - 140, cx + 140, cy + 140], start=40, end=320, fill=teal, width=42)
d.line([(cx - 170, cy - 36), (cx + 50, cy - 36)], fill=teal, width=34)
d.line([(cx - 170, cy + 40), (cx + 38, cy + 40)], fill=teal, width=34)
out = ROOT / "iOS" / "Resources" / "Assets.xcassets" / "AppIcon.appiconset" / "AppIcon-1024.png"
img.save(out, "PNG")
print("Scritto", out)
