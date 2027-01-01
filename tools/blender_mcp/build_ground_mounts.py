"""Builds the ground mounts pony, horse, unicorn, kirin and lion after their approved sheets: body, joints, coat, hair, tack,
pictures and gaits. The lion, a cat, has parts of his own in the files `ground_lion*.py`.

    blender --background --python tools/blender_mcp/build_ground_mounts.py -- --mount=mount_horse [--src=...] [--out=...] [--textures=0]

It starts from the model in the game and can run on its own result. The horse is also the base rig `mount_base.glb`.
"""
import os
import shutil
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)

import ground_body as gb  # noqa: E402
import ground_gaits as gg  # noqa: E402
import ground_hair as gh  # noqa: E402
import ground_lion_body  # noqa: E402
import ground_lion_gaits  # noqa: E402
import ground_lion_hair  # noqa: E402
import ground_lion_tack  # noqa: E402
import ground_ruff  # noqa: E402
import ground_styles as gs  # noqa: E402
import ground_tack as gk  # noqa: E402
import ground_tack_paint as gp  # noqa: E402

ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
GLB = os.path.join(ROOT, "assets", "mounts", "ground", "{}.glb")
BASE = os.path.join(ROOT, "assets", "mounts", "mount_base", "mount_base.glb")
MASKS = os.path.join(ROOT, "assets", "mounts", "masks")
LION = "mount_lion"

STRANDS = {  # tones: upper locks, lower locks, outer and inner locks of the tail
    "mount_pony": dict(tones=((0.36, 0.52, 0.60), (0.30, 0.46, 0.60), (0.36, 0.52, 0.62), (0.26, 0.42, 0.56)), light=0.52, shade=0.50, line=0.90, soft=1.0, seed=51, lines=(1, 1, 2, 2)),
    "mount_horse": dict(tones=((0.20, 0.30, 0.34), (0.20, 0.30, 0.36), (0.20, 0.30, 0.36), (0.18, 0.26, 0.33)), light=0.05, glow=0.95, shade=0.42, line=0.90, seed=61),
    "mount_unicorn": dict(tones=((0.20, 0.24, 0.55), (0.20, 0.26, 0.70), (0.20, 0.24, 0.70), (0.18, 0.22, 0.62)), light=0.85, shade=0.56, line=0.90, seed=71),
    "mount_kirin": dict(tones=((0.24, 0.42, 0.56), (0.24, 0.40, 0.60), (0.24, 0.42, 0.60), (0.20, 0.34, 0.55)), light=0.70, shade=0.78, line=0.95, seed=81, scroll=(0.76, 0.13)),
}


def paint_hair(mount_id, path):
    (gh.paint_strands if mount_id == "mount_pony" else gh.paint_silk)(path, **STRANDS[mount_id])


def open_mount(path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = 60  # before the import, or clips lose their 60 Hz keys
    bpy.ops.import_scene.gltf(filepath=path)
    for o in [o for o in bpy.data.objects if o.name.startswith(("Icosphere", "Cube"))]:
        bpy.data.objects.remove(o, do_unlink=True)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    if arm.animation_data:
        arm.animation_data.use_nla = False
        arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.matrix_basis.identity()
    bpy.context.view_layer.update()
    return arm


def part(name):
    return next((o for o in bpy.data.objects if o.type == "MESH" and name in o.name), None)


def drop_mesh(obj):
    me = obj.data
    bpy.data.objects.remove(obj, do_unlink=True)
    if me.users == 0:
        bpy.data.meshes.remove(me)


def save_mount(arm, path):
    for pb in arm.pose.bones:
        pb.matrix_basis.identity()
    if arm.animation_data:
        arm.animation_data.action = None
        arm.animation_data.use_nla = True
        for tr in arm.animation_data.nla_tracks:
            tr.mute = False
    bpy.context.view_layer.update()
    tmp = path + ".tmp.glb"
    bpy.ops.export_scene.gltf(
        filepath=tmp, export_format="GLB", export_yup=True, export_apply=False, export_texcoords=True, export_normals=True,
        export_tangents=False, export_materials="EXPORT", export_vertex_color="ACTIVE", export_all_vertex_colors=True,
        export_active_vertex_color_when_no_material=True, export_skins=True, export_all_influences=False, export_morph=False,
        export_animations=True, export_animation_mode="NLA_TRACKS", export_bake_animation=True, export_force_sampling=True,
        export_optimize_animation_size=False, export_anim_slide_to_zero=True)
    os.replace(tmp, path)


def dress(arm, mount_id, masks):
    """New body, hair and tack of one mount; writes its pictures into the folder `masks` if there is one."""
    body = part("Mount_Body")
    hair_material, tack_material = (next(m for m in part(name).data.materials if m) for name in ("Mount_Mane", "Mount_Tack"))
    lion = mount_id == LION
    t, rig, shape = (ground_lion_body if lion else gb).rebuild(arm, body, mount_id, masks)
    for o in [o for o in bpy.data.objects if o.type == "MESH" and o.name != body.name]:
        drop_mesh(o)
    surf = gh.RestSurface(body, arm)
    if lion:
        comb = ground_lion_hair.LionComb(t, rig, surf)
        chains, parts = ground_lion_hair.lion(comb)
    else:
        chains, parts = getattr(gs, mount_id.replace("mount_", ""))(gs.Comb(t, rig, surf))
    gh.replace_spring_bones(arm, chains)
    for name, hair in parts.items():
        hair.to_object(name, hair_material, arm)
    tack, sockets = (ground_lion_tack if lion else gk).build(t, shape, mount_id)
    gk.hang_stirrups(arm, tack)
    tack.to_object("Mount_Tack", tack_material, arm)
    for name, q in sockets.items():
        gb.place_socket(name, q)
    if masks:
        strands = os.path.join(masks, f"{mount_id}_mane_detail.png")
        ground_lion_hair.draw(strands, comb) if lion else paint_hair(mount_id, strands)
        if mount_id in ground_ruff.RUFFS:
            ground_ruff.paint(os.path.join(masks, f"{mount_id}_collar_detail.png"), mount_id)
        gp.save(tack.paper.cells, mount_id, t.k, masks)


def build(mount_id, src, dst, textures=True):
    arm = open_mount(src)
    dress(arm, mount_id, MASKS if textures else None)
    (ground_lion_gaits if mount_id == LION else gg).bake(arm, mount_id)
    tris = {o.name: sum(len(p.vertices) - 2 for p in o.data.polygons) for o in bpy.data.objects if o.type == "MESH"}
    print(f"[ground] {mount_id}: {tris} total {sum(tris.values())} of 9000, bones {len(arm.data.bones)}")
    save_mount(arm, dst)
    if mount_id == "mount_horse" and dst == GLB.format(mount_id):
        shutil.copyfile(dst, BASE)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else sys.argv[1:]
    opt = dict(a.lstrip("-").split("=", 1) for a in args if "=" in a)
    mid = opt["mount"]
    build(mid, opt.get("src", GLB.format(mid)), opt.get("out", GLB.format(mid)), textures=opt.get("textures", "1") == "1")
