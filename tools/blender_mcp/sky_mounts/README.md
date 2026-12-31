# The flying mounts, built from code

`tools/blender_mcp/build_sky_mounts.py <species>` makes Pegasus, alicorn, griffin, dragon and wyvern from the descriptions in `species/`. The same input always gives the same model. Nothing is modelled by hand, so change the description and build again instead of editing a `.glb`.

    blender --background --factory-startup --python-exit-code 1 --python tools/blender_mcp/build_sky_mounts.py -- dragon

With the Python package `bpy` it also runs without Blender: `python tools/blender_mcp/build_sky_mounts.py dragon --cache <folder>`. `--cache` keeps the smooth body, which takes the longest, until its shape changes. `--no-paint` leaves the textures as they are, for a quick look at a shape.

It writes `assets/mounts/sky/mount_<species>.glb`, the maps `assets/mounts/masks/mount_<species>_*.png` and the entry in `mounts_manifest.json`. The colours stand in `data/mounts/mount_<species>.tres`, so the player can still change them.

## How a mount is made

1. **Body.** `shapes.py` blends ellipsoids and lofts into one smooth body, `surface.py` lays even triangles over it, finer where the form is tight. `skin.py` gives it weights and a texture layout. One half is made and mirrored.
2. **Hard parts.** `parts.py` (tubes, eyes, lids), `drakehead.py` and `eaglehead.py` (heads after the approved drawings), `drake.py` (toes, spikes, back plates).
3. **Wings.** `feathers.py` (single flight feathers that fan and fold) and `batwing.py` (arm, four fingers, thin skin). The root of a wing lies on the shoulder as a wide sleeve that takes over the skin's normals, weights and painting (`shoulder.py`), so no joint shows.
4. **Saddle and bridle.** `saddlery.py` uses the saddler of the ground mounts (`ground_tack.py`). `fit.settle` lifts straps and cloth off the skin over all movements.
5. **Hair, ruffs, crests.** `plumes.py`, `collar.py` (rings of broad feathers around a neck, thin feathered pieces cut out as they are drawn), for the winged horses the hair of `ground_hair.py`.
6. **Painting.** `paint.Canvas` knows for every texel its place on the model. `strokes.py` lays feathers, fur and scales one over the other, `drakeskin.py`, `scales.py` and `livery.py` draw the rest. Everything is drawn in greys that multiply the colours of the `.tres`.
7. **Movement.** `motion.py` and `flight.py` make the four clips from the numbers in `MOVE` of each species.
8. **File.** `glb.py` writes the model with the node and material names the game expects.

Pegasus and alicorn take skin, head, coat and hair from the horse of the ground mounts (`equine.py`, `ground_*.py`).

## Good to know

- Blender axes in metres: x right, y forward, z up. Only the +X side is described.
- At most about 8,950 triangles: Godot halves them for the second detail level, which may hold 4,500.
- `Canvas.P` is a place as modelled, `Canvas.P1` the same place after an open mouth has been closed. What lies over folding skin is drawn at `P1`.
- Hard limits in a painting end in steps. Use `smoothstep` borders.
- A change of body, wing panel, strap length or texture layout needs a full build with painting.
- After a build: `godot --headless --import`, `python tools/run_checks.py --scope mounts`, and `tools/export_rider_envelopes.gd` for the outline of the rider.
