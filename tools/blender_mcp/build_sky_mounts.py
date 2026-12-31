"""Builds the flying mounts from their descriptions in sky_mounts/species/.

    python tools/blender_mcp/build_sky_mounts.py griffin [dragon ...] [--no-paint] [--cache <folder>]

Needs numpy and Blender's `mathutils` (the saddler is shared with the ground mounts), so run it inside Blender
or with the Python package bpy:
    blender --background --factory-startup --python-exit-code 1 --python tools/blender_mcp/build_sky_mounts.py -- griffin

Writes assets/mounts/sky/<id>.glb, the painted maps in assets/mounts/masks/ and the entry in mounts_manifest.json.
Run `godot --headless --import` and tools/headless_mount_audit.gd afterwards.
"""
import importlib
import json
import os
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)


def manifest(sp, rig, objects, clips):
    path = os.path.join(ROOT, 'assets', 'mounts', 'mount_base', 'mounts_manifest.json')
    with open(path, encoding='utf-8') as f:
        data = json.load(f)
    entry = dict(id=sp.ID, seed='tools/blender_mcp/sky_mounts/species/%s.py' % sp.__name__.split('.')[-1], domain='sky',
                 tris=sum(len(p.F) for o in objects for p in o[2]), budget=11000, bones=len(rig.joints), sockets=len(rig.names) - len(rig.joints), animations=len(clips), nans=0)
    data['mounts'] = [entry if m['id'] == sp.ID else m for m in data['mounts']]
    with open(path, 'w', encoding='utf-8', newline='\n') as f:
        json.dump(data, f, indent=2)


def main():
    a = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else sys.argv[1:]
    cache = a.pop(a.index('--cache') + 1) if '--cache' in a else None
    names = [k for k in a if not k.startswith('--')]
    if not names:
        sys.exit(__doc__)
    from sky_mounts import build
    for n in names:
        t = time.time()
        sp = importlib.import_module('sky_mounts.species.' + n)
        rig, objects, _ = build.export(sp, os.path.join(ROOT, 'assets', 'mounts', 'sky'), os.path.join(ROOT, 'assets', 'mounts', 'masks'), cache=cache, maps='--no-paint' not in a)
        manifest(sp, rig, objects, len(sp.motions(rig)))
        print('%s finished in %.0f s' % (sp.ID, time.time() - t))


if __name__ == '__main__':
    main()
