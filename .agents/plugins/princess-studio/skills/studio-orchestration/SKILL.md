---
name: studio-orchestration
description: >-
  Multi-agent studio orchestration playbook, model tier routing (Gemini Carbon High Director,
  Neon Medium Workhorses, Neon Extra High Reviewer, Claude Opus 5.5 High Milestone Auditor),
  token-cost engineering, and Human Taste Gates for Princess Combat Racer.
---

# Princess Combat Racer — Multi-Agent Studio Orchestration Playbook

## 1. `/swarm` Initialization & Exact Model Pinning
When `/swarm` is invoked by the user:
1. Load the `swarm_pane` skill first (`C:\Users\aless\.gemini\antigravity\builtin\skills\swarm_pane\SKILL.md`) so the Swarm Overview UI displays the studio goal, work groups, and contact-sheet screenshot timeline.
2. Call `swarm(action="models", all=true)` once to verify the exact model strings matching:
   - Director (Coordinator): `Gemini 4 Carbon (High)`
   - Workhorses (`godot-dev`, `tech-art`): `Neon (Medium)`
   - Sprint Reviewer (`reviewer`): `Neon (Extra High)`
   - Milestone Independent Auditor (`opus-auditor`): `Claude Opus 5.5 (High)`
3. **Token-Savvy Lazy Spawning:** Do NOT spawn `opus-auditor` until a Milestone is actually ready for cold-context audit! Spawn only the active Sprint worker(s) (`tech-art` for Milestone 0; `godot-dev` + `tech-art` for Milestone 1) and `reviewer` when the first Sprint diff is ready.

| Studio Role | Agent Definition | `/swarm` Exact Model Pin | Subagent / `run_workflow` Fallback | Cadence |
| :--- | :--- | :--- | :--- | :--- |
| **Game Director, Coordinator & Final Auditor** | Main Coordinator | `Gemini 4 Carbon (High)` | Host conversation (`Gemini Carbon (High)`) | Continuous |
| **Godot Engine / Shader / UI Workhorse** | `godot-workhorse` | `Neon (Medium)` | `flash` | Per Sprint task |
| **3D Rigging / Blender / UV Mask Workhorse** | `tech-art-workhorse` | `Neon (Medium)` | `flash` | Per Asset task |
| **Independent Tool-Less Asset Step Auditor** | `asset-step-auditor` | `Neon (Extra High)` | `pro` / `inherit` (`read_file` ONLY) | After EVERY Step (1–6) of 3D Modeling & Animation |
| **Sprint Technical Reviewer** | `sprint-reviewer` | `Neon (Extra High)` | `pro` | End of each Sprint |
| **Independent Milestone Auditor** | `milestone-auditor` | `Claude Opus 5.5 (High)` | `inherit` / `pro` | End of each Milestone ONLY |

> **Platform Note on Exact Model Pinning:**
> - Antigravity's native **`/swarm`** mode (`swarm` tool `action: "add"`, `model: "<display name>"`) supports pinning exact cross-family models (`Neon (Medium)`, `Neon (Extra High)`, `Claude Opus 5.5 (High)`) and sleeps idle workers at **zero token cost**.
> - Standard **`invoke_subagent` / `run_workflow`** calls inside a non-swarm conversation only accept tier aliases (`flash_lite`, `flash`, `pro`, `inherit`). When operating outside `/swarm`, route workhorses to `flash`, sprint review to `pro`, and milestone audit to `inherit`/`pro` (or notify the user to start/resume with `/swarm` when exact cross-model Claude Opus 5.5 auditing is required).

## 2. Token-Cost Discipline (Strict)
1. **Context Slicing by Director:** The Director reads reference JPEGs (`docs/reference_art/*.jpg`) and full design docs once, then passes distilled `<80 line` technical briefs with exact target paths, uniforms, and invariants to workhorses.
2. **Zero Redundant Multimodal Reads:** Workhorses NEVER open `docs/reference_art/*.jpg` (~2–3 MB each) or `_archive_v1/*`.
3. **Reuse Active Workhorses:** Send follow-up iterations to an existing workhorse via `send_message` (or swarm `@mention`) when continuing the same file/module rather than cold-starting a new agent; spawn fresh context only when switching domains so stale context doesn't snowball.
4. **Compact Handoffs:** Subagents return `<40 line` summaries (changed files + headless CLI exit code + key metrics), never raw multi-hundred-line terminal dumps.
5. **Milestone-Only Opus Audit:** Invoke `milestone-auditor` strictly once per Milestone after `sprint-reviewer` and headless tests are already green.

## 3. Pre-Implementation Anime Research, Visual Alternatives & Human Taste Gates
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
   - **Milestone 3 V6 (`10-Mount Roster Overhaul & Biomechanical Video Sign-Off`):** Gate A reference package → Gate B multi-angle `.mp4` model turntables → Gate C multi-angle `.mp4` animation videos across all rebuilt/refined mounts (*Note: final AAA hair/fur/mane rendering & wind physics port tracked as Open Cross-Thread Task pending Princess Hair R&D conversation*).
   - **Milestone 9 (`Sky-Wing Division Flying Mounts`):** `mount_winged_base.glb` across Pegasus, Griffin, Wyvern, and Dragon in active Sky-Cup flight mechanics.
