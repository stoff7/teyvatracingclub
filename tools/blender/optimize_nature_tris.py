"""Weld split vertices and aggressively decimate high-poly Poly Haven nature assets.

Fixes severe FPS lag in Natlan (300 red_boulder + 120 boulder = 11.2M tris!)
and Sumeru Desert (240 + 100 = 9.0M tris!) by bringing boulders from 26,612 tris
down to ~550 tris and dandelions from 19,167 tris down to ~1,000 tris.

Usage:
  blender -b -P tools/blender/optimize_nature_tris.py
"""

from __future__ import annotations

from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

REPO_ROOT = Path(__file__).resolve().parents[2]
RAW_MODELS_DIR = REPO_ROOT / "tools" / "blender" / "raw" / "polyhaven_models"
NATURE_DIR = REPO_ROOT / "game" / "assets" / "3d" / "nature"


def count_tris(obj: bpy.types.Object) -> int:
    deps = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(deps)
    me = ev.to_mesh()
    me.calc_loop_triangles()
    n = len(me.loop_triangles)
    ev.to_mesh_clear()
    return n


def weld_object(obj: bpy.types.Object, dist: float) -> None:
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=dist)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(obj.data)
    bm.free()
    obj.data.update()


def normalize_ground(obj: bpy.types.Object, target_h: float) -> None:
    bpy.context.view_layer.update()
    bbox = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    min_z = min(v.z for v in bbox)
    max_z = max(v.z for v in bbox)
    cx = 0.5 * (min(v.x for v in bbox) + max(v.x for v in bbox))
    cy = 0.5 * (min(v.y for v in bbox) + max(v.y for v in bbox))
    obj.location = Vector((-cx, -cy, -min_z))
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    sc = target_h / max(1e-4, max_z - min_z)
    obj.scale = Vector((sc, sc, sc))
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)


def decimate_to_target(obj: bpy.types.Object, target_tris: int) -> None:
    cur = count_tris(obj)
    if cur <= target_tris:
        return
    ratio = max(0.008, min(0.95, float(target_tris) / float(cur)))
    mod = obj.modifiers.new("OptDec", type="DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = ratio
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)


def downscale_mats(obj: bpy.types.Object, max_dim: int = 512) -> None:
    seen: set[int] = set()
    for slot in obj.material_slots:
        mat = slot.material
        if not mat or not mat.node_tree:
            continue
        for n in mat.node_tree.nodes:
            if n.type == "TEX_IMAGE" and n.image and n.image.as_pointer() not in seen:
                seen.add(n.image.as_pointer())
                if max(n.image.size) > max_dim:
                    sc = max_dim / float(max(n.image.size))
                    n.image.scale(max(4, int(n.image.size[0] * sc)), max(4, int(n.image.size[1] * sc)))
                    n.image.pack()


def rebuild_from_raw(slug: str, target_h: float, weld_dist: float, target_tris: int, is_foliage: bool) -> bpy.types.Object:
    gltf_p = RAW_MODELS_DIR / slug / f"{slug}.gltf"
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(gltf_p))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH" and o.data and len(o.data.polygons) > 0]
    bpy.ops.object.select_all(action="DESELECT")
    for o in meshes:
        o.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    if len(meshes) > 1:
        bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = slug
    before = count_tris(obj)
    weld_object(obj, weld_dist)
    decimate_to_target(obj, target_tris)
    normalize_ground(obj, target_h)
    if is_foliage:
        for slot in obj.material_slots:
            mat = slot.material
            if mat:
                mat.use_backface_culling = False
                for attr, val in [("blend_method", "CLIP"), ("alpha_threshold", 0.40), ("surface_render_method", "DITHERED")]:
                    if hasattr(mat, attr):
                        try:
                            setattr(mat, attr, val)
                        except Exception:
                            pass
    downscale_mats(obj, 512)
    after = count_tris(obj)
    out = NATURE_DIR / f"{slug}.glb"
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(filepath=str(out), export_format="GLB", use_selection=True, export_yup=True, export_materials="EXPORT")
    print(f"  [OPT] {slug}.glb: {before} -> {after} tris | {out.stat().st_size/1024:.1f} KB")
    return obj


def main() -> None:
    b = rebuild_from_raw("boulder_01", 2.20, 0.015, 550, False)
    # Tinted sandstone/terracotta variant from the SAME optimized boulder
    for slot in b.material_slots:
        mat = slot.material
        if mat and mat.node_tree:
            nt = mat.node_tree
            bsdf = nt.nodes.get("Principled BSDF")
            if bsdf and bsdf.inputs["Base Color"].is_linked:
                src_sock = bsdf.inputs["Base Color"].links[0].from_socket
                mix = nt.nodes.new("ShaderNodeMix")
                mix.data_type = "RGBA"
                mix.blend_type = "MULTIPLY"
                mix.inputs["Factor"].default_value = 0.85
                mix.inputs["B"].default_value = (0.95, 0.48, 0.28, 1.0)
                nt.links.new(src_sock, mix.inputs["A"])
                nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
    b.name = "red_boulder_01"
    normalize_ground(b, 2.40)
    out_red = NATURE_DIR / "red_boulder_01.glb"
    bpy.ops.export_scene.gltf(filepath=str(out_red), export_format="GLB", use_selection=True, export_yup=True, export_materials="EXPORT")
    print(f"  [OPT] red_boulder_01.glb: {count_tris(b)} tris | {out_red.stat().st_size/1024:.1f} KB")

    rebuild_from_raw("dandelion_01", 0.65, 0.004, 1000, True)
    rebuild_from_raw("fern_02", 0.95, 0.004, 850, True)
    rebuild_from_raw("shrub_sorrel_01", 1.65, 0.004, 850, True)

    print("\n=== FULL NATURE PACK TRIANGLE AUDIT ===")
    total_kb = 0.0
    max_t = 0
    for glb in sorted(NATURE_DIR.glob("*.glb")):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        bpy.ops.import_scene.gltf(filepath=str(glb))
        tris = sum(count_tris(o) for o in bpy.context.scene.objects if o.type == "MESH")
        kb = glb.stat().st_size / 1024.0
        total_kb += kb
        max_t = max(max_t, tris)
        flag = "OK" if tris <= 1600 else "HIGH!"
        print(f"  [{flag:5s}] {glb.name:24s}: {tris:5d} tris | {kb:6.1f} KB")
    print(f"Total: {total_kb/1024:.2f} MB | Max tris: {max_t}")


if __name__ == "__main__":
    main()
