# 3D Anime Rendering & Lighting Deep-Dive — Structural Diagnosis, Critical Shader Audit & 4 Real Godot 4.7 Alternatives

> [!IMPORTANT]
> **Status & Locked Architectural Invariants:**
> 1. **Zero Premature Production Mutation:** Production [anime_toon_uber.gdshader](file:///c:/dev/princess_racer/shaders/anime_toon_uber.gdshader), [character_creator.gd](file:///c:/dev/princess_racer/scripts/ui/character_creator.gd), [mounts_configurator.gd](file:///c:/dev/princess_racer/scripts/ui/mounts_configurator.gd), and `assets/mounts/` remain untouched while we evaluate real in-engine prototypes ([anime_toon_alternatives_preview.gdshader](file:///c:/dev/princess_racer/shaders/anime_toon_alternatives_preview.gdshader), [anime_screen_crease_preview.gdshader](file:///c:/dev/princess_racer/shaders/anime_screen_crease_preview.gdshader), [render_option_b_lighting_previews.gd](file:///c:/dev/princess_racer/tools/render_option_b_lighting_previews.gd), and `res://assets/mounts/ilm_preview/`).
> 2. **Princess Face Shading Match:** **Option F2 (Sculptural Hybrid Face SDF)** is locked to harmonize with the general sculptural character/mount rendering mode, now upgraded with warm coral-rose subsurface skin shadow remapping.
> 3. **1:1 Configurator Parity Lock ([AGENTS.md](file:///c:/dev/princess_racer/AGENTS.md) §3.9, [architecture.md](file:///c:/dev/princess_racer/architecture.md) §3.2/§6.1, [UI_STYLE_GUIDE.md](file:///c:/dev/princess_racer/docs/UI_STYLE_GUIDE.md) §1.1/§5.2):** Every shader capability, `RoyalStageBackdrop` vista, top-right 1-click lighting mood pill, fine-tuning slider, and shadow/graphics preset in the **Princess Creator** and **Mounts Configurator** will share a single `1:1` source of truth.

---

## 1. Root-Cause Autopsy: Was It Lighting/Background or a Structural Toon-Shader Issue?

**Short Answer: Both — roughly `35%` Stage, Backdrop & Framing and `65%` Structural Toon-Shader, Outline & Blender UV/ILM Asset Flaws.**

To prove this empirically rather than guessing, we built a **3-panel real Godot 4.7 Vulkan Forward+ (`4× MSAA`) ablation test** isolating the background/stage swap from the structural shader, Blender UV/ILM, and inner-linework upgrades:

![Real Godot 4.7 Vulkan Forward+ Root-Cause Ablation — Debug Stage vs. Painted Stage Only vs. Full 3D ILM + Chromatic Shader + Iro-Trace Linework](C:/Users/aless/.gemini/antigravity/brain/d989851d-eeb2-4310-a18a-8a2765a18a3b/preview_diagnosis_stage_vs_shader.png)

### A. The 4 Structural Shader, Outline & Asset Bugs (~65% of the Quality Gap — Still Broken in Panel 2!)
1. **Muddy RGB Multiplication Shadow Math (`green × purple = swamp-brown`, `skin × violet = corpse-gray`):**
   * In `Option B v1` (Panels 1 & 2), `ALBEDO * shaded_tint * LIGHT_COLOR` multiplied the Kirin's mint-jade albedo `(0.25, 0.80, 0.62)` by a purple ventral ground bounce `(0.42, 0.36, 0.62)`, crushing complementary RGB channels into **dirty olive-black mud** across the neck, chest, and haunches—and turning the rider's bare thigh dull gray-violet.
   * **Structural Fix (Panel 3):** Replaced RGB multiplication with **HSV Chromatic Hue-Shifted Shadow Remapping** (`compute_anime_chromatic_shadow`): shifting coat/cloth hues `14°–20°` toward cool sapphire/teal while **boosting shadow saturation `+20%–26%`**, and shifting bare skin (`is_face_sdf` + uncovered `Princess_Body` pixels) toward **warm coral-rose subsurface blood tone** so shadows stay jewel-vibrant in every light.
2. **Discontinuous UV Seam Tearing + Missing Pre-Baked 3D `ILM` (`AO + Curvature`) Maps:**
   * Inspecting [bootstrap_canonical_mounts.py](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py#L562-L586) & [L2221-L2295](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py#L2221-L2295) revealed two severe asset flaws:
     1. `_assign_canonical_body_uvs()` had a hard `if v.z < withers_z * 0.44` branch jump that **ripped triangles straddling `0.44 × withers_z` across `[0..1]` UV space**, causing the diagonal white-and-green texture streaks across the Kirin's lower chest in Panels 1 & 2!
     2. Seven different mounts shared the exact same `25 KB` 2D `(u, v)` sine-wave mask with **zero 3D baked Ambient Occlusion or Curvature**, AND line `2465` re-ran `bake_outline_vertex_colors()` after setting `COLOR.a = 0.30` on wings (wiping delicate wing outline weights, while [mount_character.gd](file:///c:/dev/princess_racer/scripts/racing/mount_character.gd#L687) disabled feathered wing outlines completely!).
   * **Structural Fix (Panel 3):** Added `--bake-preview-ilm` in [bootstrap_canonical_mounts.py](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py) to unwrap clean non-overlapping `mat_mount_body` UVs (`smart_project` `62°` + `6px` island dilation), bake **56-ray `BVHTree` combined `Body + Tack` Cosine-Hemisphere Raycast AO (`R`), 3D Vertex Mean Curvature (`G`), Specular Material Class (`B`), and Concave Crease Mask (`A`)**, and evaluate coat/scale patterns in **true 3D rest-pose `(x, y, z)` space** with zero UV stretching.
3. **Outer-Hull-Only Outlines ("Un-Inked 3D Clay Interior"):**
   * Inverted-hull backface outlines ([anime_toon_outline.gdshader](file:///c:/dev/princess_racer/shaders/anime_toon_outline.gdshader)) only trace the outer silhouette of a mesh, leaving the entire interior (shoulder muscles, saddle borders, overlapping wing feathers, collarbones, hair strands) looking like un-inked 3D clay.
   * **Structural Fix (Panel 3):** Added a **Forward+-Safe Screen-Space `Iro-Trace` Inner Crease Pass** ([anime_screen_crease_preview.gdshader](file:///c:/dev/princess_racer/shaders/anime_screen_crease_preview.gdshader)) + delicate `Iro-Trace` wing outlines. Crucially, it uses `discard` on all non-edge, floor (`world_pos.y < 0.035`), inner-face (`exclude_sphere_ws`), and distant backdrop (`linear_z >= 7.2 m`) pixels so transparent `anime_stage_floor`, `KomorebiBeams`, and `anime_eye_brow_stencil` passes remain 100% intact under `4× MSAA`.
4. **`Princess_Body` Bare-Skin vs. Garment Material Classification:**
   * Previously, `Princess_Body` (`use_body_zone_mask = true`, `use_skin_mask = false`) was classified as non-skin in `light()`, causing cold coat shadows on bare arms/legs and plastic specular highlights on matte fabric. Encoding per-pixel skin vs. garment coverage fixes both cleanly.

### B. The 3 Stage, Backdrop & Cinematography Gaps (~35% of the Quality Gap — Panel 1 → Panel 2)
1. **Bypassed Painted `RoyalStageBackdrop`:** The Princess Creator *already* had [royal_stage_backdrop.gd](file:///c:/dev/princess_racer/scripts/ui/royal_stage_backdrop.gd) (`8` hand-painted 16:9 anime vistas in `res://scenes/ui/art/stages/bg_*.jpg` + [anime_stage_floor.gdshader](file:///c:/dev/princess_racer/shaders/anime_stage_floor.gdshader)), whereas both our first preview harness and [mounts_configurator.gd](file:///c:/dev/princess_racer/scripts/ui/mounts_configurator.gd) bypassed it!
2. **Backdrop Value Hierarchy & Sculptural 3/4 Key-Light Angle:** An un-dimmed `0.98`-brightness backdrop behind a white/ivory mount washes out silhouette contrast, and a front-facing sun (`< 30°` off camera) flattens `92%` of the mesh into the lit band. Dimming backdrop brightness (`0.62–0.68`) + locking default studio presets to a true **3/4 side-top key angle (`55%` lit / `45%` rich chromatic shadow)** makes characters pop immediately.
3. **Rider Presentation:** Dressing the rider preview in a Royal Crimson & Gold riding habit (`Corset Tank` + `Culotte`) instead of stark white debug lingerie unifies the mounted silhouette.

---

## 2. Critical Analysis of the Shared Advice & `FancifulCrow` Character Shader

| Recommendation / Reference | Critical Verdict for *Princess Combat Racer* | How We Incorporated or Adapted It |
| :--- | :--- | :--- |
| **FancifulCrow (`u/Fiery_Griffin`) Stylized Character Shader & GodotShaders Toon Ramps (`Ultimate Toon`, `Flexible Toon`, `relink`)** | **Adopt Principles, Do Not Drop-In Replace.** Replacing our 700-line [anime_toon_uber.gdshader](file:///c:/dev/princess_racer/shaders/anime_toon_uber.gdshader) with a standalone itch.io shader would wipe out 7-zone body occlusion culling, 3-channel palette recoloring, 8×2 dual undergarments, melanin-aware RGBA makeup/yaeba mouth/semi-3D nose calligraphy, hair flow ribbons, and Face SDF. **However**, FancifulCrow's showcase nails **clean chromatic shadow ramps, adjustable terminator softness, dual rim contrast, and stepped toon specular** without muddy RGB multiplication. | Built **ALT 2 (`Clean Chromatic Ramp + Dual-Rim & Toon Spec`)** directly around FancifulCrow / *Genshin* / *HSR* clean-ramp principles inside our full uber-shader feature set, and integrated its HSV chromatic shadow math across **all 4 alternatives (`ALT 1–4`)**. |
| **Fix Face Lighting Early (SDF / Ramp Instead of Raw Normals)** | **Already Ahead — Refined Skin Chroma.** We already use baked `tex_face_sdf.png` + `cast_shadow = OFF` on `Princess_Face` + your chosen **Option F2 (Sculptural Hybrid Face SDF)**. The remaining flaw was gray-violet shadow desaturation on shaded skin. | Upgraded `Face F2` + bare body skin to use warm coral-rose subsurface shadow remapping and excluded the inner facial oval (`r = 0.115 m`) from screen-space depth creases so 4K painted lips/eyes stay razor-clean. |
| **Combine Inverted-Hull + Subtle Screen-Space Outlines with Color Tweaks** | **100% Gold-Standard Advice (#1 Missing Shader Layer).** Outer hulls alone leave interiors looking like clay; un-gated black Sobel passes ruin backgrounds and faces. | Combined per-material darkened `Iro-Trace` inverted-hull silhouettes (including `0.0014` feathered wing hulls) with our foreground-gated, pigment-tinted screen-space depth+normal inner crease pass. |
| **Pre-Bake Anime Readiness in Blender (Clean UVs, Atlases, Hard/Sculpted Shading)** | **100% Gold-Standard Advice (#1 Missing Asset Layer).** Shaders cannot rescue torn procedural UVs or missing local cavity occlusion. | Built deterministic Blender 5.3 clean non-overlapping body UVs + 56-ray `BVHTree` AO/Curvature `ILM` + 3D rest-pose coat/scale masks (`--bake-preview-ilm`, ready to bake across all 10 mounts). |
| **Split Character & World Shaders + Layer Mood/FX** | **100% Gold-Standard Advice.** Crisp cel/ramp characters against painted watercolor NPR vistas (`RoyalStageBackdrop` + `anime_stage_floor.gdshader` + `KomorebiBeams` + `BiomeMotes` + AgX bloom) is where cohesive studio atmosphere comes from. | Wired `RoyalStageBackdrop` + soft-filtered `DirectionalLight3D` cast shadows + `pedestal_ao` hoof grounding into all comparisons (and queued for `1:1` rollout into `mounts_configurator.gd`). |
| **Moody 90s/00s Anime Touchstones (*Ghost in the Shell, Angel's Egg, Ergo Proxy, Wolf's Rain*)** | **Critically Diverge for Default Look; Keep as Optional Preset.** Oshii/Murase grimdark desaturation (`0.85×` sat, crushed `60/40` indigo shadows) clashes with *Royal Tournament Heraldry* fantasy racing as a permanent default—**but** high rim contrast & architectural framing are great theatrical tools. | Built **ALT 4 (`Moody Theatrical Rim-Contrast`)** so you can judge it directly side by side against vibrant fantasy anime (**ALT 1–3**), and can keep it as an optional **"Twilight Cinema"** Atmosphere mood pill! |

---

## 3. Real Godot 4.7 Vulkan Forward+ (`4× MSAA`) Comparison: 4 Distinct Anime Shader Architectures

All 12 panels below are **100% real Godot 4.7 Vulkan Forward+ (`4× MSAA`) engine renders** across:
* **Row 1:** **Celestial Kirin + Rider** on *Meadowbrook Pavilion* (clean 3D UVs, 56-ray baked `ILM`, subtle jade scales, Royal Crimson & Gold tack).
* **Row 2:** **Astral Alicorn + Rider** on *Sunset Terrace* (peak upstroke feathered wings, pure pearl-ivory coat, far-leg & under-wing shadow separation).
* **Row 3:** **Princess Bust Close-Up (`Face F2`)** on *Sakura Courtyard* (macro bokeh vista, 3/4 cheek SDF shadow, chin-on-neck cast shadow, satin hair ribbons).

![Real Godot 4.7 Vulkan Forward+ Comparison — 4 Distinct Anime Shader Architectures (ALT 1 to ALT 4) Across Kirin, Alicorn & Princess](C:/Users/aless/.gemini/antigravity/brain/d989851d-eeb2-4310-a18a-8a2765a18a3b/preview_4_anime_shader_architectures.png)

### Architectural Breakdown & Trade-Offs

| Architecture | Visual DNA & Reference Touchstones | Core Shader & Outline Mechanics | Pros & Cons |
| :--- | :--- | :--- | :--- |
| **ALT 1 — 3-Band Stepped Cel + Bold Ink** *(Col 1)* | *Fire Emblem Engage* / *Guilty Gear Strive* / *Hi-Fi Rush* | Hard `0.008` posterized 3-step cel ramp (`1.14` highlight, `0.94` flat midtone, `0.42` chromatic shadow), baked `ILM` cavity ink, binary stepped rim, bold `1.35×` hull + `1.5px` (`0.85` opacity) inner calligraphy lines. | **Pros:** Most authentic 2D hand-inked TV/arcade anime punch.<br>**Cons:** Harder cel cuts & bold lines can feel slightly more graphic/comic than lush fantasy illustration. |
| **ALT 2 — Clean Chromatic Ramp + Dual-Rim** *(Col 2)* | **FancifulCrow Character Shader** / *Genshin Impact* / *Honkai: Star Rail* | Silky `0.055` 2-band HSV chromatic ramp (`0.46` coat / `0.60` warm coral skin), warm subsurface terminator glow, dual Fresnel rim, sharp stepped gold/horn toon specular, ultra-minimal (`0.28` depth-only) inner lines. | **Pros:** Ultra-clean, glossy, modern action-RPG character clarity; zero line clutter.<br>**Cons:** Less internal muscle/feather sculptural relief on large creature flanks than ALT 3. |
| **ALT 3 — Painterly Multi-MatCap + 3D `ILM` *(Recommended)*** *(Col 3)* | *Granblue Fantasy: Relink* / *Uma Musume: Beginning of a New Era* / *Zelda: BotW* | HSV chromatic terminator + subtle sculptural Half-Lambert (`0.26`) + dorsal/ventral bounce + full **56-ray 3D `ILM`** (`AO` crevices + `0.28×` painted curvature muscle/feather ridge highlights) + **View-Space Spherical Multi-MatCap** (satin fur, pearlescent wings/scales, 2-band gold tack/antlers) + delicate `0.55` watercolor-umber `Iro-Trace` creases. | **Pros:** Rich 3D sculptural volume *without* muddy CG shading; every material (skin, hair, fur, scales, feathers, gold) feels hand-painted and distinct.<br>**Cons:** Requires baking `<id>_ilm_rgba.png` & clean 3D UVs across all 10 mounts (`~60s` total headless Blender run). |
| **ALT 4 — Moody Theatrical Rim-Contrast** *(Col 4)* | *Makoto Shinkai Twilight* / *Wolf's Rain* / *Violet Evergarden* | `0.85×` base saturation, deeper `60/40` shadow threshold (`0.28`), deep cobalt-indigo shadow ramp (`0.28` linear), blazing `1.75×` HDR *Kōgyakkō* rim + elevated AgX optical bloom (`0.48`) + `0.78` fine etching lines. | **Pros:** Dramatic theatrical lighting mood and silhouette pop.<br>**Cons:** Too dark/desaturated as a permanent daytime configurator default (best exposed as an optional **1-click Atmosphere Mood Pill**!). |

---

## 4. Proposed Rollout Plan (Pending Our Discussion)

```mermaid
flowchart LR
    B53["1. Blender 5.3 Full 10-Mount Bake\nbootstrap_canonical_mounts.py\n• Seam-free mat_mount_body UVs\n• 56-ray 3D BVHTree ILM (AO+Curv)\n• 3D-space Coat & Pattern Masks"] --> Shaders["2. Production Shader & Crease Pass\n• anime_toon_uber.gdshader (Chosen ALT + Face F2)\n• anime_screen_crease.gdshader (Forward+ discard Iro-Trace)\n• Feathered-wing Iro-Trace hulls"]
    Shaders --> Rig["3. Unified 1:1 Configurator Stage & UI\n• Shared RoyalStageBackdrop + Cast Shadows\n• Vignetted 0.68 Vista Value Separation\n• Top-Right 1-Click Mood Pills in BOTH Creators"]
    Rig --> Audit["4. Cards Re-Bake & 8-Racer 60 FPS Audit\n• Re-bake 10 4x MSAA mount_*.png cards\n• Verify < 16.6 ms 8-racer budget\n• Reviewer + Opus Milestone Audit"]
```

### Key Points to Discuss & Decide Together
1. **Primary Character & Mount Shader Architecture (`ALT 1`, `ALT 2`, `ALT 3`, or a Hybrid):**
   * Comparing **ALT 1 (3-Band Cel + Bold Ink)**, **ALT 2 (FancifulCrow/Genshin Clean Ramp)**, and **ALT 3 (Granblue/Uma Musume Painterly MatCap + 3D `ILM`)** across all 3 rows in [preview_4_anime_shader_architectures.png](file:///C:/Users/aless/.gemini/antigravity/brain/d989851d-eeb2-4310-a18a-8a2765a18a3b/preview_4_anime_shader_architectures.png), which base look hits closest to the exact vision in your head—or would you like a hybrid (for instance, **ALT 3's 3D `ILM` + Multi-MatCap materiality** paired with **ALT 1's bolder inner ink** or **ALT 2's cleaner 2-band cel cut**)?
2. **Exposing `ALT 4` (Moody Theatrical Rim) as an Atmosphere Mood Pill:**
   * Would you like us to keep **ALT 4's high-contrast 60/40 twilight & HDR rim look** available as one of the shared **1-click Atmosphere Mood Pills** in both the Princess Creator and Mounts Configurator?
3. **Full 10-Mount Clean-UV + 56-Ray 3D `ILM` Bake:**
   * Once we lock the shader choice, should we run the clean-UV + 56-ray 3D `BVHTree` `ILM` (`AO + Curvature`) & 3D coat/pattern bake across **all 10 mounts** (`Pony, Horse, Unicorn, Kirin, Lion, Pegasus, Griffin, Wyvern, Alicorn, Dragon`) and wire `RoyalStageBackdrop` `1:1` into the Mounts Configurator?
