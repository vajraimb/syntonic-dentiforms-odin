#!/usr/bin/env python3
"""Build a 1920x1080 contact sheet from the rendered TGA frames."""
import os
from PIL import Image, ImageDraw, ImageFont

FRAMES = [
    (60,  "02.0  title"),
    (120, "04.0  wide push"),
    (240, "08.0  torso orbit"),
    (330, "11.0  low arm raise"),
    (400, "13.3  low arm raise"),
    (450, "15.0  profile arc"),
    (540, "18.0  profile arc"),
    (620, "20.7  silhouette"),
    (645, "21.5  eye"),
    (672, "22.4  hand"),
    (690, "23.0  core"),
    (714, "23.8  foot"),
    (738, "24.6  hero"),
    (820, "27.3  end hold"),
    (870, "29.0  end card"),
]
TILE_W, TILE_H = 480, 270
COLS, ROWS = 4, 4
OUT = os.path.join(os.path.dirname(__file__), '..', 'contact_sheet.png')
FRAME_DIR = os.path.join(os.path.dirname(__file__), '..', 'frames')

sheet = Image.new('RGB', (COLS * TILE_W, ROWS * TILE_H), (0, 0, 0))
draw = ImageDraw.Draw(sheet)
try:
    font = ImageFont.truetype('/System/Library/Fonts/HelveticaNeue.ttc', 18)
except Exception:
    font = ImageFont.load_default()

for i, (frame, label) in enumerate(FRAMES):
    path = os.path.join(FRAME_DIR, f'capture{frame:05d}.tga')
    if not os.path.exists(path):
        continue
    im = Image.open(path).convert('RGB').resize((TILE_W, TILE_H), Image.LANCZOS)
    x = (i % COLS) * TILE_W
    y = (i // COLS) * TILE_H
    sheet.paste(im, (x, y))
    # thin frame line
    draw.rectangle([x, y, x + TILE_W - 1, y + TILE_H - 1], outline=(30, 30, 30))
    # label
    draw.text((x + 12, y + 10), label, font=font, fill=(210, 205, 195))

sheet.save(OUT, quality=95)
print(f'wrote {OUT}')
