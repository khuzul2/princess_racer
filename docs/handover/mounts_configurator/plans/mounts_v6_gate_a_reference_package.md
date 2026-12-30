# Hard Gate A — Complete V6 Mounts Reference Review Package

> [!IMPORTANT]
> **HARD GATE A STOP (`ZERO 3D MODELING STARTED`):**
> Per **Option 2 (All-At-Once Gate A → Gate B → Gate C)** and [AGENTS.md §3.7](file:///c:/dev/princess_racer/AGENTS.md#L114-L155), **no 3D modeling (`Tripo MCP` or `Blender`) and no animation edits have been executed**.
> 1. All **8 Reference Sheets** below were audited in cold context by the dedicated tool-less `asset-step-auditor` (`tools: [read_file]` only) — rejecting v1 defects (trot stance drift, inverted rotary gallop suspension order, cross-view wing elevation/digit count mismatches, and missing patagium labels), verifying the v2 fixes, and issuing **`GATE_AUDITED: Gate A: References — STEP_VERDICT: APPROVED`**.
> 2. All hair, fur, and mane rendering/wind-physics behavior remains **100% untouched and open** pending the parallel Princess Hair R&D thread.
> 3. **Sprint 3.4 Video & Validator Harness Verified Ready:** [render_mount_cards_and_sheets.gd](file:///c:/dev/princess_racer/tools/render_mount_cards_and_sheets.gd) (`--mode=video-models` & `--mode=video-anims`, `1920×1080` `60 FPS` `4× MSAA` Vulkan Forward+ `H.264 yuv420p` 2×2 quad-view + hero `.mp4` via `ffmpeg`) and [headless_mount_audit.gd](file:///c:/dev/princess_racer/tools/headless_mount_audit.gd) (`--v6-strict` gates `G18–G22`) are built and smoke-tested (`G18–G22` automatically caught all 41 legacy V5 defects including Lion's `+7.35 m/s` backwards gait, `463`-island Voronoi UVs, `77.3 mm` dynamic girth clipping, and `0` avian feather-flex weights).

---

## Part 1 — Orthographic 4-View Creature Turnaround Sheets (For `Gate B` 3D Rebuilds)

### 1.1 `Sun-Mane Royal Lion` (`mount_lion`) — Bare `Mount_Body` Orthographic Turnaround
* **Design & Topology Intent:** 100% bare, unobstructed *Panthera leo* male body (`0` mane, `0` saddle, `0` cavities) with strict `X = 0` Front/Back bilateral symmetry, clean muscular neck/throat/scapulae underneath the dashed modular mane attachment zone, and clean seam-unwrapped UVs (`G18` + `G19`, eliminating all Voronoi triangle-shard coat artifacts).

![Sun-Mane Royal Lion Bare Body 4-View Turnaround](C:/Users/aless/.gemini/antigravity/brain/d989851d-eeb2-4310-a18a-8a2765a18a3b/gate_a_ref_01_bare_lion_multiview_v2_1797621444253.jpg)

---

### 1.2 `Suncrest Griffin` (`mount_griffin`) — Unified Eagle-Lion Chimera Turnaround (Full Ground-Up Redo)
* **Design & Topology Intent:** Replaces the retired Wolf+Eagle Franken-mesh completely. Unified, seamless aquiline golden-eagle skull/beak/supraorbital brow flowing organically through an anatomical raptor chest and 4-talon forelegs into tawny leonine hindquarters, with horizontal wing elevation aligned across `Front`, `True Left Side Profile`, and `Back` orthographic reconstruction views.

![Suncrest Griffin Unified 4-View Turnaround](C:/Users/aless/.gemini/antigravity/brain/d989851d-eeb2-4310-a18a-8a2765a18a3b/gate_a_ref_02_bare_griffin_multiview_v2_1797622196893.jpg)

---

### 1.3 `Sovereign Dragon` (`mount_dragon`) — Hexapod Royal Western Dragon Turnaround (Full Ground-Up Redo)
* **Design & Topology Intent:** Cohesive `~5,200`-tri `X = 0` symmetrical hexapod Dragon (4 clawed legs + 2 dorsal-scapula-socketed wings, `0` floating shoulder gap) with carpal thumb-claw + **4 elongated wing digits** aligned across `Front`, `True Left Side Profile`, and `Back` orthographic views, and continuous ribcage-stitched `plagiopatagium` + scalloped `dactylopatagia` (`0` elbow holes). *(Auditor note: only the 4-digit orthographic `Front`, `Left`, and `Back` views will be fed to multiview 3D reconstruction, plus full anterior `propatagium` leading-edge webbing in Blender).*

![Sovereign Dragon Hexapod 4-View Turnaround](C:/Users/aless/.gemini/antigravity/brain/d989851d-eeb2-4310-a18a-8a2765a18a3b/gate_a_ref_03_dragon_multiview_v2_1797622250177.jpg)

---

### 1.4 `Tempest Wyvern` (`mount_wyvern`) — Bipedal Winged-Forelimb Wyvern Turnaround (Full Ground-Up Redo)
* **Design & Topology Intent:** True bipedal Wyvern (`2` digitigrade raptorial hindlegs + `2` pectoral-girdle-socketed winged forelimbs, `0` extra front legs), **high upper-temporal supraorbital jewel eyes** (`0` lower-jaw eye droop), and carpal thumb-claw + **4 elongated wing digits** with continuous upper-mid ribcage `plagiopatagium` leaving the hindlegs completely free.

![Tempest Wyvern Bipedal 4-View Turnaround](C:/Users/aless/.gemini/antigravity/brain/d989851d-eeb2-4310-a18a-8a2765a18a3b/gate_a_ref_04_wyvern_multiview_v2_1797622249658.jpg)

---

### 1.5 Modular `Option S1` Royal Saddle/Tack (`Mount_Tack`) & Separate Mane/Ruff Architecture Sheet
* **Design & Topology Intent:** Isolates `Option S1` `Mount_Tack` (`Front`, `Left Side`, `Top`) with **Barycentric Surface Weight Transfer** from `Mount_Body` (`+12 mm` normal clearance, `0%` `FrontThigh`/`Scapula` torso bleed = `0` dynamic Trot/Gallop girth clipping across `Horse`, `Unicorn`, `Kirin`, `Pony`, and `Pegasus`), and documents the strictly separated `Mount_Mane` / `Mount_FurCollar` / `Tail_Plume` shells over watertight bare bodies (held open for the Princess Hair physics/shading port).

![Modular Royal Saddle Tack and Separate Mane Architecture](C:/Users/aless/.gemini/antigravity/brain/d989851d-eeb2-4310-a18a-8a2765a18a3b/gate_a_ref_08_modular_tack_and_mane_components_1797622392113.jpg)

---

## Part 2 — Biomechanical Locomotion & Wingbeat Keyframe Sheets (For `Gate C` Animations)

* **Real-World Biomechanical Sources Synthesized:**
  * *Feline Quadruped Gaits:* Eadweard Muybridge (*Animals in Motion*, big-cat walk/trot/gallop plates) & Bertram & Gutmann (*Quadruped Motion & Transverse vs. Rotary Gallop Mechanics*) — lateral 4-beat walk, 2-beat diagonal trot (`LH+RF` / `RH+LF`), and circular rotary gallop (`LH → RH → Extended Airborne Flight → LF → RF Lead Vault → Collected Coiled Spinal Flight`).
  * *Avian Winged Flight:* Large-raptor (`Aquila`) wingbeat kinematics — `pectoralis`-driven forward-downward oval power scoop with elastic **upward** primary-feather J-camber flex, paired with `supracoracoideus`-driven **`~35%` flexed-wrist inward recovery upstroke**, leading-edge supination, and Venetian-blind primary feather slotting/lag.
  * *Chiropteran / Pterosaur Patagium Flight:* Five-region membrane tensioning (`propatagium`, `plagiopatagium`, and three `dactylopatagia`) — upward air-load camber billow on downstroke vs. accordion digit-curl recovery upstroke.

### 2.1 Feline Forward Locomotion Biomechanics Sheet (`2-Beat Diagonal Trot` & `Circular Rotary Gallop`)
* **Enforced by `G21`:** Red-boned ground-contact stance limbs sweep monotonically **backward** (`+30° → -25°`, `<--`) to propel the body **forward (`--> +Y`)**, while blue-boned aerial swing limbs lift with flexed knees/hocks **forward** (`-->`) with clear air gaps above the ground line.

![Feline Forward Locomotion Biomechanics Sheet](C:/Users/aless/.gemini/antigravity/brain/d989851d-eeb2-4310-a18a-8a2765a18a3b/gate_a_ref_05_feline_forward_gait_sheet_v2_1797622055254.jpg)

---

### 2.2 Avian Feathered Wingbeat & Chord-Wise `(u_span, v_chord)` Feather Flex Sheet (`Pegasus`, `Alicorn`, `Griffin`)
* **Enforced by `G22`:** Replaces rigid leading-edge wooden-plank flaps with 2-D `(u_span, v_chord)` feather-bone skinning (`v = 0..0.3` stiff rachis root → `v = 0.3..1.0` supple `WingPrimary*`/`WingSecondary*` tip flex), upward J-curve primary bend on downstroke, `~35%` folded-wrist Venetian-blind slotted recovery upstroke, and slow power-flap → 3-beat cambered thermal glide `Soar`.

![Avian Feathered Wingbeat and Feather Flex Sheet](C:/Users/aless/.gemini/antigravity/brain/d989851d-eeb2-4310-a18a-8a2765a18a3b/gate_a_ref_06_avian_feather_wingbeat_sheet_1797621679389.jpg)

---

### 2.3 Draconic Bat-Wing Patagium Flight & Fold Biomechanics Sheet (`Sovereign Dragon` & `Tempest Wyvern`)
* **Enforced by `G18` & `B1/B2/G7`:** Downward-forward power stroke with upward membrane camber, accordion-folded recovery upstroke, continuous stitched 5-panel patagium (`1. Propatagium` [anterior shoulder-to-wrist crease], `2. Plagiopatagium` [zero elbow gap along `Shoulder → Elbow → Forearm → Digit 4 → Ribcage Wall`], `3–5. Dactylopatagia`), arrow dive-fold, and skirt-safe ground fold (`3D Z-floor clearance >= 18 cm` and `0` overlap with `Rider Saddle Envelope` enforced in Blender/Godot).

![Draconic Bat-Wing Patagium Flight and Fold Sheet](C:/Users/aless/.gemini/antigravity/brain/d989851d-eeb2-4310-a18a-8a2765a18a3b/gate_a_ref_07_draconic_batwing_flight_sheet_v2_1797622120070.jpg)

---

## Hard Gate A Human Review Checklist

Please inspect the **8 Reference Sheets** above and leave comments on any anatomy, silhouette, wing structure, saddle fit, or movement sequence you want adjusted — or click **Proceed** / confirm approval to unlock **Wave 2 (`Hard Gate B: 3D Modeling, Symmetrical Clean-UV Refinement, Barycentric Saddle Fix & 1080p 60 FPS Multi-Angle .mp4 Model Turntable Videos`)**!
