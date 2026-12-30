---
name: studio-orchestration
description: >-
  Multi-agent studio orchestration playbook, model tier routing (Gemini Carbon High Director,
  Neon Medium Workhorses, Gemini Neon X-high Reviewers & Auditors for Antigravity work /
  Claude Opus 5.6 at max effort for Claude work), token-cost engineering, and Human Taste Gates
  for Princess Combat Racer.
---

# Princess Combat Racer — Multi-Agent Studio Orchestration Playbook

## 1. `/swarm` Initialization & Exact Model Pinning
> Claude directs the project (`CLAUDE.md`) and calls Neon with prompts that start with `DELEGATED TASK`. Do not start a swarm in such a run. This playbook is for conversations that the user starts in Antigravity.

When `/swarm` is invoked by the user:
1. Load the `swarm_pane` skill first (`C:\Users\aless\.gemini\antigravity\builtin\skills\swarm_pane\SKILL.md`) so the Swarm Overview UI displays the studio goal, work groups, and contact-sheet screenshot timeline.
2. Call `swarm(action="models", all=true)` once to verify the exact model strings matching:
   - Director (Coordinator): `Gemini Carbon (High)` (`gemini-4-carbon-high`)
   - Workhorses (`godot-dev`, `tech-art`, renderers): `Gemini Neon (Medium)` (`gemini-4-neon-medium`)
   - Sprint Reviewer (`reviewer`), Asset Step Auditor (`asset-step-auditor`), & Milestone Independent Auditor (`milestone-auditor`): **`Gemini Neon (XHigh)`** for work built by Antigravity; **`Claude Opus 5.6` at max effort** for work built by Claude.
3. **Token-Savvy Lazy Spawning:** Do NOT spawn `milestone-auditor` until a Milestone is actually ready for cold-context audit! Spawn only the active Sprint worker(s) (`tech-art` for Milestone 0; `godot-dev` + `tech-art` for Milestone 1) and `reviewer` when the first Sprint diff is ready.

| Studio Role | Agent Definition | `/swarm` Exact Model Pin | Subagent / `run_workflow` Pin | Cadence |
| :--- | :--- | :--- | :--- | :--- |
| **Game Director & Coordinator** | Main Coordinator | `Gemini Carbon (High)` | Host conversation (`Gemini Carbon (High)`) | Continuous |
| **Godot Engine / Shader / UI Workhorse** | `godot-workhorse` | `Gemini Neon (Medium)` | `flash` / `Gemini Neon (Medium)` | Per Sprint task |
| **3D Rigging / Blender / UV Mask Workhorse** | `tech-art-workhorse` | `Gemini Neon (Medium)` | `flash` / `Gemini Neon (Medium)` | Per Asset task |
| **Independent Tool-Less Asset Step Auditor** | `asset-step-auditor` | `Gemini Neon (XHigh)` (Antigravity work) / `Claude Opus 5.6` max effort (Claude work) | `Gemini Neon (XHigh)` (`read_file` ONLY) / `Claude Opus 5.6` max effort | Before EVERY Human Gate (A, B, C) |
| **Sprint Technical Reviewer** | `sprint-reviewer` | `Gemini Neon (XHigh)` (Antigravity work) / `Claude Opus 5.6` max effort (Claude work) | `Gemini Neon (XHigh)` / `Claude Opus 5.6` max effort | End of each Sprint |
| **Independent Milestone Auditor** | `milestone-auditor` | `Gemini Neon (XHigh)` (Antigravity work) / `Claude Opus 5.6` max effort (Claude work) | `Gemini Neon (XHigh)` / `Claude Opus 5.6` max effort | End of each Milestone ONLY |

> **Audit Model Routing Policy:**
> - **Antigravity Work:** All review and audit roles (`sprint-reviewer`, `asset-step-auditor`, `milestone-auditor`) MUST use **`Gemini Neon (XHigh)`** (`Gemini Neon X-high`), both in `/swarm` and via `invoke_subagent(..., Model="Gemini Neon (XHigh)")`.
> - **Claude Work:** All review and audit roles MUST use **`Claude Opus 5.6` at max effort**.
> - Workhorses use **`Gemini Neon (Medium)`** (`gemini-4-neon-medium`), and the swarm monitor uses **`Gemini Neon (Low)`** (`gemini-4-neon-low`).

## 2. Token-Cost Discipline (Strict)
1. **Context Slicing by Director:** The Director reads reference JPEGs (`docs/reference_art/*.jpg`) and full design docs once, then passes distilled `<80 line` technical briefs with exact target paths, uniforms, and invariants to workhorses.
2. **Zero Redundant Multimodal Reads:** Workhorses NEVER open `docs/reference_art/*.jpg` (~2–3 MB each) or `_archive_v1/*`.
3. **Reuse Active Workhorses:** Send follow-up iterations to an existing workhorse via `send_message` (or swarm `@mention`) when continuing the same file/module rather than cold-starting a new agent; spawn fresh context only when switching domains so stale context doesn't snowball.
4. **Compact Handoffs:** Subagents return `<40 line` summaries (changed files + headless CLI exit code + key metrics), never raw multi-hundred-line terminal dumps.
5. **Milestone-Only Cold-Context Audit:** Invoke `milestone-auditor` strictly once per Milestone after `sprint-reviewer` and headless tests are already green (using `Gemini Neon (XHigh)` for Antigravity work, or `Claude Opus 5.6` at max effort for Claude work).

## 3. First-Iteration AAA Quality Mandate, Pre-Implementation Anime Research & Human Taste Gates
### 3.0 First-Iteration Production Quality Bar (Zero Greyboxes / Zero Placeholders)
This is a flagship quality anime game. Every 1st iteration on **3D models, 2K painted/normal-mapped textures, biomechanical animations, cel-shaded materials, environment architecture/foliage, lighting, VFX, UI, and motion feel** MUST ship at final production craft matching `docs/reference_art/` and the `Royal Persona` / `Royal Stables` Creator stage:
1. **Strictly Forbidden:** `"Greybox first, art pass later"` plans, GDScript `BoxMesh`/`CylinderMesh`/`SphereMesh` architectural/prop/tree stand-ins, flat procedural grid/noise ground math without painted/normal-mapped textures, barren test planes, polygon horizon cutoffs, stiff placeholder animations, or single-light un-composed cameras.
2. **Mandatory Pre-Human Parity Audit:** Every new 3D asset, prop kit, animation, and assembled 3D environment scene MUST be rendered in Vulkan Forward+ and audited side-by-side against `docs/reference_art/` and the Princess Creator screen by `asset-step-auditor` (`>= 9.0/10`) and `sprint-reviewer` BEFORE reaching the human.

### 3.1 Standing Visual-First Planning Rule (Mandatory Before Any Visual Change)
Whenever planning or iterating on **anything that creates or modifies visuals** (facial features, hairstyles, outfits, mounts, shaders, lighting, UI chrome, or track art):
1. **Research Anime Visual Styles First:** Study authentic 2D/3D Anime cel-shading, silhouette language, calligraphy line-weight, and modern stylized game benchmarks (`Guilty Gear Strive`, `Granblue Fantasy: Relink`, `Genshin / Honkai`, `Blue Protocol`) before formulating proposals.
2. **Propose & Render Visual Alternatives for Human Selection:** Use `image-generator` (Nano-Banana, 1–2 concurrent requests max to avoid 503 rate limits) and/or preview renders to generate concrete, labeled visual reference sheets showing multiple alternatives **during the planning phase**. Embed them in the plan artifact and wait for the human to choose/critique **before** dispatching workhorses to build assets or mutate shaders.
3. **Always Render Visual Proof After Implementation:** Render multi-angle / close-up Forward+ contact sheets verifying every visual change against the user-selected reference.

### 3.2 Hard 3-Gate Per-Asset Video Review Lock & Milestone Human Taste Gates
1. **Strict Per-Asset Stop-Gates (`Gate A: References` → `Gate B: 3D Model Videos` → `Gate C: Animation Videos`):**
   - **Gate A (`NO MODELING BEFORE HUMAN REFERENCE REVIEW`):** Present all gathered real-world anatomical/locomotion video breakdowns + Nano Banana orthographic multiview turnarounds (bare body separated from modular mane/tack) + Nano Banana movement keyframe sheets to `asset-step-auditor` (`read_file` only) and then **STOP for human approval** before invoking Tripo MCP or Blender modeling.
   - **Gate B (`NO ANIMATIONS BEFORE HUMAN 3D MODEL VIDEO REVIEW`):** Pass automated zero-tolerance gates `G18–G19` & `G23–G26` (exact 3D triangle-triangle `0`-intersection wing-vs-body & tack-vs-all-limbs/torso/rider, locked Frame-0 camera + frozen-pose turntable `0.000 mm` bounce, articulated draconic `Jaw`/mouth, and 3D keratin eagle beak + supraorbital eyes), render fixed-timestep `60 FPS` `4× MSAA` Vulkan Forward+ `.mp4` 360° turntable & close-up videos **plus 16-frame uniform filmstrip PNGs (`*_filmstrip_16f.png`) and worst-clearance macro PNGs (`*_min_clearance_macro.png`)**, earn `asset-step-auditor` sign-off (`>= 9.0/10` on all 6 pillars) against Gate A references, and **STOP for human model video approval** before authoring animations.
   - **Gate C (`NO ASSET SIGN-OFF BEFORE HUMAN ANIMATION VIDEO REVIEW`):** Pass automated headless kinematic forward-propulsion, planted-foot `Idle` ground-lock (`<= 1.5 mm`, `0` elevator bounce), and 60-frame exact 3D triangle-triangle wing/tack/limb/rider zero-intersection gates (`G21–G25`), render fixed-timestep `60 FPS` `4× MSAA` multi-angle `.mp4` animation videos + 16-frame stride filmstrips + worst-clearance macros (`Side`, `Front 3/4`, `Rear 3/4`, `Close-Up Saddle/Girth/Wings`, bare & with clothed rider) for every clip on every model, earn `asset-step-auditor` sign-off, and **STOP for human animation video approval**.
2. **Milestone Human Taste & Asset Review Gates:**
   - **Milestone 0 (`base_princess.glb` + UV Masks + Toon Preview):** Proportions, anime face/eye appeal, morph extremes, and cel-shadow SDF sweep **before** locking the Master Skeleton.
   - **Milestone 1 (`Starter Modular Hair & Character Creator UI`):** Hair silhouette/bangs/physics feel and Character Creator UI/UX playtest.
   - **Milestone 3 V6 (`10-Mount Roster Overhaul & Biomechanical Video Sign-Off`):** Gate A reference package → Gate B multi-angle `.mp4` model turntables → Gate C multi-angle `.mp4` animation videos across all rebuilt/refined mounts (including modular `Mount_Mane` / `Mount_FurCollar` / fetlock / tail upgrades).
   - **Milestone 9 (`Sky-Wing Division Flying Mounts`):** `mount_winged_base.glb` across Pegasus, Griffin, Wyvern, and Dragon in active Sky-Cup flight mechanics.
