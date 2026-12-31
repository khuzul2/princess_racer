"""The picture of ruffs, crests and tail tufts: tone, light and shade of every feather and lock in one texture.

The game colours it from root to tip by the red channel (.18 root, .62 tip); green above red is light, blue below red is shade.
"""
import numpy as np


def inner(box, pad=.003):
    """The box without a small margin, so that neighbours in the texture do not bleed in."""
    u0, v0, u1, v1 = box
    return u0 + pad, v0 + pad, u1 - pad, v1 - pad


def picture(items, res=1024):
    """The pieces in one picture: (u0, v0, u1, v1) and a function that draws a piece of the given size as (tone, light, shade)."""
    A = np.zeros((res, res, 3)) + [.5, 0, .3]
    for (u0, v0, u1, v1), fn in items:
        x0, x1, y0, y1 = (int(round(k * res)) for k in (u0, u1, v0, v1))
        A[y0:y1, x0:x1] = np.stack(fn((y1 - y0, x1 - x0)), -1)
    tone, light, dark = np.moveaxis(np.clip(A, 0, 1), -1, 0)
    s = np.interp(tone, np.linspace(0, 1, 65) ** 2 * (3 - 2 * np.linspace(0, 1, 65)), np.linspace(0, 1, 65))      # the shader eases between the colours
    r = .18 + .44 * s
    out = np.stack([r, r + light * (1 - r), r * (1 - dark)], -1)
    out = np.where(out <= .0031308, out * 12.92, 1.055 * np.maximum(out, 1e-9) ** (1 / 2.4) - .055)               # the game reads the file as sRGB
    return np.dstack([np.round(out * 255).astype(np.uint8), np.full((res, res), 255, np.uint8)])
