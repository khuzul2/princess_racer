# Workstreams W1 & W2 Complete + Workstream W3 Hard Gate A Reference Review

Workstreams **W1 (Garment Bath Completion, 107 Boutique Card Refresh & Clothed Sculpt Debounce)** and **W2 (Princess Hair `Alt HR2` Unified Rendering, 4 Accent Streak Modes & Rotational/Sliding/8-Racer Physics)** are implemented, headless-verified (`0` errors across M0/M1/M2), and **`APPROVED`** by `sprint-reviewer`.

Per `AGENTS.md` §3 #7 Pillar 1 & Pillar 2 (**`Hard Gate A — NO MODELING BEFORE REFERENCE APPROVAL`**), execution has **stopped prior to any 3D mount fur/mane modeling** (`bootstrap_canonical_mounts.py` and `assets/mounts/**/*.glb` untouched) so you can review and approve the `asset-step-auditor`-verified **Workstream W3 Gate A Reference Package** for **`mount_pony`**, **`mount_alicorn`**, and **`mount_lion`**.

> [!IMPORTANT]
> **Hard Gate A Stop (`W3 — Modular Mount Fur & Manes`):** Zero Tripo MCP or Blender 5.3 mount mesh authoring has been executed. Once you approve the Gate A reference sheets below (and once your parallel mounts base-model thread is ready to yield [bootstrap_canonical_mounts.py](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py)), we will proceed into **Gate B** (modular 3D fur/mane authoring, `G1–G26` headless audits, and 60 FPS `.mp4` turntables).

---

## 1. Workstream W1 — Garment Bath Completion, 107 Boutique Stickers & Clothed Sculpt Debounce

### Key Deliverables
* **`2.2 mm` Physical Rolled Boundary Lips & `40 mm` Patch-Coherent `foldClearance` across All 57 Garments:** Updated [fit_garment_to_princess.py](file:///c:/dev/princess_racer/tools/blender_mcp/fit_garment_to_princess.py) (`add_body_shell` exposed glove cuffs & trouser waistlines, `_add_couture_arm_sleeve` cuffs, `add_shoe_base` Mary-Jane/pump upper collars, and couture sub-grids on `inner_01a`, `inner_03a`, `outer_06a`, and `bottom_01a`), keeping Tier-1 `INNER_TOP` torso/collar rings flush beneath `MID_TOP` cuirasses/jerkins (`480/480` Neutral/Fat_Bust + `63/63` 5-morph RoyalIdle/Cape-over-Skirt pairs = **`0` overlap violations**).
* **Debounced Clothed 3D Body-Handle & 2D Tone Pad Drag (`60 FPS` GPU Lattice Coalescing):** Wired `set_live_sculpt_drag_active(dragging)` across [layered_cloth_physics_modifier.gd](file:///c:/dev/princess_racer/scripts/character/layered_cloth_physics_modifier.gd), [princess_character.gd](file:///c:/dev/princess_racer/scripts/character/princess_character.gd), and [character_creator.gd](file:///c:/dev/princess_racer/scripts/ui/character_creator.gd) so active handle drags skip 60 Hz Vulkan `RenderingDevice` lattice rebuild stalls and snap cleanly on pointer release.
* **107 `4× MSAA` `256×256` RGBA Boutique Anime Sticker Cards Re-Baked:** Synchronized [manifest_skinned_garments.json](file:///c:/dev/princess_racer/data/garments/manifest_skinned_garments.json) and re-baked all 107 `.tres` resources and boutique cards via [generate_wardrobe_resources.gd](file:///c:/dev/princess_racer/tools/generate_wardrobe_resources.gd).

![W1 Forward+ Parity Sheet — Rolled Couture Lips, Clothed 3D Sculpt Debounce & 107 Re-Baked Boutique Sticker Cards](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w1_garment_bath_and_cards_parity.png)

---

## 2. Workstream W2 — Princess Hair `Alt HR2` Unified Shaders, Streak Modes & Rotational Physics

### Key Deliverables
* **`Alt HR2` 1:1 Bangs / Scalp / Back Shader Parity:** Unified [anime_hair_bangs_stencil.gdshader](file:///c:/dev/princess_racer/shaders/anime_hair_bangs_stencil.gdshader) pixel-for-pixel with [anime_toon_uber.gdshader](file:///c:/dev/princess_racer/shaders/anime_toon_uber.gdshader) across `ambient_light_disabled`, `hat_crown_compress`, all 5 `g_anime_shader_style` layers, and `theatrical_twilight_mode` while preserving Forward+ `stencil_mode write, compare_always, 1;`.
* **Head-Space Crown Angel-Ring + `m_ridge_10` Jewel Flecks & 4 Accent Streak Modes:** Replaced duplicate per-strand `UV.y` highlight bands with a unified `HairRoot` head-space crown halo broken into sculpted `m_ridge_10` flecks, and wired `hair_accent_mode` (`0=Off`, `1=Ombre Tips`, `2=Peekaboo` under-layer DSU islands, `3=Side Locks` head-local temple/cheek framing) across [princess_profile.gd](file:///c:/dev/princess_racer/scripts/character/princess_profile.gd), [hair_rig_helper.gd](file:///c:/dev/princess_racer/scripts/character/hair_rig_helper.gd), and `Royal Persona -> Hair & Makeup` (`Style 1: Refined Royal Glass` 4-pill selector with circular gamepad focus).
* **Turntable Rotational Whip, Clavicle-Shoulder Sliding & 8-Racer `LOD0`:** Upgraded [anime_hair_physics_modifier.gd](file:///c:/dev/princess_racer/scripts/character/anime_hair_physics_modifier.gd) and [aerodynamic_physics_controller.gd](file:///c:/dev/princess_racer/scripts/character/aerodynamic_physics_controller.gd) with `Head` quaternion angular-velocity/Euler/centrifugal whip, live morph-adaptive clavicle-shoulder capsules + midpoint chord probes + `88%` normal-impact damping + `0.045` neighbor-chain cohesion, and zero-allocation 8-racer `LOD0` selection (`LOD0_MAX_ACTIVE_CHARACTERS = 8`, `LOD0_HERO_DIST_M = 18.0`, preserving `0.00000 mm` calm idle lock).

![W2 Forward+ Parity Sheet — Alt HR2 Crown Flecks, 4 Accent Streak Modes, Turntable Spin Whip & Refined Royal Glass UI](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w2_hair_hr2_and_physics_parity.png)

### W1 & W2 Validation & Independent Review Summary
| Validator / Audit Gate | Result | Key Metrics |
| :--- | :---: | :--- |
| `verify_shaders.gd` (Vulkan 1.4 Forward+) | **PASS (`0`)** | `11/11` spatial/stencil/stage shaders compiled & rendered cleanly |
| `headless_fit_test.gd` & `headless_uv_mask_audit.gd` | **PASS (`0`)** | Frozen `base_princess.glb` SHA-256 `C310044C27F52B62...`, `99/99` bones, `42/42` morphs, `12/12` UV masks |
| `headless_m1_verify.gd` | **PASS (`0`)** | `42` hair modules, `3,150` combos (`<= 18/28` joints), `0.00000 mm` calm drift, `0` skull pen, `100%` JSON round-trip |
| `headless_m2_verify.gd` | **PASS (`0`)** | `107/107` items, `57×6` morphs, `480/480 + 63/63` inter-layer pairs = **`0` violations**, `72` unique 8-racer `Skin`s |
| Independent `sprint-reviewer` (`pro`) | **APPROVED** | Static typing `0` untyped hits, zero-alloc `LOD0` cache, 1:1 5-style stencil parity, 4-state `Style 1` focus chain |

---

## 3. Workstream W3 — Hard Gate A Reference Package (`mount_pony`, `mount_alicorn`, `mount_lion`)

All references below are anchored on your selected **`Alt FM2` (Layered Royal Atelier Locks & Shingled Tufts + Silk Sheen & Colored Outlines)** direction and the full cited real-world anatomical & locomotion dossier ([w3_gate_a_real_world_biomechanics_dossier.md](file:///C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_a_real_world_biomechanics_dossier.md) — Muybridge 1887, Hildebrand 1959/1965, Biewener 1998, Tobalske 2007 / Dial 1992, West & Packer 2002, Hudson 2012).

### 3.1 Sheet A1 (`mount_pony`) — Orthographic Turnaround & 5-Module Exploded Separation
Replaces old V5 rigid bell-cone ankle fetlocks, muddy gray `Mount_FurCollar`, and Voronoi-faceted `DrapedTripoMane` with 5 clean `Alt FM2` modules over the watertight `X = 0` Pony body: **(A)** center-parted `Forelock`, **(B)** 6-lock `Scalloped Neck Crest Mane` (`G24: +20 mm` pommel gap), **(C)** `2-Tier Shingled Chest Ruff` routed strictly **above** the rose-gold heart breastplate (`0` strap or foreleg-swing overlap), **(D)** `4×` backward-swept pastern `Feathered Fetlock Tufts` (`Y > 0`), and **(E)** 3-chain `S-Plume Tail`.

````carousel
![Sheet A1 (Rev 2) — Royal Pony (mount_pony) Alt FM2 Modular Fur & Mane Turnaround](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_a_sheet1_pony_turnaround_v2_rev_1798107541129.jpg)
<!-- slide -->
![Baseline In-Engine Snapshot — mount_pony with Old V5 Fur Collar & Bell-Cone Fetlocks](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/baseline_mount_pony_old_fur.png)
````

### 3.2 Sheet A2 (`mount_alicorn`) — High Scapular Wing-Boss & 4-Module Aurora Mane Separation
Anchors the welded exterior `Scapular Wing-Boss` high on the dorsolateral thoracic withers (`G23` safe) so folded and flapping wings leave the sapphire-and-gold saddle, flap, heart-girth, and stirrups **100% unobstructed (`G24`)**, paired with 4 detachable `Alt FM2` aurora silk modules: **(A)** `Horn-Parted Twin-Ribbon Forelock` clearing the bridle browband, **(B)** `Wing-Safe Layered Aurora Neck Crest Mane` terminating anterior to the wing-boss, **(C)** `4×` dainty backward-swept `Fetlock Tufts`, and **(D)** `Multi-Lock Aurora Tail Plume`.

````carousel
![Sheet A2 (Rev 2) — Astral Alicorn (mount_alicorn) Alt FM2 Modular Mane, Tail & Fetlocks Turnaround](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_a_sheet2_alicorn_turnaround_v2_1798107218690.jpg)
<!-- slide -->
![Baseline In-Engine Snapshot — mount_alicorn with Placeholder Un-Outlined Mane](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/baseline_mount_alicorn_placeholder_mane.png)
````

### 3.3 Sheet A3 (`mount_lion`) — 3-Tier 360° Solar Mane, `G26` TMJ Throat Pocket & Tail Tuft
Replaces the 891-tri placeholder shell on the bare `mount_lion` body with 4 `Alt FM2` golden-amber-to-mahogany fur modules: **(A)** `Tier 1 Sunburst Crown Crest` parting around the ears & supraorbital brow, **(B)** `Tier 2 Full 360° Wide Flared Cheek-to-Shoulder Mantle Collar` carving a recessed submandibular throat pocket for a `65°` TMJ roar gape (`G26`) and terminating `+20 mm` forward of the saddle pommel (`G24`), **(C)** `Tier 3 Narrow Sternal Brisket Fur Ruff` strictly medial/forward of the 60-frame swept foreleg envelope (`G24`), and **(D)** `3-Lock Sculpted Flame Tail Tuft`.

````carousel
![Sheet A3 (Rev 2) — Sun-Mane Royal Lion (mount_lion) Alt FM2 Modular 3-Tier 360° Mane & Tail Tuft Turnaround](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_a_sheet3_lion_turnaround_v2_edit2_1798107449159.jpg)
<!-- slide -->
![Baseline In-Engine Snapshot — mount_lion with Blocky Placeholder Mane](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/baseline_mount_lion_placeholder_mane.png)
````

### 3.4 Sheets A4 & A5 — Headwind Clearance Matrix & 6-Frame Sequential `G19` Gait / Wingbeat Filmstrip
* **Sheet A4 (Rev 2):** `3×4` aerodynamic headwind (`←` opposing `→` travel), 2-beat diagonal trot, power downstroke (upward primary-rachis flex), **flexed-wrist supinated/slotted recovery upstroke** (zero stiff plank wings), high-dorsal delta dive tuck, and `65°` roar jaw clearance matrix.
* **Sheet A5:** Consecutive **`F1 → F6` 6-frame sequential filmstrip** proving ground-stance backward sweep (`d(fwd)/dt < 0`) $\rightarrow$ elastic fetlock recoil $\rightarrow$ aerial forward swing (`d(fwd)/dt > 0`), avian wrist-fold $\rightarrow$ venetian-blind slotted upstroke, and felid rotary gallop spine flexion/extension with root-to-tip Karman S-wave phase lag.

````carousel
![Sheet A5 — 6-Frame Sequential Gait & Wingbeat Phase-Lag Filmstrip (G19 Forward Kinematics)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_a_sheet5_6frame_gait_wingbeat_cycles_1798107767416.jpg)
<!-- slide -->
![Sheet A4 (Rev 2) — 3x4 Aerodynamic Headwind, Wingstroke & Gait Mane/Fur Clearance Keyframes](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_a_sheet4_locomotion_wind_keyframes_v2_1798107641778.jpg)
````

### 3.5 Independent `asset-step-auditor` Gate A Scorecard (`APPROVED_FOR_HUMAN_GATE_A`)
| Pillar / Deliverable | R2 Score | Verdict & Engineering Notes for Gate B / C |
| :--- | :---: | :--- |
| **6 Mandatory Pillars** | **9.1 – 9.6 / 10** | `Motion_Stability: 9.3` · `Wing_Zero_Clip: 9.1` · `Tack_Foreleg_Zero_Clip: 9.4` · `Head_Jaw_3D: 9.3` · `Eye_Placement: 9.5` · `Symmetry_UV: 9.6` |
| **Biomechanics Dossier + Sheets A1–A3** | **9.5 – 9.8 / 10** | All 13 detached modules (`5` Pony, `4` Alicorn, `4` Lion) cleanly separated over watertight `X = 0` bare bodies + intact conformal tack |
| **Sheets A4 (Rev 2) & A5 (`F1–F6` Cycles)** | **8.9 – 9.1 / 10** | *Disclosed non-blocking errata for Blender Gate B/C:* ignore minor AI micro-caption typos & `A4` Alicorn Soar pointer line; follow dossier's exact diagonal trot lock, ventral downstroke sweep past girth, and deep submandibular `G26` Lion throat pocket |

> [!NOTE]
> **Decisions Requested for Human Gate A:**
> 1. Do you approve **Workstreams W1 & W2** as shown in the Forward+ parity sheets above?
> 2. Do you approve the **W3 Hard Gate A Reference Package (`Sheets A1–A5` + Biomechanics Dossier)** for `mount_pony`, `mount_alicorn`, and `mount_lion`, and is your parallel mounts thread ready for us to begin **Gate B** 3D modular fur/mane authoring or should we hold Gate B until you signal?
