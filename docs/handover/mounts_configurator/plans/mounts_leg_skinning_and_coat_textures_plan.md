# Mount Limb-Deformation Fix & Royal Stables Coat Textures, Patterns & Color-Zones Plan

> [!IMPORTANT]
> **Root-Cause Investigation Complete & Background Builds Paused for Your Visual Selection:**
> Following your review of the first 5 rolling mounts, we traced **both** leg-deformation bugs to exact lines in [bootstrap_canonical_mounts.py](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py), and designed a clean, zero-draw-call **Surface Texture + Multi-Pattern (`Spots · Patches · Stripes`) + Multi-Zone (`Body · Underbelly · Muzzle · Paw/Fetlock Tips · Hooves/Horns · Fur/Mane`)** upgrade for **Royal Stables** ([mounts_configurator.gd](file:///c:/dev/princess_racer/scripts/ui/mounts_configurator.gd) & [anime_toon_uber.gdshader](file:///c:/dev/princess_racer/shaders/anime_toon_uber.gdshader)).
> Per [AGENTS.md §1.3 & §6.3](file:///c:/dev/princess_racer/AGENTS.md#L13-L17), please review the visual alternatives below and confirm your preferences before the swarm executes across all 10 mounts.

---

## 1. Exact Root Cause & Fix for Leg Deformations (`Unicorn` Hind Legs & `Horse` Front Legs + All 10 Mounts)

Your observation — *"the animation itself (movement) is good, [the legs] fold upon themselves / deform weirdly"* — matched the code 1:1:

### 1.1 Why `Starlight Unicorn` (and `Horse`/`Kirin`) Hind Legs Folded Upon Themselves
1. **Opposite-Sign `+38° / -76°` Hock Jackknife ([bootstrap_canonical_mounts.py](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py#L7312-L7313), [lines 7395–7396](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py#L7395-L7396)):**
   * While `Pony` and `Lion` rotated `RearShin` (`-32°`) and `RearHock` (`-20°`) in the **same** anatomical flexion direction (`0` folding), the non-Pony equine branch had hardcoded `_rs = +38.0°` (swinging `RearShin` forward) paired with `_rh = -76.0°` (jackknifing the child `RearHock` `76°` backward right onto `RearShin` like a pocketknife during aerial swing — clearly visible in `F079` and `F119` of `anim_move_fast`).
2. **Unanimated Equine Helper Bones Stealing Hind-Leg Weights ([lines 5082–5084](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py#L5082-L5084) & [line 13132](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py#L13132-L13137)):**
   * Unanimated helper bones `Croup_R/L` (`parent = Pelvis`) and `FetlockTuft_R/L` (`sticking -8 cm behind RearPastern`) were left inside `body_bones`, stealing weights from `RearThigh` and `RearHock` across 14 global Laplacian smoothing passes.

### 1.2 Why `Royal Courser` (`mount_horse`) Front Legs Deformed Weirdly
1. **Unanimated `Brisket_R/L` Helper Bone Pinning the Upper Forearm to the Chest ([line 5081](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py#L5081)):**
   * `Brisket_R/L` (`parent = Chest`, unanimated) poked `(±0.18, +0.14, -0.12)` directly into the upper front leg (`FrontThigh_R/L`) and was included in `body_bones`. When `FrontThigh` swung `±22°`, `~45%` of the upper foreleg vertices stayed pinned to `Chest`, pinching the forearm into a sharp Z-kink (`F024`, `F056`, `F079`, `F111` of `anim_move_slow`).
2. **Off-Center Linear-Lerp Joint Pivots ([lines 2881–2885](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py#L2881-L2885)):**
   * Instead of slicing the actual 3D foreleg mesh tube to find its cross-sectional center (as `_limb_chain` does on `Lion`/`Pony`), `_extract_landmarks_from_cc0` placed `FrontThigh_R` at `chest_w * 0.78` (`~5 cm` wider than `f_foot_x`) and shifted `FrontShin_R` `-5 cm` behind the vertical cannon bone, causing world `+X` knee pitch to shear the knee and twist the fetlock sideways.

### 1.3 Structural 4-Part Fix + New Automated Zero-Fold Gate `G33` (Applied to All 10 Mounts)
1. **Pure Anatomical Limb Skinning (`body_bones` Filter + Consecutive 2-Bone Chain Rule):** Exclude all unanimated helper bones (`Brisket_*`, `Croup_*`, `FetlockTuft_*`, `ManeCrest_*`) from `Mount_Body` skinning. Below `belly_z - 0.04 m`, restrict every limb vertex strictly to its own hemisphere (`+X` or `-X`) and at most **2 consecutive parent-child limb bones** (`Thigh+Shin`, `Shin+Hock/Fetlock`, `Hock/Fetlock+Pastern`, `Pastern+Foot`) with `<= 5` limb-local smoothing passes (`0` non-adjacent bone skip, `0` chest/pelvis drag on moving legs).
2. **True 3D Cross-Sectional Tube-Centroid Joint Placement (`_limb_chain` Across All 10 Species):** Compute every front and rear joint (`Scapula → FrontFoot`, `RearThigh → RearFoot`) from actual horizontal `Z`-slice centroids of each leg's 3D mesh cylinder, aligned to the sagittal `X = foot_x` plane (`0` eccentric shearing or sideways fetlock twist).
3. **Co-Directional Hock & Stifle Flexion:** Replace `_rs = +38° / _rh = -76°` with smooth co-directional equine hock flexion (`_rs = -30°..-34°`, `_rh = -18°..-22°`), preserving the exact stride timing and forward propulsion you approved while eliminating the pocketknife fold.
4. **New Automated Gate `G33` ([headless_mount_audit.gd](file:///c:/dev/princess_racer/tools/headless_mount_audit.gd)) + Auditor `P7` Limb-Tube Check:** Across all 60 frames of `anim_move_slow` and `anim_move_fast` on all 10 mounts, fail any mount if any limb ring exhibits back-folded/inverted triangles (`dot < -0.35`) or cross-sectional thickness collapse (`< 65%` of rest diameter), plus mandatory zoomed leg-stride filmstrip inspection by `asset-step-auditor`.

---

## 2. Visual Alternatives: Mount Surface Textures, Multi-Variation Coat Patterns & Anatomical Color Zones

### 2.1 Why the New Models Looked Flat
In our V6 clean-UV rebuild, we stripped Tripo's noisy Voronoi baked-lighting shards, leaving `albedo_tex` pure flat white on 9 of 10 mounts, defaulted `pattern_intensity = 0.0` (`Solid`), only offered 3 generic UV patterns, and combined `Underbelly` + `Muzzle` into one shared channel while omitting `Paw / Fetlock Tips` as a dedicated color zone.

### 2.2 Visual Comparison 1 — Surface Texture Direction (`Option T1` vs `Option T2` vs `Option T3` — or All Selectable!)

![Anime 3D Mount Surface Texture Alternatives](C:/Users/aless/.gemini/antigravity/brain/d989851d-eeb2-4310-a18a-8a2765a18a3b/anime_mount_surface_texture_alternatives_1798135140651.jpg)

* **Option T1 — Terminator-Gated Material Micro-Grain (*Monster Hunter Stories 2 / Granblue Relink* Style — Recommended Default):** Lit areas remain clean anime cel (never gritty photorealism), while directional micro-texture + subtle normal relief emerge richly across the cel shadow terminator, muscle curvature, and rim highlight across **4 selectable material textures**:
  1. `Silky Groomed Coat` *(default for Horse, Unicorn, Pegasus, Alicorn)*
  2. `Brushed Plush Fur` *(default for Pony, Lion, Griffin)*
  3. `Fine Iridescent Scales` *(default for Kirin, Wyvern)*
  4. `Chiseled Draconic Scutes` *(default for Dragon)*
* **Option T2 — Hand-Brushed Painterly Gouache & Ink Hatching (*Ghibli / Valkyria* Style):** Visible hand-brushed gouache coat grain across both lit and shaded planes with delicate anime ink cross-hatching in recessed shadows.
* **Option T3 — Smooth Satin Cel + Airbrushed Gradients & Anisotropic Sheen (*BotW / Genshin* Style):** Smooth grain-free cel coat relying on soft multi-zone airbrushed gradients and a crisp anisotropic sheen band.
* **Recommended Best-of-All Approach (`6-Preset Surface Texture Selector` in Royal Stables):** Expose all 6 finishes directly in **Royal Stables → Coat & Wings → Surface Texture** (`Smooth Satin Cel [T3]`, `Silky Groomed Coat [T1]`, `Brushed Plush Fur [T1]`, `Painterly Gouache [T2]`, `Fine Iridescent Scales [T1]`, `Chiseled Draconic Scutes [T1]`), pre-selecting each mount's species-authentic default (`T1`) while letting players pick any texture + adjust a `Texture Relief` slider (`0.0 – 1.0`)!

---

### 2.3 Visual Comparison 2 — 9 Coat Patterns (`3 Spots · 3 Patches · 3 Stripes`) & 6 Anatomical Color Zones

![Royal Stables — 9 Stylized Coat Patterns & 6 Recolorable Anatomical Zones](C:/Users/aless/.gemini/antigravity/brain/d989851d-eeb2-4310-a18a-8a2765a18a3b/royal_stables_coat_patterns_color_zones_sheet_1798135119146.jpg)

*(Note on right diagram callout #6: `6. Mane & Fur Ruff (Root + Tip)` recolors the dorsal neck mane, tail hair/plume, and optional winter brisket fur collar).*

1. **10 Selectable Coat Patterns (`Solid` + `3×3` Packed Distance-Field Atlas Projected in Seamless 3D Bind-Space `UV2` — Zero UV Seam Cuts!):**
   * **Solid (`0`):** Clean multi-zone coat without overlay markings.
   * **Spots (`1–3`):**
     - `S1. Royal Dapple Rings` *(soft Andalusian / Unicorn dapple rings across hindquarters & barrel)*
     - `S2. Appaloosa Blanket Spots` *(clustered croup/hip blanket spots tapering forward)*
     - `S3. Cloud / Leopard Rosettes` *(two-tone anime feline / Kirin / Griffin rosettes)*
   * **Patches (`4–6`):**
     - `P1. Tobiano Pinto Patches` *(bold broad anime pinto patches crossing back & flanks)*
     - `P2. Overo Splash & Blaze` *(organic belly-up splash patches + facial blaze)*
     - `P3. Harlequin Bicolor Mantle` *(regal shoulder-and-croup bicolor mantle)*
   * **Stripes (`7–9`):**
     - `T1. Regal Tiger / Zebra Stripes` *(tapered organic flank, neck, and upper-leg stripes)*
     - `T2. Dorsal Spine & Rib Brindle` *(dorsal eel-stripe + subtle vertical rib bars)*
     - `T3. Draconic Chevron Bands` *(mythic angled chevron bands tailored for Dragon, Wyvern & Kirin)*
   * Paired with **`Pattern Color`**, **`Pattern Opacity` (`0% – 100%`)**, and **`Pattern Scale` (`0.6× – 1.6×`)** controls.

2. **6 Independent Recolorable Anatomical Zones (3D-Coordinate Rasterized into Each Mount's `1024×1024` `*_body_mask.png` + `*_accent_mask.png`):**
   * **Zone 1 — `Primary Body Coat` (`body_primary`):** Main torso, neck, head, and upper limbs.
   * **Zone 2 — `Underbelly & Chest` (`body_secondary`):** Soft ventral counter-shading along sternum, belly, and inner flanks (makes every creature read 3D and organic immediately!).
   * **Zone 3 — `Muzzle & Snout` (`muzzle_color`):** Smooth airbrushed gradient across nose/muzzle/beak-cere (`100%` independent from underbelly!).
   * **Zone 4 — `Paw / Fetlock / Stocking Tips` (`paw_tips_color`):** Smooth lower-leg stockings / paw-tip / fetlock gradient on all 4 limbs (with adjustable `Stocking Height` `0% – 100%`!).
   * **Zone 5 — `Hooves, Claws & Horns` (`accent_primary` & `accent_secondary`):** Keratin hooves/talons/claws and gleaming horns/antlers/spines.
   * **Zone 6 — `Mane, Tail & Fur Ruff` (`mane_root`, `mane_tip`, + `fur_collar_color`):** Independent root-to-tip hair gradient + winter brisket fur collar tint.

---

## 3. Execution & Re-Verification Pipeline Once Confirmed

```mermaid
flowchart LR
    A["1. Blender 5.3 Generator\n- Fix limb chain centroids & hock flexion\n- Strip unanimated helper bones\n- Bake 3D-coord RGBA zone masks & bind-space UV2"] --> B["2. Shader & Royal Stables UI\n- 6 Surface Textures + Relief slider\n- 10 Patterns (Solid + 3 Spots + 3 Patches + 3 Stripes)\n- 6 Anatomical Color Zone pickers + JSON save"]
    B --> C["3. Automated Headless Gates\n- G1-G32e + NEW Gate G33 (0 limb self-folds)\n- 8-racer <16.6ms Vulkan benchmark (<0.15ms delta)"]
    C --> D["4. Rolling 1080p60 Videos & Cold-Eye Audit\n- Re-verify Unicorn/Horse/Pony/Kirin/Lion legs & textures\n- Finish 5 Sky mounts + Royal Stables UI showcase"]
```

---

## 4. Decisions Requested Before We Execute

1. **Surface Texture Selector (`Section 2.2`):** Confirm exposing all **6 Surface Textures** (`Smooth Satin Cel [T3]`, `Silky Groomed Coat [T1]`, `Brushed Plush Fur [T1]`, `Painterly Gouache [T2]`, `Fine Iridescent Scales [T1]`, `Chiseled Draconic Scutes [T1]`) in **Royal Stables**, with **`Option T1`** species-matched textures active by default so mounts never look flat out-of-the-box?
2. **Coat Patterns & Anatomical Color Zones (`Section 2.3`):** Confirm the **10 Coat Patterns (`Solid` + `3 Spots` + `3 Patches` + `3 Stripes`)** + **6 Independent Anatomical Color Zones (`Body`, `Underbelly`, `Muzzle`, `Paw/Fetlock Tips` + `Stocking Height`, `Hooves/Claws/Horns`, `Mane/Fur Ruff`)** in **Royal Stables** (`Style 1 — Refined Royal Glass`, preserving 1:1 top/right shell parity with `Royal Persona`)?
3. **Leg-Deformation Fix + Rolling Delivery:** Confirm proceeding immediately with the 4-part limb-skinning & hock-flexion fix + automated **Gate `G33`** across all 10 mounts (re-rendering & re-auditing the updated terrestrial moving clips alongside the remaining 5 Sky mounts)?
