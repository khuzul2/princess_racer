# Wave 1 — Milestone 3: Mounts Configurator, 9-Mount Roster & Rigging Plan

> [!IMPORTANT]
> Per our **Visual-First Studio Contract** ([AGENTS.md](file:///c:/dev/princess_racer/AGENTS.md)), we have researched stylized 3D anime creature conventions and rendered side-by-side visual alternatives below **before** authoring any 3D meshes, shaders, or UI scenes. Review the 4 decisions summarized at the bottom so we lock the exact aesthetic and roster before building.

---

## 1. Anime 3D Creature Research & Stylization Alternatives

Modern stylized 3D anime benchmarks (*Fire Emblem Engage*, *Granblue Fantasy: Relink*, *Monster Hunter Stories 2*, *Zelda: BotW/TotK*) rely on four technical pillars to make cel-shaded mounts feel alive rather than plastic:
1. **Clean Deformation & Silhouette Loops:** 3–4 quad loops at shoulders (with floating `Scapula` bones), stifles, hocks, and wing joints; sculpted layered hair/feather clumps instead of noisy alpha-card fur.
2. **Edited Smooth Shading Normals & Calligraphy Outlines:** Averaged custom normals across muzzle/ribcage cylinders paired with `COLOR.rgb` welded tangent-space inverted-hull outlines (`COLOR.a` thinned at inner nostrils, eyelids, and wing trailing edges).
3. **Separated Multi-Layer Anime Eyes:** Dedicated `Sclera` + `Jewel Iris` ([anime_eye_iris.gdshader](file:///c:/dev/princess_racer/shaders/anime_eye_iris.gdshader)) + `Eyelid` blink geometry so changing mount eye colors matches the expressive jewel sparkle of the Princess Creator.
4. **Multi-Channel Mask Recoloring + Backlit Wing Translucency:** Zero baked diffuse shadows; all coat patterns, scale plates, underbellies, feather tips, and wing membranes recolor dynamically in [anime_toon_uber.gdshader](file:///c:/dev/princess_racer/shaders/anime_toon_uber.gdshader) with warm/cool cel ramps and backlit patagium/pinion translucency.

````carousel
![Anime 3D Mount Stylization Alternatives](C:/Users/aless/.gemini/antigravity/brain/d989851d-eeb2-4310-a18a-8a2765a18a3b/sheet1_mount_style_alternatives_1797411994637.jpg)
<!-- slide -->
![Existing Canonical Core Mounts Reference](C:/Users/aless/.gemini/antigravity/brain/d989851d-eeb2-4310-a18a-8a2765a18a3b/ref_core_mounts_lineup.jpg)
<!-- slide -->
![Existing Canonical Alicorn & Modular Tack Reference](C:/Users/aless/.gemini/antigravity/brain/d989851d-eeb2-4310-a18a-8a2765a18a3b/ref_alicorn_and_tack.jpg)
````

* **Style A — Noble Royal Anime *(Recommended)***: Aristocratic *Fire Emblem Engage* / *Granblue Relink* proportions, sleek athletic musculature, expressive almond jewel eyes, and crisp layered hair/feather clumps. Pairs naturally with our `1.48 m – 1.78 m` Princess proportions in [base_princess.glb](file:///c:/dev/princess_racer/assets/characters/princess_base/base_princess.glb).
* **Style B — Heroic Monstie Anime**: Chunkier *Monster Hunter Stories* paws/hooves/wings, bigger doe eyes, and punchier chibi-adjacent silhouette exaggeration.
* **Style C — Ethereal Shōjo Fantasy**: Extra-long ribbon manes/tails, delicate swan necks, and pastel iridescent gradients.

---

## 2. Initial 9-Mount Roster & Choosing the 1 Elite Terrestrial Mount

Your roster defines **9 fixed, high-craft mounts** split across two divisions (**4 Terrestrial** + **5 Flying**), moving the winged **Alicorn** into the **Elite Flying** tier alongside the **Dragon**:

| Division | Tier | Mounts | Dynamic Color Regions (Species-Aware Labels) |
| :--- | :--- | :--- | :--- |
| **Terrestrial** (`MountDomain.GROUND`) | **Base (3)** | **1. Pony** *(Palfrey)*<br>**2. Horse** *(Royal Courser)*<br>**3. Unicorn** *(Starlight Courser)* | • **Coat / Fur** + **Markings / Belly** (*Solid, Blaze & Socks, Dapple, Pinto/Stripes*)<br>• **Mane & Tail** (*Root → Tip Gradient*)<br>• **Jewel Eyes**<br>• **Hooves & Horn** *(Unicorn spiral horn glow/tint)*<br>• **Royal Saddle & Tack** *(Toggle + 3-color palette)* |
| **Terrestrial** (`MountDomain.GROUND`) | **Elite (1)** | **4. [Select Elite Terrestrial Below]** | Species-tailored zones (e.g., *Scales + Fur/Coat + Antlers/Mane + Jewel Eyes + Cloven Hooves/Paws*) |
| **Flying** (`MountDomain.SKY`) | **Base (3)** | **5. Pegasus**<br>**6. Griffin**<br>**7. Wyvern** | • **Coat / Plumage / Scales** + **Underbelly / Markings**<br>• **Wings** (*Primary Coverts + Pinion Tips / Backlit Membrane*)<br>• **Mane / Crest / Tail-Vane**<br>• **Jewel Eyes** & **Beak / Claws / Horns / Hooves** |
| **Flying** (`MountDomain.SKY`) | **Elite (2)** | **8. Alicorn**<br>**9. Sovereign Dragon** | Full 6-region Sovereign customization including **Radiant Multi-Tier Wing Gradient / Dragon Wing Membrane & Belly Scutes** + **Horn / Crown Spines** |

### Visual Candidates for Slot #4 — The 1 Elite Terrestrial Mount

![Elite Terrestrial Mount Candidates](C:/Users/aless/.gemini/antigravity/brain/d989851d-eeb2-4310-a18a-8a2765a18a3b/sheet2_elite_terrestrial_candidates_1797411997556.jpg)

1. **Candidate 1 — Celestial Kirin / Qilin *(Recommended)***: Mythic dragon-scaled stag-steed with branching golden antlers, shimmering flank scales, and flowing cloud-flame mane/tail. Gives Terrestrial Elite an unmistakable mythic silhouette and lets players customize **both fur AND dragon scales + antlers** on a ground mount.
2. **Candidate 2 — Sovereign Destrier *(Grand Armored Warhorse)***: Towering heavy tournament charger with thick braided royal crest, feathered fetlocks, and ornate crimson-gold filigree barding (contrasting a sleek, unarmored base Riding Horse).
3. **Candidate 3 — Sun-Mane Royal Lion *(Sovereign Leo)***: Regal giant war-lion with sculpted cel-shaded mane layers, feline gait, and tufted tail.
4. **Candidate 4 — Astral Great-Stag *(Starlight Hart)***: Towering noble elk/hart with crystalline starlight-branched antlers, chest ruff, and dappled velvet coat.

---

## 3. Mounts Configurator UI & Color-Customization Options

Both layouts adhere strictly to [UI_STYLE_GUIDE.md](file:///c:/dev/princess_racer/docs/UI_STYLE_GUIDE.md) (*Royal Tournament Heraldry*: `TWILIGHT_VELVET` `#21141F` card, painted `panel_royal_frame.png` + `header_crown_banner.png`, `Cinzel-Bold` / `Nunito-SemiBold`, `66.5%` open Forward+ AgX 3D turntable stage, atmosphere switcher, and zero morph sliders).

![Mounts Configurator UI Layout Alternatives](C:/Users/aless/.gemini/antigravity/brain/d989851d-eeb2-4310-a18a-8a2765a18a3b/mounts_configurator_ui_comparison_refined_1797412108299.jpg)

* **UI Option A — Single-Card Quick Picker *(Ultra-Simple, Zero Shield Tabs)***:
  * Everything lives on one clean view: Division Switcher (`[ ✦ Terrestrial (4) | ✦ Flying (5) ]`), Mount Portrait Cards (with `Base` / `Elite` crest badges), and 5 stacked Jewel Swatch rows whose labels adapt automatically to the selected species (e.g., *Coat → Scales*, *Mane → Crest/Plumage*, *Hooves → Claws/Horns*), plus custom color picker popups.
* **UI Option B — 3-Tab Royal Stables Atelier *(Recommended — Mirrors Princess Creator Shell, Still Simple)***:
  * Reuses the exact shield-tab rhythm of [character_creator.gd](file:///c:/dev/princess_racer/scripts/ui/character_creator.gd) reduced from 7 tabs to **3 simple tabs**:
    1. **Mounts**: `[ ✦ Terrestrial (4) | ✦ Flying (5) ]` switcher, `4× MSAA` 3D portrait cards grouped by **Base** & **Elite**, compact lore/stat preview bars, and `[ Show Tack ]` / `[ Show Princess Rider ]` stage toggles.
    2. **Coat, Scales & Wings**: 4 selectable **Pattern Cards** (*Solid*, *Blaze & Socks*, *Dappled / Rosettes*, *Draconic / Tiger Stripes*) + `Primary Coat/Scales`, `Secondary Belly/Markings`, and `Wing Feathers / Membrane` jewel swatches (with full RGB custom picker).
    3. **Mane, Eyes & Tack**: `Mane / Crest / Tail` root-to-tip dual gradient swatches, `Anime Jewel Eyes` color + pupil style (*Round, Equine Horizontal, Draconic Slit, Starry*), `Horns / Claws / Beak / Hooves` accent tint, and `Royal Saddle & Tack` 3-color palette.
  * **Top-Right 3D Stage Bar**: Camera presets (`Full Mount`, `Head & Eyes`, `Wingspan`) + live **Animation Gait Switcher** (`Idle`, `Trot / Hover`, `Gallop / Soar`, `Rear / Dive Fold`) + `Atmosphere` lighting presets + `Wind Gust`.

---

## 4. Rigging, Shader & Ultra-Smooth Animation Architecture

```mermaid
flowchart LR
    subgraph Blender["Blender 5.3 Deterministic Pipeline"]
        Seed["Clean CC0 Creature Seeds\nassets/mounts/mount_base/raw_seed/"] --> Boot["bootstrap_canonical_mounts.py"]
        Boot --> GroundRig["Canonical Quadruped Rig (~50 bones)\nPony, Horse, Unicorn, Elite Terrestrial"]
        Boot --> SkyRig["Canonical Winged Rig (~66 bones)\n14-Bone Folding Wings + Tail_01..06\nPegasus, Griffin, Wyvern, Alicorn, Dragon"]
        Boot --> Masks["Species Multi-Zone & Pattern UV Masks\n(Linear 2048x2048 RGBA)"]
    end

    subgraph Godot["Godot 4.7 Forward+ Runtime"]
        GroundRig & SkyRig --> Anim["60 FPS Quaternion AnimationTree\n(0.25s Cubic Cross-Fades)"]
        Anim --> Alive["MountAliveModifier3D\nBreathing + Blink + Ear/Tail Sway + LookAt"]
        Alive --> Springs["SpringBoneSimulator3D\nFlowing Manes, Forelocks & Plumed Tails"]
        Masks --> Shader["anime_toon_uber.gdshader +\nanime_eye_iris.gdshader\n(Coat/Scale/Feather/Wing Translucency)"]
    end
```

### How We Guarantee High-Quality Models & Ultra-Smooth Animations
1. **Anatomical Joint Topology & Articulated Wing Folding:**
   * **Quadruped Limbs:** Floating `Scapula_L/R` bones above 4-segment legs (`Thigh → Shin → Fetlock/Hock → Hoof/Paw`) with smooth multi-joint weight falloffs prevent shoulder collapse during deep gallop strides.
   * **14-Bone Folding Wing Mechanism:** Bilateral `WingShoulder → WingElbow → WingWrist → WingTip` + `3` fanning feather/membrane digit struts per wing allow wings to smoothly spread, flap with phase-delayed wrist/tip follow-through (`cos(phase - lag)`), bank into Sky-Drifts, and fold cleanly against the flanks without webbing collapse.
   * **2-Legged Wyvern vs. 4-Legged Flyers:** `Wyvern` uses the dedicated 2-legged avian/draconic posture where the wing-arms serve as forelimbs on perch and sweep wide in flight, while `Pegasus`, `Griffin`, `Alicorn`, and `Dragon` use full 4-legged + dorsal-wing kinematics.
2. **Dual-Layer Animation Stack (Zero Stiff Idles or Popping Transitions):**
   * **Baked 60 FPS Cycles:** Smooth spline-evaluated keyframe loops baked directly into each `.glb` (`Idle_Stand`, `Gait_Trot` / `Flight_Hover`, `Gait_Gallop` / `Flight_Soar`, `Action_Rear` / `Flight_DiveFold`) driven by an `AnimationTree` state machine with smooth cubic cross-fades.
   * **Procedural `MountAliveModifier3D` + `SpringBoneSimulator3D`:** Continuous ribcage breathing, organic periodic blinking on separated eyelids, subtle ear flicks, gentle head/eye tracking toward the turntable camera, and physics-simulated manes/tails reacting to stage rotation and `[ Wind Gust ]`.
3. **3D Mesh Sourcing Pipeline:**
   * **Pipeline 1 *(Default — Compliant with [AGENTS.md](file:///c:/dev/princess_racer/AGENTS.md) §3.7)***: Stage verified open-licensed CC0 3D animal/creature seeds in `assets/mounts/mount_base/raw_seed/` (with `PROVENANCE.md` SHA-256 audit) and run deterministic Catmull-Clark subdivision, species anatomical sculpting, B-spline layered feather/mane/horn construction, separated anime jewel-eye fitting, UV mask baking, and multi-clip animation baking in `tools/blender_mcp/bootstrap_canonical_mounts.py` (`<= 9,000 tris` Terrestrial, `<= 11,000 tris` LOD0 / `<= 4,500 tris` LOD1 Flying).
   * **Pipeline 2 *(Optional Hybrid Tripo Sculpt Core — Requires Explicit User Override of AGENTS.md §3.7)***: Use flat-lit orthographic species sheets → `# tripo` MCP sculpt + Quad Remesh strictly for static body/head cores, then deterministically slice and rig articulated Blender multi-bone wings, anime jewel eyes, and spring-bone manes in `bootstrap_canonical_mounts.py`.

---

## 5. Wave 1 — Milestone 3 Sprint Roadmap ([implementation-plan.md](file:///c:/dev/princess_racer/implementation-plan.md))

The project roadmap in [implementation-plan.md](file:///c:/dev/princess_racer/implementation-plan.md) has been updated so the **Mounts Configurator** and all **9 canonical rigged & animated mounts** execute directly in **Wave 1 — Milestone 3** (pulling the 5 Flying Mounts and Stables/Eyrie Configurator forward from Wave 3 so every mount can be customized and previewed immediately alongside the Princess Creator):

| Sprint | Scope & Deliverables | Exit Criteria |
| :--- | :--- | :--- |
| **Sprint 3.1**<br>*Data Schema, Shader Extensions & 4 Terrestrial Mounts* | • `MountData` (`.tres` in `res://data/mounts/` with `GROUND / SKY` domain & `BASE / ELITE` tier), `MountProfile` JSON persistence (`user://mounts_profile.json` in `SaveManager`), and `WardrobeDB` registry.<br>• Extend `anime_toon_uber.gdshader` (coat/scale pattern blending, draconic scale specular rim, backlit wing translucency) + bind `anime_eye_iris.gdshader` to mount eyes.<br>• Build `mount_base.glb` (`~50 bones`, floating `Scapula_L/R`, separated blinking eyelids & jewel eyes, `SpringBoneSimulator3D` manes/tails, tack sockets) + **4 Terrestrial Mounts** (`Pony`, `Horse`, `Unicorn` + **1 Elite Terrestrial**) via `bootstrap_canonical_mounts.py` with baked 60 FPS `Idle`, `Trot`, `Gallop`, `Rear` clips & `2048×2048` linear UV masks. | All 4 Terrestrial `.glb` + `.tres` mounts import cleanly (`<= 9,000 tris`, zero NaNs, clean 60 FPS gait loops). |
| **Sprint 3.2**<br>*5 Sky-Wing Flying Mounts & `MountAliveModifier3D`* | • Extend `bootstrap_canonical_mounts.py` to build `mount_winged_base.glb` (`~66 bones`, bilateral 14-bone folding wing mechanism + `Tail_01..06`, plus 2-legged `Wyvern` posture) and export **5 Flying Mounts**: `Griffin`, `Wyvern`, `Pegasus` (3 Base) + `Alicorn`, `Sovereign Dragon` (2 Elite; `<= 11,000 tris` LOD0 / `<= 4,500 tris` LOD1) with baked 60 FPS `Perched_Idle`, `Flight_Hover`, `Flight_Soar`, `Flight_DiveFold` loops.<br>• Implement `MountCharacter` + `MountAliveModifier3D` (breathing, blinking, ear/tail sway, camera look-at, wing follow-through) & `headless_mount_audit.gd`.<br>• Capture multi-angle Forward+ turnaround & wing-fold contact sheets across all 9 mounts. | `headless_mount_audit.gd` passes across all 9 mounts with 0 errors, verified poly/bone budgets, and artifact-free wing-fold kinematics. |
| **Sprint 3.3**<br>*Mounts Configurator UI & Rider `IKModifier3D` Saddle Stack* | • Build 60 FPS **Mounts Configurator** (`res://scenes/ui/mounts_configurator.tscn` + `mounts_configurator.gd`, wired from `main_menu.tscn`) with `[ Terrestrial (4) \| Flying (5) ]` switcher, `4× MSAA` portrait cards, species-aware multi-zone color/pattern swatches, live gait/flight preview switcher, atmosphere lighting, `[ Show Princess Rider ]` toggle, and `Randomize / Reset / Save`.<br>• Wire `PelvisSaddleAnchor` Rider `IKModifier3D` stack (`TwoBoneIK3D` stirrups/reins, `BoneTwistDisperser3D`, `LookAtModifier3D`, `1.48 m – 1.78 m` height `motion_scale`, split-skirt straddle capsules, and wind spring injection).<br>• Run `sprint-reviewer` (`Neon Extra High`) and cold-context `milestone-auditor` (`Claude Opus 5.5 High`). | Locked 60 FPS (`< 16.6 ms` 8-mount budget), zero shared-`Skin` corruption across rider heights, clean JSON save/load, and approved visual parity contact sheets. |

---

## 6. Open Decisions for Your Sign-Off

1. **Anime Stylization Direction (Section 1):** **Style A (Noble Royal Anime — *Recommended*)**, **Style B (Heroic Monstie)**, or **Style C (Ethereal Shōjo)**?
2. **Slot #4 — The 1 Elite Terrestrial Mount (Section 2):** **1. Celestial Kirin / Qilin *(Recommended)***, **2. Sovereign Destrier (Armored Warhorse)**, **3. Sun-Mane Royal Lion**, **4. Astral Great-Stag**, or another creature?
3. **Configurator UI Layout (Section 3):** **UI Option A (Single-Card Quick Picker)** or **UI Option B (3-Tab Royal Stables Atelier — *Recommended*)**?
4. **3D Mesh Sourcing Pipeline (Section 4.3):** **Pipeline 1 (CC0 Base Seeds + Deterministic Blender 5.3 Sculpt/Subdiv & Rigging per `AGENTS.md` §3.7 — *Recommended*)** or **Pipeline 2 (Authorize Hybrid Tripo Quad-Remesh Body Cores + Blender Articulated Wings/Eyes/Rig)**?
