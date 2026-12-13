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

## 3. Human Taste & Asset Review Gates
Pause autonomous execution and present visual contact-sheet artifacts (`test_output/` copied to conversation artifact dir) for human feedback at:
1. **Milestone 0 (`base_princess.glb` + UV Masks + Toon Preview):** Proportions, anime face/eye appeal, 19 morph extremes, and cel-shadow SDF sweep **before** locking the Master Skeleton / moving deep into wardrobe.
2. **Milestone 1 (`Starter Modular Hair & Character Creator UI`):** Hair silhouette/bangs/physics feel and Character Creator UI/UX playtest.
