"""Build 6 additional biome-specific CC0 nature .glb assets (and tighten boulder_01/dandelion_01).

Creates in game/assets/3d/nature/:
  - sakura_tree_01.glb   (8.5m pink cherry blossom tree for Inazuma)
  - autumn_tree_01.glb   (8.5m golden-amber ginkgo/maple tree for Liyue & Natlan)
  - jungle_palm_01.glb   (10.5m curved tropical palm for Sumeru Forest & Desert)
  - jungle_canopy_01.glb (14.5m tall wide rainforest canopy tree for Sumeru Forest)
  - snow_pine_01.glb     (11.8m snow-dusted winter fir for Snezhnaya & Nod-Krai)
  - red_boulder_01.glb   (2.4m sandstone/terracotta decimated Poly Haven boulder_01)

Also re-exports boulder_01.glb (~1,400 tris instead of 26k!) and dandelion_01.glb.
Renders /tmp/nature_pack_v2_preview.png showing all 6 new biome species.

Usage:
  blender -b -P tools/blender/build_biome_nature.py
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
DERIVED_TEX_DIR = REPO_ROOT / "tools" / "blender" / "raw" / "biome_tree_tex"
PREVIEW_PATH = Path("/tmp/nature_pack_v2_preview.png")


def tint_rgba_card(src_png: Path, dst_png: Path, mode: str) -> None:
    dst_png.parent.mkdir(parents=True, exist_ok=True)
    with Image.open(src_png) as im:
        rgba = im.convert("RGBA")
        r, g, b, a = rgba.split()
        rgb = Image.merge("RGB", (r, g, b))
        if mode == "sakura":
            # Soft cherry-blossom pink/white tint preserving leaf alpha silhouette
            gray = ImageOps.grayscale(rgb)
            rgb = ImageOps.colorize(gray, black="#BE4B7B", mid="#F9A8D4", white="#FFF1F7")
        elif mode == "autumn":
            gray = ImageOps.grayscale(rgb)
            rgb = ImageOps.colorize(gray, black="#9A3412", mid="#F59E0B", white="#FDE047")
        elif mode == "emerald":
            rgb = ImageEnhance.Color(rgb).enhance(1.25)
            rgb = ImageEnhance.Brightness(rgb).enhance(1.06)
            rr, gg, bb = rgb.split()
            gg = gg.point(lambda v: min(255, int(v * 1.12)))
            rgb = Image.merge("RGB", (rr, gg, bb))
        elif mode == "snow_pine":
            # Blend cool winter pine with frosted white snow highlights on upper tips
            gray = ImageOps.grayscale(rgb)
            dark_pine = ImageOps.colorize(gray, black="#0F2E28", mid="#2D6A5E", white="#CFE8F3")
            # Snow dust mask stronger toward top/brighter pixels
            out_rgb = Image.new("RGB", rgb.size)
            dp_px = dark_pine.load()
            g_px = gray.load()
            o_px = out_rgb.load()
            w, h = rgb.size
            for y in range(h):
                y_fac = max(0.0, 1.0 - (y / float(h)) * 1.15)
                for x in range(w):
                    pr, pg, pb = dp_px[x, y]
                    snow_t = min(0.82, max(0.0, (g_px[x, y] - 75.0) / 145.0) * 0.72 + y_fac * 0.35)
                    o_px[x, y] = (
                        int(pr * (1 - snow_t) + 236 * snow_t),
                        int(pg * (1 - snow_t) + 244 * snow_t),
                        int(pb * (1 - snow_t) + 252 * snow_t),
                    )
            rgb = out_rgb
        out = Image.merge("RGBA", (*rgb.split(), a))
        out.save(dst_png, "PNG", optimize=True)


def make_palm_frond_card(dst_png: Path) -> None:
    """Create crisp 512x512 RGBA tropical palm frond card with central rachis & radiating leaflets."""
    dst_png.parent.mkdir(parents=True, exist_ok=True)
    from PIL import ImageDraw
    w, h = 512, 512
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    # Central spine from bottom (256, 495) to tip (256, 20)
    draw.line([(256, 498), (256, 24)], fill=(78, 122, 42, 255), width=10)
    n_pairs = 18
    for i in range(n_pairs):
        t = i / float(n_pairs - 1)
        y0 = 455 - t * 410
        span = math.sin(max(0.08, t) * math.pi * 0.92) * 215.0 + 18.0
        for side in (-1.0, 1.0):
            x_tip = 256 + side * span
            y_tip = y0 - 24 - (1.0 - t) * 18
            y_mid = (y0 + y_tip) * 0.5 - 6
            col = (44 + int(t * 28), 118 + int(t * 40), 38 + int(t * 14), 255)
            poly = [
                (256, y0 + 5),
                (256 + side * span * 0.55, y_mid - 9),
                (x_tip, y_tip),
                (256 + side * span * 0.55, y_mid + 8),
                (256, y0 - 4),
            ]
            draw.polygon(poly, fill=col)
    img.save(dst_png, "PNG", optimize=True)


def make_bark_mat(name: str, diff_p: Path, nor_p: Path | None, tint: tuple[float, float, float] = (1, 1, 1)) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = 0.90
    if diff_p.exists():
        img = bpy.data.images.load(str(diff_p), check_existing=True)
        img.pack()
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        if tint != (1, 1, 1):
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs["Factor"].default_value = 1.0
            mix.inputs["B"].default_value = (*tint, 1.0)
            nt.links.new(tex.outputs["Color"], mix.inputs["A"])
            nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
        else:
            nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    if nor_p and nor_p.exists():
        img_n = bpy.data.images.load(str(nor_p), check_existing=True)
        img_n.colorspace_settings.name = "Non-Color"
        img_n.pack()
        tex_n = nt.nodes.new("ShaderNodeTexImage")
        tex_n.image = img_n
        nm = nt.nodes.new("ShaderNodeNormalMap")
        nm.inputs["Strength"].default_value = 0.9
        nt.links.new(tex_n.outputs["Color"], nm.inputs["Color"])
        nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    return mat


def make_foliage_mat(name: str, rgba_p: Path) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = 0.78
    img = bpy.data.images.load(str(rgba_p), check_existing=True)
    img.pack()
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
    mat.use_backface_culling = False
    for attr, val in [("blend_method", "CLIP"), ("alpha_threshold", 0.40), ("surface_render_method", "DITHERED")]:
        if hasattr(mat, attr):
            try:
                setattr(mat, attr, val)
            except Exception:
                pass
    return mat


def add_curved_tube(bm, uv_layer, mat_idx, pts, radii, segs=7):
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
            for lp, uv in zip(f.loops, [(k / segs * 2, i * 0.6), ((k + 1) / segs * 2, i * 0.6), ((k + 1) / segs * 2, (i + 1) * 0.6), (k / segs * 2, (i + 1) * 0.6)]):
                lp[uv_layer].uv = uv


def add_arched_card(bm, uv_layer, mat_idx, m, width, length, arch=0.32, droop=0.22):
    us, vs = [0.0, 0.5, 1.0], [0.0, 0.5, 1.0]
    grid = []
    for vt in vs:
        row = []
        y = vt * length
        zd = -droop * (vt * vt) * length
        for ut in us:
            x = (ut - 0.5) * width
            za = arch * (1.0 - (2.0 * ut - 1.0) ** 2) * width * 0.42
            row.append(bm.verts.new(m @ Vector((x, y, za + zd))))
        grid.append(row)
    for j in range(2):
        for i in range(2):
            f = bm.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
            f.material_index = mat_idx
            f.smooth = True
            for lp, uv in zip(f.loops, [(us[i], vs[j]), (us[i + 1], vs[j]), (us[i + 1], vs[j + 1]), (us[i], vs[j + 1])]):
                lp[uv_layer].uv = uv


def finalize_and_export_obj(obj: bpy.types.Object, target_h: float, out_path: Path) -> None:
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
    bpy.ops.export_scene.gltf(filepath=str(out_path), export_format="GLB", use_selection=True, export_yup=True, export_materials="EXPORT")
    print(f"  [OK] {out_path.name}: h={target_h:.2f}m | {out_path.stat().st_size/1024:.1f} KB")


def build_broadleaf_variant(slug: str, height: float, rgba_p: Path, bark_dir: Path, bark_tint, n_limbs: int, cards_per_limb: int, spread: float, lean: float, seed: int) -> Path:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rng = random.Random(seed)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    trunk_h = height * 0.48
    pts = [Vector((lean * (i / 3.0) ** 1.4, math.sin(i) * 0.14, i * trunk_h / 3.0)) for i in range(4)]
    rb = 0.46 * (height / 9.5)
    add_curved_tube(bm, uv, 0, pts, [rb * 1.3, rb * 0.88, rb * 0.72, rb * 0.56], segs=7)
    centers = [(pts[-1] + Vector((0, 0, height * 0.24)), spread * 0.65)]
    for li in range(n_limbs):
        ang = (li / n_limbs) * math.tau + rng.uniform(-0.26, 0.26)
        elev = rng.uniform(0.36, 0.66)
        llen = spread * rng.uniform(0.80, 1.12)
        p0 = pts[-1] + Vector((0, 0, -height * 0.06))
        dv = Vector((math.cos(ang) * math.cos(elev), math.sin(ang) * math.cos(elev), math.sin(elev))).normalized()
        add_curved_tube(bm, uv, 0, [p0, p0 + dv * llen * 0.55 + Vector((0, 0, 0.3)), p0 + dv * llen], [rb * 0.42, rb * 0.25, rb * 0.11], segs=5)
        centers.append((p0 + dv * llen, spread * rng.uniform(0.48, 0.66)))
    for c, rad in centers:
        for _ in range(cards_per_limb):
            off = Vector((rng.uniform(-rad * 0.55, rad * 0.55), rng.uniform(-rad * 0.55, rad * 0.55), rng.uniform(-rad * 0.28, rad * 0.44)))
            csz = rad * rng.uniform(1.08, 1.45)
            m = Matrix.Translation(c + off) @ Euler((rng.uniform(-0.45, 0.75), rng.uniform(-0.55, 0.55), rng.uniform(0, math.tau)), "XYZ").to_matrix().to_4x4()
            add_arched_card(bm, uv, 1, m @ Matrix.Translation((0, -csz * 0.42, 0)), csz * 0.96, csz, arch=0.35, droop=0.18)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(slug)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(make_bark_mat(f"{slug}_Bark", bark_dir / "bark_512.jpg", bark_dir / "bark_nor_512.jpg", bark_tint))
    me.materials.append(make_foliage_mat(f"{slug}_Leaves", rgba_p))
    ob = bpy.data.objects.new(slug, me)
    bpy.context.collection.objects.link(ob)
    out = OUT_DIR / f"{slug}.glb"
    finalize_and_export_obj(ob, height, out)
    return out


def build_snow_pine(rgba_p: Path) -> Path:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rng = random.Random(7711)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    pts = [Vector((0, 0, i * (11.5 / 7.0))) for i in range(8)]
    add_curved_tube(bm, uv, 0, pts, [0.42, 0.30, 0.25, 0.21, 0.17, 0.12, 0.07, 0.03], segs=7)
    for wi in range(11):
        frac = wi / 10.0
        wz = 1.55 + frac * 9.6
        nb = 8 if wi < 5 else (6 if wi < 8 else 5)
        bl = 3.65 * (1.0 - frac * 0.72)
        bw = bl * 0.92
        for bi in range(nb):
            ang = (bi / nb) * math.tau + wi * 0.58 + rng.uniform(-0.18, 0.18)
            m = Matrix.Translation((0, 0, wz)) @ Matrix.Rotation(ang, 4, "Z") @ Matrix.Rotation(-0.22 + frac * 0.36, 4, "X")
            add_arched_card(bm, uv, 1, m, bw, bl, arch=0.35, droop=0.32)
            if wi < 8:
                add_arched_card(bm, uv, 1, m @ Matrix.Rotation(math.radians(38 if bi % 2 == 0 else -38), 4, "Y"), bw * 0.72, bl * 0.92, arch=0.2, droop=0.24)
    for ci in range(3):
        m = Matrix.Translation((0, 0, 10.7)) @ Matrix.Rotation(ci * math.tau / 3.0, 4, "Z") @ Matrix.Rotation(math.radians(74), 4, "X")
        add_arched_card(bm, uv, 1, m, 1.0, 1.5, arch=0.15, droop=0.05)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("snow_pine_01")
    bm.to_mesh(me)
    bm.free()
    bdir = RAW_TREE_TEX_DIR / "fir_tree_01"
    me.materials.append(make_bark_mat("snow_pine_Bark", bdir / "bark_512.jpg", bdir / "bark_nor_512.jpg", (0.72, 0.76, 0.84)))
    me.materials.append(make_foliage_mat("snow_pine_Needles_Leaves", rgba_p))
    ob = bpy.data.objects.new("snow_pine_01", me)
    bpy.context.collection.objects.link(ob)
    out = OUT_DIR / "snow_pine_01.glb"
    finalize_and_export_obj(ob, 11.8, out)
    return out


def build_palm(rgba_p: Path) -> Path:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    rng = random.Random(4421)
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    # Gracefully curved tropical palm trunk
    pts = [Vector((math.sin(i * 0.25) * 1.4, 0.0, i * 1.35)) for i in range(8)]
    add_curved_tube(bm, uv, 0, pts, [0.46, 0.36, 0.31, 0.27, 0.24, 0.21, 0.19, 0.17], segs=7)
    crown = pts[-1]
    for fi in range(10):
        ang = (fi / 10.0) * math.tau + rng.uniform(-0.15, 0.15)
        pitch = 0.22 if fi % 2 == 0 else -0.05
        m = Matrix.Translation(crown) @ Matrix.Rotation(ang, 4, "Z") @ Matrix.Rotation(pitch, 4, "X")
        add_arched_card(bm, uv, 1, m, 2.25, rng.uniform(3.9, 4.7), arch=0.45, droop=0.48)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("jungle_palm_01")
    bm.to_mesh(me)
    bm.free()
    bdir = RAW_TREE_TEX_DIR / "pine_tree_01"
    me.materials.append(make_bark_mat("jungle_palm_Bark", bdir / "bark_512.jpg", bdir / "bark_nor_512.jpg", (0.95, 0.85, 0.68)))
    me.materials.append(make_foliage_mat("jungle_palm_Fronds_Leaves", rgba_p))
    ob = bpy.data.objects.new("jungle_palm_01", me)
    bpy.context.collection.objects.link(ob)
    out = OUT_DIR / "jungle_palm_01.glb"
    finalize_and_export_obj(ob, 10.5, out)
    return out


def rebuild_boulders_tight() -> Path:
    """Re-export boulder_01 (~1,400 tris, ~220 KB) + red_boulder_01 sandstone variant for Natlan/Desert."""
    gltf_p = RAW_MODELS_DIR / "boulder_01" / "boulder_01.gltf"
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(gltf_p))
    ob = [o for o in bpy.context.scene.objects if o.type == "MESH"][0]
    ob.name = "boulder_01"
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
    mod = ob.modifiers.new("Dec", type="DECIMATE")
    mod.decimate_type = "COLLAPSE"
    mod.ratio = 0.025
    bpy.ops.object.modifier_apply(modifier=mod.name)
    # Downscale embedded textures to 512px
    for slot in ob.material_slots:
        if slot.material and slot.material.node_tree:
            for n in slot.material.node_tree.nodes:
                if n.type == "TEX_IMAGE" and n.image and max(n.image.size) > 512:
                    n.image.scale(512, 512)
                    n.image.pack()
    finalize_and_export_obj(ob, 2.20, OUT_DIR / "boulder_01.glb")

    # Tinted sandstone/terracotta variant for Natlan & Sumeru Desert
    for slot in ob.material_slots:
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
    ob.name = "red_boulder_01"
    out_red = OUT_DIR / "red_boulder_01.glb"
    finalize_and_export_obj(ob, 2.40, out_red)
    return out_red


def render_preview(glbs: list[Path]) -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.mesh.primitive_plane_add(size=100.0)
    gnd = bpy.context.active_object
    gm = bpy.data.materials.new("G")
    gm.use_nodes = True
    gm.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.34, 0.44, 0.26, 1.0)
    gnd.data.materials.append(gm)
    for i, p in enumerate(glbs):
        bpy.ops.import_scene.gltf(filepath=str(p))
        for o in bpy.context.selected_objects:
            o.location.x += -18.0 + i * 7.2
            o.location.y += 2.0
    sun_d = bpy.data.lights.new("S", type="SUN")
    sun_d.energy = 3.2
    sun_o = bpy.data.objects.new("S", sun_d)
    sun_o.rotation_euler = Euler((math.radians(48), math.radians(15), math.radians(32)), "XYZ")
    bpy.context.collection.objects.link(sun_o)
    w = bpy.data.worlds.new("W")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.50, 0.74, 0.96, 1.0)
    bpy.context.scene.world = w
    cd = bpy.data.cameras.new("C")
    cd.lens = 28.0
    co = bpy.data.objects.new("C", cd)
    co.location = Vector((0.0, -29.0, 8.2))
    co.rotation_euler = (Vector((0.0, 2.0, 5.2)) - co.location).to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(co)
    bpy.context.scene.camera = co
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x = 1280
    sc.render.resolution_y = 720
    sc.render.filepath = str(PREVIEW_PATH)
    bpy.ops.render.render(write_still=True)
    print(f"  [RENDER] {PREVIEW_PATH}")


def build_grass_clump(card_png: Path) -> Path:
    """Build low-poly intersecting alpha-cutout grass tuft (<= 120 tris)."""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bm = bmesh.new()
    uv_layer = bm.loops.layers.uv.new("UVMap")
    n_cards = 4
    rng = random.Random(3099)
    for ci in range(n_cards):
        yaw = (ci / float(n_cards)) * math.pi + rng.uniform(-0.14, 0.14)
        tilt = rng.uniform(0.08, 0.22) * (1.0 if ci % 2 == 0 else -1.0)
        w = rng.uniform(0.95, 1.25)
        h = rng.uniform(0.75, 1.05)
        # 2 vertical segments slightly bowed outward for organic silhouette
        segs = 2
        mat_rot = Matrix.Rotation(yaw, 4, "Z") @ Matrix.Rotation(tilt, 4, "X")
        rows = []
        for s in range(segs + 1):
            v = s / float(segs)
            z = v * h
            bend = v * v * 0.16
            p_l = mat_rot @ Vector((-w * 0.5, bend, z))
            p_r = mat_rot @ Vector((w * 0.5, bend, z))
            rows.append((bm.verts.new(p_l), bm.verts.new(p_r), v))
        for s in range(segs):
            vl0, vr0, v0 = rows[s]
            vl1, vr1, v1 = rows[s + 1]
            f = bm.faces.new((vl0, vr0, vr1, vl1))
            uvs = [(0.0, v0), (1.0, v0), (1.0, v1), (0.0, v1)]
            for lp, uv in zip(f.loops, uvs):
                lp[uv_layer].uv = uv
    me = bpy.data.meshes.new("grass_clump_01")
    bm.to_mesh(me)
    bm.free()
    # Bias shading normals upward so crossed cards blend smoothly with terrain lighting
    me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
    ob = bpy.data.objects.new("grass_clump_01", me)
    bpy.context.collection.objects.link(ob)
    mat = bpy.data.materials.new(name="grass_foliage_mat")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Roughness"].default_value = 0.85
    if card_png.exists():
        img = bpy.data.images.load(str(card_png), check_existing=True)
        img.pack()
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = img
        nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
        nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
    ob.data.materials.append(mat)
    out_p = OUT_DIR / "grass_clump_01.glb"
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(
        filepath=str(out_p),
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
    )
    me.calc_loop_triangles()
    print(f"  [EXPORT] {out_p.name}: {len(me.loop_triangles)} tris, {out_p.stat().st_size / 1024.0:.1f} KB")
    return out_p


def main() -> None:
    import sys
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    only: set[str] = set()
    if "--only" in argv:
        idx = argv.index("--only")
        if idx + 1 < len(argv):
            only = {s.strip() for s in argv[idx + 1].split(",") if s.strip()}

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    # Textures are pre-generated by system python3 into tools/blender/raw/biome_tree_tex/
    built: list[Path] = []
    if not only or "sakura_tree_01" in only:
        built.append(build_broadleaf_variant("sakura_tree_01", 8.5, DERIVED_TEX_DIR / "sakura_rgba.png", RAW_TREE_TEX_DIR / "island_tree_01", (0.72, 0.56, 0.58), 6, 12, 3.8, 1.1, 3001))
    if not only or "autumn_tree_01" in only:
        built.append(build_broadleaf_variant("autumn_tree_01", 8.5, DERIVED_TEX_DIR / "autumn_rgba.png", RAW_TREE_TEX_DIR / "tree_small_02", (0.95, 0.80, 0.68), 5, 11, 3.2, 0.4, 3002))
    if not only or "jungle_palm_01" in only:
        built.append(build_palm(DERIVED_TEX_DIR / "palm_frond_rgba.png"))
    if not only or "jungle_canopy_01" in only:
        built.append(build_broadleaf_variant("jungle_canopy_01", 14.5, DERIVED_TEX_DIR / "emerald_rgba.png", RAW_TREE_TEX_DIR / "island_tree_01", (0.88, 0.82, 0.68), 7, 13, 5.2, 0.5, 3004))
    if not only or "snow_pine_01" in only:
        built.append(build_snow_pine(DERIVED_TEX_DIR / "snow_pine_rgba.png"))
    if not only or "boulders" in only:
        built.append(rebuild_boulders_tight())
    if not only or "grass_clump_01" in only:
        built.append(build_grass_clump(DERIVED_TEX_DIR / "grass_clump_rgba.png"))
    if not only and built:
        render_preview(built[:6])
    tot = sum(p.stat().st_size for p in OUT_DIR.glob("*.glb")) / (1024 * 1024)
    print(f"Total nature pack size ({len(list(OUT_DIR.glob('*.glb')))} GLBs): {tot:.2f} MB")


if __name__ == "__main__":
    main()
