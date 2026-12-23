# Canonical Base Seed Provenance (`seed_vroid_v1.vrm`)

- **Local File:** `assets/characters/princess_base/raw_seed/seed_vroid_v1.vrm`
- **Upstream Source:** Pixiv VRoid Studio official sample avatar `HairSample_Female.vrm`
- **Download URL:** `https://raw.githubusercontent.com/madjin/vrm-samples/master/vroid/beta/HairSample_Female.vrm`
- **Download Date:** `2026-12-13`
- **File Size:** `17,518,216 bytes`
- **SHA-256:** `ADFD242317AAABC773F31F7FFF7B013979FBB5BAA47E97427A78913D9CB4E979`
- **Embedded License Metadata (VRM JSON `extensions.VRM.meta`):**
  - `title`: `"HairSample_Female"`
  - `licenseName`: `"CC0"` (Creative Commons Zero 1.0 Universal — Public Domain Dedication)
  - `commercialUssageName`: `"Allow"`
  - `allowedUserName`: `"Everyone"`
- **Format & Normalization Note:**
  - The raw seed is authored in **VRM 0.0** (`extensions.VRM`, 54 humanoid bones, T-pose, bundled hair/clothing/shoes).
  - `tools/blender_mcp/bootstrap_canonical_princess.py` deterministically strips all seed hair, clothing, and shoes, retains only the intact watertight anime female body (`Body_00_SKIN`) and all 9 anime facial surfaces, normalizes the rig to the **canonical VRM 1.0 55-bone humanoid core** (renaming `Thumb1/2/3` to `ThumbMetacarpal/Proximal/Distal` and synthesizing `Jaw`) plus the **44 pre-reserved Canonical Cloth Cage bones** (`99` total bones), bakes a `35°` A-pose at exact `1.63000 m` height, refines body/face topology to `14,000–16,000 quads` (`<= 32,000 tris`), and exports `assets/characters/princess_base/base_princess.glb`.
  - `raw_seed/.gdignore` prevents Godot from importing the raw seed file into the runtime project.
