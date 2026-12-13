# AI Agent 3D & Texture Asset Production Guide

## 1. Sourcing Gate & Asset Classification
Every 3D asset and texture mask in **Princess Combat Racer** belongs to one of three sourcing tiers. Agents MUST verify the tier before invoking any tool:

| Asset Class | Examples | Authorized Pipeline | Prohibited Actions |
| :--- | :--- | :--- | :--- |
| **Tier 0: Canonical Base Rigs & UV Masks** | `base_princess.glb`, `tex_face_sdf.png`, `tex_face_makeup_rgba.png`, `tex_body_zones_mask.png`, `mount_base.glb` | **Deterministic Seed Bootstrap (`Milestone 0` / `Sprint 3.1`):** Clean open-licensed VRM 1.0 / CC0 base seed → `bootstrap_canonical_princess.py` → `bake_canonical_uv_masks.py` → `headless_fit_test.gd` & `headless_uv_mask_audit.gd` | **NEVER** use Tripo MCP / image-to-3D meshes or freehand LLM vertex sculpting for canonical base rigs. |
| **Tier 1: Deforming Wardrobe & Modular Hair** | `Hair_Scalp`, `Hair_Bangs`, `Hair_Back`, Light/Medium/Heavy dresses & armor | Flat-lit Reference Render → Tripo MCP (or clean modular base) → `clean_and_decimate.py` → `fit_garment_to_princess.py` (garments) OR `rig_accessory_chain.py` (hair/plumes) → `anime_import_postprocess.gd` | Never add custom bones to `base_princess.glb`; never modify canonical base UVs. |
| **Tier 2: Rigid Weapons, Headpieces, Props & Track Kits** | Lances, fans, bows, tiaras, stuffed dummies, gates, environment props | Flat-lit Reference Render → Tripo MCP / Modular Kit → `clean_and_decimate.py` → `bake_socket_transforms.py` → `anime_import_postprocess.gd` | Never bake lighting/shadows into diffuse albedo textures. |

---

## 2. Phase 0A — Autonomous Base Princess Creation Contract (`Sprint 0.1`)

### 2.1 Seed Input Requirements
Place or generate via headless CLI template an open-licensed **CC0 / VRM 1.0 neutral A-pose anime female base mesh** at `assets/characters/princess_base/raw_seed/seed_vroid_v1.vrm` meeting these pre-flight checks:
* Clean quad-dominant topology (`14,000–16,000 quads`), manifold watertight limbs, separate eye/iris/highlight/brow/lash/inner-mouth geometry, and non-overlapping symmetric UVs (`mat_face` on `UV0_Face`, `mat_body` on `UV0_Body`).
* Neutral standing height normalized to `1.63 m` (`+Y` up, `-Z` forward in Godot export convention), arms in 35° A-pose for clean shoulder deformation under mounted rein/weapon IK.

### 2.2 What `tools/blender_mcp/bootstrap_canonical_princess.py` Executes
Running:
```bash
blender --background --python tools/blender_mcp/bootstrap_canonical_princess.py -- \
  --seed assets/characters/princess_base/raw_seed/seed_vroid_v1.vrm \
  --out-blend assets/characters/princess_base/base_princess_cage.blend \
  --out-glb assets/characters/princess_base/base_princess.glb
```
deterministically performs 6 reproducible steps:
1. **Skeleton Normalization (55 Core Bones):** Maps and renames all humanoid, eye, jaw, and finger bones to exact VRM 1.0 / Godot `SkeletonProfileHumanoid` names with zeroed roll drift and unit scale (`1.0, 1.0, 1.0`).
2. **Canonical Cloth Cage Injection (+44 Bones = 99 Total Bones):** Procedurally generates 8 radial 4-bone split-skirt chains (`Skirt_F_L`, `Skirt_F_R`, `Skirt_FL`, `Skirt_FR`, `Skirt_BL`, `Skirt_BR`, `Skirt_B_L`, `Skirt_B_R`) around the pelvis perimeter and 3 dorsal 4-bone cape chains (`Cape_L`, `Cape_C`, `Cape_R`) off `UpperChest`, plus a hidden reference `ClothTransferCage` mesh inside `base_princess_cage.blend` pre-weighted to those 44 bones for instant garment weight transfer.
3. **Socket Marker Creation:** Creates exact attachment empties (`HairRoot`, `HeadpieceSocket`, `WeaponGrip_R`, `WeaponGrip_L`, `BackHolster`, `PelvisSaddleAnchor`).
4. **19 Parametric Shape Keys Generation:**
   * Applies smooth anatomical radial-basis / lattice deform fields calibrated against `docs/reference_art/01_characters_and_outfits/02_body_archetype_lineup.jpg`, `03_body_morphs_front_back.jpg`, and `04_face_and_eye_portraits.jpg` to create the **7 Body**, **4 Face**, **6 Eye**, and **2 Height** BlendShapes.
   * **Cranium Seam Freeze:** Multiplies all `Face_Round`, `Face_Heart`, `Face_Oval`, and `Face_Square` vertex deltas by a smoothstep mask that clamps to `0.0` at and above the forehead/temple hairline plane so modular `Hair_Scalp` meshes never gap or intersect.
5. **Tangent-Smoothed Outline Normals:** Computes averaged smooth normals and bakes view-safe outline expansion vectors into `COLOR` (RGB) and outline thickness mask into `COLOR.a` (thinning outlines on inner lips, nostrils, and eyelids).
6. **GLB Export & Audit Manifest:** Exports `base_princess.glb` (with morph targets, tangents, vertex colors, and 99 bones) alongside `base_princess_manifest.json` (bone count, polycount, AABB height, BlendShape bounds).

---

## 3. Phase 0B — Canonical UV Texture Masks Generation Contract (`Sprint 0.2`)

### 3.1 Why Masks Are Baked Directly from `base_princess_cage.blend`
Hand-painting or AI-diffusing UV masks causes seam mismatches against the actual face and body UV islands. `tools/blender_mcp/bake_canonical_uv_masks.py` derives every pixel mathematically from the frozen 3D landmarks and UV islands of `base_princess_cage.blend`.

Running:
```bash
blender --background assets/characters/princess_base/base_princess_cage.blend \
  --python tools/blender_mcp/bake_canonical_uv_masks.py -- \
  --out-dir assets/characters/princess_base/masks/ --resolution 2048
```
produces three `2048×2048` 8-bit/16-bit linear PNGs:

1. **`tex_face_sdf.png` (Face Shadow SDF Map):**
   * Constructs an analytic anime "virtual spheroid + nose-bridge wedge" normal proxy fitted to the head mesh landmarks (`Eye_L`, `Eye_R`, `NoseTip`, `Chin`, `Cheek_L/R`).
   * Renders 32 yaw light steps $\theta_k \in [0^\circ, 180^\circ]$ in UV space, computes exact 2D Euclidean Signed Distance Fields (`scipy.ndimage.distance_transform_edt` / jump-flood pass) per keyframe, and integrates the normalized threshold ramp into a noise-free, bilaterally symmetric SDF map with 16 px UV seam padding.
2. **`tex_face_makeup_rgba.png` (Packed RGBA Makeup & Detail Mask):**
   * Projects 3D anatomical landmark falloff ellipsoids directly onto `UV0_Face`:
     * **`R` (Blush):** Gaussian elliptical falloff centered below `Cheek_L` / `Cheek_R` + subtle nose-bridge dust.
     * **`G` (Eyeshadow & Upper Lash Accent):** Geodesic UV band hugging the upper eyelid crease loop.
     * **`B` (Lip Tint):** Geodesic distance falloff from the inner lip seam to the vermilion border.
     * **`A` (Freckles & Beauty Marks):** Deterministic Poisson-disc micro-dots across the malar/nose bridge zone (`values 0.15..0.85`) plus discrete high-value (`0.95..1.0`) beauty-mark stamps under left eye and lower lip corner for shader thresholding.
3. **`tex_body_zones_mask.png` (7-Zone Body Occlusion ID Map):**
   * Classifies every triangle on `UV0_Body` using deterministic bone-weight dominance + anatomical planes into integer zones `0..7` (`0` = Head/Neck/Hands; `1` = Upper Torso; `2` = Lower Torso; `3` = Pelvis/Hips; `4` = Upper Arms; `5` = Forearms; `6` = Thighs; `7` = Shins/Feet).
   * Rasterizes exact quantized zone IDs (`ID * 32` step encoding) with 8 px nearest-neighbor UV island dilation and **zero bilinear filtering** so `hidden_body_zones` bitmask culling leaves crisp, gap-free garment boundaries.

### 3.2 Headless UV Mask Verification (`res://tools/headless_uv_mask_audit.gd`)
Before Sprint 0.2 can close, agents must run:
```bash
godot --headless --script res://tools/headless_uv_mask_audit.gd
```
which asserts:
* All 3 masks exist at `2048×2048` and import as **Linear / Uncompressed** (no sRGB gamma curve distortion on SDF or Zone IDs).
* `tex_face_sdf.png` maintains $< 1.5\%$ bilateral asymmetry error and smooth monotonic shadow sweeps from $-90^\circ$ to $+90^\circ$ yaw.
* `tex_body_zones_mask.png` contains only the 8 valid quantized zone values (`0..7`) with zero blurred intermediate edge pixels inside active UV islands.

---

## 4. Generative 3D Sourcing Rules for Tier 1 & Tier 2 Assets
* **Mandatory Flat-Lit Prompt Suffix (for Concept-to-3D Views):**
  > `"orthographic front and three-quarter turnaround on neutral 50% gray background, completely flat studio albedo lighting, zero cast shadows, zero ambient occlusion, zero specular highlights, crisp anime cel proportions, watertight silhouette"`
* **Tripo MCP Contract:** Export raw `.glb`, immediately pass through `tools/blender_mcp/clean_and_decimate.py` to strip baked vertex/texture lighting, enforce target polycounts (`Hair module <= 2,500 tris`, `Garment <= 7,500 tris`, `Weapon <= 2,200 tris`, `Mount <= 9,000 tris`), and convert materials to neutral grayscale/mask maps for `anime_toon_uber.gdshader` 3-channel palette tinting.

---

## 5. Godot Post-Import, `.tres` Schema & Headless Fit-Test
* **`res://tools/anime_import_postprocess.gd`:** Assigned to `.glb` files; auto-binds `anime_toon_uber.gdshader`, configures `SpringBoneSimulator3D` chains from bone naming prefixes (`HairDyn_*`, `Skirt_*`, `Cape_*`, `Plume_*`), and sets up transparent stencil-read surface overrides on brow/lash meshes.
* **`.tres` Wardrobe Schema (`GarmentData` / `HairModuleData`):**
  * `id: StringName`, `slot: Enum`, `scene_path: String`, `hidden_body_zones: int` (bitmask `0..127`), `active_cloth_chains: PackedStringArray`, `armor_weight_class: Enum (LIGHT, MEDIUM, HEAVY)`, `default_palette: PackedColorArray` (3 colors).
* **Headless Fit & Morph Validator (`res://tools/headless_fit_test.gd`):**
  * Instantiates `base_princess.glb` + target hair/garment, sweeps extreme BlendShape combinations (`Min/Max Bust, Waist, Hips, Face, Height 1.48 m & 1.78 m`) across test poses (`A-Pose`, `Mounted Straddle`, `Side-Saddle`, `Lance Charge`), checks for NaN transforms, missing bones, and unculled inner-skin ray intersections, and renders contact sheets for visual parity inspection against `docs/reference_art/`.