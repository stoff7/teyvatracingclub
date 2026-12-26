"""Headless Blender 5.2 generator for high-craft stylized organic foliage & rock props.

Replaces primitive stick-and-ball props in game/assets/3d/props/*.glb with:
  - Multi-branch trunks with flared buttress roots
  - Layered faceted leaf-cluster canopies, sweeping sakura blossom pads,
    jagged drooping pine whorls, individually arched feathered palm fronds
  - Stratified craggy boulders and flat-bottomed cumulus clouds

Outputs:
  game/assets/3d/props/{trunk,canopy}_{broadleaf,jungle,sakura,pine,palm}.glb
  game/assets/3d/props/{bush_cluster,boulder_rock,cloud_cluster}.glb

Usage:
  blender -b -P tools/blender/build_foliage_props.py -- --out-dir game/assets/3d/props --render-preview /tmp/trc_foliage_preview.png
"""

from __future__ import annotations

import argparse
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector


def parse_args() -> argparse.Namespace:
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []
    parser = argparse.ArgumentParser(description="Build organic foliage & rock .glb props")
    parser.add_argument("--out-dir", type=str, default="game/assets/3d/props")
    parser.add_argument("--render-preview", type=str, default="")
    return parser.parse_args(argv)


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(name: str, color: tuple[float, float, float], roughness: float = 0.85) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    mat.diffuse_color = (*color, 1.0)
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = (*color, 1.0)
        bsdf.inputs["Roughness"].default_value = roughness
    return mat


def create_mesh_obj(name: str, bm: bmesh.types.BMesh, mat: bpy.types.Material, smooth: bool = False) -> bpy.types.Object:
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    if smooth:
        mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    else:
        mesh.polygons.foreach_set("use_smooth", [False] * len(mesh.polygons))
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    obj.data.materials.append(mat)
    bpy.context.collection.objects.link(obj)
    return obj


def _basis_from_tangent(tangent: Vector) -> tuple[Vector, Vector]:
    t = tangent.normalized()
    ref = Vector((0.0, 1.0, 0.0)) if abs(t.y) < 0.85 else Vector((1.0, 0.0, 0.0))
    u = t.cross(ref).normalized()
    v = t.cross(u).normalized()
    return u, v


def add_branch_tube(
    bm: bmesh.types.BMesh,
    pts: list[Vector],
    radii: list[float],
    segs: int = 7,
    flute_amp: float = 0.0,
    flute_freq: int = 4,
    cap_end: bool = True,
) -> None:
    rings = []
    n = len(pts)
    for i in range(n):
        if i == 0:
            tan = (pts[1] - pts[0])
        elif i == n - 1:
            tan = (pts[-1] - pts[-2])
        else:
            tan = (pts[i + 1] - pts[i - 1])
        if tan.length < 1e-5:
            tan = Vector((0.0, 0.0, 1.0))
        u, v = _basis_from_tangent(tan)
        r_base = radii[i]
        ring = []
        root_t = max(0.0, 1.0 - (i / max(1.0, n - 1.0)) * 2.5)
        for k in range(segs):
            th = (k / segs) * math.tau
            flute = 1.0 + flute_amp * root_t * math.cos(th * flute_freq)
            r = r_base * flute
            pos = pts[i] + (u * math.cos(th) + v * math.sin(th)) * r
            ring.append(bm.verts.new(pos))
        rings.append(ring)

    for i in range(n - 1):
        ra, rb = rings[i], rings[i + 1]
        for k in range(segs):
            kn = (k + 1) % segs
            bm.faces.new((ra[k], ra[kn], rb[kn], rb[k]))

    if cap_end and len(rings[-1]) >= 3:
        bm.faces.new(rings[-1])
    if len(rings[0]) >= 3:
        bm.faces.new(list(reversed(rings[0])))


def add_leaf_tuft(
    bm: bmesh.types.BMesh,
    center: Vector,
    scale: Vector,
    rot_euler: tuple[float, float, float] = (0.0, 0.0, 0.0),
    subdiv: int = 1,
    flatten_bottom: float = 0.0,
    crag_amp: float = 0.16,
    rng: random.Random | None = None,
) -> None:
    """Create a sculpted faceted stylized foliage cluster (never a plain sphere)."""
    tmp = bmesh.new()
    bmesh.ops.create_icosphere(tmp, subdivisions=subdiv, radius=1.0)
    seed_off = rng.uniform(0.0, 100.0) if rng else 13.7
    rot_mat = Euler(rot_euler, "XYZ").to_matrix()
    for v in tmp.verts:
        p = v.co.copy()
        n = (
            math.sin(p.x * 3.1 + seed_off) * 0.5
            + math.cos(p.y * 2.7 - seed_off * 0.6) * 0.35
            + math.sin(p.z * 3.9 + seed_off * 0.3) * 0.35
        )
        disp = 1.0 + n * crag_amp
        p *= disp
        if flatten_bottom > 0.0 and p.z < 0.0:
            p.z *= (1.0 - flatten_bottom)
        p.x *= scale.x
        p.y *= scale.y
        p.z *= scale.z
        v.co = center + rot_mat @ p

    # Copy tmp into bm
    vert_map = {}
    for v in tmp.verts:
        vert_map[v] = bm.verts.new(v.co)
    for f in tmp.faces:
        bm.faces.new([vert_map[v] for v in f.verts])
    tmp.free()


def build_broadleaf_pair(bark_mat: bpy.types.Material, leaf_mat: bpy.types.Material, jungle: bool = False) -> tuple[bpy.types.Object, bpy.types.Object]:
    rng = random.Random(204 if jungle else 101)
    h = 7.2 if jungle else 4.6
    r0 = 0.85 if jungle else 0.48
    bm_t = bmesh.new()
    bm_c = bmesh.new()

    # Main sinuous trunk with flared root buttresses
    trunk_pts = [
        Vector((0.0, 0.0, 0.0)),
        Vector((0.08, -0.05, h * 0.25)),
        Vector((-0.10, 0.09, h * 0.52)),
        Vector((0.04, 0.04, h * 0.78)),
        Vector((0.0, -0.02, h * 0.96)),
    ]
    trunk_r = [r0 * 1.28, r0 * 0.82, r0 * 0.62, r0 * 0.46, r0 * 0.28]
    add_branch_tube(bm_t, trunk_pts, trunk_r, segs=8, flute_amp=0.22, flute_freq=5)

    # Flared surface roots
    n_roots = 5 if jungle else 4
    for ri in range(n_roots):
        ang = (ri / n_roots) * math.tau + rng.uniform(-0.2, 0.2)
        d = Vector((math.cos(ang), math.sin(ang), 0.0))
        root_len = r0 * (2.6 if jungle else 2.1)
        pts = [
            d * (r0 * 0.35) + Vector((0.0, 0.0, h * (0.20 if jungle else 0.16))),
            d * (root_len * 0.55) + Vector((0.0, 0.0, h * 0.07)),
            d * root_len + Vector((0.0, 0.0, -0.05)),
        ]
        add_branch_tube(bm_t, pts, [r0 * 0.34, r0 * 0.22, r0 * 0.08], segs=6)

    # Primary & secondary limbs + leaf tuft clusters
    n_limbs = 6 if jungle else 5
    tip_positions: list[Vector] = [Vector((0.0, 0.0, h + (1.8 if jungle else 1.2)))]
    for li in range(n_limbs):
        ang = (li / n_limbs) * math.tau + rng.uniform(-0.25, 0.25)
        start_z = h * rng.uniform(0.54, 0.76)
        reach = (3.4 if jungle else 2.0) * rng.uniform(0.82, 1.18)
        end_z = h * rng.uniform(0.95, 1.20) + (0.8 if jungle else 0.4)
        d = Vector((math.cos(ang), math.sin(ang), 0.0))
        p0 = Vector((0.0, 0.0, start_z))
        p1 = d * (reach * 0.48) + Vector((0.0, 0.0, (start_z + end_z) * 0.5 + 0.35))
        p2 = d * reach + Vector((0.0, 0.0, end_z))
        add_branch_tube(bm_t, [p0, p1, p2], [r0 * 0.32, r0 * 0.20, r0 * 0.09], segs=6)
        tip_positions.append(p2)

        # Secondary twig
        twig_ang = ang + rng.choice([-0.55, 0.55])
        td = Vector((math.cos(twig_ang), math.sin(twig_ang), 0.0))
        tp2 = p1 + td * (reach * 0.52) + Vector((0.0, 0.0, rng.uniform(0.4, 1.0)))
        add_branch_tube(bm_t, [p1, tp2], [r0 * 0.16, r0 * 0.06], segs=5)
        tip_positions.append(tp2)

    # Organic faceted canopy tufts around branch tips
    base_rad = 1.95 if jungle else 1.18
    for idx, tp in enumerate(tip_positions):
        sc_xy = base_rad * (1.28 if idx == 0 else rng.uniform(0.75, 1.15))
        sc_z = sc_xy * (0.48 if jungle else 0.62)
        add_leaf_tuft(
            bm_c,
            tp + Vector((rng.uniform(-0.25, 0.25), rng.uniform(-0.25, 0.25), rng.uniform(0.15, 0.55))),
            Vector((sc_xy, sc_xy * rng.uniform(0.82, 1.16), sc_z)),
            (rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), rng.uniform(0.0, math.tau)),
            subdiv=1,
            flatten_bottom=0.42 if jungle else 0.28,
            crag_amp=0.20,
            rng=rng,
        )
        # Smaller accent sub-tuft for silhouette breakup
        off = Vector((rng.uniform(-0.9, 0.9), rng.uniform(-0.9, 0.9), rng.uniform(-0.15, 0.45))) * (1.2 if jungle else 0.8)
        sub_r = sc_xy * rng.uniform(0.48, 0.68)
        add_leaf_tuft(
            bm_c,
            tp + off,
            Vector((sub_r, sub_r * 0.9, sub_r * 0.58)),
            (rng.uniform(-0.25, 0.25), rng.uniform(-0.25, 0.25), rng.uniform(0.0, math.tau)),
            subdiv=1,
            flatten_bottom=0.32,
            crag_amp=0.22,
            rng=rng,
        )

    prefix = "jungle" if jungle else "broadleaf"
    return (
        create_mesh_obj(f"trunk_{prefix}", bm_t, bark_mat, smooth=True),
        create_mesh_obj(f"canopy_{prefix}", bm_c, leaf_mat, smooth=False),
    )


def build_sakura_pair(bark_mat: bpy.types.Material, blossom_mat: bpy.types.Material) -> tuple[bpy.types.Object, bpy.types.Object]:
    rng = random.Random(303)
    bm_t = bmesh.new()
    bm_c = bmesh.new()

    # Dramatic gnarled leaning cherry trunk
    trunk_pts = [
        Vector((0.0, 0.0, 0.0)),
        Vector((-0.35, 0.05, 1.15)),
        Vector((-0.82, -0.10, 2.35)),
        Vector((-0.55, 0.12, 3.45)),
        Vector((0.15, 0.04, 4.15)),
    ]
    add_branch_tube(bm_t, trunk_pts, [0.58, 0.40, 0.31, 0.23, 0.14], segs=8, flute_amp=0.20, flute_freq=4)

    # Flared roots
    for ri in range(4):
        ang = ri * math.pi * 0.5 + rng.uniform(-0.25, 0.25)
        d = Vector((math.cos(ang), math.sin(ang), 0.0))
        add_branch_tube(
            bm_t,
            [Vector((0.0, 0.0, 0.55)), d * 0.72 + Vector((0.0, 0.0, 0.2)), d * 1.15 + Vector((0.0, 0.0, -0.04))],
            [0.24, 0.15, 0.06],
            segs=6,
        )

    # Sweeping horizontal asymmetrical boughs
    boughs = [
        [Vector((-0.72, -0.08, 2.55)), Vector((-1.95, 0.45, 3.15)), Vector((-2.85, 0.75, 3.55))],
        [Vector((-0.55, 0.12, 3.25)), Vector((0.95, -0.85, 3.85)), Vector((2.25, -1.25, 4.05))],
        [Vector((-0.35, 0.08, 3.65)), Vector((1.10, 1.15, 4.25)), Vector((2.15, 1.75, 4.45))],
        [Vector((-0.62, -0.05, 3.05)), Vector((-1.35, -1.45, 3.70)), Vector((-1.85, -2.25, 4.15))],
        [Vector((0.15, 0.04, 4.15)), Vector((0.35, 0.18, 4.85)), Vector((0.45, 0.25, 5.20))],
    ]
    for pts in boughs:
        add_branch_tube(bm_t, pts, [0.22, 0.14, 0.07], segs=6)
        tip = pts[-1]
        # Layered horizontal Japanese sakura blossom pads (flat bottom, pillowy top)
        add_leaf_tuft(
            bm_c,
            tip + Vector((0.0, 0.0, 0.28)),
            Vector((1.75, 1.55, 0.56)),
            (rng.uniform(-0.08, 0.08), rng.uniform(-0.08, 0.08), rng.uniform(0.0, math.tau)),
            subdiv=1,
            flatten_bottom=0.68,
            crag_amp=0.18,
            rng=rng,
        )
        add_leaf_tuft(
            bm_c,
            tip + Vector((rng.uniform(-0.7, 0.7), rng.uniform(-0.7, 0.7), 0.62)),
            Vector((1.15, 1.05, 0.44)),
            (0.0, 0.0, rng.uniform(0.0, math.tau)),
            subdiv=1,
            flatten_bottom=0.62,
            crag_amp=0.20,
            rng=rng,
        )

    return (
        create_mesh_obj("trunk_sakura", bm_t, bark_mat, smooth=True),
        create_mesh_obj("canopy_sakura", bm_c, blossom_mat, smooth=False),
    )


def build_pine_pair(bark_mat: bpy.types.Material, pine_mat: bpy.types.Material) -> tuple[bpy.types.Object, bpy.types.Object]:
    rng = random.Random(404)
    bm_t = bmesh.new()
    bm_c = bmesh.new()

    # Tapered conifer trunk with roots
    add_branch_tube(
        bm_t,
        [Vector((0.0, 0.0, 0.0)), Vector((0.03, 0.02, 2.5)), Vector((-0.02, 0.0, 5.5)), Vector((0.0, 0.0, 8.2))],
        [0.36, 0.24, 0.14, 0.05],
        segs=7,
        flute_amp=0.15,
        flute_freq=4,
    )

    # 6 staggered jagged drooping evergreen bough tiers
    tiers = [
        (2.05, 2.55, 1.55, 7),
        (3.15, 2.22, 1.48, 7),
        (4.25, 1.85, 1.42, 6),
        (5.30, 1.48, 1.32, 6),
        (6.30, 1.08, 1.22, 5),
        (7.25, 0.66, 1.15, 5),
    ]
    for ti, (z_base, r_out, h_tier, n_pts) in enumerate(tiers):
        ang_off = ti * 0.42
        verts_top = []
        verts_bot = []
        center_top = bm_c.verts.new(Vector((0.0, 0.0, z_base + h_tier)))
        segs = n_pts * 2
        for k in range(segs):
            th = ang_off + (k / segs) * math.tau
            is_outer = (k % 2 == 0)
            rad = r_out * (rng.uniform(0.95, 1.18) if is_outer else rng.uniform(0.56, 0.72))
            droop = -0.32 if is_outer else 0.08
            vb = bm_c.verts.new(Vector((math.cos(th) * rad, math.sin(th) * rad, z_base + droop + rng.uniform(-0.08, 0.08))))
            verts_bot.append(vb)
            vt = bm_c.verts.new(Vector((math.cos(th) * (rad * 0.34), math.sin(th) * (rad * 0.34), z_base + h_tier * 0.58)))
            verts_top.append(vt)

        # Side sloped scalloped bough faces + underside closure
        center_under = bm_c.verts.new(Vector((0.0, 0.0, z_base + 0.18)))
        for k in range(segs):
            kn = (k + 1) % segs
            bm_c.faces.new((verts_bot[k], verts_bot[kn], verts_top[kn], verts_top[k]))
            bm_c.faces.new((verts_top[k], verts_top[kn], center_top))
            bm_c.faces.new((verts_bot[kn], verts_bot[k], center_under))

    return (
        create_mesh_obj("trunk_pine", bm_t, bark_mat, smooth=True),
        create_mesh_obj("canopy_pine", bm_c, pine_mat, smooth=False),
    )


def build_palm_pair(bark_mat: bpy.types.Material, frond_mat: bpy.types.Material) -> tuple[bpy.types.Object, bpy.types.Object]:
    rng = random.Random(505)
    bm_t = bmesh.new()
    bm_c = bmesh.new()

    # S-curved ringed palm trunk
    pts = []
    rads = []
    steps = 9
    for i in range(steps):
        t = i / (steps - 1)
        x = math.sin(t * math.pi * 0.85) * 0.88
        y = math.sin(t * math.pi * 0.5) * 0.18
        z = t * 6.9
        pts.append(Vector((x, y, z)))
        # Subtle bark ring modulation
        ring_bump = 1.08 if (i % 2 == 0) else 0.96
        rads.append((0.40 * (1.0 - t * 0.55)) * ring_bump)
    add_branch_tube(bm_t, pts, rads, segs=7)

    crown = pts[-1]
    # 11 individually arched feathered palm fronds at two elevation rings
    frond_defs = [(6, 3.25, 0.65, 1.05, 0.0)] + [(5, 2.55, 1.15, 0.55, 0.34)]
    for count, length, lift, droop, phase in frond_defs:
        for fi in range(count):
            ang = phase + (fi / count) * math.tau + rng.uniform(-0.14, 0.14)
            d = Vector((math.cos(ang), math.sin(ang), 0.0))
            perp = Vector((-math.sin(ang), math.cos(ang), 0.0))
            frond_segs = 5
            spine_l = []
            spine_r = []
            spine_m = []
            for s in range(frond_segs + 1):
                u = s / frond_segs
                dist = u * length
                arch_z = lift * math.sin(u * math.pi * 0.72) - droop * (u * u)
                w = math.sin(u * math.pi) * 0.58 + (0.06 if s == 0 else 0.0)
                mid = crown + d * dist + Vector((0.0, 0.0, arch_z))
                edge_drop = -0.18 * math.sin(u * math.pi)
                spine_m.append(bm_c.verts.new(mid))
                spine_l.append(bm_c.verts.new(mid + perp * w + Vector((0.0, 0.0, edge_drop))))
                spine_r.append(bm_c.verts.new(mid - perp * w + Vector((0.0, 0.0, edge_drop))))
            for s in range(frond_segs):
                # Crisp V-shaped arched frond (single-sided; material/engine renders double-sided cleanly)
                bm_c.faces.new((spine_m[s], spine_m[s + 1], spine_l[s + 1], spine_l[s]))
                bm_c.faces.new((spine_r[s], spine_r[s + 1], spine_m[s + 1], spine_m[s]))

    # Coconuts tucked under fronds
    for ci in range(3):
        ang = ci * math.tau / 3.0
        add_leaf_tuft(
            bm_t,
            crown + Vector((math.cos(ang) * 0.24, math.sin(ang) * 0.24, -0.22)),
            Vector((0.14, 0.14, 0.16)),
            subdiv=1,
            crag_amp=0.04,
            rng=rng,
        )

    return (
        create_mesh_obj("trunk_palm", bm_t, bark_mat, smooth=True),
        create_mesh_obj("canopy_palm", bm_c, frond_mat, smooth=False),
    )


def build_bush_cluster(leaf_mat: bpy.types.Material) -> bpy.types.Object:
    rng = random.Random(606)
    bm = bmesh.new()
    clusters = [
        (Vector((0.0, 0.0, 0.56)), Vector((0.88, 0.82, 0.62))),
        (Vector((0.68, 0.25, 0.40)), Vector((0.64, 0.58, 0.46))),
        (Vector((-0.62, -0.22, 0.42)), Vector((0.68, 0.60, 0.48))),
        (Vector((0.18, -0.58, 0.36)), Vector((0.58, 0.55, 0.42))),
        (Vector((-0.25, 0.56, 0.38)), Vector((0.56, 0.52, 0.42))),
        (Vector((0.10, 0.12, 0.90)), Vector((0.52, 0.48, 0.36))),
    ]
    for c, sc in clusters:
        add_leaf_tuft(
            bm,
            c,
            sc,
            (rng.uniform(-0.2, 0.2), rng.uniform(-0.2, 0.2), rng.uniform(0.0, math.tau)),
            subdiv=1,
            flatten_bottom=0.50,
            crag_amp=0.22,
            rng=rng,
        )
    return create_mesh_obj("bush_cluster", bm, leaf_mat, smooth=False)


def build_boulder_rock(rock_mat: bpy.types.Material) -> bpy.types.Object:
    rng = random.Random(707)
    bm = bmesh.new()
    # Main stratified angular rock mass + side shoulder stone
    blocks = [
        (Vector((0.0, 0.0, 0.46)), Vector((1.05, 0.82, 0.68)), 0.26),
        (Vector((0.62, 0.28, 0.26)), Vector((0.52, 0.46, 0.42)), 0.28),
        (Vector((-0.55, -0.20, 0.24)), Vector((0.48, 0.44, 0.36)), 0.24),
    ]
    for center, sc, amp in blocks:
        tmp = bmesh.new()
        bmesh.ops.create_icosphere(tmp, subdivisions=2, radius=1.0)
        for v in tmp.verts:
            p = v.co.copy()
            # Stratified flat rock facets
            strata = round(p.z * 3.0) / 3.0 * 0.25 + p.z * 0.75
            p.z = strata
            n = math.sin(p.x * 4.2 + p.y * 2.3) * 0.5 + math.cos(p.y * 3.7 - p.z * 4.1) * 0.5
            p *= (1.0 + n * amp)
            if p.z < -0.35:
                p.z = -0.35
            if p.z > 0.72:
                p.z = 0.72 + (p.z - 0.72) * 0.35
            v.co = center + Vector((p.x * sc.x, p.y * sc.y, p.z * sc.z))
        vmap = {v: bm.verts.new(v.co) for v in tmp.verts}
        for f in tmp.faces:
            bm.faces.new([vmap[v] for v in f.verts])
        tmp.free()

    return create_mesh_obj("boulder_rock", bm, rock_mat, smooth=False)


def build_cloud_cluster(cloud_mat: bpy.types.Material) -> bpy.types.Object:
    rng = random.Random(808)
    bm = bmesh.new()
    puffs = [
        (Vector((0.0, 0.0, 0.14)), Vector((0.92, 0.72, 0.46))),
        (Vector((0.68, 0.08, 0.04)), Vector((0.66, 0.54, 0.34))),
        (Vector((-0.66, -0.06, 0.02)), Vector((0.70, 0.56, 0.36))),
        (Vector((0.18, -0.14, 0.34)), Vector((0.56, 0.48, 0.36))),
        (Vector((-0.26, 0.16, 0.26)), Vector((0.50, 0.44, 0.30))),
    ]
    for c, sc in puffs:
        add_leaf_tuft(bm, c, sc, (0.0, 0.0, rng.uniform(0.0, math.tau)), subdiv=2, flatten_bottom=0.78, crag_amp=0.06, rng=rng)
    return create_mesh_obj("cloud_cluster", bm, cloud_mat, smooth=True)


def export_selected(objs: list[bpy.types.Object], out_path: str) -> int:
    bpy.ops.object.select_all(action="DESELECT")
    tris = 0
    for o in objs:
        o.select_set(True)
        o.data.calc_loop_triangles()
        tris += len(o.data.loop_triangles)
    bpy.context.view_layer.objects.active = objs[0]
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=True,
        export_materials="EXPORT",
    )
    print(f"  [EXPORT] {os.path.basename(out_path)}: {tris} tris, {os.path.getsize(out_path)} bytes")
    return tris


def render_preview(pairs: list[tuple[str, list[bpy.types.Object]]], out_png: str) -> None:
    if not out_png:
        return
    # Arrange all props cleanly in a 2-row studio showcase
    positions = [
        (-13.5, 0.0),  # broadleaf
        (-6.5, 0.0),   # jungle
        (2.0, 0.0),    # sakura
        (9.0, 0.0),    # pine
        (14.5, 0.0),   # palm
        (-8.0, 7.0),   # bush
        (0.0, 7.0),    # boulder
        (8.0, 7.0),    # cloud
    ]
    for idx, (_name, objs) in enumerate(pairs):
        px, py = positions[idx]
        for o in objs:
            o.location = Vector((px, py, 0.0 if _name != "cloud" else 2.2))

    # Studio floor
    bpy.ops.mesh.primitive_plane_add(size=80.0, location=(0.0, 3.0, -0.02))
    floor = bpy.context.active_object
    floor.data.materials.append(make_mat("StudioFloor", (0.16, 0.19, 0.24), roughness=0.92))

    # Camera
    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_data.lens = 36.0
    cam_obj = bpy.data.objects.new("PreviewCam", cam_data)
    cam_obj.location = Vector((0.0, -24.0, 10.5))
    direction = Vector((0.5, 2.5, 3.2)) - cam_obj.location
    cam_obj.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj

    # Key + fill + rim lighting
    sun_d = bpy.data.lights.new("SunKey", type="SUN")
    sun_d.energy = 3.2
    sun_o = bpy.data.objects.new("SunKey", sun_d)
    sun_o.rotation_euler = Euler((math.radians(52), math.radians(15), math.radians(32)), "XYZ")
    bpy.context.collection.objects.link(sun_o)

    rim_d = bpy.data.lights.new("RimLight", type="AREA")
    rim_d.energy = 450.0
    rim_d.size = 18.0
    rim_d.color = (0.72, 0.86, 1.0)
    rim_o = bpy.data.objects.new("RimLight", rim_d)
    rim_o.location = Vector((-12.0, 16.0, 12.0))
    rim_o.rotation_euler = (Vector((0.0, 0.0, 3.0)) - rim_o.location).to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(rim_o)

    world = bpy.data.worlds.new("StudioWorld")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.09, 0.13, 0.20, 1.0)
        bg.inputs["Strength"].default_value = 1.0
    bpy.context.scene.world = world

    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 1440
    scene.render.resolution_y = 720
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = out_png
    bpy.ops.render.render(write_still=True)
    print(f"Rendered foliage preview: {out_png}")


def main() -> None:
    args = parse_args()
    out_dir = os.path.abspath(args.out_dir)
    os.makedirs(out_dir, exist_ok=True)
    clear_scene()

    bark = make_mat("Bark", (0.34, 0.23, 0.14), roughness=0.92)
    bark_dark = make_mat("BarkDark", (0.24, 0.16, 0.18), roughness=0.90)
    leaf_green = make_mat("LeafGreen", (0.20, 0.56, 0.22), roughness=0.82)
    leaf_jungle = make_mat("LeafJungle", (0.14, 0.48, 0.28), roughness=0.82)
    sakura = make_mat("SakuraBlossom", (0.96, 0.62, 0.78), roughness=0.78)
    pine = make_mat("PineNeedles", (0.16, 0.42, 0.26), roughness=0.86)
    palm_leaf = make_mat("PalmFrond", (0.26, 0.58, 0.22), roughness=0.78)
    rock_mat = make_mat("BoulderRock", (0.48, 0.49, 0.52), roughness=0.92)
    cloud_mat = make_mat("CloudMat", (0.96, 0.98, 1.0), roughness=0.95)

    t_bl, c_bl = build_broadleaf_pair(bark, leaf_green, jungle=False)
    t_jg, c_jg = build_broadleaf_pair(bark, leaf_jungle, jungle=True)
    t_sk, c_sk = build_sakura_pair(bark_dark, sakura)
    t_pn, c_pn = build_pine_pair(bark, pine)
    t_pm, c_pm = build_palm_pair(bark, palm_leaf)
    bush = build_bush_cluster(leaf_green)
    rock = build_boulder_rock(rock_mat)
    cloud = build_cloud_cluster(cloud_mat)

    exports = [
        ("trunk_broadleaf", t_bl),
        ("canopy_broadleaf", c_bl),
        ("trunk_jungle", t_jg),
        ("canopy_jungle", c_jg),
        ("trunk_sakura", t_sk),
        ("canopy_sakura", c_sk),
        ("trunk_pine", t_pn),
        ("canopy_pine", c_pn),
        ("trunk_palm", t_pm),
        ("canopy_palm", c_pm),
        ("bush_cluster", bush),
        ("boulder_rock", rock),
        ("cloud_cluster", cloud),
    ]
    print(f"Exporting {len(exports)} organic foliage/rock props to {out_dir}...")
    for name, obj in exports:
        export_selected([obj], os.path.join(out_dir, f"{name}.glb"))

    if args.render_preview:
        render_preview(
            [
                ("broadleaf", [t_bl, c_bl]),
                ("jungle", [t_jg, c_jg]),
                ("sakura", [t_sk, c_sk]),
                ("pine", [t_pn, c_pn]),
                ("palm", [t_pm, c_pm]),
                ("bush", [bush]),
                ("boulder", [rock]),
                ("cloud", [cloud]),
            ],
            args.render_preview,
        )


if __name__ == "__main__":
    main()
