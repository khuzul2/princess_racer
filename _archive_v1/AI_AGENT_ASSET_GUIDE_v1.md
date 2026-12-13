# AI-Agent Asset Creation & Integration Guide

**Audience:** Autonomous coding/asset agents (e.g., Antigravity) and developers adding new Princess outfits, accessories, weapons, mount tack, mobs, or track props to **Royal Dash**.

**Core Rule:** Every asset added to the repository must follow this pipeline strictly so that:
1. It matches the **cute anime cel-shaded style** automatically on Godot import.
2. Skinned clothing fits **all canonical Princess body & height sliders** (`Body_Slender`, `Body_Curvy`, `Body_Muscular`, `Bust_Small`, `Bust_Full`, `Shoulder_Wide`, `Hip_Wide`, `Height_Short`, `Height_Tall`) with zero clipping.
3. Rigid accessories attach via **Offset Anchors** without stretching.
4. Flowing parts (hair, overskirts, capes, ribbons) **animate smoothly via `SpringBoneSimulator3D`**.
5. Geometry stays within the **60 FPS Midrange GPU** triangle and draw-call budgets.

---

## 1. Sourcing Decision Gate (Run Before Generating Anything)

Before invoking Image Gen or Tripo MCP, check which tier the requested asset belongs to:

| Asset Type | Required Pipeline | Blender MCP Needed? |
| :--- | :--- | :--- |
| **Canonical Base Princess Body / Face** | **DO NOT GENERATE.** Use the single frozen canonical base (`res://assets/characters/princess_base/base_princess.glb`). | No |
| **Base Mount Rigs & Locomotion** | **DO NOT GENERATE.** Use pre-made master quadruped rig (`res://assets/mounts/mount_base.glb`). | No |
| **Rigid Gear (Weapons, Tiaras, Hats, Brooches, Pauldrons, Horns, Barding, Pickups)** | `Image Gen → Tripo MCP` | Only if pivot/scale/forward-axis is off (`normalize_prop.py`). **Never transfer body Shape Keys onto rigid props.** |
| **Track Landmarks & Static Props** | `Image Gen → Tripo MCP` | Optional (`generate_lods_and_collider.py`). |
| **Track Mobs (Stuffed Dummies, Goblins, Slimes, Knights)** | `Image Gen → Tripo MCP (Auto-Rig)` | Only if origin/scale/LOD cleanup is needed. |
| **Skinned Clothing (Dresses, Capes, Sleeves, Boots) & Custom Hair** | `Image Gen → Tripo MCP → Blender MCP` | **YES (Mandatory)** — runs `fit_garment_to_princess.py` and/or `rig_accessory_chain.py`. |

---

## 2. Step 1: Standardized Image Generation Prompts

Never generate dramatically lit illustrations. Baked directional shadows and glossy highlights break the real-time **Master Anime Toon Shader**. Match the visual tone and proportions in `docs/reference_art/`.

### Mandatory Style Suffix (Append to ALL Prompts)
```text
, cute anime 3D game asset, clean flat diffuse lighting, zero cast shadows, no ambient occlusion, bright clean cel-shaded colors, solid neutral mid-gray background (#808080), crisp silhouette, no text, no watermark, no ground plane
```

### Category-Specific Prompt Templates
* **Rigid Weapons / Tiaras / Accessories:**
  > `"Orthographic front view of a single [ITEM DESCRIPTION], symmetrical design, upright orientation [STYLE SUFFIX]"`
* **Dresses (Must Be Horseback-Ready):**
  > `"Orthographic front and back character outfit sheet of a single [DRESS DESCRIPTION], fitted bodice with a front-split or layered riding overskirt (no closed solid hoop skirt), floating mannequin pose with arms 45 degrees out (A-pose), no human body, no head [STYLE SUFFIX]"`
* **Modular Hair (`Hair_Bangs` or `Hair_Back`):**
  > `"Orthographic front and side view of a single anime [HAIR TYPE: straight/wavy/ringlets/afro puffs/twin-tails/braids] hairstyle wig, clean separated hair clumps for 3D rigging, no face, no head [STYLE SUFFIX]"`
* **Track Mobs / Stuffed Dummies:**
  > `"Orthographic front view of a single cute anime [MOB DESCRIPTION], symmetrical A-pose, arms 45 degrees out, legs slightly apart, standing upright [STYLE SUFFIX]"`

---

## 3. Step 2: Tripo MCP Generation Contract

Invoke Tripo MCP with these exact defaults:
* **Topology:** `Smart Mesh (Quad)` enabled.
* **Delighting:** `Remove Lighting` = `true` (mandatory so albedo textures are pure diffuse color).
* **Export Format:** Binary `.glb` (glTF 2.0).
* **Quad Budgets (Hard Limits):**
  * Weapons, Tiaras, Hats, Pickups, Tack: **1,500 – 3,000 quads**
  * Hairstyles, Dresses, Capes, Mobs, Mount Barding: **5,000 – 10,000 quads**
  * Hero Track Landmarks (Castle Gate, Windmill, Observatory): **12,000 – 20,000 quads**
* **Segmentation:** Enable `Smart Segmentation` for dresses (to separate `Bodice`, `Overskirt`, and `Ribbons`) and compound interactive props (e.g., Destructible Barricades, Catapult arms).
* **Auto-Rigging (Mobs Only):** Target `Mixamo` or `VRM 1.0 Humanoid` preset.

Save raw Tripo exports to: `res://assets/raw/<category>/<asset_id>_raw.glb`.

---

## 4. Step 3: Blender MCP Batch Scripts (Exception-Only & Automated)

Never perform ad-hoc manual modeling. Only execute the four deterministic Python scripts stored in `tools/blender_mcp/`:

### Script A: `normalize_prop.py` (Rigid Weapons, Tiaras, Brooches, Pauldrons, Tack, Props)
* Centers X/Z bounding box and snaps origin pivot (handle grip center for weapons; inner-rim/mount point for tiaras/brooches; bottom-center `Z = 0` for props).
* Applies transforms (`Scale = 1.0`), faces `-Z` forward (Godot convention), removes loose vertices.

### Script B: `fit_garment_to_princess.py` (Mandatory for All Skinned Dresses, Tops, Boots)
Uses the frozen **Master Fit-Cage Template** (`assets/templates/princess_fit_cage.blend`) containing the canonical Base Princess mesh + Shape Keys, the `+8 mm` **Deformation Cage Proxy**, the **Canonical 8-Panel Split-Skirt Weight Proxy** (weighted to `Skirt_0..7`), and the frozen `Skeleton3D`:
1. Aligns the new garment (modeled on the neutral `Basis` pose) to the base torso/pelvis bounds.
2. **Shape Key Baking:** Binds `SURFACE_DEFORM` (or `MESH_DEFORM` targeting the Cage Proxy for loose/layered meshes). Loops over every canonical Shape Key (`Body_Slender`, `Body_Curvy`, `Body_Muscular`, `Bust_Small`, `Bust_Full`, `Shoulder_Wide`, `Hip_Wide`, `Height_Short`, `Height_Tall`), evaluates each at `1.0`, and saves an identically named Shape Key on the garment.
3. **Bone Weight Transfer:** Runs `DATA_TRANSFER` (*Nearest Face Interpolated*):
   * Fitted vertices (bodice, sleeves, boots, trousers) pull weights from the Base Body.
   * Lower skirt vertices below the waist split line pull weights from the **Canonical Split-Skirt Weight Proxy** so every dress inherits clean 8-panel horseback spring-bone weighting.
4. **Vertex Color Flutter Mask:** Paints `Color` attribute `Red` channel = `0.0` at waist/shoulders and linearly gradients to `1.0` at skirt hem/ribbon tips.

### Script C: `rig_accessory_chain.py` (Modular Hair & Capes)
1. Detects dangling mesh islands (ponytails, curls, capes, ribbons).
2. Auto-places a 4-bone linear chain along each island's flow axis (`Spring_<Part>_01` → `Spring_<Part>_04`).
   * For `Hair_Back` / `Hair_Bangs`, builds a self-contained child `Skeleton3D` ready to attach under `HairRoot`.
   * For capes, parents to `UpperChest` on the base skeleton.
3. Applies automatic weights and paints the `Red` vertex-color micro-flutter mask (`0.0` root → `1.0` tip).

### Script D: `generate_lods_and_collider.py` (Track Props & Mobs)
1. Generates a simplified convex hull child mesh named `<asset_id>-col` (Godot auto-imports `-col` as a collision shape).
2. Generates a 50% decimated LOD mesh for distant track rendering.

---

## 5. Step 4: Godot Import Automation & Directory Structure

Export final `.glb` files into:
```text
res://assets/
├── characters/
│   ├── hair/<hair_id>/<hair_id>.glb
│   ├── dresses/<dress_id>/<dress_id>.glb
│   ├── accessories/<acc_id>/<acc_id>.glb
│   └── weapons/<weapon_id>/<weapon_id>.glb
├── mounts/
│   ├── barding/<barding_id>/<barding_id>.glb
│   └── tack/<tack_id>/<tack_id>.glb
├── mobs/<mob_id>/<mob_id>.glb
└── tracks/<track_id>/props/<prop_id>.glb
```

### Automatic Post-Import Processing (`res://tools/anime_import_postprocess.gd`)
1. Replaces `StandardMaterial3D` with `res://shaders/master_anime_toon.tres`, preserving the imported Albedo texture.
2. Detects `Spring_` bone chains and attaches/configures `SpringBoneSimulator3D` with default stiffness/drag presets (`Hair`, `Skirt`, or `Cape`).
3. Sets `Skeleton3D` path on modular clothing meshes to `NodePath("../Skeleton3D")`.
4. Configures `-col` meshes as static/kinematic colliders and disables shadow casting on small decorative ribbons/props.

---

## 6. Step 5: Registering the Asset (`.tres` Resource Schema)

Every wearable item, weapon, or mount accessory must have a corresponding `.tres` data resource in `res://data/items/<category>/<item_id>.tres`.

### Example `ItemData` Resource (`res://data/items/dresses/dress_rose_knight.tres`)
```ini
[gd_resource type="Resource" script_class="ItemData" load_steps=3 format=3]

[ext_resource type="Script" path="res://scripts/resources/item_data.gd" id="1_script"]
[ext_resource type="PackedScene" path="res://assets/characters/dresses/dress_rose_knight/dress_rose_knight.glb" id="2_mesh"]
[ext_resource type="Texture2D" path="res://assets/characters/dresses/dress_rose_knight/icon.png" id="3_icon"]

[resource]
script = ExtResource("1_script")
id = &"dress_rose_knight"
display_name = "Rose Knight Riding Gown"
category = 0 # 0:DRESS, 1:HAIR_BANGS, 2:HAIR_BACK, 3:HEADPIECE, 4:WEAPON, 5:BARDING, 6:TACK
armor_weight_class = 1 # 0:LIGHT, 1:MEDIUM, 2:HEAVY
hp_bonus = 25
poise_bonus = 15
ribbon_cost = 150
hidden_body_zones = 3 # 7-bit mask: hides Upper Torso (1) + Pelvis (2)
mesh_scene = ExtResource("2_mesh")
icon = ExtResource("3_icon")
supports_recolor = true
default_palette = [Color(0.85, 0.2, 0.35), Color(0.95, 0.9, 0.85), Color(0.9, 0.75, 0.25)]
```

---

## 7. Automated Verification Checklist (Headless Fit-Test Gate)

Before marking any asset task complete, the agent **must** verify:
1. **Triangle & Texture Budgets:** Within Section 3 quad limits; max texture size **1024×1024** for characters/weapons, **512×512** for small accessories/pickups.
2. **Headless Fit-Test Gate (Clothing & Accessories):** Run `tests/verify_garment_fit.tscn` headlessly in Godot:
   * Confirms valid `SkeletonProfileHumanoid` bone bindings and zero unassigned vertices.
   * Confirms presence of all mandatory canonical Shape Keys (`Body_Slender`, `Body_Curvy`, `Body_Muscular`, `Height_Short`, `Height_Tall`) on skinned garments.
   * Confirms `hidden_body_zones` covers interior chest/pelvis regions.
   * Outputs the 6-corner stress contact sheet (`Short+Slender`, `Short+Curvy`, `Tall+Muscular`, `Tall+Curvy`, `Seated_On_Horse`, `Sword_Swing_Extreme`) to `tests/output/<asset_id>_fitcheck.png`.
3. **SpringBone Check (Hair/Skirts/Capes):** Confirm `Spring_` chains bind cleanly with zero console errors.
4. **Registry Load Check:** Confirm `ItemRegistry` loads the new `.tres` without missing `ext_resource` paths.