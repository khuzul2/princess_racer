# Workstream W3 — Combined Hard Gate B & Gate C (Rev 6 Multi-Shell Fur Plumes) Review: Sun-Mane Royal Lion (`mount_lion`)

Per your request (*"Author the better mane as you have a solution already"*), we upgraded `mount_lion` from a single welded closed-manifold mane to a **true Multi-Shell Anime Fur-Plume Architecture** — keeping the `9.2/10` Gate-B-approved V7.2 Tripo HD v3.5 Barbary Solar Mane base **100% uncut and seam-free** (`delimit={"UV"}`) while rooting **`15` physically separate `8-ring` curved 3D anime fur plumes** (`6` sunburst crown/post-auricular rim plumes, `4` rear trailing collar rim plumes, and `5` dark roasted-mahogany lower sternum brisket V-apron flames) plus the **`4-lock` enveloping S-flame tail sheath**, driven by an expanded **`10-chain` (`84`-bone / `22`-joint) staggered dynamic fur rig** and **connected-component per-island (`CUSTOM0`) asynchronous GPU radial peel & whip**.

All automated gates (**[headless_mount_audit.gd](file:///c:/dev/princess_racer/tools/headless_mount_audit.gd)** `--v6-strict` with `0` findings across `G1–G33`, `8,790 / 9,000` tris, `lod1 = 4,412`, **[verify_shaders.gd](file:///c:/dev/princess_racer/tools/verify_shaders.gd)** `15/15`, **[headless_m1_verify.gd](file:///c:/dev/princess_racer/tools/headless_m1_verify.gd)** `3,150` hair combinations with `0.00000 mm` calm drift, and **`bench8`** at **`2.54 ms` avg / `2.69 ms` p95** vs. `16.60 ms` 60 FPS budget), **`sprint-reviewer` (`PASS`, `62/62` exact base-vs-outline shader parity)**, and the independent read-only **`asset-step-auditor` (`APPROVED_FOR_HUMAN_REVIEW` across both Gate B & Gate C, `9.4–10.0 / 10`)** are green.

> [!IMPORTANT]
> **Combined Hard Gate B + Hard Gate C Review (`AGENTS.md` §3 #7 Pillars 3 & 4):** Because this upgrade adds physically separate multi-shell 3D fur plumes and `8` new dynamic fur joints to `mount_lion.glb`, both the refreshed `1080p60` frozen-pose **Gate B Model Turntable** and the full **Gate C Locomotion, Gallop Clump-Separation, Jump & High-Wind Video Suite** are presented below for your approval. You can also test live gaits, jumps, and wind presets interactively in **`Royal Stables` → `Studio ▾` → `Wind & Cloth`**.

---

## 1. Multi-Shell Fur-Plume Architecture & Mounted Clothed Rider Gallop (`anim_move_fast`, `1080p60`)

### What Changed in Rev 6 (Multi-Shell Upgrade Over Rev 3)
1. **Uncut V7.2 Base + `15` Terminal-Rim `8-Ring` Sculpted Fur Plumes ([bootstrap_canonical_mounts.py](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py)):** Preserves the uncut V7.2 Tripo Barbary sculpt (`0` cheek stitch seams, `0` mid-cheek diamond facets, `0` `X = 0` seam gaps) as a plush under-cushion (`<= 0.38` dynamic weight) while rooting `15` discrete closed-volume `8-ring` Catmull-Rom fur plumes (`up to 0.92` dynamic weight, buried `-10 mm` at `COLOR.a = 0.0`) strictly along the three terminal silhouette rims matching Sheet A3 Rev 2 (`6` sunburst crown/post-auricular rim plumes, `4` rear trailing collar rim plumes `>= +9 cm` above the golden shoulder breastplate, and `5` dark roasted-mahogany lower V-apron flames).
2. **Expanded `10-Chain` / `22-Joint` Staggered Dynamic Fur Rig ([mount_fur_physics_modifier_3d.gd](file:///c:/dev/princess_racer/scripts/racing/mount_fur_physics_modifier_3d.gd)):** Added dedicated `ManeDynTemple_L/R_01..02` and `ManeDynCheek_L/R_01..02` chains alongside `Crown`, `Side_L/R`, `Dorsal`, `Brisket`, and `Tail`, with staggered root stiffnesses (`k_root = 165–295`) and quadrature velocity skew (`-3.8 .. +3.4`) so adjacent tiers oscillate out-of-phase on every `0.50 s` gallop bound.
3. **Connected-Component BFS Per-Island `CUSTOM0` Radial Peel & Whip ([mount_character.gd](file:///c:/dev/princess_racer/scripts/racing/mount_character.gd), [anime_toon_uber.gdshader](file:///c:/dev/princess_racer/shaders/anime_toon_uber.gdshader), [anime_toon_outline.gdshader](file:///c:/dev/princess_racer/shaders/anime_toon_outline.gdshader)):** Automatically detects discrete 3D topological lock islands at runtime (`CUSTOM0.w = 1.0`, constant per-island phase `CUSTOM0.x` -> `0.000 mm` seam tearing) so individual outer plumes stay flush at rest (`act_cl = 0.0`) and physically peel, part, and whip asynchronously in gallop, jump, and storm wind (`62/62` bit-identical vertex math in base and outline shaders).

![Mounted Clothed Rider Gallop (anim_move_fast) — Hero Side-3/4 1080p60 Video (Rev 6 Multi-Shell Plume Separation)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_c_mount_lion_anim_move_fast_hero_1080p60.mp4)

![Mounted Clothed Rider Gallop (anim_move_fast) — 2×2 Synchronized Quad-View 1080p60 Video (Rev 6)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_c_mount_lion_anim_move_fast_quad_1080p60.mp4)

![Bare Unobstructed Gallop (anim_move_fast, Rider Hidden) — 2×2 Quad-View 1080p60 Video (Rev 6)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_c_mount_lion_bare_gallop_quad_1080p60.mp4)

````carousel
![1:1 Zoomed 4-Phase Multi-Shell Clump Separation Proof (F000 Flush Shingled Touchdown → F008 Crown & Trailing Plumes Lift/Part → F014 Async Crown & 5-Flame Brisket Whip → F023 Staggered Recovery)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_c_mount_lion_multishell_clump_proof.png)
<!-- slide -->
![Mounted Gallop Hero Side-3/4 — 16-Frame Stride Filmstrip (F000–F119)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_c_mount_lion_anim_move_fast_hero_1080p60_filmstrip_16f.png)
<!-- slide -->
![Mounted Gallop 2×2 Quad-View — 16-Frame Stride Filmstrip (F000–F119)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_c_mount_lion_anim_move_fast_quad_1080p60_filmstrip_16f.png)
<!-- slide -->
![Bare Unobstructed Gallop 2×2 Quad-View — 16-Frame Stride Filmstrip (F000–F119)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_c_mount_lion_bare_gallop_quad_1080p60_filmstrip_16f.png)
````

---

## 2. Refreshed Hard Gate B Frozen-Pose `360°` Model Turntable & `2560×1440` Macro Proof (`1080p60`, `0.000 mm` Drift)

![Hard Gate B Assembled 2×2 Quad-View 360° Frozen-Pose Turntable 1080p60 Video — Multi-Shell Sun-Mane Royal Lion](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_b_mount_lion_assembled_quad_1080p60.mp4)

````carousel
![2560×1440 2×2 Worst-Clearance Macro Diagnostic Sheet (Pristine Uncut Cheek Sculpt, Exact X=0 Front Symmetry, >= +9 cm Shoulder Breastplate Clearance & 5-Flame Roasted-Mahogany Brisket, Clothed Rider + 0.492 m Catenary Reins)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_c_mount_lion_min_clearance_macro.png)
<!-- slide -->
![Hard Gate B Assembled 2×2 Quad-View Turntable — 16-Frame Filmstrip (F000–F179)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_b_mount_lion_assembled_quad_1080p60_filmstrip_16f.png)
<!-- slide -->
![Refreshed Royal Stables 4× MSAA Portrait Card (mount_lion.png)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_c_mount_lion_card.png)
````

---

## 3. Refreshed 3-Phase Jump & Landing + `26.5 m/s` High-Wind & Royal Storm Gusts (`1080p60`, `4× MSAA`)

### 3.1 3-Phase Feline Jump & Landing Multi-Shell Fur Inertia (`180` Frames / `3.0 s` @ `60 FPS`)
![3-Phase Feline Jump & Landing Fur Inertia 2×2 Quad-View 1080p60 Video — Multi-Shell Sun-Mane Royal Lion](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_c_mount_lion_jump_and_landing_quad_1080p60.mp4)

![3-Phase Feline Jump & Landing 16-Frame Uniform Filmstrip (F000–F179)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_c_mount_lion_jump_and_landing_quad_1080p60_filmstrip_16f.png)

### 3.2 Progressive High-Wind, Crosswind Plume Parting & `26.5 m/s` Royal Storm Gusts (`180` Frames / `3.0 s` @ `60 FPS`)
![Progressive High-Wind & 26.5 m/s Royal Storm Gusts 2×2 Quad-View 1080p60 Video — Multi-Shell Sun-Mane Royal Lion](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_c_mount_lion_high_wind_and_gusts_quad_1080p60.mp4)

![Progressive High-Wind & Royal Storm Gusts 16-Frame Uniform Filmstrip (F000–F179)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_c_mount_lion_high_wind_and_gusts_quad_1080p60_filmstrip_16f.png)

---

## 4. Refreshed Signature Royal Rear & `+38°` Roar (`anim_signature`), Two-Beat Trot (`anim_move_slow`) & Planted-Paw Idle (`anim_idle`)

![Signature Royal Rear & +38° Roar (anim_signature) — 2×2 Quad-View 1080p60 Video](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_c_mount_lion_anim_signature_quad_1080p60.mp4)

![Feline Diagonal Trot (anim_move_slow) — 2×2 Quad-View 1080p60 Video](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_c_mount_lion_anim_move_slow_quad_1080p60.mp4)

![Planted-Paw Regal Idle (anim_idle, <= 1.0 mm Ground Lock, 0 Elevator Bounce) — 2×2 Quad-View 1080p60 Video](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_c_mount_lion_anim_idle_quad_1080p60.mp4)

````carousel
![Signature Royal Rear & Roar — 16-Frame Filmstrip (F000–F119)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_c_mount_lion_anim_signature_quad_1080p60_filmstrip_16f.png)
<!-- slide -->
![Feline Diagonal Trot — 16-Frame Filmstrip (F000–F119)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_c_mount_lion_anim_move_slow_quad_1080p60_filmstrip_16f.png)
<!-- slide -->
![Planted-Paw Regal Idle — 16-Frame Filmstrip (F000–F119)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_c_mount_lion_anim_idle_quad_1080p60_filmstrip_16f.png)
<!-- slide -->
![Approved Gate A Biomechanical Gait & Wind Reference — Sheet A5](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_a_sheet5_6frame_gait_wingbeat_cycles_1798107767416.jpg)
````

---

## 5. Automated Validation & Independent Combined Gate B + Gate C (Rev 6) Audit Scorecard

| Gate / Audit Pillar | Result / Score | Key Verified Metrics |
| :--- | :---: | :--- |
| `headless_mount_audit.gd -- --v6-strict --filter=mount_lion` | **PASS (`0` findings)** | `8,790 / 9,000` tris (`lod1 = 4,412 <= 4,500`), `84 / 84` bones, `22 <= 28` active fur joints, `4/4` `60 Hz` clips, `0` NaNs, `G1–G33` all green |
| `verify_shaders.gd` & `headless_m1_verify.gd` | **PASS (`0` errors)** | `15/15` Forward+ shaders clean (`62/62` exact base-vs-outline fur/clump vertex parity); `42` Princess hair modules (`3,150` combos) `0.00000 mm` calm drift |
| `bench8` (8 V6 Mounts + 8 Clothed Riders @ `1080p 4× MSAA`) | **PASS (`2.54 ms` avg)** | `p95 = 2.69 ms`, `max = 2.77 ms` (`6.5×` faster than `16.60 ms` 60 FPS frame budget) |
| `Sprint Technical Review` (`sprint-reviewer`) | **`PASS (APPROVED)`** | `62/62` exact base-vs-outline shader parity, `0` untyped GDScript symbols, `Skin.duplicate()` verified, `0.000 mm` turntable freeze verified |
| **Gate B — 1.** Silhouette & Sheet A3 Rev 2 Fidelity | **`9.4 / 10`** | `2.15×` face-width golden collar, `6`-plume sunburst crown rim, `4`-plume trailing collar rim, `5`-flame dark roasted-mahogany brisket V-apron |
| **Gate B — 2.** Uncut Base + 15-Plume Craft & Zero Seams | **`9.4 / 10`** | `0` cheek stitch seams, `0` mid-cheek diamond facets, `0` horizontal winglets, `0.000 mm` `X = 0` bilateral symmetry |
| **Gate B — 3.** Watertightness & Static Clearances | **`9.7 / 10`** | `100%` open C-cradle ears, clean browband arch, `>= +9 cm` diagonal shoulder breastplate clearance, `0` exact BVH tack overlaps |
| **Gate B — 4.** Frozen-Pose `360°` Turntable Lock | **`10.0 / 10`** | `0.000 mm` vertical drift across `180` frames @ `1080p60 4× MSAA` |
| **Gate C — 1.** Biomechanical Gaits & Idle Ground Lock | **`9.6 / 10`** | `<= 1.0 mm` 4-paw `Idle` lock (`0` elevator bounce), rotary `Gallop` neck/head drive (`0` moonwalk), `+38°` `Signature` roar |
| **Gate C — 2.** Multi-Shell Plume Separation (Gallop & Jump) | **`9.5 / 10`** | Asynchronous per-plume radial peel, crown parting, trailing collar flutter & `5`-flame mahogany brisket whip across gallop bounds & jump apex |
| **Gate C — 3.** High-Wind Gusts & `1:1` Rider Wind Parity | **`9.5 / 10`** | Asynchronous plume streaming & parting (`0` seam tears, `0` bald cavities, `0` outline detach) + `1:1` Princess hair/skirt parity up to `26.5 m/s` |
| **Gate C — 4.** Dynamic Zero-Clipping & Live Catenary Reins | **`9.6 / 10`** | `100%` open ears, `0` diagonal golden breastplate, saddle-pommel, girth, foreleg, `0.492 m` rein, skirt, or boot intersections across all clips |
