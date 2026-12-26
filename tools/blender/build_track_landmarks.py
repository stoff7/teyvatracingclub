"""Headless Blender 5.2 procedural builder for 36 Teyvat Racing Club 3D landmarks & F1 structures.

Strictly grounded in game/assets/2d/backgrounds/track_*.png references.
Outputs multi-material glTF (.glb) assets into game/assets/3d/landmarks/ and
renders 3 studio contact sheets for visual audit.

Animated child node conventions (kept intact in glTF hierarchy):
  - mondstadt_windmill.glb        -> Blades (5-sail rotor hub)
  - sumeru_akademiya_dome.glb     -> ArmillarySphere (golden celestial rings)
  - desert_deshret_mausoleum.glb  -> CoreCrystal (floating cyan octahedron)
  - nodkrai_lighthouse.glb        -> BeaconBeam (rotating translucent beam cone)

Track-spanning arches (clear width >= 28 m, clear height >= 10.5 m):
  - sumeru_root_arch.glb
  - natlan_canyon_arch.glb
  - snezhnaya_overpass_bridge.glb

Usage:
  blender -b -P tools/blender/build_track_landmarks.py -- --out-dir game/assets/3d/landmarks --preview-dir /tmp
"""

from __future__ import annotations

import argparse
import math
import os
import random
import sys
from typing import Callable

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector


def parse_args() -> argparse.Namespace:
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []
    parser = argparse.ArgumentParser(description="Build 36 track landmark .glb assets")
    parser.add_argument("--out-dir", type=str, default="game/assets/3d/landmarks")
    parser.add_argument("--preview-dir", type=str, default="")
    return parser.parse_args(argv)


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_mat(
    name: str,
    color: tuple[float, float, float],
    metallic: float = 0.0,
    roughness: float = 0.6,
    emission: tuple[float, float, float] | None = None,
    emission_strength: float = 0.0,
    alpha: float = 1.0,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.diffuse_color = (*color, alpha)
    if alpha < 1.0:
        mat.blend_method = "BLEND" if hasattr(mat, "blend_method") else "HASHED"
    if not mat.node_tree:
        mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = (*color, 1.0)
        bsdf.inputs["Metallic"].default_value = metallic
        bsdf.inputs["Roughness"].default_value = roughness
        if "Alpha" in bsdf.inputs:
            bsdf.inputs["Alpha"].default_value = alpha
        if emission is not None and "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
            bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def _finish_bm(bm: bmesh.types.BMesh, name: str, mat: bpy.types.Material, smooth: bool = False, parent: bpy.types.Object | None = None) -> bpy.types.Object:
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    mesh.polygons.foreach_set("use_smooth", [smooth] * len(mesh.polygons))
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    obj.data.materials.append(mat)
    bpy.context.collection.objects.link(obj)
    if parent is not None:
        obj.parent = parent
    return obj


def _xf_mat(loc: tuple[float, float, float] = (0, 0, 0), rot: tuple[float, float, float] = (0, 0, 0), scale: tuple[float, float, float] = (1, 1, 1)) -> Matrix:
    return (
        Matrix.Translation(Vector(loc))
        @ Euler(rot, "XYZ").to_matrix().to_4x4()
        @ Matrix.Diagonal((scale[0], scale[1], scale[2], 1.0))
    )


def add_box(name: str, size: tuple[float, float, float], loc: tuple[float, float, float], mat: bpy.types.Material, rot: tuple[float, float, float] = (0, 0, 0), bevel: float = 0.0, parent: bpy.types.Object | None = None) -> bpy.types.Object:
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Diagonal((size[0], size[1], size[2], 1.0)))
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=1, affect="EDGES", clamp_overlap=True)
    bmesh.ops.transform(bm, matrix=_xf_mat(loc, rot), verts=bm.verts)
    return _finish_bm(bm, name, mat, smooth=False, parent=parent)


def add_cyl(name: str, r_top: float, r_bot: float, depth: float, segs: int, loc: tuple[float, float, float], mat: bpy.types.Material, rot: tuple[float, float, float] = (0, 0, 0), smooth: bool = False, parent: bpy.types.Object | None = None) -> bpy.types.Object:
    bm = bmesh.new()
    bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=segs,
        radius1=r_bot,
        radius2=r_top,
        depth=depth,
        matrix=_xf_mat(loc, rot),
    )
    return _finish_bm(bm, name, mat, smooth=smooth, parent=parent)


def add_sphere(name: str, radius: float, loc: tuple[float, float, float], mat: bpy.types.Material, segs: int = 14, rings: int = 10, scale: tuple[float, float, float] = (1, 1, 1), smooth: bool = True, parent: bpy.types.Object | None = None) -> bpy.types.Object:
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=radius, matrix=_xf_mat(loc, (0, 0, 0), scale))
    return _finish_bm(bm, name, mat, smooth=smooth, parent=parent)


def add_torus_ring(name: str, major_r: float, minor_r: float, loc: tuple[float, float, float], rot: tuple[float, float, float], mat: bpy.types.Material, maj_segs: int = 20, min_segs: int = 6, parent: bpy.types.Object | None = None) -> bpy.types.Object:
    bm = bmesh.new()
    rings = []
    xf = _xf_mat(loc, rot)
    for i in range(maj_segs):
        th = (i / maj_segs) * math.tau
        c = Vector((math.cos(th) * major_r, math.sin(th) * major_r, 0.0))
        rad_dir = Vector((math.cos(th), math.sin(th), 0.0))
        ring = []
        for j in range(min_segs):
            ph = (j / min_segs) * math.tau
            p = c + rad_dir * (math.cos(ph) * minor_r) + Vector((0.0, 0.0, math.sin(ph) * minor_r))
            ring.append(bm.verts.new(xf @ p))
        rings.append(ring)
    for i in range(maj_segs):
        ra, rb = rings[i], rings[(i + 1) % maj_segs]
        for j in range(min_segs):
            jn = (j + 1) % min_segs
            bm.faces.new((ra[j], ra[jn], rb[jn], rb[j]))
    return _finish_bm(bm, name, mat, smooth=True, parent=parent)


def add_onion_dome(name: str, base_r: float, height: float, loc: tuple[float, float, float], mat: bpy.types.Material, segs: int = 16, rings: int = 10, ribs: float = 0.0, parent: bpy.types.Object | None = None) -> bpy.types.Object:
    bm = bmesh.new()
    profile = [
        (0.00, 0.62),
        (0.14, 0.94),
        (0.32, 1.05),
        (0.50, 0.90),
        (0.68, 0.60),
        (0.84, 0.30),
        (0.95, 0.12),
        (1.00, 0.01),
    ]
    ring_verts = []
    ox, oy, oz = loc
    for u, r_mult in profile:
        ring = []
        for k in range(segs):
            th = (k / segs) * math.tau
            rib = 1.0 + ribs * abs(math.sin(th * segs * 0.5))
            r = base_r * r_mult * rib
            ring.append(bm.verts.new((ox + math.cos(th) * r, oy + math.sin(th) * r, oz + u * height)))
        ring_verts.append(ring)
    for i in range(len(ring_verts) - 1):
        ra, rb = ring_verts[i], ring_verts[i + 1]
        for k in range(segs):
            kn = (k + 1) % segs
            bm.faces.new((ra[k], ra[kn], rb[kn], rb[k]))
    bm.faces.new(ring_verts[-1])
    bm.faces.new(list(reversed(ring_verts[0])))
    return _finish_bm(bm, name, mat, smooth=True, parent=parent)


def add_pagoda_roof(name: str, w: float, d: float, h: float, loc: tuple[float, float, float], mat: bpy.types.Material, flare: float = 1.32, eave_lift: float = 0.55, parent: bpy.types.Object | None = None) -> bpy.types.Object:
    """East Asian curved upturned-eaves multi-step roof."""
    bm = bmesh.new()
    ox, oy, oz = loc
    steps = [
        (0.00, flare, eave_lift),
        (0.28, 0.96, 0.05),
        (0.65, 0.58, 0.0),
        (1.00, 0.22, 0.0),
    ]
    rings = []
    for u, sc, lift in steps:
        hw, hd = w * 0.5 * sc, d * 0.5 * sc
        z = oz + u * h
        corners = [
            Vector((ox - hw, oy - hd, z + lift)),
            Vector((ox, oy - hd, z)),
            Vector((ox + hw, oy - hd, z + lift)),
            Vector((ox + hw, oy, z)),
            Vector((ox + hw, oy + hd, z + lift)),
            Vector((ox, oy + hd, z)),
            Vector((ox - hw, oy + hd, z + lift)),
            Vector((ox - hw, oy, z)),
        ]
        rings.append([bm.verts.new(c) for c in corners])
    for i in range(len(rings) - 1):
        ra, rb = rings[i], rings[i + 1]
        for k in range(8):
            kn = (k + 1) % 8
            bm.faces.new((ra[k], ra[kn], rb[kn], rb[k]))
    bm.faces.new(rings[-1])
    bm.faces.new(list(reversed(rings[0])))
    return _finish_bm(bm, name, mat, smooth=False, parent=parent)


def add_rock_pillar(name: str, r_bot: float, r_top: float, height: float, loc: tuple[float, float, float], mat: bpy.types.Material, seed: int = 1, segs: int = 8, rings: int = 6, crag: float = 0.22, parent: bpy.types.Object | None = None) -> bpy.types.Object:
    rng = random.Random(seed)
    bm = bmesh.new()
    ox, oy, oz = loc
    ring_verts = []
    for ri in range(rings + 1):
        u = ri / rings
        r_base = r_bot + (r_top - r_bot) * (u ** 0.85)
        ring = []
        for k in range(segs):
            th = (k / segs) * math.tau
            strata = 1.0 + math.sin(u * math.pi * 5.0 + seed) * 0.08
            j = rng.uniform(1.0 - crag, 1.0 + crag) * strata
            ring.append(bm.verts.new((ox + math.cos(th) * r_base * j, oy + math.sin(th) * r_base * j, oz + u * height)))
        ring_verts.append(ring)
    for i in range(rings):
        ra, rb = ring_verts[i], ring_verts[i + 1]
        for k in range(segs):
            kn = (k + 1) % segs
            bm.faces.new((ra[k], ra[kn], rb[kn], rb[k]))
    bm.faces.new(ring_verts[-1])
    bm.faces.new(list(reversed(ring_verts[0])))
    return _finish_bm(bm, name, mat, smooth=False, parent=parent)


def add_tube(name: str, pts: list[Vector], radii: list[float], mat: bpy.types.Material, segs: int = 7, smooth: bool = False, parent: bpy.types.Object | None = None) -> bpy.types.Object:
    bm = bmesh.new()
    rings = []
    n = len(pts)
    for i in range(n):
        tan = (pts[1] - pts[0]) if i == 0 else ((pts[-1] - pts[-2]) if i == n - 1 else (pts[i + 1] - pts[i - 1]))
        if tan.length < 1e-5:
            tan = Vector((0, 0, 1))
        tan.normalize()
        ref = Vector((0, 1, 0)) if abs(tan.y) < 0.85 else Vector((1, 0, 0))
        u = tan.cross(ref).normalized()
        v = tan.cross(u).normalized()
        r = radii[i]
        ring = [bm.verts.new(pts[i] + (u * math.cos(k / segs * math.tau) + v * math.sin(k / segs * math.tau)) * r) for k in range(segs)]
        rings.append(ring)
    for i in range(n - 1):
        ra, rb = rings[i], rings[i + 1]
        for k in range(segs):
            kn = (k + 1) % segs
            bm.faces.new((ra[k], ra[kn], rb[kn], rb[k]))
    bm.faces.new(rings[-1])
    bm.faces.new(list(reversed(rings[0])))
    return _finish_bm(bm, name, mat, smooth=smooth, parent=parent)


def add_empty(name: str, loc: tuple[float, float, float] = (0, 0, 0), parent: bpy.types.Object | None = None) -> bpy.types.Object:
    obj = bpy.data.objects.new(name, None)
    obj.location = Vector(loc)
    bpy.context.collection.objects.link(obj)
    if parent is not None:
        obj.parent = parent
    return obj


# ===========================================================================
# SHARED F1 STRUCTURES (4)
# ===========================================================================

def build_f1_start_gantry() -> list[bpy.types.Object]:
    steel = make_mat("GantrySteel", (0.16, 0.19, 0.24), metallic=0.65, roughness=0.42)
    steel_lt = make_mat("GantryTrim", (0.58, 0.64, 0.72), metallic=0.72, roughness=0.32)
    gold = make_mat("GantryGold", (0.88, 0.72, 0.38), metallic=0.75, roughness=0.28)
    concrete = make_mat("GantryConc", (0.55, 0.57, 0.60), roughness=0.90)
    objs = []
    half_span = 12.2
    for sx in (-1.0, 1.0):
        px = sx * half_span
        objs.append(add_box(f"Base_{sx}", (2.2, 2.2, 1.0), (px, 0.0, 0.5), concrete, bevel=0.08))
        objs.append(add_box(f"TowerF_{sx}", (0.55, 0.55, 7.6), (px, -0.55, 4.3), steel))
        objs.append(add_box(f"TowerB_{sx}", (0.55, 0.55, 7.6), (px, 0.55, 4.3), steel))
        objs.append(add_box(f"Brace_{sx}", (0.28, 0.28, 5.2), (px - sx * 1.15, 0.0, 6.2), steel_lt, rot=(0.0, sx * 0.55, 0.0)))
    bar_w = half_span * 2.0 + 1.4
    objs.append(add_box("TrussTop", (bar_w, 1.7, 0.45), (0, 0, 8.15), steel, bevel=0.04))
    objs.append(add_box("TrussBot", (bar_w, 1.5, 0.38), (0, 0, 6.55), steel, bevel=0.04))
    objs.append(add_box("BannerBox", (bar_w - 2.0, 1.15, 1.25), (0, 0, 7.35), steel_lt, bevel=0.04))
    objs.append(add_box("GoldBandTop", (bar_w + 0.3, 1.82, 0.14), (0, 0, 8.42), gold))
    objs.append(add_box("GoldBandBot", (bar_w + 0.3, 1.62, 0.12), (0, 0, 6.32), gold))
    for i in range(-5, 6):
        objs.append(add_box(f"Diag_{i}", (0.14, 0.14, 1.9), (i * 2.1, -0.78, 7.35), steel, rot=(0.0, 0.65 if i % 2 == 0 else -0.65, 0.0)))
    return objs


def build_f1_grandstand() -> list[bpy.types.Object]:
    conc = make_mat("StandConc", (0.26, 0.30, 0.37), roughness=0.86)
    steel = make_mat("StandSteel", (0.42, 0.48, 0.56), metallic=0.65, roughness=0.38)
    roof = make_mat("StandRoof", (0.14, 0.19, 0.27), metallic=0.35, roughness=0.52)
    accent = make_mat("StandAccent", (0.85, 0.68, 0.34), metallic=0.6, roughness=0.32)
    objs = []
    length = 68.0
    for tier in range(5):
        x = -float(tier) * 1.65 + 3.2
        h = 1.4 + float(tier) * 1.35
        objs.append(add_box(f"Tier_{tier}", (1.85, length, h), (x, 0.0, h * 0.5), conc, bevel=0.05))
    objs.append(add_box("BackWall", (0.55, length, 8.6), (-4.4, 0.0, 4.3), conc))
    objs.append(add_box("FrontRail", (0.18, length, 0.9), (4.05, 0.0, 1.75), steel))
    for y in (-30.0, -15.0, 0.0, 15.0, 30.0):
        objs.append(add_box(f"Col_{y}", (0.55, 0.55, 9.2), (-4.2, y, 4.6), steel))
        objs.append(add_box(f"Cantilever_{y}", (11.5, 0.35, 0.45), (0.6, y, 8.95), steel, rot=(0.0, -0.07, 0.0)))
    objs.append(add_box("Canopy", (12.8, length + 2.4, 0.38), (0.8, 0.0, 9.35), roof, rot=(0.0, -0.07, 0.0), bevel=0.05))
    objs.append(add_box("Fascia", (0.35, length + 2.6, 0.65), (7.15, 0.0, 9.75), accent))
    return objs


def build_f1_marshal_post() -> list[bpy.types.Object]:
    body = make_mat("PostBody", (0.20, 0.24, 0.31), roughness=0.72)
    steel = make_mat("PostSteel", (0.68, 0.74, 0.82), metallic=0.65, roughness=0.35)
    glass = make_mat("PostGlass", (0.20, 0.58, 0.82), metallic=0.55, roughness=0.14)
    gold = make_mat("PostAccent", (0.88, 0.72, 0.38), metallic=0.5, roughness=0.38)
    objs = []
    objs.append(add_box("Base", (2.6, 2.6, 2.3), (0, 0, 1.15), body, bevel=0.06))
    objs.append(add_box("Deck", (3.2, 3.2, 0.24), (0, 0, 2.42), steel, bevel=0.03))
    objs.append(add_box("GlassBox", (2.5, 2.5, 1.35), (0, 0, 3.2), glass, bevel=0.04))
    for sx in (-1.35, 1.35):
        for sy in (-1.35, 1.35):
            objs.append(add_cyl(f"Strut_{sx}_{sy}", 0.07, 0.09, 1.8, 8, (sx, sy, 3.3), steel))
    objs.append(add_box("Roof", (3.3, 3.3, 0.28), (0, 0, 4.25), body, bevel=0.05))
    objs.append(add_box("RoofTrim", (3.4, 3.4, 0.12), (0, 0, 4.44), gold))
    objs.append(add_cyl("FlagPole", 0.03, 0.04, 1.8, 6, (1.1, 1.1, 5.2), steel))
    return objs


def build_f1_floodlight_tower() -> list[bpy.types.Object]:
    steel = make_mat("FloodSteel", (0.28, 0.33, 0.40), metallic=0.72, roughness=0.38)
    conc = make_mat("FloodBase", (0.48, 0.50, 0.54), roughness=0.90)
    bulb = make_mat("FloodLED", (0.98, 0.96, 0.88), roughness=0.2, emission=(1.0, 0.97, 0.88), emission_strength=4.5)
    objs = []
    objs.append(add_cyl("Base", 0.65, 0.85, 0.9, 8, (0, 0, 0.45), conc))
    objs.append(add_cyl("Mast", 0.18, 0.42, 13.0, 8, (0, 0, 7.2), steel))
    objs.append(add_box("CrossArm", (3.8, 0.42, 0.36), (0, 0, 13.6), steel))
    objs.append(add_box("PanelFrame", (4.0, 0.55, 1.65), (0, -0.35, 14.2), steel, rot=(0.24, 0.0, 0.0), bevel=0.04))
    for rx in (-1.2, -0.4, 0.4, 1.2):
        for rz in (-0.38, 0.38):
            objs.append(add_box(f"LED_{rx}_{rz}", (0.58, 0.14, 0.52), (rx, -0.64, 14.2 + rz), bulb, rot=(0.24, 0.0, 0.0)))
    return objs


# ===========================================================================
# 1. MONDSTADT (3)
# ===========================================================================

def build_mondstadt_cathedral_citadel() -> list[bpy.types.Object]:
    stone = make_mat("M_Stone", (0.82, 0.80, 0.74), roughness=0.86)
    stone_dk = make_mat("M_StoneDk", (0.58, 0.56, 0.52), roughness=0.88)
    roof_red = make_mat("M_RoofRed", (0.72, 0.24, 0.20), roughness=0.68)
    roof_slate = make_mat("M_RoofSlate", (0.28, 0.34, 0.44), roughness=0.62)
    gold = make_mat("M_Gold", (0.88, 0.72, 0.34), metallic=0.72, roughness=0.30)
    win = make_mat("M_Win", (0.98, 0.88, 0.62), roughness=0.25, emission=(1.0, 0.86, 0.54), emission_strength=1.4)
    objs = []
    # Outer fortified citadel wall + corner bastion towers
    objs.append(add_box("CityWall", (62.0, 12.0, 9.0), (0, 0, 4.5), stone, bevel=0.15))
    for wx in (-28.0, -14.0, 14.0, 28.0):
        objs.append(add_cyl(f"WallTower_{wx}", 3.4, 3.8, 15.0, 10, (wx, -5.5, 7.5), stone_dk))
        objs.append(add_cyl(f"WallRoof_{wx}", 0.2, 4.2, 7.0, 10, (wx, -5.5, 18.5), roof_red))
    # Town houses with pitched red roofs inside walls
    for hx, hy, hw, hh in [(-20, 2, 8, 12), (-9, 4, 7, 14), (11, 3, 8, 13), (21, 1, 7, 11)]:
        objs.append(add_box(f"House_{hx}", (hw, 7.0, hh), (hx, hy, hh * 0.5), stone, bevel=0.1))
        objs.append(add_cyl(f"HRoof_{hx}", 0.2, hw * 0.72, 5.2, 4, (hx, hy, hh + 2.6), roof_red, rot=(0, 0, math.pi * 0.25)))
    # Gothic Barbatos Cathedral nave + rose window + twin spires
    objs.append(add_box("Nave", (16.0, 24.0, 22.0), (0, 10.0, 11.0), stone, bevel=0.18))
    objs.append(add_cyl("NaveRoof", 0.3, 12.0, 9.0, 4, (0, 10.0, 26.5), roof_slate, rot=(0, 0, math.pi * 0.25), smooth=False))
    objs.append(add_cyl("RoseWin", 2.8, 2.8, 0.5, 14, (0, -2.1, 16.5), win, rot=(math.pi * 0.5, 0, 0)))
    for sx in (-6.8, 6.8):
        objs.append(add_box(f"SpireBase_{sx}", (5.6, 5.6, 30.0), (sx, -1.5, 15.0), stone, bevel=0.12))
        objs.append(add_cyl(f"SpireMid_{sx}", 2.2, 3.0, 11.0, 8, (sx, -1.5, 35.5), stone_dk))
        objs.append(add_cyl(f"SpireTip_{sx}", 0.12, 2.5, 18.0, 8, (sx, -1.5, 50.0), roof_slate))
        objs.append(add_sphere(f"Finial_{sx}", 0.65, (sx, -1.5, 59.2), gold, segs=8, rings=6))
    # Central tall belfry spire
    objs.append(add_cyl("MainSpire", 0.15, 3.2, 26.0, 8, (0, 8.0, 42.0), roof_slate))
    objs.append(add_sphere("MainFinial", 0.85, (0, 8.0, 55.2), gold, segs=8, rings=6))
    return objs


def build_mondstadt_windmill() -> list[bpy.types.Object]:
    stone = make_mat("WM_Stone", (0.78, 0.74, 0.66), roughness=0.90)
    wood = make_mat("WM_Wood", (0.42, 0.27, 0.16), roughness=0.84)
    roof = make_mat("WM_Roof", (0.64, 0.22, 0.18), roughness=0.72)
    sail = make_mat("WM_Sail", (0.94, 0.90, 0.80), roughness=0.78)
    objs = []
    # Stone plinth + tapered masonry tower
    objs.append(add_cyl("Plinth", 4.1, 4.5, 1.8, 12, (0, 0, 0.9), stone))
    objs.append(add_cyl("Tower", 2.4, 3.9, 13.5, 12, (0, 0, 8.4), stone))
    # Wooden arched door
    objs.append(add_box("Door", (1.6, 0.6, 2.8), (0, -3.75, 2.2), wood, bevel=0.06))
    # Wraparound wooden balcony gallery
    objs.append(add_cyl("BalconyDeck", 3.5, 3.3, 0.45, 12, (0, 0, 10.6), wood))
    for k in range(12):
        th = (k / 12.0) * math.tau
        objs.append(add_cyl(f"BalPost_{k}", 0.1, 0.1, 1.35, 6, (math.cos(th) * 3.25, math.sin(th) * 3.25, 11.45), wood))
    objs.append(add_torus_ring("BalRail", 3.25, 0.11, (0, 0, 12.05), (0, 0, 0), wood, maj_segs=14, min_segs=6))
    # Shingled conical cap
    objs.append(add_cyl("Cap", 0.25, 3.2, 5.0, 12, (0, 0, 17.5), roof))
    # Animated 5-blade rotor hub named 'Blades' (symmetric radial pinwheel around local Y axis)
    hub = add_empty("Blades", loc=(0.0, -3.05, 13.8))
    add_cyl("HubAxle", 0.48, 0.58, 1.4, 10, (0, -0.35, 0), wood, rot=(math.pi * 0.5, 0, 0), parent=hub)
    for bi in range(5):
        ang = (bi / 5.0) * math.tau
        blade_arm = add_empty(f"BladeArm_{bi}", loc=(0.0, -0.62, 0.0), parent=hub)
        blade_arm.rotation_euler = Euler((0.0, ang, 0.0), "XYZ")
        add_box(f"Spar_{bi}", (0.30, 0.24, 8.8), (0.0, 0.0, 4.4), wood, parent=blade_arm)
        add_box(f"SailCloth_{bi}", (1.55, 0.08, 6.6), (0.86, -0.06, 5.1), sail, rot=(0.0, 0.0, 0.0), parent=blade_arm)
        for ri in range(4):
            add_box(f"Rib_{bi}_{ri}", (1.72, 0.14, 0.14), (0.86, 0.0, 2.5 + ri * 1.75), wood, parent=blade_arm)
    objs.append(hub)
    return objs


def build_mondstadt_stone_wall() -> list[bpy.types.Object]:
    stone = make_mat("MW_Stone", (0.72, 0.69, 0.62), roughness=0.92)
    cap = make_mat("MW_Cap", (0.82, 0.79, 0.72), roughness=0.88)
    objs = []
    objs.append(add_box("Wall", (12.0, 0.9, 1.45), (0, 0, 0.72), stone, bevel=0.06))
    objs.append(add_box("Coping", (12.2, 1.12, 0.22), (0, 0, 1.56), cap, bevel=0.04))
    for px in (-5.6, 0.0, 5.6):
        objs.append(add_box(f"Pier_{px}", (1.35, 1.35, 2.0), (px, 0, 1.0), stone, bevel=0.06))
        objs.append(add_box(f"PierCap_{px}", (1.55, 1.55, 0.26), (px, 0, 2.13), cap, bevel=0.04))
    return objs


# ===========================================================================
# 2. LIYUE (6)
# ===========================================================================

def build_liyue_jade_chamber() -> list[bpy.types.Object]:
    rock = make_mat("LY_Rock", (0.52, 0.39, 0.25), roughness=0.92)
    red = make_mat("LY_Red", (0.72, 0.16, 0.14), roughness=0.58)
    gold = make_mat("LY_Gold", (0.92, 0.72, 0.24), metallic=0.65, roughness=0.30)
    cream = make_mat("LY_Cream", (0.94, 0.88, 0.74), roughness=0.72)
    win = make_mat("LY_Win", (1.0, 0.84, 0.42), roughness=0.25, emission=(1.0, 0.76, 0.30), emission_strength=1.8)
    objs = []
    # Floating carved rock island base
    objs.append(add_rock_pillar("IslandRock", 1.8, 12.5, 14.0, (0, 0, 0.0), rock, seed=21, segs=10, rings=5, crag=0.20))
    objs.append(add_cyl("Deck", 13.8, 12.8, 1.2, 12, (0, 0, 14.2), cream))
    # 3-tier golden upturned palace
    objs.append(add_box("Tier1", (14.5, 11.5, 5.2), (0, 0, 17.4), red, bevel=0.1))
    objs.append(add_box("Win1", (14.8, 9.0, 2.4), (0, 0, 17.6), win))
    objs.append(add_pagoda_roof("Roof1", 16.5, 13.5, 3.8, (0, 0, 20.0), gold, flare=1.35, eave_lift=1.1))
    objs.append(add_box("Tier2", (10.0, 8.2, 4.6), (0, 0, 24.4), cream, bevel=0.1))
    objs.append(add_box("Win2", (10.3, 6.2, 2.2), (0, 0, 24.6), win))
    objs.append(add_pagoda_roof("Roof2", 12.0, 10.0, 3.5, (0, 0, 26.8), gold, flare=1.35, eave_lift=0.95))
    objs.append(add_box("Tier3", (5.8, 5.0, 3.8), (0, 0, 30.8), red, bevel=0.08))
    objs.append(add_pagoda_roof("Roof3", 7.2, 6.2, 3.6, (0, 0, 32.8), gold, flare=1.38, eave_lift=0.85))
    objs.append(add_cyl("Spire", 0.12, 0.45, 5.5, 8, (0, 0, 39.0), gold))
    # Hanging golden banner ribbons under island
    for sx in (-6.0, 0.0, 6.0):
        objs.append(add_box(f"Tassel_{sx}", (0.8, 0.25, 9.0), (sx, -9.8, 9.2), gold))
    return objs


def build_liyue_harbor_pavilion() -> list[bpy.types.Object]:
    red = make_mat("LHP_Red", (0.72, 0.18, 0.14), roughness=0.58)
    gold = make_mat("LHP_Gold", (0.88, 0.66, 0.20), metallic=0.45, roughness=0.38)
    teal = make_mat("LHP_Teal", (0.14, 0.48, 0.44), roughness=0.52)
    cream = make_mat("LHP_Cream", (0.92, 0.86, 0.72), roughness=0.75)
    win = make_mat("LHP_Win", (1.0, 0.82, 0.42), emission=(1.0, 0.74, 0.28), emission_strength=1.5)
    objs = []
    objs.append(add_box("Plinth", (11.5, 9.5, 1.1), (0, 0, 0.55), cream, bevel=0.08))
    objs.append(add_box("Body1", (9.2, 7.6, 4.8), (0, 0, 3.5), red, bevel=0.08))
    objs.append(add_box("Win1", (9.45, 5.4, 2.2), (0, 0, 3.6), win))
    for sx in (-4.8, 4.8):
        for sy in (-3.9, 3.9):
            objs.append(add_cyl(f"Col_{sx}_{sy}", 0.26, 0.30, 5.0, 8, (sx, sy, 3.5), red))
    objs.append(add_pagoda_roof("Roof1", 10.6, 8.8, 2.8, (0, 0, 5.9), teal, flare=1.32, eave_lift=0.75))
    objs.append(add_box("Body2", (6.2, 5.0, 3.6), (0, 0, 9.6), cream, bevel=0.08))
    objs.append(add_pagoda_roof("Roof2", 7.4, 6.2, 2.6, (0, 0, 11.4), gold, flare=1.35, eave_lift=0.68))
    return objs


def build_liyue_pier_gate() -> list[bpy.types.Object]:
    red = make_mat("LPG_Red", (0.72, 0.16, 0.14), roughness=0.58)
    teal = make_mat("LPG_Teal", (0.14, 0.50, 0.46), roughness=0.52)
    gold = make_mat("LPG_Gold", (0.94, 0.72, 0.24), roughness=0.45)
    objs = []
    for sx in (-3.2, 3.2):
        objs.append(add_box(f"Tower_{sx}", (2.6, 2.6, 10.5), (sx, 0, 5.25), red, bevel=0.08))
        objs.append(add_pagoda_roof(f"Roof_{sx}", 3.4, 3.4, 2.4, (sx, 0, 10.5), teal, flare=1.38, eave_lift=0.65))
        objs.append(add_box(f"Banner_{sx}", (1.1, 0.18, 6.5), (sx, -1.45, 5.8), gold))
    objs.append(add_box("CrossBeam", (9.2, 1.8, 1.2), (0, 0, 8.4), red))
    objs.append(add_pagoda_roof("CenterRoof", 10.0, 2.8, 1.8, (0, 0, 9.0), gold, flare=1.18, eave_lift=0.4))
    return objs


def build_liyue_junk_ship() -> list[bpy.types.Object]:
    wood = make_mat("LJ_Wood", (0.36, 0.21, 0.12), roughness=0.84)
    sail = make_mat("LJ_Sail", (0.86, 0.62, 0.30), roughness=0.78)
    red = make_mat("LJ_Red", (0.72, 0.18, 0.14), roughness=0.62)
    objs = []
    objs.append(add_box("Hull", (4.6, 15.0, 2.2), (0, 0, 1.0), wood, bevel=0.45))
    objs.append(add_box("SternDeck", (4.4, 4.8, 2.2), (0, 5.2, 2.8), red, bevel=0.15))
    objs.append(add_box("BowTip", (2.4, 3.4, 1.8), (0, -7.2, 2.1), wood, rot=(0.35, 0, 0), bevel=0.2))
    for my, mh, sw, sh in [(-1.8, 13.5, 5.6, 8.8), (3.2, 10.2, 4.2, 6.5)]:
        objs.append(add_cyl(f"Mast_{my}", 0.16, 0.22, mh, 8, (0, my, 2.0 + mh * 0.5), wood))
        objs.append(add_box(f"Sail_{my}", (sw, 0.22, sh), (0, my - 0.5, 4.0 + sh * 0.5), sail, rot=(0.0, 0.0, 0.18)))
    return objs


def build_liyue_karst_spire() -> list[bpy.types.Object]:
    rock = make_mat("LK_Rock", (0.58, 0.44, 0.28), roughness=0.92)
    moss = make_mat("LK_Moss", (0.28, 0.48, 0.20), roughness=0.88)
    objs = []
    objs.append(add_rock_pillar("MainSpire", 7.8, 4.2, 34.0, (0, 0, 0), rock, seed=31, segs=9, rings=8, crag=0.24))
    objs.append(add_rock_pillar("SideSpire", 5.2, 2.8, 22.0, (5.5, 2.5, 0), rock, seed=32, segs=8, rings=6, crag=0.22))
    objs.append(add_cyl("TopMoss", 3.6, 4.5, 1.2, 9, (0, 0, 34.0), moss))
    return objs


def build_liyue_lantern_post() -> list[bpy.types.Object]:
    red = make_mat("LL_Red", (0.72, 0.16, 0.14), roughness=0.58)
    gold = make_mat("LL_Gold", (0.90, 0.68, 0.22), metallic=0.5, roughness=0.35)
    glow = make_mat("LL_Glow", (1.0, 0.62, 0.18), roughness=0.3, emission=(1.0, 0.58, 0.14), emission_strength=3.4)
    objs = []
    objs.append(add_cyl("Post", 0.14, 0.20, 5.8, 8, (0, 0, 2.9), red))
    objs.append(add_box("Arm", (2.2, 0.18, 0.18), (0, 0, 5.5), red))
    for lx, lz in [(-0.9, 4.6), (0.9, 4.6), (0.0, 6.2)]:
        objs.append(add_sphere(f"Lantern_{lx}_{lz}", 0.42, (lx, 0, lz), glow, segs=10, rings=8, scale=(1.0, 1.0, 1.25)))
        objs.append(add_cyl(f"Cap_{lx}_{lz}", 0.22, 0.34, 0.18, 8, (lx, 0, lz + 0.52), gold))
    return objs


# ===========================================================================
# 3. INAZUMA (4)
# ===========================================================================

def build_inazuma_tenshukaku() -> list[bpy.types.Object]:
    rock = make_mat("IN_Rock", (0.24, 0.22, 0.30), roughness=0.92)
    wall = make_mat("IN_Wall", (0.86, 0.84, 0.88), roughness=0.78)
    roof = make_mat("IN_Roof", (0.22, 0.20, 0.38), metallic=0.25, roughness=0.48)
    gold = make_mat("IN_Gold", (0.94, 0.76, 0.28), metallic=0.75, roughness=0.26)
    win = make_mat("IN_Win", (1.0, 0.86, 0.50), emission=(1.0, 0.80, 0.36), emission_strength=1.8)
    objs = []
    # Cliff foundation
    objs.append(add_rock_pillar("Cliff", 19.0, 12.0, 14.0, (0, 0, 0), rock, seed=41, segs=10, rings=5, crag=0.18))
    # 4 tiered castle keep
    tiers = [
        (14.0, 16.0, 12.0, 5.2),
        (21.2, 12.8, 9.6, 4.6),
        (27.8, 9.6, 7.2, 4.0),
        (33.6, 6.2, 5.0, 3.6),
    ]
    for idx, (z, w, d, h) in enumerate(tiers):
        objs.append(add_box(f"Keep_{idx}", (w, d, h), (0, 0, z + h * 0.5), wall, bevel=0.08))
        objs.append(add_box(f"Shoji_{idx}", (w + 0.16, d * 0.65, h * 0.42), (0, 0, z + h * 0.55), win))
        objs.append(add_pagoda_roof(f"Roof_{idx}", w + 1.8, d + 1.6, 2.8, (0, 0, z + h), roof, flare=1.34, eave_lift=0.75))
    # Golden shachihoko finials on ridge
    for sx in (-1.8, 1.8):
        objs.append(add_cyl(f"Finial_{sx}", 0.15, 0.42, 2.2, 8, (sx, 0, 40.6), gold))
    return objs


def build_inazuma_torii_gate() -> list[bpy.types.Object]:
    verm = make_mat("IT_Verm", (0.82, 0.14, 0.16), roughness=0.52)
    dark = make_mat("IT_Dark", (0.14, 0.12, 0.18), roughness=0.65)
    stone = make_mat("IT_Stone", (0.48, 0.46, 0.52), roughness=0.90)
    glow = make_mat("IT_Glow", (1.0, 0.80, 0.42), emission=(1.0, 0.72, 0.28), emission_strength=2.8)
    objs = []
    for sx in (-3.2, 3.2):
        objs.append(add_cyl(f"Base_{sx}", 0.62, 0.72, 1.1, 10, (sx, 0, 0.55), dark))
        objs.append(add_cyl(f"Pillar_{sx}", 0.40, 0.48, 7.6, 10, (sx, 0, 4.9), verm))
        # Flanking stone lanterns
        objs.append(add_cyl(f"LanBase_{sx}", 0.35, 0.5, 1.2, 6, (sx * 1.48, 1.5, 0.6), stone))
        objs.append(add_box(f"LanCore_{sx}", (0.55, 0.55, 0.65), (sx * 1.48, 1.5, 1.5), glow))
        objs.append(add_cyl(f"LanRoof_{sx}", 0.12, 0.72, 0.5, 6, (sx * 1.48, 1.5, 2.05), stone))
    objs.append(add_box("Nuki", (8.2, 0.42, 0.55), (0, 0, 6.8), verm))
    objs.append(add_box("Plaque", (0.95, 0.52, 1.3), (0, 0, 7.6), dark, bevel=0.04))
    objs.append(add_box("Kasagi", (9.8, 0.92, 0.68), (0, 0, 8.65), verm, bevel=0.08))
    objs.append(add_box("KasagiCap", (10.1, 1.05, 0.28), (0, 0, 9.1), dark))
    return objs


def build_inazuma_shrine_house() -> list[bpy.types.Object]:
    wood = make_mat("IS_Wood", (0.32, 0.20, 0.18), roughness=0.78)
    roof = make_mat("IS_Roof", (0.30, 0.18, 0.42), roughness=0.56)
    win = make_mat("IS_Win", (1.0, 0.84, 0.48), emission=(1.0, 0.78, 0.32), emission_strength=1.7)
    objs = []
    objs.append(add_box("Veranda", (8.4, 7.2, 0.8), (0, 0, 0.4), wood, bevel=0.05))
    objs.append(add_box("Body", (6.8, 5.6, 4.4), (0, 0, 3.0), wood, bevel=0.06))
    objs.append(add_box("Shoji", (5.6, 5.75, 2.4), (0, 0, 2.8), win))
    objs.append(add_pagoda_roof("Roof", 8.0, 6.8, 3.2, (0, 0, 5.2), roof, flare=1.34, eave_lift=0.65))
    return objs


def build_inazuma_stone_lantern() -> list[bpy.types.Object]:
    stone = make_mat("ISL_Stone", (0.50, 0.49, 0.54), roughness=0.90)
    glow = make_mat("ISL_Glow", (1.0, 0.82, 0.44), emission=(1.0, 0.74, 0.30), emission_strength=3.0)
    objs = []
    objs.append(add_cyl("Foot", 0.55, 0.78, 0.65, 6, (0, 0, 0.32), stone))
    objs.append(add_cyl("Stem", 0.26, 0.32, 1.5, 6, (0, 0, 1.4), stone))
    objs.append(add_box("FireBox", (0.72, 0.72, 0.75), (0, 0, 2.52), glow))
    objs.append(add_cyl("Roof", 0.14, 0.95, 0.65, 6, (0, 0, 3.22), stone))
    return objs


# ===========================================================================
# 4. SUMERU FOREST (5)
# ===========================================================================

def build_sumeru_akademiya_dome() -> list[bpy.types.Object]:
    stone = make_mat("SF_Stone", (0.86, 0.82, 0.70), roughness=0.78)
    teal = make_mat("SF_Teal", (0.14, 0.62, 0.54), metallic=0.25, roughness=0.40)
    gold = make_mat("SF_Gold", (0.94, 0.74, 0.26), metallic=0.78, roughness=0.26)
    win = make_mat("SF_Win", (0.48, 0.98, 0.82), emission=(0.38, 0.96, 0.76), emission_strength=1.5)
    objs = []
    objs.append(add_box("Base", (34.0, 22.0, 8.0), (0, 0, 4.0), stone, bevel=0.18))
    objs.append(add_box("MidHall", (24.0, 18.0, 10.0), (0, 0, 13.0), stone, bevel=0.15))
    objs.append(add_box("WinBand", (24.3, 12.0, 3.2), (0, 0, 13.0), win))
    # Central ribbed turquoise dome
    objs.append(add_onion_dome("MainDome", 8.8, 13.0, (0, 0, 18.0), teal, segs=18, rings=10, ribs=0.06))
    # Flanking minarets
    for sx in (-14.5, 14.5):
        objs.append(add_cyl(f"Minaret_{sx}", 2.2, 2.8, 22.0, 10, (sx, -4.0, 11.0), stone))
        objs.append(add_onion_dome(f"MinDome_{sx}", 2.8, 5.2, (sx, -4.0, 22.0), teal, segs=12, rings=8))
        objs.append(add_cyl(f"MinSpire_{sx}", 0.1, 0.35, 3.0, 6, (sx, -4.0, 28.5), gold))
    # Animated golden ArmillarySphere on top
    arm = add_empty("ArmillarySphere", loc=(0, 0, 34.5))
    add_torus_ring("RingA", 4.6, 0.28, (0, 0, 0), (0.0, 0.0, 0.0), gold, maj_segs=22, min_segs=6, parent=arm)
    add_torus_ring("RingB", 4.2, 0.24, (0, 0, 0), (math.pi * 0.5, 0.4, 0.0), gold, maj_segs=22, min_segs=6, parent=arm)
    add_torus_ring("RingC", 3.5, 0.22, (0, 0, 0), (0.6, math.pi * 0.5, 0.2), gold, maj_segs=20, min_segs=6, parent=arm)
    add_sphere("ArmCore", 1.1, (0, 0, 0), win, segs=10, rings=8, parent=arm)
    objs.append(arm)
    return objs


def build_sumeru_colossal_tree() -> list[bpy.types.Object]:
    bark = make_mat("SCT_Bark", (0.32, 0.22, 0.14), roughness=0.92)
    leaf = make_mat("SCT_Leaf", (0.14, 0.52, 0.28), roughness=0.82)
    objs = []
    objs.append(add_rock_pillar("MegaTrunk", 6.2, 3.4, 30.0, (0, 0, 0), bark, seed=51, segs=10, rings=7, crag=0.16))
    for i in range(6):
        ang = (i / 6.0) * math.tau
        d = Vector((math.cos(ang), math.sin(ang), 0.0))
        pts = [d * 3.0 + Vector((0, 0, 10.0)), d * 8.5 + Vector((0, 0, 4.5)), d * 13.5 + Vector((0, 0, -0.2))]
        objs.append(add_tube(f"Root_{i}", pts, [2.2, 1.5, 0.7], bark, segs=7))
        c_pts = [d * 2.5 + Vector((0, 0, 26.0)), d * 11.0 + Vector((0, 0, 32.0)), d * 17.5 + Vector((0, 0, 34.0))]
        objs.append(add_tube(f"Limb_{i}", c_pts, [2.0, 1.3, 0.7], bark, segs=6))
        objs.append(add_sphere(f"Crown_{i}", 8.5, (d.x * 16.0, d.y * 16.0, 37.5), leaf, segs=10, rings=6, scale=(1.15, 1.15, 0.52), smooth=False))
    objs.append(add_sphere("CrownTop", 13.5, (0, 0, 41.0), leaf, segs=12, rings=6, scale=(1.15, 1.15, 0.48), smooth=False))
    return objs


def build_sumeru_gazebo() -> list[bpy.types.Object]:
    stone = make_mat("SG_Stone", (0.86, 0.82, 0.70), roughness=0.78)
    teal = make_mat("SG_Teal", (0.14, 0.62, 0.54), roughness=0.42)
    gold = make_mat("SG_Gold", (0.94, 0.74, 0.26), metallic=0.7, roughness=0.30)
    objs = []
    objs.append(add_cyl("Floor", 4.5, 4.8, 0.9, 8, (0, 0, 0.45), stone))
    for k in range(6):
        th = (k / 6.0) * math.tau
        objs.append(add_cyl(f"Col_{k}", 0.28, 0.34, 5.2, 8, (math.cos(th) * 3.6, math.sin(th) * 3.6, 3.5), stone))
    objs.append(add_cyl("Cornice", 4.2, 4.0, 0.65, 8, (0, 0, 6.4), stone))
    objs.append(add_onion_dome("Dome", 3.8, 5.4, (0, 0, 6.7), teal, segs=14, rings=8, ribs=0.05))
    objs.append(add_cyl("Finial", 0.08, 0.24, 1.6, 6, (0, 0, 12.8), gold))
    return objs


def build_sumeru_root_arch() -> list[bpy.types.Object]:
    """Track-spanning braided giant root arch: inner span >= 28 m, clear height >= 10.5 m."""
    bark = make_mat("SRA_Bark", (0.34, 0.24, 0.14), roughness=0.90)
    moss = make_mat("SRA_Moss", (0.18, 0.58, 0.32), roughness=0.82)
    pts_a = []
    pts_b = []
    rads = []
    segs = 13
    for i in range(segs):
        t = i / (segs - 1)
        ang = t * math.pi
        x = math.cos(ang) * 16.5
        z = math.sin(ang) * 13.8
        pts_a.append(Vector((x, math.sin(t * math.pi * 2.0) * 1.4, z)))
        pts_b.append(Vector((x, -math.sin(t * math.pi * 2.0) * 1.2 + 0.6, z + 0.7)))
        rads.append(2.2 - math.sin(ang) * 0.85)
    objs = [
        add_tube("RootArchA", pts_a, rads, bark, segs=8),
        add_tube("RootArchB", pts_b, [r * 0.78 for r in rads], bark, segs=7),
        add_sphere("MossTop1", 3.2, (-4.5, 0.2, 14.8), moss, segs=8, rings=5, scale=(1.6, 1.0, 0.45), smooth=False),
        add_sphere("MossTop2", 3.4, (4.8, -0.3, 14.5), moss, segs=8, rings=5, scale=(1.5, 1.0, 0.45), smooth=False),
    ]
    return objs


def build_sumeru_waterfall_cliff() -> list[bpy.types.Object]:
    rock = make_mat("SW_Rock", (0.38, 0.42, 0.34), roughness=0.92)
    moss = make_mat("SW_Moss", (0.16, 0.50, 0.28), roughness=0.84)
    water = make_mat("SW_Water", (0.36, 0.88, 0.96), roughness=0.18, emission=(0.30, 0.82, 0.94), emission_strength=0.9)
    objs = []
    objs.append(add_rock_pillar("Cliff", 13.0, 10.5, 22.0, (0, 2.0, 0), rock, seed=61, segs=9, rings=6, crag=0.18))
    objs.append(add_cyl("MossTop", 9.8, 10.8, 1.2, 9, (0, 2.0, 22.2), moss))
    objs.append(add_box("Fall", (5.5, 0.6, 22.5), (0, -8.2, 11.25), water))
    objs.append(add_sphere("Foam", 4.5, (0, -8.8, 0.6), water, segs=10, rings=5, scale=(1.4, 0.8, 0.35)))
    return objs


# ===========================================================================
# 5. SUMERU DESERT (4)
# ===========================================================================

def build_desert_deshret_mausoleum() -> list[bpy.types.Object]:
    sand = make_mat("DM_Sand", (0.76, 0.60, 0.36), roughness=0.88)
    gold = make_mat("DM_Gold", (0.94, 0.76, 0.28), metallic=0.72, roughness=0.32)
    cyan = make_mat("DM_Cyan", (0.18, 0.92, 0.98), roughness=0.18, emission=(0.14, 0.88, 1.0), emission_strength=4.2)
    objs = []
    # Lower truncated pyramid
    objs.append(add_cyl("LowerPyr", 6.5, 22.0, 19.0, 4, (0, 0, 9.5), sand, rot=(0, 0, math.pi * 0.25)))
    objs.append(add_cyl("TrimBand", 7.0, 7.6, 1.2, 4, (0, 0, 19.2), gold, rot=(0, 0, math.pi * 0.25)))
    # Floating inverted upper pyramid
    objs.append(add_cyl("UpperPyrInv", 18.5, 4.8, 16.0, 4, (0, 0, 38.5), sand, rot=(0, 0, math.pi * 0.25)))
    objs.append(add_cyl("UpperTrim", 19.2, 18.6, 1.0, 4, (0, 0, 46.8), gold, rot=(0, 0, math.pi * 0.25)))
    # Animated glowing cyan core octahedron
    core = add_empty("CoreCrystal", loc=(0, 0, 26.8))
    add_cyl("OctaTop", 0.05, 3.6, 4.2, 4, (0, 0, 2.1), cyan, parent=core)
    add_cyl("OctaBot", 3.6, 0.05, 4.2, 4, (0, 0, -2.1), cyan, parent=core)
    objs.append(core)
    return objs


def build_desert_great_pyramid() -> list[bpy.types.Object]:
    sand = make_mat("DP_Sand", (0.78, 0.62, 0.36), roughness=0.88)
    gold = make_mat("DP_Gold", (0.98, 0.78, 0.24), metallic=0.72, roughness=0.25, emission=(0.98, 0.72, 0.18), emission_strength=0.6)
    objs = []
    objs.append(add_cyl("Pyramid", 3.4, 24.0, 26.0, 4, (0, 0, 13.0), sand, rot=(0, 0, math.pi * 0.25)))
    objs.append(add_cyl("GoldCap", 0.1, 3.5, 5.2, 4, (0, 0, 28.6), gold, rot=(0, 0, math.pi * 0.25)))
    objs.append(add_box("Portico", (8.0, 5.0, 6.2), (0, -16.5, 3.1), sand, bevel=0.12))
    return objs


def build_desert_obelisk() -> list[bpy.types.Object]:
    sand = make_mat("DO_Sand", (0.68, 0.54, 0.34), roughness=0.88)
    cyan = make_mat("DO_Cyan", (0.20, 0.94, 0.98), roughness=0.2, emission=(0.16, 0.90, 1.0), emission_strength=3.6)
    objs = []
    objs.append(add_box("Plinth", (3.2, 3.2, 1.8), (0, 0, 0.9), sand, bevel=0.08))
    objs.append(add_cyl("Shaft", 0.72, 1.25, 13.0, 4, (0, 0, 8.3), sand, rot=(0, 0, math.pi * 0.25)))
    objs.append(add_cyl("Tip", 0.08, 0.72, 3.4, 4, (0, 0, 16.5), cyan, rot=(0, 0, math.pi * 0.25)))
    return objs


def build_desert_ruin_arch() -> list[bpy.types.Object]:
    sand = make_mat("DR_Sand", (0.72, 0.56, 0.35), roughness=0.90)
    objs = []
    objs.append(add_box("PillarL", (2.2, 2.2, 7.6), (-4.0, 0, 3.8), sand, bevel=0.12))
    objs.append(add_box("PillarR", (2.2, 2.2, 6.8), (4.0, 0, 3.4), sand, bevel=0.12))
    objs.append(add_box("Lintel", (10.6, 2.4, 1.8), (-0.2, 0, 8.2), sand, rot=(0, 0.04, 0), bevel=0.14))
    return objs


# ===========================================================================
# 6. FONTAINE (4)
# ===========================================================================

def build_fontaine_palais_mermonia() -> list[bpy.types.Object]:
    limestone = make_mat("FP_Stone", (0.88, 0.86, 0.80), roughness=0.76)
    copper = make_mat("FP_Copper", (0.20, 0.50, 0.52), metallic=0.38, roughness=0.40)
    gold = make_mat("FP_Gold", (0.90, 0.74, 0.32), metallic=0.78, roughness=0.26)
    water = make_mat("FP_Water", (0.45, 0.86, 0.98), roughness=0.16, emission=(0.35, 0.78, 0.95), emission_strength=0.9)
    win = make_mat("FP_Win", (1.0, 0.90, 0.62), emission=(1.0, 0.86, 0.48), emission_strength=1.4)
    objs = []
    objs.append(add_box("MainBody", (36.0, 18.0, 16.0), (0, 0, 8.0), limestone, bevel=0.16))
    objs.append(add_box("WinStrip", (34.0, 18.2, 3.2), (0, 0, 10.5), win))
    for sx in (-12.0, 0.0, 12.0):
        objs.append(add_box(f"ArchBay_{sx}", (5.6, 2.2, 11.0), (sx, -9.2, 5.5), limestone, bevel=0.1))
    # Central ribbed copper Beaux-Arts dome
    objs.append(add_cyl("Drum", 8.8, 9.2, 7.0, 16, (0, 0, 19.5), limestone))
    objs.append(add_onion_dome("CopperDome", 8.9, 12.5, (0, 0, 23.0), copper, segs=18, rings=10, ribs=0.05))
    objs.append(add_cyl("Lantern", 1.8, 2.0, 4.0, 10, (0, 0, 35.8), gold))
    # Twin waterfalls cascading into canal
    for sx in (-6.5, 6.5):
        objs.append(add_box(f"Waterfall_{sx}", (4.2, 0.5, 10.5), (sx, -9.4, 5.25), water))
    return objs


def build_fontaine_aqueduct() -> list[bpy.types.Object]:
    stone = make_mat("FA_Stone", (0.82, 0.80, 0.75), roughness=0.84)
    objs = []
    objs.append(add_box("Deck", (46.0, 4.8, 2.8), (0, 0, 19.2), stone, bevel=0.1))
    for px in (-20.0, -10.0, 0.0, 10.0, 20.0):
        objs.append(add_box(f"Pier_{px}", (2.6, 4.4, 18.5), (px, 0, 9.25), stone, bevel=0.08))
    return objs


def build_fontaine_townhouse() -> list[bpy.types.Object]:
    wall = make_mat("FT_Wall", (0.88, 0.85, 0.78), roughness=0.78)
    slate = make_mat("FT_Slate", (0.18, 0.28, 0.42), roughness=0.58)
    gold = make_mat("FT_Gold", (0.84, 0.68, 0.30), metallic=0.6, roughness=0.35)
    win = make_mat("FT_Win", (1.0, 0.90, 0.64), emission=(1.0, 0.84, 0.46), emission_strength=1.2)
    objs = []
    objs.append(add_box("Facade", (9.2, 9.0, 11.2), (0, 0, 5.6), wall, bevel=0.08))
    for fz in (3.2, 6.2, 9.0):
        objs.append(add_box(f"Wins_{fz}", (7.6, 9.18, 1.4), (0, 0, fz), win))
        objs.append(add_box(f"Balc_{fz}", (8.8, 9.55, 0.25), (0, 0, fz - 0.8), gold))
    objs.append(add_cyl("Mansard", 3.6, 6.6, 3.8, 4, (0, 0, 13.1), slate, rot=(0, 0, math.pi * 0.25)))
    return objs


def build_fontaine_street_lamp() -> list[bpy.types.Object]:
    brass = make_mat("FL_Brass", (0.76, 0.62, 0.28), metallic=0.78, roughness=0.30)
    stone = make_mat("FL_Stone", (0.82, 0.80, 0.76), roughness=0.84)
    glow = make_mat("FL_Glow", (1.0, 0.92, 0.64), emission=(1.0, 0.86, 0.48), emission_strength=3.6)
    objs = []
    objs.append(add_box("Balustrade", (4.0, 0.45, 0.95), (0, 0, 0.48), stone, bevel=0.04))
    objs.append(add_cyl("Pole", 0.10, 0.18, 5.0, 8, (0, 0, 3.0), brass))
    objs.append(add_sphere("Globe", 0.44, (0, 0, 5.75), glow, segs=10, rings=8))
    objs.append(add_cyl("Cap", 0.06, 0.32, 0.35, 8, (0, 0, 6.25), brass))
    return objs


# ===========================================================================
# 7. NATLAN (4)
# ===========================================================================

def build_natlan_canyon_arch() -> list[bpy.types.Object]:
    """Track-spanning natural red-rock canyon arch: inner span >= 28 m, clear height >= 10.5 m."""
    red_rock = make_mat("NA_Rock", (0.64, 0.26, 0.16), roughness=0.92)
    stripe = make_mat("NA_Stripe", (0.20, 0.64, 0.62), roughness=0.84)
    gold = make_mat("NA_Gold", (0.94, 0.68, 0.20), roughness=0.58)
    pts = []
    rads = []
    segs = 13
    for i in range(segs):
        t = i / (segs - 1)
        ang = t * math.pi
        pts.append(Vector((math.cos(ang) * 17.5, 0.0, math.sin(ang) * 14.5)))
        rads.append(3.8 - math.sin(ang) * 1.45)
    objs = [
        add_tube("ArchRock", pts, rads, red_rock, segs=8),
        add_box("TribalBanner", (2.6, 0.25, 6.5), (0, -2.4, 13.0), gold),
        add_box("BannerTrim", (2.8, 0.30, 1.2), (0, -2.4, 10.8), stripe),
    ]
    return objs


def build_natlan_tribal_stand() -> list[bpy.types.Object]:
    stone = make_mat("NTS_Stone", (0.58, 0.26, 0.18), roughness=0.90)
    tent_red = make_mat("NTS_Red", (0.80, 0.22, 0.16), roughness=0.68)
    tent_gold = make_mat("NTS_Gold", (0.95, 0.72, 0.24), roughness=0.60)
    wood = make_mat("NTS_Wood", (0.34, 0.20, 0.12), roughness=0.84)
    objs = []
    for tier in range(4):
        objs.append(add_box(f"Tier_{tier}", (2.2, 22.0, 1.2 + tier * 1.2), (-tier * 1.8 + 2.5, 0, (1.2 + tier * 1.2) * 0.5), stone, bevel=0.06))
    for sy in (-9.5, 9.5):
        objs.append(add_cyl(f"Pole_{sy}", 0.22, 0.30, 10.5, 8, (-2.8, sy, 5.25), wood))
    # Winged red-and-gold tent canopy
    objs.append(add_box("CanopyL", (11.5, 11.8, 0.32), (0.8, -5.2, 9.8), tent_red, rot=(0.24, -0.10, 0.0)))
    objs.append(add_box("CanopyR", (11.5, 11.8, 0.32), (0.8, 5.2, 9.8), tent_gold, rot=(-0.24, -0.10, 0.0)))
    return objs


def build_natlan_painted_mesa() -> list[bpy.types.Object]:
    red_rock = make_mat("NM_Red", (0.62, 0.24, 0.14), roughness=0.92)
    teal = make_mat("NM_Teal", (0.20, 0.62, 0.60), roughness=0.86)
    basalt = make_mat("NM_Basalt", (0.14, 0.12, 0.16), roughness=0.88)
    objs = []
    objs.append(add_rock_pillar("BasaltBase", 11.5, 9.8, 6.5, (0, 0, 0), basalt, seed=71, segs=8, rings=4, crag=0.18))
    objs.append(add_rock_pillar("MidRock", 9.6, 8.2, 16.0, (0, 0, 6.0), red_rock, seed=72, segs=8, rings=6, crag=0.20))
    objs.append(add_cyl("WarStripe", 8.8, 9.2, 2.2, 8, (0, 0, 15.0), teal))
    return objs


def build_natlan_obsidian_totem() -> list[bpy.types.Object]:
    obs = make_mat("NO_Obs", (0.14, 0.12, 0.18), metallic=0.25, roughness=0.45)
    fire = make_mat("NO_Fire", (1.0, 0.44, 0.08), roughness=0.2, emission=(1.0, 0.42, 0.06), emission_strength=4.0)
    objs = []
    objs.append(add_box("Base", (2.6, 2.6, 1.2), (0, 0, 0.6), obs, bevel=0.08))
    objs.append(add_box("Pillar", (1.6, 1.6, 6.4), (0, 0, 4.4), obs, bevel=0.08))
    objs.append(add_sphere("Flame", 1.05, (0, 0, 8.4), fire, segs=8, rings=6, scale=(0.9, 0.9, 1.45), smooth=False))
    return objs


# ===========================================================================
# 8. NOD-KRAI (4)
# ===========================================================================

def build_nodkrai_lighthouse() -> list[bpy.types.Object]:
    stone = make_mat("NK_Stone", (0.82, 0.85, 0.88), roughness=0.78)
    slate = make_mat("NK_Slate", (0.18, 0.28, 0.38), roughness=0.52)
    cyan = make_mat("NK_Cyan", (0.28, 0.92, 1.0), roughness=0.18, emission=(0.24, 0.88, 1.0), emission_strength=4.4)
    beam = make_mat("NK_Beam", (0.36, 0.92, 1.0), roughness=0.2, emission=(0.30, 0.90, 1.0), emission_strength=2.2, alpha=0.28)
    objs = []
    objs.append(add_cyl("Tower", 1.7, 2.9, 18.0, 12, (0, 0, 9.0), stone))
    objs.append(add_cyl("Gallery", 2.6, 2.4, 0.6, 12, (0, 0, 18.2), slate))
    objs.append(add_cyl("Lantern", 1.5, 1.5, 2.6, 10, (0, 0, 19.8), cyan))
    objs.append(add_cyl("Cap", 0.15, 2.0, 2.4, 10, (0, 0, 22.3), slate))
    # Animated rotating light beam cone
    beam_hub = add_empty("BeaconBeam", loc=(0, 0, 19.8))
    add_cyl("BeamCone", 0.25, 3.6, 24.0, 10, (0, -12.0, 0), beam, rot=(-math.pi * 0.5, 0, 0), smooth=True, parent=beam_hub)
    objs.append(beam_hub)
    return objs


def build_nodkrai_arctic_station() -> list[bpy.types.Object]:
    steel = make_mat("NKS_Steel", (0.46, 0.52, 0.60), metallic=0.45, roughness=0.48)
    dome = make_mat("NKS_Dome", (0.76, 0.84, 0.90), roughness=0.44)
    cyan = make_mat("NKS_Cyan", (0.28, 0.88, 1.0), emission=(0.24, 0.84, 1.0), emission_strength=2.4)
    objs = []
    objs.append(add_box("BunkerMain", (22.0, 11.0, 5.8), (0, 0, 2.9), steel, bevel=0.14))
    objs.append(add_box("WinStrip", (22.2, 8.2, 1.4), (0, 0, 3.8), cyan))
    objs.append(add_sphere("GeoDome", 6.2, (-3.0, 0.0, 5.8), dome, segs=12, rings=8, scale=(1.0, 1.0, 0.85), smooth=False))
    objs.append(add_cyl("DishMast", 0.28, 0.42, 6.2, 8, (8.0, 0.0, 8.6), steel))
    objs.append(add_cyl("RadarDish", 2.8, 0.45, 1.4, 12, (8.0, -0.8, 12.0), dome, rot=(0.9, 0, 0)))
    return objs


def build_nodkrai_iceberg() -> list[bpy.types.Object]:
    ice = make_mat("NKI_Ice", (0.64, 0.88, 0.98), roughness=0.26)
    snow = make_mat("NKI_Snow", (0.94, 0.97, 1.0), roughness=0.80)
    objs = []
    objs.append(add_rock_pillar("IceMain", 11.0, 3.8, 12.5, (0, 0, -0.4), ice, seed=81, segs=7, rings=5, crag=0.32))
    objs.append(add_rock_pillar("IceSide", 7.2, 2.2, 8.2, (8.2, 2.4, -0.4), snow, seed=82, segs=6, rings=4, crag=0.28))
    return objs


def build_nodkrai_fjord_cliff() -> list[bpy.types.Object]:
    slate = make_mat("NKF_Slate", (0.22, 0.26, 0.32), roughness=0.92)
    snow = make_mat("NKF_Snow", (0.88, 0.93, 0.98), roughness=0.82)
    objs = []
    objs.append(add_rock_pillar("Cliff", 14.0, 9.2, 26.0, (0, 0, 0), slate, seed=91, segs=8, rings=6, crag=0.24))
    objs.append(add_cyl("SnowCap", 8.6, 9.4, 1.4, 8, (0, 0, 26.2), snow))
    return objs


# ===========================================================================
# 9. SNEZHNAYA (3)
# ===========================================================================

def build_snezhnaya_cathedral() -> list[bpy.types.Object]:
    brick = make_mat("SN_Brick", (0.62, 0.18, 0.18), roughness=0.78)
    white = make_mat("SN_White", (0.92, 0.94, 0.98), roughness=0.72)
    gold = make_mat("SN_Gold", (0.94, 0.76, 0.28), metallic=0.82, roughness=0.24)
    blue = make_mat("SN_Blue", (0.14, 0.42, 0.76), metallic=0.35, roughness=0.32)
    teal = make_mat("SN_Teal", (0.16, 0.62, 0.56), metallic=0.35, roughness=0.32)
    win = make_mat("SN_Win", (1.0, 0.88, 0.52), emission=(1.0, 0.82, 0.38), emission_strength=2.2)
    objs = []
    # Main Imperial red-brick hall with white carved trim
    objs.append(add_box("MainHall", (28.0, 20.0, 14.0), (0, 0, 7.0), brick, bevel=0.14))
    objs.append(add_box("TrimBot", (28.8, 20.8, 1.6), (0, 0, 0.8), white))
    objs.append(add_box("TrimTop", (28.8, 20.8, 1.4), (0, 0, 14.2), white))
    for wx in (-9.6, -4.8, 0.0, 4.8, 9.6):
        for sy in (-10.1, 10.1):
            objs.append(add_box(f"Win_{wx}_{sy}", (2.2, 0.35, 5.2), (wx, sy, 7.6), win, bevel=0.05))
            objs.append(add_box(f"Arch_{wx}_{sy}", (2.8, 0.45, 0.75), (wx, sy, 10.5), white))
        objs.append(add_box(f"Pilaster_{wx}", (0.75, 20.6, 13.0), (wx + 2.4, 0, 7.2), white))
    # Central tall tented tower + golden onion dome
    objs.append(add_box("CenterDrum", (10.2, 10.2, 12.0), (0, 0, 20.0), brick, bevel=0.12))
    objs.append(add_cyl("CenterCone", 2.2, 5.8, 12.0, 8, (0, 0, 32.0), white))
    objs.append(add_onion_dome("DomeCenter", 3.6, 7.8, (0, 0, 37.8), gold, segs=16, rings=10, ribs=0.06))
    objs.append(add_cyl("CrossCenter", 0.08, 0.22, 4.2, 6, (0, 0, 47.4), gold))
    # 4 corner towers with multicolored onion domes (blue / teal / gold)
    corners = [(-10.5, -6.5, blue), (10.5, -6.5, teal), (-10.5, 6.5, teal), (10.5, 6.5, blue)]
    for cx, cy, d_mat in corners:
        objs.append(add_cyl(f"Drum_{cx}_{cy}", 3.1, 3.3, 10.0, 10, (cx, cy, 19.0), white))
        objs.append(add_onion_dome(f"Onion_{cx}_{cy}", 3.9, 8.2, (cx, cy, 24.0), d_mat, segs=14, rings=9, ribs=0.08))
        objs.append(add_cyl(f"Spire_{cx}_{cy}", 0.08, 0.22, 3.6, 6, (cx, cy, 33.6), gold))
    return objs


def build_snezhnaya_overpass_bridge() -> list[bpy.types.Object]:
    """Track-spanning enclosed dark-steel overpass: inner span >= 28 m, clear height >= 10.0 m."""
    steel = make_mat("SO_Steel", (0.18, 0.22, 0.29), metallic=0.62, roughness=0.40)
    crimson = make_mat("SO_Red", (0.78, 0.16, 0.18), roughness=0.48)
    win = make_mat("SO_Win", (1.0, 0.90, 0.60), emission=(1.0, 0.84, 0.44), emission_strength=1.8)
    objs = []
    for sx in (-16.2, 16.2):
        objs.append(add_box(f"Pier_{sx}", (3.2, 5.2, 14.5), (sx, 0, 7.25), steel, bevel=0.08))
    objs.append(add_box("BridgeSpan", (36.0, 4.8, 3.6), (0, 0, 12.6), steel, bevel=0.08))
    objs.append(add_box("RedStripe", (36.2, 5.0, 0.72), (0, 0, 11.4), crimson))
    objs.append(add_box("WalkWin", (31.0, 5.05, 1.35), (0, 0, 13.0), win))
    return objs


def build_snezhnaya_imperial_hall() -> list[bpy.types.Object]:
    white = make_mat("SI_White", (0.88, 0.92, 0.96), roughness=0.68)
    roof = make_mat("SI_Roof", (0.20, 0.34, 0.54), roughness=0.52)
    red = make_mat("SI_Red", (0.75, 0.16, 0.20), roughness=0.66)
    win = make_mat("SI_Win", (1.0, 0.90, 0.58), emission=(1.0, 0.84, 0.44), emission_strength=1.6)
    objs = []
    objs.append(add_box("Hall", (16.0, 10.0, 10.0), (0, 0, 5.0), white, bevel=0.1))
    objs.append(add_box("WinBand", (14.2, 10.2, 2.8), (0, 0, 5.8), win))
    objs.append(add_cyl("Roof", 4.6, 9.6, 4.2, 4, (0, 0, 12.1), roof, rot=(0, 0, math.pi * 0.25)))
    objs.append(add_box("Banner", (1.6, 0.28, 5.6), (0, -5.2, 4.8), red))
    return objs


# ===========================================================================
# REGISTRY, EXPORT & CONTACT SHEET PREVIEW
# ===========================================================================

REGISTRY: list[tuple[str, Callable[[], list[bpy.types.Object]]]] = [
    # Shared F1 (4)
    ("f1_start_gantry", build_f1_start_gantry),
    ("f1_grandstand", build_f1_grandstand),
    ("f1_marshal_post", build_f1_marshal_post),
    ("f1_floodlight_tower", build_f1_floodlight_tower),
    # Mondstadt (3)
    ("mondstadt_cathedral_citadel", build_mondstadt_cathedral_citadel),
    ("mondstadt_windmill", build_mondstadt_windmill),
    ("mondstadt_stone_wall", build_mondstadt_stone_wall),
    # Liyue (6)
    ("liyue_jade_chamber", build_liyue_jade_chamber),
    ("liyue_harbor_pavilion", build_liyue_harbor_pavilion),
    ("liyue_pier_gate", build_liyue_pier_gate),
    ("liyue_junk_ship", build_liyue_junk_ship),
    ("liyue_karst_spire", build_liyue_karst_spire),
    ("liyue_lantern_post", build_liyue_lantern_post),
    # Inazuma (4)
    ("inazuma_tenshukaku", build_inazuma_tenshukaku),
    ("inazuma_torii_gate", build_inazuma_torii_gate),
    ("inazuma_shrine_house", build_inazuma_shrine_house),
    ("inazuma_stone_lantern", build_inazuma_stone_lantern),
    # Sumeru Forest (5)
    ("sumeru_akademiya_dome", build_sumeru_akademiya_dome),
    ("sumeru_colossal_tree", build_sumeru_colossal_tree),
    ("sumeru_gazebo", build_sumeru_gazebo),
    ("sumeru_root_arch", build_sumeru_root_arch),
    ("sumeru_waterfall_cliff", build_sumeru_waterfall_cliff),
    # Sumeru Desert (4)
    ("desert_deshret_mausoleum", build_desert_deshret_mausoleum),
    ("desert_great_pyramid", build_desert_great_pyramid),
    ("desert_obelisk", build_desert_obelisk),
    ("desert_ruin_arch", build_desert_ruin_arch),
    # Fontaine (4)
    ("fontaine_palais_mermonia", build_fontaine_palais_mermonia),
    ("fontaine_aqueduct", build_fontaine_aqueduct),
    ("fontaine_townhouse", build_fontaine_townhouse),
    ("fontaine_street_lamp", build_fontaine_street_lamp),
    # Natlan (4)
    ("natlan_canyon_arch", build_natlan_canyon_arch),
    ("natlan_tribal_stand", build_natlan_tribal_stand),
    ("natlan_painted_mesa", build_natlan_painted_mesa),
    ("natlan_obsidian_totem", build_natlan_obsidian_totem),
    # Nod-Krai (4)
    ("nodkrai_lighthouse", build_nodkrai_lighthouse),
    ("nodkrai_arctic_station", build_nodkrai_arctic_station),
    ("nodkrai_iceberg", build_nodkrai_iceberg),
    ("nodkrai_fjord_cliff", build_nodkrai_fjord_cliff),
    # Snezhnaya (3)
    ("snezhnaya_cathedral", build_snezhnaya_cathedral),
    ("snezhnaya_overpass_bridge", build_snezhnaya_overpass_bridge),
    ("snezhnaya_imperial_hall", build_snezhnaya_imperial_hall),
]


def count_tris(objs: list[bpy.types.Object]) -> int:
    total = 0
    for o in objs:
        if o.type == "MESH" and o.data is not None:
            o.data.calc_loop_triangles()
            total += len(o.data.loop_triangles)
    return total


def export_all_objs(out_path: str) -> None:
    bpy.ops.object.select_all(action="SELECT")
    os.makedirs(os.path.dirname(out_path), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        use_selection=True,
        export_yup=True,
        export_apply=False,
        export_materials="EXPORT",
    )


def render_hero_sheet(items: list[tuple[str, Callable[[], list[bpy.types.Object]]]], out_png: str) -> None:
    clear_scene()
    cols = 3
    spacing_x = 68.0
    spacing_y = 68.0
    for idx, (name, fn) in enumerate(items):
        r = idx // cols
        c = idx % cols
        objs = fn()
        root = add_empty(f"Root_{name}", loc=((c - 1) * spacing_x, r * spacing_y, 0.0))
        for o in objs:
            if o.parent is None:
                o.parent = root

    bpy.ops.mesh.primitive_plane_add(size=420.0, location=(0.0, spacing_y, -0.1))
    floor = bpy.context.active_object
    floor.data.materials.append(make_mat("SheetFloor", (0.12, 0.15, 0.21), roughness=0.92))

    cam_d = bpy.data.cameras.new("SheetCam")
    cam_d.lens = 30.0
    cam_o = bpy.data.objects.new("SheetCam", cam_d)
    cam_o.location = Vector((0.0, -145.0, 92.0))
    target = Vector((0.0, spacing_y * 1.0, 14.0))
    cam_o.rotation_euler = (target - cam_o.location).to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(cam_o)
    bpy.context.scene.camera = cam_o

    sun_d = bpy.data.lights.new("SunKey", type="SUN")
    sun_d.energy = 3.0
    sun_o = bpy.data.objects.new("SunKey", sun_d)
    sun_o.rotation_euler = Euler((math.radians(52), math.radians(18), math.radians(28)), "XYZ")
    bpy.context.collection.objects.link(sun_o)

    world = bpy.data.worlds.new("SheetWorld")
    if not world.node_tree:
        world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.08, 0.11, 0.18, 1.0)
        bg.inputs["Strength"].default_value = 1.1
    bpy.context.scene.world = world

    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 1440
    scene.render.resolution_y = 900
    scene.render.image_settings.file_format = "PNG"
    scene.render.filepath = out_png
    bpy.ops.render.render(write_still=True)
    print(f"Rendered hero sheet: {out_png}")


def main() -> None:
    args = parse_args()
    out_dir = os.path.abspath(args.out_dir)
    os.makedirs(out_dir, exist_ok=True)
    print(f"Building {len(REGISTRY)} landmarks into {out_dir}...")
    for name, fn in REGISTRY:
        clear_scene()
        objs = fn()
        tris = count_tris(objs)
        out_path = os.path.join(out_dir, f"{name}.glb")
        export_all_objs(out_path)
        size_kb = os.path.getsize(out_path) / 1024.0
        print(f"  [OK] {name}.glb — {tris} tris, {size_kb:.1f} KB")

    if args.preview_dir:
        os.makedirs(args.preview_dir, exist_ok=True)
        heroes = [
            ("mondstadt_cathedral_citadel", build_mondstadt_cathedral_citadel),
            ("mondstadt_windmill", build_mondstadt_windmill),
            ("liyue_jade_chamber", build_liyue_jade_chamber),
            ("inazuma_tenshukaku", build_inazuma_tenshukaku),
            ("sumeru_akademiya_dome", build_sumeru_akademiya_dome),
            ("desert_deshret_mausoleum", build_desert_deshret_mausoleum),
            ("fontaine_palais_mermonia", build_fontaine_palais_mermonia),
            ("natlan_canyon_arch", build_natlan_canyon_arch),
            ("snezhnaya_cathedral", build_snezhnaya_cathedral),
        ]
        render_hero_sheet(heroes, os.path.join(args.preview_dir, "trc_landmarks_heroes.png"))


if __name__ == "__main__":
    main()
