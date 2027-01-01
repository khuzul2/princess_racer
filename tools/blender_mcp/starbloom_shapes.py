#!/usr/bin/env python3
"""
Shared measures of the Starbloom set (platinum, set Aurora): the outline of the star petals and the places of every motif in
the mask texture. Plain Python, so that the texture baker and the Blender builders read the same numbers.

The mask texture has the channels of the couture atlas: R = embroidery in the trim colour, G = light and dark streaks in the
cloth (0.5 = neutral), B = lace, A = ink lines. It holds no colour. UV.y runs from the upper edge of a cloth (0) to its free
end (1), like everywhere in the wardrobe, where it also is the amount of flutter. A cloth that must not flutter uses -1..0.
"""
import math

# Strips of the texture in UV.x: (left, right)
PETAL_STAR = (0.0, 0.1875)        # half a petal with the large star, mirrored at its middle
PETAL_SCROLL = (0.1875, 0.375)    # half a petal with the small star and long scrolls
RIBBON = (0.375, 0.5)             # bow, ribbons, drapes, lining: streaks of light and a few stars
BODICE = (0.5, 0.6875)            # half the front of a bodice
COLLAR = (0.6875, 0.875)          # half a collar petal (lower half of the strip) and half a cuff petal (upper half)
SMALL = (0.875, 1.0)              # small parts, in four rows: see below

# Rows of the strip SMALL in UV.y
PLAIN_V = (0.03, 0.22)            # smooth cloth
LACE_V = (0.28, 0.47)             # lace with a scalloped edge at the higher value
DUST_V = (0.53, 0.72)             # smooth cloth with star dust
BAND_V = (0.78, 0.97)             # a band with a wave of scrolls

# The second texture runs around a limb without a seam, for stockings and shoes. Its rows in UV.y:
LIMB_WIDTH, LIMB_HEIGHT = 0.40, 1.25   # its size in metres
SHOE_V = (0.004, 0.078)           # the upper of a shoe: u = 0 at the toe, 0.5 at the heel
STOCKING_V = (0.18, 0.74)         # from the toes to the thigh
LIMB_PLAIN_V = (0.765, 0.800)     # smooth cloth
LIMB_LACE_V = (0.828, 0.992)      # lace of 90 mm, its rim at the higher value
LACE_ARCHES = 20                  # arches of its rim around the thigh

EDGE = 0.005                      # part of a strip that is left free at both sides, in UV.x

PETAL_HALF = 0.150                # metres across half a petal strip
PETAL_LENGTH = 0.400              # metres of cloth above the tip line that the texture shows once
PETAL_WIDE = 0.145                # half width and depth of the petal for which the embroidery is drawn
PETAL_DEPTH = 0.100
BODICE_HALF = 0.125               # metres across the half front of the bodice
BODICE_HEIGHT = 0.320             # metres from the tip of the waist up
COLLAR_HALF = 0.085               # metres across half a collar petal
COLLAR_DEPTH = 0.150              # metres from the neckline to the tip of a collar petal


def petal_hem(a: float, half: float = PETAL_WIDE, depth: float = PETAL_DEPTH) -> float:
    """
    Height of the hem above the tip of a star petal, `a` metres away from its middle: a round leaf with a small point.
    `half` = half of its width, `depth` = how far its sides run up.
    """
    a = abs(a)
    x = min(1.0, a / (1.03 * half))
    return 0.013 * (1.0 - math.exp(-a / 0.011)) + depth * (1.0 - math.sqrt(1.0 - x * x))


def lace_rim(x):
    """Height of the rim of the lace top in metres, x = -0.5..0.5 across one of its arches."""
    return 0.0800 + 0.0100 * (1.0 - (2.0 * x) ** 2) ** 0.5


def strip_u(strip, share: float) -> float:
    """UV.x inside a strip for share = 0..1."""
    lo, hi = strip[0] + EDGE, strip[1] - EDGE
    return lo + (hi - lo) * max(0.0, min(1.0, share))


def petal_uv(strip, across: float, above_tip: float):
    """Texture place of a point on a petal: metres from its middle line and metres above its tip line."""
    return strip_u(strip, abs(across) / PETAL_HALF), 1.0 - above_tip / PETAL_LENGTH


def bodice_uv(across: float, above_tip: float):
    """Texture place on the front of a bodice: metres from the middle and metres above the tip of the waist."""
    return strip_u(BODICE, abs(across) / BODICE_HALF), -above_tip / BODICE_HEIGHT


def collar_uv(across: float, depth: float):
    """Texture place on a collar petal: share of its half width (-1..1) and share of its depth (0 = neckline, 1 = tip)."""
    return strip_u(COLLAR, abs(across)), -1.0 + 0.48 * max(0.0, min(1.0, depth)) + 0.01


def cuff_uv(across: float, depth: float):
    """Texture place on a cuff petal of a glove: share of its half width and share of its depth."""
    return strip_u(COLLAR, abs(across)), -0.49 + 0.48 * max(0.0, min(1.0, depth))


def small_uv(row, share_u: float, share_v: float, still: bool = True):
    """Texture place in the strip for small parts. `still` shifts it to where the cloth does not flutter."""
    return strip_u(SMALL, share_u), row[0] + (row[1] - row[0]) * share_v - (1.0 if still else 0.0)
