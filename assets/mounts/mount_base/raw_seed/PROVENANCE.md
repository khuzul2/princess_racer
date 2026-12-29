# Mount Base Raw Seeds — Provenance & Per-File CC0 1.0 License Ledger

All **10** base creature `.glb` files in `assets/mounts/mount_base/raw_seed/` are **real, upstream, artist-sculpted and artist-rigged 3D creature `.glb` models** verified per-file under **Creative Commons Zero (CC0 1.0 Universal — Public Domain Dedication)**, supplemented in **V5** by **4 owner-authorized modular studio 3D seeds** generated through the enforced **6-Step Nano Banana 3 → Tripo MCP HD v3.5 (`v3.5-20261108`, `detailed`, `delight=true`) → Blender 5.3 Pipeline** (`AGENTS.md` §3.7) and audited at every step by the independent read-only `asset-step-auditor`.

> **Import Guard:** `.gdignore` is present in this directory so Godot never imports raw seed files into `res://.godot/`.

## Upstream Sources & Per-File License Audit

1. **Quaternius — Ultimate Animated Animals & Ultimate Dinosaurs** (hosted via `trebeljahr/quaternius-showcase`, branch `main`)
   - **Author:** Tomás Laulhé (Quaternius)
   - **License Verification:** CC0 1.0 Universal (Public Domain) — all Quaternius packs are explicitly released as CC0 (`https://quaternius.com`).
2. **Mesh2Motion — Open-Source 3D Creature Rigs & Animations** (`Mesh2Motion/mesh2motion-app` + `Mesh2Motion/mesh2motion-assets`, branch `main`)
   - **Author:** Scott Petrovic / Mesh2Motion contributors
   - **License Verification:** Verified against `Mesh2Motion/mesh2motion-app/LICENSE-CC0.MD`, `Mesh2Motion/mesh2motion-assets/LICENSE` (CC0 1.0 Universal), AND `Mesh2Motion/mesh2motion-app/src/lib/RigConfig.ts`:
     - `RigConfig.ts` (`create_variation`) defaults every variation without an explicit `license` override to `CC0`.
     - **Confirmed Pure CC0 1.0:** `horse/model.glb` (base rig), `dragon/model.glb` (base rig), `bird/variations/eagle.glb` (`eagle: { display_name: 'Bald Eagle' }` — no license override, pure CC0), `bird/animations/flap.glb` (pure CC0), and `dragon/animations/fly-flap.glb` (pure CC0).
     - **Removed Non-CC0 File:** `fox/variations/cat.glb` (`m2m_cat.glb`) was **removed** after per-file verification in `RigConfig.ts` revealed `cat: { display_name: 'Carrot', attribution: 'David Revoy', license: 'CC-BY' }`. Family C (`mount_lion`) and Family D hindquarters (`mount_griffin`) use pure CC0 `quaternius_wolf.glb` (sculpted into feline anatomy in Blender 5.3).

## Seed Inventory & SHA-256 Checksums (10/10 Pure CC0 1.0)

| Local File | Species Family Role | Source Repository & Exact Download URL | Verified License | Size (Bytes) | SHA-256 |
| :--- | :--- | :--- | :--- | ---: | :--- |
| `quaternius_horse.glb` | **Family A (Equines):** `mount_unicorn`, `mount_alicorn` (rigged + 13 anims) | `https://raw.githubusercontent.com/trebeljahr/quaternius-showcase/main/public/glb/animals_pack/Horse.glb` | CC0 1.0 (Quaternius) | 682,356 | `fbddb2c97179eca896ec69c985cd9cc74540484510776c400df64e088e9f2414` |
| `quaternius_donkey.glb` | **Family A (Equines — Stocky):** `mount_pony` (stocky build, rigged + 13 anims) | `https://raw.githubusercontent.com/trebeljahr/quaternius-showcase/main/public/glb/animals_pack/Donkey.glb` | CC0 1.0 (Quaternius) | 667,168 | `79cbb14d88a2ca416a858f72dbca81e4280d62e00245116deec28902a08d5cd3` |
| `m2m_horse.glb` | **Family A (Equines — Clean Quad Mesh):** `mount_horse`, `mount_pegasus` (56-bone rig) | `https://raw.githubusercontent.com/Mesh2Motion/mesh2motion-app/main/static/assets/horse/model.glb` | CC0 1.0 (`LICENSE-CC0.MD` + `RigConfig.ts`) | 219,744 | `7d783e721e611f3624bba5644907a7193c2c12266e328985ae1e4f5bab33af18` |
| `quaternius_stag.glb` | **Family B (Cervid):** `mount_kirin` (high-hipped stag body, cloven hooves, separate `Stag_Horns`, rigged + 13 anims) | `https://raw.githubusercontent.com/trebeljahr/quaternius-showcase/main/public/glb/animals_pack/Stag.glb` | CC0 1.0 (Quaternius) | 685,176 | `34818768f3e9298c9580ea79bfca2b79854a36877888a5e1e5df374b015f9e89` |
| `quaternius_wolf.glb` | **Family C (Carnivore Quadruped) & Family D Hindquarters:** `mount_lion` (feline-morphed) & `mount_griffin` hindquarters (51-bone rig + 12 anims) | `https://raw.githubusercontent.com/trebeljahr/quaternius-showcase/main/public/glb/animals_pack/Wolf.glb` | CC0 1.0 (Quaternius) | 608,660 | `8382f3d3b97e2338d2fd26190ddcc095d34d642d0e97105bda807ec87ccfd534` |
| `m2m_eagle.glb` | **Family D (Avian Raptor) & Avian Wings:** `mount_griffin` forequarters/beak/talons/wings & avian wing template for `mount_pegasus` / `mount_alicorn` (55-bone rig) | `https://raw.githubusercontent.com/Mesh2Motion/mesh2motion-app/main/static/assets/bird/variations/eagle.glb` | CC0 1.0 (`LICENSE-CC0.MD` + `RigConfig.ts`) | 168,848 | `e6a4967e00cca98ede75d7165b178e1768e1f0c483e97041998ccc482bde1fc7` |
| `m2m_bird_flap_anim.glb` | **Avian Wing Flap Reference:** 55-bone artist-authored eagle/bird wing-flap animation clip | `https://raw.githubusercontent.com/Mesh2Motion/mesh2motion-app/main/static/assets/bird/animations/flap.glb` | CC0 1.0 (`LICENSE-CC0.MD`) | 50,560 | `9e0eb76dbd17029af3eef85a10d0180da3c0f6faaac0baaf8f9b1a47db200cd8` |
| `quaternius_velociraptor.glb` | **Family E (Bipedal Theropod):** `mount_wyvern` bipedal counterbalanced reptile body + 2 digitigrade hindlegs + long whip tail (29-bone rig + 6 anims) | `https://raw.githubusercontent.com/trebeljahr/quaternius-showcase/main/public/glb/dinosaurs_pack/Velociraptor.glb` | CC0 1.0 (Quaternius) | 285,828 | `1d9ecad0a65c0c858a216ff25f224d02b18ce86fa0ed4df8f9ecece43f3a745c` |
| `m2m_dragon.glb` | **Family F (Hexapodal Western Dragon) & Family E (Bat-Wings):** `mount_dragon` 4-legged + 2-winged body & pleated wing template for `mount_wyvern` (99-bone rig) | `https://raw.githubusercontent.com/Mesh2Motion/mesh2motion-app/main/static/assets/dragon/model.glb` | CC0 1.0 (`LICENSE-CC0.MD` + `RigConfig.ts`) | 333,372 | `ef7210fa742197fc884e4f8df78f8472c1e42afd9d2f59698faa60cd1cbcb479` |
| `m2m_dragon_flap_anim.glb` | **Draconic Wing Flap Reference:** 99-bone artist-authored dragon flight flap animation clip | `https://raw.githubusercontent.com/Mesh2Motion/mesh2motion-app/main/static/assets/dragon/animations/fly-flap.glb` | CC0 1.0 (`LICENSE-CC0.MD`) | 91,036 | `f88bfed6ea026dabe7373a3ab0fa91b9f5d01972aa5ced843a6ffd6fc4616621` |

## V5 Enforced 6-Step Audited Modular 3D Seeds (`AGENTS.md` §3.7)

| Local File | Modular Role | Authoring & Audit Provenance | License / Ownership | Size (Bytes) | SHA-256 |
| :--- | :--- | :--- | :--- | ---: | :--- |
| `tripo_bare_lion_body_hd35.glb` (+ `tripo_bare_lion_exact_tex.jpg`) | **Family C (`mount_lion`):** Bare `Lion_Body` (`0` mane fused into head/neck) | Nano Banana 3 `#808080` studio sheet → Tripo HD v3.5 (`01a2882a-d2a8-7592-a060-df4ba214ac14`) → audited `APPROVED` by `asset-step-auditor` (`8ec63fce`) | First-Party Studio Owned (`AGENTS.md` §3.7) | 247,604 (`tex`: 452,667) | `77d11c940b0720c374f44b07e6ea9ecbe73d4e95866bd75866a9984913307709` |
| `tripo_lion_mane_l1_hd35.glb` (+ `tripo_lion_mane_l1_exact_tex.jpg`) | **Family C (`mount_lion`):** Separate `Option L1` Wind-Swept Sun-Flame `Lion_Mane` | Nano Banana 3 `#808080` hollow mane collar sheet → Tripo HD v3.5 (`01a2882f-f9fc-7f11-9d2c-4adf9befef74`) → audited `APPROVED` by `asset-step-auditor` (`8ec63fce`) | First-Party Studio Owned (`AGENTS.md` §3.7) | 511,352 (`tex`: 558,943) | `cd29c3516b6f4cb1a099eb1976ae59827ec47dfea5519027d629014c6164cd6e` |
| `tripo_equine_windswept_mane_hd35.glb` (+ `tripo_equine_mane_exact_tex.jpg`) | **Families A, B & C (`Equines`, `Kirin`, `Pony`, `Lion Tail_Plume`):** Modular Wind-Swept S-Ribbon Mane & Tail Plume (`Refs 2, 3, 4`) | Nano Banana 3 `#808080` wind-swept mane sheet → Tripo HD v3.5 (`01a2883e-2f39-791d-bd88-c32f4316b399`) → audited `APPROVED` by `asset-step-auditor` (`8ec63fce`, `45fef7ca`) | First-Party Studio Owned (`AGENTS.md` §3.7) | 465,116 (`tex`: 427,010) | `4b98040cc0045561169b46167b6e8b712e93907f93503075bdc1509de831f14e` |
| `tripo_shingled_fur_collar_hd35.glb` (+ `tripo_fur_collar_exact_tex.jpg`) | **Families D, B & A (`Griffin`, `Kirin`, `Pony`):** Modular 360° Spiky V-Tuft Shingled Fur Collar (`Ref 1`) | Nano Banana 3 `#808080` shingled V-tuft collar sheet → Tripo HD v3.5 (`01a2883a-c50b-76e6-a835-fdc48226c3ff`) → audited `APPROVED` by `asset-step-auditor` (`8ec63fce`, `45fef7ca`) | First-Party Studio Owned (`AGENTS.md` §3.7) | 512,124 (`tex`: 473,857) | `faca8a6df96d4e550748eaae98c6645735ead42110648d0e1eaf6de84ae3538b` |

## Inspection Report

Machine-readable Blender 5.3 inspection output (mesh names, vertex/triangle/quad counts, AABBs, UV layers, materials, full bone hierarchies, vertex groups, and animation clip durations) is stored in `assets/mounts/mount_base/raw_seed/seed_inspection_report.json`.

## V6 Hard Gate B Quad-Remeshed Tripo HD v3.5 Base Seeds (2026-12-18)
Generated via Tripo MCP (`hd`, `v3.5-20261108`, `detailed`, `texture=false` -> `tripo_remesh_model(quad=true, face_limit=2800)` -> `tripo_export_model(format="glb")`) from Gate-A-approved orthographic multiview sheets:

| File | Geometry | SHA-256 | Target Mount |
| :--- | :--- | :--- | :--- |
| `tripo_v6_lion_bare_quad.glb` | 8,968v / 8,359f | `F8F06300173B547DB2737CDE41B7FFDFDB1F3F505BC124118439C00A6ADBD04F` | `mount_lion` (bare Panthera feline body; replaces V5 Voronoi-UV Lion) |
| `tripo_v6_griffin_unified_quad.glb` | 10,183v / 9,560f | `E8802E6E829F6FBBB6616ADBEDEA4C2D09EA8BC7C7E23B3ACA77E9332F398F17` | `mount_griffin` (unified eagle-lion body; retires Wolf+Eagle Franken-mesh) |
| `tripo_v6_dragon_hexapod_quad.glb` | 6,510v / 5,849f | `D3932B298DD130916FD2A1931B947C7BC867D2B3252EC471DD4F42B6E7600ECB` | `mount_dragon` (unified hexapod dragon body; retires amputated `m2m_dragon`) |
| `tripo_v6_wyvern_biped_quad.glb` | 5,331v / 5,676f | `A839AF38307CC0F22E479E1B57071AC118C3F456B808B4B9E7C0F83A6C95B1F1` | `mount_wyvern` (unified bipedal wyvern body; retires Velociraptor seed) |
| `tripo_v6_lion_mane_quad.glb` | 1,094v / 2,180f (`0` boundary edges, `X=0` sym, 9-tuft polar sunburst crown & `96.1%` outer fur locks, bijective UV0) | `CFAA380F5A586FB65D6A6B2CDFD0D0D53A7ADC00CE3BB710E3D56C65B570F00D` | `mount_lion` (Gate-A `Sheet A3 Rev 2` 4-view hollow 3-tier Barbary Lion Mane -> Tripo HD v3.5 `01a2ac5d-f8f9-75e4-a0ac-ae1bdaead985` -> tip-preserving watertight `X=0` game mesh) |
| `tripo_v6_lion_mane_hi_sym.glb` | 24,966v / 49,940f (`X=0` sym high-poly bake source) | `C0B38FCADB109E61EC38F49F95C1FEBFBB5C318AF955371E3D7D761A01AF7C11` | `mount_lion` (`50k`-tri symmetrical sculpt reference for baking 3D fur-lock ridge curvature & 16-ray crevice AO into `mount_lion_mane_detail.png`) |
