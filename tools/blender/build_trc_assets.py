"""Headless Blender 5.2 procedural 3D asset builder for Teyvat Racing Club.

Generates optimized glTF (.glb) assets directly into game/assets/3d/:
  - cars/f1_car.glb  (sculptural F1 car with livery material slots, steering pivots, DRS_Flap, tire_ring, brake_light)
  - props/*.glb      (environment MultiMesh props matching TrackEnvironmentBuilder._get_mesh keys)

Usage:
  blender -b -P tools/blender/build_trc_assets.py -- --out-dir game/assets/3d --render-preview /tmp/trc_f1_preview.png
"""

import argparse
import math
import os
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
    parser = argparse.ArgumentParser(description="Build Teyvat Racing Club 3D .glb assets")
    parser.add_argument("--out-dir", type=str, default="game/assets/3d")
    parser.add_argument("--render-preview", type=str, default="")
    parser.add_argument("--only", type=str, choices=["all", "car", "props"], default="all")
    return parser.parse_args(argv)


def clear_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)


def make_pbr_mat(
    name: str,
    color: tuple,
    metallic: float = 0.0,
    roughness: float = 0.4,
    coat: float = 0.0,
    emission: tuple = None,
    emission_strength: float = 0.0,
) -> bpy.types.Material:
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    mat.diffuse_color = (*color, 1.0)
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf is not None:
        bsdf.inputs["Base Color"].default_value = (*color, 1.0)
        bsdf.inputs["Metallic"].default_value = metallic
        bsdf.inputs["Roughness"].default_value = roughness
        if "Coat Weight" in bsdf.inputs:
            bsdf.inputs["Coat Weight"].default_value = coat
        if emission is not None and "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
            bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat


def set_smooth(obj: bpy.types.Object) -> None:
    if obj.type != "MESH" or obj.data is None:
        return
    mesh = obj.data
    mesh.polygons.foreach_set("use_smooth", [True] * len(mesh.polygons))
    mesh.update()


def assign_mat(obj: bpy.types.Object, mat: bpy.types.Material) -> None:
    if len(obj.data.materials) == 0:
        obj.data.materials.append(mat)
    else:
        obj.data.materials[0] = mat


def apply_subsurf(obj: bpy.types.Object, levels: int = 1) -> None:
    mod = obj.modifiers.new(name="Subsurf", type="SUBSURF")
    mod.levels = levels
    mod.render_levels = levels
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)


def apply_bevel(obj: bpy.types.Object, width: float = 0.012, segments: int = 2) -> None:
    mod = obj.modifiers.new(name="Bevel", type="BEVEL")
    mod.width = width
    mod.segments = segments
    mod.limit_method = "ANGLE"
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)


def build_loft_obj(name: str, stations: list, segs: int, mat: bpy.types.Material, subsurf: int = 0) -> bpy.types.Object:
    """Create a closed smooth loft mesh along Blender Y axis (nose = +Y)."""
    bm = bmesh.new()
    rings = []
    for st in stations:
        y = st["y"]
        cx = st.get("cx", 0.0)
        cz = st["cz"]
        rx = st["rx"]
        rz_top = st["rz_top"]
        rz_bot = st["rz_bot"]
        squareness = st.get("sq", 1.0)
        ring = []
        for k in range(segs):
            th = (k / segs) * math.tau
            sx = math.sin(th)
            sz = math.cos(th)
            if squareness != 1.0:
                sx = math.copysign(abs(sx) ** squareness, sx)
                sz = math.copysign(abs(sz) ** squareness, sz)
            rz = rz_top if sz >= 0.0 else rz_bot
            v = bm.verts.new((cx + sx * rx, y, cz + sz * rz))
            ring.append(v)
        rings.append(ring)

    for r_idx in range(len(rings) - 1):
        ra = rings[r_idx]
        rb = rings[r_idx + 1]
        for k in range(segs):
            kn = (k + 1) % segs
            bm.faces.new((ra[k], ra[kn], rb[kn], rb[k]))

    # Cap ends
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()

    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    assign_mat(obj, mat)
    set_smooth(obj)
    if subsurf > 0:
        apply_subsurf(obj, subsurf)
    return obj


def add_box(name: str, size: tuple, loc: tuple, mat: bpy.types.Material, rot_deg: tuple = (0, 0, 0), bevel: float = 0.0) -> bpy.types.Object:
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    obj.rotation_euler = Euler([math.radians(a) for a in rot_deg], "XYZ")
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    assign_mat(obj, mat)
    if bevel > 0.0:
        apply_bevel(obj, bevel, 2)
    set_smooth(obj)
    return obj


def add_cyl(name: str, radius_top: float, radius_bot: float, depth: float, loc: tuple, mat: bpy.types.Material, rot_deg: tuple = (0, 0, 0), segs: int = 20) -> bpy.types.Object:
    bpy.ops.mesh.primitive_cone_add(
        vertices=segs,
        radius1=radius_bot,
        radius2=radius_top,
        depth=depth,
        location=loc,
    )
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_euler = Euler([math.radians(a) for a in rot_deg], "XYZ")
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    assign_mat(obj, mat)
    set_smooth(obj)
    return obj


def build_wheel_assembly(name: str, loc: tuple, is_left: bool, is_rear: bool, mats: dict, parent: bpy.types.Object = None) -> bpy.types.Object:
    """Build a detailed F1 wheel centered at local (0, 0, 0), resting on ground when loc.z = 0.34."""
    outer_sign = -1.0 if is_left else 1.0
    width = 0.41 if is_rear else 0.35
    radius = 0.34

    parts = []

    # Sculpted rounded tire profile via spin/revolve
    bm = bmesh.new()
    prof_half_w = width * 0.5
    profile = [
        (0.215, -prof_half_w * 0.90),
        (0.260, -prof_half_w * 1.00),
        (0.312, -prof_half_w * 0.99),
        (0.336, -prof_half_w * 0.88),
        (radius, -prof_half_w * 0.62),
        (radius, prof_half_w * 0.62),
        (0.336, prof_half_w * 0.88),
        (0.312, prof_half_w * 0.99),
        (0.260, prof_half_w * 1.00),
        (0.215, prof_half_w * 0.90),
    ]
    segs = 28
    rings = []
    for k in range(segs):
        ang = (k / segs) * math.tau
        ca, sa = math.cos(ang), math.sin(ang)
        ring = [bm.verts.new((px, ca * pr, sa * pr)) for (pr, px) in profile]
        rings.append(ring)
    for k in range(segs):
        kn = (k + 1) % segs
        for p_idx in range(len(profile)):
            pn = (p_idx + 1) % len(profile)
            bm.faces.new((rings[k][p_idx], rings[kn][p_idx], rings[kn][pn], rings[k][pn]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    tire_mesh = bpy.data.meshes.new(f"{name}_TireMesh")
    bm.to_mesh(tire_mesh)
    bm.free()
    tire_obj = bpy.data.objects.new(f"{name}_Tire", tire_mesh)
    bpy.context.scene.collection.objects.link(tire_obj)
    assign_mat(tire_obj, mats["tire"])
    set_smooth(tire_obj)
    parts.append(tire_obj)

    # Metallic rim barrel
    rim = add_cyl(f"{name}_Rim", 0.216, 0.216, width * 0.86, (0, 0, 0), mats["chrome"], (0, 90, 0), 22)
    parts.append(rim)

    # Pirelli sidewall ring on outer face (and subtle inner face)
    for side in (outer_sign, -outer_sign):
        bpy.ops.mesh.primitive_torus_add(
            major_segments=28,
            minor_segments=10,
            major_radius=0.258,
            minor_radius=0.015,
            location=(side * (prof_half_w * 0.96), 0, 0),
            rotation=(0, math.pi * 0.5, 0),
        )
        t_ring = bpy.context.active_object
        t_ring.name = f"{name}_Ring"
        assign_mat(t_ring, mats["tire_ring"])
        set_smooth(t_ring)
        parts.append(t_ring)

    # Aero wheel cover / multi-spoke inner face (clearly visible on outer dish)
    for ang_deg in (0, 36, 72, 108, 144):
        spoke = add_box(
            f"{name}_Spoke_{ang_deg}",
            (0.036, 0.40, 0.032),
            (outer_sign * (prof_half_w * 0.85), 0, 0),
            mats["carbon"],
            (ang_deg, 0, 0),
        )
        parts.append(spoke)

    # Center lock nut
    nut = add_cyl(f"{name}_Nut", 0.052, 0.068, 0.075, (outer_sign * (prof_half_w * 0.86), 0, 0), mats["accent"], (0, 90, 0), 6)
    parts.append(nut)

    # Join parts into a single clean Wheel_* object centered at local (0, 0, 0)
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    wheel = bpy.context.active_object
    wheel.name = name
    wheel.location = loc
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    if parent is not None:
        wheel.parent = parent
        wheel.location = (0, 0, 0)
    return wheel


def build_f1_car(output_path: str, preview_path: str = "") -> None:
    clear_scene()
    scene = bpy.context.scene

    mats = {
        "primary": make_pbr_mat("primary", (0.11, 0.31, 0.85), metallic=0.52, roughness=0.22, coat=0.88),
        "secondary": make_pbr_mat("secondary", (0.22, 0.85, 0.75), metallic=0.35, roughness=0.26, coat=0.75),
        "accent": make_pbr_mat("accent", (0.95, 0.96, 0.98), metallic=0.18, roughness=0.28, coat=0.65),
        "carbon": make_pbr_mat("carbon", (0.065, 0.072, 0.088), metallic=0.20, roughness=0.62),
        "chrome": make_pbr_mat("chrome", (0.26, 0.28, 0.33), metallic=0.92, roughness=0.20),
        "tire": make_pbr_mat("tire", (0.055, 0.055, 0.062), metallic=0.0, roughness=0.86),
        "tire_ring": make_pbr_mat("tire_ring", (0.98, 0.82, 0.08), roughness=0.32, emission=(0.98, 0.82, 0.08), emission_strength=0.45),
        "brake_light": make_pbr_mat("brake_light", (0.95, 0.06, 0.04), roughness=0.25, emission=(1.0, 0.08, 0.05), emission_strength=0.6),
        "visor": make_pbr_mat("visor", (0.03, 0.06, 0.12), metallic=0.85, roughness=0.10, coat=1.0),
        "intake": make_pbr_mat("intake", (0.015, 0.018, 0.024), metallic=0.05, roughness=0.92),
    }

    # Blender Y+ is FORWARD (maps to Godot Z- under glTF export_yup=True)
    # 1. Sculpted monocoque + nosecone + engine cover
    mono_stations = [
        {"y": 2.48, "cz": 0.19, "rx": 0.07, "rz_top": 0.045, "rz_bot": 0.035, "sq": 0.82},
        {"y": 2.15, "cz": 0.25, "rx": 0.145, "rz_top": 0.085, "rz_bot": 0.068, "sq": 0.80},
        {"y": 1.62, "cz": 0.34, "rx": 0.23, "rz_top": 0.14, "rz_bot": 0.11, "sq": 0.78},
        {"y": 0.96, "cz": 0.42, "rx": 0.31, "rz_top": 0.20, "rz_bot": 0.15, "sq": 0.76},
        {"y": 0.32, "cz": 0.44, "rx": 0.34, "rz_top": 0.22, "rz_bot": 0.17, "sq": 0.78},
        {"y": -0.36, "cz": 0.50, "rx": 0.33, "rz_top": 0.34, "rz_bot": 0.19, "sq": 0.82},
        {"y": -1.06, "cz": 0.47, "rx": 0.25, "rz_top": 0.30, "rz_bot": 0.17, "sq": 0.86},
        {"y": -1.72, "cz": 0.39, "rx": 0.135, "rz_top": 0.18, "rz_bot": 0.12, "sq": 0.90},
        {"y": -2.08, "cz": 0.35, "rx": 0.075, "rz_top": 0.10, "rz_bot": 0.07, "sq": 0.95},
    ]
    build_loft_obj("Monocoque", mono_stations, 16, mats["primary"], subsurf=1)

    # Nose tip livery accent stripe & shark fin
    add_box("NoseStripe", (0.09, 1.25, 0.028), (0.0, 1.62, 0.40), mats["accent"], (-9.2, 0, 0), bevel=0.008)
    add_box("SharkFin", (0.038, 1.18, 0.34), (0.0, -1.08, 0.72), mats["accent"], bevel=0.008)
    add_box("AirboxBody", (0.28, 0.72, 0.26), (0.0, -0.34, 0.82), mats["primary"], (-6.0, 0, 0), bevel=0.04)
    add_box("AirboxIntake", (0.20, 0.08, 0.16), (0.0, 0.00, 0.83), mats["intake"], bevel=0.015)

    # T-Cam mast on airbox
    add_box("TCamStem", (0.045, 0.06, 0.14), (0.0, -0.18, 1.00), mats["carbon"])
    add_box("TCamBar", (0.34, 0.055, 0.038), (0.0, -0.18, 1.075), mats["accent"], bevel=0.008)

    # 2. Undercut sidepods + tucked intakes + livery stripes
    for sx, tag in ((-1.0, "L"), (1.0, "R")):
        cx_base = sx * 0.54
        pod_stations = [
            {"y": 0.38, "cx": cx_base * 0.92, "cz": 0.41, "rx": 0.20, "rz_top": 0.19, "rz_bot": 0.11, "sq": 0.72},
            {"y": -0.02, "cx": cx_base * 1.05, "cz": 0.42, "rx": 0.245, "rz_top": 0.21, "rz_bot": 0.13, "sq": 0.72},
            {"y": -0.62, "cx": cx_base * 0.99, "cz": 0.39, "rx": 0.22, "rz_top": 0.18, "rz_bot": 0.12, "sq": 0.76},
            {"y": -1.24, "cx": cx_base * 0.70, "cz": 0.34, "rx": 0.14, "rz_top": 0.13, "rz_bot": 0.09, "sq": 0.84},
            {"y": -1.66, "cx": cx_base * 0.44, "cz": 0.29, "rx": 0.065, "rz_top": 0.075, "rz_bot": 0.055, "sq": 0.92},
        ]
        build_loft_obj(f"Sidepod_{tag}", pod_stations, 14, mats["secondary"], subsurf=1)
        add_box(f"SidepodIntake_{tag}", (0.25, 0.08, 0.16), (cx_base * 0.92, 0.33, 0.42), mats["intake"], bevel=0.015)
        add_box(f"SidepodLip_{tag}", (0.28, 0.12, 0.028), (cx_base * 0.92, 0.34, 0.515), mats["accent"], bevel=0.008)
        add_box(f"SidepodStripe_{tag}", (0.04, 1.38, 0.045), (cx_base * 1.22, -0.45, 0.43), mats["accent"], (2.5, 0, -sx * 4.5), bevel=0.008)
        # Side mirrors
        add_box(f"MirrorStalk_{tag}", (0.19, 0.036, 0.022), (sx * 0.38, 0.36, 0.59), mats["carbon"])
        add_box(f"MirrorBody_{tag}", (0.15, 0.095, 0.06), (sx * 0.49, 0.36, 0.62), mats["primary"], bevel=0.015)

    # 3. Ground-effect floor, bargeboards, diffuser, exhaust & FIA brake light
    add_box("Floor", (1.56, 3.36, 0.055), (0.0, -0.26, 0.145), mats["carbon"], bevel=0.012)
    for sx, tag in ((-1.0, "L"), (1.0, "R")):
        add_box(f"FloorEdge_{tag}", (0.08, 2.38, 0.075), (sx * 0.78, -0.38, 0.18), mats["carbon"], (0, sx * 12.0, 0), bevel=0.01)
        add_box(f"Bargeboard_{tag}", (0.045, 0.58, 0.27), (sx * 0.48, 0.78, 0.28), mats["carbon"], (0, 0, -sx * 14.0), bevel=0.008)

    # Diffuser ramp & 5 strakes
    add_box("DiffuserRamp", (1.14, 0.48, 0.045), (0.0, -1.86, 0.21), mats["carbon"], (22.0, 0, 0))
    for vx in (-0.44, -0.22, 0.0, 0.22, 0.44):
        add_box(f"DiffuserVane_{vx:.2f}", (0.026, 0.44, 0.18), (vx, -1.90, 0.22), mats["carbon"])

    add_cyl("Exhaust", 0.062, 0.072, 0.34, (0.0, -2.02, 0.42), mats["chrome"], (90, 0, 0), 16)
    add_box("BrakeLightHousing", (0.11, 0.10, 0.16), (0.0, -2.14, 0.34), mats["carbon"], bevel=0.01)
    add_box("BrakeLight", (0.075, 0.03, 0.125), (0.0, -2.19, 0.34), mats["brake_light"])

    # 4. Cockpit recess, helmet, glossy visor & Halo
    add_box("CockpitRecess", (0.42, 0.74, 0.06), (0.0, 0.22, 0.57), mats["intake"], bevel=0.01)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=16, radius=0.165, location=(0.0, 0.04, 0.69))
    helmet = bpy.context.active_object
    helmet.name = "Helmet"
    helmet.scale = (0.98, 1.08, 0.96)
    bpy.ops.object.transform_apply(scale=True)
    assign_mat(helmet, mats["accent"])
    set_smooth(helmet)

    visor = add_cyl("HelmetVisor", 0.168, 0.168, 0.075, (0.0, 0.06, 0.70), mats["visor"], (0, 0, 0), 22)

    # Curved Halo hoop
    bpy.ops.mesh.primitive_torus_add(
        major_segments=28,
        minor_segments=10,
        major_radius=0.255,
        minor_radius=0.028,
        location=(0.0, 0.16, 0.79),
    )
    halo_ring = bpy.context.active_object
    halo_ring.name = "Halo"
    halo_ring.scale = (0.95, 1.32, 0.85)
    bpy.ops.object.transform_apply(scale=True)
    assign_mat(halo_ring, mats["carbon"])
    set_smooth(halo_ring)
    # Halo front central pillar connected cleanly to Halo arc
    add_box("HaloPillar", (0.044, 0.065, 0.24), (0.0, 0.50, 0.69), mats["carbon"], (22.0, 0, 0), bevel=0.008)

    # 5. Multi-element swept Front Wing + endplates
    add_box("FrontWingMain", (1.96, 0.36, 0.036), (0.0, 2.38, 0.125), mats["secondary"], (3.0, 0, 0), bevel=0.008)
    add_box("FrontWingFlap", (1.88, 0.22, 0.028), (0.0, 2.26, 0.175), mats["primary"], (14.0, 0, 0), bevel=0.006)
    for sx, tag in ((-1.0, "L"), (1.0, "R")):
        add_box(f"FrontWingEndplate_{tag}", (0.038, 0.48, 0.24), (sx * 0.98, 2.32, 0.21), mats["accent"], (0, -sx * 8.0, sx * 4.0), bevel=0.008)
        add_box(f"FrontWingPylon_{tag}", (0.032, 0.22, 0.18), (sx * 0.12, 2.30, 0.18), mats["carbon"])

    # 6. Rear Wing + pylons + endplates + animated DRS_Flap
    add_box("RearWingPylon_L", (0.032, 0.26, 0.50), (-0.085, -1.96, 0.62), mats["carbon"])
    add_box("RearWingPylon_R", (0.032, 0.26, 0.50), (0.085, -1.96, 0.62), mats["carbon"])
    add_box("RearWingMain", (1.08, 0.30, 0.038), (0.0, -2.02, 0.87), mats["secondary"], (6.0, 0, 0), bevel=0.008)
    add_box("RearWingBeam", (0.94, 0.18, 0.032), (0.0, -2.04, 0.52), mats["carbon"], (10.0, 0, 0), bevel=0.006)
    for sx, tag in ((-1.0, "L"), (1.0, "R")):
        add_box(f"RearWingEndplate_{tag}", (0.042, 0.46, 0.56), (sx * 0.55, -2.01, 0.78), mats["primary"], bevel=0.01)
        add_box(f"RearWingTrim_{tag}", (0.048, 0.38, 0.055), (sx * 0.55, -2.01, 0.99), mats["accent"], bevel=0.008)

    # Separate DRS_Flap with pivot centered at trailing edge (Godot animates rotation.x)
    drs_obj = add_box("DRS_Flap", (1.06, 0.22, 0.030), (0.0, -2.04, 0.99), mats["accent"], (18.0, 0, 0), bevel=0.006)
    scene.cursor.location = (0.0, -2.12, 1.02)
    bpy.ops.object.select_all(action="DESELECT")
    drs_obj.select_set(True)
    bpy.context.view_layer.objects.active = drs_obj
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    scene.cursor.location = (0.0, 0.0, 0.0)

    # 7. Double-wishbone suspension arms
    susp_configs = [
        (-0.56, 1.56, 0.34, 0.58, -8.0),
        (0.56, 1.56, 0.34, 0.58, 8.0),
        (-0.58, -1.46, 0.34, 0.62, 10.0),
        (0.58, -1.46, 0.34, 0.62, -10.0),
    ]
    for i, (x, y, z, length, rz) in enumerate(susp_configs):
        for dz in (-0.075, 0.075):
            add_box(f"SuspArm_{i}_{'lo' if dz < 0 else 'hi'}", (length, 0.055, 0.024), (x, y, z + dz), mats["carbon"], (0, 0, rz))

    # 8. Four wheels with explicit steering pivots for front wheels
    wheel_specs = [
        ("FL", (-0.84, 1.55, 0.34), True, False, True),
        ("FR", (0.84, 1.55, 0.34), False, False, True),
        ("RL", (-0.88, -1.48, 0.34), True, True, False),
        ("RR", (0.88, -1.48, 0.34), False, True, False),
    ]
    for suffix, loc, is_left, is_rear, needs_pivot in wheel_specs:
        parent = None
        if needs_pivot:
            pivot = bpy.data.objects.new(f"WheelPivot_{suffix}", None)
            pivot.empty_display_type = "PLAIN_AXES"
            pivot.location = loc
            scene.collection.objects.link(pivot)
            parent = pivot
        build_wheel_assembly(f"Wheel_{suffix}", loc, is_left, is_rear, mats, parent=parent)

    # Triangle count report
    total_tris = 0
    for obj in scene.objects:
        if obj.type == "MESH":
            obj.data.calc_loop_triangles()
            total_tris += len(obj.data.loop_triangles)
    print(f"[build_trc_assets] F1 car total triangles: {total_tris}")

    # Export GLB
    os.makedirs(os.path.dirname(os.path.abspath(output_path)), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=output_path,
        export_format="GLB",
        export_yup=True,
        export_apply=False,
    )
    print(f"[build_trc_assets] Exported {output_path} ({os.path.getsize(output_path)} bytes)")

    if preview_path:
        render_car_preview(preview_path)


def render_car_preview(preview_path: str) -> None:
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "MATERIAL"
    scene.display.shading.show_cavity = True
    scene.render.resolution_x = 1280
    scene.render.resolution_y = 720
    scene.render.image_settings.file_format = "PNG"
    scene.world = bpy.data.worlds.new("PreviewWorld")
    scene.world.color = (0.08, 0.10, 0.15)

    # Subtle studio floor plane (only for preview, after GLB export)
    bpy.ops.mesh.primitive_plane_add(size=18.0, location=(0.0, 0.0, 0.0))
    floor = bpy.context.active_object
    fmat = make_pbr_mat("preview_floor", (0.12, 0.14, 0.19), roughness=0.5)
    assign_mat(floor, fmat)

    cam_data = bpy.data.cameras.new("PreviewCam")
    cam_data.lens = 48.0
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    scene.collection.objects.link(cam)
    cam.location = (4.8, 5.2, 2.25)
    direction = Vector((0.0, 0.2, 0.40)) - cam.location
    cam.rotation_euler = direction.to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam

    os.makedirs(os.path.dirname(os.path.abspath(preview_path)), exist_ok=True)
    scene.render.filepath = preview_path
    bpy.ops.render.render(write_still=True)
    print(f"[build_trc_assets] Rendered preview: {preview_path}")


def _join_and_export(parts: list, name: str, out_path: str, mat: bpy.types.Material) -> None:
    bpy.ops.object.select_all(action="DESELECT")
    for p in parts:
        p.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    if len(parts) > 1:
        bpy.ops.object.join()
    obj = bpy.context.active_object
    obj.name = name
    assign_mat(obj, mat)
    set_smooth(obj)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    os.makedirs(os.path.dirname(os.path.abspath(out_path)), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=out_path,
        export_format="GLB",
        export_yup=True,
        export_apply=True,
    )
    obj.data.calc_loop_triangles()
    print(f"[build_trc_assets] Prop {name}: {len(obj.data.loop_triangles)} tris -> {out_path} ({os.path.getsize(out_path)} bytes)")


def _add_branch(r_top: float, r_bot: float, h: float, loc: tuple, rot_deg: tuple, segs: int = 8) -> bpy.types.Object:
    bpy.ops.mesh.primitive_cone_add(vertices=segs, radius1=r_bot, radius2=r_top, depth=h, location=loc)
    o = bpy.context.active_object
    o.rotation_euler = Euler([math.radians(a) for a in rot_deg], "XYZ")
    return o


def _add_blob(loc: tuple, scale: tuple, segs: int = 10, rings: int = 6, craggy: float = 0.0) -> bpy.types.Object:
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=rings, radius=1.0, location=loc)
    o = bpy.context.active_object
    if craggy > 0.0:
        for v in o.data.vertices:
            p = v.co
            d = 1.0 + craggy * math.sin(p.x * 3.1 + p.y * 2.4) * math.cos(p.z * 2.7 - p.x * 1.9)
            v.co *= d
    o.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return o


def build_props(props_dir: str) -> None:
    neutral_mat = make_pbr_mat("prop_mat", (0.85, 0.85, 0.85), roughness=0.78)

    def reset():
        clear_scene()
        return make_pbr_mat("prop_mat", (0.85, 0.85, 0.85), roughness=0.78)

    # 1. trunk_broadleaf
    m = reset()
    parts = [
        _add_branch(0.22, 0.48, 3.9, (0, 0, 1.95), (0, 0, 0), 9),
        _add_branch(0.08, 0.19, 2.2, (0.68, 0.0, 3.3), (0, 32, 0), 6),
        _add_branch(0.08, 0.18, 2.1, (-0.34, 0.58, 3.25), (28, -18, 0), 6),
        _add_branch(0.08, 0.18, 2.0, (-0.34, -0.58, 3.2), (-26, -18, 0), 6),
    ]
    _join_and_export(parts, "trunk_broadleaf", os.path.join(props_dir, "trunk_broadleaf.glb"), m)

    # 2. canopy_broadleaf
    m = reset()
    parts = [
        _add_blob((0.0, 0.0, 5.2), (2.25, 2.25, 1.55), 11, 6, 0.10),
        _add_blob((1.25, -0.25, 4.5), (1.50, 1.45, 1.15), 9, 5, 0.12),
        _add_blob((-1.15, 0.30, 4.6), (1.60, 1.50, 1.20), 9, 5, 0.12),
        _add_blob((0.25, 1.20, 4.45), (1.42, 1.42, 1.10), 9, 5, 0.10),
    ]
    _join_and_export(parts, "canopy_broadleaf", os.path.join(props_dir, "canopy_broadleaf.glb"), m)

    # 3. trunk_jungle
    m = reset()
    parts = [
        _add_branch(0.32, 0.78, 6.5, (0, 0, 3.25), (0, 0, 0), 9),
        _add_branch(0.14, 0.28, 3.2, (0.95, 0.2, 5.7), (10, 36, 0), 7),
        _add_branch(0.14, 0.28, 3.0, (-0.85, -0.5, 5.5), (-18, -32, 0), 7),
    ]
    _join_and_export(parts, "trunk_jungle", os.path.join(props_dir, "trunk_jungle.glb"), m)

    # 4. canopy_jungle
    m = reset()
    parts = [
        _add_blob((0.0, 0.0, 8.2), (3.45, 3.35, 2.35), 11, 6, 0.12),
        _add_blob((1.9, -0.4, 7.5), (2.25, 2.15, 1.75), 9, 5, 0.12),
        _add_blob((-1.8, 0.6, 7.6), (2.35, 2.25, 1.85), 9, 5, 0.12),
        _add_blob((0.35, 1.8, 7.45), (2.15, 2.10, 1.65), 9, 5, 0.12),
    ]
    _join_and_export(parts, "canopy_jungle", os.path.join(props_dir, "canopy_jungle.glb"), m)

    # 5. trunk_sakura
    m = reset()
    parts = [
        _add_branch(0.24, 0.50, 3.8, (-0.25, 0.0, 1.9), (0, 12, 0), 8),
        _add_branch(0.10, 0.22, 2.3, (0.50, -0.25, 3.3), (-8, 36, 0), 6),
        _add_branch(0.10, 0.20, 2.1, (-0.95, 0.35, 3.4), (10, -38, 0), 6),
    ]
    _join_and_export(parts, "trunk_sakura", os.path.join(props_dir, "trunk_sakura.glb"), m)

    # 6. canopy_sakura
    m = reset()
    parts = [
        _add_blob((0.0, 0.0, 4.75), (2.95, 2.75, 1.32), 11, 6, 0.12),
        _add_blob((1.55, -0.45, 4.25), (1.95, 1.85, 1.02), 9, 5, 0.14),
        _add_blob((-1.45, 0.40, 4.35), (2.05, 1.90, 1.08), 9, 5, 0.14),
        _add_blob((0.20, 0.35, 5.45), (1.85, 1.75, 0.92), 9, 5, 0.10),
    ]
    _join_and_export(parts, "canopy_sakura", os.path.join(props_dir, "canopy_sakura.glb"), m)

    # 7. trunk_pine
    m = reset()
    parts = [_add_branch(0.18, 0.36, 3.4, (0, 0, 1.7), (0, 0, 0), 8)]
    _join_and_export(parts, "trunk_pine", os.path.join(props_dir, "trunk_pine.glb"), m)

    # 8. canopy_pine (layered stylized conifers)
    m = reset()
    parts = [
        _add_branch(0.88, 2.38, 2.5, (0, 0, 3.05), (0, 0, 0), 9),
        _add_branch(0.58, 1.90, 2.25, (0, 0, 4.65), (0, 0, 20), 9),
        _add_branch(0.28, 1.40, 2.05, (0, 0, 6.15), (0, 0, 40), 9),
        _add_branch(0.04, 0.82, 1.65, (0, 0, 7.55), (0, 0, 60), 9),
    ]
    _join_and_export(parts, "canopy_pine", os.path.join(props_dir, "canopy_pine.glb"), m)

    # 9. trunk_palm
    m = reset()
    parts = [
        _add_branch(0.30, 0.42, 2.8, (0.0, 0.0, 1.4), (0, 6, 0), 8),
        _add_branch(0.22, 0.30, 2.6, (0.28, 0.0, 3.9), (0, 11, 0), 8),
        _add_branch(0.16, 0.22, 1.9, (0.64, 0.0, 5.8), (0, 6, 0), 8),
    ]
    _join_and_export(parts, "trunk_palm", os.path.join(props_dir, "trunk_palm.glb"), m)

    # 10. canopy_palm
    m = reset()
    parts = []
    for fi in range(7):
        ang = (fi / 7.0) * math.tau
        ox = 0.72 + math.cos(ang) * 1.35
        oy = math.sin(ang) * 1.35
        frond = add_box(f"Frond_{fi}", (2.6, 0.52, 0.08), (ox, oy, 6.55), m, (0, 22, math.degrees(ang)))
        parts.append(frond)
    _join_and_export(parts, "canopy_palm", os.path.join(props_dir, "canopy_palm.glb"), m)

    # 11. bush_cluster
    m = reset()
    parts = [
        _add_blob((0.0, 0.0, 0.56), (1.12, 1.05, 0.74), 9, 5, 0.14),
        _add_blob((0.68, -0.32, 0.44), (0.76, 0.74, 0.56), 8, 4, 0.16),
        _add_blob((-0.58, 0.32, 0.42), (0.82, 0.78, 0.54), 8, 4, 0.16),
    ]
    _join_and_export(parts, "bush_cluster", os.path.join(props_dir, "bush_cluster.glb"), m)

    # 12. boulder_rock
    m = reset()
    parts = [_add_blob((0.0, 0.0, 0.46), (1.05, 0.94, 0.78), 8, 5, 0.24)]
    _join_and_export(parts, "boulder_rock", os.path.join(props_dir, "boulder_rock.glb"), m)

    # 13. cloud_cluster
    m = reset()
    parts = [
        _add_blob((0.0, 0.0, 0.0), (1.02, 0.78, 0.52), 10, 5, 0.06),
        _add_blob((0.72, -0.10, -0.06), (0.70, 0.60, 0.42), 9, 4, 0.06),
        _add_blob((-0.68, 0.08, -0.08), (0.74, 0.62, 0.42), 9, 4, 0.06),
        _add_blob((0.10, 0.12, 0.24), (0.62, 0.55, 0.44), 9, 4, 0.06),
    ]
    _join_and_export(parts, "cloud_cluster", os.path.join(props_dir, "cloud_cluster.glb"), m)


def main() -> None:
    args = parse_args()
    out_dir = os.path.abspath(args.out_dir)
    if args.only in ("all", "car"):
        build_f1_car(os.path.join(out_dir, "cars", "f1_car.glb"), preview_path=args.render_preview)
    if args.only in ("all", "props"):
        build_props(os.path.join(out_dir, "props"))


if __name__ == "__main__":
    main()
