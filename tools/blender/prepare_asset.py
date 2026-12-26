"""Headless Blender asset preparation script for Teyvat Racing Club.

Usage:
  blender -b -P tools/blender/prepare_asset.py -- \
    --input path/to/source.glb --output game/assets/3d/cars/f1_car.glb \
    --preset car --target-tris 45000 --target-length 4.5 --lods 1

Self-test (no external file needed):
  blender -b -P tools/blender/prepare_asset.py -- --self-test /tmp/test_prop.glb
"""

import argparse
import os
import sys
from mathutils import Vector

import bpy


def parse_args() -> argparse.Namespace:
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []

    parser = argparse.ArgumentParser(description="Prepare 3D assets for Godot (.glb)")
    parser.add_argument("--input", type=str, default="", help="Source model (.glb/.gltf/.fbx/.obj/.blend)")
    parser.add_argument("--output", type=str, default="", help="Destination .glb path")
    parser.add_argument("--preset", type=str, choices=["car", "prop"], default="prop")
    parser.add_argument("--target-tris", type=int, default=0, help="Triangle budget (0 = preset default)")
    parser.add_argument("--target-length", type=float, default=0.0, help="Normalize max horizontal size (m)")
    parser.add_argument("--lods", type=int, default=1, help="Number of LOD levels (1-3)")
    parser.add_argument("--self-test", type=str, default="", help="Generate a test scene and export to path")
    return parser.parse_args(argv)


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def create_self_test_scene() -> None:
    bpy.ops.mesh.primitive_cube_add(size=1.4, location=(0.0, 0.0, 0.7))
    cube = bpy.context.active_object
    cube.name = "Body"
    mat_a = bpy.data.materials.new(name="Material_A")
    mat_a.use_nodes = True
    cube.data.materials.append(mat_a)

    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=10, radius=0.45, location=(0.0, 0.0, 1.4))
    sphere = bpy.context.active_object
    sphere.name = "Cap"
    mat_b = bpy.data.materials.new(name="Material_B")
    mat_b.use_nodes = True
    sphere.data.materials.append(mat_b)


def import_source(input_path: str) -> None:
    ext = os.path.splitext(input_path)[1].lower()
    if ext in (".glb", ".gltf"):
        bpy.ops.import_scene.gltf(filepath=input_path)
    elif ext == ".fbx":
        bpy.ops.import_scene.fbx(filepath=input_path)
    elif ext == ".obj":
        if hasattr(bpy.ops.wm, "obj_import"):
            bpy.ops.wm.obj_import(filepath=input_path)
        else:
            bpy.ops.import_scene.obj(filepath=input_path)
    elif ext == ".blend":
        bpy.ops.wm.open_mainfile(filepath=input_path)
    else:
        raise ValueError(f"Unsupported input format: {ext}")


def get_mesh_objects() -> list:
    return [obj for obj in bpy.context.scene.objects if obj.type == "MESH"]


def compute_world_bounds(objs: list) -> tuple[Vector, Vector]:
    min_v = Vector((1e9, 1e9, 1e9))
    max_v = Vector((-1e9, -1e9, -1e9))
    for obj in objs:
        for corner in obj.bound_box:
            wc = obj.matrix_world @ Vector(corner)
            min_v.x = min(min_v.x, wc.x)
            min_v.y = min(min_v.y, wc.y)
            min_v.z = min(min_v.z, wc.z)
            max_v.x = max(max_v.x, wc.x)
            max_v.y = max(max_v.y, wc.y)
            max_v.z = max(max_v.z, wc.z)
    return min_v, max_v


def normalize_transforms(objs: list, target_length: float) -> None:
    if not objs:
        return
    min_v, max_v = compute_world_bounds(objs)
    size = max_v - min_v
    center_x = (min_v.x + max_v.x) * 0.5
    center_y = (min_v.y + max_v.y) * 0.5
    scale_factor = 1.0
    if target_length > 0.0:
        horiz_max = max(size.x, size.y, 1e-4)
        scale_factor = target_length / horiz_max

    for obj in objs:
        obj.location.x -= center_x
        obj.location.y -= center_y
        obj.location.z -= min_v.z
        if scale_factor != 1.0:
            obj.location *= scale_factor
            obj.scale *= scale_factor

    bpy.ops.object.select_all(action="DESELECT")
    for obj in objs:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)


def count_tris(objs: list) -> int:
    total = 0
    for obj in objs:
        mesh = obj.data
        mesh.calc_loop_triangles()
        total += len(mesh.loop_triangles)
    return total


def decimate_to_budget(objs: list, target_tris: int) -> None:
    current = count_tris(objs)
    if current <= target_tris or target_tris <= 0:
        print(f"[prepare_asset] Triangles: {current} (within budget {target_tris})")
        return
    ratio = max(0.05, min(0.99, float(target_tris) / float(current)))
    print(f"[prepare_asset] Decimating {current} -> ~{target_tris} tris (ratio={ratio:.3f})")
    for obj in objs:
        mod = obj.modifiers.new(name="TRC_Decimate", type="DECIMATE")
        mod.ratio = ratio
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier=mod.name)
    print(f"[prepare_asset] Final triangles: {count_tris(objs)}")


def remap_car_materials(objs: list) -> None:
    slot_names = ["primary", "secondary", "accent"]
    existing_mats = []
    seen = set()
    for obj in objs:
        for mat in obj.data.materials:
            if mat is None or mat.name in seen:
                continue
            seen.add(mat.name)
            existing_mats.append(mat)

    has_named = any(
        any(k in m.name.lower() for k in ("primary", "secondary", "accent", "body", "paint", "wing", "trim"))
        for m in existing_mats
    )
    if has_named:
        return
    for i, mat in enumerate(existing_mats[:3]):
        print(f"[prepare_asset] Renaming material '{mat.name}' -> '{slot_names[i]}'")
        mat.name = slot_names[i]


def create_lods(objs: list, lods: int) -> None:
    lods = max(1, min(3, lods))
    if lods <= 1:
        return
    ratios = [0.50, 0.25]
    for lod_idx in range(1, lods):
        r = ratios[lod_idx - 1]
        for obj in objs:
            dup = obj.copy()
            dup.data = obj.data.copy()
            dup.name = f"{obj.name}_LOD{lod_idx}"
            bpy.context.scene.collection.objects.link(dup)
            mod = dup.modifiers.new(name=f"LOD{lod_idx}_Dec", type="DECIMATE")
            mod.ratio = r
            bpy.ops.object.select_all(action="DESELECT")
            dup.select_set(True)
            bpy.context.view_layer.objects.active = dup
            bpy.ops.object.modifier_apply(modifier=mod.name)


def export_glb(output_path: str) -> None:
    out_dir = os.path.dirname(os.path.abspath(output_path))
    if out_dir and not os.path.exists(out_dir):
        os.makedirs(out_dir, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=output_path,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
    )
    size_bytes = os.path.getsize(output_path) if os.path.exists(output_path) else 0
    print(f"[prepare_asset] Exported {output_path} ({size_bytes} bytes)")


def main() -> None:
    args = parse_args()
    clear_scene()

    if args.self_test:
        output_path = args.self_test
        create_self_test_scene()
        preset = "car"
        target_tris = 2000
        target_length = 4.5
        lods = 1
    else:
        if not args.input or not args.output:
            raise ValueError("Provide --input and --output (or --self-test)")
        import_source(args.input)
        output_path = args.output
        preset = args.preset
        target_tris = args.target_tris if args.target_tris > 0 else (45000 if preset == "car" else 3500)
        target_length = args.target_length
        lods = args.lods

    objs = get_mesh_objects()
    if not objs:
        raise RuntimeError("No mesh objects found in scene")

    normalize_transforms(objs, target_length)
    decimate_to_budget(objs, target_tris)
    if preset == "car":
        remap_car_materials(objs)
    create_lods(objs, lods)
    export_glb(output_path)


if __name__ == "__main__":
    main()
