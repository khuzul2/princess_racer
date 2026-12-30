# Mounts Configurator & V6/V7 Pipeline Handover Guide (Thread `d989851d`)

**Handover Date:** `2026-12-30`  
**Owner Thread:** `d989851d-eeb2-4310-a18a-8a2765a18a3b` (Mounts Configurator, Sky Division Polish & Ground Gait V7 Rules/Runtime)  
**Parallel Sibling Thread:** `f28cf28a-9440-483d-b469-d550405bac52` (Workstream B — Modular Mount Fur, Manes, Collars & Fetlocks `Alt FM2`)

---

## 1. Human Gate Approval Status (All 10 Mounts — Gates A, B, C)

| # | Mount | ID | Division | Gate A (References) | Gate B (3D Model Video) | Gate C (Animation Video) | Current State & Open Blockers |
| :---: | :--- | :--- | :--- | :---: | :---: | :---: | :--- |
| 1 | **Sun-Mane Royal Lion** | `mount_lion` | Ground (Elite) | **APPROVED** | **APPROVED** | **APPROVED** | **EXEMPT & LOCKED** per user directive #49 Point 8. Do **NOT** modify `mount_lion.glb` or include in `G36–G38` without asking the user first (see §3 delta list below). |
| 2 | **Meadowbrook Pony** | `mount_pony` | Ground | **APPROVED** | **APPROVED** *(base + W3 FM2)* | **PENDING (Redo Required)** | Must redo `anim_idle`, `anim_move_slow`, `anim_move_fast` under new V7 gait rules (`G25`, `G36–G38`) before Gate C video presentation. |
| 3 | **Royal Courser** | `mount_horse` | Ground | **APPROVED** | **PENDING** *(W3 FM2 staged in `f28cf28a`)* | **PENDING (Redo Required)** | Old gaits had stiff pelvis (`0 cm`, `1.2°`), `77%` hoof slide, & earlier front-leg deformation feedback. Must redo under V7 gait rules (`G25`, `G36–G38`). |
| 4 | **Starlight Unicorn** | `mount_unicorn` | Ground | **APPROVED** | **PENDING** *(W3 FM2 staged in `f28cf28a`)* | **PENDING (Redo Required)** | Old gaits had stiff pelvis (`1.7 cm`, `1.9°`), `73.9%` slide, & earlier hind-leg folding feedback. Must redo under V7 gait rules (`G25`, `G36–G38`). |
| 5 | **Jade Kirin** | `mount_kirin` | Ground (Elite) | **APPROVED** | **PENDING** *(W3 FM2 staged in `f28cf28a`)* | **PENDING (Redo Required)** | Old gaits had stiff pelvis (`1.7 cm`, `1.9°`), `80.8%` slide. Must redo under V7 gait rules (`G25`, `G36–G38`). |
| 6 | **Celestial Pegasus** | `mount_pegasus` | Sky | **APPROVED** | **PENDING** *(v1 rejected for wing clipping)* | **PENDING** | `G1–G35` = `0` errors in Godot `--v6-strict`. **Open:** `headless_fit_test.gd` `Gate P6d` missed by `7 mm` (`WingElbow |x| = 0.293 < 0.300 m` on frame 5), wing feathers need reference-matched polish, and fresh `1080p60` videos + cold-context audit still needed. |
| 7 | **Astral Alicorn** | `mount_alicorn` | Sky (Elite) | **APPROVED** *(incl. W3 Gate A)* | **PENDING** *(v1 rejected for wing clipping)* | **PENDING** | `G1–G35` = `0` errors in Godot `--v6-strict`. Needs final wing feather polish + fresh `1080p60` videos + cold-context audit before Human Gate B/C. |
| 8 | **Suncrest Griffin** | `mount_griffin` | Sky | **APPROVED** *(+ Option GB1 beak/eye)* | **PENDING** *(v1 rejected; Neon XHigh REJECTED)* | **PENDING** | `G1–G35` = `0` errors automated, **REJECTED visually by cold-context auditor** (`sky_neon_xhigh_audit_findings.md`): detached wing roots, narrow ribbon wings clipping rider, featureless cone head/no feathered ruff, floating tack/reins, flank seam, dangling flight legs. |
| 9 | **Tempest Wyvern** | `mount_wyvern` | Sky | **APPROVED** *(+ Option DM1 jaw)* | **PENDING** *(v1 rejected; Neon XHigh REJECTED)* | **PENDING** | `G1–G35` = `0` errors automated, **REJECTED visually by cold-context auditor** (`sky_neon_xhigh_audit_findings.md`): floating dorsal saddle gap, loose girth/breastplate, missing ribcage plagiopatagium, wing-through-rider on downstroke/roar, basic cone snout/horns, neck UV cream band, dangling flight legs. |
| 10 | **Sovereign Dragon** | `mount_dragon` | Sky (Elite) | **APPROVED** *(+ Option DM1 jaw)* | **PENDING** *(v1 rejected; Neon XHigh REJECTED)* | **PENDING** | `G1–G35` = `0` errors automated, **REJECTED visually by cold-context auditor** (`sky_neon_xhigh_audit_findings.md`): missing ribcage plagiopatagium + idle origami wing self-intersection + dive/hover wing-through-rider, floating muzzle gold wire & zig-zag breastplate, pancake saddle, flat sticker eyes/balloon head without tongue/gums/ventral scutes, asymmetric bare tail hook. |

### Approved Global Design Selections (Do Not Regress)
- **Stylization:** `Style A — Noble Royal Anime` (`references/approved_style_a_mount_alternatives.jpg`)
- **Elite Terrestrial Slots:** Both `Jade Kirin` + `Sun-Mane Royal Lion` (`references/approved_elite_terrestrial_kirin_lion.jpg`)
- **Shader Architecture:** `ALT 3` / `Option B: Sculptural Hybrid Cel + Form-Wrap & Baked ILM` + `Option F2` Princess Face SDF + `Option T1` Terminator-Gated Surface Micro-Grain (`6` surface textures + `10` coat patterns including wings) (`plans/anime_3d_lighting_and_rendering_analysis.md`, `plans/mounts_leg_skinning_and_coat_textures_plan.md`)
- **UI & Lighting Coherence:** `Style 1 — Refined Royal Glass`, `Option B — 3-Tab Royal Stables Atelier`, 1:1 shared Atmosphere/Lighting/Wind/Graphics presets between `Royal Persona` and `Royal Stables`
- **Tack & Anatomy Choices:** `Option S1` Contoured Royal Cavalry Saddle + `Option H2` Streamlined Forehead Diadem Bridle + `Option GB1` Aquiline Hooked Raptor Beak (Griffin) + `Option DM1` Fanged Anime Draconic Jaw (Dragon & Wyvern) + `Option L1` Lion Mane + `Option M3` Species-Tailored Fur/Manes (with `Alt FM2` modular meshes from Workstream B)
- **Division Split:** User confirmed `Option 1 (Clean Split)` — deliver Ground and Sky cleanly without cross-contaminating finished mounts.

---

## 2. Priority 1 Next Step — Ground Gait V7 Implementation (`mount_pony`, `mount_horse`, `mount_unicorn`, `mount_kirin`)

### What Is Already Implemented & Verified (`--check-only` EXIT 0)
1. **Rules & Auditor Specs Updated:** `AGENTS.md` (§3.7 Pillars 3–4) and `.agents/plugins/princess-studio/agents/asset-step-auditor.md` updated with `G25` (`<= 1.5 mm` planted feet, `<= 20.0 mm` Pelvis breathing), anti-stiff-pelvis `G20`/`G24` rule, `G36`, `G37`, `G38`, and `mount_lion` exemption.
2. **Automated Gates Added & Live-Tested (`tools/headless_mount_audit.gd`):**
   - `G25`: raised `Pelvis` Y limit `2.0 mm -> 20.0 mm`; kept foot lock `<= 1.5 mm`.
   - `G36`: `anim_move_fast` Pelvis heave `[15..25] cm × (back_h / 1.45)`, trunk pitch `[8..15°]`, spine flexion `>= 3°`, `Scapula >= 4°`, `Neck/Head >= 5°`; `anim_move_slow` Pelvis heave `>= 4 cm × scale`, trunk `>= 2.5°`, neck `>= 3°`.
   - `G37`: runtime `update_motion_visuals()` stride-rate proportionality + hoof slide `<= 10%` in `anim_move_slow`, `<= 25%` at top speed in `anim_move_fast` (`<= 35%` for `mount_pony`).
   - `G38`: seated rider `Head` world pitch swing `<= 5.0°`, gallop knee absorption `>= 12.0°`, head bounce `<= 72%` of mount Pelvis heave.
   - `mount_lion`: explicitly skipped with `G36-G38 INFO` log. Verified live: `mount_lion` passes `0` errors; old `mount_horse` fails `G36`/`G37`/`G38` cleanly.
3. **Runtime Stride Playback & Rider Stabilization (`scripts/racing/mount_character.gd`):**
   - `_measure_ground_gait_stride_speeds()` measures authored stride length at load time.
   - `update_motion_visuals()` computes `raw_scale = (speed_mps / stride_m) * clip_dur` (capped smoothly at `3.35 Hz` Pony / `2.85 Hz` others) rather than share of top speed.
   - `RiderSeatedModifier3D` + `_sync_rider_equestrian_suspension()` absorb `85%` of gallop heave (`±14.5 cm`) and `72%` of trot heave via hips/knees with IK-locked stirrups, plus world-space vestibulo-ocular stabilization on `Neck` (`42%`) + `Head` (`100%` remainder) targeting `<= 5.0°` head pitch.

### Measured Ground Baseline vs. V7 Targets (`scripts/measure_ground_gaits.gd` & `scripts/measure_ground_bones.gd`)

| Mount | `back_h` (`scale = h/1.45`) | `top_speed` | Fast Hips Target (`aim`) | Fast Slide Limit | Old Baseline (`anim_move_fast`) | Planned V7 Clip Params (`120f` divisors) |
| :--- | :---: | :---: | :---: | :---: | :--- | :--- |
| `mount_pony` | `1.016 m` (`0.701`) | `17.6 m/s` | `10.5..17.5 cm` (`14.0 cm`) | `<= 35%` | hips `1.0 cm`, trunk `2.0°`, travel `0.37 m`, slide `72.2%` | slow `30f` (`beta=0.38`, `L=0.58 m`); fast `20f` (`beta=0.185`, `L=0.76 m` -> `21.8%` slide) |
| `mount_horse` | `1.578 m` (`1.088`) | `19.6 m/s` | `16.3..27.2 cm` (`21.8 cm`) | `<= 25%` | hips `0.0 cm`, trunk `1.2°`, travel `0.51 m`, slide `77.0%` | slow `40f` (`beta=0.38`, `L=0.96 m`); fast `24f` (`beta=0.21`, `L=1.32 m` -> `8.6%` slide) |
| `mount_unicorn` | `1.527 m` (`1.053`) | `19.2 m/s` | `15.8..26.3 cm` (`21.1 cm`) | `<= 25%` | hips `1.7 cm`, trunk `1.9°`, travel `0.55 m`, slide `73.9%` | slow `40f` (`beta=0.38`, `L=0.94 m`); fast `24f` (`beta=0.21`, `L=1.28 m` -> `9.5%` slide) |
| `mount_kirin` | `1.339 m` (`0.923`) | `20.6 m/s` | `13.9..23.1 cm` (`18.5 cm`) | `<= 25%` | hips `1.7 cm`, trunk `1.9°`, travel `0.52 m`, slide `80.8%` | slow `40f` (`beta=0.38`, `L=0.86 m`); fast `24f` (`beta=0.18`, `L=1.06 m` -> `18.5%` slide) |

### Exact Next Implementation Step
1. Add `--upgrade-ground-gaits-v7` (`upgrade_ground_gaits_v7_inplace`) to `tools/blender_mcp/bootstrap_canonical_mounts.py`:
   - Set `bpy.context.scene.render.fps = 60` **BEFORE** `bpy.ops.import_scene.gltf(...)` (critical so `anim_signature` stays at 60 FPS!).
   - Preserve ALL meshes (`Mount_Body`, `Mount_Tack`, `Mount_Mane`, `Mount_FurCollar`, `Mount_Fetlocks`), `*Dyn*` bones, sockets, UV masks, and `anim_signature` untouched.
   - Ensure `Mount_Tack` (non-`Head`) carries exact barycentric pure-torso (`Pelvis/Spine_01..03/Chest`) weights matching underlying `Mount_Body` ribcage skin (scrub any mid-barrel `FrontThigh/RearThigh/Shin` bleed on `Mount_Body`) so saddle, shabrack, girth, and breastplate ride `14–22 cm` heave and `11.6°` pitch with `G20 <= 3 mm` and `G24 = 0`.
   - Use analytic sagittal 2-bone foreleg IK (carpus forward `+Y`) and 3-segment reciprocal hindleg IK (stifle forward `+Y`, hock backward `-Y`) to lock `anim_idle` hooves `<= 0.5 mm` (`Pelvis` breathing `~11 mm <= 20 mm`), and drive flat-ground `Z = 0` constant-velocity stance + C1 swing arcs (capped `< belly_z - 0.085 m` for `G32c`) in `anim_move_slow` & `anim_move_fast`.
   - Sync `assets/mounts/mount_base/mount_base.glb` from `mount_horse.glb`.
2. Run Blender `--verify-all`, `godot --headless --import`, `export_rider_envelopes.gd`, `headless_mount_audit.gd --v6-strict --dump-hits`, and `headless_fit_test.gd` (`Gate P6g`).
3. Render `1080p60` Gate C animation videos + 16-frame filmstrips + macros for `mount_pony`, `mount_horse`, `mount_unicorn`, `mount_kirin`, pass cold-context `asset-step-auditor` (`Claude Opus 5.6` max effort for Claude work), and present to the user alongside the `mount_lion` delta report below.

---

## 3. Point 8 Report — `mount_lion` Delta List (DO NOT MODIFY WITHOUT USER APPROVAL)

`mount_lion` (`Sun-Mane Royal Lion`) is **Human-Approved at Gates A, B, and C** and explicitly exempt from `G36–G38`. Exact measured current values (`back_h = 1.183 m`, `scale_h = 0.816`, `top_speed = 21.0 m/s`) vs. what it would need if the user chooses to apply the new rules to it later:

| Clip / Metric | Current Approved `mount_lion` | Would Need Under V7 Ground Rules |
| :--- | :--- | :--- |
| `anim_idle` | Pelvis `0.0 mm`, paws `0.0 mm` | Optional subtle breathing/weight shift (`~8–12 mm <= 20.0 mm`) while keeping paws locked `<= 1.5 mm` |
| `anim_move_slow` (`7.3 m/s`) | Hips `0.0 cm`, trunk `0.0°`, travel `0.57 m`, stance `33%`, slide `73.5%` | Hips `>= 3.3 cm` (`~6 cm`), trunk `>= 2.5°` (`~4.5°`), `Scapula`/`Neck` motion, planted travel `~0.95 m` -> `<= 10%` slide |
| `anim_move_fast` (`21.0 m/s`) | Hips `0.0 cm`, trunk `4.6°`, travel `0.60 m`, stance `30%`, slide `74.8%` | Hips `12.2–20.4 cm` (`~16 cm`), trunk `8°–15°` (`~11.5°`), active feline lumbar flexion + `Scapula`/`Neck`, planted travel `~1.30 m` at `~20%` stance (`2.5–2.8 Hz`) -> `<= 25%` slide |
| Tack & Rider (`G20/G24/G38`) | Passes static-pelvis `G20/G24` | Body-following barycentric tack weights under `16 cm / 11.5°` feline rotary gallop + `G38` rider hip/knee absorption (`>= 12°`) & head pitch `<= 5.0°` |

---

## 4. Priority 2 Backlog — Sky Division Remediation

1. **`mount_pegasus` `Gate P6d` (`headless_fit_test.gd`):** Raise `anim_move_fast` `WingShoulder` `_rz_f0` (`15.0 -> 19.0`) and `ry = 6.0 - 34.0*w0` to clear the `7 mm` corridor miss (`0.293 -> >= 0.300 m`) while keeping `Gate P6f` & `--v6-strict` at `0` errors.
2. **Visual Remediation of `mount_wyvern`, `mount_griffin`, `mount_dragon`:** See full verbatim auditor reports in [`sky_neon_xhigh_audit_findings.md`](sky_neon_xhigh_audit_findings.md) (continuous ribcage plagiopatagium with zero elbow gap, flush dorsal saddle/girth/bridle, sculpted Griffin eagle head/ruff & Dragon/Wyvern jaw/tongue/ventral scutes, aerodynamic flight leg tuck, rider downstroke wing clearance).
3. Re-render all 5 Sky mounts (`bare_body_turntable`, `assembled_quad`, all 4 clips + 16f filmstrips + macros) and pass cold-context `asset-step-auditor` before Human Gate B/C review.

---

## 5. Canonical Commands

```powershell
# Blender 5.3 deterministic build / verify (always pass --python-exit-code 1)
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --python-exit-code 1 `
  --python tools/blender_mcp/bootstrap_canonical_mounts.py -- --verify-all --only=mount_pony,mount_horse,mount_unicorn,mount_kirin

# Godot 4.7 import + fresh rider envelopes + full V6/V7 strict audit
godot --headless --import
godot --headless --script res://tools/export_rider_envelopes.gd -- --mount=mount_pony,mount_horse,mount_unicorn,mount_kirin
godot --headless --script res://tools/headless_mount_audit.gd -- --v6-strict --dump-hits --mount=mount_pony,mount_horse,mount_unicorn,mount_kirin,mount_lion

# Mounted rider & combat clearance check (Gate P6d / P6f / P6g)
godot --headless --script res://tools/headless_fit_test.gd

# Ground gait metrics quick diagnostic
godot --headless --script res://docs/handover/mounts_configurator/scripts/measure_ground_gaits.gd

# 1080p60 Gate B/C video + 16-frame filmstrip + worst-clearance macro capture (Vulkan Forward+)
godot --rendering-driver vulkan --script res://tools/render_mount_cards_and_sheets.gd -- `
  --mode=video-anims --with-rider=true --mount=mount_pony,mount_horse,mount_unicorn,mount_kirin --out-dir=test_output/ground_v7_videos
godot --rendering-driver vulkan --script res://tools/render_mount_cards_and_sheets.gd -- `
  --mode=macros --mount=mount_pony,mount_horse,mount_unicorn,mount_kirin --out-dir=test_output/ground_v7_videos
```
