"""Genera Resources/AppIcon.icns (icona di Yaris Fuel) senza strumenti Apple.
Uso: python3 tools/make_icon.py   (richiede Pillow)"""
import io, struct, pathlib
from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parent.parent
S = 1024

def draw(size=S):
    k = size / S
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    # Sfondo: quadrato arrotondato verde petrolio con leggero gradiente verticale.
    grad = Image.new("RGBA", (size, size))
    gd = ImageDraw.Draw(grad)
    top, bottom = (20, 132, 116), (10, 84, 75)
    for y in range(size):
        t = y / (size - 1)
        gd.line([(0, y), (size, y)], fill=tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)) + (255,))
    mask = Image.new("L", (size, size), 0)
    m = int(100 * k)
    ImageDraw.Draw(mask).rounded_rectangle([m, m, size - m, size - m], radius=int(185 * k), fill=255)
    img.paste(grad, (0, 0), mask)
    # Goccia di carburante bianca.
    cx, cy, r = size / 2, 585 * k, 205 * k
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(255, 255, 255, 255))
    d.polygon([(cx, 215 * k), (cx - r * 0.93, cy - r * 0.37), (cx + r * 0.93, cy - r * 0.37)], fill=(255, 255, 255, 255))
    # Segno "€" stilizzato al centro della goccia.
    teal = (14, 110, 98, 255)
    w = int(34 * k)
    d.arc([cx - 105 * k, cy - 115 * k, cx + 115 * k, cy + 115 * k], start=40, end=320, fill=teal, width=w)
    d.line([(cx - 140 * k, cy - 30 * k), (cx + 40 * k, cy - 30 * k)], fill=teal, width=int(28 * k))
    d.line([(cx - 140 * k, cy + 32 * k), (cx + 30 * k, cy + 32 * k)], fill=teal, width=int(28 * k))
    return img

def png(img):
    b = io.BytesIO(); img.save(b, "PNG"); return b.getvalue()

base = draw()
entries = [(b"ic07", 128), (b"ic08", 256), (b"ic09", 512), (b"ic10", 1024), (b"ic11", 32), (b"ic12", 64), (b"ic13", 256), (b"ic14", 512)]
chunks = b""
for code, px in entries:
    data = png(base.resize((px, px), Image.LANCZOS))
    chunks += code + struct.pack(">I", len(data) + 8) + data
out = ROOT / "Resources" / "AppIcon.icns"
out.write_bytes(b"icns" + struct.pack(">I", len(chunks) + 8) + chunks)
base.resize((512, 512), Image.LANCZOS).save(ROOT / "Resources" / "AppIcon-preview.png")
print("Scritto", out, out.stat().st_size, "byte")
