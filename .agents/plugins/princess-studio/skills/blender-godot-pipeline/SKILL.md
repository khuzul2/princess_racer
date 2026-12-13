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
  & "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background `
    --python tools/blender_mcp/bootstrap_canonical_princess.py -- `
    --seed assets/characters/princess_base/raw_seed/seed_vroid_v1.vrm `
    --out-blend assets/characters/princess_base/base_princess_cage.blend `
    --out-glb assets/characters/princess_base/base_princess.glb
  ```
- **Sprint 0.2 — Bake Canonical UV Masks (`2048x2048` Linear PNGs):**
  ```powershell
  & "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background `
    assets/characters/princess_base/base_princess_cage.blend `
    --python tools/blender_mcp/bake_canonical_uv_masks.py -- `
    --out-dir assets/characters/princess_base/masks --resolution 2048
  ```
- **Headless Fit & UV Audits:**
  ```powershell
  godot --headless --script res://tools/headless_fit_test.gd
  godot --headless --script res://tools/headless_uv_mask_audit.gd
  ```
- **Visual Render Parity Check (when GPU viewport renders are needed):**
  Note: `--headless` uses the Dummy rendering driver (no 3D pixels). To capture actual Forward+ AgX toon-shaded screenshots/contact sheets via Godot CLI without manual UI interaction, omit `--headless` and run a self-quitting capture scene/script:
  ```powershell
  godot --rendering-driver vulkan res://scenes/tools/visual_capture.tscn -- --quit-after-capture
  ```
  (Or render deterministic Workbench/EEVEE orthographic turnaround previews from `base_princess_cage.blend` during Sprint 0.1 geometry review.)
