"""Shared Blender 5.2 world-building kit for Teyvat Racing Club.

Provides exact Godot Curve3D spline matching, PBR material loaders pointing
directly to game/assets/3d/textures/ground_<id> & tools/blender/raw/mondstadt_tex/,
batched BMesh layer builder (1 mesh per material per LOD layer), verified
architectural primitives (Tudor gable roofs, upturned pagoda roofs, onion domes,
arches, stadium floodlights), terrain mesh generator, scatter exporter, and
EEVEE preview renderer.

Coordinate mapping: Godot (gx, gy, gz) -> Blender (gx, -gz, gy); glTF exported Y-up.
"""

from __future__ import annotations

import json
import math
import random
from pathlib import Path
from typing import Callable

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

REPO_ROOT = Path(__file__).resolve().parents[2]
TRACKS_DIR = REPO_ROOT / "game" / "data" / "tracks"
WORLD_OUT_DIR = REPO_ROOT / "game" / "assets" / "3d" / "worlds"
SCATTER_OUT_DIR = REPO_ROOT / "game" / "data" / "worlds"
GROUND_TEX_ROOT = REPO_ROOT / "game" / "assets" / "3d" / "textures"
SHARED_TEX_ROOT = REPO_ROOT / "tools" / "blender" / "raw" / "mondstadt_tex"


def xf(pos: Vector, yaw: float = 0.0, scale: float = 1.0) -> Matrix:
    return Matrix.Translation(pos) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Scale(scale, 4)


# ===========================================================================
# EXACT GODOT CURVE3D SPLINE EVALUATOR (in Blender XY plane, Z up)
# ===========================================================================

class TrackSpline:
    def __init__(self, track_id: str) -> None:
        self.track_id = track_id
        json_path = TRACKS_DIR / f"{track_id}.json"
        data = json.loads(json_path.read_text(encoding="utf-8"))
        self.data = data
        self.track_width = float(data.get("track_width", 16.0))
        self.wall_offset = float(data.get("wall_offset", 11.5))
        raw_pts = data.get("points", [])
        pts = [Vector((float(a[0]), -float(a[2]), float(a[1]))) for a in raw_pts]
        n = len(pts)
        self.segments: list[tuple[Vector, Vector, Vector, Vector]] = []
        for i in range(n):
            p_prev = pts[(i - 1 + n) % n]
            p_curr = pts[i]
            p_next = pts[(i + 1) % n]
            p_next2 = pts[(i + 2) % n]
            tan_i = (p_next - p_prev).normalized()
            tan_j = (p_next2 - p_curr).normalized()
            d_next = (p_next - p_curr).length
            c1 = p_curr + tan_i * (d_next * 0.25)
            c2 = p_next - tan_j * (d_next * 0.25)
            self.segments.append((p_curr, c1, c2, p_next))

        self.samples: list[Vector] = []
        self.tangents: list[Vector] = []
        self.rights: list[Vector] = []
        self.arc_lens: list[float] = [0.0]
        steps_per_seg = 24
        for p0, c1, c2, p3 in self.segments:
            for s in range(steps_per_seg):
                u = s / steps_per_seg
                p = self._eval_cubic(p0, c1, c2, p3, u)
                if self.samples:
                    self.arc_lens.append(self.arc_lens[-1] + (p - self.samples[-1]).length)
                self.samples.append(p)
        self.total_length = self.arc_lens[-1] + (self.samples[0] - self.samples[-1]).length
        ns = len(self.samples)
        for i in range(ns):
            fwd = self.samples[(i + 1) % ns] - self.samples[(i - 1 + ns) % ns]
            fwd.z = 0.0
            fwd = fwd.normalized() if fwd.length > 1e-5 else Vector((0, 1, 0))
            right = Vector((fwd.y, -fwd.x, 0.0)).normalized()
            self.tangents.append(fwd)
            self.rights.append(right)

        xs = [p.x for p in self.samples]
        ys = [p.y for p in self.samples]
        self.min_x, self.max_x = min(xs), max(xs)
        self.min_y, self.max_y = min(ys), max(ys)
        self.center = Vector(((self.min_x + self.max_x) * 0.5, (self.min_y + self.max_y) * 0.5, 0.0))
        self.r_max = max(Vector((p.x - self.center.x, p.y - self.center.y)).length for p in self.samples)

    @staticmethod
    def _eval_cubic(p0: Vector, p1: Vector, p2: Vector, p3: Vector, t: float) -> Vector:
        u = 1.0 - t
        return (u**3) * p0 + 3 * (u**2) * t * p1 + 3 * u * (t**2) * p2 + (t**3) * p3

    def sample_at_t(self, t: float) -> tuple[Vector, Vector, Vector]:
        t = t % 1.0
        idx = int(t * len(self.samples)) % len(self.samples)
        return self.samples[idx].copy(), self.tangents[idx].copy(), self.rights[idx].copy()

    def nearest_info(self, x: float, y: float) -> tuple[float, float, float]:
        best_d2 = 1e18
        best_i = 0
        for i, p in enumerate(self.samples):
            dx = x - p.x
            dy = y - p.y
            d2 = dx * dx + dy * dy
            if d2 < best_d2:
                best_d2 = d2
                best_i = i
        p = self.samples[best_i]
        r = self.rights[best_i]
        lat = (x - p.x) * r.x + (y - p.y) * r.y
        t = best_i / len(self.samples)
        return math.sqrt(best_d2), t, lat

    def is_on_pit_apron(self, x: float, y: float, margin: float = 0.0) -> bool:
        _, t, lat = self.nearest_info(x, y)
        in_t = (t >= 0.85) or (t <= 0.14)
        return in_t and (-3.0 - margin) <= lat <= (28.5 + margin)


def pit_pad_mask(spline: TrackSpline, t: float, lat: float) -> float:
    """Smooth flat plaza mask (0 around grandstands + pit complex, 1 far away) to prevent hill clipping."""
    if t >= 0.83 or t <= 0.17:
        t_dist = min(abs(t - 1.0) if t >= 0.5 else t, 0.17)
        t_fade = max(0.0, min(1.0, (0.17 - t_dist) / 0.045))
        lat_excess = 0.0
        if lat < -42.0:
            lat_excess = -42.0 - lat
        elif lat > 56.0:
            lat_excess = lat - 56.0
        lat_fade = max(0.0, min(1.0, 1.0 - lat_excess / 34.0))
        lat_fade = lat_fade * lat_fade * (3.0 - 2.0 * lat_fade)
        return 1.0 - t_fade * lat_fade
    return 1.0


class TerrainGrid:
    """Exact bilinear sampler matching the exported terrain mesh so NOTHING floats or sinks."""
    def __init__(self, cx: float, cy: float, size: float, n: int, gz: list[list[float]]) -> None:
        self.cx = cx
        self.cy = cy
        self.size = size
        self.half = size * 0.5
        self.n = n
        self.gz = gz

    def mesh_z(self, x: float, y: float) -> float:
        fx = max(0.0, min(float(self.n), (x - (self.cx - self.half)) / self.size * self.n))
        fy = max(0.0, min(float(self.n), (y - (self.cy - self.half)) / self.size * self.n))
        i0 = min(self.n - 1, int(fx))
        j0 = min(self.n - 1, int(fy))
        tx = fx - i0
        ty = fy - j0
        z00 = self.gz[j0][i0]
        z10 = self.gz[j0][i0 + 1]
        z01 = self.gz[j0 + 1][i0]
        z11 = self.gz[j0 + 1][i0 + 1]
        return (z00 * (1 - tx) + z10 * tx) * (1 - ty) + (z01 * (1 - tx) + z11 * tx) * ty

    def min_z(self, x: float, y: float, radius: float = 8.0) -> float:
        m = self.mesh_z(x, y)
        for k in range(8):
            a = k * (math.tau / 8.0)
            z = self.mesh_z(x + math.cos(a) * radius, y + math.sin(a) * radius)
            if z < m:
                m = z
        return m


def add_skirted_base(batch: LayerBatch, mat: bpy.types.Material, w: float, d: float, top_z: float, bot_z: float, m: Matrix, uv_scale: float = 0.22) -> None:
    h = max(0.5, top_z - bot_z)
    batch.add_box(mat, (w, d, h), m @ Matrix.Translation((0.0, 0.0, bot_z + h * 0.5)), uv_scale)


def smoothstep(edge0: float, edge1: float, x: float) -> float:
    span = edge1 - edge0
    if abs(span) < 1e-6:
        return 1.0 if x >= edge1 else 0.0
    u = max(0.0, min(1.0, (x - edge0) / span))
    return u * u * (3.0 - 2.0 * u)


def fbm2(x: float, y: float) -> float:
    return (
        math.sin(x * 0.0085 + 0.4) * math.cos(y * 0.0075 - 0.7) * 0.50
        + math.sin(x * 0.019 - y * 0.014 + 1.3) * 0.30
        + math.cos(x * 0.036 + y * 0.031 - 0.5) * 0.20
    )


# ===========================================================================
# SHARED PBR MATERIAL LIBRARY (Poly Haven 512x512 embedded JPGs)
# ===========================================================================

def load_pbr_mat(
    name: str,
    tex_dir: Path,
    tint: tuple[float, float, float] = (1.0, 1.0, 1.0),
    roughness_fallback: float = 0.85,
    metallic: float = 0.0,
    normal_strength: float = 1.0,
    emission: tuple[float, float, float] | None = None,
    emission_strength: float = 0.0,
) -> bpy.types.Material:
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name=name)
    mat.diffuse_color = (*tint, 1.0)
    if not mat.node_tree:
        mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness_fallback

    alb_path = tex_dir / "albedo.jpg"
    nrm_path = tex_dir / "normal.jpg"
    rgh_path = tex_dir / "roughness.jpg"

    if alb_path.exists():
        img = bpy.data.images.load(str(alb_path), check_existing=True)
        img.pack()
        tex_n = nt.nodes.new("ShaderNodeTexImage")
        tex_n.image = img
        if tint != (1.0, 1.0, 1.0):
            mix = nt.nodes.new("ShaderNodeMix")
            mix.data_type = "RGBA"
            mix.blend_type = "MULTIPLY"
            mix.inputs["Factor"].default_value = 1.0
            mix.inputs["B"].default_value = (*tint, 1.0)
            nt.links.new(tex_n.outputs["Color"], mix.inputs["A"])
            nt.links.new(mix.outputs["Result"], bsdf.inputs["Base Color"])
        else:
            nt.links.new(tex_n.outputs["Color"], bsdf.inputs["Base Color"])
    else:
        bsdf.inputs["Base Color"].default_value = (*tint, 1.0)

    if rgh_path.exists():
        img_r = bpy.data.images.load(str(rgh_path), check_existing=True)
        img_r.colorspace_settings.name = "Non-Color"
        img_r.pack()
        tex_r = nt.nodes.new("ShaderNodeTexImage")
        tex_r.image = img_r
        nt.links.new(tex_r.outputs["Color"], bsdf.inputs["Roughness"])

    if nrm_path.exists():
        img_n = bpy.data.images.load(str(nrm_path), check_existing=True)
        img_n.colorspace_settings.name = "Non-Color"
        img_n.pack()
        tex_nm = nt.nodes.new("ShaderNodeTexImage")
        tex_nm.image = img_n
        nm_node = nt.nodes.new("ShaderNodeNormalMap")
        nm_node.inputs["Strength"].default_value = normal_strength
        nt.links.new(tex_nm.outputs["Color"], nm_node.inputs["Color"])
        nt.links.new(nm_node.outputs["Normal"], bsdf.inputs["Normal"])

    if emission is not None and "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def make_solid_mat(
    name: str,
    color: tuple[float, float, float],
    roughness: float = 0.72,
    metallic: float = 0.0,
    emission: tuple[float, float, float] | None = None,
    emission_strength: float = 0.0,
    alpha: float = 1.0,
) -> bpy.types.Material:
    if name in bpy.data.materials:
        return bpy.data.materials[name]
    mat = bpy.data.materials.new(name=name)
    mat.diffuse_color = (*color, alpha)
    if not mat.node_tree:
        mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    if alpha < 1.0 and "Alpha" in bsdf.inputs:
        bsdf.inputs["Alpha"].default_value = alpha
    if emission is not None and "Emission Color" in bsdf.inputs:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


# ===========================================================================
# BATCHED BMESH LAYER BUILDER
# ===========================================================================

class LayerBatch:
    def __init__(self, name: str) -> None:
        self.name = name
        self.bms: dict[str, bmesh.types.BMesh] = {}
        self.mats: dict[str, bpy.types.Material] = {}
        self.extra_objs: list[bpy.types.Object] = []

    def bm(self, mat: bpy.types.Material) -> bmesh.types.BMesh:
        if mat.name not in self.bms:
            bm = bmesh.new()
            bm.loops.layers.uv.new("UVMap")
            self.bms[mat.name] = bm
            self.mats[mat.name] = mat
        return self.bms[mat.name]

    def add_box(self, mat: bpy.types.Material, size: tuple[float, float, float], m: Matrix, uv_scale: float = 0.25) -> None:
        bm = self.bm(mat)
        uv_layer = bm.loops.layers.uv.verify()
        tmp = bmesh.new()
        bmesh.ops.create_cube(tmp, size=1.0, matrix=m @ Matrix.Diagonal((size[0], size[1], size[2], 1.0)))
        vmap = {v: bm.verts.new(v.co) for v in tmp.verts}
        for f in tmp.faces:
            nf = bm.faces.new([vmap[v] for v in f.verts])
            n = f.normal
            ax, ay, az = abs(n.x), abs(n.y), abs(n.z)
            for loop in nf.loops:
                co = loop.vert.co
                if az >= ax and az >= ay:
                    u, v = co.x * uv_scale, co.y * uv_scale
                elif ax >= ay:
                    u, v = co.y * uv_scale, co.z * uv_scale
                else:
                    u, v = co.x * uv_scale, co.z * uv_scale
                loop[uv_layer].uv = (u, v)
        tmp.free()

    def add_cyl(self, mat: bpy.types.Material, r_bot: float, r_top: float, depth: float, segs: int, m: Matrix, uv_scale: float = 0.25) -> None:
        bm = self.bm(mat)
        uv_layer = bm.loops.layers.uv.verify()
        tmp = bmesh.new()
        bmesh.ops.create_cone(tmp, cap_ends=True, cap_tris=False, segments=segs, radius1=r_bot, radius2=r_top, depth=depth, matrix=m)
        vmap = {v: bm.verts.new(v.co) for v in tmp.verts}
        for f in tmp.faces:
            nf = bm.faces.new([vmap[v] for v in f.verts])
            for loop in nf.loops:
                co = loop.vert.co
                loop[uv_layer].uv = ((co.x + co.y) * uv_scale, co.z * uv_scale)
        tmp.free()

    def add_icosphere(
        self,
        mat: bpy.types.Material,
        radius: float,
        scale: tuple[float, float, float],
        m: Matrix,
        subdiv: int = 1,
        crag: float = 0.18,
        flatten_bot: float = 0.0,
        rng: random.Random | None = None,
    ) -> None:
        bm = self.bm(mat)
        uv_layer = bm.loops.layers.uv.verify()
        tmp = bmesh.new()
        bmesh.ops.create_icosphere(tmp, subdivisions=subdiv, radius=radius)
        seed = rng.uniform(0.0, 100.0) if rng else 17.3
        for v in tmp.verts:
            p = v.co
            n = math.sin(p.x * 2.7 + seed) * 0.5 + math.cos(p.y * 3.1 - seed) * 0.35 + math.sin(p.z * 2.9 + seed) * 0.3
            p = p * (1.0 + n * crag)
            if flatten_bot > 0.0 and p.z < 0.0:
                p.z *= (1.0 - flatten_bot)
            p.x *= scale[0]
            p.y *= scale[1]
            p.z *= scale[2]
            v.co = m @ p
        vmap = {v: bm.verts.new(v.co) for v in tmp.verts}
        for f in tmp.faces:
            nf = bm.faces.new([vmap[v] for v in f.verts])
            for loop in nf.loops:
                co = loop.vert.co
                loop[uv_layer].uv = (co.x * 0.18, co.y * 0.18)
        tmp.free()

    def add_tube(self, mat: bpy.types.Material, pts: list[Vector], radii: list[float], segs: int = 6) -> None:
        bm = self.bm(mat)
        uv_layer = bm.loops.layers.uv.verify()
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
                nf = bm.faces.new((ra[k], ra[kn], rb[kn], rb[k]))
                for loop in nf.loops:
                    loop[uv_layer].uv = (k / segs, i / max(1, n - 1))
        bm.faces.new(rings[-1])
        bm.faces.new(list(reversed(rings[0])))

    def add_gable_roof(
        self,
        m: Matrix,
        span_w: float,
        length_d: float,
        eave_z: float,
        ridge_h: float,
        mat_roof: bpy.types.Material,
        mat_trim: bpy.types.Material,
        mat_wall: bpy.types.Material,
    ) -> None:
        half_w = span_w * 0.5 + 0.85
        roof_d = length_d + 1.35
        slope_len = math.sqrt(half_w * half_w + ridge_h * ridge_h)
        slope_ang = math.atan2(ridge_h, half_w)
        for side in (-1.0, 1.0):
            cx = side * half_w * 0.5
            cz = eave_z + ridge_h * 0.5 + 0.16
            rot = Matrix.Rotation(side * slope_ang, 4, "Y")
            self.add_box(mat_roof, (slope_len + 0.3, roof_d, 0.34), m @ Matrix.Translation((cx, 0.0, cz)) @ rot, 0.25)
            for ey in (-roof_d * 0.49, roof_d * 0.49):
                self.add_box(mat_trim, (slope_len + 0.38, 0.24, 0.42), m @ Matrix.Translation((cx, ey, cz - 0.05)) @ rot, 0.32)
        self.add_box(mat_trim, (0.45, roof_d + 0.3, 0.42), m @ Matrix.Translation((0.0, 0.0, eave_z + ridge_h + 0.22)), 0.32)
        for ey in (-length_d * 0.5, length_d * 0.5):
            for si in range(3):
                frac = (si + 0.5) / 3.0
                gw = span_w * (1.0 - frac * 0.90)
                gz = eave_z + ridge_h * frac
                self.add_box(mat_wall, (gw, 0.42, (ridge_h / 3.0) * 1.08), m @ Matrix.Translation((0.0, ey, gz)), 0.24)

    def add_pagoda_roof(
        self,
        m: Matrix,
        w: float,
        d: float,
        z_base: float,
        h: float,
        mat_roof: bpy.types.Material,
        mat_trim: bpy.types.Material,
    ) -> None:
        # Tiered hipped roof with dramatic upturned corner eaves
        self.add_box(mat_roof, (w + 2.4, d + 2.4, h * 0.35), m @ Matrix.Translation((0.0, 0.0, z_base + h * 0.16)), 0.22)
        self.add_box(mat_roof, (w * 0.78 + 1.2, d * 0.78 + 1.2, h * 0.42), m @ Matrix.Translation((0.0, 0.0, z_base + h * 0.52)), 0.22)
        self.add_box(mat_roof, (w * 0.44, d * 0.44, h * 0.38), m @ Matrix.Translation((0.0, 0.0, z_base + h * 0.85)), 0.22)
        # Golden ridge beam & upturned corner horns
        self.add_box(mat_trim, (w * 0.48, 0.42, 0.45), m @ Matrix.Translation((0.0, 0.0, z_base + h * 1.08)), 0.3)
        for sx in (-1.0, 1.0):
            for sy in (-1.0, 1.0):
                corner = m @ Matrix.Translation((sx * (w * 0.5 + 1.35), sy * (d * 0.5 + 1.35), z_base + h * 0.38))
                self.add_box(mat_trim, (1.1, 0.55, 0.75), corner @ Matrix.Rotation(sx * -0.45, 4, "Y") @ Matrix.Rotation(sy * 0.45, 4, "X"), 0.3)

    def add_onion_dome(
        self,
        m: Matrix,
        radius: float,
        height: float,
        mat_dome: bpy.types.Material,
        mat_gold: bpy.types.Material,
    ) -> None:
        # Solid cylindrical drum collar so the dome NEVER looks like a floating egg!
        drum_h = radius * 0.45
        self.add_cyl(mat_dome, radius * 0.90, radius * 0.94, drum_h, 12, m @ Matrix.Translation((0.0, 0.0, drum_h * 0.42)), 0.2)
        self.add_icosphere(mat_dome, radius, (1.0, 1.0, 1.05), m @ Matrix.Translation((0.0, 0.0, radius * 0.50)), subdiv=2, crag=0.0)
        self.add_cyl(mat_dome, radius * 0.78, radius * 0.08, height * 0.65, 10, m @ Matrix.Translation((0.0, 0.0, radius * 1.05 + height * 0.30)), 0.2)
        self.add_cyl(mat_gold, radius * 0.10, 0.05, height * 0.40, 6, m @ Matrix.Translation((0.0, 0.0, radius * 1.05 + height * 0.78)), 0.3)
        self.add_icosphere(mat_gold, radius * 0.16, (1, 1, 1), m @ Matrix.Translation((0.0, 0.0, radius * 1.05 + height * 0.98)), subdiv=1, crag=0.0)

    def add_floodlight_tower(
        self,
        m: Matrix,
        height: float,
        mat_steel: bpy.types.Material,
        mat_glow: bpy.types.Material,
    ) -> None:
        self.add_cyl(mat_steel, 0.52, 0.26, height, 6, m @ Matrix.Translation((0.0, 0.0, height * 0.5)), 0.3)
        self.add_box(mat_steel, (5.8, 0.65, 2.2), m @ Matrix.Translation((0.0, 0.0, height + 0.5)), 0.3)
        self.add_box(mat_glow, (5.2, 0.78, 1.65), m @ Matrix.Translation((0.0, 0.22, height + 0.5)), 0.3)

    def add_arch_span(
        self,
        m: Matrix,
        span_w: float,
        deck_z: float,
        depth: float,
        mat_stone: bpy.types.Material,
        n_segs: int = 9,
    ) -> None:
        # Clean parabolic arch bridge / canyon arch with guaranteed clear center headroom!
        for i in range(n_segs):
            u0 = i / n_segs
            u1 = (i + 1) / n_segs
            um = (u0 + u1) * 0.5
            x = (um - 0.5) * span_w
            t_arch = abs(um - 0.5) * 2.0  # 0 center, 1 piers
            z = deck_z * (1.0 - 0.18 * (t_arch * t_arch))
            thick = 3.2 + (t_arch ** 2) * (deck_z * 0.42)
            self.add_box(mat_stone, (span_w / n_segs + 1.4, depth, thick), m @ Matrix.Translation((x, 0.0, z + thick * 0.2)), 0.10)
        # Side buttress piers grounded well below z=0
        for sx in (-span_w * 0.5, span_w * 0.5):
            self.add_box(mat_stone, (7.5, depth + 2.0, deck_z + 18.0), m @ Matrix.Translation((sx, 0.0, (deck_z - 14.0) * 0.5)), 0.10)

    def add_animated_empty(self, name: str, m: Matrix) -> bpy.types.Object:
        empty = bpy.data.objects.new(name, None)
        empty.matrix_world = m
        bpy.context.collection.objects.link(empty)
        self.extra_objs.append(empty)
        return empty

    def add_child_box(self, parent: bpy.types.Object, name: str, mat: bpy.types.Material, size: tuple[float, float, float], local_m: Matrix) -> bpy.types.Object:
        bm = bmesh.new()
        uv_layer = bm.loops.layers.uv.new("UVMap")
        bmesh.ops.create_cube(bm, size=1.0, matrix=local_m @ Matrix.Diagonal((*size, 1.0)))
        for f in bm.faces:
            for lp in f.loops:
                lp[uv_layer].uv = (lp.vert.co.x * 0.2, lp.vert.co.z * 0.2)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(name, me)
        ob.data.materials.append(mat)
        ob.parent = parent
        bpy.context.collection.objects.link(ob)
        self.extra_objs.append(ob)
        return ob

    def add_child_cone(self, parent: bpy.types.Object, name: str, mat: bpy.types.Material, r_bot: float, r_top: float, depth: float, segs: int, local_m: Matrix) -> bpy.types.Object:
        bm = bmesh.new()
        uv_layer = bm.loops.layers.uv.new("UVMap")
        bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r_bot, radius2=r_top, depth=depth, matrix=local_m)
        for f in bm.faces:
            for lp in f.loops:
                lp[uv_layer].uv = (lp.vert.co.x * 0.2, lp.vert.co.y * 0.2)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(name, me)
        ob.data.materials.append(mat)
        ob.parent = parent
        bpy.context.collection.objects.link(ob)
        self.extra_objs.append(ob)
        return ob

    def finalize_and_export(self, out_path: Path) -> tuple[int, int]:
        objs: list[bpy.types.Object] = list(self.extra_objs)
        tris = 0
        for mat_name, bm in self.bms.items():
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            mesh = bpy.data.meshes.new(f"{self.name}_{mat_name}")
            bm.to_mesh(mesh)
            bm.free()
            smooth = mat_name in ("MW_Terrain", "MW_Grass", "MW_Water", "MW_Lava", "MW_Sail", "MW_Dome")
            mesh.polygons.foreach_set("use_smooth", [smooth] * len(mesh.polygons))
            if mesh.color_attributes:
                mesh.color_attributes.active_color_index = 0
                mesh.color_attributes.render_color_index = 0
            mesh.update()
            obj = bpy.data.objects.new(f"{self.name}_{mat_name}", mesh)
            obj.data.materials.append(self.mats[mat_name])
            bpy.context.collection.objects.link(obj)
            objs.append(obj)
        if not objs:
            return 0, 0
        bpy.ops.object.select_all(action="DESELECT")
        for o in objs:
            o.select_set(True)
            if o.type == "MESH" and o.data:
                o.data.calc_loop_triangles()
                tris += len(o.data.loop_triangles)
        bpy.context.view_layer.objects.active = objs[0]
        out_path.parent.mkdir(parents=True, exist_ok=True)
        bpy.ops.export_scene.gltf(
            filepath=str(out_path),
            export_format="GLB",
            use_selection=True,
            export_yup=True,
            export_apply=False,
            export_materials="EXPORT",
            export_vertex_color="ACTIVE",
        )
        return tris, len(objs)


# ===========================================================================
# TERRAIN, WATER, PIT COMPLEX, GRANDSTANDS, SCATTER & PREVIEWS
# ===========================================================================

def build_terrain_mesh(
    core: LayerBatch,
    spline: TrackSpline,
    height_fn: Callable[[float, float], float],
    rock_slope_thresh: float,
    grass_mat: bpy.types.Material,
    cliff_mat: bpy.types.Material,
    water_rect: tuple[float, float, float, float] | None = None,
    water_z: float = -0.02,
    water_mat: bpy.types.Material | None = None,
    size: float = 1800.0,
    n: int = 128,
    legacy_split: bool = True,
    rock_slope_lo: float = 0.24,
    rock_slope_hi: float = 0.58,
    detail_fn: Callable[[float, float, float], float] | None = None,
    water_mask: Callable[[float, float], float] | None = None,
) -> TerrainGrid:
    half = size * 0.5
    cx, cy = spline.center.x, spline.center.y

    gx = [[0.0] * (n + 1) for _ in range(n + 1)]
    gy = [[0.0] * (n + 1) for _ in range(n + 1)]
    gz = [[0.0] * (n + 1) for _ in range(n + 1)]
    for j in range(n + 1):
        y = cy - half + (j / n) * size
        for i in range(n + 1):
            x = cx - half + (i / n) * size
            gx[j][i], gy[j][i], gz[j][i] = x, y, height_fn(x, y)

    if legacy_split:
        bm_g = core.bm(grass_mat)
        bm_c = core.bm(cliff_mat)
        uv_g = bm_g.loops.layers.uv.verify()
        uv_c = bm_c.loops.layers.uv.verify()
        vg: dict[tuple[int, int], bmesh.types.BMVert] = {}
        vc: dict[tuple[int, int], bmesh.types.BMVert] = {}

        def get_v(cache, bm, i, j):
            k = (i, j)
            if k not in cache:
                cache[k] = bm.verts.new((gx[j][i], gy[j][i], gz[j][i]))
            return cache[k]

        for j in range(n):
            for i in range(n):
                z00, z10, z11, z01 = gz[j][i], gz[j][i + 1], gz[j + 1][i + 1], gz[j + 1][i]
                dz = max(z00, z10, z11, z01) - min(z00, z10, z11, z01)
                is_rock = dz > rock_slope_thresh
                bm_t, cache_t, uv_t = (bm_c, vc, uv_c) if is_rock else (bm_g, vg, uv_g)
                va = get_v(cache_t, bm_t, i, j)
                vb = get_v(cache_t, bm_t, i + 1, j)
                vc_v = get_v(cache_t, bm_t, i + 1, j + 1)
                vd = get_v(cache_t, bm_t, i, j + 1)
                f = bm_t.faces.new((va, vb, vc_v, vd))
                uv_s = 0.032 if is_rock else 0.025
                for lp in f.loops:
                    lp[uv_t].uv = (lp.vert.co.x * uv_s, lp.vert.co.y * uv_s)
    else:
        # Unified splat mesh MW_Terrain with vertex-color weights (COLOR_0):
        # R = rock (slope + noise), G = detail (trackside/city mask), B = macro variation.
        terrain_mat = bpy.data.materials.get("MW_Terrain")
        if terrain_mat is None:
            terrain_mat = grass_mat.copy()
            terrain_mat.name = "MW_Terrain"
        bm_t = core.bm(terrain_mat)
        uv_t = bm_t.loops.layers.uv.verify()
        col_t = bm_t.loops.layers.float_color.get("Col")
        if col_t is None:
            col_t = bm_t.loops.layers.float_color.new("Col")

        cell = size / float(n)
        weights = [[(0.0, 0.0, 0.5)] * (n + 1) for _ in range(n + 1)]
        for j in range(n + 1):
            jm = max(0, j - 1)
            jp = min(n, j + 1)
            dy_span = float(jp - jm) * cell
            for i in range(n + 1):
                im = max(0, i - 1)
                ip = min(n, i + 1)
                dx_span = float(ip - im) * cell
                x, y = gx[j][i], gy[j][i]
                dzdx = (gz[j][ip] - gz[j][im]) / dx_span
                dzdy = (gz[jp][i] - gz[jm][i]) / dy_span
                slope = math.hypot(dzdx, dzdy)
                r = smoothstep(rock_slope_lo, rock_slope_hi, slope + 0.08 * fbm2(x * 0.02, y * 0.02))
                d_track, _, _ = spline.nearest_info(x, y)
                g = 1.0 - smoothstep(spline.wall_offset + 6.0, spline.wall_offset + 28.0, d_track + 6.0 * fbm2(x * 0.05, y * 0.05))
                if detail_fn is not None:
                    g = max(g, min(1.0, max(0.0, detail_fn(x, y, d_track))))
                b = max(0.0, min(1.0, 0.5 + 0.5 * fbm2(x * 0.004, y * 0.004)))
                weights[j][i] = (r, g, b)

        vt: list[list[bmesh.types.BMVert]] = [
            [bm_t.verts.new((gx[j][i], gy[j][i], gz[j][i])) for i in range(n + 1)]
            for j in range(n + 1)
        ]
        for j in range(n):
            for i in range(n):
                coords_ij = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
                f = bm_t.faces.new([vt[jj][ii] for ii, jj in coords_ij])
                for lp, (ii, jj) in zip(f.loops, coords_ij):
                    lp[uv_t].uv = (lp.vert.co.x * 0.025, lp.vert.co.y * 0.025)
                    r, g, b = weights[jj][ii]
                    lp[col_t] = (r, g, b, 1.0)

    if water_rect is not None and water_mat is not None:
        wx0, wy0, wx1, wy1 = water_rect
        wbm = core.bm(water_mat)
        uvw = wbm.loops.layers.uv.verify()
        if water_mask is not None:
            wn = 48
            dx_w = (wx1 - wx0) / float(wn)
            dy_w = (wy1 - wy0) / float(wn)
            wv: dict[tuple[int, int], bmesh.types.BMVert] = {}

            def get_wv(wi: int, wj: int) -> bmesh.types.BMVert:
                key = (wi, wj)
                if key not in wv:
                    wv[key] = wbm.verts.new((wx0 + wi * dx_w, wy0 + wj * dy_w, water_z))
                return wv[key]

            for wj in range(wn):
                for wi in range(wn):
                    mx = wx0 + (wi + 0.5) * dx_w
                    my = wy0 + (wj + 0.5) * dy_w
                    if water_mask(mx, my) <= 0.01:
                        continue
                    d_tr, _, _ = spline.nearest_info(mx, my)
                    if d_tr <= spline.wall_offset + 18.0:
                        continue
                    if spline.is_on_pit_apron(mx, my, 12.0):
                        continue
                    f = wbm.faces.new((get_wv(wi, wj), get_wv(wi + 1, wj), get_wv(wi + 1, wj + 1), get_wv(wi, wj + 1)))
                    for lp in f.loops:
                        lp[uvw].uv = (lp.vert.co.x * 0.04, lp.vert.co.y * 0.04)
        else:
            f = wbm.faces.new((
                wbm.verts.new((wx0, wy0, water_z)),
                wbm.verts.new((wx1, wy0, water_z)),
                wbm.verts.new((wx1, wy1, water_z)),
                wbm.verts.new((wx0, wy1, water_z)),
            ))
            for lp in f.loops:
                lp[uvw].uv = (lp.vert.co.x * 0.04, lp.vert.co.y * 0.04)
    return TerrainGrid(cx, cy, size, n, gz)


def add_themed_pit_complex(
    batch: LayerBatch,
    spline: TrackSpline,
    wall_mat: bpy.types.Material,
    roof_mat: bpy.types.Material,
    accent_mat: bpy.types.Material,
    dark_mat: bpy.types.Material,
    window_mat: bpy.types.Material,
    pagoda: bool = False,
) -> None:
    p0, fwd, right = spline.sample_at_t(0.992)
    yaw = math.atan2(fwd.y, fwd.x) - math.pi * 0.5
    # Positioned at lat=+39.5m (x=+33.1..+45.9m) — cleanly behind Godot PitGarage_* boxes (x=+24..+30m)!
    pos = p0 + right * 39.5
    pos.z = 0.0
    m = xf(pos, yaw, 1.0)
    length = 80.0
    batch.add_box(wall_mat, (11.5, length, 5.4), m @ Matrix.Translation((0, 0, 2.7)), 0.18)
    for bi in range(9):
        by = -length * 0.44 + bi * (length * 0.88 / 8.0)
        batch.add_box(dark_mat, (0.6, 5.8, 3.4), m @ Matrix.Translation((-5.6, by, 1.7)), 0.2)
        batch.add_box(accent_mat if bi % 2 == 0 else roof_mat, (0.4, 6.2, 0.55), m @ Matrix.Translation((-5.75, by, 3.7)), 0.2)
    batch.add_box(wall_mat, (9.2, length * 0.92, 4.4), m @ Matrix.Translation((0.8, 0, 7.6)), 0.2)
    batch.add_box(window_mat, (0.4, length * 0.84, 2.1), m @ Matrix.Translation((-3.85, 0, 7.7)))
    batch.add_box(dark_mat, (12.8, length + 2.0, 0.65), m @ Matrix.Translation((-0.2, 0, 5.5)), 0.18)
    if pagoda:
        batch.add_pagoda_roof(m, 11.2, length * 0.94, 9.8, 4.2, roof_mat, accent_mat)
    else:
        batch.add_box(roof_mat, (11.4, length + 1.4, 0.65), m @ Matrix.Translation((0.6, 0, 10.0)), 0.2)
    # Race Control tower
    batch.add_box(wall_mat, (6.8, 9.2, 14.5), m @ Matrix.Translation((1.2, 26.0, 7.25)), 0.2)
    batch.add_box(window_mat, (7.1, 9.4, 3.4), m @ Matrix.Translation((1.2, 26.0, 13.0)))
    batch.add_box(accent_mat, (7.8, 10.2, 0.65), m @ Matrix.Translation((1.2, 26.0, 15.0)))


def add_themed_grandstand(
    batch: LayerBatch,
    pos: Vector,
    yaw: float,
    length: float,
    base_mat: bpy.types.Material,
    pillar_mat: bpy.types.Material,
    roof_mat: bpy.types.Material,
    accent_mat: bpy.types.Material | None = None,
    pagoda: bool = False,
) -> None:
    m = xf(pos, yaw, 1.0)
    # Deep foundation skirt (-4.0m) so grandstands never show gaps at terrain transitions
    batch.add_box(base_mat, (9.8, length + 0.6, 4.0), m @ Matrix.Translation((-0.3, 0, -2.0)), 0.20)
    for tier in range(5):
        x = -float(tier) * 1.55 + 3.0
        h = 1.2 + float(tier) * 1.15
        batch.add_box(base_mat, (1.65, length, h), m @ Matrix.Translation((x, 0, h * 0.5)), 0.22)
    batch.add_box(base_mat, (0.6, length, 7.6), m @ Matrix.Translation((-4.2, 0, 3.8)), 0.22)
    n_bays = max(2, int(length / 10.0))
    for bi in range(n_bays + 1):
        y = -length * 0.5 + (bi / n_bays) * length
        batch.add_cyl(pillar_mat, 0.24, 0.28, 8.6, 6, m @ Matrix.Translation((-3.6, y, 4.3)))
        batch.add_cyl(pillar_mat, 0.20, 0.24, 7.8, 6, m @ Matrix.Translation((3.6, y, 3.9)))
        batch.add_box(pillar_mat, (9.2, 0.32, 0.38), m @ Matrix.Translation((0.0, y, 8.2)) @ Matrix.Rotation(-0.10, 4, "Y"))
    if pagoda and accent_mat is not None:
        batch.add_pagoda_roof(m, 10.2, length + 1.0, 8.5, 3.2, roof_mat, accent_mat)
    else:
        batch.add_box(roof_mat, (10.4, length + 2.0, 0.45), m @ Matrix.Translation((0.2, 0, 8.65)) @ Matrix.Rotation(-0.10, 4, "Y"), 0.25)


def to_godot_scatter_entry(bx: float, by: float, bz: float, yaw: float, sc: float, sink: float = 0.12) -> list[float]:
    return [round(bx, 2), round(bz - sink, 2), round(-by, 2), round(yaw, 3), round(sc, 3)]


def scatter_species(
    spline: TrackSpline,
    tgrid: TerrainGrid,
    height_fn: Callable[[float, float], float],
    specs: list[tuple[str, int, str, dict]],
    rng: random.Random,
    exclude: Callable[[float, float], float] | None = None,
    bldg_fps: list[tuple[float, float, float]] | None = None,
) -> dict[str, list[list[float]]]:
    """Declarative clustered scatter generator with spatial-hash min_spacing.

    Each spec is (species, count, mode, params):
      - mode "forest":    fbm-masked woodlands (mask_scale, mask_thr)
      - mode "grove":     clusters around random centers (groups=(lo, hi), radius, slope_bias)
      - mode "trackside": foreground band outside wall_offset (band=(d0, d1))
      - mode "uniform":   even radial scatter (r_range=(r0, r1))
    """
    out: dict[str, list[list[float]]] = {}
    fps = bldg_fps or []

    def estimate_slope(x: float, y: float) -> float:
        d = 4.0
        zx = (tgrid.mesh_z(x + d, y) - tgrid.mesh_z(x - d, y)) / (2.0 * d)
        zy = (tgrid.mesh_z(x, y + d) - tgrid.mesh_z(x, y - d)) / (2.0 * d)
        return math.hypot(zx, zy)

    for species, count, mode, p in specs:
        items = out.setdefault(species, [])
        min_ext = float(p.get("min_ext", 6.0))
        min_h = float(p.get("min_h", -0.15))
        max_h = float(p.get("max_h", 68.0))
        sc_r = p.get("sc_r", (0.9, 1.4))
        sink = float(p.get("sink", 0.25))
        min_spacing = float(p.get("min_spacing", 2.2))
        r_lo, r_hi = p.get("r_range", (38.0, 640.0))
        safe_ext = max(4.6, min_ext)

        grid_cell = max(min_spacing, 1.0)
        shash: dict[tuple[int, int], list[tuple[float, float]]] = {}

        def can_place(x: float, y: float) -> float | None:
            d_tr, _, _ = spline.nearest_info(x, y)
            if d_tr < spline.wall_offset + safe_ext:
                return None
            if spline.is_on_pit_apron(x, y, 16.0):
                return None
            if exclude is not None and exclude(x, y) > 0.0:
                return None
            if fps and any(math.hypot(x - bx, y - by) < br for bx, by, br in fps):
                return None
            z = tgrid.mesh_z(x, y)
            if z < min_h or z > max_h:
                return None
            if min_spacing > 0.0:
                cx_i = int(math.floor(x / grid_cell))
                cy_i = int(math.floor(y / grid_cell))
                ms2 = min_spacing * min_spacing
                for ox in (-1, 0, 1):
                    for oy in (-1, 0, 1):
                        for ex, ey in shash.get((cx_i + ox, cy_i + oy), ()):
                            if (x - ex) ** 2 + (y - ey) ** 2 < ms2:
                                return None
            return z

        def record(x: float, y: float, z: float) -> None:
            items.append(to_godot_scatter_entry(x, y, z, rng.uniform(0.0, math.tau), rng.uniform(sc_r[0], sc_r[1]), sink))
            cx_i = int(math.floor(x / grid_cell))
            cy_i = int(math.floor(y / grid_cell))
            shash.setdefault((cx_i, cy_i), []).append((x, y))

        max_att = count * 24
        att = 0
        if mode == "forest":
            m_scale = float(p.get("mask_scale", 0.006))
            m_thr = float(p.get("mask_thr", 0.45))
            seed_ox = rng.uniform(-100.0, 100.0)
            seed_oy = rng.uniform(-100.0, 100.0)
            while len(items) < count and att < max_att:
                att += 1
                a = rng.uniform(0.0, math.tau)
                r = rng.uniform(r_lo, r_hi)
                x = spline.center.x + math.cos(a) * r
                y = spline.center.y + math.sin(a) * r
                mask = 0.5 + 0.5 * fbm2(x * m_scale + seed_ox, y * m_scale + seed_oy)
                if mask < m_thr:
                    continue
                z = can_place(x, y)
                if z is not None:
                    record(x, y, z)
        elif mode == "grove":
            g_lo, g_hi = p.get("groups", (3, 8))
            g_rad = float(p.get("radius", 18.0))
            slope_bias = float(p.get("slope_bias", 0.0))
            while len(items) < count and att < max_att:
                att += 1
                a = rng.uniform(0.0, math.tau)
                r = rng.uniform(r_lo, r_hi)
                cx_g = spline.center.x + math.cos(a) * r
                cy_g = spline.center.y + math.sin(a) * r
                if slope_bias > 0.0 and estimate_slope(cx_g, cy_g) < 0.14 * slope_bias:
                    if rng.random() > 0.25:
                        continue
                if can_place(cx_g, cy_g) is None:
                    continue
                g_size = rng.randint(g_lo, g_hi)
                for _ in range(g_size):
                    if len(items) >= count or att >= max_att:
                        break
                    att += 1
                    ga = rng.uniform(0.0, math.tau)
                    gr = g_rad * math.sqrt(rng.random())
                    x = cx_g + math.cos(ga) * gr
                    y = cy_g + math.sin(ga) * gr
                    z = can_place(x, y)
                    if z is not None:
                        record(x, y, z)
        elif mode == "trackside":
            b0, b1 = p.get("band", (6.0, 48.0))
            while len(items) < count and att < max_att:
                att += 1
                t = rng.uniform(0.0, 1.0)
                side = rng.choice([-1.0, 1.0])
                pt, _, right = spline.sample_at_t(t)
                pos = pt + right * (side * rng.uniform(spline.wall_offset + b0, spline.wall_offset + b1))
                z = can_place(pos.x, pos.y)
                if z is not None:
                    record(pos.x, pos.y, z)
        else:  # "uniform"
            while len(items) < count and att < max_att:
                att += 1
                a = rng.uniform(0.0, math.tau)
                r = rng.uniform(r_lo, r_hi)
                x = spline.center.x + math.cos(a) * r
                y = spline.center.y + math.sin(a) * r
                z = can_place(x, y)
                if z is not None:
                    record(x, y, z)

    return out


def export_scatter(track_id: str, scatter: dict[str, list[list[float]]], rng: random.Random) -> int:
    clean = {k: v for k, v in scatter.items() if v}
    for sp in clean:
        rng.shuffle(clean[sp])
    SCATTER_OUT_DIR.mkdir(parents=True, exist_ok=True)
    out_p = SCATTER_OUT_DIR / f"{track_id}_scatter.json"
    out_p.write_text(json.dumps(clean, separators=(",", ":")), encoding="utf-8")
    total = sum(len(v) for v in clean.values())
    print(f"  [SCATTER] {out_p.name}: {total} instances across {len(clean)} species")
    return total


def export_world_layers(track_id: str, core: LayerBatch, mid: LayerBatch, detail: LayerBatch) -> None:
    for batch, suffix in [(core, "core"), (mid, "mid"), (detail, "detail")]:
        if not batch.bms and not batch.extra_objs:
            batch.add_box(make_solid_mat("MW_Anchor", (0.2, 0.2, 0.2)), (0.1, 0.1, 0.1), Matrix.Translation((0.0, 0.0, -50.0)))
        out_p = WORLD_OUT_DIR / f"{track_id}_{suffix}.glb"
        tris, n_objs = batch.finalize_and_export(out_p)
        print(f"  [EXPORT] {out_p.name}: {tris} tris, {n_objs} objs, {out_p.stat().st_size / 1024.0:.1f} KB")


def render_world_previews(
    track_id: str,
    spline: TrackSpline,
    preview_dir: Path,
    sky_rgb: tuple[float, float, float] = (0.45, 0.70, 0.94),
    sun_energy: float = 3.0,
    sun_rot_deg: tuple[float, float, float] = (48.0, 15.0, 35.0),
    look_target: Vector | None = None,
) -> None:
    preview_dir.mkdir(parents=True, exist_ok=True)
    bm = bmesh.new()
    hw = spline.track_width * 0.5
    ns = len(spline.samples)
    vl = [bm.verts.new(spline.samples[i] - spline.rights[i] * hw + Vector((0, 0, 0.06))) for i in range(ns)]
    vr = [bm.verts.new(spline.samples[i] + spline.rights[i] * hw + Vector((0, 0, 0.06))) for i in range(ns)]
    for i in range(ns):
        in_ = (i + 1) % ns
        bm.faces.new((vl[i], vr[i], vr[in_], vl[in_]))
    me = bpy.data.meshes.new("_PrevRoad")
    bm.to_mesh(me)
    bm.free()
    ro = bpy.data.objects.new("_PrevRoad", me)
    ro.data.materials.append(make_solid_mat("_PrevRoadMat", (0.12, 0.13, 0.16), roughness=0.78))
    bpy.context.collection.objects.link(ro)

    sun_d = bpy.data.lights.new("PrevSun", type="SUN")
    sun_d.energy = sun_energy
    sun_o = bpy.data.objects.new("PrevSun", sun_d)
    sun_o.rotation_euler = Euler([math.radians(a) for a in sun_rot_deg], "XYZ")
    bpy.context.collection.objects.link(sun_o)

    world = bpy.data.worlds.new("PrevWorld")
    if not world.node_tree:
        world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (*sky_rgb, 1.0)
        bg.inputs["Strength"].default_value = 1.05
    bpy.context.scene.world = world

    cam_d = bpy.data.cameras.new("PrevCam")
    cam_d.lens = 26.0
    cam_d.clip_end = 3000.0
    cam_o = bpy.data.objects.new("PrevCam", cam_d)
    bpy.context.collection.objects.link(cam_o)
    bpy.context.scene.camera = cam_o

    scene = bpy.context.scene
    scene.render.engine = "BLENDER_EEVEE"
    scene.render.resolution_x = 960
    scene.render.resolution_y = 540
    scene.render.image_settings.file_format = "PNG"

    p0, f0, _ = spline.sample_at_t(0.985)
    target = look_target if look_target is not None else Vector((spline.center.x, spline.center.y + 160.0, 14.0))
    shots = [
        (f"{track_id}_track.png", p0 + Vector((0, 0, 4.2)), p0 + f0 * 95.0 + Vector((0, 0, 8.0))),
        (f"{track_id}_aerial.png", Vector((spline.center.x - 190.0, spline.center.y - 470.0, 225.0)), target),
    ]
    for fname, loc, look in shots:
        cam_o.location = loc
        cam_o.rotation_euler = (look - loc).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = str(preview_dir / fname)
        bpy.ops.render.render(write_still=True)
        print(f"  [RENDER] {preview_dir / fname}")
