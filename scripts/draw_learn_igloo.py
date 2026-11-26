#!/usr/bin/env -S uv run --script
# /// script
# requires-python = ">=3.10"
# dependencies = ["pillow"]
# ///
"""Draws app/assets/learn/pictures/igloo.png, the one picture of the
learning games that isn't from OpenMoji (there is no igloo emoji, and
"igloo" is the word English uses for the short i). In OpenMoji's manner:
black outlines, flat colours, 192 px.

    uv run scripts/draw_learn_igloo.py
"""
import pathlib

from PIL import Image, ImageDraw

S = 4  # drawn larger, then scaled down for smooth edges
size = 192 * S
image = Image.new("RGBA", (size, size), (0, 0, 0, 0))
d = ImageDraw.Draw(image)
ink, snow, shade, dark, line = "#000000", "#FFFFFF", "#92D3F5", "#3F3F3F", 6 * S


def p(*xy):
    return [v * S for v in xy]


# Snow on the ground, the dome, and its door.
d.rounded_rectangle(p(10, 150, 182, 170), radius=10 * S, fill=shade, outline=ink, width=line)
d.pieslice(p(26, 42, 166, 262), 180, 360, fill=snow, outline=ink, width=line)
d.line(p(26, 152, 166, 152), fill=ink, width=line)
# Rows of snow blocks: arcs across the dome, with joints between them.
for top in (78, 114):
    d.line(p(34 if top > 100 else 50, top, 158 if top > 100 else 142, top), fill=ink, width=line // 2)
for x, y0, y1 in [(96, 45, 78), (70, 78, 114), (122, 78, 114), (46, 114, 150), (146, 114, 150)]:
    d.line(p(x, y0, x, y1), fill=ink, width=line // 2)
d.pieslice(p(70, 100, 122, 204), 180, 360, fill=dark, outline=ink, width=line)
d.line(p(70, 152, 122, 152), fill=ink, width=line)

out = pathlib.Path(__file__).parent.parent / "app/assets/learn/pictures/igloo.png"
image.resize((192, 192), Image.LANCZOS).save(out)
print(f"wrote {out}")
