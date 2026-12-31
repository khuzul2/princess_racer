"""Paints the blush of the princess's cheeks: two soft ovals below her eyes, without a hard edge.

  python paint_blush.py [picture]     needs numpy and Pillow

It rewrites the red channel of assets/characters/princess_base/masks/tex_face_makeup_rgba.png and keeps the others.
"""

import sys
from pathlib import Path

import numpy as np
from PIL import Image

PICTURE = Path(__file__).resolve().parents[3] / "assets/characters/princess_base/masks/tex_face_makeup_rgba.png"
MIDDLE = 1023.5
CHEEK = (372, 1322)  # pixels beside the middle of the face, and from the top
RADIUS = (225, 118)
MOST = 0.92


def main():
    path = Path(sys.argv[1]) if len(sys.argv) > 1 else PICTURE
    paint = np.asarray(Image.open(path).convert("RGBA")).copy()
    y, x = np.mgrid[0 : paint.shape[0], 0 : paint.shape[1]].astype(np.float32)
    far = ((np.abs(x - MIDDLE) - CHEEK[0]) / RADIUS[0]) ** 2 + ((y - CHEEK[1]) / RADIUS[1]) ** 2
    paint[..., 0] = np.round(255 * MOST * np.clip(np.exp(-1.7 * far) - 0.012, 0, 1))
    Image.fromarray(paint, "RGBA").save(path, optimize=True)
    print(path.name, "red up to", paint[..., 0].max())


if __name__ == "__main__":
    main()
