"""Headless Blender 5.2 builder for the complete, densely populated, UV-textured 3D Mondstadt world.

Reads the EXACT cubic Bezier spline from game/data/tracks/mondstadt.json
(matching Godot Curve3D tangent construction) and builds 3 LOD .glb layers:
  - game/assets/3d/worlds/mondstadt_core.glb   (terrain, Cider Lake, Starsnatch Cliff,
                                                alpine mountains, Barbatos Cathedral Citadel,
                                                2-story Paddock & Pit Complex, wooden grandstands,
                                                4 hero 5-sail windmills with animated Blades_*)
  - game/assets/3d/worlds/mondstadt_mid.glb    (4 secondary windmills, continuous stone walls,
                                                side grandstands, festival tents, 64 flags,
                                                16 half-timbered cottages/barns, 240+ hillside trees)
  - game/assets/3d/worlds/mondstadt_detail.glb (200+ extra forest trees, 260+ bushes, 140+ rocks,
                                                260+ meadow wildflower/dandelion tufts,
                                                barrels, crates, fences, lanterns, docks, sailboats)

Static meshes are joined by material per layer so draw calls stay tiny on OpenGL 3.3 / Intel UHD.
Coordinate mapping: Godot (gx, gy, gz) -> Blender (gx, -gz, gy); glTF exported Y-up.

Usage:
  blender -b -P tools/blender/build_world_mondstadt.py -- --preview-dir /tmp
"""

from __future__ import annotations

import argparse
import json
import math
import os
import random
import sys
from pathlib import Path
from typing import Any

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import world_kit as wk  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]
TRACK_JSON = REPO_ROOT / "game" / "data" / "tracks" / "mondstadt.json"
TEX_ROOT = REPO_ROOT / "tools" / "blender" / "raw" / "mondstadt_tex"
OUT_DIR = REPO_ROOT / "game" / "assets" / "3d" / "worlds"
SCATTER_OUT = REPO_ROOT / "game" / "data" / "worlds" / "mondstadt_scatter.json"


def parse_args() -> argparse.Namespace:
    argv = sys.argv
    if "--" in argv:
        argv = argv[argv.index("--") + 1 :]
    else:
        argv = []
    p = argparse.ArgumentParser(description="Build full 3D Mondstadt world .glb layers")
    p.add_argument("--out-dir", type=str, default=str(OUT_DIR))
    p.add_argument("--preview-dir", type=str, default="")
    return p.parse_args(argv)


# ===========================================================================
# EXACT GODOT CURVE3D SPLINE EVALUATOR (in Blender XY plane, Z up)
# ===========================================================================

class TrackSpline:
    def __init__(self, json_path: Path) -> None:
        data = json.loads(json_path.read_text(encoding="utf-8"))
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
            d_prev = (p_curr - p_prev).length
            d_next2 = (p_next2 - p_next).length
            # Match Godot TrackBuilder._build_curve(): out = +tan * dist_next * 0.25, in = -tan * dist_prev * 0.25
            c1 = p_curr + tan_i * (d_next * 0.25)
            c2 = p_next - tan_j * (d_next * 0.25)
            self.segments.append((p_curr, c1, c2, p_next))

        # Dense lookup table for fast distance/progress/lateral queries
        self.samples: list[Vector] = []
        self.tangents: list[Vector] = []
        self.rights: list[Vector] = []
        self.arc_lens: list[float] = [0.0]
        steps_per_seg = 24
        for seg in self.segments:
            p0, c1, c2, p3 = seg
            for s in range(steps_per_seg):
                u = s / steps_per_seg
                p = self._eval_cubic(p0, c1, c2, p3, u)
                if self.samples:
                    self.arc_lens.append(self.arc_lens[-1] + (p - self.samples[-1]).length)
                self.samples.append(p)
        self.total_length = self.arc_lens[-1] + (self.samples[0] - self.samples[-1]).length
        ns = len(self.samples)
        for i in range(ns):
            fwd = (self.samples[(i + 1) % ns] - self.samples[(i - 1 + ns) % ns])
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
        self.r_max = max((Vector((p.x - self.center.x, p.y - self.center.y)).length for p in self.samples))

    @staticmethod
    def _eval_cubic(p0: Vector, p1: Vector, p2: Vector, p3: Vector, t: float) -> Vector:
        u = 1.0 - t
        return (u**3) * p0 + 3 * (u**2) * t * p1 + 3 * u * (t**2) * p2 + (t**3) * p3

    def sample_at_t(self, t: float) -> tuple[Vector, Vector, Vector]:
        t = t % 1.0
        idx = int(t * len(self.samples)) % len(self.samples)
        return self.samples[idx].copy(), self.tangents[idx].copy(), self.rights[idx].copy()

    def nearest_info(self, x: float, y: float) -> tuple[float, float, float]:
        """Return (min_dist, progress_t, signed_lateral_right)."""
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


# ===========================================================================
# SHARED TERRAIN HEIGHTFIELD (Exact match across terrain, walls, trees, houses)
# ===========================================================================

class MondstadtTerrain:
    def __init__(self, spline: TrackSpline) -> None:
        self.spline = spline
        # Cider Lake center positioned north-east cleanly beyond the road shoreline (matching track_mondstadt.png)
        self.lake_center = Vector((spline.center.x - 165.0, spline.center.y + 615.0))
        self.lake_rx = 265.0
        self.lake_ry = 155.0
        # Starsnatch Cliff rising behind the eastern/northern valley
        self.cliff_center = Vector((spline.center.x + 215.0, spline.center.y + 645.0))
        # Cathedral citadel island center across Cider Lake (elevated & closer for heroic skyline framing)
        self.city_center = Vector((spline.center.x - 185.0, spline.center.y + 645.0))

    def _fbm(self, x: float, y: float) -> float:
        return (
            math.sin(x * 0.0085 + 0.4) * math.cos(y * 0.0075 - 0.7) * 0.50
            + math.sin(x * 0.019 - y * 0.014 + 1.3) * 0.30
            + math.cos(x * 0.036 + y * 0.031 - 0.5) * 0.20
        )

    def lake_factor(self, x: float, y: float) -> float:
        dx = (x - self.lake_center.x) / self.lake_rx
        dy = (y - self.lake_center.y) / self.lake_ry
        d = math.sqrt(dx * dx + dy * dy)
        # Keep city island elevated above water
        cdx = (x - self.city_center.x) / 96.0
        cdy = (y - self.city_center.y) / 72.0
        cd = math.sqrt(cdx * cdx + cdy * cdy)
        if cd < 1.15:
            return 0.0
        if d >= 1.0:
            return 0.0
        return max(0.0, min(1.0, (1.0 - d) / 0.30))

    def height_at(self, x: float, y: float) -> float:
        d_track, t, lat = self.spline.nearest_info(x, y)
        wo = self.spline.wall_offset
        # Wide depressed roadbed trench so 15m terrain triangle chords NEVER poke onto road/curbs/pit-lane!
        if d_track <= wo + 18.0:
            return -0.35
        ramp = max(0.0, min(1.0, (d_track - (wo + 18.0)) / 36.0))
        ramp_s = ramp * ramp * (3.0 - 2.0 * ramp)

        # Wide flat plaza around grandstands (lat=-42) and paddock complex (lat=+56)
        pad_mask = 1.0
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
            pad_mask = 1.0 - t_fade * lat_fade

        noise = self._fbm(x, y)
        hills = max(0.0, 5.2 + noise * 11.5) * ramp_s * pad_mask - 0.35 * (1.0 - pad_mask)

        # Inner infield gentle mound so the center isn't flat!
        dc = Vector((x - self.spline.center.x, y - self.spline.center.y)).length
        if dc < 175.0:
            infield_h = max(0.0, 1.0 - (dc / 175.0) ** 2) * (9.5 + noise * 5.0) * ramp_s
            hills = max(hills, infield_h)

        # Starsnatch Cliff dramatic flat-topped rocky escarpment
        cfx = (x - self.cliff_center.x) / 145.0
        cfy = (y - self.cliff_center.y) / 95.0
        cfd = math.sqrt(cfx * cfx + cfy * cfy)
        if cfd < 1.35:
            cf_t = max(0.0, min(1.0, (1.35 - cfd) / 0.55))
            cliff_h = (cf_t * cf_t * (3.0 - 2.0 * cf_t)) * (72.0 + noise * 12.0) * ramp_s
            hills = max(hills, cliff_h)

        # Cathedral island terrace flat platform at z = +11.5 m (iconic hilltop city)
        cdx = (x - self.city_center.x) / 108.0
        cdy = (y - self.city_center.y) / 80.0
        cd = math.sqrt(cdx * cdx + cdy * cdy)
        if cd < 1.18:
            isl_t = max(0.0, min(1.0, (1.18 - cd) / 0.28))
            isl_s = isl_t * isl_t * (3.0 - 2.0 * isl_t)
            return 11.5 * isl_s + hills * (1.0 - isl_s)

        # Depress Cider Lake basin smoothly
        lf = self.lake_factor(x, y)
        if lf > 0.0:
            return hills * (1.0 - lf) + (-3.2) * lf

        # Outer alpine mountain ring enclosing 360° horizon
        r_rel = dc - (self.spline.r_max + 95.0)
        if r_rel > 0.0:
            u = max(0.0, min(1.0, r_rel / 460.0))
            ang = math.atan2(y - self.spline.center.y, x - self.spline.center.x)
            ridge = 0.55 + 0.30 * math.sin(ang * 5.0 + 0.8) + 0.20 * math.cos(ang * 11.0 - 0.3)
            # Dragonspine dramatic peak to the south-east
            spine = max(0.0, math.cos(ang + 1.15)) ** 4 * 120.0
            mtn_h = (u ** 1.35) * (135.0 * ridge + spine)
            hills = max(hills, mtn_h)

        return hills


# ===========================================================================
# SHARED PBR MATERIAL LIBRARY (Poly Haven 512x512 embedded JPGs)
# ===========================================================================

def load_pbr_mat(
    name: str,
    folder: str,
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

    tex_dir = TEX_ROOT / folder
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


def make_solid_mat(name: str, color: tuple[float, float, float], roughness: float = 0.72, metallic: float = 0.0, emission: tuple[float, float, float] | None = None, emission_strength: float = 0.0, alpha: float = 1.0) -> bpy.types.Material:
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
# BATCHED BMESH BUILDER (1 mesh per material per layer => tiny draw calls!)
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

    def add_box(self, mat: bpy.types.Material, size: tuple[float, float, float], xf: Matrix, uv_scale: float = 0.25) -> None:
        bm = self.bm(mat)
        uv_layer = bm.loops.layers.uv.verify()
        tmp = bmesh.new()
        bmesh.ops.create_cube(tmp, size=1.0, matrix=xf @ Matrix.Diagonal((size[0], size[1], size[2], 1.0)))
        vmap = {v: bm.verts.new(v.co) for v in tmp.verts}
        for f in tmp.faces:
            nf = bm.faces.new([vmap[v] for v in f.verts])
            # Box-projected UVs in local size scale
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

    def add_cyl(self, mat: bpy.types.Material, r_bot: float, r_top: float, depth: float, segs: int, xf: Matrix, uv_scale: float = 0.25) -> None:
        bm = self.bm(mat)
        uv_layer = bm.loops.layers.uv.verify()
        tmp = bmesh.new()
        bmesh.ops.create_cone(tmp, cap_ends=True, cap_tris=False, segments=segs, radius1=r_bot, radius2=r_top, depth=depth, matrix=xf)
        vmap = {v: bm.verts.new(v.co) for v in tmp.verts}
        for f in tmp.faces:
            nf = bm.faces.new([vmap[v] for v in f.verts])
            for loop in nf.loops:
                co = loop.vert.co
                loop[uv_layer].uv = ((co.x + co.y) * uv_scale, co.z * uv_scale)
        tmp.free()

    def add_icosphere(self, mat: bpy.types.Material, radius: float, scale: tuple[float, float, float], xf: Matrix, subdiv: int = 1, crag: float = 0.18, flatten_bot: float = 0.0, rng: random.Random | None = None) -> None:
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
            v.co = xf @ p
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

    def finalize_and_export(self, out_path: Path) -> tuple[int, int]:
        objs: list[bpy.types.Object] = list(self.extra_objs)
        tris = 0
        for mat_name, bm in self.bms.items():
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
            mesh = bpy.data.meshes.new(f"{self.name}_{mat_name}")
            bm.to_mesh(mesh)
            bm.free()
            smooth = mat_name in ("MW_Terrain", "MW_Grass", "MW_Water", "MW_Sail", "MW_Bark")
            mesh.polygons.foreach_set("use_smooth", [smooth] * len(mesh.polygons))
            if mesh.color_attributes:
                mesh.color_attributes.active_color_index = 0
                mesh.color_attributes.render_color_index = 0
            mesh.update()
            obj = bpy.data.objects.new(f"{self.name}_{mat_name}", mesh)
            obj.data.materials.append(self.mats[mat_name])
            bpy.context.collection.objects.link(obj)
            objs.append(obj)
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


def _xf(pos: Vector, yaw: float = 0.0, scale: float = 1.0) -> Matrix:
    return Matrix.Translation(pos) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Scale(scale, 4)


# ===========================================================================
# ARCHITECTURAL & NATURE BUILDERS
# ===========================================================================

def build_terrain_and_water(core: LayerBatch, terrain: MondstadtTerrain, mats: dict[str, bpy.types.Material]) -> None:
    size = 1800.0
    n = 150
    half = size * 0.5
    cx, cy = terrain.spline.center.x, terrain.spline.center.y
    terrain_mat = bpy.data.materials.get("MW_Terrain")
    if terrain_mat is None:
        terrain_mat = mats["grass"].copy()
        terrain_mat.name = "MW_Terrain"
    bm_t = core.bm(terrain_mat)
    uv_t = bm_t.loops.layers.uv.verify()
    col_t = bm_t.loops.layers.float_color.get("Col")
    if col_t is None:
        col_t = bm_t.loops.layers.float_color.new("Col")

    grid_z = [[0.0] * (n + 1) for _ in range(n + 1)]
    grid_x = [[0.0] * (n + 1) for _ in range(n + 1)]
    grid_y = [[0.0] * (n + 1) for _ in range(n + 1)]
    for j in range(n + 1):
        y = cy - half + (j / n) * size
        for i in range(n + 1):
            x = cx - half + (i / n) * size
            grid_x[j][i] = x
            grid_y[j][i] = y
            grid_z[j][i] = terrain.height_at(x, y)

    cell = size / float(n)
    weights = [[(0.0, 0.0, 0.5)] * (n + 1) for _ in range(n + 1)]
    for j in range(n + 1):
        jm, jp = max(0, j - 1), min(n, j + 1)
        dy_span = float(jp - jm) * cell
        for i in range(n + 1):
            im, ip = max(0, i - 1), min(n, i + 1)
            dx_span = float(ip - im) * cell
            x, y = grid_x[j][i], grid_y[j][i]
            dzdx = (grid_z[j][ip] - grid_z[j][im]) / dx_span
            dzdy = (grid_z[jp][i] - grid_z[jm][i]) / dy_span
            slope = math.hypot(dzdx, dzdy)
            alt_bias = 0.16 * wk.smoothstep(85.0, 130.0, grid_z[j][i])
            r = wk.smoothstep(0.26, 0.58, slope + alt_bias + 0.08 * wk.fbm2(x * 0.02, y * 0.02))
            d_tr, _, _ = terrain.spline.nearest_info(x, y)
            g = 1.0 - wk.smoothstep(terrain.spline.wall_offset + 6.0, terrain.spline.wall_offset + 28.0, d_tr + 6.0 * wk.fbm2(x * 0.05, y * 0.05))
            b = max(0.0, min(1.0, 0.5 + 0.5 * wk.fbm2(x * 0.004, y * 0.004)))
            weights[j][i] = (r, g, b)

    vt = [[bm_t.verts.new((grid_x[j][i], grid_y[j][i], grid_z[j][i])) for i in range(n + 1)] for j in range(n + 1)]
    for j in range(n):
        for i in range(n):
            coords_ij = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
            f = bm_t.faces.new([vt[jj][ii] for ii, jj in coords_ij])
            for lp, (ii, jj) in zip(f.loops, coords_ij):
                lp[uv_t].uv = (lp.vert.co.x * 0.025, lp.vert.co.y * 0.025)
                r, g, b = weights[jj][ii]
                lp[col_t] = (r, g, b, 1.0)

    # Cider Lake water surface (masked grid so water never bleeds onto track/pit!)
    water_bm = core.bm(mats["water"])
    uv_w = water_bm.loops.layers.uv.verify()
    lx, ly = terrain.lake_center.x, terrain.lake_center.y
    w_rx, w_ry = terrain.lake_rx + 18.0, terrain.lake_ry + 18.0
    wx0, wy0, wx1, wy1 = lx - w_rx, ly - w_ry, lx + w_rx, ly + w_ry
    wn = 36
    dx_w, dy_w = (wx1 - wx0) / float(wn), (wy1 - wy0) / float(wn)
    wv: dict[tuple[int, int], bmesh.types.BMVert] = {}
    def get_wv(wi: int, wj: int) -> bmesh.types.BMVert:
        k = (wi, wj)
        if k not in wv:
            wv[k] = water_bm.verts.new((wx0 + wi * dx_w, wy0 + wj * dy_w, -0.02))
        return wv[k]
    for wj in range(wn):
        for wi in range(wn):
            mx, my = wx0 + (wi + 0.5) * dx_w, wy0 + (wj + 0.5) * dy_w
            if terrain.lake_factor(mx, my) <= 0.01:
                continue
            d_tr, _, _ = terrain.spline.nearest_info(mx, my)
            if d_tr <= terrain.spline.wall_offset + 18.0 or terrain.spline.is_on_pit_apron(mx, my, 12.0):
                continue
            wf = water_bm.faces.new((get_wv(wi, wj), get_wv(wi + 1, wj), get_wv(wi + 1, wj + 1), get_wv(wi, wj + 1)))
            for lp in wf.loops:
                lp[uv_w].uv = (lp.vert.co.x * 0.04, lp.vert.co.y * 0.04)
    return wk.TerrainGrid(cx, cy, size, n, grid_z)


def add_windmill(batch: LayerBatch, pos: Vector, yaw: float, scale: float, idx: int, mats: dict[str, bpy.types.Material]) -> None:
    xf = _xf(pos, yaw, scale)
    batch.add_cyl(mats["stone"], 4.5, 4.1, 2.0, 12, xf @ Matrix.Translation((0, 0, 0.8)), 0.25)
    batch.add_cyl(mats["stone"], 3.9, 2.4, 13.8, 12, xf @ Matrix.Translation((0, 0, 8.6)), 0.25)
    batch.add_box(mats["wood"], (1.7, 0.7, 2.9), xf @ Matrix.Translation((0, -3.75, 2.2)), 0.4)
    batch.add_cyl(mats["wood"], 3.4, 3.6, 0.5, 12, xf @ Matrix.Translation((0, 0, 10.6)), 0.3)
    for k in range(12):
        th = (k / 12.0) * math.tau
        batch.add_cyl(mats["wood"], 0.1, 0.1, 1.4, 6, xf @ Matrix.Translation((math.cos(th) * 3.3, math.sin(th) * 3.3, 11.45)))
    batch.add_cyl(mats["roof"], 3.25, 0.22, 5.2, 12, xf @ Matrix.Translation((0, 0, 17.6)), 0.28)

    # Separate animated 5-blade rotor hub named 'Blades_<idx>'
    hub = bpy.data.objects.new(f"Blades_{idx}", None)
    hub.matrix_world = xf @ Matrix.Translation((0.0, -3.15, 13.8))
    bpy.context.collection.objects.link(hub)
    batch.extra_objs.append(hub)

    bm_w = bmesh.new()
    bm_s = bmesh.new()
    uv_w = bm_w.loops.layers.uv.new("UVMap")
    uv_s = bm_s.loops.layers.uv.new("UVMap")

    def _box_into(bm, uvl, size, m):
        tmp = bmesh.new()
        bmesh.ops.create_cube(tmp, size=1.0, matrix=m @ Matrix.Diagonal((*size, 1.0)))
        vm = {v: bm.verts.new(v.co) for v in tmp.verts}
        for f in tmp.faces:
            nf = bm.faces.new([vm[v] for v in f.verts])
            for lp in nf.loops:
                lp[uvl].uv = (lp.vert.co.x * 0.35, lp.vert.co.z * 0.35)
        tmp.free()

    _box_into(bm_w, uv_w, (0.9, 1.3, 0.9), Matrix.Translation((0, -0.35, 0)))
    for bi in range(5):
        ang = (bi / 5.0) * math.tau
        rm = Matrix.Translation((0.0, -0.62, 0.0)) @ Matrix.Rotation(ang, 4, "Y")
        _box_into(bm_w, uv_w, (0.30, 0.24, 8.8), rm @ Matrix.Translation((0.0, 0.0, 4.4)))
        _box_into(bm_s, uv_s, (1.55, 0.08, 6.6), rm @ Matrix.Translation((0.86, -0.06, 5.1)))
        for ri in range(4):
            _box_into(bm_w, uv_w, (1.72, 0.14, 0.14), rm @ Matrix.Translation((0.86, 0.0, 2.5 + ri * 1.75)))

    for m_name, bm_x, mat_x in [(f"BladesWood_{idx}", bm_w, mats["wood"]), (f"BladesSail_{idx}", bm_s, mats["sail"])]:
        bmesh.ops.recalc_face_normals(bm_x, faces=bm_x.faces)
        me = bpy.data.meshes.new(m_name)
        bm_x.to_mesh(me)
        bm_x.free()
        ob = bpy.data.objects.new(m_name, me)
        ob.data.materials.append(mat_x)
        ob.parent = hub
        bpy.context.collection.objects.link(ob)
        batch.extra_objs.append(ob)


def add_wooden_grandstand(batch: LayerBatch, pos: Vector, yaw: float, length: float, mats: dict[str, bpy.types.Material]) -> None:
    xf = _xf(pos, yaw, 1.0)
    # Deep foundation skirt (-4.0m) so grandstands never float at edges
    batch.add_box(mats["stone"], (9.8, length + 0.6, 4.0), xf @ Matrix.Translation((-0.3, 0, -2.0)), 0.22)
    for tier in range(5):
        x = -float(tier) * 1.55 + 3.0
        h = 1.2 + float(tier) * 1.15
        batch.add_box(mats["concrete"], (1.65, length, h), xf @ Matrix.Translation((x, 0, h * 0.5)), 0.22)
    batch.add_box(mats["stone"], (0.6, length, 7.6), xf @ Matrix.Translation((-4.2, 0, 3.8)), 0.22)
    n_bays = max(2, int(length / 10.0))
    for bi in range(n_bays + 1):
        y = -length * 0.5 + (bi / n_bays) * length
        batch.add_cyl(mats["wood"], 0.24, 0.28, 8.6, 6, xf @ Matrix.Translation((-3.6, y, 4.3)))
        batch.add_cyl(mats["wood"], 0.20, 0.24, 7.8, 6, xf @ Matrix.Translation((3.6, y, 3.9)))
        batch.add_box(mats["wood"], (9.2, 0.32, 0.38), xf @ Matrix.Translation((0.0, y, 8.2)) @ Matrix.Rotation(-0.10, 4, "Y"))
    batch.add_box(mats["roof"], (10.4, length + 2.0, 0.45), xf @ Matrix.Translation((0.2, 0, 8.65)) @ Matrix.Rotation(-0.10, 4, "Y"), 0.25)


def add_pit_complex(batch: LayerBatch, spline: TrackSpline, mats: dict[str, bpy.types.Material]) -> None:
    # Full 2-story Paddock & Pit Complex at lat=+39.5m (cleanly behind Godot PitGarage_* at x=+24..+30m!)
    p0, fwd, right = spline.sample_at_t(0.992)
    yaw = math.atan2(fwd.y, fwd.x) - math.pi * 0.5
    pos = p0 + right * 39.5
    pos.z = 0.0
    xf = _xf(pos, yaw, 1.0)
    length = 82.0
    batch.add_box(mats["concrete"], (12.0, length + 0.6, 3.0), xf @ Matrix.Translation((0, 0, -1.5)), 0.18)
    # Lower garage hall + 9 recessed dark bay openings + concrete overhang
    batch.add_box(mats["concrete"], (11.5, length, 5.4), xf @ Matrix.Translation((0, 0, 2.7)), 0.18)
    for bi in range(9):
        by = -length * 0.44 + bi * (length * 0.88 / 8.0)
        batch.add_box(mats["slate"], (0.6, 5.8, 3.4), xf @ Matrix.Translation((-5.6, by, 1.7)), 0.2)
        batch.add_box(mats["teal"] if bi % 2 == 0 else mats["roof"], (0.4, 6.2, 0.55), xf @ Matrix.Translation((-5.75, by, 3.7)), 0.2)
    # Upper hospitality deck + glowing glass strip
    batch.add_box(mats["plaster"], (9.2, length * 0.92, 4.4), xf @ Matrix.Translation((0.8, 0, 7.6)), 0.2)
    batch.add_box(mats["window"], (0.4, length * 0.84, 2.2), xf @ Matrix.Translation((-3.85, 0, 7.7)))
    batch.add_box(mats["concrete"], (12.8, length + 2.0, 0.65), xf @ Matrix.Translation((-0.2, 0, 5.5)), 0.18)
    batch.add_box(mats["slate"], (11.0, length + 1.0, 0.55), xf @ Matrix.Translation((0.6, 0, 10.0)), 0.2)
    # Race Control glass tower
    batch.add_box(mats["concrete"], (6.8, 9.2, 14.5), xf @ Matrix.Translation((1.2, 26.0, 7.25)), 0.2)
    batch.add_box(mats["window"], (7.1, 9.4, 3.4), xf @ Matrix.Translation((1.2, 26.0, 13.0)))
    batch.add_box(mats["teal"], (7.8, 10.2, 0.65), xf @ Matrix.Translation((1.2, 26.0, 15.0)))
    # Timber Mondstadt barn safely behind pit entry (no overlap with garages!)
    batch.add_box(mats["wood"], (7.5, 9.0, 7.5), xf @ Matrix.Translation((4.0, -68.0, 2.25)), 0.28)
    batch.add_cyl(mats["roof"], 6.6, 0.35, 3.6, 4, xf @ Matrix.Translation((4.0, -68.0, 7.8)) @ Matrix.Rotation(math.pi * 0.25, 4, "Z"), 0.28)


def add_city_citadel(core: LayerBatch, terrain: MondstadtTerrain, mats: dict[str, bpy.types.Material]) -> None:
    cx, cy = terrain.city_center.x, terrain.city_center.y
    base_z = 11.5
    sc = 1.22
    # Elliptical medieval curtain wall + 8 conical-roofed towers
    n_seg = 12
    rx, ry = 88.0, 64.0
    for i in range(n_seg):
        a0 = (i / n_seg) * math.tau
        a1 = ((i + 1) / n_seg) * math.tau
        p0 = Vector((cx + math.cos(a0) * rx, cy + math.sin(a0) * ry, base_z))
        p1 = Vector((cx + math.cos(a1) * rx, cy + math.sin(a1) * ry, base_z))
        mid = (p0 + p1) * 0.5
        seg_len = (p1 - p0).length
        ang = math.atan2(p1.y - p0.y, p1.x - p0.x)
        core.add_box(mats["stone"], (seg_len + 2.5, 5.4, 15.5), _xf(mid + Vector((0, 0, 7.75)), ang), 0.14)
        # Battlement crenellations along wall top
        for ci in range(4):
            frac = -0.38 + ci * 0.25
            bpos = mid + (p1 - p0) * frac + Vector((0, 0, 16.4))
            core.add_box(mats["stone"], (2.8, 5.6, 2.0), _xf(bpos, ang), 0.18)
        if i % 2 == 0:
            core.add_cyl(mats["stone"], 6.6, 5.8, 25.5, 10, _xf(p0 + Vector((0, 0, 12.75))), 0.16)
            core.add_cyl(mats["roof"], 7.8, 0.35, 12.5, 10, _xf(p0 + Vector((0, 0, 31.7))), 0.22)
            core.add_icosphere(mats["gold"], 0.9, (1, 1, 1), _xf(p0 + Vector((0, 0, 38.2))), subdiv=1, crag=0.0)

    # Iconic stone arched causeway bridge connecting south shore to city gate
    br_start = Vector((cx, cy - ry - 92.0, 0.0))
    br_end = Vector((cx, cy - ry + 2.0, base_z))
    n_arches = 6
    for bi in range(n_arches):
        u0 = bi / n_arches
        u1 = (bi + 1) / n_arches
        um = (u0 + u1) * 0.5
        bp = br_start.lerp(br_end, um)
        seg_l = (br_end - br_start).length / n_arches
        # Deck
        core.add_box(mats["stone"], (9.6, seg_l + 0.8, 1.8), _xf(Vector((bp.x, bp.y, bp.z + 1.2)), 0.0), 0.16)
        # Parapet rails
        for sx in (-4.3, 4.3):
            core.add_box(mats["stone"], (0.9, seg_l + 0.6, 1.4), _xf(Vector((bp.x + sx, bp.y, bp.z + 2.7)), 0.0), 0.18)
        # Piers into Cider Lake
        pier_h = max(4.0, bp.z + 4.5)
        core.add_box(mats["stone"], (9.0, 3.2, pier_h), _xf(Vector((bp.x, bp.y, bp.z + 1.2 - pier_h * 0.5)), 0.0), 0.16)

    # 18 dense Mondstadt red-roofed town houses inside the walls
    rng = random.Random(1010)
    for hi in range(18):
        ang = (hi / 18.0) * math.tau + 0.2
        r_sc = rng.uniform(0.42, 0.78)
        hx = cx + math.cos(ang) * rx * r_sc
        hy = cy + math.sin(ang) * ry * r_sc
        hw = rng.uniform(10.5, 15.5)
        hd = rng.uniform(9.5, 13.5)
        hh = rng.uniform(14.0, 22.0)
        hyaw = rng.uniform(0.0, math.tau)
        hxf = _xf(Vector((hx, hy, base_z)), hyaw)
        core.add_box(mats["plaster"], (hw, hd, hh), hxf @ Matrix.Translation((0, 0, hh * 0.5)), 0.18)
        core.add_cyl(mats["roof"], max(hw, hd) * 0.74, 0.35, 8.2, 4, hxf @ Matrix.Translation((0, 0, hh + 4.1)) @ Matrix.Rotation(math.pi * 0.25, 4, "Z"), 0.22)

    # Grand Barbatos Cathedral rising high at citadel center (1.22x heroic scale)
    cxf = _xf(Vector((cx, cy, base_z)), 0.0, sc)
    core.add_box(mats["plaster"], (26.0, 42.0, 36.0), cxf @ Matrix.Translation((0, 6.0, 18.0)), 0.12)
    core.add_cyl(mats["slate"], 20.5, 0.4, 16.0, 4, cxf @ Matrix.Translation((0, 6.0, 44.0)) @ Matrix.Rotation(math.pi * 0.25, 4, "Z"), 0.16)
    core.add_cyl(mats["window"], 5.0, 5.0, 1.0, 14, cxf @ Matrix.Translation((0, -15.2, 27.0)) @ Matrix.Rotation(math.pi * 0.5, 4, "X"))
    for sx in (-11.2, 11.2):
        core.add_box(mats["stone"], (9.6, 9.6, 52.0), cxf @ Matrix.Translation((sx, -13.0, 26.0)), 0.12)
        core.add_cyl(mats["slate"], 4.6, 0.22, 36.0, 8, cxf @ Matrix.Translation((sx, -13.0, 70.0)), 0.16)
        core.add_icosphere(mats["gold"], 1.25, (1, 1, 1), cxf @ Matrix.Translation((sx, -13.0, 88.6)), subdiv=1, crag=0.0)
    core.add_cyl(mats["slate"], 5.6, 0.25, 46.0, 8, cxf @ Matrix.Translation((0, 10.0, 72.0)), 0.16)
    core.add_icosphere(mats["gold"], 1.6, (1, 1, 1), cxf @ Matrix.Translation((0, 10.0, 95.8)), subdiv=1, crag=0.0)


def _add_gable_roof(
    batch: LayerBatch,
    xf: Matrix,
    span_w: float,
    length_d: float,
    eave_z: float,
    ridge_h: float,
    mats: dict[str, bpy.types.Material],
) -> None:
    """Authentic pitched Tudor gable roof with overhanging eaves, ridge beam & timber rafters."""
    half_w = span_w * 0.5 + 0.85
    roof_d = length_d + 1.4
    slope_len = math.sqrt(half_w * half_w + ridge_h * ridge_h)
    slope_ang = math.atan2(ridge_h, half_w)

    # Left & right tiled roof slopes
    for side in (-1.0, 1.0):
        cx = side * half_w * 0.5
        cz = eave_z + ridge_h * 0.5 + 0.18
        rot = Matrix.Rotation(side * slope_ang, 4, "Y")
        batch.add_box(mats["roof"], (slope_len + 0.35, roof_d, 0.36), xf @ Matrix.Translation((cx, 0.0, cz)) @ rot, 0.26)
        # Exposed timber fascia / bargeboards at front and back eaves
        for ey in (-roof_d * 0.49, roof_d * 0.49):
            batch.add_box(mats["wood"], (slope_len + 0.42, 0.24, 0.46), xf @ Matrix.Translation((cx, ey, cz - 0.06)) @ rot, 0.32)

    # Ridge beam
    batch.add_box(mats["wood"], (0.48, roof_d + 0.35, 0.44), xf @ Matrix.Translation((0.0, 0.0, eave_z + ridge_h + 0.24)), 0.32)

    # Triangular plaster gable end walls + vertical center king-post
    for ey in (-length_d * 0.5, length_d * 0.5):
        n_steps = 4
        for si in range(n_steps):
            frac = (si + 0.5) / n_steps
            gw = span_w * (1.0 - frac * 0.92)
            gz = eave_z + ridge_h * frac
            sh = (ridge_h / n_steps) * 1.06
            batch.add_box(mats["plaster"], (gw, 0.42, sh), xf @ Matrix.Translation((0.0, ey, gz)), 0.24)
        # King post & tie beam
        batch.add_box(mats["wood"], (0.30, 0.56, ridge_h * 0.92), xf @ Matrix.Translation((0.0, ey, eave_z + ridge_h * 0.46)), 0.35)
        batch.add_box(mats["wood"], (span_w + 0.3, 0.56, 0.30), xf @ Matrix.Translation((0.0, ey, eave_z)), 0.35)


def add_cottage(batch: LayerBatch, pos: Vector, yaw: float, scale: float, mats: dict[str, bpy.types.Material], base_drop: float = 4.5) -> None:
    """Authentic Mondstadt Tudor half-timbered house with gable roof, deep stone plinth, beams, shutters & porch."""
    xf = _xf(pos, yaw, scale)
    w, d = 8.4, 6.8
    # Deep skirted stone plinth foundation reaching strictly below sloping terrain!
    drop_l = base_drop / max(0.25, scale)
    plinth_h = 2.2 + drop_l
    batch.add_box(mats["stone"], (w + 0.6, d + 0.6, plinth_h), xf @ Matrix.Translation((0, 0, 2.1 - plinth_h * 0.5)), 0.24)
    batch.add_box(mats["stone"], (w + 0.85, d + 0.85, 0.28), xf @ Matrix.Translation((0, 0, 2.15)), 0.26)
    # Main cream plaster body (slightly jettied upper story)
    batch.add_box(mats["plaster"], (w, d, 2.8), xf @ Matrix.Translation((0, 0, 3.6)), 0.22)
    batch.add_box(mats["plaster"], (w + 0.45, d + 0.35, 2.6), xf @ Matrix.Translation((0, 0, 6.2)), 0.22)

    # Dark oak Tudor timber frame: corner posts, belt beams, studs & diagonal braces
    for sx in (-w * 0.5, w * 0.5):
        for sy in (-d * 0.5, d * 0.5):
            batch.add_box(mats["wood"], (0.38, 0.38, 5.4), xf @ Matrix.Translation((sx * 1.02, sy * 1.02, 4.85)), 0.35)
    for bz in (2.35, 4.95, 7.42):
        batch.add_box(mats["wood"], (w + 0.72, d + 0.62, 0.28), xf @ Matrix.Translation((0, 0, bz)), 0.32)
    # Front/back vertical studs & upper diagonal braces
    for sy in (-d * 0.52, d * 0.52):
        for sx in (-2.0, 0.0, 2.0):
            batch.add_box(mats["wood"], (0.24, 0.22, 5.1), xf @ Matrix.Translation((sx, sy, 4.85)), 0.35)
        for sx, ang in [(-3.1, 0.62), (3.1, -0.62)]:
            batch.add_box(mats["wood"], (0.20, 0.20, 2.3), xf @ Matrix.Translation((sx, sy * 1.04, 6.2)) @ Matrix.Rotation(ang, 4, "Y"), 0.35)

    # Oak front door with stone step & small pitched wooden porch awning
    batch.add_box(mats["stone"], (2.2, 1.1, 0.35), xf @ Matrix.Translation((0.0, -d * 0.5 - 0.55, 0.22)), 0.28)
    batch.add_box(mats["wood"], (1.35, 0.30, 2.45), xf @ Matrix.Translation((0.0, -d * 0.5 - 0.10, 1.48)), 0.32)
    batch.add_box(mats["roof"], (2.4, 1.35, 0.22), xf @ Matrix.Translation((0.0, -d * 0.5 - 0.68, 3.05)) @ Matrix.Rotation(0.32, 4, "X"), 0.3)
    for sx in (-0.98, 0.98):
        batch.add_box(mats["wood"], (0.18, 0.18, 2.65), xf @ Matrix.Translation((sx, -d * 0.5 - 1.15, 1.55)), 0.35)

    # Recessed glowing windows with timber mullions & dark teal/slate shutters
    for wy_side in (-1.0, 1.0):
        wy = wy_side * (d * 0.5 + 0.18)
        for wx in (-2.55, 2.55):
            for wz in (3.75, 6.22):
                if wz < 4.5 and wy_side < 0.0 and abs(wx) < 1.2:
                    continue
                batch.add_box(mats["wood"], (1.32, 0.24, 1.38), xf @ Matrix.Translation((wx, wy, wz)), 0.35)
                batch.add_box(mats["window"], (1.02, 0.28, 1.08), xf @ Matrix.Translation((wx, wy, wz)))
                batch.add_box(mats["wood"], (0.09, 0.34, 1.14), xf @ Matrix.Translation((wx, wy, wz)))
                batch.add_box(mats["wood"], (1.08, 0.34, 0.09), xf @ Matrix.Translation((wx, wy, wz)))
                # Shutters flanking each window
                for sh_s in (-0.82, 0.82):
                    batch.add_box(mats["teal"] if wy_side < 0 else mats["slate"], (0.36, 0.14, 1.28), xf @ Matrix.Translation((wx + sh_s, wy + wy_side * 0.04, wz)), 0.4)

    # True pitched gable roof
    _add_gable_roof(batch, xf, w + 0.45, d + 0.35, 7.50, 3.65, mats)

    # Stepped stone chimney with cap
    batch.add_box(mats["stone"], (1.35, 1.35, 5.2), xf @ Matrix.Translation((2.85, 1.35, 9.6)), 0.26)
    batch.add_box(mats["stone"], (1.72, 1.72, 0.42), xf @ Matrix.Translation((2.85, 1.35, 12.2)), 0.26)


def add_winery_manor(batch: LayerBatch, pos: Vector, yaw: float, scale: float, mats: dict[str, bpy.types.Material], base_drop: float = 5.5) -> None:
    """Larger Dawn-Winery-inspired Mondstadt estate manor anchoring village clusters."""
    xf = _xf(pos, yaw, scale)
    # Main grand wing + perpendicular cross-wing
    add_cottage(batch, pos, yaw, scale * 1.48, mats, base_drop=base_drop)
    side_pos = xf @ Vector((8.6, 1.2, 0.0))
    add_cottage(batch, side_pos, yaw + math.pi * 0.5, scale * 1.12, mats, base_drop=base_drop)
    # Stone courtyard garden wall corner & wooden wine trellis beam
    batch.add_box(mats["stone"], (10.5, 0.85, 1.45), xf @ Matrix.Translation((-3.5, -7.8, 0.65)), 0.26)
    batch.add_box(mats["stone"], (0.85, 6.2, 1.45), xf @ Matrix.Translation((-8.4, -4.8, 0.65)), 0.26)


def add_sailboat(batch: LayerBatch, pos: Vector, yaw: float, mats: dict[str, bpy.types.Material]) -> None:
    xf = _xf(pos, yaw, 1.0)
    batch.add_box(mats["wood"], (2.2, 6.4, 1.0), xf @ Matrix.Translation((0, 0, 0.4)), 0.3)
    batch.add_cyl(mats["wood"], 0.12, 0.08, 6.8, 6, xf @ Matrix.Translation((0, 0, 3.8)))
    batch.add_box(mats["sail"], (0.14, 3.8, 5.0), xf @ Matrix.Translation((0.2, -0.6, 4.1)) @ Matrix.Rotation(0.15, 4, "Z"), 0.25)


def build_scatter_table(
    spline: TrackSpline,
    terrain: MondstadtTerrain,
    building_footprints: list[tuple[float, float, float]],
    cottage_spots: list[tuple[float, float, float]],
    rng: random.Random,
) -> dict[str, list[list[float]]]:
    """Generate clustered, clearance-checked Godot-coord transforms for CC0 Poly Haven MultiMesh scatter."""
    scatter: dict[str, list[list[float]]] = {
        "pine_tree_01": [],
        "fir_tree_01": [],
        "island_tree_01": [],
        "tree_small_02": [],
        "shrub_sorrel_01": [],
        "boulder_01": [],
        "fern_02": [],
        "dandelion_01": [],
        "wine_barrel_01": [],
    }

    def to_entry(bx: float, by: float, bz: float, yaw: float, sc: float, sink: float = 0.08) -> list[float]:
        # Blender (bx, by, bz) -> Godot (bx, bz, -by)
        return [round(bx, 2), round(bz - sink, 2), round(-by, 2), round(yaw, 3), round(sc, 3)]

    def is_clear(bx: float, by: float, min_track_extra: float, pit_margin: float = 14.0, bldg_pad: float = 0.0) -> bool:
        d, _, _ = spline.nearest_info(bx, by)
        if d < spline.wall_offset + min_track_extra:
            return False
        if spline.is_on_pit_apron(bx, by, margin=pit_margin):
            return False
        if terrain.lake_factor(bx, by) > 0.0:
            return False
        if math.hypot(bx - terrain.city_center.x, by - terrain.city_center.y) < 118.0:
            return False
        for fx, fy, fr in building_footprints:
            if math.hypot(bx - fx, by - fy) < (fr + bldg_pad):
                return False
        return True

    # 1. Forest groves (clustered around 18 scenic grove centers + scattered valley fillers)
    tree_species = ["pine_tree_01", "fir_tree_01", "island_tree_01", "tree_small_02"]
    tree_targets = {
        "pine_tree_01": 180,
        "fir_tree_01": 160,
        "island_tree_01": 130,
        "tree_small_02": 150,
    }
    grove_centers: list[tuple[float, float, float]] = []
    for _ in range(18):
        ang = rng.uniform(0.0, math.tau)
        rad = rng.uniform(110.0, 560.0)
        grove_centers.append((spline.center.x + math.cos(ang) * rad, spline.center.y + math.sin(ang) * rad, rng.uniform(45.0, 105.0)))

    for sp in tree_species:
        target = tree_targets[sp]
        att = 0
        while len(scatter[sp]) < target and att < target * 14:
            att += 1
            if rng.random() < 0.65:
                gx, gy, gr = rng.choice(grove_centers)
                a = rng.uniform(0.0, math.tau)
                r = rng.uniform(0.0, gr)
                tx = gx + math.cos(a) * r
                ty = gy + math.sin(a) * r
            else:
                ang = rng.uniform(0.0, math.tau)
                rad = rng.uniform(35.0, 680.0)
                tx = spline.center.x + math.cos(ang) * rad
                ty = spline.center.y + math.sin(ang) * rad
            if not is_clear(tx, ty, min_track_extra=8.0, pit_margin=18.0, bldg_pad=2.5):
                continue
            tz = terrain.height_at(tx, ty)
            if tz > 66.0 or tz < -0.15:
                continue
            sc = rng.uniform(0.88, 1.48) if sp in ("pine_tree_01", "fir_tree_01") else rng.uniform(0.82, 1.38)
            scatter[sp].append(to_entry(tx, ty, tz, rng.uniform(0.0, math.tau), sc, sink=0.22))

    # 2. Roadside & hillside boulders (natural rocky outcrops & Cider Lake shore stones)
    att = 0
    while len(scatter["boulder_01"]) < 95 and att < 1400:
        att += 1
        if rng.random() < 0.30:
            # Lakeside shore rocks
            sa = rng.uniform(0.0, math.tau)
            rx = terrain.lake_center.x + math.cos(sa) * (terrain.lake_rx + rng.uniform(2.0, 24.0))
            ry = terrain.lake_center.y + math.sin(sa) * (terrain.lake_ry + rng.uniform(2.0, 22.0))
        else:
            t = rng.uniform(0.0, 1.0)
            side = rng.choice([-1.0, 1.0])
            p, _, right = spline.sample_at_t(t)
            bp = p + right * (side * rng.uniform(spline.wall_offset + 5.5, spline.wall_offset + 88.0))
            rx, ry = bp.x, bp.y
        if not is_clear(rx, ry, min_track_extra=5.0, pit_margin=14.0, bldg_pad=0.5):
            continue
        rz = terrain.height_at(rx, ry)
        if rz > 58.0:
            continue
        scatter["boulder_01"].append(to_entry(rx, ry, rz, rng.uniform(0.0, math.tau), rng.uniform(0.75, 2.2), sink=0.35))

    # 3. Shrubs, ferns & dandelion meadow clusters hugging the trackside hills
    for sp, target, min_lat, max_lat, sc_range, sink in [
        ("shrub_sorrel_01", 180, 4.0, 64.0, (0.78, 1.45), 0.10),
        ("fern_02", 160, 3.2, 46.0, (0.85, 1.55), 0.06),
        ("dandelion_01", 180, 2.8, 34.0, (0.85, 1.45), 0.04),
    ]:
        att = 0
        while len(scatter[sp]) < target and att < target * 12:
            att += 1
            t = rng.uniform(0.0, 1.0)
            side = rng.choice([-1.0, 1.0])
            p, _, right = spline.sample_at_t(t)
            fp = p + right * (side * rng.uniform(spline.wall_offset + min_lat, spline.wall_offset + max_lat))
            if not is_clear(fp.x, fp.y, min_track_extra=min_lat - 0.3, pit_margin=10.0, bldg_pad=0.0):
                continue
            fz = terrain.height_at(fp.x, fp.y)
            if fz > 38.0 or fz < -0.15:
                continue
            scatter[sp].append(to_entry(fp.x, fp.y, fz, rng.uniform(0.0, math.tau), rng.uniform(*sc_range), sink=sink))

    # 4. Wine barrel clusters right beside Tudor cottages & winery manors!
    for cx, cy, rad in cottage_spots:
        n_barrels = rng.randint(2, 3)
        for _ in range(n_barrels):
            if len(scatter["wine_barrel_01"]) >= 48:
                break
            ang = rng.uniform(0.0, math.tau)
            bx = cx + math.cos(ang) * rng.uniform(rad * 0.85, rad * 1.15)
            by = cy + math.sin(ang) * rng.uniform(rad * 0.85, rad * 1.15)
            d, _, _ = spline.nearest_info(bx, by)
            if d < spline.wall_offset + 5.0 or terrain.lake_factor(bx, by) > 0.0:
                continue
            bz = terrain.height_at(bx, by)
            scatter["wine_barrel_01"].append(to_entry(bx, by, bz, rng.uniform(0.0, math.tau), rng.uniform(0.95, 1.15), sink=0.04))

    # Deterministically shuffle each species so Low/Medium thinning stays evenly spread around the circuit
    for sp in scatter:
        rng.shuffle(scatter[sp])

    return scatter


# ===========================================================================
# SCENE ASSEMBLY & EXPORT
# ===========================================================================

def main() -> None:
    args = parse_args()
    out_dir = Path(args.out_dir)
    out_dir.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)

    spline = TrackSpline(TRACK_JSON)
    terrain = MondstadtTerrain(spline)
    rng = random.Random(20261227)

    mats = {
        "grass": load_pbr_mat("MW_Grass", "meadow_grass", tint=(0.58, 0.92, 0.42), roughness_fallback=0.92, normal_strength=0.95),
        "cliff": load_pbr_mat("MW_Cliff", "cliff_rock", tint=(0.86, 0.86, 0.90), roughness_fallback=0.94, normal_strength=1.25),
        "stone": load_pbr_mat("MW_Stone", "stone_wall", tint=(0.98, 0.96, 0.90), roughness_fallback=0.88, normal_strength=1.0),
        "roof": load_pbr_mat("MW_Roof", "roof_tiles", tint=(0.96, 0.50, 0.42), roughness_fallback=0.72, normal_strength=0.95),
        "wood": load_pbr_mat("MW_Wood", "wood_planks", tint=(0.82, 0.64, 0.46), roughness_fallback=0.84, normal_strength=0.95),
        "plaster": load_pbr_mat("MW_Plaster", "plaster", tint=(0.98, 0.95, 0.88), roughness_fallback=0.82, normal_strength=0.6),
        "sail": load_pbr_mat("MW_Sail", "fabric_sail", tint=(0.98, 0.95, 0.86), roughness_fallback=0.80, normal_strength=0.5),
        "concrete": load_pbr_mat("MW_Concrete", "concrete_pit", tint=(0.88, 0.90, 0.92), roughness_fallback=0.82, normal_strength=0.7),
        "water": make_solid_mat("MW_Water", (0.12, 0.54, 0.84), roughness=0.12, metallic=0.30),
        "slate": make_solid_mat("MW_Slate", (0.22, 0.28, 0.38), roughness=0.58),
        "teal": make_solid_mat("MW_Teal", (0.08, 0.68, 0.62), roughness=0.50),
        "gold": make_solid_mat("MW_Gold", (0.94, 0.74, 0.28), roughness=0.28, metallic=0.78),
        "window": make_solid_mat("MW_Window", (1.0, 0.88, 0.54), roughness=0.25, emission=(1.0, 0.84, 0.42), emission_strength=1.4),
        "bark": make_solid_mat("MW_Bark", (0.30, 0.20, 0.12), roughness=0.92),
        "foliage": make_solid_mat("MW_Foliage", (0.16, 0.48, 0.16), roughness=0.84),
        "pine": make_solid_mat("MW_Pine", (0.10, 0.32, 0.17), roughness=0.86),
        "flower_y": make_solid_mat("MW_FlowerY", (0.98, 0.86, 0.24), roughness=0.78),
        "flower_w": make_solid_mat("MW_FlowerW", (0.96, 0.96, 0.92), roughness=0.78),
        "flag_r": make_solid_mat("MW_FlagR", (0.86, 0.24, 0.22), roughness=0.68),
    }

    core = LayerBatch("mondstadt_core")
    mid = LayerBatch("mondstadt_mid")
    detail = LayerBatch("mondstadt_detail")

    # 1. CORE: terrain + Cider Lake + Starsnatch Cliff + Cathedral City + Pit Complex + Grandstands + 4 Hero Windmills
    print("Building CORE terrain, lake, cliffs, cathedral citadel, pit complex & hero windmills...")
    tgrid = build_terrain_and_water(core, terrain, mats)
    add_city_citadel(core, terrain, mats)
    add_pit_complex(core, spline, mats)

    # Signature wooden-roofed Mondstadt grandstands flanking start straight & Turn 1
    for gt, side, glen in [(0.015, -1.0, 68.0), (0.075, -1.0, 44.0), (0.90, -1.0, 40.0)]:
        p, fwd, right = spline.sample_at_t(gt)
        gp = p + right * (side * (spline.wall_offset + 14.5))
        gp.z = max(0.0, terrain.height_at(gp.x, gp.y)) if gt not in (0.015,) else 0.0
        yaw = math.atan2(fwd.y, fwd.x) - math.pi * 0.5 + (math.pi if side > 0 else 0.0)
        add_wooden_grandstand(core, gp, yaw, glen, mats)

    # 4 Hero 5-sail windmills on prominent hillside vistas
    wm_idx = 0
    for wt, side, lat in [(0.11, -1.0, 42.0), (0.31, -1.0, 46.0), (0.58, 1.0, 44.0), (0.82, -1.0, 42.0)]:
        p, fwd, right = spline.sample_at_t(wt)
        wp = p + right * (side * lat)
        wp.z = terrain.height_at(wp.x, wp.y)
        yaw = math.atan2(fwd.y, fwd.x) + (0.0 if side < 0 else math.pi)
        add_windmill(core, wp, yaw, rng.uniform(1.05, 1.25), wm_idx, mats)
        wm_idx += 1

    # 2. MID: secondary windmills, continuous stone walls, side tents/flags, cottages, dense forests
    print("Building MID walls, cottages, banners & 260+ hillside trees...")
    for wt, side, lat in [(0.22, 1.0, 74.0), (0.44, -1.0, 68.0), (0.69, -1.0, 66.0), (0.93, -1.0, 58.0)]:
        p, fwd, right = spline.sample_at_t(wt)
        wp = p + right * (side * lat)
        if terrain.lake_factor(wp.x, wp.y) > 0.05:
            continue
        wp.z = terrain.height_at(wp.x, wp.y)
        add_windmill(mid, wp, rng.uniform(0.0, math.tau), rng.uniform(0.85, 1.05), wm_idx, mats)
        wm_idx += 1

    # Continuous low stone meadow walls snaking beside both sides of the circuit (never inside lake!)
    n_walls = 96
    for wi in range(n_walls):
        t = (wi / n_walls)
        p, fwd, right = spline.sample_at_t(t)
        for side in (-1.0, 1.0):
            if side > 0.0 and wi % 2 == 1:
                continue
            wp = p + right * (side * (spline.wall_offset + 6.5))
            if spline.is_on_pit_apron(wp.x, wp.y, margin=12.0) or terrain.lake_factor(wp.x, wp.y) > 0.0:
                continue
            wp.z = max(-0.05, terrain.height_at(wp.x, wp.y))
            yaw = math.atan2(fwd.y, fwd.x)
            mid.add_box(mats["stone"], (15.5, 1.1, 1.65), _xf(wp + Vector((0, 0, 0.72)), yaw), 0.28)
            mid.add_box(mats["stone"], (1.5, 1.5, 2.2), _xf(wp + fwd * 7.8 + Vector((0, 0, 1.0)), yaw), 0.28)

    # 64 tall Anemo festival pennant flags around the circuit (strictly on dry land!)
    flag_mats = [mats["teal"], mats["gold"], mats["flag_r"]]
    for fi in range(64):
        t = (fi / 64.0)
        side = -1.0 if (fi % 2 == 0) else 1.0
        p, fwd, right = spline.sample_at_t(t)
        fp = p + right * (side * (spline.wall_offset + 3.8))
        if spline.is_on_pit_apron(fp.x, fp.y, margin=6.0) or terrain.lake_factor(fp.x, fp.y) > 0.0:
            continue
        fp.z = max(0.0, terrain.height_at(fp.x, fp.y))
        yaw = math.atan2(fwd.y, fwd.x)
        mid.add_cyl(mats["wood"], 0.08, 0.06, 6.8, 5, _xf(fp + Vector((0, 0, 3.4))))
        mid.add_box(flag_mats[fi % 3], (0.12, 1.3, 2.4), _xf(fp + Vector((0, 0, 5.6)) + right * (side * 0.65), yaw))

    # 16 Tudor half-timbered houses & 2 winery manors grouped into 5 hillside village clusters
    print("Building MID Tudor villages, walls, banners & secondary windmills...")
    building_footprints: list[tuple[float, float, float]] = []
    # Track windmill positions so scatter trees never clip blades
    for wt, side, lat in [(0.11, -1.0, 42.0), (0.31, -1.0, 46.0), (0.58, 1.0, 44.0), (0.82, -1.0, 42.0),
                          (0.22, 1.0, 74.0), (0.44, -1.0, 68.0), (0.69, -1.0, 66.0), (0.93, -1.0, 58.0)]:
        p, _, right = spline.sample_at_t(wt)
        wp = p + right * (side * lat)
        building_footprints.append((wp.x, wp.y, 18.0))

    # 5 curated village cluster anchors around the circuit
    village_anchors = [
        (0.16, -1.0, 54.0, 4, True),   # Springvale-style winery cluster near start/Turn 1
        (0.36, -1.0, 62.0, 4, False),
        (0.52, 1.0, 64.0, 4, True),    # Infield/east ridge estate
        (0.73, -1.0, 58.0, 4, False),
        (0.86, -1.0, 68.0, 3, False),
    ]
    cottage_spots: list[tuple[float, float, float]] = []
    for vt, vside, vlat, count, has_manor in village_anchors:
        p, fwd, right = spline.sample_at_t(vt)
        anchor = p + right * (vside * vlat)
        face_yaw = math.atan2(-vside * right.y, -vside * right.x) - math.pi * 0.5
        if has_manor and not spline.is_on_pit_apron(anchor.x, anchor.y, 26.0) and terrain.lake_factor(anchor.x, anchor.y) <= 0.01:
            az = tgrid.mesh_z(anchor.x, anchor.y)
            drop_m = max(4.5, az - tgrid.min_z(anchor.x, anchor.y, 14.0) + 5.0)
            if az < 40.0:
                add_winery_manor(mid, Vector((anchor.x, anchor.y, az)), face_yaw, 1.0, mats, base_drop=drop_m)
                building_footprints.append((anchor.x, anchor.y, 18.0))
                cottage_spots.append((anchor.x, anchor.y, 11.5))
        for hi in range(count):
            ang = (hi / max(1, count)) * math.tau + rng.uniform(-0.35, 0.35)
            rad = rng.uniform(20.0, 44.0) if has_manor else rng.uniform(8.0, 34.0)
            cx = anchor.x + math.cos(ang) * rad
            cy = anchor.y + math.sin(ang) * rad
            d, _, _ = spline.nearest_info(cx, cy)
            if d < spline.wall_offset + 22.0 or spline.is_on_pit_apron(cx, cy, 24.0):
                continue
            if terrain.lake_factor(cx, cy) > 0.01:
                continue
            if any(math.hypot(cx - bx, cy - by) < 16.5 for bx, by, _ in building_footprints):
                continue
            cz = tgrid.mesh_z(cx, cy)
            if cz > 42.0:
                continue
            drop_c = max(4.0, cz - tgrid.min_z(cx, cy, 10.0) + 4.5)
            hyaw = face_yaw + rng.uniform(-0.55, 0.55)
            sc_h = rng.uniform(0.95, 1.25)
            add_cottage(mid, Vector((cx, cy, cz)), hyaw, sc_h, mats, base_drop=drop_c)
            building_footprints.append((cx, cy, 12.5))
            cottage_spots.append((cx, cy, 8.2))

    # Small lakeside sailboats & wooden dock on Cider Lake (detail layer)
    print("Building DETAIL sailboats & exporting Poly Haven CC0 scatter table...")
    for si in range(5):
        sa = -0.9 + si * 0.48
        sp = Vector((terrain.lake_center.x + math.cos(sa) * 145.0, terrain.lake_center.y + math.sin(sa) * 78.0, 0.0))
        if terrain.lake_factor(sp.x, sp.y) > 0.2:
            add_sailboat(detail, sp, sa + 1.2, mats)

    # Export GPU-instanced CC0 Poly Haven nature & prop scatter table (clustered Tier A)
    scatter_specs = [
        ("pine_tree_01",    280, "forest", dict(mask_scale=0.0056, mask_thr=0.42, min_ext=9.0, max_h=64.0, sc_r=(0.92, 1.48), sink=0.42, min_spacing=5.5)),
        ("fir_tree_01",     220, "forest", dict(mask_scale=0.0058, mask_thr=0.46, min_ext=9.0, max_h=64.0, sc_r=(0.90, 1.42), sink=0.42, min_spacing=5.5)),
        ("island_tree_01",  200, "grove",  dict(groups=(4, 8), radius=22.0, min_ext=8.5, max_h=56.0, sc_r=(0.90, 1.42), sink=0.38, min_spacing=5.2)),
        ("tree_small_02",   220, "trackside", dict(band=(10.5, 62.0), min_ext=8.5, max_h=54.0, sc_r=(0.88, 1.38), sink=0.36, min_spacing=5.0)),
        ("boulder_01",      120, "grove",  dict(groups=(2, 5), radius=10.0, slope_bias=0.8, min_ext=6.5, max_h=68.0, sc_r=(0.85, 2.25), sink=0.48, min_spacing=3.5)),
        ("shrub_sorrel_01", 200, "trackside", dict(band=(5.5, 42.0), min_ext=5.5, max_h=44.0, sc_r=(0.85, 1.45), sink=0.16, min_spacing=2.2)),
        ("fern_02",         160, "trackside", dict(band=(5.0, 36.0), min_ext=5.0, max_h=34.0, sc_r=(0.88, 1.50), sink=0.14, min_spacing=1.8)),
        ("dandelion_01",    140, "trackside", dict(band=(4.8, 30.0), min_ext=4.8, max_h=32.0, sc_r=(0.85, 1.35), sink=0.08, min_spacing=1.5)),
        ("grass_clump_01",  600, "trackside", dict(band=(4.6, 52.0), min_ext=4.6, max_h=40.0, sc_r=(0.95, 1.65), sink=0.06, min_spacing=1.2)),
        ("wine_barrel_01",   56, "trackside", dict(band=(5.5, 28.0), min_ext=5.5, max_h=28.0, sc_r=(0.95, 1.15), sink=0.08, min_spacing=1.8)),
    ]
    scatter = wk.scatter_species(spline, tgrid, terrain.height_at, scatter_specs, rng, exclude=terrain.lake_factor, bldg_fps=building_footprints)
    total_inst = wk.export_scatter("mondstadt", scatter, rng)

    # Export all 3 layers!
    for batch, fname in [
        (core, "mondstadt_core.glb"),
        (mid, "mondstadt_mid.glb"),
        (detail, "mondstadt_detail.glb"),
    ]:
        out_p = out_dir / fname
        tris, n_objs = batch.finalize_and_export(out_p)
        print(f"  [EXPORT] {fname}: {tris} tris, {n_objs} mesh objects, {out_p.stat().st_size / 1024.0:.1f} KB")

    # Optional 4-angle EEVEE visual audit (with temporary dark road ribbon)
    if args.preview_dir:
        render_previews(spline, terrain, Path(args.preview_dir))


def render_previews(spline: TrackSpline, terrain: MondstadtTerrain, preview_dir: Path) -> None:
    preview_dir.mkdir(parents=True, exist_ok=True)
    # Temporary dark road ribbon for exact visual framing check
    bm = bmesh.new()
    hw = spline.track_width * 0.5
    ns = len(spline.samples)
    verts_l = [bm.verts.new(spline.samples[i] - spline.rights[i] * hw + Vector((0, 0, 0.05))) for i in range(ns)]
    verts_r = [bm.verts.new(spline.samples[i] + spline.rights[i] * hw + Vector((0, 0, 0.05))) for i in range(ns)]
    for i in range(ns):
        in_ = (i + 1) % ns
        bm.faces.new((verts_l[i], verts_r[i], verts_r[in_], verts_l[in_]))
    me = bpy.data.meshes.new("_PreviewRoad")
    bm.to_mesh(me)
    bm.free()
    road_obj = bpy.data.objects.new("_PreviewRoad", me)
    road_obj.data.materials.append(make_solid_mat("_RoadMat", (0.12, 0.13, 0.16), roughness=0.78))
    bpy.context.collection.objects.link(road_obj)

    # Daylight world + sun
    sun_d = bpy.data.lights.new("SunKey", type="SUN")
    sun_d.energy = 3.2
    sun_d.color = (1.0, 0.96, 0.88)
    sun_o = bpy.data.objects.new("SunKey", sun_d)
    sun_o.rotation_euler = Euler((math.radians(48), math.radians(15), math.radians(35)), "XYZ")
    bpy.context.collection.objects.link(sun_o)

    world = bpy.data.worlds.new("DayWorld")
    if not world.node_tree:
        world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs["Color"].default_value = (0.48, 0.72, 0.96, 1.0)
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
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.render.image_settings.file_format = "PNG"

    p0, f0, _r0 = spline.sample_at_t(0.985)
    p1, f1, _r1 = spline.sample_at_t(0.09)
    p2, f2, _r2 = spline.sample_at_t(0.24)
    shots = [
        ("mondstadt_cam_start.png", p0 + Vector((0, 0, 3.8)), p0 + f0 * 80.0 + Vector((0, 0, 6.0))),
        ("mondstadt_cam_turn1.png", p1 + Vector((0, 0, 4.2)), p1 + f1 * 90.0 + Vector((0, 0, 8.0))),
        ("mondstadt_cam_midlap.png", p2 + Vector((0, 0, 5.0)), terrain.city_center.to_3d() + Vector((0, 0, 18.0))),
        ("mondstadt_cam_aerial.png", Vector((spline.center.x - 180.0, spline.center.y - 460.0, 210.0)), Vector((spline.center.x, spline.center.y + 180.0, 12.0))),
    ]
    for fname, loc, look in shots:
        cam_o.location = loc
        cam_o.rotation_euler = (look - loc).to_track_quat("-Z", "Y").to_euler()
        scene.render.filepath = str(preview_dir / fname)
        bpy.ops.render.render(write_still=True)
        print(f"  [RENDER] {preview_dir / fname}")


if __name__ == "__main__":
    main()
