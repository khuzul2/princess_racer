# AGENTS.md — Princess Combat Racer Execution Contract

## 1. Studio Operating Mode & Core Loop
You operate inside a multi-agent **Princess Combat Racer** game studio on a **Godot 4.6+ (`4.7-stable` active local CLI)** repository (`Forward+`, built-in Jolt Physics, AgX tonemapping, `godot-vrm`) paired with headless **Blender 5.3** (`C:\Program Files\Blender Foundation\Blender 5.3\blender.exe`).

> **STUDIO NORTH STAR — FIRST-ITERATION AAA QUALITY MANDATE (NON-NEGOTIABLE):**
> This is a high-craft flagship anime game. We aim for **production-grade AAA anime quality right from the 1st iteration** across **3D models, hand-painted/normal-mapped textures, biomechanical animations, cel-shaded materials, environment architecture & foliage, lighting/cinematography, VFX, UI, and overall motion look & feel** — always matching or exceeding `docs/reference_art/` and the `Royal Persona` / `Royal Stables` Creator stage. **"Greybox first, art pass later" workflows, `BoxMesh`/`CylinderMesh`/`SphereMesh` programmer-art stand-ins, flat untextured math-grid surfaces, stiff placeholder animations, and low-craft "v1 drafts" are strictly forbidden across the entire project.**

Every sprint and visual iteration must follow a strict **Research Anime Styles → Propose & Render Visual Alternatives → Human Selection → Author at Production Quality → Headless Validate → Side-by-Side Reference & Creator Visual Parity Audit → Sprint Review** loop:
1. Read `implementation-plan.md` for the active Sprint scope and Exit Criteria.
2. Cross-reference `architecture.md`, `game-design.md`, `storyboard.md`, `docs/UI_STYLE_GUIDE.md`, and `docs/AI_AGENT_ASSET_GUIDE.md` (never read deprecated files in `_archive_v1/`).
3. **Anime Aesthetics Research & Pre-Implementation Visual Alternatives (Core Rule):** Before planning or building **anything that creates or changes visuals** (character features, hairstyles, garments, mounts, shaders, lighting, UI/UX, tracks, or props), the Director MUST:
   * Research authentic Anime / stylized 3D cel-shaded visual conventions first to ensure deep domain understanding.
   * Propose multiple concrete design options and **generate/render visual reference images & side-by-side alternatives** (`image-generator` / Nano-Banana concept sheets and/or engine preview renders) **BEFORE implementing**, so the human can visually compare, pick, and give feedback first.
4. Verify all edits via headless Godot CLI (`godot --headless --quit` / headless test harnesses), Blender CLI (`blender --background --python ...`), and Vulkan Forward+ contact-sheet captures (`res://tools/visual_render_capture.gd`), **auditing every visual output side-by-side against `docs/reference_art/` and the Princess Creator stage (`asset-step-auditor` >= `9.0/10`)** before marking any sprint task complete.

---

## 2. Canonical Repository Layout
All code, shaders, tools, and assets MUST live in the exact directories below. **Do not create parallel directories** (e.g., never create `res://systems/`; all autoload singletons live in `res://scripts/autoloads/`).

```text
res://
├── .agents/                                  # Multi-agent studio plugin, role definitions & skills
├── project.godot
├── addons/
│   ├── vrm/                                  # godot-vrm (VRM 1.0 support)
│   └── Godot-MToon-Shader/                   # Companion dependency required by godot-vrm importer
├── assets/
│   ├── characters/
│   │   ├── princess_base/
│   │   │   ├── raw_seed/                     # Open-licensed VRM 1.0 / CC0 anime base seed (.vrm / .blend)
│   │   │   ├── base_princess_cage.blend      # Frozen master authoring cage generated in Sprint 0.1
│   │   │   ├── base_princess.glb             # Canonical ~14k–16k quad, 99-bone, 42-BlendShape rig
│   │   │   └── masks/                        # 12 canonical linear UV masks & atlases (Sprint 0.2 + M1)
│   │   │       ├── tex_face_sdf.png          # Face Shadow Signed Distance Field map (linear)
│   │   │       ├── tex_face_makeup_rgba.png  # R: Blush, G: Eyeshadow/Lash, B: Lip, A: Freckles/Mole
│   │   │       ├── tex_body_zones_mask.png   # 7-zone quantized body occlusion ID map (nearest/linear)
│   │   │       ├── tex_body_skin_mask.png    # Modesty skin-tint mask (linear)
│   │   │       ├── tex_body_clean_skin.png   # Clean neutral body skin base
│   │   │       ├── tex_iris_mask_rgba.png    # 4-style RGBA jewel-iris mask
│   │   │       ├── tex_brow_styles_rgba.png  # 4-style vector eyebrow mask
│   │   │       ├── tex_face_features_atlas.png # Nose, blush & lash detail atlas
│   │   │       ├── tex_lip_detail_rgba.png   # Gloss & lip contour mask
│   │   │       ├── tex_hair_strand_flow_rgba.png # Hair strand anisotropic flow/sheen mask
│   │   │       ├── tex_under_tops_atlas.png  # 4x2 selectable upper undergarment atlas
│   │   │       └── tex_under_bottoms_atlas.png # 4x2 selectable lower undergarment atlas
│   │   ├── hair/                             # 3-slot modular hair (.glb + .tres, 42 modules)
│   │   ├── garments/                         # 57 concentric-shell skinned garments & shoes (.glb)
│   │   └── accessories/                      # 50 socket-attached hats & royal jewelry (.glb)
│   ├── mounts/
│   │   ├── mount_base/                       # Canonical terrestrial & winged base rigs + tack sockets
│   │   ├── ground/                           # Ground Division variants: Pony, Unicorn, Warhorse, Alicorn
│   │   └── sky/                              # Sky Division variants: Pegasus, Griffin, Wyvern, Dragon
│   ├── weapons/
│   ├── rivals_and_princes/
│   ├── mobs_and_obstacles/
│   └── tracks/
├── data/                                     # .tres Resource definitions (WardrobeItem, MountStats, etc.)
├── docs/
│   ├── AI_AGENT_ASSET_GUIDE.md               # 3D sourcing, Blender & UV mask contracts
│   └── UI_STYLE_GUIDE.md                     # Canonical Refined Royal Glass (Style 1) & Royal Heraldry UI/UX design system
├── scenes/
│   ├── ui/                                   # Screens, painted 9-slice art/ chrome kit, cards/ & fonts/
│   ├── entities/
│   ├── hub/
│   └── tracks/
├── scripts/
│   ├── autoloads/                            # ALL Autoload singletons live here
│   │   ├── graphics_manager.gd
│   │   ├── save_manager.gd
│   │   ├── race_director.gd
│   │   ├── wardrobe_db.gd
│   │   └── wind_manager.gd
│   ├── character/
│   ├── racing/
│   ├── combat/
│   └── ui/
├── shaders/
│   ├── anime_toon_uber.gdshader              # Master Anime Toon Uber-Shader (UV2 palette, SDF, wings, aero)
│   ├── anime_toon_outline.gdshader           # Inverted-hull vertex-color outline next_pass
│   ├── anime_eye_brow_stencil.gdshader       # Transparent stencil-read brow/lash pass
│   ├── anime_hair_bangs_stencil.gdshader     # Opaque hair-bangs stencil-write pass
│   ├── anime_eye_iris.gdshader               # 4-style jewel-iris shader
│   ├── anime_eye_sclera.gdshader             # Anime sclera shading pass
│   ├── anime_eyelash.gdshader                # Stylized eyelash shader
│   ├── anime_screen_crease.gdshader          # Screen-space anime crease overlay
│   ├── anime_stage_floor.gdshader            # 8-World Royal Stage textured floor shader
│   └── anime_stage_water.gdshader            # 8-World reflective water & lantern shader
└── tools/
    ├── anime_import_postprocess.gd           # EditorScenePostImport pipeline script
    ├── generate_wardrobe_resources.gd        # Generates 107 GarmentData .tres & 4x MSAA 3D cards
    ├── headless_fit_test.gd                  # Headless morph + animation clip & NaN validator
    ├── headless_m1_verify.gd                 # Milestone 1 hair/morph/profile/8-racer Vulkan validator
    ├── headless_m2_verify.gd                 # Milestone 2 107-item clipping/spring/JSON/8-racer validator
    ├── headless_mount_audit.gd               # Milestone 3 10-mount skeleton/anim/budget validator
    ├── headless_road_and_path_audit.gd       # Zero-tolerance Road, Bridge & Path QA Gates (R1–R6) + 6-panel ortho/4-heading/aerial diagnostic renderer
    ├── headless_uv_mask_audit.gd             # Verifies 12 canonical UV masks & linear import settings
    ├── render_mount_cards_and_sheets.gd      # Vulkan Forward+ 10-mount portrait & turnaround renderer
    ├── verify_shaders.gd                     # Vulkan Forward+ shader compilation harness
    ├── visual_render_capture.gd              # Self-quitting Vulkan Forward+ contact-sheet renderer
    └── blender_mcp/                          # Deterministic Blender Python pipeline scripts ONLY
        ├── bootstrap_canonical_princess.py   # Sprint 0.1: VRM/CC0 seed -> 99-bone + 42-morph base_princess.glb
        ├── bake_canonical_uv_masks.py        # Sprint 0.2: Bakes 12 canonical linear UV masks & atlases
        ├── bootstrap_canonical_mounts.py     # Sprint 3.1/9.2: CC0 seeds -> 10 canonical Ground & Sky mounts
        ├── clean_and_decimate.py             # Topology cleanup, decimation & UV island packing
        ├── fit_garment_to_princess.py        # 57 concentric-shell skinned garments/shoes + BVH clearance + morph/cage binding
        ├── rig_accessory_chain.py            # Deterministic bone-chain generator for hair/plumes/tack
        └── bake_socket_transforms.py         # Socket attachment transform baker + 50 socket hats & royal accessories
```

---

## 3. Hard Guardrails (Non-Negotiable)
1. **Engine & Physics Lock:** Godot 4.6+ (`4.7-stable` active local toolchain), `Forward+` renderer, built-in **Jolt Physics 3D**, and **AgX** tonemapper with crisp anime contrast LUT/curve. Never fall back to GodotPhysics3D or Compatibility renderer.
2. **16.6 ms Frame Budget (60 FPS Lock with 8 Active Racers):** Every racer entity must stay within triangle, bone, draw-call, and physics-capsule budgets defined in `architecture.md`.
3. **Shader & Palette Discipline:** Use `res://shaders/anime_toon_uber.gdshader` across characters, garments, mounts, and props. Recoloring is strictly driven by 3-channel shader palette uniforms and packed masks — **never** duplicate textures or run ad-hoc texture-recolor Blender scripts.
4. **Frozen Master Skeleton Invariant:** Once `base_princess.glb` passes **Milestone 0 (`Sprint 0.1`)**, its 99-bone hierarchy (`55 VRM 1.0 humanoid bones + 44 Canonical Cloth Cage bones`), bone rest axes, and UV0 layout are **FROZEN**. No downstream garment, hair module, or animation sprint may rename, reparent, or alter rest poses on those 99 bones.
5. **Instance-Local `Skin` Duplication:** Before mutating bind poses for height scaling (`1.48 m – 1.78 m`), scripts MUST call `mesh_instance.skin = mesh_instance.skin.duplicate()` so 8-racer scenes never corrupt shared `Skin` resources.
6. **Hair Height & Cranium Seam Invariant:** Hair modules attach to the `Head` bone (`HairRoot`) and inherit height translation automatically — **never** apply `Height_Short` / `Height_Tall` BlendShapes to hair meshes. All `Face_*` BlendShapes must freeze vertices above the temple/cranium seam (`weight = 0.0`) so `Hair_Scalp` caps never clip.
7. **Canonical Rig Sourcing, Modular Separation & Enforced Hard-Gated Video-Audited 3D Asset/Animation Pipeline (Amended V6):**
   * **Prohibited:**
     - Freehand LLM vertex-by-vertex procedural creature-face sculpting, or severed multi-seed "Franken-mesh" head/body splicing (e.g., chopping an eagle head onto a wolf torso without unified topology).
     - Fusing modular secondary parts (manes, hairstyles, fur collars, saddles/tack) into a creature's `Head/Body` mesh. **Every mount's `Mane` / `Fur Collar` / `Tail Plume` and `Tack` MUST be built as separate clean meshes over a 100% watertight, bilaterally symmetrical (`X = 0`) bare `Head/Body` mesh** (`0` cavities when bare).
     - Keeping raw Tripo fragmented Voronoi triangle-soup UVs or baked studio lighting in albedo textures (causes geometric patchwork triangle shards after decimation/ILM baking). All 3D bodies MUST receive clean seam-unwrapped symmetrical UVs before baking 3D `ILM` / region masks.
     - Independent distance-only `Mount_Tack` skinning that diverges from `Mount_Body` ribcage deformation: girth, breastplate, shabrack pad, and lower saddle skirts MUST receive **barycentric surface-transferred weights** from the underlying `Mount_Body` (`0` torso limb-weight bleed, `0` dynamic girth/underbelly clipping across all animation frames).
   * **Four Non-Negotiable Pipeline Pillars & Strict Stop-Gates (Enforced on EVERY New or Rebuilt Model & Animation):**
     1. **Pillar 1 — Human Review of ALL Reference Materials (`Hard Gate A — NO MODELING BEFORE REFERENCE APPROVAL`):**
        * Gather real-world anatomical & locomotion reference videos/biomechanical breakdowns (footfall sequences, spine flexion, avian downstroke/flexed-wrist upstroke & primary feather flex) AND generate clean **orthographic multiview studio turnaround sheets** (`Front`, `Left Side`, `Back`, `3/4` — bare body separated from modular mane/tack) + **Nano Banana movement/keyframe reference sheets** (`stance → liftoff → swing → touchdown` / `power downstroke → wrist-fold upstroke`).
        * Independent `asset-step-auditor` critiques all gathered/generated references first; then **execution MUST STOP for Human Gate A Review**. **Zero 3D modeling (`Tripo MCP` or `Blender`) is permitted before the human approves the reference package.**
     2. **Pillar 2 — Dedicated Independent Agent Double-Check Against Approved References (`asset-step-auditor`, ZERO Authoring Tools + Mandatory 16-Frame Filmstrips & Worst-Clearance Macros):**
        * Every reference package, every 3D model multi-angle `.mp4` turntable video, and every animation multi-angle `.mp4` video MUST be audited independently by `asset-step-auditor` (`tools: [read_file]` ONLY — zero access to Tripo MCP, Blender, Godot CLI, Nano Banana, shell, or file writes), directly comparing the rendered `.mp4` videos, **mandatory 16-frame uniform filmstrip PNGs (`*_filmstrip_16f.png`)**, and **mandatory worst-clearance macro diagnostic PNGs (`*_min_clearance_macro.png` for underbelly girth-vs-forelegs, folded/flapping wings-vs-barrel, and profile/3-quarter head/mouth/beak/eyes)** against the Gate-A-approved references (`0` aliased/skipped frames!). Any sub-criterion `< 9.0/10` or `> 0` clipping/bounce/anatomy defects forces immediate `REJECTED_ITERATE` before anything reaches the human.
     3. **Pillar 3 — Human Multi-Angle High-Quality `.mp4` Video Review of EVERY Model (`Hard Gate B — NO ANIMATIONS BEFORE MODEL APPROVAL`):**
        * After `tripo_multiview_to_model` / `tripo_remesh_model` and Blender 5.3 refinement (strict `X = 0` bilateral symmetry, clean non-Voronoi UVs, welded exterior scapular wing-boss roots & continuous stitched patagium membranes, flush heart-girth conformal tack routed strictly outside 60-frame 4-limb swept volumes with 100% barycentric body-following weights, distinct 3D keratin eagle beaks, and articulated 3D anime draconic jaws/mouths), every asset MUST first pass **automated zero-tolerance headless gates `G23–G26`** (`G23`: exact Moller-Trumbore 3D triangle-triangle `0`-intersection wing-vs-body/saddle/rider across rest + 60 frames; `G24`: exact 3D triangle-triangle `0`-intersection `Mount_Tack`-vs-torso/ALL-4-limbs/wings/rider across rest + 60 frames — **NEVER** pass `G20` or `G24` by freezing or holding `Pelvis` level; saddle, girth, and breastplate MUST follow body motion in every frame; `G25`: locked Frame-0 camera + frozen-pose turntable `0.000 mm` vertical drift & planted-foot `<= 1.5 mm` `anim_idle` ground lock with `Pelvis` breathing/weight-shift permitted up to `<= 20.0 mm`; `G26`: articulated `Jaw` lower mandible/oral cavity/fangs on Dragon & Wyvern + physically separate 3D hooked keratin beak & supraorbital eyes on Griffin).
        * Render **high-quality deterministic fixed-timestep (`dt = 1/60 s`) `60 FPS` `4× MSAA` Vulkan Forward+ `.mp4` turntable & close-up inspection videos** (camera `pos`/`center`/`fov` locked at Frame 0, pose frozen at `t = 0.0`, accompanied by `_filmstrip_16f.png` & `_min_clearance_macro.png`).
        * After independent `asset-step-auditor` sign-off on both `.mp4` and filmstrip/macro proofs, **execution MUST STOP for Human Gate B Model Video Review**. **Zero animation authoring is permitted before the human approves the 3D model.**
     4. **Pillar 4 — Biomechanical Animation Authoring, Dynamic Ground Gait Motion, Anti-Slide Speed Lock & Human Multi-Angle `.mp4` Video Review (`Hard Gate C`):**
        * Author all animations (`Idle` with IK/counter-flexed planted hooves `<= 1.5 mm` while allowing natural breathing & weight-shift on `Pelvis <= 20.0 mm`, `Trot`/`Hover`, `Gallop`/`Soar`, `Rear`/`Dive`) in Blender 5.3 directly from Gate A's locomotion video & Nano Banana movement references (including 2-D `(u_span, v_chord)` feather-bone flex & flexed-wrist recovery upstrokes on winged mounts).
        * **Ground Mount Dynamic Gait & Anti-Slide Rules (`mount_pony`, `mount_horse`, `mount_unicorn`, `mount_kirin`; `mount_lion` stays as approved and is exempt unless explicitly requested):**
          - **Zero Clipping With Full Body Motion:** Zero clipping (`G20 <= 6.0 mm`, `G24 = 0`) stays mandatory, achieved by making saddle, girth, and breastplate follow the deforming body in every frame — **NEVER** hold `Pelvis` stiff/level to pass `G20`/`G24`.
          - **Full-Body Motion (`Gate G36`):** `anim_move_slow` and `anim_move_fast` MUST actively move `Pelvis`, `Spine`, shoulders (`Scapula`), `Neck`, and `Head`. Gallop targets at a `1.45 m` back height: **`Pelvis`/hips `15–25 cm` vertical excursion** (scaled linearly to each mount's back height: `[15..25] cm × (back_h / 1.45)`) and **trunk pitch tilt `8°–15°`**.
          - **Planted-Hoof Ground Speed & Stride-Based Playback (`Gate G37`):** Planted hooves MUST sweep backward at ground speed. Maximum hoof slide: **`<= 10%`** of ground speed in `anim_move_slow`, **`<= 25%`** at top speed in `anim_move_fast` (**`<= 35%`** for `mount_pony`). For a horse at `19.6 m/s`, this requires ~`1.3 m` planted hoof travel, ~`2.4` strides/s, and ~`20%` (`1/5`) stance duty factor. `MountCharacter.update_motion_visuals` MUST compute playback rate from authored stride length and live ground speed (not from share of top speed).
          - **Rider Suspension & Head Stability (`Gate G38`):** The seated rider MUST absorb the mount's vertical & pitch gait excursion through active hips and knees while keeping her world-space head pitch level within **`<= 5.0°`**.
        * Pass **automated headless kinematic, dynamic body-motion, anti-slide & 60-frame exact triangle-triangle clipping gates (`G19, G21–G25, G36–G38`)** (`d(foot_forward)/dt < 0` during ground stance and `> 0` during aerial swing so backwards moonwalking is mathematically impossible, planted feet `<= 1.5 mm` & `Pelvis <= 20.0 mm` in `Idle`, `0` wing-through-body triangle intersections, and `0` limb/torso/rider-through-tack triangle intersections across all 60 frames of every clip).
        * Render **high-quality fixed-timestep multi-angle `60 FPS` `.mp4` animation videos + 16-frame filmstrips + worst-clearance macros** (`Side Profile`, `Front 3/4`, `Rear 3/4`, `Close-Up Saddle/Girth/Wings`, bare & with clothed rider) for **every animation on every model**, earn independent `asset-step-auditor` sign-off, and **STOP for Human Gate C Animation Video Review** before marking the asset complete.
8. **Deterministic Blender MCP Script Allowlist:** Agents invoking Blender (`blender --background` or Blender MCP) use only deterministic, version-controlled scripts in `tools/blender_mcp/`. Put a new pass in a small file of its own there instead of adding it to a large script. Ad-hoc interactive modeling or untracked one-off mesh mutations are forbidden.
9. **UI/UX Coherence & Unified Configurator Rendering/Lighting Parity Lock (`docs/UI_STYLE_GUIDE.md` — `Style 1: Refined Royal Glass`):** Every menu, title screen (`Main Menu`), configurator (`Royal Persona` and `Royal Stables`), Royal Hub overlay, Championship Cup board, modal, and in-race HUD MUST adhere to `docs/UI_STYLE_GUIDE.md` and `res://scripts/ui/royal_atelier_theme_builder.gd` (**`Style 1 — Refined Royal Glass`**: translucent frosted obsidian-plum glass `GLASS_PANEL_BG = Color(0.10, 0.07, 0.13, 0.86)`, `1 px` champagne-gold hairlines, `3 px` gold-underline sub-tabs, flat circular color dots with `2 px` offset gold active selection rings, emerald glass primary CTAs, heraldic crests/icons in `res://scenes/ui/art/`, `Cinzel-Bold` display titles + sentence-case `Nunito-SemiBold` UI labels, real `4× MSAA` 3D stages/cards, and full 4-state `normal/hover/pressed/focus` gamepad navigation). Heavy stretched parchment chrome and bare untextured default/gray programmer-art `StyleBoxFlat` placeholder menus are forbidden. Furthermore, **`Royal Persona` and `Royal Stables` MUST share the unified `[ ← Back ] + [ Royal Persona | Royal Stables ]` symmetric 3-sub-tab shell (`Persona | Wardrobe | Armory [Soon]` and `Mount | Accessories | Armory [Soon]`), and all rendering techniques, shader lighting styles, Royal World / Atmosphere presets, quiet single-row top-right Stage Bar controls, and the 3-tab right-side `Studio ▾` drawer (`Lighting | Wind & Cloth | Graphics`) MUST ALWAYS match 1:1 from a single shared source of truth (`RoyalStageBackdrop` / `RoyalAtmosphereRig` + `GraphicsManager` + `anime_toon_uber.gdshader`)** — never allow UI styling, lighting presets, wind/cloth presets, or render controls to drift across screens.
10. **First-Iteration AAA Quality Gate & Zero Greybox / Zero Primitive-Placeholder Lock:**
   * **Forbidden Everywhere (Even in Prototypes, Training Grounds, or Early Milestones):**
     - Assembling buildings, stalls, bridges, gates, ramps, trees, dummies, weapons, or props out of raw Godot primitive meshes (`BoxMesh`, `CylinderMesh`, `SphereMesh`, `PrismMesh`) or lollipop sphere canopies.
     - Shipping untextured procedural brick/grid/noise floor math in place of real `2048×2048` hand-painted anime surface/botanical textures + derived linear Normal, Height-blend, and AO/ILM maps.
     - Barren test planes, raw polygon terrain horizon cutoffs, flat single-light wide-FOV un-composed cameras, or stiff placeholder animations.
   * **Mandatory 1st-Iteration Production Bar:**
     - Every 3D environment structure, prop, tree, and obstacle MUST be authored as a real sculpted, UV-unwrapped, TBN-outline-baked (`COLOR.rgb` *Iro-Trace*) `.glb` asset (`Tripo MCP` + headless `Blender 5.3`) rendered through `anime_toon_uber.gdshader` + `anime_toon_outline.gdshader`.
     - Every playable 3D scene MUST match the **Princess Creator / Royal Stables** visual standard from Iteration 1: 3-point warm/fill/rim anime lighting, camera-mounted `anime_screen_crease.gdshader` inner calligraphy, height-blended 2K painted terrain & road splatting, dense multi-species 3D botanical dressing, painted 360° panoramic anime vistas, atmospheric *komorebi* sunbeams & particles, and responsive motion VFX.
     - Both `asset-step-auditor` and `sprint-reviewer` MUST reject (`REJECTED_ITERATE` / `CHANGES_REQUIRED`) any deliverable whose rendered Vulkan Forward+ screenshots fall short of `docs/reference_art/` or the Princess Creator screen before it ever reaches the human.
11. **Automated Road, Bridge, Pasture, Water, Watertight-Prop & Jolt-Collision QA Gates (`R1–R10` — Mandatory on Proving Grounds & All Championship Tracks `G1–G3`, `S1–S3`):**
   * Every spline road, path, bridge, jump ramp, speed arch, aerial pasture, anime water body, and world prop MUST pass `res://tools/headless_road_and_path_audit.gd` (`exit 0`) and its diagnostic contact sheets (`road_and_grass_qa_6panel_diagnostic.png` + `prop_watertight_qa_5panel.png`) before reaching human review:
     - **`Gate R1` (Zero Curb Overflow):** Curbed road meshes MUST terminate strictly at `±half_width` inside the inner face of the stone curb (`0.000 m` exterior verge mesh on curbed segments; `max_curbed_overflow_m <= 0.015 m`, `0` stone pixels outside curbs).
     - **`Gate R2` (Bridge, Ramp & Arch Collinearity):** Across every bridge/arch/ramp corridor (`[-L/2 - 6 m, +L/2 + 6 m]`), road centerline lateral offset vs. structure axis MUST be `<= 0.035 m`, horizontal yaw delta `<= 0.80°`, roadway-to-inner-parapet half-width delta `<= 0.08 m`, and vertical deck handover step `<= 0.025 m`.
     - **`Gate R3` (UV Jacobian, Isotropic Aspect & 360° POM-Free Perspective Invariance):** Curved-UV Parallax Occlusion Mapping is strictly forbidden on anime roads (`pom_depth_scale == 0.0`); world-to-stone-UV Jacobian aspect ratio MUST stay within `[0.92 .. 1.08]` (`1:1` isotropic stone courses) with verified MikkTSpace OpenGL `+Y` normal orientation across all 4 cardinal camera headings and smooth dynamic terrain-color grass dissolve (`[54 .. 140 m]`).
     - **`Gate R4` (Stone Luminance, Mortar Floor & Bridge Masonry Harmony):** Paved village road mean sRGB luminance MUST sit within `[0.72 .. 0.96]` (harmonized with bordering curbs/courtyards), mortar `10th-percentile` sRGB luminance `>= 0.58` (zero black tar trenches), and bridge deck paving MUST match the bridge's own stone masonry palette (`ΔRGB <= 0.06`).
     - **`Gate R5` (Multi-Lane Jolt Physics & Terrain Clearance Sweep):** 7-lane longitudinal Jolt raycast sweep MUST verify `0` terrain grass poke-through onto pavement, `0` floating curb air gaps, and `<= 0.03 m` visual-to-collision surface alignment.
     - **`Gate R6` (6-Panel Orthographic, 4-Compass & Aerial Grass Diagnostic Proof):** Render `road_and_grass_qa_6panel_diagnostic.png` (orthographic top-down bridge/road alignment, forward + reverse/lateral grazing street perspective, bridge stone match close-up, and mid/high-altitude aerial pasture dissolve) for `asset-step-auditor` sign-off (`>= 9.0/10`).
     - **`Gate R7` (Placed-Tree Canopy Mask Zero-Swamp-Blotch Lock & Pasture Clearances):** Dark forest-floor moss/AO on terrain and foliage MUST be driven by a baked world-space mask of actual placed trees (`0` dark canopy blotches across open-pasture probes `> 10.8 m` from trees), with `>= 7.5 m` road centerline clearance on all pasture props.
     - **`Gate R8` (Stylized Anime Water & Shoreline Integrity):** Anime rivers/brooks MUST keep `caustics_strength == 0.0` (`0` polygonal Voronoi giraffe-skin caustic webbing and `0` `SCREEN_TEXTURE` terrain-triangle facets), active shoreline flora/lilies, and `0` dry pasture props submerged below `WATER_SURFACE_Y`.
     - **`Gate R9` (Watertight Seam-Welded 3D Props & Close-Up QA Sheet):** All `.glb` world props MUST undergo native C++ quantization seam-welding (`WELD`) before decimation plus above-base pinhole/branch sealing (`open_edge_ratio <= 0.045..0.055`, bridge deck tucked inside parapets) and render `prop_watertight_qa_5panel.png`.
     - **`Gate R10` (100% Solid Jolt Physics World Prop Collisions & Open Portals):** `TrackKitBuilder.instantiate_glb_prop` MUST attach cached local-space Jolt `StaticBody3D` trimesh/trunk colliders across architectural & interactive props (verified solid via ray probes on fountains, arch pillars, bridge parapets, balustrades, cottages, and tree trunks) while keeping archway portals, bridge roadways, and overhanging tree crowns 100% open.

---

## 4. Registered Autoload Singletons (`project.godot`)
* `GraphicsManager` → `res://scripts/autoloads/graphics_manager.gd`
* `SaveManager` → `res://scripts/autoloads/save_manager.gd`
* `WardrobeDB` → `res://scripts/autoloads/wardrobe_db.gd`
* `RaceDirector` → `res://scripts/autoloads/race_director.gd`
* `WindManager` → `res://scripts/autoloads/wind_manager.gd`

## 5. Coding & Signal Conventions
* Static typing is mandatory across all GDScript (`var speed: float = 0.0`, `func apply_hit(dmg: float) -> void:`).
* Prefer typed signals (`signal appearance_changed(profile: Dictionary)`) and `.tres` data resources over hardcoded dictionaries.
* Every new `.gdshader`, `.glb`, and `.tres` asset must pass headless import without warnings or shader compilation errors.

---

## 6. Project Tracking (mandatory)
**Exception, delegated tasks:** if your prompt starts with `DELEGATED TASK`, Claude called you and does the tracking itself. The rest of this section does not apply. Do not commit, pull, push, switch branches or edit `implementation-plan.md`. Leave your changes uncommitted and end with a report of under 40 lines: files changed, checks run with their exit codes, what you could not test, and open problems.

Before you start a task, run `git pull --no-rebase --no-edit`, so that you build on the newest work on GitHub.

A task is not finished, paused or presented at a human gate until all of this is done:

1. Update `implementation-plan.md`: the status row and date in `"Current Verified State Snapshot"`, and the item's `[ ]` / `[~]` / `[x]` mark. Mark `[x]` only after the check ran and passed, and name the check.
2. Keep resume notes (done, next step, open failures) in the plan itself, not only in your private `brain/` folder. Anything needed to resume must be inside the repository, or the plan must say where it is.
3. Commit only the files of your task, with the plan update in the same commit. Unfinished work at a pause is committed with a `wip:` message. One task, one commit. Never wait to group several tasks.
4. Run `git pull --no-rebase --no-edit`, then `git push`. The pull merges what reached GitHub since your last push, such as work from Claude. If a pull or push fails, stop and tell the user; after a merge conflict, run `git merge --abort` first. Never force-push, rebase or stash, because another thread may have uncommitted work in this folder.
5. End your report with: the commit hash, whether it is pushed, and the plan lines you changed.

---

## 7. Multi-Agent Studio Hierarchy, Token Discipline & Human Taste Gates

### 7.1 Model-Pinned Studio Roster (`/swarm` Orchestration) & Audit Routing
* **Audit Model Rule (Applies to All Reviews & Audits):**
  * **Work built by Antigravity** is audited by **`Gemini Neon X-high`** (`Gemini Neon (XHigh)`).
  * **Work built by Claude** is audited by **`Claude Opus 5.6` at max effort**.
  * **Work that Claude delegated to Neon** is reviewed by **`Gemini Neon X-high`** in a fresh session. Claude then reads the diff and runs the checks itself.
* **Main Director & Coordinator (`Claude Opus` at high effort; see `CLAUDE.md`):** Owns sprint planning, visual reference distillation, task slicing, human taste-gate communication, and milestone coordination. In a conversation that the user starts in Antigravity directly, `Gemini Carbon (High)` has this role.
* **3D Modeling & Graphics (`Claude Opus` at max effort):** Builds models, textures, shaders, animations and effects when Claude directs. `Gemini Neon X-high` is the backup for modeling and animating when Claude's limits run low.
* **Coding & Tech-Art Workhorses (`Neon (Medium)` — `godot-workhorse`, `tech-art-workhorse`):** Execute focused GDScript, shader, UI, and deterministic Blender 5.3 (`tools/blender_mcp/*.py`) authoring + headless CLI validation loops.
* **Independent 3D Asset & Animation Step Auditor (`asset-step-auditor`, ZERO Authoring Tools — `Gemini Neon X-high` for Antigravity work; `Claude Opus 5.6` at max effort for Claude work):** Strictly read-only (`tools: [read_file]` only — zero access to Tripo MCP, Blender, Godot CLI, Nano Banana 3, or file writes). Invoked **after every individual step (`Steps 1–6`)** of the 3D Modeling & Animation Pipeline to judge visual/anatomical/fur/animation quality objectively and drive iterations.
* **Sprint Technical Reviewer (`sprint-reviewer` — `Gemini Neon X-high` for Antigravity work; `Claude Opus 5.6` at max effort for Claude work):** Audits every completed Sprint diff against `AGENTS.md` and `architecture.md` invariants (static typing, `Skin.duplicate()`, Forward+ stencil transparent pass, 99-bone freeze, `< 16.6 ms` 8-racer budget) before a Sprint closes.
* **Independent Milestone Auditor (`milestone-auditor` — `Gemini Neon X-high` for Antigravity work; `Claude Opus 5.6` at max effort for Claude work):** Invoked **strictly once at the end of each Milestone** in cold context to re-run all validators, verify every Exit Criterion, inspect rendered contact sheets against `docs/reference_art/`, and issue an independent `APPROVED | REJECTED` verdict.

### 7.2 Token-Cost Guardrails
1. **Director Context Slicing:** Only the Director (and the Milestone-end Auditor) inspects `docs/reference_art/*.jpg` (~2–3 MB each). Workhorses receive concise `< 80-line` text briefs with exact file targets, uniform names, and numeric budgets.
2. **Archive Exclusion:** `_archive_v1/` is strictly historical; no agent may read files inside `_archive_v1/`.
3. **Compact Handoffs:** Workhorses and reviewers must report in `< 40 lines` (files touched, key metrics, validator exit codes, actionable blockers) rather than pasting raw terminal logs.
4. **On-Demand Swarm Lifecycle:** Spawn only the workers needed for the active wave; keep idle workers asleep (`waiting` on the board = zero token cost) and wake `milestone-auditor` (`Gemini Neon X-high` for Antigravity work; `Claude Opus 5.6` at max effort for Claude work) solely at Milestone completion.

### 7.3 Mandatory Pre-Implementation Visual Alternatives & Human Taste Gates
1. **Standing Visual-First Rule (Every Visual Feature or Change):**
   * **Research First:** Always research authentic Anime / 3D cel-shaded visual styles, topology conventions, and art direction before proposing visual designs or fixes.
   * **Propose & Render Alternatives Before Building:** Never jump straight to implementing a single unreviewed visual choice. For **every** task that affects visuals, generate reference sheets and rendered visual alternatives (`image-generator` / Nano-Banana concept boards and/or prototype engine renders) during planning so the human can pick options and give art-direction feedback **before** workhorses execute implementation.
   * **Verify Visually After Building:** Always render multi-angle / close-up contact sheets of every completed visual change so visual parity against the approved reference is proven.
2. **Milestone Human Taste & Asset Review Gates:** Autonomous execution MUST pause and present rendered multi-angle contact sheets to the user for interactive taste & art-direction review at:
   * **Taste Gate 0 (`Milestone 0` — Base Princess Rig, Proportions & UV Masks):** Present orthographic/3-quarter turnaround renders of `base_princess.glb` across neutral proportions, morph extremes, and cel-shaded Face SDF light sweeps. **Do not freeze the 99-bone Master Skeleton until the human approves the base princess look.**
   * **Taste Gate 1 (`Milestone 1` — Modular Hair & Character Creator Playtest):** Present starter 3-slot modular hair archetypes and deliver the playable 60 FPS Character Creator after sprint review and Milestone 1 audit (per §7.1 audit model rules).
   * **Taste Gate 2 (`Milestone 9` — Sky-Wing Division Flying Mounts):** Present multi-angle `60 FPS` `.mp4` videos and contact sheets of `mount_winged_base.glb` across the core Flying Trio (**Pegasus, Griffin, Wyvern**) and higher-tier **Dragon** showing full wingspan power-downstroke / flexed-wrist recovery upstroke, primary feather flex, wall-clearance inside-wing tuck, high-speed dive fold, and backlit wing membrane/pinion shading before Sky-Cup track integration.
3. **Hard Per-Asset 3-Gate Video Pipeline Lock (`Gate A: References` → `Gate B: 3D Model Videos` → `Gate C: Animation Videos`):**
   * Autonomous multi-step execution from concept straight to finished animated `.glb` without intermediate human approval is **FORBIDDEN**. Agents MUST pause for human approval at **Gate A** (all found & Nano-Banana-generated anatomy + movement reference sheets), **Gate B** (multi-angle `60 FPS` `.mp4` 3D model turntable & close-up videos, after `asset-step-auditor` approval and BEFORE any animation work), and **Gate C** (multi-angle `60 FPS` `.mp4` animation videos for every clip on every model, after kinematic forward-gait validation + `asset-step-auditor` video approval).
