# Re-Analysis & Gated Improvement Plan: Garment Batch, Cloth Stack, Princess Hair & Mount Fur/Manes

> [!IMPORTANT]
> **Read-Only Audit & Pre-Implementation Visual Gate (`0` Workspace Files Modified):**
> * All findings below reflect the live repository as of **2026-12-24**, cross-referencing our earlier `Humanoit` phases (`A`, `B [Alt B2]`, `C1 [Alt C1]`, `C2 [Alt M2]`, `D [--locks-json]`, `E [Alt E2]`) against the Dec 21–24 upgrades (**8-Racer Vulkan Planar-DAT GPU Cloth**, **`Locked Option C` Wardrobe Restyling & `BoutiqueCardBaker`**, **`Style 1: Refined Royal Glass` & Orthogonal 3D Body Handles**, **3-Layer Composable Anime Style Globals**, **5-Class `AnimeHairPhysicsModifier3D`**, and the **V6 Modular Mount Roster**).
> * **Parallel Thread Safety:** Because `bootstrap_canonical_mounts.py` is actively being finalized in your Mounts base-model thread and every mount enforces strict `G17` modular separation (`Mount_Mane` and `Mount_FurCollar` are independent `MeshInstance3D` nodes over a watertight `X = 0` bare `Mount_Body` + conformal `Mount_Tack`), our Fur & Mane pipeline can iterate on **`mount_alicorn`**, **`mount_lion`**, and **`mount_pony`** with zero mutation to locked body/wing/tack topology—strictly following **Hard Gate A (References) → Hard Gate B (60 FPS `.mp4` Model Turntables) → Hard Gate C (60 FPS `.mp4` Gait/Wind Videos)**.

---

## 1. Cross-Thread Convergence Matrix (Dec 20 → Dec 24)

| Subsystem | Earlier Thread Deliverable (Dec 19–20) | Parallel Studio Advancements (Dec 21–24) | Live Coexistence & Remaining Action Needed |
| :--- | :--- | :--- | :--- |
| **Cloth Simulation** | **Phase C2 (`Alt M2`):** Post-IK `skeleton_updated` reins + 32-bone `Skirt_*` seated straddle cone & lap-bridge capsules | **Phase 2 Vulkan Planar-DAT GPU Compute:** [continuum_cloth_gpu_solver.gd](file:///c:/dev/princess_racer/scripts/character/continuum_cloth_gpu_solver.gd) + [continuum_cloth_dat.glsl](file:///c:/dev/princess_racer/shaders/continuum_cloth_dat.glsl) (`28×18` skirts + `20×16` coats across **8 racers**, standing & mounted, `~10.6 ms/frame`) | **Converged:** `Alt M2` post-IK reins remain active for all mounts, and `Alt M2` 32-bone straddle chains serve as the clean `LEGACY_POLAR_BARRIER` / headless CPU fallback. **Action:** Debounce 60 Hz Vulkan RID lattice rebinds during live clothed 3D body-handle drags (**Gap G3**). |
| **Garment Batch & Couture Finish** | **Phase B (`Alt B2`) + Phase C1 (`Alt C1`):** `dark_dye_fold_lift`, `curvature_crease_ink`, `layer_contact_bands`, `40 mm` `foldClearance` + `2.2 mm` physical rolled edge lips on **11** showcase skirts/coats | **3-Layer Anime Style Globals** ([anime_style_layers.gdshaderinc](file:///c:/dev/princess_racer/shaders/anime_style_layers.gdshaderinc)) + **`Locked Option C` Restyling** ([wardrobe_restyle_widgets.gd](file:///c:/dev/princess_racer/scripts/ui/wardrobe_restyle_widgets.gd)) + **`BoutiqueCardBaker`** (`107` RGBA stickers) | **Action Required:** `ContinuumClothLattice` natively supports `2.2 mm` rolled lips via signed `CUSTOM0.w` (`thick_data`), **but 46 of 57 `.glb`s still pre-date Dec 19**, and `add_body_shell()` bodices/cuffs + couture sub-grids still emit `0.0 mm` razor-thin edges (**Gaps G1, G2, G4**). |
| **Tailoring & Character Sculpt UI/UX** | **Phase E (`Alt E2`):** Regional 2-pass damped Cholesky 3D landmark pins + painted velvet top bar & tailoring card | **`Style 1: Refined Royal Glass`** ([royal_atelier_theme_builder.gd](file:///c:/dev/princess_racer/scripts/ui/royal_atelier_theme_builder.gd)) + **1-to-1 Orthogonal `BODY_HANDLE_SPECS`**, shader `sculpt_zone_bounds`, & frosted-glass `Body Tone 2D Pad` ([character_creator.gd](file:///c:/dev/princess_racer/scripts/ui/character_creator.gd#L5520-L5780)) | **Already Unified:** Commit `81057c3` retired all legacy painted-velvet chrome (`0` `Style 1` drift), isolated Body handles 1-to-1, and preserved our `SCULPT_PATCH_MODES` Cholesky pin solver across all 5 facial patches (`nose`, `mouth`, `brows`, `eyes`, `jaw`). |
| **Princess Hair Physics & Shading** | **Phase D (`Keep §7.1 Hold`):** Offline `--locks-json` arched-card & 4-station k-means builder in [rig_accessory_chain.py](file:///c:/dev/princess_racer/tools/blender_mcp/rig_accessory_chain.py) | **5-Class `AnimeHairPhysicsModifier3D`** ([anime_hair_physics_modifier.gd](file:///c:/dev/princess_racer/scripts/character/anime_hair_physics_modifier.gd)), `HairPhysicsConfig`, `m_ridge_10` lock tubes, DSU per-island `CUSTOM0` GPU wind waves, 9th Hat-Brim dome | **Action Required:** Fix `Hair_Bangs` vs `Hair_Scalp`/`Hair_Back` shader seam, unify duplicate per-strand `UV.y` angel-rings into head-space crown flecks, add `Head` angular/turntable whip, smooth morph-adaptive shoulder sliding, and lift `LOD0` from `1` → `4–8` racers (**Gaps H1–H3**). |
| **Mount Fur & Manes (`Alicorn`, `Lion`, `Pony`)** | Deferred pending Mounts base-model overhaul | Watertight `X = 0` bare bodies + conformal `G24` tack + `G23` wings completed; `mount_pony` still carries legacy V5 Tripo fur/collar/mane | **Major Overhaul Target:** Replace collapse-decimated open Tripo fur blobs, Voronoi UVs, `use_seamfree_fur_detail`, and single 3-bone `SpringBoneSimulator3D` with manifold layered anime lock tiers, root-to-tip UVs, colored outlines, and multi-chain XPBD + GPU lock-wave physics (**Part 3**). |

---

## 2. Part 1 — Garment Batch ("Garment Bath") & Cloth/Tailoring Stack Re-Analysis

### 2.1 Compatibility Verification: `Alt C1` Physical Rolled Lips × Planar-DAT GPU Lattice
A critical question before batch-rebaking all 57 garments was whether `Alt C1`'s `2.2 mm` inward rolled bevel/return rings (`rolled_lip_mm = 2.2`) conflict with the new GPU `ContinuumClothLattice`. Code audit confirms **100% native compatibility**:
1. **Signed Normal Offset & Winding Preservation:** In [continuum_cloth_lattice.gd](file:///c:/dev/princess_racer/scripts/character/continuum_cloth_lattice.gd#L776-L799), every garment vertex records `dn_val = (p - p0).dot(n0)` in `CUSTOM0.w` and `n_sign = ±1.0` in `CUSTOM0.z = bw * n_sign`. In [anime_toon_uber.gdshader](file:///c:/dev/princess_racer/shaders/anime_toon_uber.gdshader#L376-L385), `eval_cloth_lattice()` applies curvature-compressed negative inner offsets (`safe_dn = (c0.w < 0.0) ? (c0.w * curv_comp) : c0.w`) and reconstructs inward-facing return normals cleanly without self-inversion on tight pleat folds.
2. **Thickness-Aware Planar-DAT Collision Margins:** `ContinuumClothLattice` aggregates `max_outer_c0w` and `min_inner_c0w` per lattice node and uploads them into `ThickBuf` (`thick_data` in [continuum_cloth_dat.glsl](file:///c:/dev/princess_racer/shaders/continuum_cloth_dat.glsl#L28)), inflating both body/mount capsule barriers and Wave-1 → Wave-2 `SkirtBarrierBuf` coat-over-skirt separation by the exact physical rolled-lip thickness.

### 2.2 Four Concrete Gaps to Close in the Garment & Cloth Stack
1. **Gap G1 — `46 / 57` Skinned Garments Pre-Date `Alt C1` (`2026-12-16..18` vs `2026-12-19`):**
   * Only **11** items (`bottom_02a`, `bottom_04a`, `bottom_09a`, `outer_01a..08a`) were re-baked on Dec 19 with `40 mm` patch-coherent `compute_patch_coherent_fold_clearance` and `2.2 mm` rolled edge lips.
   * The remaining **46** `.glb`s (`9` `INNER_TOP`, `8` `MID_TOP`, `10` `BOTTOM` including hero `bottom_01a_royal_ballgown_skirt`, `10` `SHOES`, `9` `GLOVES`) still use pre-Dec-19 geometry.
2. **Gap G2 — Single-Sheet Razor Edges Remaining in `add_body_shell()` & Couture Sub-Grids:**
   * In [fit_garment_to_princess.py](file:///c:/dev/princess_racer/tools/blender_mcp/fit_garment_to_princess.py#L389-L500), `add_body_shell()` (which builds standard bodices, necklines, armholes, waist hems, and glove cuffs) smooths boundary loops in 2D but adds **`0.0 mm` rolled edge return thickness**, leaving paper-thin open silhouettes at grazing camera angles.
   * Similarly, hero couture sub-grids (chest flounces `fl_grid`, bishop puff sleeve cuffs `sl_grid`, and petticoat hems `pet_grid` in [fit_garment_to_princess.py](file:///c:/dev/princess_racer/tools/blender_mcp/fit_garment_to_princess.py#L5326-L5539)) call `gb.add_quad_grid(...)` with default `rolled_lip_mm = 0.0`.
   * **Fix:** Add an inward `1.8–2.2 mm` boundary bevel-return extrusion option to `add_body_shell()` open boundary loops (excluding hidden internal seam edges) and pass `rolled_lip_mm = self.rolled_lip_mm` to exposed couture flounce/cuff/petticoat hems before executing the full **57-garment batch re-bake**.
3. **Gap G3 — 60 Hz Vulkan `RenderingDevice` Lattice Rebind Churn During Clothed 3D Body-Handle Drags:**
   * In [layered_cloth_physics_modifier.gd](file:///c:/dev/princess_racer/scripts/character/layered_cloth_physics_modifier.gd#L173-L176) and [line 699](file:///c:/dev/princess_racer/scripts/character/layered_cloth_physics_modifier.gd#L699-L700), dragging any 3D `BODY_HANDLE` (`Waist`, `Hips`, `Bust`, `Height`, or `Body Tone 2D Pad`) while clothed and with stage wind active (`_activity_blend > 0.001`) triggers `_rebuild_continuum_lattices()` **on every mouse-motion event**—releasing and reallocating `ContinuumClothGpuSolver` compute pipelines/textures and duplicating `ArrayMesh` surfaces at 60 Hz.
   * **Fix:** Let hardware BlendShapes + `update_morph_profile()` capsule radii deform continuously at 0 ms during active pointer drag, and debounce `_lattice_needs_rebind` until drag release (or a `0.18 s` settle timer).
4. **Gap G4 — Full 107-Item `BoutiqueCardBaker` Sticker Refresh:**
   * Re-bake all `107` `256×256` RGBA sticker cards via `tools/generate_wardrobe_resources.gd -- --render-cards` ([boutique_card_baker.gd](file:///c:/dev/princess_racer/scripts/ui/boutique_card_baker.gd)) right after the 57-garment batch finishes so every wardrobe card reflects the rolled couture edges and `Alt B2` shading.

---

## 3. Part 2 — Princess Hair Physics & Rendering Re-Analysis

### 3.1 Technical Diagnosis of the Updated Hair Stack
The Dec 18–23 hair update established a strong foundation: 42 modular `.glb`s sculpted with 10-vertex `m_ridge_10` grooved lock cross-sections ([rig_accessory_chain.py](file:///c:/dev/princess_racer/tools/blender_mcp/rig_accessory_chain.py#L411-L425)), 5-archetype `HairPhysicsConfig`, 120 Hz 2-substep Cosserat/XPBD solver ([anime_hair_physics_modifier.gd](file:///c:/dev/princess_racer/scripts/character/anime_hair_physics_modifier.gd)), and DSU per-lock `CUSTOM0` GPU wind waves ([hair_rig_helper.gd](file:///c:/dev/princess_racer/scripts/character/hair_rig_helper.gd#L198-L220)). However, **three concrete physics & rendering gaps** hold back visual polish and responsiveness:

1. **Gap H1 — Zero Turntable Centrifugal Whip & Zero Head-Turn Angular Inertia:**
   * In [aerodynamic_physics_controller.gd](file:///c:/dev/princess_racer/scripts/character/aerodynamic_physics_controller.gd#L244-L298), turntable yaw spin (`-omega * 0.24`) is added to `wind_world` (sent to `LayeredClothPhysicsModifier3D`), **not** to `_filtered_wind_mps_world` (sent to `AnimeHairPhysicsModifier3D`).
   * Worse, [anime_hair_physics_modifier.gd](file:///c:/dev/princess_racer/scripts/character/anime_hair_physics_modifier.gd#L458-L466) computes only linear `head_vel = (head_pos - _prev_head_pos) / dt` (`> 0.08 m/s` wake threshold) and ignores `head_t.basis` angular velocity $\boldsymbol{\omega}_{\text{head}}$. When the player spins the Princess on the `Royal Persona` turntable in `Calm` wind—or when the Princess turns/nods her head around the `Head` pivot—her skirt and cape whip dynamically while her hair remains **100% rigidly frozen**.
   * **Fix:** Track `_prev_head_quat` in `AnimeHairPhysicsModifier3D` to compute $\boldsymbol{\omega}_{\text{head}}$ and $\boldsymbol{\alpha}_{\text{head}}$, wake when $|\boldsymbol{\omega}_{\text{head}}| > 0.18\text{ rad/s}$, and inject local point rotational velocity $\mathbf{v}_{\text{rot},k} = \boldsymbol{\omega}_{\text{head}} \times (\mathbf{p}_k - \mathbf{p}_{\text{head}})$ plus Euler/centrifugal acceleration (matching `Humanoit`'s `locks/motion.js` while preserving exact `0.00000 mm` calm lock when stationary).
2. **Gap H2 — `LOD0_MAX_ACTIVE_CHARACTERS = 1` Cap, Elastic Shoulder Bounce & Lock Scissoring:**
   * [anime_hair_physics_modifier.gd](file:///c:/dev/princess_racer/scripts/character/anime_hair_physics_modifier.gd#L16) hard-caps bone physics to **`1` character per Viewport**, freezing `HairDyn_*` bones on racers `#2..#8` even side-by-side on the starting grid—despite each character costing only `~0.04 ms` (`<= 24` nodes × `2` substeps). Raising `LOD0_MAX_ACTIVE_CHARACTERS` to **`4` (or `8` within `18 m`)** costs `< 0.25 ms` total and keeps rival racers' hair alive.
   * Chest/bust/shoulder spheres (`_col_a[4..7]`, [lines 385–388](file:///c:/dev/princess_racer/scripts/character/anime_hair_physics_modifier.gd#L385-L388)) use static offsets from `Head` instead of live `UpperChest`/`Chest`/`LeftUpperArm`/`RightUpperArm` poses + `PrincessProfile` bust/shoulder morphs, lack midpoint chord probes on long back-hair segments, and feed radial collider pushout directly into `vel_ws[k]` (`line 705`) causing elastic jitter instead of stripping `88%` of outward normal rebound (`Humanoit` `motion.js:218`) for silky collarbone sliding. Adding subtle `0.04` neighbor-chain velocity/displacement coupling also prevents adjacent back locks from scissoring in crosswinds.
3. **Gap H3 — `Hair_Bangs` vs `Hair_Scalp`/`Hair_Back` Shader Divergence & Duplicate `UV.y` Angel-Rings:**
   * `Hair_Bangs` uses [anime_hair_bangs_stencil.gdshader](file:///c:/dev/princess_racer/shaders/anime_hair_bangs_stencil.gdshader) (to write stencil ref `1` for brow read-through), while `Hair_Scalp` and `Hair_Back` use [anime_toon_uber.gdshader](file:///c:/dev/princess_racer/shaders/anime_toon_uber.gdshader). `anime_hair_bangs_stencil.gdshader` currently **lacks** `hat_crown_compress` (bangs poke through low hats), `compute_anime_chromatic_shadow` + dorsal/ventral bounce (`0.86` flat diffuse vs `0.97` Half-Lambert on Scalp/Back, creating a visible forehead hue/value seam!), and `theatrical_twilight_mode`.
   * Both shaders evaluate the angel-ring purely by per-strand `v_uv.y` (`ring_y ≈ 0.34`), producing **two disconnected horizontal highlight bands** (one across `Hair_Scalp`, and a duplicate band halfway down `Hair_Bangs` and `Hair_Back`!) rather than a single continuous **head-space (`HairRoot` local elevation) crown angel-ring** broken across sculpted `m_ridge_10` crests (`abs(UV.x - 0.5)`), and `hair_trim_color` currently does nothing on hair locks themselves.

### 3.2 Pre-Implementation Visual Alternatives — Princess Hair Shading & Accent Streaks

![Princess Hair Rendering & Accent-Streak Visual Alternatives (Alt HR1 vs Alt HR2 Recommended vs Alt HR3)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/reanalysis_hair_shader_and_physics_alternatives_1798104741720.jpg)

| Option | Visual & Technical Design | Fit with 5-Style `g_anime_shader_style` Stack |
| :--- | :--- | :--- |
| **Alt HR1: Unified Crown Parity & Clean Gradient** | Syncs `anime_hair_bangs_stencil.gdshader` 1:1 with `anime_toon_uber.gdshader` (`hat_crown_compress`, chromatic shadow bounce, Twilight Cinema) and replaces duplicate per-strand `UV.y` bands with one continuous smooth head-space crown angel-ring; keeps 2-color `root → tip` gradient. | Clean and conservative, though broad smooth highlights under-utilize the sculpted 10-vertex `m_ridge_10` lock grooves and leave the 3rd `hair_trim_color` swatch unused on locks. |
| **Alt HR2: Sculpted M-Ridge Flecks + Optional Trim Streaks *(Recommended)*** | Full Bangs/Scalp/Back parity + **head-space (`HairRoot` Y-elevation + view tilt) crown angel-ring** modulated by per-lock `m_ridge_10` ridge crests (`abs(UV.x - 0.5)`) and DSU island phase (`CUSTOM0.x`) into jewel-like staggered anime flecks (*Honkai: Star Rail* / *Granblue Relink* benchmark), plus an optional **Accent Streak Mode** (`Off`, `Ombre Tips`, `Inner Peekaboo`, `Side-Framing Locks`) driven by `hair_trim_color` (`0` extra textures). | Composes naturally across all 5 global shader styles (`Royal Atelier`, `90s Sakuga`, `Modern`, `Watercolor`, `Dramatic`) while making `m_ridge_10` geometry and `hair_trim_color` shine. |
| **Alt HR3: Graphic 90s Sakuga Stepped Ribbon + Genga Ink** | Hard binary stepped zig-zag crown highlight + interior `dFdx/dFdy` dyed lock-groove calligraphy ink lines across all hair slots. | Strong *Guilty Gear* / cel look, but overlaps with `g_anime_shader_style == 1` (`90s Sakuga`) rather than letting `Royal Atelier` (`Style 0`) stay lush and painterly. |

---

## 4. Part 3 — Mount Fur & Mane Re-Analysis (`mount_alicorn`, `mount_lion`, `mount_pony`)

### 4.1 Live `.glb` Ground-Truth & Root-Cause Diagnosis of Existing Fur/Mane Issues

| Target Mount | Live `.glb` Mesh Breakdown (2026-12-24) | Triangle Budget & Headroom | Current Fur / Mane Status for Testing & Review |
| :--- | :--- | :--- | :--- |
| **`mount_pony`** (`Ground`, Base) | `Mount_Body`: `3,492` tris (incl. `132`-tri rigid cone fetlocks)<br>`Mount_Tack`: `3,076` tris<br>`Mount_FurCollar`: `661` tris (`ShingledFurCollarMesh`)<br>`Mount_Mane`: `1,625` tris (`DrapedTripoMane`) | `8,854 / 9,000` tris (`62` joints) → **`2,418` replaceable fur/mane tris** (`2,564` tris total budget for new fur/mane!) | **Updated Pony Body + Old V5 Fur/Mane:** Ideal direct **Before vs. After A/B benchmark** showing every flaw of the legacy Tripo fur/collar/mane stack on an updated body. |
| **`mount_alicorn`** (`Sky`, Sovereign) | `Mount_Body`: `3,538` tris (`22`-bone avian wings, spiral horn, `132`-tri cone fetlocks, jewel eyes)<br>`Mount_Tack`: `2,554` tris<br>`Mount_Mane`: `1,302` tris (interim V5 `DrapedTripoMane` node) | `7,394 / 8,850` Sky `G10` cap (`84` joints) → **`2,758` tris available** for new modular mane, tail & fetlocks while keeping `LOD1 <= 4,500`! | **New Winged Sovereign Body Ready:** Separate `Mount_Mane` node can be stripped/replaced cleanly over the finished `X = 0` body, wings (`G23`), and tack (`G24`). |
| **`mount_lion`** (`Ground`, Sovereign) | `Mount_Body`: `5,260` tris (`tripo_v6_lion_bare_quad.glb` + 3D rhinarium & jewel eyes)<br>`Mount_Tack`: `2,824` tris<br>`Mount_Mane`: `891` tris (interim decimated `Mesh_0_Welded` placeholder) | `8,975 / 9,000` tris (`68` joints) → **`916` tris** at current `5,260`-tri body, or **`2,200–2,600` tris** if `Mount_Body` uses its `spec["body_budget_pre"] = 3,500–3,900` quad budget! | **New Bare Quad Lion Body Ready:** Watertight `X = 0` bare feline body (`G26` `Jaw`) ready for a flagship 360° layered **Sun-Mane Royal Ruff** & flame tail tuft. |

````carousel
![Baseline 1 — Updated Royal Pony Still Carrying Old V5 Fur Collar, Forelock, Mane & Rigid Cone Fetlocks](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/baseline_mount_pony_old_fur.png)
<!-- slide -->
![Baseline 2 — Royal Lion Showing Why Collapse-Decimated Tripo Mane Blobs Produce Blocky Origami Facets](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/baseline_mount_lion_placeholder_mane.png)
<!-- slide -->
![Baseline 3 — Astral Alicorn Requiring Wing-Safe (G23) & Tack-Safe (G24) Flowing Celestial Locks](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/baseline_mount_alicorn_placeholder_mane.png)
````

**Five Root Causes Making the Old Fur & Manes Look Poor & Move Stiffly:**
1. **Collapse-Decimated Tripo Shell Crumpling & Boolean Sawtooth Holes:** `_fit_v5_shingled_fur_collar`, `_fit_v5_tripo_equine_mane_and_tail`, and `_build_v5_lion_mane_and_tail` ([bootstrap_canonical_mounts.py](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py#L8594-L8668), [lines 11833–12011](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py#L11833-L12011)) take monolithic image-to-3D Tripo meshes, crush them with `DECIMATE (COLLAPSE)` down to `661–1,625` triangles, and delete overlapping faces (`bmesh.ops.delete`) against `Mount_Tack`. This produces blocky "origami" facets, jagged sawtooth cut holes around the breastplate/ears, and open non-manifold edges exposing dark inner backfaces.
2. **Disabled Anime Outlines on All Equine/Feline/Fur Meshes:** Because those open sliced Tripo sheets expose inner backfaces, [mount_character.gd](file:///c:/dev/princess_racer/scripts/racing/mount_character.gd#L1035-L1042) **disabled `anime_toon_outline.gdshader` on every non-draconic mane and fur collar**, robbing manes and ruffs of the crisp colored line-art that anchors the rest of the game's anime aesthetic.
3. **Fragmented Tripo Voronoi UVs + `use_seamfree_fur_detail` Grayscale Patchwork:** Because raw Tripo UVs lack `UV.y ∈ [0..1]` root-to-tip orientation, `MountCharacter` disables `tex_hair_strand_flow_rgba.png` (`use_hair_flow = false`, `hair_sheen_intensity = 0.08`) and drives `root → tip` color from baked Tripo luminance (`use_seamfree_fur_detail = true`, [anime_toon_uber.gdshader](file:///c:/dev/princess_racer/shaders/anime_toon_uber.gdshader#L635-L648)). On light/cream coats like `mount_pony`, `light_crev = hair_root_color * vec3(0.80, 0.85, 0.98)` turns the chest fur collar into a **muddy cool-gray collar** disconnected from the warm honey coat, while `ndotl += (det_l - 0.58) * 0.26` turns Voronoi UV seams into blotchy shadow shards.
4. **Single 3-Bone `ManeDyn_01..03` Chain & Conflicting Baked NLA Tracks:** Every mount currently gets **only one 3-bone `ManeDyn_01..03` chain** mid-neck on `Neck_02` and one `TailDyn_01..03` chain ([bootstrap_canonical_mounts.py](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py#L5039-L5046))—leaving forelocks, crown locks, Lion's 360° cheek/shoulder/brisket ruff, Pony's chest fur collar, and fetlocks **100% rigid**—while `bake_species_60fps_animations` (`lines 7211, 7345`) writes baked rotation keyframes directly onto `ManeDyn_*` and `TailDyn_*`!
5. **Unrotated Local Wind Vector, No `CUSTOM0` Strand Flutter & Zero Gait Slipstream:** [mount_character.gd](file:///c:/dev/princess_racer/scripts/racing/mount_character.gd#L648-L657) computes `_steady_wind_force` once without rotating by `global_transform.basis` during turntable orbits, uses basic `SpringBoneSimulator3D` instead of our Karman-wave `AnimeHairPhysicsModifier3D` + DSU `CUSTOM0` GPU lock flutter, and applies **`0 m/s` airspeed slipstream** when previewing `Trot`/`Hover` or `Gallop`/`Soar` in `Royal Stables`.

---

### 4.2 Pre-Implementation Visual Alternatives — Mount Fur & Mane Style (`Alicorn`, `Lion`, `Pony`)

![Mount Fur & Mane Construction and Shading Visual Alternatives Across Astral Alicorn, Royal Lion, and Royal Pony](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/reanalysis_mount_fur_mane_style_alternatives_1798104742132.jpg)

| Option | 3D Geometry & Topology Construction | Shader, Outline & Palette Integration |
| :--- | :--- | :--- |
| **Alt FM1: Bold Genga Plume Clusters** | Chunky closed manifold `m_ridge_8` / `ribbon_6` sculpted anime lock tubes (`0` open sheets, `0` collapse decimation), minimal lock count (`8–14` bold plumes), bold colored inverted-hull outlines. | High-contrast 2-tone cel blocks (`mane_root → mane_tip`), minimal strand texture, crisp graphic silhouette (*Zelda: TotK* / *Fire Emblem Engage* feel). |
| **Alt FM2: Layered Royal Atelier Locks + Silk Sheen *(Recommended)*** | **2-tier closed manifold overlapping anime locks & shingled fur tufts** (`add_arched_lock_strip` / closed tapered `m_ridge_8` & teardrop tufts with combed proxy-dome normals and tip-thinned `COLOR.a` outlines), clean `UV.y ∈ [0..1]` root-to-tip + `UV.x` ridge UVs, and **modular separation** (`Mount_Mane`, `Mount_FurCollar`, `Mount_Fetlocks` never fused into `Mount_Body`). | Unified with Princess **Alt HR2**: real `use_hair_flow = true`, crest-aligned anisotropic satin sheen ribbon, inner-tier crevice AO (`COLOR.g` / tier depth—never gray-washing pastel coats!), and optional 3rd-channel **aurora/solar tip accent** (`mane_accent` / `wing_tips` harmony on Alicorn & Lion) + full `anime_toon_outline.gdshader` support. |
| **Alt FM3: Fluffy Storybook Cloud Tufts + Velvet Rim** | Overlapping rounded cloud-lobe metaball/subd puff clusters (`add_smooth_cloud_puff` style) for manes, collars, and fetlocks. | Matte watercolor Half-Lambert wrap + strong golden Kogyakko rim fuzz (`velvet_sheen`), zero anisotropic hair sheen; very cute on Pony, but makes Astral Alicorn and Royal Lion look sheep-like rather than regal/heroic. |

### 4.3 Species-Specific Modular Design & V6 Clearance Architecture (`Alt FM2`)
* **Royal Pony (`mount_pony` — Direct Old-vs-New A/B Baseline, `<= 9,000` tris):**
  * **Forelock & Scalloped Cob Crest (`Mount_Mane`):** Bouncy 5-lock anime forelock rooted on `Head` (parted cleanly clear of `Royal Bridle` browband & `>= 55 mm` from 3D jewel eyes, `G15`) + 2-tier overlapping honey-cream scalloped neck locks draping bilaterally without bridging into the saddle pommel (`G24`).
  * **Soft Shingled Chest-Fluff Ruff (`Mount_FurCollar`):** Closed manifold overlapping teardrop fur tufts arranged *above and below/forward* of the chest breastplate strap by construction (zero boolean face-deletion sawtooth holes!), tinted harmoniously from `body_secondary` + warm `mane_root` crevice warmth (zero muddy gray).
  * **Modular Feathered Fetlock Tufts & Arched Pony Tail:** Separate `Mount_Fetlocks` layered petal tufts around all 4 pasterns (replacing the 132-tri rigid cylinder cones currently fused inside `Mount_Body`!) + multi-lock arched S-plume tail (`>= +80 mm` buttock clearance).
* **Astral Alicorn (`mount_alicorn` — Wing `G23` & Tack `G24` Sovereign Benchmark, `<= 8,850` Sky `G10` tris):**
  * **Horn-Parted Aurora Forelock & Wing-Safe Flowing Neck Mane (`Mount_Mane`):** Twin sweeping temple locks framing the spiral `spiral_alicorn` horn base + 9 long tapered S-curve celestial locks along `Head`/`Neck_03..01` whose lower tips sweep gracefully forward/along the mid-neck **strictly ahead of `WingShoulder_L/R` scapular wing bosses and `Mount_Tack` pommel**, guaranteeing `0` triangle-triangle intersections across all 60 frames of `Idle`, `Hover`, `Soar`, and `Dive` (`G23 == 0`, `G24 == 0`).
  * **Aurora Multi-Lock Tail Plume & Dainty Feathered Fetlocks:** 5-lock layered S-flame aurora tail + slim feathered fetlock tufts, budgeted to `~1,450` tris total so `mount_alicorn.glb` lands at `~7,540 / 8,850` LOD0 tris (`LOD1 <= 4,400`).
* **Sun-Mane Royal Lion (`mount_lion` — 360° Sovereign Ruff & `Jaw` `G26` Benchmark, `<= 9,000` tris):**
  * **3-Tier Closed Manifold 360° Solar Mane Ruff (`Mount_Mane`):**
    1. *Crown & Temple Crest (`Head`):* 7 swept-back solar locks framing the ears and brow while staying strictly behind the `Jaw` hinge & cheek oral fold (`0` intersections during `G26` roar/breathing!).
    2. *Cheek Sideburns & Layered Shoulder Cape (`Neck_03..01`):* 14 broad overlapping two-tone golden-amber-to-sun-gold `m_ridge_8` locks tapering cleanly **forward of `Mount_Tack` shabrack & saddle tree (`G24 == 0`)**.
    3. *Plush Brisket Chest Apron (`Chest`):* 7 layered ventral/brisket solar locks routed strictly inside/above the 60-frame swept foreleg stride envelope (`0` foreleg-vs-mane clipping in `anim_move_fast` gallop!).
  * **Note on Lion Triangle Budget:** `mount_lion.glb` currently spends `5,260` tris on `Mount_Body` (`spec["body_budget_pre"]` in `bootstrap_canonical_mounts.py:337` is `3,500`, inflated to `5,260` by `_subdivide_long_edges(..., 0.125)`). Tightening that subdivision threshold exclusively on non-joint torso quads (or keeping bare `Mount_Body` at `~4,100` tris with `0` silhouette change) frees **`~2,050` triangles** for a truly lush 3-tier 360° anime Sun-Mane + 3-lock solar flame tail tuft under the `9,000`-tri cap (*coordinated only after your Mounts base-model thread finishes*).
* **Unified Mount Mane & Tail Physics (`AnimeHairPhysicsModifier3D` + Gait Slipstream):**
  * Upgrade mounts from `1×3` `ManeDyn` bones to **`4–5` targeted chains (`12–16` joints total `<= 28` budget)**: `ForelockDyn_01..02` (`Head`), `ManeUpperDyn_01..03` (`Neck_03`), `ManeLowerDyn_01..03` / `RuffSideDyn_L/R` (`Neck_02`), `BrisketDyn_01..02` (`Chest`, Lion/Pony), and `TailDyn_01..04` (`Tail_03`), removing conflicting baked NLA tracks on `*Dyn_*` bones.
  * Replace `MountCharacter`'s legacy `SpringBoneSimulator3D` with our Cosserat/XPBD **`AnimeHairPhysicsModifier3D`** + DSU `CUSTOM0` GPU lock-island flutter, world-space turntable-aware wind transformation, `WingShoulder_L/R` + `Jaw` + `SaddleTree` collision capsules, exact `0.000 mm` `frozen_for_turntable` lock (`G25`), and **Royal Stables Gait-Airspeed Slipstream** (`0 m/s` in `Idle`, `5.5 m/s` in `Trot/Hover`, `13.5 m/s` in `Gallop/Soar`, surge in `Signature`).

---

## 5. Phased, Hard-Gated Implementation Roadmap

```mermaid
flowchart TD
    subgraph W1["Workstream W1: Garment Batch & Cloth/UI Polish (Zero Mount Conflict)"]
        W1A["W1.1: Add 2.2mm Rolled Boundary Lips to add_body_shell & Couture Sub-Grids"]
        W1B["W1.2: Full 57-Garment Batch Re-Bake + headless_fit_test & headless_m2_verify"]
        W1C["W1.3: Debounce Clothed Body-Handle Lattice Rebind + Refresh 107 Boutique Sticker Cards"]
        W1A --> W1B --> W1C
    end

    subgraph W2["Workstream W2: Princess Hair Shader Parity & Rotational/Multi-Racer Physics"]
        W2A["W2.1: Unify Bangs/Scalp/Back Shaders + Implement Selected Hair Style (Alt HR1/HR2/HR3)"]
        W2B["W2.2: Head Angular/Turntable Whip + Morph Shoulder Sliding + 4-8 Racer LOD0"]
        W2C["W2.3: headless_m1_verify + Multi-Angle Grazing/Wind Visual Parity Sheet"]
        W2A --> W2B --> W2C
    end

    subgraph W3["Workstream W3: V6 Hard-Gated Mount Fur & Mane Overhaul (Alicorn, Lion, Pony)"]
        GA["HARD GATE A (NO 3D MODELING YET): Real Anatomy/Locomotion Refs + Orthographic Multiview & Wind Keyframe Sheets -> asset-step-auditor -> HUMAN STOP"]
        GB["HARD GATE B (NO ANIM/PHYSICS SIGN-OFF YET): Build Modular Mane/Fur/Fetlocks + G23-G26 Zero-Intersection + 60 FPS .mp4 Turntables & Pony Old-vs-New A/B -> asset-step-auditor -> HUMAN STOP"]
        GC["HARD GATE C: Multi-Chain XPBD Mane/Tail Physics + Gait Slipstream + 60 FPS Multi-Angle .mp4 Gait/Wind Videos (Bare & Rider) -> asset-step-auditor -> HUMAN STOP"]
        GA --> GB --> GC
    end
```

### Decisions Requested to Proceed
1. **Princess Hair Visual Direction (§3.2):**
   * **`Alt HR2` *(Recommended)*** — Full Bangs/Scalp/Back shading parity + head-space crown angel-ring broken into `m_ridge_10` flecks + optional `hair_trim_color` accent streaks (`Off / Ombre Tips / Inner Peekaboo / Side Locks`), **or** `Alt HR1` / `Alt HR3`?
2. **Mount Fur & Mane Visual Direction for `Alicorn`, `Lion`, and `Pony` (§4.2):**
   * **`Alt FM2` *(Recommended)*** — 2-tier closed manifold Royal Atelier locks & shingled tufts with root-to-tip UVs, anisotropic silk sheen, warm inner-tier AO, optional aurora/solar tip accents, and crisp colored outlines, **or** `Alt FM1` / `Alt FM3`?
3. **Execution Wave Order:**
   * Proceed immediately with **Workstream W1** (57-garment batch re-bake + 107 sticker refresh + live drag debounce), **Workstream W2** (Princess hair shader & rotational/multi-racer physics), and **Workstream W3 — Hard Gate A Reference Package** for `Alicorn`, `Lion`, and `Pony` (100% read-only on `bootstrap_canonical_mounts.py` until Gate A is approved and your parallel Mounts base-model run finishes)?
