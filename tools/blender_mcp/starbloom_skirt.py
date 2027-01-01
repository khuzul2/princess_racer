#!/usr/bin/env python3
"""
The separate Starbloom skirt (platinum, set Aurora): the petal tiers, drapes and frills of the gown below a waistband, with a
smaller bow and short ribbons. Its front lies flat down to the pointed waist of the Starbloom corset, which is worn over it.

build_dresses.py takes it in with `DRESSES.update(starbloom_skirt.skirts(module))`, because it is made like the skirt of a dress.
"""
import math

import numpy as np

import starbloom_kit as sk
import starbloom_shapes as shapes
import starbloom_sliders
from starbloom_gown import BUILT, OPEN_SHARE, Skirt, one_movement, rad, waist_line
from starbloom_kit import NIGHT, TRIM, lerp, light, smoothstep

TRI_BUDGET = 9000
BAND = (0.976, 1.004)            # lower and upper edge of the waistband
BOW_Z = 1.006                    # height of the knot
# The lower edge of the Starbloom corset: its point in front, its height at the sides and behind. It hides the waistband.
CORSET_HEM = dict(point=0.926, side=0.974, back=0.976)


class PetalSkirt(Skirt):
    DROP = 0.0045
    WAIST = ((0.90, 0.071), (0.94, 0.039), (0.96, 0.021), (0.975, 0.0110), (1.00, 0.0070), (1.03, 0.0045))
    # Distance to the body where the corset lies over the skirt
    UNDER_CORSET = {"petticoat": 0.0028, "short": 0.0032, "long": 0.0032, "middle": 0.0036, "upper": 0.0050, "drape": 0.0092}

    def __init__(self, cut, gb, form):
        super().__init__(cut, gb, form, lambda phi: BAND[0])

    def layer(self, name: str):
        plain = super().layer(name)
        near = self.UNDER_CORSET[name]

        def surface(z: float, phi: float, extra: float = 0.0):
            p = plain(z, phi, extra)
            hem = waist_line(phi, **CORSET_HEM)
            flat = smoothstep(hem - 0.095, hem - 0.006, z) * smoothstep(-0.05, 0.25, math.cos(phi))
            if flat <= 0.0:
                return p
            axis = self.form.axis(z)
            # Below the edge of the corset the petals spread quickly, and there the sheer drape keeps off their corners
            free = 0.0034 * smoothstep(hem - 0.004, hem - 0.016, z) if name == "drape" else 0.0
            reach = lerp((p - axis).length, self.form.radius(z, phi) + near + free + 0.15 * extra, flat)
            return axis + self.form.direction(phi) * reach
        return surface

    def under_bodice(self, z: float, phi: float):
        return self.form.point(z, phi, 0.0032)

    def waistband(self, n: int = 40):
        """A firm, plain band with a white-gold edge on both sides."""
        low, high = BAND
        rows = ((high - 0.010, 0.0030), (high, 0.0050), (high - 0.0016, 0.0078), (high - 0.0045, 0.0066), (low + 0.0050, 0.0072), (low + 0.0018, 0.0092),
                (low - 0.0008, 0.0070))
        points = [[self.form.point(z, 2.0 * math.pi * c / n, off) for c in range(n)] for z, off in rows]
        shares = (0.0, 0.10, 0.20, 0.30, 0.80, 0.90, 1.0)
        sk.grid(self.gb, points, lambda r, c, cell: shapes.small_uv(shapes.PLAIN_V, 0.5 + 0.45 * math.cos(2.0 * math.pi * c / n), shares[r]),
                lambda r, c, cell: TRIM if cell[0] in (1, 2, 4, 5) else light(0.10), self.cut.TAG_DRESS, closed=True,
                outward=lambda p: p - self.form.axis(p.z))


def build_skirt(cut, ref, form):
    gb = cut.kit.GarmentBuilder("bottom_13a", ref, 0.0065)
    skirt = PetalSkirt(cut, gb, form)
    layers = skirt.sew({"petticoat": {"top": 0.905}, "short_back": {}, "long_tier": {}, "middle_tier": {}, "drapes": {}, "waistband": {},
                        "upper_tier": {"front_rows": (0.0, 0.05, 0.10, 0.15, 0.20, 0.26, 0.34, 0.46, 0.59, 0.72, 0.85)}})
    skirt.bow(size=0.098, z=BOW_Z, short=0.175)
    skirt.note(layers)
    return gb


def tuck_under_corsets(cut, ref, form, obj, wtags):
    """`Tuck_Corset`: lies flat under every corset and vest but the Starbloom corset, whose edge was made for these petals."""
    paths = starbloom_sliders.corsets(cut.REPO_ROOT, without=("mid_10a_starbloom_star_corset", "mid_07b_sky_aviator_harness"))
    sewn = np.array([tag != cut.TAG_TORSO for tag in wtags])
    layers = starbloom_sliders.layer_of_pieces(obj, *BUILT)
    starbloom_sliders.add_corset_tuck(obj, ref, form, sewn & ~starbloom_sliders.ribbons(obj, sewn, BOW_Z), layers, paths)
    starbloom_sliders.add_saddle_key(obj, sewn)


def skirts(cut) -> dict:
    """The entry for the list of dresses. `cut` = the module build_dresses."""
    return {
        "bottom_13a_starbloom_petal_skirt": {
            "display_name": "Starbloom Petal Skirt",
            "build": lambda ref, form: build_skirt(cut, ref, form),
            "one_piece": False,
            "subdir": "layer4_bottoms",
            "tri_budget": TRI_BUDGET,
            "sort_order": 170,
            "fabric_class": 0,
            "pattern_id": 0,
            "hidden_body_zones": 0,
            "wind_flutter_strength": 0.75,
            "float_gravity_scale": 0.85,
            "cloth_from": (0.930, 0.850),
            "open_share": OPEN_SHARE,
            "tuck_sleeves": False,
            "after_sliders": lambda obj, ref, form, wtags: one_movement(cut, obj, ref, form, wtags, BOW_Z),
            "more_keys": lambda obj, wtags, ref, form: tuck_under_corsets(cut, ref, form, obj, wtags),
            "default_palette": ["#2A2974", "#58D6CC", "#F1EBDD"],
        },
    }
