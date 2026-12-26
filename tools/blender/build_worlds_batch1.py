"""Full-world Blender 5.2 builder — Batch 1:
  - liyue          (Sunset Harbor, Jade Chamber, karst spires, pier gates, junk ships)
  - inazuma        (Electro Dusk, Tenshukaku Castle, Torii gates, Machiya houses, sakura groves)
  - sumeru_forest  (Emerald Rainforest, Akademiya dome + astrolabe, giant trees, root bridges)
  - sumeru_desert  (Night Floodlit Bahrain GP, Mausoleum of Deshret, pyramids, obelisks)

Usage:
  blender -b -P tools/blender/build_worlds_batch1.py -- --preview-dir /tmp/worlds_prev
"""

from __future__ import annotations

import argparse
import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Euler, Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import world_kit as wk  # noqa: E402


def parse_args() -> argparse.Namespace:
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    p = argparse.ArgumentParser()
    p.add_argument("--preview-dir", type=str, default="")
    p.add_argument("--only", type=str, default="")
    return p.parse_args(argv)


# ===========================================================================
# 1. LIYUE — Sunset Harbor, Floating Jade Chamber, Karst Spires & Junk Ships
# ===========================================================================

def build_liyue(preview_dir: Path | None) -> None:
    print("\n=== BUILDING WORLD: LIYUE ===")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sp = wk.TrackSpline("liyue")
    rng = random.Random(202602)

    bay_c = Vector((sp.center.x - 360.0, sp.center.y + 420.0))
    bay_rx, bay_ry = 410.0, 520.0

    def bay_factor(x: float, y: float) -> float:
        d = math.hypot((x - bay_c.x) / bay_rx, (y - bay_c.y) / bay_ry)
        if d >= 1.0:
            return 0.0
        # Keep track corridor strictly dry!
        dt, _, _ = sp.nearest_info(x, y)
        if dt < sp.wall_offset + 28.0:
            return 0.0
        return wk.smoothstep(1.0, 0.72, d)

    def height_fn(x: float, y: float) -> float:
        d_track, t, lat = sp.nearest_info(x, y)
        if d_track <= sp.wall_offset + 18.0:
            return -0.35
        ramp = wk.smoothstep(sp.wall_offset + 18.0, sp.wall_offset + 52.0, d_track)
        pm = wk.pit_pad_mask(sp, t, lat)
        n = wk.fbm2(x, y)
        h = max(0.0, 4.5 + n * 10.5) * ramp * pm - 0.35 * (1.0 - pm)

        # Iconic tall Guilin karst spires flanking harbor & eastern skyline
        spires = [
            (sp.center.x + 360.0, sp.center.y + 440.0, 125.0, 110.0),
            (sp.center.x + 480.0, sp.center.y + 180.0, 145.0, 95.0),
            (sp.center.x + 120.0, sp.center.y + 620.0, 155.0, 115.0),
            (sp.center.x - 580.0, sp.center.y + 640.0, 130.0, 125.0),
            (sp.center.x - 620.0, sp.center.y + 120.0, 115.0, 95.0),
            (sp.center.x + 510.0, sp.center.y - 240.0, 130.0, 105.0),
            (sp.center.x - 20.0, sp.center.y - 610.0, 120.0, 110.0),
        ]
        for sx, sy, sh, sr in spires:
            sd = math.hypot(x - sx, y - sy) / sr
            if sd < 1.25:
                st = wk.smoothstep(1.25, 0.25, sd)
                h = max(h, (st ** 1.15) * (sh + n * 16.0) * ramp)

        # Outer golden-ochre mountain ring
        dc = math.hypot(x - sp.center.x, y - sp.center.y)
        r_rel = dc - (sp.r_max + 120.0)
        if r_rel > 0.0 and bay_factor(x, y) < 0.1:
            u = max(0.0, min(1.0, r_rel / 440.0))
            h = max(h, (u ** 1.35) * (135.0 + 38.0 * math.sin(math.atan2(y - sp.center.y, x - sp.center.x) * 6.0)))

        bf = bay_factor(x, y)
        if bf > 0.0:
            h = h * (1.0 - bf) + (-4.0) * bf
        return h

    mats = {
        "grass": wk.load_pbr_mat("MW_Grass", wk.GROUND_TEX_ROOT / "ground_liyue", tint=(0.95, 0.80, 0.56), roughness_fallback=0.92),
        "cliff": wk.load_pbr_mat("MW_Cliff", wk.SHARED_TEX_ROOT / "cliff_rock", tint=(0.94, 0.78, 0.60), roughness_fallback=0.94),
        "stone": wk.load_pbr_mat("MW_Stone", wk.SHARED_TEX_ROOT / "stone_wall", tint=(0.96, 0.88, 0.72), roughness_fallback=0.88),
        "wood": wk.load_pbr_mat("MW_Wood", wk.SHARED_TEX_ROOT / "wood_planks", tint=(0.76, 0.44, 0.26), roughness_fallback=0.84),
        "plaster": wk.load_pbr_mat("MW_Plaster", wk.SHARED_TEX_ROOT / "plaster", tint=(0.98, 0.90, 0.74), roughness_fallback=0.82),
        "roof": wk.make_solid_mat("MW_Roof", (0.14, 0.44, 0.44), roughness=0.58),
        "crimson": wk.make_solid_mat("MW_Crimson", (0.68, 0.14, 0.12), roughness=0.62),
        "gold": wk.make_solid_mat("MW_Gold", (0.96, 0.74, 0.24), roughness=0.28, metallic=0.80),
        "water": wk.make_solid_mat("MW_Water", (0.78, 0.52, 0.28), roughness=0.14, metallic=0.35),
        "slate": wk.make_solid_mat("MW_Slate", (0.20, 0.18, 0.18), roughness=0.65),
        "sail": wk.make_solid_mat("MW_Sail", (0.86, 0.68, 0.44), roughness=0.82),
        "window": wk.make_solid_mat("MW_Window", (1.0, 0.84, 0.42), roughness=0.25, emission=(1.0, 0.76, 0.28), emission_strength=1.8),
        "lantern": wk.make_solid_mat("MW_Lantern", (1.0, 0.62, 0.22), roughness=0.3, emission=(1.0, 0.58, 0.16), emission_strength=2.6),
    }

    core = wk.LayerBatch("liyue_core")
    mid = wk.LayerBatch("liyue_mid")
    detail = wk.LayerBatch("liyue_detail")

    tgrid = wk.build_terrain_mesh(
        core, sp, height_fn, 8.2, mats["grass"], mats["cliff"],
        water_rect=(bay_c.x - bay_rx, bay_c.y - bay_ry, bay_c.x + bay_rx, bay_c.y + bay_ry),
        water_z=-0.05, water_mat=mats["water"], size=1850.0, n=124,
    )

    # Pit complex & pagoda-roofed grandstands
    wk.add_themed_pit_complex(core, sp, mats["plaster"], mats["roof"], mats["gold"], mats["crimson"], mats["window"], pagoda=True)
    for gt, side, glen in [(0.015, -1.0, 66.0), (0.08, -1.0, 44.0), (0.91, -1.0, 40.0)]:
        p, fwd, right = sp.sample_at_t(gt)
        gp = p + right * (side * (sp.wall_offset + 14.0))
        gp.z = 0.0
        yaw = math.atan2(fwd.y, fwd.x) - math.pi * 0.5 + (math.pi if side > 0 else 0.0)
        wk.add_themed_grandstand(core, gp, yaw, glen, mats["stone"], mats["crimson"], mats["roof"], mats["gold"], pagoda=True)

    # Floating Jade Chamber bobbing gracefully high above the sunset bay!
    jc_pos = Vector((sp.center.x - 190.0, sp.center.y + 520.0, 96.0))
    jc_hub = core.add_animated_empty("Bob_JadeChamber", wk.xf(jc_pos, 0.35))
    core.add_child_cone(jc_hub, "JC_Rock", mats["cliff"], 24.0, 3.0, 26.0, 8, Matrix.Translation((0, 0, -14.0)) @ Matrix.Rotation(math.pi, 4, "X"))
    core.add_child_box(jc_hub, "JC_Deck", mats["stone"], (34.0, 34.0, 3.5), Matrix.Translation((0, 0, 1.0)))
    core.add_child_box(jc_hub, "JC_Hall1", mats["crimson"], (22.0, 22.0, 10.5), Matrix.Translation((0, 0, 8.0)))
    core.add_child_box(jc_hub, "JC_Win1", mats["window"], (22.4, 14.0, 3.6), Matrix.Translation((0, 0, 8.2)))
    core.add_child_box(jc_hub, "JC_Roof1", mats["gold"], (32.0, 32.0, 3.0), Matrix.Translation((0, 0, 14.5)))
    core.add_child_box(jc_hub, "JC_Hall2", mats["plaster"], (13.0, 13.0, 9.0), Matrix.Translation((0, 0, 20.5)))
    core.add_child_box(jc_hub, "JC_Roof2", mats["gold"], (21.0, 21.0, 2.8), Matrix.Translation((0, 0, 26.5)))
    core.add_child_cone(jc_hub, "JC_Spire", mats["gold"], 3.5, 0.3, 14.0, 8, Matrix.Translation((0, 0, 34.5)))

    # Liyue Grand Harbor Palace overlooking the straight & harbor (grounded skirt!)
    pal_x, pal_y = sp.center.x + 150.0, sp.center.y + 440.0
    pal_z = max(0.0, tgrid.mesh_z(pal_x, pal_y))
    pal_bot = tgrid.min_z(pal_x, pal_y, 34.0) - 6.0
    pal_pos = Vector((pal_x, pal_y, pal_z))
    pm = wk.xf(pal_pos, -0.35)
    wk.add_skirted_base(core, mats["stone"], 52.0, 28.0, 8.0, pal_bot - pal_z, pm, 0.16)
    core.add_box(mats["crimson"], (42.0, 20.0, 14.0), pm @ Matrix.Translation((0, 0, 15.0)), 0.18)
    core.add_box(mats["window"], (36.0, 20.4, 5.2), pm @ Matrix.Translation((0, 0, 15.5)))
    core.add_pagoda_roof(pm, 44.0, 22.0, 22.0, 7.5, mats["roof"], mats["gold"])
    core.add_box(mats["crimson"], (24.0, 14.0, 12.0), pm @ Matrix.Translation((0, 0, 33.0)), 0.18)
    core.add_pagoda_roof(pm, 26.0, 16.0, 39.0, 8.5, mats["roof"], mats["gold"])

    # 2 Iconic Harbor Pier Gates safely out over the sunset bay (well clear of Turn 1!)
    for gi, (gx, gy, gyaw) in enumerate([
        (sp.center.x - 285.0, sp.center.y + 320.0, 0.25),
        (sp.center.x - 245.0, sp.center.y + 460.0, -0.18),
    ]):
        gm = wk.xf(Vector((gx, gy, 0.0)), gyaw)
        wk.add_skirted_base(mid, mats["wood"], 24.0, 14.0, 2.2, -6.0, gm, 0.22)
        for sx in (-8.5, 8.5):
            mid.add_box(mats["crimson"], (2.8, 2.8, 16.0), gm @ Matrix.Translation((sx, 0, 9.5)), 0.25)
            mid.add_box(mats["gold"], (1.6, 0.35, 11.0), gm @ Matrix.Translation((sx * 0.72, -1.5, 10.5)), 0.25)
        mid.add_pagoda_roof(gm, 24.0, 9.0, 17.5, 5.2, mats["roof"], mats["gold"])

    # 18 Waterfront Liyue pagodas & pavilions clustered near track
    bldg_fps: list[tuple[float, float, float]] = [(pal_pos.x, pal_pos.y, 44.0)]
    for _ in range(18):
        for _att in range(25):
            t = rng.uniform(0.10, 0.88)
            side = rng.choice([-1.0, 1.0])
            p, fwd, right = sp.sample_at_t(t)
            hp = p + right * (side * rng.uniform(28.0, 92.0))
            d, _, _ = sp.nearest_info(hp.x, hp.y)
            if d < sp.wall_offset + 20.0 or sp.is_on_pit_apron(hp.x, hp.y, 18.0) or bay_factor(hp.x, hp.y) > 0.0:
                continue
            if any(math.hypot(hp.x - bx, hp.y - by) < 18.0 for bx, by, _ in bldg_fps):
                continue
            hz = tgrid.mesh_z(hp.x, hp.y)
            if hz > 36.0:
                continue
            h_bot = tgrid.min_z(hp.x, hp.y, 10.0) - 5.5
            yaw = math.atan2(fwd.y, fwd.x) + rng.choice([0.0, math.pi * 0.5, math.pi])
            hm = wk.xf(Vector((hp.x, hp.y, hz)), yaw)
            hw, hd, hh = rng.uniform(9.5, 14.5), rng.uniform(8.5, 11.5), rng.uniform(7.5, 12.5)
            wk.add_skirted_base(mid, mats["stone"], hw + 1.0, hd + 1.0, 2.2, h_bot - hz, hm, 0.22)
            mid.add_box(mats["crimson"], (hw, hd, hh), hm @ Matrix.Translation((0, 0, 2.2 + hh * 0.5)), 0.22)
            mid.add_box(mats["window"], (hw + 0.35, hd * 0.72, 2.6), hm @ Matrix.Translation((0, 0, 2.2 + hh * 0.55)))
            mid.add_pagoda_roof(hm, hw, hd, 2.2 + hh, 4.2, mats["roof"], mats["gold"])
            bldg_fps.append((hp.x, hp.y, 15.0))
            break

    # Wooden promenade lantern posts along both sides of the circuit
    for li in range(44):
        t = li / 44.0
        side = -1.0 if li % 2 == 0 else 1.0
        p, _, right = sp.sample_at_t(t)
        lp = p + right * (side * (sp.wall_offset + 4.4))
        if sp.is_on_pit_apron(lp.x, lp.y, 8.0) or bay_factor(lp.x, lp.y) > 0.0:
            continue
        lz = max(0.0, height_fn(lp.x, lp.y))
        detail.add_cyl(mats["crimson"], 0.14, 0.11, 5.4, 6, wk.xf(Vector((lp.x, lp.y, lz + 2.7))))
        detail.add_box(mats["lantern"], (0.62, 0.62, 1.05), wk.xf(Vector((lp.x, lp.y, lz + 5.1))))

    # 5 Traditional Liyue Junk Ships sailing the sunset bay
    for si in range(5):
        sx = bay_c.x + 80.0 + si * 48.0
        sy = bay_c.y - 240.0 + (si % 3) * 165.0
        if bay_factor(sx, sy) < 0.25:
            continue
        sm = wk.xf(Vector((sx, sy, 0.0)), 0.25 + si * 0.35)
        detail.add_box(mats["wood"], (5.2, 16.5, 2.6), sm @ Matrix.Translation((0, 0, 1.0)), 0.2)
        detail.add_box(mats["crimson"], (4.6, 5.2, 3.2), sm @ Matrix.Translation((0, -4.5, 3.6)), 0.22)
        for my, mh in [(-1.0, 13.5), (4.5, 10.5)]:
            detail.add_cyl(mats["wood"], 0.22, 0.14, mh, 6, sm @ Matrix.Translation((0, my, 2.0 + mh * 0.5)))
            detail.add_box(mats["sail"], (0.22, 7.6, mh * 0.68), sm @ Matrix.Translation((0.2, my, 4.5 + mh * 0.34)) @ Matrix.Rotation(0.22, 4, "Z"))

    # Scatter: golden autumn ginkgos, pines, boulders, shrubs, ferns, harbor barrels
    scatter = {k: [] for k in ["autumn_tree_01", "pine_tree_01", "tree_small_02", "boulder_01", "shrub_sorrel_01", "fern_02", "wine_barrel_01"]}
    for species, count, min_ext, max_h, sc_r, sink in [
        ("autumn_tree_01", 320, 8.5, 62.0, (0.95, 1.55), 0.42),
        ("pine_tree_01", 160, 10.0, 72.0, (0.92, 1.48), 0.42),
        ("tree_small_02", 140, 8.5, 58.0, (0.85, 1.38), 0.38),
        ("boulder_01", 110, 6.5, 65.0, (0.85, 2.35), 0.48),
        ("shrub_sorrel_01", 160, 6.0, 44.0, (0.85, 1.45), 0.16),
        ("fern_02", 120, 5.5, 34.0, (0.88, 1.50), 0.14),
        ("wine_barrel_01", 64, 6.0, 28.0, (0.95, 1.15), 0.08),
    ]:
        att = 0
        while len(scatter[species]) < count and att < count * 14:
            att += 1
            if species in ("shrub_sorrel_01", "fern_02", "wine_barrel_01"):
                t = rng.uniform(0.0, 1.0)
                side = rng.choice([-1.0, 1.0])
                p, _, right = sp.sample_at_t(t)
                pt = p + right * (side * rng.uniform(sp.wall_offset + min_ext, sp.wall_offset + 56.0))
                x, y = pt.x, pt.y
            else:
                a = rng.uniform(0.0, math.tau)
                r = rng.uniform(40.0, 640.0)
                x, y = sp.center.x + math.cos(a) * r, sp.center.y + math.sin(a) * r
            d, _, _ = sp.nearest_info(x, y)
            if d < sp.wall_offset + min_ext or sp.is_on_pit_apron(x, y, 16.0) or bay_factor(x, y) > 0.0:
                continue
            if any(math.hypot(x - bx, y - by) < br for bx, by, br in bldg_fps):
                continue
            z = height_fn(x, y)
            if z > max_h or z < -0.15:
                continue
            scatter[species].append(wk.to_godot_scatter_entry(x, y, z, rng.uniform(0, math.tau), rng.uniform(*sc_r), sink))

    wk.export_scatter("liyue", scatter, rng)
    wk.export_world_layers("liyue", core, mid, detail)
    if preview_dir:
        wk.render_world_previews("liyue", sp, preview_dir, sky_rgb=(0.94, 0.62, 0.36), sun_energy=3.2, sun_rot_deg=(68.0, 12.0, 42.0), look_target=Vector((sp.center.x, sp.center.y + 240.0, 32.0)))


# ===========================================================================
# 2. INAZUMA — Electro Dusk, Tenshukaku Castle, Torii Gates & Sakura Groves
# ===========================================================================

def build_inazuma(preview_dir: Path | None) -> None:
    print("\n=== BUILDING WORLD: INAZUMA ===")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sp = wk.TrackSpline("inazuma")
    rng = random.Random(202603)
    castle_c = Vector((sp.center.x - 165.0, sp.center.y + 520.0))

    def height_fn(x: float, y: float) -> float:
        d_track, t, lat = sp.nearest_info(x, y)
        if d_track <= sp.wall_offset + 18.0:
            return -0.35
        ramp = wk.smoothstep(sp.wall_offset + 18.0, sp.wall_offset + 52.0, d_track)
        pm = wk.pit_pad_mask(sp, t, lat)
        n = wk.fbm2(x, y)
        h = max(0.0, 5.0 + n * 11.0) * ramp * pm - 0.35 * (1.0 - pm)

        # Wide flat volcanic fortress plateau crowning Tenshukaku Castle
        cd = math.hypot((x - castle_c.x) / 155.0, (y - castle_c.y) / 130.0)
        if cd < 1.40:
            ct = 1.0 if cd <= 0.68 else wk.smoothstep(1.40, 0.68, cd)
            h = max(h, ct * 38.0 * ramp)

        # Surrounding twilight mountain silhouette
        dc = math.hypot(x - sp.center.x, y - sp.center.y)
        r_rel = dc - (sp.r_max + 95.0)
        if r_rel > 0.0:
            u = max(0.0, min(1.0, r_rel / 430.0))
            ang = math.atan2(y - sp.center.y, x - sp.center.x)
            h = max(h, (u ** 1.35) * (120.0 + 36.0 * math.sin(ang * 5.0 + 1.1)))
        return h

    mats = {
        "grass": wk.load_pbr_mat("MW_Grass", wk.GROUND_TEX_ROOT / "ground_inazuma", tint=(0.68, 0.62, 0.88), roughness_fallback=0.90),
        "cliff": wk.load_pbr_mat("MW_Cliff", wk.SHARED_TEX_ROOT / "cliff_rock", tint=(0.48, 0.46, 0.66), roughness_fallback=0.92),
        "stone": wk.load_pbr_mat("MW_Stone", wk.SHARED_TEX_ROOT / "stone_wall", tint=(0.62, 0.60, 0.72), roughness_fallback=0.88),
        "wood": wk.load_pbr_mat("MW_Wood", wk.SHARED_TEX_ROOT / "wood_planks", tint=(0.46, 0.34, 0.34), roughness_fallback=0.84),
        "plaster": wk.load_pbr_mat("MW_Plaster", wk.SHARED_TEX_ROOT / "plaster", tint=(0.90, 0.88, 0.94), roughness_fallback=0.80),
        "roof": wk.make_solid_mat("MW_Roof", (0.20, 0.17, 0.34), roughness=0.52),
        "vermilion": wk.make_solid_mat("MW_Vermilion", (0.82, 0.18, 0.16), roughness=0.58),
        "purple": wk.make_solid_mat("MW_Purple", (0.58, 0.22, 0.88), roughness=0.45),
        "gold": wk.make_solid_mat("MW_Gold", (0.95, 0.76, 0.28), roughness=0.28, metallic=0.80),
        "steel": wk.make_solid_mat("MW_Steel", (0.28, 0.32, 0.40), roughness=0.45, metallic=0.65),
        "window": wk.make_solid_mat("MW_Window", (1.0, 0.86, 0.56), roughness=0.25, emission=(1.0, 0.82, 0.44), emission_strength=1.9),
        "flood": wk.make_solid_mat("MW_Flood", (0.92, 0.90, 1.0), roughness=0.1, emission=(0.90, 0.84, 1.0), emission_strength=3.6),
        "electro": wk.make_solid_mat("MW_Electro", (0.78, 0.42, 1.0), roughness=0.1, emission=(0.76, 0.32, 1.0), emission_strength=4.5),
    }

    core = wk.LayerBatch("inazuma_core")
    mid = wk.LayerBatch("inazuma_mid")
    detail = wk.LayerBatch("inazuma_detail")
    tgrid = wk.build_terrain_mesh(core, sp, height_fn, 7.8, mats["grass"], mats["cliff"], size=1850.0, n=124)

    wk.add_themed_pit_complex(core, sp, mats["plaster"], mats["roof"], mats["purple"], mats["steel"], mats["window"], pagoda=True)
    for gt, side, glen in [(0.015, -1.0, 68.0), (0.09, -1.0, 44.0), (0.91, -1.0, 40.0)]:
        p, fwd, right = sp.sample_at_t(gt)
        gp = p + right * (side * (sp.wall_offset + 14.5))
        gp.z = 0.0
        yaw = math.atan2(fwd.y, fwd.x) - math.pi * 0.5 + (math.pi if side > 0 else 0.0)
        wk.add_themed_grandstand(core, gp, yaw, glen, mats["stone"], mats["steel"], mats["roof"], mats["purple"], pagoda=True)

    # Grand Tenshukaku Castle with deep continuous stone bastion from z=-2..44 (ZERO floating!)
    cm = wk.xf(Vector((castle_c.x, castle_c.y, 0.0)), 0.18)
    core.add_box(mats["stone"], (72.0, 62.0, 46.0), cm @ Matrix.Translation((0, 0, 21.0)), 0.12)
    core.add_box(mats["stone"], (52.0, 44.0, 14.0), cm @ Matrix.Translation((0, 0, 50.0)), 0.14)
    for tier, (tw, td, th, z0) in enumerate([
        (36.0, 28.0, 13.0, 57.0),
        (28.0, 22.0, 12.0, 70.0),
        (20.0, 16.0, 11.0, 82.0),
        (13.0, 11.0, 10.0, 93.0),
    ]):
        core.add_box(mats["plaster"], (tw, td, th), cm @ Matrix.Translation((0, 0, z0 + th * 0.5)), 0.18)
        core.add_box(mats["window"], (tw + 0.4, td * 0.65, 2.8), cm @ Matrix.Translation((0, 0, z0 + th * 0.55)))
        core.add_pagoda_roof(cm, tw, td, z0 + th, 5.2, mats["roof"], mats["gold"])
    core.add_cyl(mats["gold"], 0.9, 0.25, 11.0, 6, cm @ Matrix.Translation((0, 0, 113.5)))

    # 12 Stadium Floodlight towers lining Suzuka-style circuit
    for fi in range(12):
        t = fi / 12.0
        side = -1.0 if fi % 2 == 0 else 1.0
        p, fwd, right = sp.sample_at_t(t)
        fp = p + right * (side * (sp.wall_offset + 9.5))
        if sp.is_on_pit_apron(fp.x, fp.y, 12.0):
            continue
        fz = max(0.0, height_fn(fp.x, fp.y))
        yaw = math.atan2(-side * right.y, -side * right.x) - math.pi * 0.5
        core.add_floodlight_tower(wk.xf(Vector((fp.x, fp.y, fz)), yaw), 22.0, mats["steel"], mats["flood"])

    # High-sky glowing violet Electro lightning arcs (matching track_inazuma.png)
    for li, (lx, ly, lz, lang) in enumerate([
        (sp.center.x - 140.0, sp.center.y + 520.0, 175.0, 0.2),
        (sp.center.x + 190.0, sp.center.y + 460.0, 190.0, -0.4),
        (sp.center.x + 360.0, sp.center.y + 120.0, 165.0, 0.5),
    ]):
        pts = [
            Vector((lx, ly, lz + 95.0)),
            Vector((lx - 18.0, ly + 8.0, lz + 48.0)),
            Vector((lx + 14.0, ly - 5.0, lz + 12.0)),
            Vector((lx - 12.0, ly + 6.0, lz - 36.0)),
            Vector((lx + 6.0, ly, lz - 82.0)),
        ]
        core.add_tube(mats["electro"], pts, [0.9, 1.3, 1.0, 1.2, 0.7], segs=5)

    # 14 Vermilion Torii Gates + 18 Machiya Shrine Houses + 36 Stone Toro Lanterns
    bldg_fps: list[tuple[float, float, float]] = [(castle_c.x, castle_c.y, 68.0)]
    for ti in range(14):
        t = (0.06 + ti * 0.065) % 1.0
        side = -1.0 if ti % 2 == 0 else 1.0
        p, fwd, right = sp.sample_at_t(t)
        tp = p + right * (side * (sp.wall_offset + 18.0))
        if sp.is_on_pit_apron(tp.x, tp.y, 16.0):
            continue
        tz = max(0.0, height_fn(tp.x, tp.y))
        yaw = math.atan2(-side * right.y, -side * right.x) - math.pi * 0.5
        tm = wk.xf(Vector((tp.x, tp.y, tz)), yaw)
        for sx in (-4.2, 4.2):
            mid.add_cyl(mats["vermilion"], 0.55, 0.46, 11.5, 8, tm @ Matrix.Translation((sx, 0, 5.75)))
        mid.add_box(mats["vermilion"], (12.8, 0.9, 1.1), tm @ Matrix.Translation((0, 0, 11.2)))
        mid.add_box(mats["roof"], (13.6, 1.3, 0.65), tm @ Matrix.Translation((0, 0, 12.0)))
        mid.add_box(mats["vermilion"], (10.4, 0.65, 0.75), tm @ Matrix.Translation((0, 0, 8.8)))
        bldg_fps.append((tp.x, tp.y, 10.0))

    for _ in range(18):
        for _att in range(25):
            t = rng.uniform(0.08, 0.88)
            side = rng.choice([-1.0, 1.0])
            p, fwd, right = sp.sample_at_t(t)
            hp = p + right * (side * rng.uniform(28.0, 88.0))
            d, _, _ = sp.nearest_info(hp.x, hp.y)
            if d < sp.wall_offset + 20.0 or sp.is_on_pit_apron(hp.x, hp.y, 18.0):
                continue
            if any(math.hypot(hp.x - bx, hp.y - by) < 16.5 for bx, by, _ in bldg_fps):
                continue
            hz = tgrid.mesh_z(hp.x, hp.y)
            if hz > 38.0:
                continue
            h_bot = tgrid.min_z(hp.x, hp.y, 9.0) - 5.0
            yaw = math.atan2(fwd.y, fwd.x) + rng.choice([0.0, math.pi * 0.5])
            hm = wk.xf(Vector((hp.x, hp.y, hz)), yaw)
            hw, hd, hh = rng.uniform(8.8, 12.8), rng.uniform(7.5, 10.5), rng.uniform(6.5, 10.5)
            wk.add_skirted_base(mid, mats["stone"], hw + 0.6, hd + 0.6, 1.8, h_bot - hz, hm, 0.22)
            mid.add_box(mats["wood"], (hw, hd, hh), hm @ Matrix.Translation((0, 0, 1.8 + hh * 0.5)), 0.24)
            mid.add_box(mats["window"], (hw + 0.3, hd * 0.72, 2.2), hm @ Matrix.Translation((0, 0, 1.8 + hh * 0.52)))
            mid.add_gable_roof(hm, hw, hd, 1.8 + hh, 3.6, mats["roof"], mats["vermilion"], mats["plaster"])
            bldg_fps.append((hp.x, hp.y, 14.0))
            break

    for li in range(36):
        t = li / 36.0
        side = -1.0 if li % 2 == 0 else 1.0
        p, _, right = sp.sample_at_t(t)
        lp = p + right * (side * (sp.wall_offset + 4.2))
        if sp.is_on_pit_apron(lp.x, lp.y, 8.0):
            continue
        lz = max(0.0, height_fn(lp.x, lp.y))
        detail.add_cyl(mats["stone"], 0.42, 0.26, 2.6, 6, wk.xf(Vector((lp.x, lp.y, lz + 1.3))))
        detail.add_box(mats["window"], (0.65, 0.65, 0.75), wk.xf(Vector((lp.x, lp.y, lz + 2.9))))
        detail.add_cyl(mats["stone"], 0.75, 0.12, 0.55, 4, wk.xf(Vector((lp.x, lp.y, lz + 3.55))))

    scatter = {k: [] for k in ["sakura_tree_01", "pine_tree_01", "boulder_01", "shrub_sorrel_01", "fern_02"]}
    for species, count, min_ext, max_h, sc_r, sink in [
        ("sakura_tree_01", 460, 8.0, 58.0, (0.92, 1.58), 0.42),
        ("pine_tree_01", 180, 10.0, 68.0, (0.92, 1.48), 0.42),
        ("boulder_01", 110, 6.5, 62.0, (0.85, 2.2), 0.48),
        ("shrub_sorrel_01", 180, 6.0, 44.0, (0.85, 1.45), 0.16),
        ("fern_02", 180, 5.5, 34.0, (0.88, 1.50), 0.14),
    ]:
        att = 0
        while len(scatter[species]) < count and att < count * 14:
            att += 1
            if species in ("shrub_sorrel_01", "fern_02"):
                t = rng.uniform(0.0, 1.0)
                side = rng.choice([-1.0, 1.0])
                p, _, right = sp.sample_at_t(t)
                pt = p + right * (side * rng.uniform(sp.wall_offset + min_ext, sp.wall_offset + 52.0))
                x, y = pt.x, pt.y
            else:
                a = rng.uniform(0.0, math.tau)
                r = rng.uniform(35.0, 640.0)
                x, y = sp.center.x + math.cos(a) * r, sp.center.y + math.sin(a) * r
            d, _, _ = sp.nearest_info(x, y)
            if d < sp.wall_offset + min_ext or sp.is_on_pit_apron(x, y, 16.0):
                continue
            if any(math.hypot(x - bx, y - by) < br for bx, by, br in bldg_fps):
                continue
            z = height_fn(x, y)
            if z > max_h or z < -0.15:
                continue
            scatter[species].append(wk.to_godot_scatter_entry(x, y, z, rng.uniform(0, math.tau), rng.uniform(*sc_r), sink))

    wk.export_scatter("inazuma", scatter, rng)
    wk.export_world_layers("inazuma", core, mid, detail)
    if preview_dir:
        wk.render_world_previews("inazuma", sp, preview_dir, sky_rgb=(0.24, 0.16, 0.42), sun_energy=2.2, sun_rot_deg=(58.0, -18.0, -35.0), look_target=Vector((castle_c.x, castle_c.y, 48.0)))


# ===========================================================================
# 3. SUMERU FOREST — Akademiya Dome, Astrolabe, Giant Trees & Root Bridges
# ===========================================================================

def build_sumeru_forest(preview_dir: Path | None) -> None:
    print("\n=== BUILDING WORLD: SUMERU FOREST ===")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sp = wk.TrackSpline("sumeru_forest")
    rng = random.Random(202604)
    akad_c = Vector((sp.center.x + 195.0, sp.center.y + 440.0))

    def height_fn(x: float, y: float) -> float:
        d_track, t, lat = sp.nearest_info(x, y)
        if d_track <= sp.wall_offset + 18.0:
            return -0.35
        ramp = wk.smoothstep(sp.wall_offset + 18.0, sp.wall_offset + 52.0, d_track)
        pm = wk.pit_pad_mask(sp, t, lat)
        n = wk.fbm2(x, y)
        h = max(0.0, 6.0 + n * 12.0) * ramp * pm - 0.35 * (1.0 - pm)

        ad = math.hypot((x - akad_c.x) / 145.0, (y - akad_c.y) / 115.0)
        if ad < 1.35:
            h = max(h, wk.smoothstep(1.35, 0.45, ad) * 32.0 * ramp)

        dc = math.hypot(x - sp.center.x, y - sp.center.y)
        r_rel = dc - (sp.r_max + 90.0)
        if r_rel > 0.0:
            u = max(0.0, min(1.0, r_rel / 420.0))
            ang = math.atan2(y - sp.center.y, x - sp.center.x)
            h = max(h, (u ** 1.30) * (128.0 + 34.0 * math.sin(ang * 6.0 - 0.5)))
        return h

    mats = {
        "grass": wk.load_pbr_mat("MW_Grass", wk.GROUND_TEX_ROOT / "ground_sumeru_forest", tint=(0.68, 0.96, 0.58), roughness_fallback=0.92),
        "cliff": wk.load_pbr_mat("MW_Cliff", wk.SHARED_TEX_ROOT / "cliff_rock", tint=(0.74, 0.80, 0.68), roughness_fallback=0.92),
        "stone": wk.load_pbr_mat("MW_Stone", wk.SHARED_TEX_ROOT / "stone_wall", tint=(0.94, 0.90, 0.76), roughness_fallback=0.86),
        "wood": wk.load_pbr_mat("MW_Wood", wk.SHARED_TEX_ROOT / "wood_planks", tint=(0.56, 0.40, 0.24), roughness_fallback=0.88),
        "plaster": wk.load_pbr_mat("MW_Plaster", wk.SHARED_TEX_ROOT / "plaster", tint=(0.95, 0.94, 0.84), roughness_fallback=0.80),
        "dome": wk.make_solid_mat("MW_Dome", (0.12, 0.68, 0.56), roughness=0.40, metallic=0.22),
        "gold": wk.make_solid_mat("MW_Gold", (0.94, 0.76, 0.28), roughness=0.28, metallic=0.82),
        "leaf": wk.make_solid_mat("MW_Leaf", (0.16, 0.54, 0.22), roughness=0.84),
        "water": wk.make_solid_mat("MW_Water", (0.14, 0.68, 0.72), roughness=0.12, metallic=0.28),
        "window": wk.make_solid_mat("MW_Window", (0.94, 1.0, 0.62), roughness=0.25, emission=(0.78, 0.96, 0.44), emission_strength=1.6),
    }

    core = wk.LayerBatch("sumeru_forest_core")
    mid = wk.LayerBatch("sumeru_forest_mid")
    detail = wk.LayerBatch("sumeru_forest_detail")
    tgrid = wk.build_terrain_mesh(core, sp, height_fn, 7.8, mats["grass"], mats["cliff"], size=1850.0, n=124)

    wk.add_themed_pit_complex(core, sp, mats["plaster"], mats["dome"], mats["gold"], mats["wood"], mats["window"])
    for gt, side, glen in [(0.015, -1.0, 62.0), (0.08, -1.0, 42.0)]:
        p, fwd, right = sp.sample_at_t(gt)
        gp = p + right * (side * (sp.wall_offset + 14.5))
        gp.z = 0.0
        yaw = math.atan2(fwd.y, fwd.x) - math.pi * 0.5 + (math.pi if side > 0 else 0.0)
        wk.add_themed_grandstand(core, gp, yaw, glen, mats["stone"], mats["wood"], mats["dome"], mats["gold"])

    # Sumeru Akademiya Sanctuary grounded deeply into ridge with rotating golden Astrolabe!
    ak_z = tgrid.mesh_z(akad_c.x, akad_c.y)
    ak_bot = tgrid.min_z(akad_c.x, akad_c.y, 38.0) - 10.0
    am = wk.xf(Vector((akad_c.x, akad_c.y, ak_z)), -0.35)
    wk.add_skirted_base(core, mats["stone"], 62.0, 42.0, 2.0, ak_bot - ak_z, am, 0.14)
    core.add_box(mats["plaster"], (58.0, 38.0, 18.0), am @ Matrix.Translation((0, 0, 9.0)), 0.14)
    core.add_box(mats["window"], (52.0, 38.4, 5.5), am @ Matrix.Translation((0, 0, 10.5)))
    core.add_onion_dome(am @ Matrix.Translation((0, 0, 18.0)), 14.5, 16.0, mats["dome"], mats["gold"])
    for sx in (-20.0, 20.0):
        core.add_cyl(mats["plaster"], 6.2, 6.2, 26.0, 10, am @ Matrix.Translation((sx, -8.0, 13.0)), 0.18)
        core.add_onion_dome(am @ Matrix.Translation((sx, -8.0, 26.0)), 6.6, 9.0, mats["dome"], mats["gold"])
    astro = core.add_animated_empty("Spin_Astrolabe", am @ Matrix.Translation((0, 0, 46.0)))
    core.add_child_box(astro, "AstroRing1", mats["gold"], (18.0, 1.2, 1.2), Matrix.Rotation(0.35, 4, "Y"))
    core.add_child_box(astro, "AstroRing2", mats["gold"], (1.2, 18.0, 1.2), Matrix.Rotation(-0.35, 4, "X"))

    # 2 Giant overhead rainforest root arches spanning cleanly over road (z >= 18m clearance!)
    for rt in (0.28, 0.71):
        p, fwd, right = sp.sample_at_t(rt)
        yaw = math.atan2(fwd.y, fwd.x) - math.pi * 0.5
        core.add_arch_span(wk.xf(Vector((p.x, p.y, 0.0)), yaw), sp.wall_offset * 2.55, 18.5, 7.2, mats["wood"], n_segs=9)

    # 16 Domed forest pavilions & gazebos
    bldg_fps: list[tuple[float, float, float]] = [(akad_c.x, akad_c.y, 54.0)]
    for _ in range(16):
        for _att in range(25):
            t = rng.uniform(0.08, 0.88)
            side = rng.choice([-1.0, 1.0])
            p, fwd, right = sp.sample_at_t(t)
            hp = p + right * (side * rng.uniform(28.0, 88.0))
            d, _, _ = sp.nearest_info(hp.x, hp.y)
            if d < sp.wall_offset + 20.0 or sp.is_on_pit_apron(hp.x, hp.y, 18.0):
                continue
            if any(math.hypot(hp.x - bx, hp.y - by) < 18.0 for bx, by, _ in bldg_fps):
                continue
            hz = tgrid.mesh_z(hp.x, hp.y)
            if hz > 38.0:
                continue
            h_bot = tgrid.min_z(hp.x, hp.y, 9.0) - 6.0
            hm = wk.xf(Vector((hp.x, hp.y, hz)), rng.uniform(0, math.tau))
            # Authentic Sumeru arched colonnade pavilion (deep sandstone base, 4 pillars, cornice roof, flush low dome!)
            wk.add_skirted_base(mid, mats["stone"], 11.4, 11.4, 1.8, h_bot - hz, hm, 0.20)
            for px in (-4.4, 4.4):
                for py in (-4.4, 4.4):
                    mid.add_box(mats["plaster"], (1.4, 1.4, 7.6), hm @ Matrix.Translation((px, py, 5.6)), 0.22)
            mid.add_box(mats["stone"], (11.6, 11.6, 1.2), hm @ Matrix.Translation((0, 0, 9.8)), 0.20)
            mid.add_box(mats["plaster"], (9.2, 9.2, 1.6), hm @ Matrix.Translation((0, 0, 11.1)), 0.22)
            mid.add_onion_dome(hm @ Matrix.Translation((0, 0, 11.9)), 4.6, 5.2, mats["dome"], mats["gold"])
            bldg_fps.append((hp.x, hp.y, 15.0))
            break

    # Carved timber Sumeru bracket lanterns (buried post + cross-arm + hanging emerald box — NO floating eggs!)
    for li in range(36):
        t = li / 36.0
        side = -1.0 if li % 2 == 0 else 1.0
        p, fwd, right = sp.sample_at_t(t)
        lp = p + right * (side * (sp.wall_offset + 4.8))
        if sp.is_on_pit_apron(lp.x, lp.y, 10.0):
            continue
        lz = tgrid.mesh_z(lp.x, lp.y)
        yaw = math.atan2(-side * right.y, -side * right.x)
        lm = wk.xf(Vector((lp.x, lp.y, lz)), yaw)
        detail.add_cyl(mats["wood"], 0.18, 0.13, 6.4, 6, lm @ Matrix.Translation((0, 0, 1.7)))
        detail.add_box(mats["wood"], (1.35, 0.16, 0.18), lm @ Matrix.Translation((0.55, 0, 4.75)))
        detail.add_box(mats["window"], (0.48, 0.48, 0.68), lm @ Matrix.Translation((1.05, 0, 4.30)))
        detail.add_box(mats["dome"], (0.68, 0.68, 0.20), lm @ Matrix.Translation((1.05, 0, 4.70)))

    scatter = {k: [] for k in ["jungle_canopy_01", "jungle_palm_01", "island_tree_01", "fern_02", "shrub_sorrel_01", "boulder_01", "dandelion_01"]}
    for species, count, min_ext, max_h, sc_r, sink in [
        ("jungle_canopy_01", 240, 10.5, 62.0, (0.95, 1.75), 0.45),
        ("jungle_palm_01", 220, 8.5, 48.0, (0.90, 1.48), 0.38),
        ("island_tree_01", 200, 8.5, 56.0, (0.90, 1.42), 0.42),
        ("fern_02", 260, 5.5, 38.0, (0.95, 1.70), 0.14),
        ("shrub_sorrel_01", 180, 6.0, 42.0, (0.88, 1.50), 0.16),
        ("boulder_01", 100, 6.5, 58.0, (0.85, 2.25), 0.48),
        ("dandelion_01", 100, 5.5, 30.0, (0.90, 1.40), 0.10),
    ]:
        att = 0
        while len(scatter[species]) < count and att < count * 14:
            att += 1
            if species in ("fern_02", "shrub_sorrel_01", "dandelion_01"):
                t = rng.uniform(0.0, 1.0)
                side = rng.choice([-1.0, 1.0])
                p, _, right = sp.sample_at_t(t)
                pt = p + right * (side * rng.uniform(sp.wall_offset + min_ext, sp.wall_offset + 52.0))
                x, y = pt.x, pt.y
            else:
                a = rng.uniform(0.0, math.tau)
                r = rng.uniform(35.0, 620.0)
                x, y = sp.center.x + math.cos(a) * r, sp.center.y + math.sin(a) * r
            d, _, _ = sp.nearest_info(x, y)
            if d < sp.wall_offset + min_ext or sp.is_on_pit_apron(x, y, 16.0):
                continue
            if any(math.hypot(x - bx, y - by) < br for bx, by, br in bldg_fps):
                continue
            z = height_fn(x, y)
            if z > max_h or z < -0.15:
                continue
            scatter[species].append(wk.to_godot_scatter_entry(x, y, z, rng.uniform(0, math.tau), rng.uniform(*sc_r), sink))

    wk.export_scatter("sumeru_forest", scatter, rng)
    wk.export_world_layers("sumeru_forest", core, mid, detail)
    if preview_dir:
        wk.render_world_previews("sumeru_forest", sp, preview_dir, sky_rgb=(0.56, 0.84, 0.72), sun_energy=2.8, look_target=Vector((akad_c.x, akad_c.y, 38.0)))


# ===========================================================================
# 4. SUMERU DESERT — Night Floodlit Bahrain GP, Mausoleum of Deshret, Pyramids
# ===========================================================================

def build_sumeru_desert(preview_dir: Path | None) -> None:
    print("\n=== BUILDING WORLD: SUMERU DESERT ===")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sp = wk.TrackSpline("sumeru_desert")
    rng = random.Random(202605)
    maus_c = Vector((sp.center.x + 170.0, sp.center.y + 520.0))

    def height_fn(x: float, y: float) -> float:
        d_track, t, lat = sp.nearest_info(x, y)
        if d_track <= sp.wall_offset + 18.0:
            return -0.35
        ramp = wk.smoothstep(sp.wall_offset + 18.0, sp.wall_offset + 56.0, d_track)
        pm = wk.pit_pad_mask(sp, t, lat)
        # Sweeping wind-sculpted desert sand dune ridges
        dune = (math.sin(x * 0.011 + y * 0.006) * 0.55 + abs(math.cos(y * 0.009 - x * 0.005)) * 0.45) * 18.0
        h = max(0.0, dune) * ramp * pm - 0.35 * (1.0 - pm)
        dc = math.hypot(x - sp.center.x, y - sp.center.y)
        r_rel = dc - (sp.r_max + 95.0)
        if r_rel > 0.0:
            u = max(0.0, min(1.0, r_rel / 440.0))
            h = max(h, (u ** 1.35) * (95.0 + 30.0 * math.sin(math.atan2(y - sp.center.y, x - sp.center.x) * 5.0)))
        return h

    mats = {
        "grass": wk.load_pbr_mat("MW_Grass", wk.GROUND_TEX_ROOT / "ground_sumeru_desert", tint=(0.98, 0.80, 0.54), roughness_fallback=0.96),
        "cliff": wk.load_pbr_mat("MW_Cliff", wk.SHARED_TEX_ROOT / "cliff_rock", tint=(0.92, 0.72, 0.46), roughness_fallback=0.94),
        "stone": wk.load_pbr_mat("MW_Stone", wk.SHARED_TEX_ROOT / "stone_wall", tint=(0.96, 0.80, 0.52), roughness_fallback=0.88),
        "sand": wk.make_solid_mat("MW_Sand", (0.86, 0.66, 0.40), roughness=0.90),
        "obs": wk.make_solid_mat("MW_Obs", (0.12, 0.13, 0.18), roughness=0.45, metallic=0.35),
        "gold": wk.make_solid_mat("MW_Gold", (0.98, 0.78, 0.28), roughness=0.26, metallic=0.84),
        "cyan": wk.make_solid_mat("MW_Cyan", (0.20, 0.94, 0.96), roughness=0.15, emission=(0.14, 0.90, 0.98), emission_strength=3.8),
        "steel": wk.make_solid_mat("MW_Steel", (0.26, 0.28, 0.34), roughness=0.48, metallic=0.65),
        "flood": wk.make_solid_mat("MW_Flood", (1.0, 0.96, 0.88), roughness=0.1, emission=(1.0, 0.94, 0.82), emission_strength=3.8),
        "window": wk.make_solid_mat("MW_Window", (1.0, 0.80, 0.38), roughness=0.25, emission=(1.0, 0.74, 0.28), emission_strength=1.8),
    }

    core = wk.LayerBatch("sumeru_desert_core")
    mid = wk.LayerBatch("sumeru_desert_mid")
    detail = wk.LayerBatch("sumeru_desert_detail")
    tgrid = wk.build_terrain_mesh(core, sp, height_fn, 6.2, mats["grass"], mats["cliff"], size=1850.0, n=124)

    wk.add_themed_pit_complex(core, sp, mats["stone"], mats["obs"], mats["gold"], mats["steel"], mats["window"])
    for gt, side, glen in [(0.015, -1.0, 68.0), (0.085, -1.0, 44.0)]:
        p, fwd, right = sp.sample_at_t(gt)
        gp = p + right * (side * (sp.wall_offset + 14.5))
        gp.z = 0.0
        yaw = math.atan2(fwd.y, fwd.x) - math.pi * 0.5 + (math.pi if side > 0 else 0.0)
        wk.add_themed_grandstand(core, gp, yaw, glen, mats["stone"], mats["steel"], mats["obs"], mats["gold"])

    # Colossal Mausoleum of King Deshret (deeply buried base pyramid + hovering inverted pyramid + spinning cyan crystal!)
    mc_bot = tgrid.min_z(maus_c.x, maus_c.y, 78.0) - 14.0
    mm = wk.xf(Vector((maus_c.x, maus_c.y, 0.0)), 0.0)
    wk.add_skirted_base(core, mats["stone"], 112.0, 112.0, 4.0, mc_bot, mm, 0.08)
    core.add_cyl(mats["stone"], 76.0, 12.0, 56.0, 4, mm @ Matrix.Translation((0, 0, 26.0)) @ Matrix.Rotation(math.pi * 0.25, 4, "Z"), 0.08)
    core.add_cyl(mats["obs"], 62.0, 10.0, 44.0, 4, mm @ Matrix.Translation((0, 0, 98.0)) @ Matrix.Rotation(math.pi, 4, "X") @ Matrix.Rotation(math.pi * 0.25, 4, "Z"), 0.08)
    core.add_cyl(mats["gold"], 64.0, 62.0, 3.2, 4, mm @ Matrix.Translation((0, 0, 118.0)) @ Matrix.Rotation(math.pi * 0.25, 4, "Z"), 0.1)
    core_hub = core.add_animated_empty("Spin_DeshretCore", mm @ Matrix.Translation((0, 0, 66.0)))
    core.add_child_cone(core_hub, "DeshretCrystalTop", mats["cyan"], 7.5, 0.4, 12.0, 4, Matrix.Translation((0, 0, 6.0)))
    core.add_child_cone(core_hub, "DeshretCrystalBot", mats["cyan"], 7.5, 0.4, 12.0, 4, Matrix.Translation((0, 0, -6.0)) @ Matrix.Rotation(math.pi, 4, "X"))

    # 2 Great Pyramids buried deeply into sloping dunes (ZERO floating corners!)
    for px, py, pr, ph in [
        (sp.center.x - 240.0, sp.center.y + 440.0, 74.0, 72.0),
        (sp.center.x - 390.0, sp.center.y + 240.0, 52.0, 50.0),
    ]:
        pz = tgrid.mesh_z(px, py)
        p_bot = tgrid.min_z(px, py, pr) - 16.0
        pm = wk.xf(Vector((px, py, pz)), 0.2)
        wk.add_skirted_base(core, mats["stone"], pr * 1.48, pr * 1.48, 2.0, p_bot - pz, pm, 0.08)
        core.add_cyl(mats["stone"], pr, 8.0, ph * 0.85, 4, pm @ Matrix.Translation((0, 0, ph * 0.42)) @ Matrix.Rotation(math.pi * 0.25, 4, "Z"), 0.08)
        core.add_cyl(mats["gold"], 8.5, 0.4, ph * 0.18, 4, pm @ Matrix.Translation((0, 0, ph * 0.92)) @ Matrix.Rotation(math.pi * 0.25, 4, "Z"), 0.2)

    # 16 Bahrain-style stadium floodlight towers
    for fi in range(16):
        t = fi / 16.0
        side = -1.0 if fi % 2 == 0 else 1.0
        p, _, right = sp.sample_at_t(t)
        fp = p + right * (side * (sp.wall_offset + 9.0))
        if sp.is_on_pit_apron(fp.x, fp.y, 12.0):
            continue
        fz = max(0.0, height_fn(fp.x, fp.y))
        yaw = math.atan2(-side * right.y, -side * right.x) - math.pi * 0.5
        core.add_floodlight_tower(wk.xf(Vector((fp.x, fp.y, fz)), yaw), 22.0, mats["steel"], mats["flood"])

    # 12 Glowing cyan-inscribed Obelisks + 12 Sandstone ruin archways
    bldg_fps: list[tuple[float, float, float]] = [(maus_c.x, maus_c.y, 82.0)]
    for oi in range(12):
        t = (0.07 + oi * 0.075) % 1.0
        side = -1.0 if oi % 2 == 0 else 1.0
        p, fwd, right = sp.sample_at_t(t)
        op = p + right * (side * (sp.wall_offset + rng.uniform(22.0, 56.0)))
        if sp.is_on_pit_apron(op.x, op.y, 16.0):
            continue
        oz = tgrid.mesh_z(op.x, op.y)
        o_bot = tgrid.min_z(op.x, op.y, 5.0) - 5.0
        om = wk.xf(Vector((op.x, op.y, oz)), rng.uniform(0, math.tau))
        wk.add_skirted_base(mid, mats["stone"], 5.6, 5.6, 1.5, o_bot - oz, om, 0.18)
        mid.add_cyl(mats["obs"], 2.4, 1.3, 18.0, 4, om @ Matrix.Translation((0, 0, 9.0)), 0.16)
        mid.add_cyl(mats["cyan"], 1.35, 0.2, 4.2, 4, om @ Matrix.Translation((0, 0, 20.1)), 0.2)
        bldg_fps.append((op.x, op.y, 8.0))

    # Glowing desert fire braziers lining the night-race circuit
    for bi in range(32):
        t = bi / 32.0
        side = -1.0 if bi % 2 == 0 else 1.0
        p, _, right = sp.sample_at_t(t)
        bp = p + right * (side * (sp.wall_offset + 4.4))
        if sp.is_on_pit_apron(bp.x, bp.y, 8.0):
            continue
        bz = max(0.0, height_fn(bp.x, bp.y))
        detail.add_cyl(mats["stone"], 0.65, 0.42, 2.2, 6, wk.xf(Vector((bp.x, bp.y, bz + 1.1))))
        detail.add_icosphere(mats["window"], 0.52, (1, 1, 1.3), wk.xf(Vector((bp.x, bp.y, bz + 2.5))), subdiv=1, crag=0.1)

    scatter = {k: [] for k in ["red_boulder_01", "boulder_01", "jungle_palm_01", "shrub_sorrel_01", "wine_barrel_01"]}
    for species, count, min_ext, max_h, sc_r, sink in [
        ("red_boulder_01", 240, 6.5, 58.0, (0.90, 2.55), 0.52),
        ("boulder_01", 100, 6.5, 58.0, (0.85, 2.15), 0.48),
        ("jungle_palm_01", 160, 8.5, 24.0, (0.85, 1.35), 0.38),
        ("shrub_sorrel_01", 180, 6.0, 32.0, (0.80, 1.35), 0.16),
        ("wine_barrel_01", 80, 6.0, 22.0, (0.95, 1.15), 0.08),
    ]:
        att = 0
        while len(scatter[species]) < count and att < count * 14:
            att += 1
            if species in ("shrub_sorrel_01", "wine_barrel_01"):
                t = rng.uniform(0.0, 1.0)
                side = rng.choice([-1.0, 1.0])
                p, _, right = sp.sample_at_t(t)
                pt = p + right * (side * rng.uniform(sp.wall_offset + min_ext, sp.wall_offset + 48.0))
                x, y = pt.x, pt.y
            else:
                a = rng.uniform(0.0, math.tau)
                r = rng.uniform(35.0, 620.0)
                x, y = sp.center.x + math.cos(a) * r, sp.center.y + math.sin(a) * r
            d, _, _ = sp.nearest_info(x, y)
            if d < sp.wall_offset + min_ext or sp.is_on_pit_apron(x, y, 16.0):
                continue
            if any(math.hypot(x - bx, y - by) < br for bx, by, br in bldg_fps):
                continue
            z = height_fn(x, y)
            if z > max_h or z < -0.15:
                continue
            scatter[species].append(wk.to_godot_scatter_entry(x, y, z, rng.uniform(0, math.tau), rng.uniform(*sc_r), sink))

    wk.export_scatter("sumeru_desert", scatter, rng)
    wk.export_world_layers("sumeru_desert", core, mid, detail)
    if preview_dir:
        wk.render_world_previews("sumeru_desert", sp, preview_dir, sky_rgb=(0.08, 0.11, 0.20), sun_energy=1.6, look_target=Vector((maus_c.x, maus_c.y, 48.0)))


def main() -> None:
    args = parse_args()
    pdir = Path(args.preview_dir) if args.preview_dir else None
    only = {s.strip() for s in args.only.split(",") if s.strip()}
    for wid, fn in [
        ("liyue", build_liyue),
        ("inazuma", build_inazuma),
        ("sumeru_forest", build_sumeru_forest),
        ("sumeru_desert", build_sumeru_desert),
    ]:
        if not only or wid in only:
            fn(pdir)


if __name__ == "__main__":
    main()
