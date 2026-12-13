# AGENTS.md — Royal Dash (Antigravity Execution Guide)

This repository contains the complete design, technical architecture, track storyboards, implementation roadmap, and asset pipeline for **Royal Dash**, a cute anime arcade combat-racer built in **Godot 4.6**.

Read this file first before planning, writing code, or generating assets.

---

## 1. Documentation Map (Source of Truth)

Always consult these documents before implementing any feature or asset:

1. **`game-design.md`** — Core gameplay loop, dual HP system (Princess HP/Poise & Mount HP), weapons, armor weight classes, mount classes, controls, and accessibility assists.
2. **`architecture.md`** — Godot 4.6 tech stack (Forward+, Jolt Physics, `SpringBoneSimulator3D`, `IKModifier3D`, Stencil Buffer), Master Anime Toon Uber-Shader, Canonical Base Princess & Height bone-rest system, 3-slot modular hair physics, Master Fit-Cage pipeline, `RacerEntity` scene tree, and **60 FPS Midrange GPU** budgets (Low/Mid/High presets).
3. **`storyboard.md`** — Visual tone, game feel ("juice"), Royal Hub flows, 3-Act track blueprints, and Rival Princess personalities.
4. **`implementation-plan.md`** — 4-Wave / 11-Milestone roadmap broken into concrete sprints with explicit **Exit Criteria**.
5. **`docs/AI_AGENT_ASSET_GUIDE.md`** — Mandatory rules for sourcing pre-made assets vs. running `Image Gen → Tripo MCP → Blender MCP`, quad budgets, `fit_garment_to_princess.py`, naming conventions (`Spring_`, `-col`), `.tres` registration, and the headless fit-test gate.

---

## 2. Hard Engineering & Design Guardrails (Never Violate)

1. **Engine & Physics:** Target **Godot 4.6** with **Forward+** and **Jolt Physics**. Write strictly typed **GDScript** (`var speed: float = 0.0`, typed arrays, typed signals).
2. **No 3D Gaussian Splatting (3DGS):** All playable environments must use polygonal spline roads (`Path3D`), modular stylized meshes, `MultiMeshInstance3D` foliage, and Tripo hero landmarks.
3. **Locked 60 FPS Midrange Target:** Enforce the 16.6 ms Mid-preset frame budget (Hero Princess + Mount ≤ 40k tris LOD0; Mobs ≤ 8k tris LOD0; full `SpringBoneSimulator3D` culled beyond 25 m). Always wire new visual/physics systems to `GraphicsManager.quality_changed`.
4. **Single Canonical Princess Mesh & Unscaled Bones:** Never create separate base body meshes per body type, and never scale `Skeleton3D` or bones for Height (breaks `SpringBoneSimulator3D`). Use BlendShapes + bone-rest translation offsets + `Skin.set_bind_pose()` recalculation.
5. **Stats vs. Visuals Decoupling (Transmog):** Never couple stat calculations directly to active mesh nodes. `LoadoutComponent` must maintain separate `equipped_stat_item` and `equipped_visual_item` dictionaries.
6. **Data-Driven Content:** Weapons, Armors, Mounts, Tack, Princes, and Tracks must be defined as `.tres` `Resource` files—never hardcoded into gameplay scripts.
7. **Asset Pipeline Discipline:**
   * Never use Tripo MCP to generate the canonical base Princess body or base quadruped mount locomotion rigs.
   * Always run `fit_garment_to_princess.py` (Blender MCP) against `assets/templates/princess_fit_cage.blend` on any new skinned dress/top so it inherits all canonical body/height Shape Keys and 8-panel split-skirt weights.
   * Never transfer body Shape Keys onto rigid props (tiaras, brooches, pauldrons); use `BoneAttachment3D` sockets + slider-driven Anchor Offset Vectors.
   * Only use Blender MCP via the deterministic batch scripts in `tools/blender_mcp/`.
8. **Reference Artwork:** Match the color palette, proportions, and anime cel-shaded style established in `docs/reference_art/`.

---

## 3. Milestone-Driven Execution Workflow

Work strictly **one Sprint at a time** in the order defined in `implementation-plan.md` (starting at **Milestone 1, Sprint 1.1**):

1. **Plan:** Read the target Sprint's tasks and Exit Criteria in `implementation-plan.md`, plus the relevant sections of `architecture.md` and `game-design.md`.
2. **Scaffold & Implement:**
   * Follow the repository layout:
     * `res://scenes/` (UI, Hub, Racers, Tracks, Tools)
     * `res://scripts/` (Autoloads, Components, Resources, Controllers)
     * `res://shaders/` (Master Anime Toon Uber-Shader & VFX shaders)
     * `res://data/` (`.tres` registries for items, mounts, princes, tracks)
     * `res://assets/` (imported `.glb` / `.vrm` / templates / textures / audio)
     * `res://tools/` (`anime_import_postprocess.gd` & `blender_mcp/` scripts)
     * `res://tests/` (`verify_garment_fit.tscn` & headless validation scripts)
3. **Verify Before Advancing:**
   * Run Godot headless syntax/import validation (`godot --headless --quit` or scene validation scripts) and confirm zero parser errors, zero missing `ext_resource` paths, and zero broken signals.
   * For Milestone 2+ clothing/accessory assets, run `tests/verify_garment_fit.tscn` and inspect `tests/output/<asset_id>_fitcheck.png`.
   * Confirm all Sprint Exit Criteria are met before moving to the next Sprint.

---

## 4. Coding & Scene Conventions

* **Naming:** `PascalCase` for nodes, scenes, and classes (`MountPhysicsController`); `snake_case` for files, variables, functions, and signals (`mount_physics_controller.gd`, `on_tumble_triggered`).
* **Node Decoupling:** Call down, signal up. Child components (`HealthComponent`, `CombatController`, `LoadoutComponent`) emit signals; parent entities (`RacerEntity`) or autoloads (`GraphicsManager`, `RaceManager`) coordinate responses.
* **Autoloads:** Keep global singletons minimal: `GraphicsManager`, `SaveManager`, `ItemRegistry`, `AudioManager`, and `NetworkManager` (Milestone 8).
* **Controls & Assists:** Every player input must route through `InputController` so per-player assists (`auto_gallop`, `magic_guardrails`, `smart_drift`, `combat_assist`) work identically in Solo, 2-Player Split-Screen, and Online Multiplayer.