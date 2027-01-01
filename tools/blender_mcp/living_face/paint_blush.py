"""Paints the four blush styles of the princess: soft, without a hard edge.

  python paint_blush.py [folder]     needs numpy and Pillow

Style 0 is the red channel of tex_face_makeup_rgba.png; styles 1 to 3 (across the nose, towards the temples, with strokes)
are the alpha of tiles 1 to 3 of tex_face_features_atlas.png. Everything else in both pictures stays as it is.
Lengths are pixels of a face picture of 2048 x 2048, from the middle of the face and from the top.
"""

import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image

FOLDER = Path(__file__).resolve().parents[3] / "assets/characters/princess_base/masks"
MIDDLE = 1023.5
TILE = (1024, 2048)  # a tile of the atlas shows this part of the face:
TILE_FROM, TILE_SIZE = (0.18, 0.34), (0.64, 0.48)
MOST = 0.92


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def oval(x, y, middle, radius, up_deg=0.0):
    """A soft oval on each cheek; with up_deg its outer end points up."""
    dx, dy = np.abs(x) - middle[0], y - middle[1]
    c, s = math.cos(math.radians(up_deg)), math.sin(math.radians(up_deg))
    far = ((dx * c - dy * s) / radius[0]) ** 2 + ((dx * s + dy * c) / radius[1]) ** 2
    return np.clip(np.exp(-1.7 * far) - 0.012, 0, 1)


def cheeks(x, y):
    return oval(x, y, (372, 1322), (225, 118))


def across_the_nose(x, y):
    side = np.abs(x)
    middle = 1284 + 34 * smooth(40, 330, side)
    return 0.91 * np.clip(np.exp(-1.7 * ((y - middle) / 84) ** 2) - 0.012, 0, 1) * (1 - smooth(300, 590, side))


def towards_the_temples(x, y):
    return oval(x, y, (408, 1290), (215, 92), 30.0)


def with_strokes(x, y):
    paint = 0.5 * cheeks(x, y)
    side = np.abs(x)
    for k in range(4):
        cx, cy = 300 + 50 * k, 1330 - 7 * k
        across = side - cx - 0.28 * (cy - y)
        stroke = np.exp(-((across / 9.5) ** 2)) * (1 - smooth(30, 54, np.abs(y - cy)))
        paint = np.maximum(paint, 0.98 * stroke)
    return paint


def main():
    folder = Path(sys.argv[1]) if len(sys.argv) > 1 else FOLDER
    path = folder / "tex_face_makeup_rgba.png"
    paint = np.asarray(Image.open(path).convert("RGBA")).copy()
    y, x = np.mgrid[0:2048, 0:2048].astype(np.float32)
    paint[..., 0] = np.round(255 * MOST * cheeks(x - MIDDLE, y))
    Image.fromarray(paint, "RGBA").save(path, optimize=True)

    path = folder / "tex_face_features_atlas.png"
    atlas = np.asarray(Image.open(path).convert("RGBA")).copy()
    v, u = np.mgrid[0 : TILE[1], 0 : TILE[0]].astype(np.float32)
    x = (TILE_FROM[0] + TILE_SIZE[0] * (u + 0.5) / TILE[0]) * 2048 - 1024
    y = (TILE_FROM[1] + TILE_SIZE[1] * (v + 0.5) / TILE[1]) * 2048
    for style, painter in ((1, across_the_nose), (2, towards_the_temples), (3, with_strokes)):
        atlas[: TILE[1], style * TILE[0] : (style + 1) * TILE[0], 3] = np.round(255 * MOST * painter(x, y))
    Image.fromarray(atlas, "RGBA").save(path, optimize=True)


if __name__ == "__main__":
    main()
