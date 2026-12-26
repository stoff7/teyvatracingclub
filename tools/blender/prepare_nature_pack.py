"""Blender 5.2 builder for the hybrid CC0 Poly Haven nature & prop pack.

Generates 9 single-mesh multi-material .glb files in game/assets/3d/nature/:
  - 5 full 3D Poly Haven glTF models (normalized, gently decimated, 512px textures):
      shrub_sorrel_01, boulder_01, fern_02, dandelion_01, wine_barrel_01
  - 4 AAA game-ready branching trees built with curved 3D alpha-cutout twig/leaf cards
    using real Poly Haven CC0 bark & foliage photogrammetry textures:
      pine_tree_01 (12.5m), fir_tree_01 (11.5m), island_tree_01 (9.5m), tree_small_02 (7.5m)

Renders a daylight EEVEE contact sheet at /tmp/nature_pack_preview.png.

Usage:
  blender -b -P tools/blender/prepare_nature_pack.py
"""

from __future__ import annotations

import math
import random
from pathlib import Path

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

REPO_ROOT = Path(__file__).resolve().parents[2]
RAW_MODELS_DIR = REPO_ROOT / "tools" / "blender" / "raw" / "polyhaven_models"
RAW_TREE_TEX_DIR = REPO_ROOT / "tools" / "blender" / "raw" / "polyhaven_tree_tex"
OUT_DIR = REPO_ROOT / "game" / "assets" / "3d" / "nature"
PREVIEW_PATH = Path("/tmp/nature_pack_preview.png")

FULL_MODEL_SPECS = [
    ("shrub_sorrel_01", 1.65, 2200, True),
    ("boulder_01", 2.20, 1200, False),
    ("fern_02", 0.95, 1600, True),
    ("dandelion_01", 0.65, 1400, True),
    ("wine_barrel_01", 1.15, 1200, False),
]

ALPHA_KEYWORDS = ("leaf", "leaves", "twig", "needle", "foliage", "fern", "dandelion", "shrub", "flower", "petal", "sorrel", "branch")
OPAQUE_KEYWORDS = ("bark", "trunk", "wood", "barrel", "iron", "metal", "rock", "boulder", "stone", "stem")


def count_tris(obj: bpy.types.Object) -> int:
    deps = bpy.context.evaluated_depsgraph_get()
    ev = obj.evaluated_get(deps)
    me = ev.to_mesh()
    me.calc_loop_triangles()
    n = len(me.loop_triangles)
    ev.to_mesh_clear()
    return n


def has_alpha_link(mat: bpy.types.Material) -> bool:
    if not mat or not mat.node_tree:
        return False
    for node in mat.node_tree.nodes:
        if node.type == "BSDF_PRINCIPLED":
            a_in = node.inputs.get("Alpha")
            if a_in is not None and a_in.is_linked:
                return True
    return False


def is_foliage_mat(mat: bpy.types.Material, model_is_foliage: bool) -> bool:
    if not mat:
        return False
    if has_alpha_link(mat):
        return True
    nm = mat.name.lower()
    if any(k in nm for k in ALPHA_KEYWORDS):
        return True
    return False


def downscale_images_for_obj(obj: bpy.types.Object, max_dim: int = 512) -> None:
    seen: set[int] = set()
    for slot in obj.material_slots:
        mat = slot.material
        if not mat or not mat.node_tree:
            continue
        for node in mat.node_tree.nodes:
            if node.type == "TEX_IMAGE" and node.image is not None:
                img = node.image
                if img.as_pointer() in seen:
                    continue
                seen.add(img.as_pointer())
                w, h = img.size[0], img.size[1]
                if w > max_dim or h > max_dim:
                    scale = max_dim / float(max(w, h))
                    nw = max(4, int(round(w * scale)))
                    nh = max(4, int(round(h * scale)))
                    try:
                        img.scale(nw, nh)
                        if not img.packed_file:
                            img.pack()
                    except Exception as exc:
                        print(f"    warn scaling {img.name}: {exc}")


def configure_alpha_mat(mat: bpy.types.Material) -> None:
    mat.use_backface_culling = False
    if hasattr(mat, "blend_method"):
        try:
            mat.blend_method = "CLIP"
        except Exception:
            pass
    if hasattr(mat, "alpha_threshold"):
        try:
            mat.alpha_threshold = 0.40
        except Exception:
            pass
    if hasattr(mat, "surface_render_method"):
        try:
            mat.surface_render_method = "DITHERED"
        except Exception:
            pass


def normalize_to_ground_and_height(obj: bpy.types.Object, target_h: float) -> None:
    bpy.context.view_layer.update()
    bbox = [obj.matrix_world @ Vector(corner) for corner in obj.bound_box]
    xs = [v.x for v in bbox]
    ys = [v.y for v in bbox]
    zs = [v.z for v in bbox]
    min_z, max_z = min(zs), max(zs)
    cur_h = max(1e-4, max_z - min_z)
    cx = 0.5 * (min(xs) + max(xs))
    cy = 0.5 * (min(ys) + max(ys))
    obj.location = Vector((-cx, -cy, -min_z))
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    sc = target_h / cur_h
    obj.scale = Vector((sc, sc, sc))
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)


def decimate_if_needed(obj: bpy.types.Object, max_tris: int, model_is_foliage: bool) -> tuple[int, int]:
    before = count_tris(obj)
    if before <= max_tris:
        return before, before
    ratio = max(0.35 if model_is_foliage else 0.025, min(0.95, float(max_tris) / float(before)))
    mod = obj.modifiers.new(name="OptimizeDecimate", type="DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = ratio
    mod.delimit = {"UV", "MATERIAL"}
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)
    return before, count_tris(obj)


def process_full_model(slug: str, target_h: float, max_tris: int, is_foliage: bool) -> Path | None:
    gltf_path = RAW_MODELS_DIR / slug / f"{slug}.gltf"
    if not gltf_path.exists():
        print(f"[SKIP] {slug}: missing {gltf_path}")
        return None
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(gltf_path))
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH" and o.data and len(o.data.polygons) > 0]
    if not meshes:
        print(f"[ERR] {slug}: no mesh objects")
        return None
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
    normalize_to_ground_and_height(obj, target_h)
    tb, ta = decimate_if_needed(obj, max_tris, is_foliage)
    for slot in obj.material_slots:
        if slot.material and is_foliage_mat(slot.material, is_foliage):
            configure_alpha_mat(slot.material)
    downscale_images_for_obj(obj, max_dim=512)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    out_path = OUT_DIR / f"{slug}.glb"
    bpy.ops.export_scene.gltf(filepath=str(out_path), export_format="GLB", use_selection=True, export_yup=True, export_materials="EXPORT")
    print(f"  [MODEL] {slug}: h={target_h:.2f}m | tris {tb}->{ta} | mats={len(obj.material_slots)} | {out_path.stat().st_size/1024:.1f} KB")
    return out_path


# ===========================================================================
# AAA GAME-READY ALPHA-CARD TREE BUILDERS (Poly Haven CC0 bark & foliage maps)
# ===========================================================================

def make_bark_mat(name: str, tdir: Path) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = 0.90
    diff_p = tdir / "bark_512.jpg"
    nor_p = tdir / "bark_nor_512.jpg"
    if diff_p.exists():
        img = bpy.data.images.load(str(diff_p), check_existing=True)
        img.pack()
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    if nor_p.exists():
        img_n = bpy.data.images.load(str(nor_p), check_existing=True)
        img_n.colorspace_settings.name = "Non-Color"
        img_n.pack()
        tex_n = nt.nodes.new("ShaderNodeTexImage")
        tex_n.image = img_n
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.inputs["Strength"].default_value = 1.0
        nt.links.new(tex_n.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def make_foliage_mat(name: str, tdir: Path) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = 0.78
    rgba_p = tdir / "foliage_rgba.png"
    nor_p = tdir / "foliage_nor_512.jpg"
    if rgba_p.exists():
        img = bpy.data.images.load(str(rgba_p), check_existing=True)
        img.pack()
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
    if nor_p.exists():
        img_n = bpy.data.images.load(str(nor_p), check_existing=True)
        img_n.colorspace_settings.name = "Non-Color"
        img_n.pack()
        tex_n = nt.nodes.new("ShaderNodeTexImage")
        tex_n.image = img_n
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.inputs["Strength"].default_value = 0.7
        nt.links.new(tex_n.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    configure_alpha_mat(mat)
    return mat


def add_curved_tube(bm: bmesh.types.BMesh, uv_layer, mat_idx: int, pts: list[Vector], radii: list[float], segs: int = 7) -> None:
    rings = []
    n = len(pts)
    for i in range(n):
        tan = (pts[1] - pts[0]) if i == 0 else ((pts[-1] - pts[-2]) if i == n - 1 else (pts[i + 1] - pts[i - 1]))
        tan = tan.normalized() if tan.length > 1e-5 else Vector((0, 0, 1))
        ref = Vector((0, 1, 0)) if abs(tan.y) < 0.85 else Vector((1, 0, 0))
        u = tan.cross(ref).normalized()
        v = tan.cross(u).normalized()
        r = radii[i]
        rings.append([bm.verts.new(pts[i] + (u * math.cos(k / segs * math.tau) + v * math.sin(k / segs * math.tau)) * r) for k in range(segs)])
    for i in range(n - 1):
        ra, rb = rings[i], rings[i + 1]
        for k in range(segs):
            kn = (k + 1) % segs
            f = bm.faces.new((ra[k], ra[kn], rb[kn], rb[k]))
            f.material_index = mat_idx
            f.smooth = True
            u0, u1 = k / segs * 2.0, (k + 1) / segs * 2.0
            v0, v1 = i * 0.65, (i + 1) * 0.65
            uvs = [(u0, v0), (u1, v0), (u1, v1), (u0, v1)]
            for lp, uv in zip(f.loops, uvs):
                lp[uv_layer].uv = uv


def add_arched_card(bm: bmesh.types.BMesh, uv_layer, mat_idx: int, xf: Matrix, width: float, length: float, arch: float = 0.28, droop: float = 0.35) -> None:
    """2x2 curved 3D foliage bough card (base at local (0,0,0), growing along +Y) with full 0..1 UVs."""
    grid: list[list[bmesh.types.BMVert]] = []
    us = [0.0, 0.5, 1.0]
    vs = [0.0, 0.5, 1.0]
    for v_t in vs:
        row = []
        y = v_t * length
        z_droop = -droop * (v_t * v_t) * length
        for u_t in us:
            x = (u_t - 0.5) * width
            # Gentle cup/arch across card width for realistic 3D shading from all angles
            z_arch = arch * (1.0 - (2.0 * u_t - 1.0) ** 2) * width * 0.45
            row.append(bm.verts.new(xf @ Vector((x, y, z_arch + z_droop))))
        grid.append(row)
    for j in range(2):
        for i in range(2):
            v00, v10, v11, v01 = grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]
            f = bm.faces.new((v00, v10, v11, v01))
            f.material_index = mat_idx
            f.smooth = True
            uvs = [(us[i], vs[j]), (us[i + 1], vs[j]), (us[i + 1], vs[j + 1]), (us[i], vs[j + 1])]
            for lp, uv in zip(f.loops, uvs):
                lp[uv_layer].uv = uv


def build_tree_pine(bm: bmesh.types.BMesh, uv_layer, rng: random.Random) -> None:
    # Tall 12.5m Scots-style alpine pine: tapered curved trunk + open lower bole + lush layered tiers
    pts = [Vector((math.sin(i * 0.45) * 0.14, math.cos(i * 0.35) * 0.10, i * (12.0 / 8.0))) for i in range(9)]
    radii = [0.46, 0.34, 0.29, 0.25, 0.21, 0.17, 0.13, 0.08, 0.04]
    add_curved_tube(bm, uv_layer, 0, pts, radii, segs=7)

    # 8 radial whorls of bough cards from z = 3.6m up to 12.1m
    whorl_zs = [3.6, 4.9, 6.2, 7.4, 8.6, 9.7, 10.7, 11.6]
    for wi, wz in enumerate(whorl_zs):
        frac = wi / float(len(whorl_zs) - 1)
        n_boughs = 7 if wi < 4 else (6 if wi < 6 else 5)
        b_len = 3.4 * (1.0 - frac * 0.62)
        b_wid = b_len * 0.92
        tx = math.sin((wz / 1.5) * 0.45) * 0.14
        ty = math.cos((wz / 1.5) * 0.35) * 0.10
        for bi in range(n_boughs):
            ang = (bi / n_boughs) * math.tau + wi * 0.65 + rng.uniform(-0.22, 0.22)
            pitch = rng.uniform(-0.14, 0.16) + frac * 0.22
            xf = Matrix.Translation((tx, ty, wz)) @ Matrix.Rotation(ang, 4, "Z") @ Matrix.Rotation(pitch, 4, "X")
            add_arched_card(bm, uv_layer, 1, xf, b_wid, b_len, arch=0.32, droop=0.22)
            # Crossed angled vertical card for fullness from low chase-camera angle
            xf_c = xf @ Matrix.Rotation(math.radians(rng.choice([-42, 42])), 4, "Y")
            add_arched_card(bm, uv_layer, 1, xf_c, b_wid * 0.78, b_len * 0.95, arch=0.18, droop=0.18)
    # Crown tuft
    for ci in range(3):
        xf = Matrix.Translation((0.0, 0.0, 11.8)) @ Matrix.Rotation(ci * math.tau / 3.0, 4, "Z") @ Matrix.Rotation(math.radians(65), 4, "X")
        add_arched_card(bm, uv_layer, 1, xf, 1.4, 1.6, arch=0.2, droop=0.05)


def build_tree_fir(bm: bmesh.types.BMesh, uv_layer, rng: random.Random) -> None:
    # Classic 11.5m conical alpine spruce/fir dense from z = 1.6m to tip
    pts = [Vector((0.0, 0.0, i * (11.3 / 7.0))) for i in range(8)]
    radii = [0.42, 0.30, 0.25, 0.21, 0.17, 0.12, 0.07, 0.03]
    add_curved_tube(bm, uv_layer, 0, pts, radii, segs=7)

    n_whorls = 11
    for wi in range(n_whorls):
        frac = wi / float(n_whorls - 1)
        wz = 1.55 + frac * 9.5
        n_boughs = 8 if wi < 5 else (6 if wi < 8 else 5)
        b_len = 3.55 * (1.0 - frac * 0.72)
        b_wid = b_len * 0.88
        for bi in range(n_boughs):
            ang = (bi / n_boughs) * math.tau + wi * 0.58 + rng.uniform(-0.18, 0.18)
            pitch = -0.22 + frac * 0.38
            xf = Matrix.Translation((0.0, 0.0, wz)) @ Matrix.Rotation(ang, 4, "Z") @ Matrix.Rotation(pitch, 4, "X")
            add_arched_card(bm, uv_layer, 1, xf, b_wid, b_len, arch=0.35, droop=0.30)
            if wi < 8:
                xf2 = xf @ Matrix.Rotation(math.radians(38 if bi % 2 == 0 else -38), 4, "Y")
                add_arched_card(bm, uv_layer, 1, xf2, b_wid * 0.72, b_len * 0.9, arch=0.22, droop=0.24)
    # Conical spire tip
    for ci in range(3):
        xf = Matrix.Translation((0.0, 0.0, 10.6)) @ Matrix.Rotation(ci * math.tau / 3.0, 4, "Z") @ Matrix.Rotation(math.radians(74), 4, "X")
        add_arched_card(bm, uv_layer, 1, xf, 1.0, 1.5, arch=0.15, droop=0.05)


def build_tree_broadleaf(bm: bmesh.types.BMesh, uv_layer, rng: random.Random, height: float, n_limbs: int, cards_per_limb: int, crown_spread: float) -> None:
    # Gnarled organic Mondstadt oak/meadow broadleaf tree with branching limbs + rich layered twig cards
    trunk_h = height * 0.44
    pts = [
        Vector((0.0, 0.0, 0.0)),
        Vector((0.08, -0.05, trunk_h * 0.35)),
        Vector((-0.06, 0.08, trunk_h * 0.70)),
        Vector((0.0, 0.0, trunk_h)),
    ]
    r_base = 0.46 * (height / 9.5)
    add_curved_tube(bm, uv_layer, 0, pts, [r_base * 1.25, r_base * 0.85, r_base * 0.72, r_base * 0.58], segs=7)

    # Primary forked limbs radiating upward & outward
    canopy_centers: list[tuple[Vector, float]] = [(Vector((0.0, 0.0, height * 0.78)), crown_spread * 0.62)]
    for li in range(n_limbs):
        ang = (li / n_limbs) * math.tau + rng.uniform(-0.28, 0.28)
        elev = rng.uniform(0.42, 0.72)
        limb_len = crown_spread * rng.uniform(0.75, 1.05)
        p0 = Vector((0.0, 0.0, trunk_h * rng.uniform(0.82, 1.0)))
        dir_v = Vector((math.cos(ang) * math.cos(elev), math.sin(ang) * math.cos(elev), math.sin(elev))).normalized()
        p1 = p0 + dir_v * (limb_len * 0.52) + Vector((0, 0, 0.35))
        p2 = p0 + dir_v * limb_len
        add_curved_tube(bm, uv_layer, 0, [p0, p1, p2], [r_base * 0.42, r_base * 0.26, r_base * 0.12], segs=5)
        canopy_centers.append((p2, crown_spread * rng.uniform(0.46, 0.64)))

    # Populate each limb cluster with overlapping multi-angled curved alpha leaf cards
    for center, rad in canopy_centers:
        for ci in range(cards_per_limb):
            a_z = rng.uniform(0.0, math.tau)
            a_x = rng.uniform(-0.55, 0.85)
            a_y = rng.uniform(-0.65, 0.65)
            off = Vector((
                rng.uniform(-rad * 0.55, rad * 0.55),
                rng.uniform(-rad * 0.55, rad * 0.55),
                rng.uniform(-rad * 0.35, rad * 0.50),
            ))
            c_sz = rad * rng.uniform(1.05, 1.48)
            xf = Matrix.Translation(center + off) @ Euler((a_x, a_y, a_z), "XYZ").to_matrix().to_4x4()
            add_arched_card(bm, uv_layer, 1, xf @ Matrix.Translation((0.0, -c_sz * 0.42, 0.0)), c_sz * 0.96, c_sz, arch=0.38, droop=0.18)


def build_cc0_alpha_tree(slug: str, target_h: float, seed: int) -> Path | None:
    tdir = RAW_TREE_TEX_DIR / slug
    if not (tdir / "foliage_rgba.png").exists():
        print(f"[SKIP] {slug}: missing {tdir / 'foliage_rgba.png'}")
        return None
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rng = random.Random(seed)
    bark_mat = make_bark_mat(f"{slug}_Bark", tdir)
    fol_mat = make_foliage_mat(f"{slug}_Foliage_Leaves", tdir)

    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    if slug == "pine_tree_01":
        build_tree_pine(bm, uv_layer, rng)
    elif slug == "fir_tree_01":
        build_tree_fir(bm, uv_layer, rng)
    elif slug == "island_tree_01":
        build_tree_broadleaf(bm, uv_layer, rng, height=target_h, n_limbs=6, cards_per_limb=11, crown_spread=3.4)
    else:
        build_tree_broadleaf(bm, uv_layer, rng, height=target_h, n_limbs=5, cards_per_limb=9, crown_spread=2.7)

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(slug)
    bm.to_mesh(mesh)
    bm.free()
    mesh.materials.append(bark_mat)
    mesh.materials.append(fol_mat)

    obj = bpy.data.objects.new(slug, mesh)
    bpy.context.collection.objects.link(obj)
    normalize_to_ground_and_height(obj, target_h)
    tris = count_tris(obj)

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    out_path = OUT_DIR / f"{slug}.glb"
    bpy.ops.export_scene.gltf(filepath=str(out_path), export_format="GLB", use_selection=True, export_yup=True, export_materials="EXPORT")
    print(f"  [TREE]  {slug}: h={target_h:.2f}m | tris={tris} | mats=2 | {out_path.stat().st_size/1024:.1f} KB")
    return out_path


def render_contact_sheet(glbs: list[Path]) -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.mesh.primitive_plane_add(size=120.0, location=(0.0, 0.0, 0.0))
    gnd = bpy.context.active_object
    gm = bpy.data.materials.new("PreviewGround")
    gm.use_nodes = True
    bsdf = gm.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = (0.34, 0.48, 0.22, 1.0)
        bsdf.inputs["Roughness"].default_value = 0.92
    gnd.data.materials.append(gm)

    back_row = ["pine_tree_01", "fir_tree_01", "island_tree_01", "tree_small_02"]
    front_row = ["shrub_sorrel_01", "boulder_01", "fern_02", "dandelion_01", "wine_barrel_01"]
    by_slug = {p.stem: p for p in glbs}

    for i, slug in enumerate(back_row):
        if slug not in by_slug:
            continue
        bpy.ops.import_scene.gltf(filepath=str(by_slug[slug]))
        for o in bpy.context.selected_objects:
            o.location.x += -13.5 + i * 9.0
            o.location.y += 6.0

    for i, slug in enumerate(front_row):
        if slug not in by_slug:
            continue
        bpy.ops.import_scene.gltf(filepath=str(by_slug[slug]))
        for o in bpy.context.selected_objects:
            o.location.x += -11.0 + i * 5.5
            o.location.y += -4.5
            if slug in ("fern_02", "dandelion_01"):
                o.scale *= 2.4

    sun_d = bpy.data.lights.new("Sun", type="SUN")
    sun_d.energy = 3.2
    sun_o = bpy.data.objects.new("Sun", sun_d)
    sun_o.rotation_euler = Euler((math.radians(48), math.radians(15), math.radians(32)), "XYZ")
    bpy.context.collection.objects.link(sun_o)

    world = bpy.data.worlds.new("W")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.50, 0.74, 0.96, 1.0)
        bg.inputs["Strength"].default_value = 1.15
    bpy.context.scene.world = world

    cam_d = bpy.data.cameras.new("Cam")
    cam_d.lens = 30.0
    cam_o = bpy.data.objects.new("Cam", cam_d)
    cam_o.location = Vector((0.0, -24.5, 6.8))
    cam_o.rotation_euler = (Vector((0.0, 1.0, 3.8)) - cam_o.location).to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(cam_o)
    bpy.context.scene.camera = cam_o

    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = str(PREVIEW_PATH)
    bpy.ops.render.render(write_still=True)
    print(f"  [RENDER] {PREVIEW_PATH}")


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    exported: list[Path] = []
    for slug, th, max_t, is_f in FULL_MODEL_SPECS:
        p = process_full_model(slug, th, max_t, is_f)
        if p:
            exported.append(p)
    for idx, (slug, th) in enumerate([
        ("pine_tree_01", 12.5),
        ("fir_tree_01", 11.5),
        ("island_tree_01", 9.5),
        ("tree_small_02", 7.5),
    ]):
        p = build_cc0_alpha_tree(slug, th, seed=2026 + idx * 97)
        if p:
            exported.append(p)
    if exported:
        render_contact_sheet(exported)
    total_mb = sum(p.stat().st_size for p in exported) / (1024.0 * 1024.0)
    print(f"Done: {len(exported)}/9 nature assets, total={total_mb:.2f} MB")


if __name__ == "__main__":
    main()
