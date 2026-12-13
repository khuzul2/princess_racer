# AGENTS.md — Princess Combat Racer Execution Contract

## 1. Studio Operating Mode & Core Loop
You are an autonomous game-development agent operating inside a Godot 4.6 repository (`Forward+`, built-in Jolt Physics, AgX tonemapping, `godot-vrm`). Every sprint must follow a strict **Plan → Author → Headless Validate → Visual Render Parity Check** loop:
1. Read `implementation-plan.md` for the active Sprint scope and Exit Criteria.
2. Cross-reference `architecture.md`, `game-design.md`, `storyboard.md`, and `docs/AI_AGENT_ASSET_GUIDE.md`.
3. Verify all edits via headless Godot CLI (`godot --headless --quit` / headless test harnesses) and Blender CLI (`blender --background --python ...`) before marking any sprint task complete.

---

## 2. Canonical Repository Layout
All code, shaders, tools, and assets MUST live in the exact directories below. **Do not create parallel directories** (e.g., never create `res://systems/`; all autoload singletons live in `res://scripts/autoloads/`).

```text
res://
├── project.godot
├── addons/
│   └── vrm/                                  # godot-vrm (VRM 1.0 support)
├── assets/
│   ├── characters/
│   │   ├── princess_base/
│   │   │   ├── raw_seed/                     # Open-licensed VRM 1.0 / CC0 anime base seed (.vrm / .blend)
│   │   │   ├── base_princess_cage.blend      # Frozen master authoring cage generated in Sprint 0.1
│   │   │   ├── base_princess.glb             # Canonical ~14k–16k quad, 99-bone, 19-BlendShape rig
│   │   │   └── masks/                        # Canonical UV masks baked in Sprint 0.2
│   │   │       ├── tex_face_sdf.png          # Face Shadow Signed Distance Field map (linear)
│   │   │       ├── tex_face_makeup_rgba.png  # R: Blush, G: Eyeshadow/Lash, B: Lip, A: Freckles/Mole
│   │   │       └── tex_body_zones_mask.png   # 7-zone quantized body occlusion ID map (nearest/linear)
│   │   ├── hair/                             # 3-slot modular hair (.glb + .tres)
│   │   └── garments/                         # Fitted outfits & armor (.glb + .tres)
│   ├── mounts/
│   │   └── mount_base/                       # Canonical quadruped rig & tack sockets
│   ├── weapons/
│   ├── rivals_and_princes/
│   ├── mobs_and_obstacles/
│   └── tracks/
├── data/                                     # .tres Resource definitions (WardrobeItem, MountStats, etc.)
├── scenes/
│   ├── ui/
│   ├── entities/
│   ├── hub/
│   └── tracks/
├── scripts/
│   ├── autoloads/                            # ALL Autoload singletons live here
│   │   ├── graphics_manager.gd
│   │   ├── save_manager.gd
│   │   ├── race_director.gd
│   │   └── wardrobe_db.gd
│   ├── character/
│   ├── racing/
│   ├── combat/
│   └── ui/
├── shaders/
│   ├── anime_toon_uber.gdshader              # Master Anime Toon Uber-Shader
│   └── anime_eye_brow_stencil.gdshader       # Transparent stencil-read brow/lash pass
└── tools/
    ├── anime_import_postprocess.gd           # EditorScenePostImport pipeline script
    ├── headless_fit_test.gd                  # Headless morph + animation clip & NaN validator
    ├── headless_uv_mask_audit.gd             # Verifies UV mask coverage, linearity & channel packing
    └── blender_mcp/                          # Deterministic Blender Python pipeline scripts ONLY
        ├── bootstrap_canonical_princess.py   # Sprint 0.1: VRM/CC0 seed -> 99-bone + 19-morph base_princess.glb
        ├── bake_canonical_uv_masks.py        # Sprint 0.2: Bakes SDF, RGBA Makeup & 7-Zone Body UV masks
        ├── clean_and_decimate.py             # Topology cleanup, decimation & UV island packing
        ├── fit_garment_to_princess.py        # Surface-deform + weight transfer + cloth cage binding
        ├── rig_accessory_chain.py            # Deterministic bone-chain generator for hair/plumes/tack
        └── bake_socket_transforms.py         # Grip/holster/saddle attachment transform baker
```

---

## 3. Hard Guardrails (Non-Negotiable)
1. **Engine & Physics Lock:** Godot 4.6, `Forward+` renderer, built-in **Jolt Physics 3D**, and **AgX** tonemapper with crisp anime contrast LUT/curve. Never fall back to GodotPhysics3D or Compatibility renderer.
2. **16.6 ms Frame Budget (60 FPS Lock with 8 Active Racers):** Every racer entity must stay within triangle, bone, draw-call, and physics-capsule budgets defined in `architecture.md`.
3. **Shader & Palette Discipline:** Use `res://shaders/anime_toon_uber.gdshader` across characters, garments, mounts, and props. Recoloring is strictly driven by 3-channel shader palette uniforms and packed masks — **never** duplicate textures or run ad-hoc texture-recolor Blender scripts.
4. **Frozen Master Skeleton Invariant:** Once `base_princess.glb` passes **Milestone 0 (`Sprint 0.1`)**, its 99-bone hierarchy (`55 VRM 1.0 humanoid bones + 44 Canonical Cloth Cage bones`), bone rest axes, and UV0 layout are **FROZEN**. No downstream garment, hair module, or animation sprint may rename, reparent, or alter rest poses on those 99 bones.
5. **Instance-Local `Skin` Duplication:** Before mutating bind poses for height scaling (`1.48 m – 1.78 m`), scripts MUST call `mesh_instance.skin = mesh_instance.skin.duplicate()` so 8-racer scenes never corrupt shared `Skin` resources.
6. **Hair Height & Cranium Seam Invariant:** Hair modules attach to the `Head` bone (`HairRoot`) and inherit height translation automatically — **never** apply `Height_Short` / `Height_Tall` BlendShapes to hair meshes. All `Face_*` BlendShapes must freeze vertices above the temple/cranium seam (`weight = 0.0`) so `Hair_Scalp` caps never clip.
7. **Canonical Rig Sourcing & Bootstrap Rule (Amended):**
   * **Prohibited:** Generating `base_princess.glb` or `mount_base.glb` via text/image-to-3D generative meshes (`Tripo MCP`) or freehand LLM vertex-by-vertex modeling. Generative 3D meshes lack quad animation loops, separated eye/mouth geometry, and clean UV islands.
   * **Authorized Agentic Bootstrap (`Milestone 0`):** AI agents ARE authorized to build `base_princess.glb` and its canonical UV masks in **Milestone 0** exclusively by running the deterministic Blender pipeline (`tools/blender_mcp/bootstrap_canonical_princess.py` and `tools/blender_mcp/bake_canonical_uv_masks.py`) on a clean, open-licensed VRM 1.0 / CC0 anime humanoid seed mesh (`assets/characters/princess_base/raw_seed/seed_vroid_v1.vrm` or headless VRoid/MakeHuman-anime CC0 template) and verifying output against `docs/reference_art/01_characters_and_outfits/` via headless multi-angle renders.
8. **Deterministic Blender MCP Script Allowlist:** Agents invoking Blender (`blender --background` or Blender MCP) are restricted to the 6 deterministic, version-controlled scripts in `tools/blender_mcp/`. Ad-hoc interactive modeling or untracked one-off mesh mutations are forbidden.

---

## 4. Registered Autoload Singletons (`project.godot`)
* `GraphicsManager` → `res://scripts/autoloads/graphics_manager.gd`
* `SaveManager` → `res://scripts/autoloads/save_manager.gd`
* `WardrobeDB` → `res://scripts/autoloads/wardrobe_db.gd`
* `RaceDirector` → `res://scripts/autoloads/race_director.gd`

## 5. Coding & Signal Conventions
* Static typing is mandatory across all GDScript (`var speed: float = 0.0`, `func apply_hit(dmg: float) -> void:`).
* Prefer typed signals (`signal appearance_changed(profile: Dictionary)`) and `.tres` data resources over hardcoded dictionaries.
* Every new `.gdshader`, `.glb`, and `.tres` asset must pass headless import without warnings or shader compilation errors.