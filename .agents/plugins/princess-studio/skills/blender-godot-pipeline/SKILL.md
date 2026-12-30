---
name: blender-godot-pipeline
description: >-
  Local Windows CLI paths, headless Godot 4.7 and Blender 5.3 execution recipes,
  and deterministic visual turntable/contact-sheet rendering commands for Princess Combat Racer.
---

# Local Blender 5.3 & Godot 4.7 Headless Pipeline Runbook

## 1. Local Toolchain Paths (Windows / `pwsh`)
- **Godot CLI (`4.7.stable.official`):** `godot` (resolves via `C:\Users\aless\bin\godot.cmd` to `Godot_v4.7-stable_win64_console.exe`).
- **Blender CLI (`5.3.0` with Python 3.13 + NumPy 2.3):**
  ```powershell
  $Blender = "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe"
  ```

## 2. Canonical Headless Commands
- **Import & Compile Check (run after adding any `.glb`, `.gdshader`, `.tres`, or `.gd`):**
  ```powershell
  godot --headless --import
  godot --headless --quit
  ```
- **Sprint 0.1 — Bootstrap Canonical Base Princess:**
  ```powershell
  & "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --python-exit-code 1 `
    --python tools/blender_mcp/bootstrap_canonical_princess.py -- `
    --seed assets/characters/princess_base/raw_seed/seed_vroid_v1.vrm `
    --out-blend assets/characters/princess_base/base_princess_cage.blend `
    --out-glb assets/characters/princess_base/base_princess.glb
  ```
- **Sprint 0.2 — Bake Canonical UV Masks (`2048x2048` Linear PNGs):**
  ```powershell
  & "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --python-exit-code 1 `
    assets/characters/princess_base/base_princess_cage.blend `
    --python tools/blender_mcp/bake_canonical_uv_masks.py -- `
    --out-dir assets/characters/princess_base/masks --resolution 2048
  ```
- **All checks, one line per result (logs in `test_output/check_logs/`):**
  ```powershell
  python tools/run_checks.py --scope all      # or fast, character, mounts, world, shaders
  python tools/run_checks.py --only headless_fit_test
  ```
- **Headless Fit & UV Audits:**
  ```powershell
  godot --headless --script res://tools/headless_fit_test.gd
  godot --headless --script res://tools/headless_uv_mask_audit.gd
  ```
- **Headless Mount Audit (`G1–G38` Zero-Tolerance Symmetry, Clean-UV, Exact Triangle-Triangle Wing/Tack/Limb Clipping, Zero-Bounce & Facial Anatomy Gates):**
  ```powershell
  godot --headless --script res://tools/headless_mount_audit.gd -- --v6-strict
  ```
- **Visual Render Parity, Fixed-Timestep `60 FPS` `.mp4` Video Capture + Mandatory 16-Frame Filmstrips & Worst-Clearance Macros (Gates B & C):**
  Note: `--headless` uses the Dummy rendering driver (no 3D pixels). Gate B turntables MUST lock camera `pos`/`center`/`fov` at Frame 0 with pose frozen (`t = 0.0`, `MountAliveModifier3D` paused); Gate C animations step at fixed `dt = 1/60 s`, and every `.mp4` MUST emit paired `*_filmstrip_16f.png` and `*_min_clearance_macro.png` sheets for `asset-step-auditor`:
  ```powershell
  # Gate B (models), Gate C (animations), close-ups. --mode=all makes still pictures only.
  godot --rendering-driver vulkan --script res://tools/render_mount_cards_and_sheets.gd -- --mode=video-models --mount=<ids> --out-dir=test_output/<name>
  godot --rendering-driver vulkan --script res://tools/render_mount_cards_and_sheets.gd -- --mode=video-anims --with-rider=true --mount=<ids> --out-dir=test_output/<name>
  godot --rendering-driver vulkan --script res://tools/render_mount_cards_and_sheets.gd -- --mode=macros --mount=<ids> --out-dir=test_output/<name>
  ```
