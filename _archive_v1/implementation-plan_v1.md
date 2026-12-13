# Implementation Plan & Development Roadmap

This document organizes development into **4 Waves** and **11 Milestones**, broken into focused 1–2 week **Sprints**. Every milestone ends with a playable, testable build (Vertical Slice mindset) that adheres to our **60 FPS Midrange GPU** target in Godot 4.6.

---

## Wave 1: Foundation, Character & Mount Customization (Milestones 1–3)

### Milestone 1: Game Menu & Base Princess Look Creation
**Goal:** Boot into a clean anime-styled main menu, enter the Magic Mirror (Character Creator), and fully customize a single canonical Princess base model with real-time anime shading, 3-slot modular hair physics, and continuous body/height/face sliders.

* **Sprint 1.1 — Project Scaffold & Core Rendering**
  * Initialize Godot 4.6 project (Forward+, Jolt Physics, AgX tonemapping, `godot-vrm` plugin).
  * Build the **Master Anime Toon Uber-Shader** (2-band cel ramp with hue-shifted warm shadow tint, Face Shadow SDF map, hair anisotropic angel-ring specular, Stencil Buffer eye/brow-through-bangs, distance-scaled inverted-hull outlines, and 7-zone `hidden_body_zones` GPU skin occlusion mask).
  * Create the Main Menu UI (Play, Customize, Settings, Quit) and the `GraphicsManager` autoload stub (Low / Mid / High presets).
* **Sprint 1.2 — Canonical Base Princess Rig, BlendShapes & Height System**
  * Import the single canonical base mesh (`base_princess.glb`, ~14k–16k quads) with the **Frozen Master Skeleton** (~55 Core Humanoid VRM 1.0 bones + ~44 pre-reserved Canonical Cloth Cage bones for 8 radial split-skirt chains and 3 cape chains).
  * Implement **Body Volume BlendShapes** (`Body_Slender`, `Body_Curvy`, `Body_Muscular`, `Bust_Small`, `Bust_Full`, `Shoulder_Wide`, `Hip_Wide`) and **Face/Eye Shape Morphs** (`Face_Round/Heart/Oval/Square`, `Eye_Round/Almond/Sharp/Droopy/HalfLidded/Cat`).
  * Implement the **Height System** (`Height_Short` 1.48 m / `Height_Tall` 1.78 m BlendShapes + bone-rest translation offsets keeping bone scale strictly `(1, 1, 1)`, scaling `Skeleton3D.motion_scale`, and recalculating `Skin.set_bind_pose()` on slider release).
* **Sprint 1.3 — Shader Texturing, 3-Slot Modular Hair & Save Profile**
  * Wire per-instance shader uniforms for **Skin Color** (neutral base + hue-shifted shadow), **2-Stop Iris Gradient**, **Hair Root/Tip Gradient**, and the **1 RGBA Packed Makeup & Detail Mask** (`R` blush, `G` eyeshadow/lashes, `B` lip gradient + gloss, `A` freckles/beauty mark).
  * Implement the **3-Slot Composable Hair System** (`Hair_Scalp`, `Hair_Bangs`, `Hair_Back` with its own child `Skeleton3D` and `SpringBoneSimulator3D` under `HairRoot`), supporting straight, wavy, curly/ringlets, afro puffs, twin-tails, and braids with per-texture stiffness/drag presets and direct-child Head/Neck/Chest/Shoulder collision capsules.
  * Implement JSON profile saving/loading (`user://princess_profile.json`) via `PrincessAppearance.gd`.

**Exit Criteria:** A player can launch the game, customize every physical trait of their Princess (height, body volume, face/eye shape, skin/eye/hair colors, makeup, and 3-slot hair) with smooth turntable camera controls, see hair sway naturally when rotating, and save/reload their Princess.

---

### Milestone 2: Princess Outfitting & AI-Agent Asset Pipeline
**Goal:** Equip clothes and accessories with full Transmog separation, and establish a turnkey, automated pipeline so AI agents can generate new outfits that are guaranteed to fit all body sliders and heights and animate properly.

* **Sprint 2.1 — Modular Wardrobe, Transmog & Lockstep Sync**
  * Implement `LoadoutComponent` with parallel `equipped_stat_item` and `equipped_visual_item` dictionaries (Glamour Override).
  * Extend `PrincessAppearance.gd` to sync body/height BlendShape weights in lockstep across all equipped skinned `MeshInstance3D` nodes, pass `hidden_body_zones` to the base body shader, and drive slider-based **Anchor Offset Vectors** on rigid `BoneAttachment3D` sockets (`Head_Crown`, `Chest_Brooch`, `Shoulder_L/R_Armor`, `Waist_Buckle`, `Hand_R_Weapon`).
  * Build the `.tres` `ItemData` resource schema and registry loader for **Dresses (Bodice + Split Overskirt)**, **Boots**, **Gloves**, **Capes**, **Headpieces**, and **Weapons**, with 3-channel runtime palette recoloring.
* **Sprint 2.2 — Master Fit-Cage, Blender MCP Scripts & Headless Fit-Test Gate**
  * Create the frozen **Master Fit-Cage Template** (`assets/templates/princess_fit_cage.blend`) containing the canonical Base Princess mesh + Shape Keys, `+8 mm` Deformation Cage Proxy, Canonical 8-Panel Split-Skirt Weight Proxy, and frozen `Skeleton3D`.
  * Write the deterministic **Blender MCP** batch scripts (`normalize_prop.py`, `fit_garment_to_princess.py`, `rig_accessory_chain.py`, `generate_lods_and_collider.py`) and Godot's `res://tools/anime_import_postprocess.gd` (`EditorScenePostImport`).
  * Build the **Automated Headless Fit-Test Gate** (`tests/verify_garment_fit.tscn`) that validates canonical Shape Keys, bone bindings, `hidden_body_zones`, and outputs a 6-corner stress contact sheet PNG (`tests/output/<asset_id>_fitcheck.png`).
* **Sprint 2.3 — Starter Wardrobe Pack**
  * Populate 3 starter Dresses (Light, Medium, Heavy visual archetypes), 3 Headpieces, and 3 starter Weapons (Sword, Wand, Lance) validated through `verify_garment_fit.tscn`.

**Exit Criteria:** Swapping clothes/accessories works seamlessly with zero clipping or rigid-prop distortion across all body types and heights; an AI agent following `docs/AI_AGENT_ASSET_GUIDE.md` can generate, fit-test, and integrate a new dress or accessory automatically.

---

### Milestone 3: Mount Selection & Outfitting
**Goal:** Select a Mount in the Royal Stables, mount the customized Princess onto it with clean IK, and equip functional/cosmetic Mount Armor (Barding) and Accessories (Tack).

* **Sprint 3.1 — Base Mount Rig & Princess-to-Mount Coupling**
  * Import the master stylized quadruped rig (Pony & Warhorse proportions from shared skeleton) with `Idle`, `Trot`, `Canter`, `Gallop`, `Jump`, and `Rear/Kick` animations.
  * Attach `PrincessRig` to `MountRig`'s `Saddle_Socket`. Wire the Godot 4.6 modifier stack in deterministic order (`AnimationTree` → `LookAtModifier3D` → `TwoBoneIK3D` for reins/stirrups with pole targets → `BoneTwistDisperser3D` → `SpringBoneSimulator3D`).
  * Mirror 3 `SpringBoneCollisionCapsule3D` proxies from the mount's barrel, neck, and hindquarters as direct children of the Princess's cloth `SpringBoneSimulator3D` so split overskirts drape naturally over the saddle.
* **Sprint 3.2 — Mount Outfitting & Stables UI**
  * Implement Mount Tack & Barding slots: **Horseshoes**, **Saddle**, **Barding/Chamfron**, and **Cosmetic Flair** (mane/tail styles, dyes, horn/wing sockets).
  * Build the Royal Stables UI allowing players to switch mounts, equip gear, toggle Glamour Override, and preview mount idle/kick animations.

**Exit Criteria:** The customized Princess sits naturally on her chosen, armored, and accessorized Mount across all heights/body types with zero saddle clipping and proper rein/stirrup IK.

---

## Wave 2: Core Racing, Combat & AI (Milestones 4–7)

### Milestone 4: Solo Race — First Full 3-Act Track ("Fantasy English Countryside")
**Goal:** Nail the core *Mario Kart* × *Whiplash* × *Road Rash* driving and movement feel in a complete, scenic 3-act solo race.

* **Track Theme ("Fantasy English Countryside"):**
  * **Act 1 — Village Outskirts:** Rolling green hills, stone walls, hedgerows, wooden windmills, and flower-lined dirt lanes (wide, fast, drift-friendly).
  * **Act 2 — Village Streets:** Cobblestone market square, timber-framed cottages, hanging banners, hay bales, narrow alleys, and a stone bridge over a brook (technical turns, destructible crates, route splits).
  * **Act 3 — The Prince's Castle:** Steep cobbled causeway up to a sunlit fairy-tale stone castle, crossing the drawbridge into the grand courtyard finish line.
* **Sprint 4.1 — Arcade Mount Controller & Movement Feel**
  * Build `MountPhysicsController` (Jolt floating hover-capsule `CharacterBody3D` + raycast slope alignment + `Path3D` track progress spline).
  * Tune **Galloping**, **Sprinting/Boost**, **Drift-Gallop** (Blue → Pink → Gold boost tiers), **Jumping & Stunt Tricks**, and **Wall/Obstacle Bumping** with responsive camera FOV and dust/spark VFX.
  * Implement **Armor Weight ↔ Mount Class** physics coupling and per-player accessibility toggles (**Auto-Gallop**, **Magic Guardrails**, **Smart Drift**).
* **Sprint 4.2 — Combat Actions & High-Speed Cloth/Hair Physics**
  * Implement **Princess Weapon** inputs (Tap Light, Hold Heavy, Auto-Flank Targeting) with layered upper-body `AnimationTree` masks and anime slash smears.
  * Implement **Mount Primary Attack** (Back-Kick / Shoulder-Slam) and **Signature Class Attack**.
  * Wire `SpringBoneSimulator3D` to `CENTER_FROM_NODE` (Mount Root) and drive `external_force` continuously from clamped mount speed + dual-frequency sine turbulence.
* **Sprint 4.3 — Countryside Track Greybox to Stylized Pass**
  * Extrude the 3-act `Path3D` road ribbon; dress with `MultiMeshInstance3D` grass/flowers, stylized village buildings, stone bridges, and the hero Castle landmark.
  * Verify locked **60 FPS** on Mid preset.

**Exit Criteria:** A solo player can ride from the village outskirts through the streets into the castle, feeling great speed, crisp drifts, satisfying jumps, responsive weapon swings, and smooth cloth/hair motion.

---

### Milestone 5: "Test Race" Training Stage (Dummy Mobs & Dummy Prince)
**Goal:** Validate the complete combat, damage, sustain, and Prince-snatch loop using playful, low-risk **stuffed-doll dummy mobs** and a **dummy Prince** at the finish line.

* **Sprint 5.1 — Dummy Mobs & Push-Forward Sustain**
  * Generate/import **Stuffed-Doll Dummy Mobs** (plush goblins/straw knights) via `Image → Tripo MCP` with ragdoll launch on defeat.
  * Implement `HealthComponent` (Mob HP, Princess HP/Poise, Mount HP) and magnetized drop pickups (**Pink Hearts** for Princess HP, **Golden Apples** for Mount HP).
  * Add destructible wooden barricades and glowing ground hazard telegraphs to test weapon/mount interactions.
* **Sprint 5.2 — Dummy Prince Snatch & Race Loop**
  * Place a **Dummy Prince** (stuffed royal doll on a pedestal behind a breakable practice ribbon/barrier) at the Castle finish line.
  * Implement the **Act 3 Barrier HP Bar**, the **Slow-Mo Snatch Cinematic**, and the Post-Race Results screen (Time, Mobs Bonked, Stunts, Retry / Return to Hub).

**Exit Criteria:** The player can run the Training Countryside stage, slash/ram stuffed-doll dummies to heal and boost, smash the practice barrier, and physically scoop up the Dummy Prince at the finish line.

---

### Milestone 6: Full Real Race vs. 7 Competing AI Princesses
**Goal:** Transform the solo track into a chaotic, competitive 8-racer combat-racer against distinct Rival Princesses.

* **Sprint 6.1 — AI Navigation & Pack Racing**
  * Build `AIController` following the track `Path3D` with dynamic lane-offsetting, shortcut selection based on Mount Class, obstacle avoidance, and gentle rubber-banding tuned for fun pack density.
  * Implement live Race HUD (Position `1st/8`, Dual HP bars, Power Meter, Track Progress bar).
* **Sprint 6.2 — AI Combat, Weapon Clashes & Rival Personalities**
  * Enable AI weapon swings, Mount attacks, **Weapon Clashes** (simultaneous swing parries with sparks), and **Tumble / Winded** knockdowns (with 2.5s–3s recovery and invincibility frames).
  * Configure 7 distinct Rival Princess loadouts/personalities (e.g., aggressive Warhorse Lancer, evasive Pony Trickster, ranged Wand Duelist).
* **Sprint 6.3 — Track Item Crates**
  * Add tactical consumable crates (Rose Briar Traps, Healing Potions, Temporary Weapon Enchants, Comeback Boosts) with position-scaled drop tables.

**Exit Criteria:** A complete, thrilling 8-princess race from start to finish where AI rivals fight each other and the player, clash blades, tumble, recover, and race to snatch the Prince first.

---

### Milestone 7: Full Combat Polish, Real Mobs & 60 FPS Performance Lock
**Goal:** Upgrade the Training dummies to real animated fantasy mobs, finalize the first real Prince, and lock performance budgets across all graphics presets before introducing networking.

* **Sprint 7.1 — Real Mobs & Real Prince Upgrade**
  * Replace stuffed dummies on the main Countryside track with animated fantasy mobs (Tripo Auto-Rigged Goblins/Slimes/Shield Knights) and the first real **Prince** with voiced/text victory banter.
  * Polish combat "juice": 35–50 ms local hit-stop, directional impact sparks, dynamic 3-Act music transitions, and hoofbeat/weapon SFX.
* **Sprint 7.2 — Performance & Graphics Presets Pass**
  * Implement full **Low / Mid / High** presets in `GraphicsManager` (FSR2 scaling, shadow atlas tiers, distance-culled `SpringBoneSimulator3D` beyond 25 m falling back to vertex-shader flutter, `MultiMesh` density scaling).
  * Profile with 8 racers + mobs in heavy combat to guarantee **≤ 16.6 ms** frame times on Midrange GPUs.

**Exit Criteria:** The first full track looks, sounds, and plays like a commercial vertical slice at a rock-solid 60 FPS.

---

## Wave 3: Multiplayer, Economy & Progression (Milestones 8–9)

### Milestone 8: 2–4 Player Multiplayer (Split-Screen, Online/LAN & AI Mix)
**Goal:** Allow 2–4 human players to race together—locally in 2-player split-screen or over LAN/Online—automatically backfilling remaining slots with AI Princesses to always maintain an 8-racer field.

* **Sprint 8.1 — 2-Player Local Split-Screen**
  * Implement dual `SubViewport` split-screen with independent per-player controller routing and independent Accessibility Assists (so a 6-year-old and a parent can race side-by-side fairly).
  * Wire `GraphicsManager`'s automatic split-screen safeguard (1-tier shadow/foliage/spring-bone reduction to hold 60 FPS).
* **Sprint 8.2 — Online/LAN Networking (2–4 Players + AI Backfill)**
  * Implement Godot High-Level Multiplayer (`ENetMultiplayerPeer` / `MultiplayerSynchronizer`) using a host-authoritative race state.
  * Sync Princess/Mount loadout configs at lobby join, interpolate racer transforms/animations, and synchronize combat hit/clash/Tumble events and barrier HP.
  * Add Lobby UI supporting Host/Join, Ready-up, and automatic AI backfill for empty slots up to 8 racers.

**Exit Criteria:** 2 players can race smoothly in local split-screen, and 2–4 players can join an online/LAN lobby with AI filling the remaining slots and finish a full synchronized race.

---

### Milestone 9: Mount Roster Expansion, Economy & Meta-Progression
**Goal:** Connect individual races into an addictive progression loop with the full mount lineup, currencies, shop, and Prince Collection.

* **Sprint 9.1 — Full Mount Lineup (Unicorn, Pegasus, Alicorn)**
  * Implement **Unicorn** (Horn Gore + Prismatic Blink), **Pegasus** (Wing Buffet + Sky-Dive Glide), and **Alicorn** (Starlight Kick + Nova Glide), plus their tack/wing/horn visual evolutions (Rank 1 → 5).
* **Sprint 9.2 — Economy, Shop & Stables Training**
  * Wire **Royal Ribbons** (earned 1st–8th) to the Dressing Room Shop for unlocking new dresses, hairstyles, weapons, and armors.
  * Wire **Star Oats** to Stables training (leveling mounts Rank 1 → 5 for Max HP, Attack Damage, and visual flair).
* **Sprint 9.3 — Royal Courtyard & Prince Collection**
  * Build the interactive **Prince Pavilion** where rescued Princes hang out and can be equipped as an active **Royal Boon** (passive race perk + optional pillion/companion ride-along).

**Exit Criteria:** The full meta-loop (Race → Earn Ribbons/Oats/Princes → Upgrade Mount & Buy Outfits → Equip Prince Boon → Race harder Cups) is complete and persisted to save files.

---

## Wave 4: Content Expansion & Release Polish (Milestone 10+)

### Milestone 10: Diverse Themed Stages & Princes
* **Track 2 — The Siege of Ironcrest** (*Prince Gareth*): Uphill medieval siege, catapult boulders, destructible palisades, rolling siege towers, and Iron Portcullis boss barrier.
* **Track 3 — Nimbus Skyway** (*Prince Zephyr*): Cloud kingdom, rainbow bridges, wind fans, floating observatory islands, Storm Sprites, and Sun-Spire dive.
* **Track 4 — The Warlock's Descent** (*Prince Alaric*): Underground wizard's lair, shifting library bookshelves, cauldron chasm, sweeping arcane laser, and Crystal Cage barrier.
* **Additional Cups & Remix Tracks:** Unlockable faster speed classes and hazard remixes as Prince Collection milestones are reached.

### Milestone 11+: Final Polish, Balancing & Packaging
* Full audio mastering (announcer/crowd cheers, Princess/Prince voice barks, biome ambience).
* Weapon, Armor Weight, and Mount Class balance pass across all tracks.
* Shader Baker export configuration, controller glyph auto-detection (Switch / Xbox / PlayStation / Keyboard), and final QA across Low / Mid / High hardware tiers.