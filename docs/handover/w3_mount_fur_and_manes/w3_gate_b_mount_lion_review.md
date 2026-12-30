# Workstream W3 — Hard Gate B Model Review (Rev 2): Sun-Mane Royal Lion (`mount_lion`)

Per your feedback on the previous Gate B iteration (*"The Mane looks very underwhelming compared to how it should look (see your own attached plan)"*), we completely retired the procedural radial BMesh cone ring and rebuilt `mount_lion`'s mane and tail directly from the approved **`Sheet A3 (Rev 2)` (`Alt FM2`)** turnaround using a **full-volume Tripo HD v3.5 4-view multiview 3D sculpted Barbary Solar Mane** (`~2.15×` face-framing width `|X| ≈ 0.41 m`, 9-tuft polar **Sunburst Crown Crest**, sweeping dorsal profile shingles, deep sternum brisket V-cape down to `Z ≈ 0.43 m`, and 4-lock enveloping S-flame tail sheath) paired with a welded `50k`-tri **anisotropic `25:1` hair-flow advected V-tongue fur-relief bake** ([mount_lion_mane_detail.png](file:///c:/dev/princess_racer/assets/mounts/masks/mount_lion_mane_detail.png)).

The rebuilt asset passes **`headless_mount_audit.gd -- --v6-strict --filter=mount_lion`** with **`0` findings across `G1–G33`** (`8,790 / 9,000` tris) and has earned **`APPROVED_FOR_HUMAN_GATE_B`** (`>= 9.2 / 10` on every pillar) from the independent read-only `asset-step-auditor`.

> [!IMPORTANT]
> **Hard Gate B Stop (`AGENTS.md` §3 #7 Pillar 3 — NO ANIMATIONS BEFORE MODEL APPROVAL):** Execution on `mount_lion` stops here for your **Gate B Model Video Review** before any new Gate C fur/mane animation clips are authored. Our hourly background monitor (`task-1255`) remains active for `mount_pony` and `mount_alicorn`.

---

## 1. Before vs. After (`Rejected Procedural Cone Mane` → `Tripo HD v3.5 Sculpted 3-Tier Barbary Solar Mane`)

````carousel
![Before (Left 2×2: Rejected Procedural Radial Cone Spikes & Skimpy Chest Bib) vs. After (Right 2×2: Full-Volume Tripo HD v3.5 9-Tuft Sunburst Crown, 2.15× Face-Framing Barbary Mantle, Anisotropic Fur Flow, Deep V-Cape Brisket & Zero-Clip Outer Reins)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_b_mount_lion_before_vs_after.png)
<!-- slide -->
![Refreshed 2560×1440 2×2 Worst-Clearance & Mounted Clothed Princess Rider + Outer-Bowed Catenary Reins Macro (Vulkan Forward+ 4× MSAA)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_b_mount_lion_min_clearance_macro.png)
<!-- slide -->
![Approved Hard Gate A Reference — Sheet A3 (Rev 2): Sun-Mane Royal Lion Modular 3-Tier 360° Mane & Tail Tuft Turnaround](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_a_sheet3_lion_turnaround_v2_edit2_1798107449159.jpg)
<!-- slide -->
![Refreshed Royal Stables 3D Portrait Card — mount_lion.png (4× MSAA)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_b_mount_lion_card.png)
````

---

## 2. Deterministic `1080p60` (`4× MSAA` Vulkan Forward+) Gate B Model Turntable Videos & 16-Frame Filmstrips

### 2.1 Assembled `2×2` Synchronized Quad-View Turntable (`Side`, `Front 3/4`, `Rear 3/4`, `Head/Tack Close-Up`)
Camera `pos` / `center` / `fov` locked at Frame `0` with pose frozen at `t = 0.0` (`0.000 mm` vertical drift across all `180` frames):

![Assembled 2×2 Quad-View 1080p60 Turntable Video — Sun-Mane Royal Lion (Rebuilt Barbary Solar Mane)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_b_mount_lion_assembled_quad_1080p60.mp4)

![Assembled 2×2 Quad-View 16-Frame Uniform Filmstrip (F000–F179)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_b_mount_lion_assembled_quad_1080p60_filmstrip_16f.png)

### 2.2 Bare `Mount_Body` Watertightness & Clean Polar-Pelt UV Proof (`Mount_Mane` & `Mount_Tack` Hidden)
Proves `Mount_Mane` and `Mount_Tack` remain 100% separate modular meshes over a watertight, cavity-free (`0` holes), bilaterally symmetrical (`X = 0`) bare feline body:

![Bare Mount_Body 1080p60 Turntable Video — Watertightness & Clean UV Proof](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_b_mount_lion_bare_body_turntable_1080p60.mp4)

![Bare Mount_Body 16-Frame Uniform Filmstrip (F000–F179)](C:/Users/aless/.gemini/antigravity/brain/f28cf28a-9440-483d-b469-d550405bac52/w3_gate_b_mount_lion_bare_body_turntable_1080p60_filmstrip_16f.png)

---

## 3. Technical Summary, Automated `G1–G33` Audit & Independent `asset-step-auditor` Scorecard

### Key Re-Engineering Highlights
* **Tip-Preserving Full-Volume Tripo HD v3.5 Sculpt & 9-Tuft Polar Sunburst Crown ([bootstrap_canonical_mounts.py](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py), [PROVENANCE.md](file:///c:/dev/princess_racer/assets/mounts/mount_base/raw_seed/PROVENANCE.md)):**
  * Generated dedicated 4-view `#808080` orthographic hollow Barbary mane sheets from `Sheet A3 (Rev 2)` → reconstructed `50k`-tri symmetrical `tripo_v6_lion_mane_hi_sym.glb` (`01a2ac5d-f8f9-75e4-a0ac-ae1bdaead985`) → decimated with convex lock-apex protection into a watertight (`0`-boundary-edge), `X = 0`-symmetrical `2,180`-tri collar (`96.1%` outer fur triangles) + `196`-tri 4-lock enveloping S-flame tail sheath.
  * Sculpted 9 polar-fanning pointed **Tier-1 Sunburst Crown Crest** tufts (`0°, ±11°, ±26°, ±42°, ±58°`) rooting flush into the forehead skull behind the `Y = 1.027` golden browband, snugged the over-ear cradle while leaving front/outer ear pinnae 100% open, and recessed the submandibular jaw/bit-ring pocket `>= 11 cm` behind `ReinBit_L/R` for `G26` `65°` jaw gape clearance.
* **Anisotropic `25:1` Hair-Flow Fur Relief & V-Tongue 3-Tier Color Flow ([mount_lion_mane_detail.png](file:///c:/dev/princess_racer/assets/mounts/masks/mount_lion_mane_detail.png), [mount_lion.tres](file:///c:/dev/princess_racer/data/mounts/mount_lion.tres)):**
  * Baked `1024×1024` sRGB-calibrated fur-lock height relief + 24-ray overhang AO from the welded `50k` sculpt with `25:1` longitudinal hair-flow advection and V-tongue height warping (`z_eff`), producing radial golden-amber crown partings, continuous golden-ochre cheek fur ribbons, and plunging golden-cinnamon V-flame tongues over the deep roasted Barbary mahogany sternum brisket.
  * Zeroed `COLOR.a = 0.0` per-vertex across all hidden inner-cavity and jaw/ear cutout rims (with 1-ring outer fade and convex tip taper) for clean warm roasted-umber anime outlines (`0` black shards).
* **Posed & Unposed Zero-Clip Outer Catenary Reins ([mount_character.gd](file:///c:/dev/princess_racer/scripts/racing/mount_character.gd), [headless_mount_audit.gd](file:///c:/dev/princess_racer/tools/headless_mount_audit.gd)):**
  * Bowed `MountCatenaryReins` horizontally outward in front of the cheek ruff (`neck_clear_x = 0.455`, `p2_x_mul = 1.18`) and upgraded `G32e` to enforce exact **`0` triangle-triangle intersections** between `Mount_Mane` and `MountCatenaryReins` in **both** bind pose and posed `anim_idle(0.0)` with seated rider IK.

### Validation & Independent Gate B Scorecard (`asset-step-auditor` — Rev 5 `APPROVED_FOR_HUMAN_GATE_B`)

| Gate / Audit Pillar | Result / Score | Key Verified Metrics |
| :--- | :---: | :--- |
| `headless_mount_audit.gd -- --v6-strict --filter=mount_lion` | **PASS (`0` findings)** | `8,790 / 9,000` tris (`body=3,840, mane=2,208, tack=2,742`), `lod1=4,411 <= 4,500`, `68` bones, `0` NaNs, `G1–G33` all green |
| `1. Silhouette Volume, Regal Presence & Sheet A3 Fidelity` | **`9.3 / 10`** | `~2.15×` face-framing Barbary mantle, 9-tuft polar sunburst crown, sweeping dorsal shingles, deep V-cape brisket & S-flame tail |
| `2. Anime Cel-Shading, 3-Tier Color, Fur Detail & Outlines` | **`9.2 / 10`** | `25:1` anisotropic hair-flow ribbons, crisp front/rear crown partings, V-tongue brisket flames, `0` cheek blotches or black shards |
| `3. Bare Body Watertightness & Zero Tack/Ear/Jaw/Rein Clipping` | **`9.6 / 10`** | `0` bare-body cavities, exact `0` `Mount_Mane` vs `Mount_Tack` & posed/unposed `MountCatenaryReins` intersections, `G26` jaw gape free |
| `4. Turntable Video Determinism & Filmstrip Integrity (G25)` | **`10.0 / 10`** | `0.000 mm` vertical bounce/drift across all `180` frames (`60 FPS`) on both bare and assembled `2×2` quad turntables |

---

## 4. Parallel Mount Configurator Thread Monitor Status (`Every 60 Min`)

| Gate-A-Approved Target Mount | Parallel Thread (`Milestone 3: Mount Configurator`) Status | W3 `Alt FM2` Fur & Mane Status |
| :--- | :--- | :--- |
| **`mount_lion` (`Sun-Mane Royal Lion`)** | Base body & tack clean (`G1–G33` passing) | **Rebuilt & ready for your Hard Gate B Model Review above** |
| **`mount_pony` (`Royal Meadow Pony`)** | Open base-body findings (`G33a`, `G19`) on Mount Configurator thread (untouched) | Queued on hourly monitor (`task-1255`) |
| **`mount_alicorn` (`Astral Sovereign Alicorn`)** | Open wing findings (`G23`, `G22`) on Mount Configurator thread (untouched) | Queued on hourly monitor (`task-1255`) |
