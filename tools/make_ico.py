"""Rounds the desktop icon's corners and packs branding/icon.ico (Windows). Run after tools/make_branding.gd."""
from pathlib import Path

from PIL import Image, ImageDraw

here = Path(__file__).resolve().parent.parent / "branding"
square = Image.open(here / "icon_square.png").convert("RGBA")
mask = Image.new("L", (square.width * 2,) * 2, 0)
ImageDraw.Draw(mask).rounded_rectangle((0, 0, mask.width - 1, mask.height - 1), mask.width * 0.21, fill=255)
square.putalpha(mask.resize(square.size, Image.LANCZOS))
square.resize((512, 512), Image.LANCZOS).save(here / "icon.png")
square.save(here / "icon.ico", sizes=[(n, n) for n in (16, 24, 32, 48, 64, 128, 256)])
print("wrote icon.png, icon.ico")
