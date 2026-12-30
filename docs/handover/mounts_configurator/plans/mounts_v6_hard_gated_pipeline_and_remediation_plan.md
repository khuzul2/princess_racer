# Mounts V6 Master Remediation Plan — Revision 2 (Gate B Re-Iteration & Zero-Tolerance QA Gates `G23–G26`)

> [!IMPORTANT]
> **Gate B v1 Marked `NO PASS` — Strict Pipeline Stop Enforced & Stricter QA Gates Codified:**
> Per your review of `mounts_v6_gate_b_model_video_package.md`, **Gate B remains strictly closed (`0` Gate C animation work started)**. We performed a line-by-line forensic audit of all 6 defects you flagged, identified why both our automated validator (`G20`) and video auditor (`asset-step-auditor`) missed them, permanently codified **Zero-Tolerance Automated Gates `G23–G26` + Mandatory 16-Frame Filmstrip & Worst-Clearance Macro Auditor Rules** into [AGENTS.md](file:///c:/dev/princess_racer/AGENTS.md#L124-L155), [AI_AGENT_ASSET_GUIDE.md](file:///c:/dev/princess_racer/docs/AI_AGENT_ASSET_GUIDE.md#L95-L125), [asset-step-auditor.md](file:///c:/dev/princess_racer/.agents/plugins/princess-studio/agents/asset-step-auditor.md#L25-L78), [studio-orchestration/SKILL.md](file:///c:/dev/princess_racer/.agents/plugins/princess-studio/skills/studio-orchestration/SKILL.md#L50-L55), and [blender-godot-pipeline/SKILL.md](file:///c:/dev/princess_racer/.agents/plugins/princess-studio/skills/blender-godot-pipeline/SKILL.md#L43-L56), and generated concrete **visual design options** below for your review before rebuilding and re-submitting Gate B v2.

---

## 1. Forensic Root-Cause Analysis of All 6 Gate B Review Comments

Every single issue you caught in the `1080p60` videos traced directly to an exact bug in [bootstrap_canonical_mounts.py](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py) or [render_mount_cards_and_sheets.gd](file:///c:/dev/princess_racer/tools/render_mount_cards_and_sheets.gd) — and exposed an exact gap in our previous QA harness:

| # | Your Gate B Review Finding | Exact Root Cause Found in Code | Why Previous QA & Video Auditors Missed It | Permanent Structural Engineering Fix |
| :--- | :--- | :--- | :--- | :--- |
| **1** | **Lion, Griffin, Dragon & Wyvern "Jump Up and Down" While Turning Around / Staying `IDLE`** *(Lion mane acknowledged on hold for hair pass)* | **Triple Compounding Bug:**<br>**(a) Per-Frame Live AABB Camera Re-Framing:** [render_mount_cards_and_sheets.gd](file:///c:/dev/princess_racer/tools/render_mount_cards_and_sheets.gd#L197-L220) (`_frame_mount` at [L1127](file:///c:/dev/princess_racer/tools/render_mount_cards_and_sheets.gd#L1127) & [L1156](file:///c:/dev/princess_racer/tools/render_mount_cards_and_sheets.gd#L1156)) recomputed `mount_char.get_visual_aabb()` **on every single yaw frame** of the 360° turntable, shifting `cam.position.y`, `center.y`, and `cam.fov` vertically every frame!<br>**(b) Variable Wall-Clock `save_png` Jitter:** `AnimationPlayer` (`anim_idle`) and [mount_alive_modifier_3d.gd](file:///c:/dev/princess_racer/scripts/racing/mount_alive_modifier_3d.gd#L66-L108) ran on real wall-clock `delta` while `img.save_png()` blocked `100–250 ms`/frame, stepping `anim_idle` in erratic jumps.<br>**(c) Unplanted Whole-Body `Pelvis` Elevator Bounce in `anim_idle`:** [bootstrap_canonical_mounts.py](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py#L4561) (`pb["Pelvis"].location = (0, 0, 0.012 * s)`) translated the root `Pelvis` up and down by `24 mm` peak-to-peak with rigid child legs and **zero IK foot ground lock**, levitating all 4 paws/hooves/talons off the floor and into the floor even when standing still in `IDLE`! | LLM `.mp4` video tokenization samples sparse keyframes (`~1–2 fps`), aliasing `60 Hz` vertical camera/pelvis jitter, and no headless check tested turntable camera constancy or `anim_idle` foot ground lock. | **1. Locked Frame-0 Turntable Camera & Frozen Pose:** Compute union AABB **once before Frame 0**, lock `cam_pos`/`look_target`/`fov` immutable across all 180 turntable frames, and freeze pose at `t = 0.0` (`AnimationPlayer.pause()`, `MountAliveModifier3D` paused) for Gate B model turntables; step Gate C animation captures by deterministic fixed `dt = 1/60 s`.<br>**2. True Planted-Foot `anim_idle` (`0` Elevator Bounce):** Lock `Pelvis.location.z = 0.0` and counter-solve limb joints so **all ground-contact hooves/paws/talons stay planted within `<= 1.5 mm` of `Y = 0`** while `Chest` ribcage, `Neck`, `Head`, `Ears`, and `Tail` breathe naturally.<br>**3. Automated Gate `G25` + 16-Frame Filmstrip Proof.** |
| **2** | **Suncrest Griffin: Misplaced Eyes & "Beak Looks Like Part of the Body, Not a Proper Beak"** | In [bootstrap_canonical_mounts.py](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py#L1823-L1864), comment `# Keep Griffin's unified body 100% mat_mount_body` literally stretched smooth body snout vertices forward (`+45 mm`) and painted yellow `B=1` mask onto them — **zero 3D cere step, zero keratin material/outline separation, zero upper-vs-lower beak mouth cleft**! Meanwhile [L1859-L1860](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py#L1859-L1860) fired a lateral ray at `z = p_hd.z + 0.10 * hl`, landing low on the rounded cheek instead of under an aquiline brow ridge. | Small quad-panel framing made yellow vertex tint read superficially as a beak without checking 3D rhamphotheca separation or jaw gape. | **Sculpted 3D Keratin Raptor Beak & Supraorbital Eye Rework (`Option GB1` vs `GB2` below):**<br>• Carve a sharp **`+7 mm` 3D anatomical cere step** separating white feathered face from a dedicated **3D hooked keratin upper maxilla (`rhamphotheca`) + separate articulated lower mandible (`Jaw` bone)** on `mat_mount_accents` (distinct hard keratin specular, dark inner oral cavity & tongue).<br>• Relocate eyes up & forward (`z = p_hd.z + 0.22 * hl`, `32°` forward-angled predator gaze) tucked tightly beneath the sculpted overhanging feathered supraorbital brow shelf (`G26`). |
| **3** | **Sovereign Dragon: "No Mouth / Proper Jaw So the Face Is Very Basic — Rework Head With Proper Anime-Style Mouth"** | `tripo_remesh_model(quad=true, face_limit=2800)` welded the upper and lower jaws of `tripo_v6_dragon_hexapod_quad.glb` into a single solid closed cone, and [bootstrap_canonical_mounts.py](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py#L1805-L1822) left the snout un-split (`0` mouth cleft, `0` oral cavity, `0` teeth, `0` vertices weighted to `Jaw`). | Auditor checked horn silhouette and body scales without requiring a `Closed vs 20° Open-Jaw` facial macro check. | **3D Articulated Anime Draconic Jaw & Mouth Rework (`Option DM1` vs `DM2` below):**<br>• Split & sculpt upper maxillary lip ridge + **hinged 3D lower mandible bound to `Jaw` (`>= 60` verts)** along an expressive S-curve anime labial commissure.<br>• Build recessed dark crimson oral cavity, draconic tongue, and clean stylized ivory anime canine/fang row — expressive when closed and fierce when articulated (`0°..22°` `Jaw` rotation verified by `G26`). |
| **4** | **Tempest Wyvern: Misplaced Eyes + "No Mouth / Proper Jaw So the Face Is Very Basic — Rework Head With Proper Anime-Style Mouth"** | Same fused quad-remesh snout (`0` mouth/jaw), PLUS [bootstrap_canonical_mounts.py](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py#L1816-L1818) computed `sk_z = max(p_hd.z, p_mz.z) + hl_w * 0.14`, firing the eye ray too high onto the narrow dorsal snout/crest slope instead of an angled orbital pocket above the upper jaw. | Lack of close-up True Profile + Front Orthographic head macro sheet allowed dorsal-slope eye placement and closed snout cone to slip past. | **3D Articulated Anime Draconic Jaw/Mouth + Recessed Supraorbital Eye Socket (`Option DM1` vs `DM2` below):**<br>• Full split upper maxilla + hinged `Jaw` lower mandible, oral cavity, tongue & stylized anime fangs matching Dragon.<br>• Sculpt a recessed **forward-angled (`30°`) supraorbital eye socket** directly beneath the aerodynamic brow horn ridge and `>= +24 mm` above the upper lip margin (`G26`). |
| **5** | **Celestial Pegasus & Astral Alicorn (+ All Flyers): "Wings Are Clipping Passing Through the Body — Make 100% Sure All Wings Are Solid and Can't Clip"** | [bootstrap_canonical_mounts.py](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py#L1890) embedded `WingShoulder` `-22 mm` inside the upper ribcage and [L4596](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py#L4596) rotated the flat un-cambered `1.85 m` avian wing `-16°` backward around `+Z`, sweeping the broad trailing secondary & covert feathers medially **straight through the wider ribcage barrel, croup, and hindquarters**. Zero wing-vs-body triangle intersection tests existed! | Neither `--verify-all` nor `headless_mount_audit.gd` checked `Wing` triangles against `Mount_Body` triangles. | **3-Layer Solid Wing-Body Exclusion Architecture (`All 5 Flyers`):**<br>**1.** Exterior dorsal-scapular **Wing-Boss** socket + **outward-cambered folded wing arch** (`>= +35 mm` lateral clearance corridor outside barrel, saddle & hindquarters).<br>**2.** Blender **60-Frame BVH Solid De-Penetration & Medial Joint-Limit Solver** across rest + all 4 clips.<br>**3.** Runtime `MountWingBodyGuard` angular clamp in `MountCharacter` + **Automated Gate `G23` (Exact Moller-Trumbore 3D Triangle-Triangle `0`-Intersection Proof)**. |
| **6** | **Unicorn & Equines/Kirin/Pony: "The Bar Below the Body Is Now Clipping With the Front Leg — Find a Structural Solution Making Clipping 100% Impossible"** | In [bootstrap_canonical_mounts.py](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py#L3465-L3495), `y_girth = p_s.y + 0.05` placed the girth forward right behind the foreleg elbow, and [L3489-L3492](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py#L3489-L3492) forced `gp.z = min(gp.z, belly_z - 0.028..-0.034)` (`+11 mm` thickness = a **`39 mm` hanging rigid bar below the belly**!). When `FrontThigh`/`FrontShin` folded backward in stride, the upper foreleg smashed straight through that hanging bar! | **`G20` explicitly filtered `Mount_Body` down to torso-only vertices (`Pelvis/Spine/Chest >= 0.65`)**, completely ignoring `FrontThigh`/`FrontShin` leg triangles! | **3-Layer Impossible-to-Clip Saddle & Tack Architecture (`All 10 Mounts`):**<br>**1. Zero Hanging Bars — Flush `+3 mm` Conformal Second-Skin Heart-Girth:** Delete `belly_z - 0.028` hanging bar logic! Hug the ribcage at `+2.5..3.5 mm` (`4 mm` strap) with **100% identical barycentric bone weights copied from the underlying `Mount_Body` triangle**.<br>**2. 60-Frame 4-Limb Swept-Volume Exclusion Envelope:** Compute the union BVH of all 4/6 limbs across all 60 frames of `Idle/Trot/Gallop/Rear` (`+15 mm` safety margin) and route girth, breastplate, flaps & stirrups **strictly aft/outside the limb swept volume**.<br>**3. Automated Gate `G24` (Exact 3D Triangle-Triangle `Mount_Tack`-vs-Torso+ALL-Limbs+Wings+Rider `0`-Intersection Gate)**. |

---

## 2. Visual Alternatives & Structural Architecture Blueprints (For Your Selection)

Per `AGENTS.md §1.3 & §6.3`, we generated dedicated visual design alternatives and structural blueprints before touching any 3D meshes so you can pick the exact facial/beak styling you prefer.

### 2.1 Suncrest Griffin (`mount_griffin`) — 3D Keratin Beak & Supraorbital Eye Options (`Option GB1` vs `Option GB2`)

![Suncrest Griffin 3D Keratin Beak & Supraorbital Eye Rework Options — Option GB1 vs Option GB2](C:/Users/aless/.gemini/antigravity/brain/d989851d-eeb2-4310-a18a-8a2765a18a3b/v6_gate_b_v2_griffin_beak_eye_options_1797671884311.jpg)

* **Option GB1 (Recommended — Noble Aquiline Hooked Raptor Beak + Fierce Supraorbital Brow Eye):**
  * **True 3D Rhamphotheca Separation:** Replaces the smooth yellow-tinted body cone with a dedicated 3D amber-gold keratin upper hooked maxilla (`mat_mount_accents`) + separate hinged 3D lower mandible (`Jaw` bone), set off from the white facial plumage by a crisp **`+7 mm` 3D anatomical cere step** and cel-outline crease.
  * **Supraorbital Raptor Gaze:** Relocates the golden jewel eyes upward and forward (`32°` predator convergence) directly underneath a sculpted overhanging feathered supraorbital brow shelf behind the cere.
* **Option GB2 (Armored Sovereign Falcon Tomial-Tooth Beak + Deep Gold-Ringed Eye):**
  * Adds a notched falcon *tomial tooth* step along the upper beak cutting edge, darker burnished bronze-gold keratin shading, and sharper swept ear-tuft crests.

---

### 2.2 Sovereign Dragon (`mount_dragon`) & Tempest Wyvern (`mount_wyvern`) — Articulated Anime Mouth/Jaw & Eye Placement Options (`Option DM1` vs `Option DM2`)

![Sovereign Dragon & Tempest Wyvern Articulated Anime Mouth/Jaw & Eye Placement Options — Option DM1 vs Option DM2](C:/Users/aless/.gemini/antigravity/brain/d989851d-eeb2-4310-a18a-8a2765a18a3b/v6_gate_b_v2_dragon_wyvern_mouth_options_1797671890361.jpg)

* **Option DM1 (Recommended — Noble Fanged Anime Draconic Jaw):**
  * **Expressive Closed & Open 3D Anime Jaw:** Carves an S-curve anime labial mouth cleft splitting the upper snout from a true 3D hinged lower mandible (`Jaw` bone). When closed (`Idle` / regal poise), clean sculpted upper lip margins and subtle interlocking ivory canine fang tips give unmistakable anime personality; when open (`15°–22°` in signature roar / flight), it reveals clean stylized anime teeth, a dark crimson inner oral cavity, and a sculpted draconic tongue.
  * **Tempest Wyvern Supraorbital Jewel Eye Fix:** Carves a deep forward-angled (`30°`) supraorbital eye socket tucked directly beneath the Wyvern's sharp brow crest and cleanly above the upper maxillary jaw ridge.
* **Option DM2 (Armored Beaked-Scale Draconic Jaw):**
  * Shapes the anterior upper snout tip into an armored horn-plated draconic beak-hook (`Monster Hunter` Rathalos/ Kushala style) with serrated tomial plate margins, recessed inner fangs, and heavier lower chin scutes.

---

### 2.3 Structural Zero-Clipping Architecture — Solid Wings (`5/5` Flyers) & Swept-Limb Flush Tack (`10/10` Mounts)

![Structural Zero-Clipping Architecture — Solid Wing-Body Exclusion & Flush Heart-Girth Swept-Leg Envelope](C:/Users/aless/.gemini/antigravity/brain/d989851d-eeb2-4310-a18a-8a2765a18a3b/v6_gate_b_v2_zero_clipping_architecture_1797671913181.jpg)

1. **Structural Solid Wing-Body Exclusion (`Pegasus`, `Alicorn`, `Griffin`, `Wyvern`, `Dragon`):**
   * **Dorsal-Scapular Wing-Boss + Outward Camber:** Wings mount to a sculpted dorsal-scapular boss (`0` root gap) while the folded/gliding wing chord curves outward around the barrel contours inside a guaranteed **`+35 mm` Lateral Clearance Corridor** outside the ribcage, saddle skirts, croup, and hindquarters.
   * **60-Frame BVH De-Penetration Solver + Runtime `MountWingBodyGuard`:** Both at Blender build time (across rest + all 60 frames of every clip) and at Godot runtime (inside `MountCharacter` after animations + `MountAliveModifier3D`), medial wing adduction is hard-clamped against the body's signed-distance/angular envelope so wings are **physically solid and incapable of passing through the body**.
2. **Structural Impossible-to-Clip Saddle, Girth & Accessories (`All 10 Mounts`):**
   * **60-Frame 4-Limb Swept-Volume Exclusion Zone:** In Blender, we pose `Mount_Body` across all 60 frames of `Idle`, `Trot`, `Gallop`, and `Rear`, unite every deformed triangle of `FrontThigh`, `FrontShin`, `FrontFoot`, `RearThigh`, `RearShin`, and `RearFoot` into a **3D Swept-Limb Exclusion BVH (`+15 mm` margin)**, and forbid any `Mount_Tack` geometry (girth, breastplate, saddle flaps, stirrup leathers/irons) from entering that volume.
   * **Flush `+3 mm` Conformal Second-Skin Heart-Girth:** Seated aft in the true anatomical girth groove behind the foreleg elbow sweep, hugging the ribcage at `+2.5..3.5 mm` (`0` hanging underbelly bars!) with **100% identical barycentric bone weights** transferred from the underlying `Mount_Body` triangles (`0` differential skin-vs-strap motion).
   * **Rider & Garment Envelope Clearance:** Saddle seat bowl, cantle, pommel, side flaps, and stirrup irons are simultaneously verified against the mounted `base_princess.glb` + dress cage (`0` rider thigh, pelvis, or skirt intersections).

---

## 3. Stricter QA Auditor-Agent & Automated Quality Gates (Already Codified in Repo Rules)

To ensure neither an automated script nor an AI auditor can **ever again** sign off on jumping videos, clipping wings, foreleg-clipping girth bars, or basic mouthless/painted-beak heads, we have locked **two new layers of defense** into [AGENTS.md](file:///c:/dev/princess_racer/AGENTS.md), [AI_AGENT_ASSET_GUIDE.md](file:///c:/dev/princess_racer/docs/AI_AGENT_ASSET_GUIDE.md), and [asset-step-auditor.md](file:///c:/dev/princess_racer/.agents/plugins/princess-studio/agents/asset-step-auditor.md):

```mermaid
flowchart TD
    B1["Blender 5.3 Deterministic Build: 3D Beak / Articulated Anime Jaw + Cambered Wing-Boss + 60f Swept-Limb Flush Tack + Planted-Foot Idle"] --> G["Headless Zero-Tolerance Gates G18-G26 (Hard EXIT 1 Blockers)"]
    G -->|"G23: Exact Moller-Trumbore Wing-vs-Body/Saddle/Rider > 0 Hits"| FAIL["AUTOMATIC HARD FAIL (EXIT 1 — Block Auditor & Human Submission)"]
    G -->|"G24: Exact Moller-Trumbore Tack-vs-Torso/ALL-4-Limbs/Rider > 0 Hits"| FAIL
    G -->|"G25: Turntable Cam Variance > 0 OR Idle Foot Drift > 1.5 mm"| FAIL
    G -->|"G26: Missing Articulated Jaw (>=60 verts, 20-deg Open) OR Non-3D Beak/Bad Eyes"| FAIL
    G -->|"ALL G18-G26 = 0 VIOLATIONS"| V1["Fixed-Timestep (dt=1/60s, Frame-0 Cam Locked) 1080p60 .mp4 + 16-Frame Filmstrip PNG + Worst-Clearance Macro PNG"]
    V1 --> AUD["Independent asset-step-auditor (Reads .mp4 + 16f Filmstrip + Worst-Clearance/Jaw-Open Macros)"]
    AUD -->|"Any of 6 Pillar Scores < 9.0/10"| B1
    AUD -->|"All 6 Pillars >= 9.0/10"| HB["HUMAN GATE B v2 REVIEW (1080p60 .mp4 + Diagnostic Macros)"]
```

### 3.1 Four New Zero-Tolerance Automated Gates in `headless_mount_audit.gd` (`G23–G26`)
1. **`G23` — Exact 3D Triangle-Triangle Solid Wing Gate (`All 5 Flyers`):**
   * Runs spatial-hashed **Moller-Trumbore 3D triangle-triangle intersection** across rest pose and all `60` frames of all `4` clips (`Idle`/folded, `Hover`, `Soar`, `Dive`) testing every `Wing` triangle against every triangle of `Mount_Body` (barrel, croup, neck, hindquarters, all limbs), `Mount_Tack`, and the seated clothed Princess. **`> 0` intersecting triangle pairs = `EXIT 1`**.
2. **`G24` — Exact 3D Triangle-Triangle `Mount_Tack` / Accessories vs ALL Limbs, Torso & Rider Gate (`All 10 Mounts`):**
   * Replaces torso-only `G20` with full-mesh **Moller-Trumbore 3D triangle-triangle intersection** across rest pose and all `60` frames of all `4` clips testing every `Mount_Tack` triangle (girth, breastplate, shabrack, saddle, flaps, stirrups, bridle/diadem) against **ALL `Mount_Body` triangles (explicitly including `FrontThigh`, `FrontShin`, `FrontFoot`, `RearThigh`, `RearShin`, `RearFoot`!)**, `Wings`, and seated clothed `base_princess.glb`, plus asserting `min_z(girth) >= belly_z - 0.008 m` (`0` hanging underbelly bars). **`> 0` intersecting triangle pairs = `EXIT 1`**.
3. **`G25` — Turntable Frame-Lock & `anim_idle` Planted-Foot Zero-Bounce Gate (`All 10 Mounts`):**
   * Asserts Gate B turntable renders keep `cam.global_position`, `look_target`, and `cam.fov` invariant (`0.0000` variance, frozen `t = 0.0` pose = `0.000 mm` vertical jump while revolving), AND asserts that across all `60` frames of `anim_idle` + live `MountAliveModifier3D`, every weight-bearing hoof/paw/talon stays planted within **`<= 1.5 mm` of `Y = 0`** (`0` whole-body `Pelvis` elevator bobbing).
4. **`G26` — Facial Anatomy Completeness Gate (`Griffin`, `Dragon`, `Wyvern` & Roster Eye Audit):**
   * Asserts `Dragon` and `Wyvern` have `>= 60` lower-mandible/chin/fang vertices weighted to `Jaw`, interior oral-cavity geometry, and `0` self-intersections/tearing across a `0° → 20°` `Jaw` opening sweep; asserts `Griffin` has a dedicated 3D hooked beak (`mat_mount_accents` surface + `>= 6 mm` 3D cere step + articulated lower mandible `Jaw`); and verifies forward-lateral supraorbital eye normal & socket bounds across all mounts.

### 3.2 Anti-Aliasing Multi-Frame Evidence Rule for `asset-step-auditor`
* Because raw `.mp4` ingestion can skip intermediate frames, `render_mount_cards_and_sheets.gd` will now automatically output alongside every `.mp4`:
  1. **`*_filmstrip_16f.png`:** 16 consecutive/uniform frames on a fixed horizontal reference gridline proving `0.0 px` vertical jumping or foot levitation at a glance.
  2. **`*_min_clearance_macro.png`:** High-resolution `1:1` macro close-ups captured at the **exact mathematical minimum-clearance frame** for (a) Underbelly Girth vs Folded Foreleg, (b) Folded Wing vs Barrel/Hindquarters, and (c) True Profile + 3/4 Head (`Closed` & `20° Jaw-Open`).
* `asset-step-auditor` is now contractually required ([asset-step-auditor.md](file:///c:/dev/princess_racer/.agents/plugins/princess-studio/agents/asset-step-auditor.md#L25-L78)) to inspect **all three** files and score all 6 pillars (`Motion_Stability_Zero_Bounce`, `Wing_Solid_Zero_Clip`, `Tack_Foreleg_Belly_Zero_Clip`, `Head_Mouth_Jaw_Beak_3D`, `Eye_Supraorbital_Placement`, `Symmetry_UV_Surface`); **any single pillar `< 9.0/10` forces immediate `REJECTED_ITERATE`**.

---

## 4. Gate B v2 Execution Sequence (Upon Your Approval of This Plan)

1. **Step 1 — Implement `G23–G26` & Fixed-Timestep / Locked-Camera `.mp4` + Filmstrip/Macro Harness (`godot-core` / `godot-ui`):**
   * Fix `_render_video_models` and `_render_video_anims` in [render_mount_cards_and_sheets.gd](file:///c:/dev/princess_racer/tools/render_mount_cards_and_sheets.gd) (Frame-0 locked union-AABB camera, frozen `t = 0.0` pose on Gate B turntables, fixed `dt = 1/60 s` stepping on Gate C animations, auto-emission of `*_filmstrip_16f.png` + `*_min_clearance_macro.png`).
   * Add `MountWingBodyGuard` + `Idle` ground-plant safeguard in [mount_character.gd](file:///c:/dev/princess_racer/scripts/racing/mount_character.gd) / [mount_alive_modifier_3d.gd](file:///c:/dev/princess_racer/scripts/racing/mount_alive_modifier_3d.gd).
   * Implement exact Moller-Trumbore 3D triangle-triangle gates `G23–G26` in [headless_mount_audit.gd](file:///c:/dev/princess_racer/tools/headless_mount_audit.gd) (confirming they initially **FAIL `EXIT 1`** on the old meshes to prove test teeth!).
2. **Step 2 — Structural Blender 5.3 Rework Across All Affected Mounts (`tech-art` in [bootstrap_canonical_mounts.py](file:///c:/dev/princess_racer/tools/blender_mcp/bootstrap_canonical_mounts.py)):**
   * **Griffin:** Sculpt your chosen 3D keratin hooked beak (`Option GB1` or `GB2`) with `+7 mm` cere step, articulated lower mandible (`Jaw`), and fierce forward-angled supraorbital eyes.
   * **Dragon & Wyvern:** Sculpt your chosen 3D articulated Anime draconic jaw & mouth (`Option DM1` or `DM2` — split maxilla/mandible, oral cavity, tongue, stylized fangs, `Jaw` skinning) + Wyvern recessed supraorbital eye sockets.
   * **All 5 Flying Mounts (`Pegasus`, `Alicorn`, `Griffin`, `Wyvern`, `Dragon`):** Exterior dorsal-scapular wing-boss + `+35 mm` outward-cambered wing arch + 60-frame BVH solid wing-body de-penetration solver (`0` wing-body intersections).
   * **All 10 Mounts (`Unicorn`, `Horse`, `Pony`, `Kirin`, `Lion`, `Pegasus`, `Alicorn`, `Griffin`, `Wyvern`, `Dragon`):** 60-frame 4-limb swept-volume exclusion envelope + flush `+3 mm` aft heart-girth conformal wrap (`0` hanging belly bars, `100%` barycentric `Mount_Body` skin weights, `0` foreleg/belly/rider intersections) + planted-foot `anim_idle` (`0` whole-body `Pelvis` elevator bounce).
   * *(Lion `Mount_Mane` remains cleanly modular and untouched on its tracked hold for the Princess Hair R&D port.)*
3. **Step 3 — `G1–G26` Headless Green Gate → `1080p60` `.mp4` + 16f Filmstrip + Worst-Clearance Macro Capture → Independent `asset-step-auditor` Audit → Human Gate B v2 Submission:**
   * Re-render all `1080p60` bare & assembled `.mp4` turntables + paired diagnostic sheets, pass independent `asset-step-auditor` sign-off (`all 6 pillars >= 9.0/10`), verify 8-racer `< 16.6 ms` frame budget, and **STOP for your Gate B v2 review**.

---

## 5. Decisions Requested to Proceed With Gate B v2

1. **Suncrest Griffin 3D Beak & Eye Option (Section 2.1):**
   * **Option GB1 (Recommended):** Noble Aquiline Hooked Raptor Beak + Fierce Supraorbital Brow Eye
   * **Option GB2:** Armored Sovereign Falcon Tomial-Tooth Beak + Deep Gold-Ringed Eye
2. **Sovereign Dragon & Tempest Wyvern Articulated Anime Mouth/Jaw Option (Section 2.2):**
   * **Option DM1 (Recommended):** Noble Fanged Anime Draconic Jaw (S-curve anime lip cleft, interlocking stylized ivory fangs, crimson oral cavity & hinged `Jaw`)
   * **Option DM2:** Armored Beaked-Scale Draconic Jaw (horn-plated tomial beak-tip + recessed inner fangs)
3. **Structural Zero-Clipping Architecture & `G23–G26` Strict QA Gates (Sections 2.3 & 3):**
   * Confirm proceeding with the **Cambered Wing-Boss + BVH Solid Wing Exclusion (`G23`)**, **60-Frame Swept-Limb Envelope + Flush `+3 mm` Second-Skin Heart-Girth (`G24`)**, **Frame-0 Locked Turntables + Planted-Foot Zero-Bounce Idle (`G25`)**, and **16-Frame Filmstrip + Worst-Clearance Macro Auditor Protocol**?
