# Workstream W3 (`Alt FM2`) — Ground Division 5-Mount Fur & Mane Review (`mount_pony` Gate B + `mount_horse` / `mount_unicorn` / `mount_kirin` Gate A)

Per your request to advance the hair, fur, and manes across all **5 completed Ground Division mounts** under the strict 4-Pillar Per-Asset Stop-Gate contract ([AGENTS.md](file:///c:/dev/princess_racer/AGENTS.md) §3 #7):

| Ground Mount | Active Gate Status | Verification & Auditor Summary |
| :--- | :---: | :--- |
| **`mount_lion`** (`Sun-Mane Royal Lion`) | **COMPLETE (`Gates A / B / C`)** | Human-Approved & locked at [mount_lion.glb](file:///c:/dev/princess_racer/assets/mounts/ground/mount_lion.glb) (`8,699` tris, `84` bones, `22` springs, `0` `G1–G35` regressions) |
| **`mount_pony`** (`Royal Pony`) | **READY FOR HUMAN `GATE B`** | `Alt FM2` V6b 3D model & `1080p60` videos **`APPROVED`** by `sprint-reviewer` & `asset-step-auditor` (**`9.3–9.9 / 10`** across all 6 pillars, `0` `G1–G35` findings) |
| **`mount_horse`** (`Royal Courser`) | **READY FOR HUMAN `GATE A`** | Orthographic modular turnaround (`Sheet A6 v4`) & biomechanics dossier §4 **`APPROVED_FOR_HUMAN_GATE_A`** (`9.4–9.8 / 10`) — `0` 3D edits before approval |
| **`mount_unicorn`** (`Starhorn Unicorn`) | **READY FOR HUMAN `GATE A`** | Horn-parted modular turnaround (`Sheet A7 v3`) & biomechanics dossier §5 **`APPROVED_FOR_HUMAN_GATE_A`** (`9.2–9.8 / 10`) — `0` 3D edits before approval |
| **`mount_kirin`** (`Celestial Kirin`) | **READY FOR HUMAN `GATE A`** | Sacred flame-lock modular turnaround (`Sheet A8 v3`) & biomechanics dossier §6 **`APPROVED_FOR_HUMAN_GATE_A`** (`9.5–9.8 / 10`) — `0` 3D edits before approval |

> [!IMPORTANT]
> **Hard Gate Stop Discipline (`AGENTS.md` §3 #7 Pillars 1, 3 & 4):**
> * **`mount_pony` (`Hard Gate B`):** Stopped prior to any Gate C animation authoring so you can review and approve the `1080p60` 3D model turntables and worst-clearance macros first.
> * **`mount_horse`, `mount_unicorn`, `mount_kirin` (`Hard Gate A`):** Zero Tripo MCP or Blender 5.3 modeling has been run on these 3 mounts; 3D `Alt FM2` authoring begins immediately upon your Gate A approval below. *(Our hourly monitor also remains active for `mount_alicorn` while your parallel thread finishes Sky Division wings.)*

---

## 1. `mount_pony` (`Royal Pony`) — Hard Gate B 3D Model Videos & Clearance Proofs (`Alt FM2` V6b)

### 1.1 Before vs. Gate A Reference vs. `Alt FM2` V6b In-Engine Comparison
Upgraded via [rig_accessory_chain.py](file:///c:/dev/princess_racer/tools/blender_mcp/rig_accessory_chain.py), [mount_character.gd](file:///c:/dev/princess_racer/scripts/racing/mount_character.gd), and [mount_pony.tres](file:///c:/dev/princess_racer/data/mounts/mount_pony.tres) over the 100% watertight, cavity-free `X = 0` bare body:
* **(A) Center-Closed S-Curtain Forelock & 100% Uncovered Ears (`Mount_Mane` Tier 1):** `A0` crown-bridge lock + `A1/A2` S-curtain bangs close the `X = 0` poll seam cleanly above the golden V-heart diadem while keeping both pointed pony ears completely unobstructed.
* **(B) 10-Lock Scalloped Brioche Neck Crest Mane (`Mount_Mane` Tier 2):** Contoured inner mantle (`B0`) + 5 bilateral pairs of rounded S-curved brioche scallops (`+26 mm` ahead of the saddle pommel) with `25:1` anisotropic brushed-silk fibers and cel-proof toasted-honey/caramel lock clefts ([mount_pony_mane_detail.png](file:///c:/dev/princess_racer/assets/mounts/masks/mount_pony_mane_detail.png)).
* **(C) Plump `+34–44 mm` 2-Tier 3D Buttercream Brioche Chest Fur Collar (`Mount_FurCollar`):** Seamless `C0` under-collar cushion + 12 plump rounded 3D teardrop fur lobes (7 Lower Tier + 5 Upper Shingled Tier, `0` BVH tack overlaps, `>= +13 mm` above the golden heart-breastplate) framing both sides of the lower neck visibly in Front, Side, and 3/4 views.
* **(D) 4× Snow-White-Blended Multi-Pointed Cob Fetlocks & Sleek Tapered Hooves (`Mount_Fetlocks`):** 3 pointed upward-flicked cob feather locks per ankle (`12` locks total) tinted via `_fetlock_mats` to melt seamlessly out of the white stockings above flat-soled (`Z >= 0.000 m`) natural tapered hooves.
* **(E) 5-Shell Circular Fountain S-Plume Tail & Zero-Clip Boot-in-Stirrup Fit:** Torsion-free Bishop parallel-transported 7-point circular fountain tail arch (`9/8/7` rings + buoyant outward S-curl tips), paired with `+11 mm` clear daylight inside both golden stirrup bars and flush tread-top boot-sole seating (`tread_up_extra = -0.016`).

![Workstream W3 Gate B — Royal Pony Before vs. Gate A Reference vs. Alt FM2 V6b In-Engine](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_b_mount_pony_before_vs_after_fm2.png)

### 1.2 `1080p60` `4× MSAA` Vulkan Forward+ Turntable Videos (Locked Camera, Frozen Pose `0.000 mm` Drift)

![Royal Pony Assembled Quad 1080p60 4x MSAA Turntable Video (With & Without Clothed Rider)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_b_mount_pony_assembled_quad_1080p60.mp4)

![Royal Pony Bare Watertight Body 1080p60 4x MSAA Turntable Video (0 Cavities When Modular Fur/Tack Hidden)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_b_mount_pony_bare_body_turntable_1080p60.mp4)

### 1.3 High-Resolution Worst-Clearance Macros, `528×456` `Royal Stables` Card & 16-Frame Filmstrips

````carousel
![Macro Sheet A — Forelock/Ears, Front Chest-Collar Flanking, Neck-to-Pommel Gap & Seated Rider Full View](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_b_mount_pony_min_clearance_macro.png)
<!-- slide -->
![Macro Sheet B — Zero-Clip Boot-in-Stirrup Tread Contact, Snow-White-Blended Flared Cob Fetlocks & Saddle Thigh Clearance](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_b_mount_pony_min_clearance_macro_b.png)
<!-- slide -->
![Refreshed 528x456 HiDPI 4x MSAA Royal Stables Portrait Card (mount_pony.png)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_b_card_mount_pony.png)
<!-- slide -->
![16-Frame Uniform Assembled Quad Filmstrip (F000..F179)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_b_mount_pony_assembled_quad_1080p60_filmstrip_16f.png)
<!-- slide -->
![16-Frame Uniform Bare Watertight Body Filmstrip (F000..F179)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_b_mount_pony_bare_body_turntable_1080p60_filmstrip_16f.png)
````

### 1.4 Automated `G1–G35` & Independent `Gemini Carbon (High)` Gate B Scorecard
| Gate / Reviewer | Verdict | Verified Metrics |
| :--- | :---: | :--- |
| `headless_mount_audit.gd -- --v6-strict` | **PASS (`0`)** | `8,958 / 9,000` tris (`lod1 = 4,487 / 4,500`), `70` bones, `14` regional XPBD springs, `0` findings across `G1–G35` (`mount_lion` `0` regressions) |
| `bench8` (`1920×1080` `4× MSAA` Forward+) | **PASS (`0`)** | `8` mounts + `8` clothed riders: **`avg = 3.35 ms`**, `p95 = 3.78 ms`, `max = 3.92 ms` (`< 16.60 ms` 60 FPS budget) |
| `sprint-reviewer` (`Gemini Carbon (High)`) | **APPROVED** | `0` blockers, `0` untyped GDScript hits, frozen `base_princess.glb` SHA-256 intact, `export_vertex_color="ACTIVE"` verified |
| `asset-step-auditor` (`Gemini Carbon (High)`) | **APPROVED (`9.3–9.9`)** | `Motion_Stability: 9.9` · `Modular_Zero_Cavity: 9.7` · `Tack_Foreleg_Zero_Clip: 9.5` · `Head_Mouth_3D: 9.3` · `Eye_Ear_Placement: 9.6` · `Symmetry_UV_Surface: 9.3` |

---

## 2. `mount_horse`, `mount_unicorn` & `mount_kirin` — Hard Gate A Reference Package (`Alt FM2`)

Anchored on real-world equine, cervine, and East Asian *Qilin* anatomical & aerodynamic locomotion literature in [w3_gate_a_real_world_biomechanics_dossier.md](file:///C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_a_real_world_biomechanics_dossier.md) (§§4–7) and independently certified **`APPROVED_FOR_HUMAN_GATE_A` (`9.2–9.8 / 10`)** by `asset-step-auditor`.

### 2.1 Sheet A6 (v4) — `mount_horse` (`Royal Courser`) 4-Module Regal Warhorse Crest & Cascade Tail
Separates 4 clean `Alt FM2` modules over the watertight `X = 0` Courser body + conformal tack: **(A)** browband-safe `Swept Noble Forelock`, **(B)** long multi-tier `Layered Silk Neck Crest Mane` (`G24: >= +22 mm` pommel & rein corridor clearance), **(C)** `4×` sleek sport-horse `Pastern Feather Tufts` (`Y > 0`), and **(D)** full-length `3-Chain Royal Cascade S-Wave Tail`.

````carousel
![Sheet A6 (v4) — Royal Courser (mount_horse) Alt FM2 Orthographic Turnaround & 4-Module Separation](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_a_sheet6_horse_turnaround_v4.png)
<!-- slide -->
![Current In-Engine Baseline Card — mount_horse Before Alt FM2 Upgrade](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/baseline_card_mount_horse.png)
````

### 2.2 Sheet A7 (v3) — `mount_unicorn` (`Starhorn Unicorn`) 5-Module Horn-Parted Astral Silk Kit
Preserves `100%` unobstructed `X = 0` spiraled frontal horn base & gold bridle browband via 5 detached modules: **(A)** `Horn-Parted Twin-Curtain Silk Forelock` (`>= +12 mm` horn-socket ring clearance), **(B)** `Flowing Layered Ribbon Neck Crest Mane` (`+22 mm` pommel gap), **(C)** dainty `2-Tier Throat/Pectoral Dewlap Fur Tuft` strictly above the breastplate (`G24`), **(D)** `4×` classic `Cloven-Fetlock Feather Plumes` (`Y > 0`), and **(E)** `5-Lock Celestial Fountain S-Tail`.

````carousel
![Sheet A7 (v3) — Starhorn Unicorn (mount_unicorn) Alt FM2 Orthographic Turnaround & 5-Module Separation](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_a_sheet7_unicorn_turnaround_v3_1798617040716.jpg)
<!-- slide -->
![Current In-Engine Baseline Card — mount_unicorn Before Alt FM2 Upgrade](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/baseline_card_mount_unicorn.png)
````

### 2.3 Sheet A8 (v3) — `mount_kirin` (`Celestial Kirin`) 5-Module Sacred Flame-Cloud Fur & Mane Kit
Pairs East Asian *Qilin* cloud-scroll flame silhouette language with `0`-clip conformal tack clearance across 5 detached modules: **(A)** `Antler-Parted Flame-Crown Forelock & Cheek Whisker Locks` (100% clear of branched antlers, supraorbital eyes, and jaw), **(B)** `Upward-Licking Layered Flame-Scroll Neck Crest Mane` (`+24 mm` pommel gap), **(C)** `2-Tier Cloud-Scroll Pectoral Chest Fur Mantle` routed strictly above the breastplate (`0` swept-foreleg overlap), **(D)** `4×` upward-flicked `Sacred Flame Fetlock Tufts` behind cloven hooves, and **(E)** `Multi-Plume Royal Cloud-Flame Tail`.

````carousel
![Sheet A8 (v3) — Celestial Kirin (mount_kirin) Alt FM2 Orthographic Turnaround & 5-Module Separation](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_a_sheet8_kirin_turnaround_v3_1798617133260.jpg)
<!-- slide -->
![Current In-Engine Baseline Card — mount_kirin Before Alt FM2 Upgrade](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/baseline_card_mount_kirin.png)
````

### 2.4 Sheet A9 (v2) — Ground Trio `3×4` Gait, Headwind & Rear/Signature Clearance Matrix
Verifies `G19` forward-propulsion footfall (`d(fwd)/dt < 0` stance $\rightarrow$ `> 0` swing), opposing headwind (`←` against `→` travel) neck-crest billow outside the rein/pommel envelope, rotary gallop root-to-tip Cosserat S-wave phase lag, and `mount_kirin` `anim_signature` rear balance without saddle/rider clipping.

![Sheet A9 (v2) — Ground Trio (Royal Courser, Starhorn Unicorn, Celestial Kirin) 3x4 Locomotion & Aerodynamic Clearance Keyframes](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_a_sheet9_ground_trio_keyframes_v2.png)

---

> [!NOTE]
> **Decisions Requested to Proceed:**
> 1. **Hard Gate B (`mount_pony` — `Royal Pony`):** Do you approve the `Alt FM2` V6b 3D model, `1080p60` turntable videos, and clearance macros above so we can run **Gate C** (`1080p60` multi-angle gait/wind animation videos with clothed rider)?
> 2. **Hard Gate A (`mount_horse`, `mount_unicorn`, `mount_kirin`):** Do you approve **Sheets A6 (v4), A7 (v3), A8 (v3), and A9 (v2)** + [w3_gate_a_real_world_biomechanics_dossier.md](file:///C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_a_real_world_biomechanics_dossier.md) (§§4–7) so we can immediately build their 3D `Alt FM2` modular fur/mane rigs and `1080p60` Gate B model videos?
