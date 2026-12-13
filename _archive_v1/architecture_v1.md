# Technical Architecture, Graphics & Asset Pipeline

## 1. Core Tech Stack & Principles
| Layer | Choice | Rationale |
| :--- | :--- | :--- |
| **Engine** | **Godot 4.6** | Native Jolt 3D physics default, native `SpringBoneSimulator3D`, revamped `IKModifier3D`, Stencil Buffer, and Shader Baker. |
| **Renderer** | **Forward+** (Desktop/Console) | Crisp anime cel-shading, AgX tonemapping, pre-tonemap Screen Glow, zero shader compilation stutter via Shader Baker. |
| **Physics Engine** | **Jolt Physics** (Built-in) | Rock-solid high-speed swept collisions, deterministic knockbacks for *Road Rash* bashing, zero capsule-snagging on track seams. |
| **Gameplay Logic** | **GDScript** (Strictly Typed) | Fast iteration for state machines, AI, UI, and data registries. |
| **Character Format** | **VRM 1.0 / glTF 2.0** (`godot-vrm`) | Standardized `SkeletonProfileHumanoid` bone naming, MToon shader compatibility, expression blendshapes, and spring-bone metadata. |
| **Data & Persistence** | `.tres` `Resource` registries + JSON saves | Every Weapon, Armor, Mount, Tack item, Prince, and Track is data-driven. Adding content requires zero code changes. |

### Core Architectural Principles
1. **Locked 60 FPS on Midrange GPUs:** Midrange hardware (RTX 3060 / 4060 / RX 6600 XT / M2–M3 Pro) at 1080p @ 60 FPS is the primary development target, with scalable **Low / Mid / High** presets and automatic 2-player split-screen safeguards.
2. **Polygonal Environments Only (No 3D Gaussian Splatting):** 3DGS is explicitly rejected for playable environments due to alpha-blending fill-rate/sorting costs blowing the 16.6 ms budget, soft radiance clashing with sharp anime cel-shading, lack of native collision surfaces for smooth drifting, and incompatibility with dynamic track obstacles. Use spline-extruded roads, modular stylized meshes, `MultiMeshInstance3D` foliage, and Tripo-generated hero landmarks.
3. **Strict Stats vs. Visuals Separation (Transmog by Design):** `LoadoutComponent` holds parallel `equipped_stat_item` and `equipped_visual_item` dictionaries.
4. **Arcade Spline-Assisted Physics:** Use a floating hover-capsule `CharacterBody3D` (Jolt) with raycast ground alignment and a track `Path3D` progress spline (for ranking, Magic Guardrails, AI steering, and respawns). Trigger ragdoll physics *only* on 0-HP Tumbles and slain fodder mobs.

---

## 2. Visual Style & Anime Rendering Architecture
Target a vibrant, modern cel-shaded look (*Umamusume: Pretty Derby* / *Genshin Impact*): bright clean albedos, high-contrast silhouettes, and instant readability at racing speed.

### Master Anime Toon Uber-Shader
All characters, mounts, and props share a small family of **3–4 master uber-shaders** to prevent shader permutation stutter:
* **Stepped Ramp Lighting:** 2-band cel diffuse ramp with warm-shifted shadow tints (purple/magenta/blue rather than muddy gray).
* **Face Shading Fix:** Use **Face Shadow SDF maps** or spherical transferred normals on head meshes so anime faces never receive harsh, jagged nose/cheek shadows while turning.
* **Hair Anisotropic Angel-Ring Highlight:** View-dependent specular band across bangs and flowing strands.
* **Stencil-Buffer Eye/Brow Rendering:** Use Godot's native Stencil Buffer so eyebrows and upper eyelashes render subtly (~30% opacity) *through* front hair bangs.
* **Distance-Scaled Inverted-Hull Outlines:** Backface-culled extruded pass tinted to darkened per-material albedo (never harsh pure black), scaled by camera distance and faded out beyond mid-range.
* **Screen-Space Rim Lighting:** Thin silhouette rim highlights separating all 8 racers from busy siege, cloud, and dungeon backdrops.

---

## 3. Realistic Hair & Dress Physics (3-Layer Hybrid)
True vertex cloth (`SoftBody3D`) explodes at 60 mph on horseback. Achieve smooth, realistic motion via a three-layer hybrid:

1. **Layer 1 — Native Bone-Chain Physics (`SpringBoneSimulator3D`):**
   * **Hair:** 4–8 independent bone chains (bangs with higher stiffness; rear hair/braids with lower stiffness and higher drag).
   * **Horseback Dress Architecture (Zero Saddle Clipping):** Dresses are built in 3 modular zones: (1) Fitted bodice + undershorts/bloomers hard-skinned to torso/thighs; (2) 6–8 split/layered overskirt bone chains draped over the saddle; (3) dedicated ribbon/cape chains.
   * **Mount-to-Dress Colliders:** Attach `SpringBoneCollisionCapsule3D` nodes to the mount's barrel, neck, hindquarters, and rider thighs so skirts physically drape and bounce over the horse.
2. **Layer 2 — Velocity-Clamped Local Space + Procedural Wind:**
   * Run `SpringBoneSimulator3D` in **local space** to prevent high-speed stretching or turn snapping.
   * Inject a scripted directional wind vector driven by `clamp(mount_speed, 0.0, max_wind_cap)` plus dual-frequency sine turbulence so hair and dresses hang naturally in the stables and stream organically at full gallop.
3. **Layer 3 — Vertex-Shader Micro-Flutter:**
   * Lightweight vertex displacement masked by vertex color (`Red` = 0 at roots/waist, 1 at tips/hem) drives high-frequency silk and hair ripples at near-zero CPU cost.

---

## 4. Smooth Animation & Entity Architecture

### Dual-Rig Coupling & `IKModifier3D`
* **Mount (`Skeleton3D`):** `BlendSpace1D` (Trot → Canter → Gallop) synced to ground speed to prevent foot sliding, plus jump, glide, drift-lean, rear/kick, and shoulder-slam clips.
* **Princess (`Skeleton3D`):** Parented to the mount's `Saddle_Socket` (`BoneAttachment3D`). Split `AnimationTree`:
  * *Lower Body:* Synced to mount cadence (`Riding_Bounce`, `Lean`, `Stunt_Stand`, `Tumble`).
  * *Upper Body Mask:* Independent weapon swings, blocks, and casts.
  * *Face Layer:* Additive blendshapes for blinking, speed grins, combat shouts, and hit flinches.
* **Procedural Polish (Godot 4.6 `IKModifier3D`):** `TwoBoneIK` locks off-hand to reins and boots to stirrups across all princess height/body sliders; `LookAtModifier3D` twists the torso toward auto-flanked rivals before swings; mount body pitches to surface normals and banks into drifts.

### `RacerEntity` Scene Composition
```text
RacerEntity (CharacterBody3D — Jolt)
├── InputController (PlayerInput or AIController)
├── MountPhysicsController (Speed, Drift, Jump, Glide, Weight modifiers)
├── CombatController (Auto-Flank targeting, Hitboxes, Parry/Clash, Mount attacks)
├── HealthComponent (Princess HP/Poise, Mount HP, Tumble/Winded states)
├── LoadoutComponent (Stat aggregation + Glamour override + Shader palette uniforms)
├── VisualRigRoot
│   ├── MountRig (Swappable mesh + Tack sockets + SpringBoneCollisionCapsule3D)
│   └── PrincessRig (Mounted to Saddle_Socket; shared Skeleton3D modular slots + SpringBoneSimulator3D)
└── CameraRig (SpringArm3D with dynamic FOV on boost/glide)
```

---

## 5. Asset & Animation Pipeline (`Pre-Made` + `Image → Tripo MCP → Blender MCP`)

### Sourcing Decision Matrix
| Asset Category | Pipeline Tier | Workflow / Source |
| :--- | :--- | :--- |
| **Princess Base, Faces, Core Hair & Base Dresses** | **Pre-Made / Authoring Tool** | **VRoid Studio** (VRM 1.0) + curated Booth.pm anime packs → `godot-vrm`. Clean topology, blendshapes, and spring-bone metadata out of the box. |
| **Mount Rigs & Locomotion** | **Pre-Made Asset** | Purchase 1 stylized quadruped pack (e.g., **Malbers Horse Animset Pro**). Scale proportions for Pony/Warhorse; attach Tripo horns/wings/barding. |
| **Rider & Weapon Animations** | **Pre-Made + Retarget** | Mixamo / ActionForge → Godot `SkeletonProfileHumanoid` retargeting. |
| **Weapons, Tiaras, Hats, Tack, Barding, Landmarks, Obstacles, Pickups** | **`Image → Tripo MCP`** *(Zero Blender)* | Orthographic flat-lit concept image → Tripo `image_to_3d` + `Remove Lighting` + `Smart Mesh` (1.5K–20K quads) → `.glb` straight to Godot. |
| **Track Mobs (Goblins, Slimes, Trolls, Imps)** | **`Image → Tripo MCP → Blender MCP`** *(Light)* | A-pose concept image → Tripo `image_to_3d` + **Tripo Auto-Rig & Animation** → Blender MCP only if scale/origin/LOD cleanup is needed. |
| **Bespoke Rival Dresses / Hair Add-ons (Post-MVP)** | **`Image → Tripo MCP → Blender MCP`** *(Scripted)* | Tripo silhouette + `Smart Segmentation` → Blender MCP script runs automated `Data Transfer` weight transfer and attaches `Spring_01..04` bone chains. |
| **Track Roads, Terrain, Skyboxes & VFX** | **In-Engine / Pre-Made Packs** | Godot `Path3D` extruded roads, **Terrain3D**, `MultiMeshInstance3D` foliage, and pre-made anime VFX/skybox packs. |

### Pipeline Contracts & Automation
* **Image Prompts:** Neutral gray background, flat diffuse lighting (zero baked shadows), crisp anime cel colors, orthographic front-3/4 view (or symmetrical A-pose for mobs).
* **Blender MCP Gatekeeper (Exception-Only Batch Scripts):** Never interactive modeling. Strictly four scripts: `normalize_prop.py` (pivot/scale/`-Z` forward), `generate_lods_and_collider.py` (`-col` hull + 50% LOD), `rig_accessory_chain.py` (auto 4-bone `Spring_` chain), and `atlas_recolor_prep.py`.
* **Godot `EditorScenePostImport` (`res://tools/anime_import_postprocess.gd`):** Automatically swaps imported materials to the Master Anime Toon shader (preserving albedo), binds `Spring_` bones to `SpringBoneSimulator3D`, and configures `_col` shapes.

---

## 6. Performance Budgets & Graphics Settings (Low / Mid / High)

### Hard Frame-Time Budget (16.6 ms Total @ Mid Preset, 1080p)
* **CPU Logic, AI & Jolt Physics:** ≤ 3.5 ms (60 Hz fixed tick).
* **Animation, IK & SpringBones:** ≤ 1.5 ms (full spring-bones + IK only within 25 m of camera; 25–55 m uses vertex-shader flutter only; >55 m static).
* **GPU Shadow Pass:** ≤ 2.0 ms (single directional sun light; small foliage/VFX do not cast shadows).
* **GPU Opaque Pass:** ≤ 4.5 ms (< 600 draw calls; Hero Princess+Mount ≤ 40k tris LOD0; Mobs ≤ 8k tris LOD0; all repeating foliage/props via `MultiMeshInstance3D`).
* **GPU Outlines, VFX & Post-FX:** ≤ 3.0 ms.
* **UI, Audio & Headroom:** ≤ 2.1 ms.

### Graphics Presets (`GraphicsManager` Autoload)
Managed centrally via `res://systems/graphics_manager.gd`, persisted to `user://settings.cfg`, and applied at runtime without restart. Gameplay readability (telegraph decals, HP bars, silhouettes) is never degraded.

| Setting | Low *(Entry / Handheld)* | Mid *(Default — Midrange 60 FPS)* | High *(Upper-Mid / Enthusiast)* |
| :--- | :--- | :--- | :--- |
| **Resolution / Upscaling** | FSR2 Performance/Balanced (67%) | Native 1080p / FSR2 Quality (77% @ 1440p) | Native 100% (1440p / 4K) |
| **Anti-Aliasing** | FXAA only | MSAA 2x + FXAA | MSAA 4x |
| **Directional Shadows** | 1024 px, 2 splits, Hard PCF | 2048 px, 3 splits, Soft Low | 4096 px, 4 splits, Soft Medium |
| **Dynamic Point Lights** | Off (unlit glow only) | Max 4 active near player | Max 12 active |
| **Hair & Dress Physics** | Player only (3-bone chains); rivals shader-flutter | Player + rivals within 25 m (full chains) | All 8 racers within 50 m (full chains) |
| **Anime Outlines** | Player + nearby rivals (< 25 m) | Characters/mobs (< 40 m) + hero props | Characters/mobs (< 65 m) + landmarks |
| **Foliage & Prop Density** | 35% `MultiMesh`, 45 m draw | 75% `MultiMesh`, 90 m draw | 100% `MultiMesh`, 150 m draw |
| **VFX & Particles** | 40% count, simplified flashes | 75% count, full slash smears | 100% count, persistent trails |
| **Post-Processing** | AgX only | AgX + Screen Glow (Bloom) | AgX + Glow + Half-Res SSAO + Cloud Fog |

* **Automatic 2-Player Split-Screen Safeguard:** Activating split-screen automatically drops shadow atlas size by 1 tier, reduces foliage draw distance by 30%, and tightens spring-bone radius by 25% to keep both viewports locked at 60 FPS.