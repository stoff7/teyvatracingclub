"""Full-world Blender 5.2 builder — Batch 2:
  - fontaine   (Beaux-Arts rainy street circuit, Palais Mermonia + waterfalls, aqueduct, Parisian townhouses)
  - natlan     (Sunset red-rock volcanic canyon, lava chasm, canyon arches, tribal grandstands & totems)
  - nodkrai    (Arctic dawn fjord, lighthouses with rotating beams, research station, drifting icebergs)
  - snezhnaya  (Imperial winter night, Zapolyarny Cathedral with 9 onion domes, snow overpass, floodlights)

Usage:
  blender -b -P tools/blender/build_worlds_batch2.py -- --preview-dir /tmp/worlds_prev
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
# 5. FONTAINE — Palais Mermonia, Waterfalls, Aqueduct & Parisian Boulevards
# ===========================================================================

def build_fontaine(preview_dir: Path | None) -> None:
    print("\n=== BUILDING WORLD: FONTAINE ===")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sp = wk.TrackSpline("fontaine")
    rng = random.Random(202606)

    canal_c = Vector((sp.center.x - 190.0, sp.center.y + 420.0))
    canal_rx, canal_ry = 240.0, 180.0

    def canal_factor(x: float, y: float) -> float:
        d = math.hypot((x - canal_c.x) / canal_rx, (y - canal_c.y) / canal_ry)
        if d >= 1.0:
            return 0.0
        dt, _, _ = sp.nearest_info(x, y)
        if dt < sp.wall_offset + 18.0:
            return 0.0
        return wk.smoothstep(1.0, 0.72, d)

    def height_fn(x: float, y: float) -> float:
        d_track, t, lat = sp.nearest_info(x, y)
        if d_track <= sp.wall_offset + 18.0:
            return -0.35
        ramp = wk.smoothstep(sp.wall_offset + 18.0, sp.wall_offset + 52.0, d_track)
        pm = wk.pit_pad_mask(sp, t, lat)
        h = max(0.0, 2.0 + wk.fbm2(x, y) * 5.0) * ramp * pm - 0.35 * (1.0 - pm)
        dc = math.hypot(x - sp.center.x, y - sp.center.y)
        r_rel = dc - (sp.r_max + 150.0)
        if r_rel > 0.0:
            u = max(0.0, min(1.0, r_rel / 420.0))
            h = max(h, (u ** 1.35) * 95.0)
        cf = canal_factor(x, y)
        if cf > 0.0:
            h = h * (1.0 - cf) + (-3.2) * cf
        return h

    mats = {
        "grass": wk.load_pbr_mat("MW_Grass", wk.GROUND_TEX_ROOT / "ground_fontaine", tint=(0.86, 0.89, 0.94), roughness_fallback=0.72),
        "cliff": wk.load_pbr_mat("MW_Cliff", wk.SHARED_TEX_ROOT / "cliff_rock", tint=(0.76, 0.80, 0.86), roughness_fallback=0.88),
        "stone": wk.load_pbr_mat("MW_Stone", wk.SHARED_TEX_ROOT / "stone_wall", tint=(0.94, 0.92, 0.88), roughness_fallback=0.78),
        "plaster": wk.load_pbr_mat("MW_Plaster", wk.SHARED_TEX_ROOT / "plaster", tint=(0.95, 0.94, 0.90), roughness_fallback=0.76),
        "dome": wk.make_solid_mat("MW_Dome", (0.28, 0.62, 0.60), roughness=0.40, metallic=0.28),
        "slate": wk.make_solid_mat("MW_Slate", (0.20, 0.25, 0.34), roughness=0.52),
        "blue": wk.make_solid_mat("MW_Blue", (0.16, 0.38, 0.78), roughness=0.50),
        "gold": wk.make_solid_mat("MW_Gold", (0.94, 0.78, 0.34), roughness=0.28, metallic=0.78),
        "water": wk.make_solid_mat("MW_Water", (0.18, 0.56, 0.78), roughness=0.10, metallic=0.35),
        "foam": wk.make_solid_mat("MW_Foam", (0.86, 0.95, 1.0), roughness=0.22, emission=(0.74, 0.90, 1.0), emission_strength=0.9),
        "window": wk.make_solid_mat("MW_Window", (1.0, 0.88, 0.56), roughness=0.25, emission=(1.0, 0.82, 0.42), emission_strength=1.7),
    }

    core = wk.LayerBatch("fontaine_core")
    mid = wk.LayerBatch("fontaine_mid")
    detail = wk.LayerBatch("fontaine_detail")
    tgrid = wk.build_terrain_mesh(
        core, sp, height_fn, 7.5, mats["grass"], mats["cliff"],
        water_rect=(canal_c.x - canal_rx, canal_c.y - canal_ry, canal_c.x + canal_rx, canal_c.y + canal_ry),
        water_z=-0.04, water_mat=mats["water"], size=1800.0, n=120,
    )

    wk.add_themed_pit_complex(core, sp, mats["plaster"], mats["slate"], mats["blue"], mats["stone"], mats["window"])
    for gt, side, glen in [(0.015, -1.0, 62.0), (0.09, -1.0, 42.0)]:
        p, fwd, right = sp.sample_at_t(gt)
        gp = p + right * (side * (sp.wall_offset + 13.5))
        gp.z = 0.0
        yaw = math.atan2(fwd.y, fwd.x) - math.pi * 0.5 + (math.pi if side > 0 else 0.0)
        wk.add_themed_grandstand(core, gp, yaw, glen, mats["stone"], mats["slate"], mats["blue"])

    # Palais Mermonia across canal (deep foundation into canal bed z=-6m!)
    pm = wk.xf(Vector((canal_c.x, canal_c.y + 115.0, 0.0)), 0.0)
    wk.add_skirted_base(core, mats["stone"], 96.0, 40.0, 6.0, -6.0, pm, 0.14)
    core.add_box(mats["plaster"], (92.0, 36.0, 34.0), pm @ Matrix.Translation((0, 0, 17.0)), 0.14)
    core.add_box(mats["window"], (82.0, 36.6, 5.5), pm @ Matrix.Translation((0, 0, 22.0)))
    core.add_onion_dome(pm @ Matrix.Translation((0, 0, 34.0)), 17.0, 18.0, mats["dome"], mats["gold"])
    for sx in (-30.0, 30.0):
        core.add_onion_dome(pm @ Matrix.Translation((sx, 0, 34.0)), 8.5, 9.0, mats["dome"], mats["gold"])
        # Twin glowing foamy waterfalls pouring through arches into canal!
        core.add_box(mats["foam"], (8.5, 1.4, 19.0), pm @ Matrix.Translation((sx * 0.58, -18.5, 9.5)))

    # Towering background stone Aqueduct spanning the skyline
    aq_m = wk.xf(Vector((sp.center.x + 145.0, sp.center.y + 520.0, 0.0)), -0.18)
    for ai in range(9):
        ax = -160.0 + ai * 40.0
        core.add_box(mats["stone"], (8.5, 10.5, 48.0), aq_m @ Matrix.Translation((ax, 0, 24.0)), 0.12)
        core.add_box(mats["stone"], (38.0, 11.2, 7.5), aq_m @ Matrix.Translation((ax, 0, 48.5)), 0.12)
        core.add_box(mats["stone"], (38.0, 10.2, 5.0), aq_m @ Matrix.Translation((ax, 0, 28.0)), 0.12)

    # 34 Dense Parisian Beaux-Arts townhouses lining the Monaco street circuit
    bldg_fps: list[tuple[float, float, float]] = [(canal_c.x, canal_c.y + 115.0, 56.0)]
    placed = 0
    for ti in range(42):
        if placed >= 34:
            break
        t = (0.04 + ti * 0.0225) % 1.0
        side = -1.0 if ti % 2 == 0 else 1.0
        p, fwd, right = sp.sample_at_t(t)
        hp = p + right * (side * (sp.wall_offset + 16.5 + (ti % 3) * 6.0))
        d, _, _ = sp.nearest_info(hp.x, hp.y)
        if d < sp.wall_offset + 13.0 or sp.is_on_pit_apron(hp.x, hp.y, 14.0) or canal_factor(hp.x, hp.y) > 0.0:
            continue
        if any(math.hypot(hp.x - bx, hp.y - by) < 16.5 for bx, by, _ in bldg_fps):
            continue
        hz = tgrid.mesh_z(hp.x, hp.y)
        h_bot = tgrid.min_z(hp.x, hp.y, 12.0) - 6.0
        yaw = math.atan2(fwd.y, fwd.x)
        hm = wk.xf(Vector((hp.x, hp.y, hz)), yaw)
        hw, hd, hh = rng.uniform(14.0, 20.0), rng.uniform(11.0, 14.0), rng.uniform(18.0, 28.0)
        wk.add_skirted_base(mid, mats["stone"], hw + 0.6, hd + 0.6, 2.0, h_bot - hz, hm, 0.18)
        mid.add_box(mats["plaster"], (hw, hd, hh), hm @ Matrix.Translation((0, 0, hh * 0.5)), 0.16)
        mid.add_box(mats["slate"], (hw + 0.8, hd + 0.8, 5.2), hm @ Matrix.Translation((0, 0, hh + 2.6)), 0.22)
        mid.add_box(mats["window"], (hw * 0.82, hd + 0.35, 3.0), hm @ Matrix.Translation((0, 0, hh * 0.42)))
        mid.add_box(mats["window"], (hw * 0.82, hd + 0.35, 3.0), hm @ Matrix.Translation((0, 0, hh * 0.72)))
        mid.add_box(mats["blue"] if ti % 2 == 0 else mats["dome"], (hw * 0.86, 1.8, 0.55), hm @ Matrix.Translation((0, -side * (hd * 0.5 + 0.75), 3.6)))
        bldg_fps.append((hp.x, hp.y, 13.5))
        placed += 1

    # 48 Ornate glowing golden Fontaine street lamps lining the quay
    for li in range(48):
        t = li / 48.0
        side = -1.0 if li % 2 == 0 else 1.0
        p, _, right = sp.sample_at_t(t)
        lp = p + right * (side * (sp.wall_offset + 3.6))
        if sp.is_on_pit_apron(lp.x, lp.y, 8.0) or canal_factor(lp.x, lp.y) > 0.0:
            continue
        detail.add_cyl(mats["slate"], 0.18, 0.11, 6.2, 6, wk.xf(Vector((lp.x, lp.y, 3.1))))
        detail.add_icosphere(mats["window"], 0.48, (1, 1, 1.2), wk.xf(Vector((lp.x, lp.y, 6.5))), subdiv=1, crag=0.0)

    scatter = {k: [] for k in ["tree_small_02", "island_tree_01", "shrub_sorrel_01", "dandelion_01", "boulder_01"]}
    for species, count, min_ext, sc_r, sink in [
        ("tree_small_02", 200, 9.0, (0.88, 1.32), 0.18),
        ("island_tree_01", 140, 10.5, (0.88, 1.32), 0.22),
        ("shrub_sorrel_01", 160, 4.5, (0.85, 1.35), 0.10),
        ("dandelion_01", 100, 3.2, (0.85, 1.30), 0.04),
        ("boulder_01", 80, 6.0, (0.75, 1.85), 0.30),
    ]:
        att = 0
        while len(scatter[species]) < count and att < count * 14:
            att += 1
            a = rng.uniform(0.0, math.tau)
            r = rng.uniform(35.0, 560.0)
            x, y = sp.center.x + math.cos(a) * r, sp.center.y + math.sin(a) * r
            d, _, _ = sp.nearest_info(x, y)
            if d < sp.wall_offset + min_ext or sp.is_on_pit_apron(x, y, 16.0) or canal_factor(x, y) > 0.0:
                continue
            if any(math.hypot(x - bx, y - by) < br for bx, by, br in bldg_fps):
                continue
            z = height_fn(x, y)
            if z > 48.0 or z < -0.15:
                continue
            scatter[species].append(wk.to_godot_scatter_entry(x, y, z, rng.uniform(0, math.tau), rng.uniform(*sc_r), sink))

    wk.export_scatter("fontaine", scatter, rng)
    wk.export_world_layers("fontaine", core, mid, detail)
    if preview_dir:
        wk.render_world_previews("fontaine", sp, preview_dir, sky_rgb=(0.54, 0.64, 0.78), sun_energy=2.2, look_target=Vector((canal_c.x, canal_c.y + 80.0, 26.0)))


# ===========================================================================
# 6. NATLAN — Red-Rock Volcanic Canyon, Lava Chasm, Arches & Tribal Stands
# ===========================================================================

def build_natlan(preview_dir: Path | None) -> None:
    print("\n=== BUILDING WORLD: NATLAN ===")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sp = wk.TrackSpline("natlan")
    rng = random.Random(202607)

    # Dramatic glowing molten-lava canyon chasm curving west of Turn 1
    lava_c = Vector((sp.center.x + 25.0, sp.center.y + 40.0))

    # Smooth continuous stratified canyon terrain (ZERO math.floor cracks or jagged overlaps!)
    def height_fn(x: float, y: float) -> float:
        d_track, t, lat = sp.nearest_info(x, y)
        if d_track <= sp.wall_offset + 18.0:
            return -0.35
        ramp = wk.smoothstep(sp.wall_offset + 18.0, sp.wall_offset + 56.0, d_track)
        pm = wk.pit_pad_mask(sp, t, lat)
        n = wk.fbm2(x, y)
        raw_h = max(0.0, 6.5 + n * 14.0)
        strata = raw_h + math.sin(raw_h * 0.55) * 1.4
        h = strata * ramp * pm - 0.35 * (1.0 - pm)

        # Deep molten lava gorge tucked strictly inside center infield (clear of track by >= 32m!)
        gd = math.hypot((x - lava_c.x) / 52.0, (y - lava_c.y) / 118.0)
        if gd < 1.15 and d_track > sp.wall_offset + 32.0:
            gt = wk.smoothstep(1.15, 0.55, gd)
            h = h * (1.0 - gt) + (-15.0) * gt

        # Smooth majestic red-rock mesa cliffs surrounding canyon ring
        dc = math.hypot(x - sp.center.x, y - sp.center.y)
        r_rel = dc - (sp.r_max + 95.0)
        if r_rel > 0.0:
            u = max(0.0, min(1.0, r_rel / 380.0))
            ang = math.atan2(y - sp.center.y, x - sp.center.x)
            h = max(h, (u ** 1.32) * (118.0 + 32.0 * math.sin(ang * 5.0 + 0.3)))
        return h

    mats = {
        "grass": wk.load_pbr_mat("MW_Grass", wk.GROUND_TEX_ROOT / "ground_natlan", tint=(0.98, 0.62, 0.44), roughness_fallback=0.94),
        "cliff": wk.load_pbr_mat("MW_Cliff", wk.SHARED_TEX_ROOT / "cliff_rock", tint=(0.92, 0.46, 0.30), roughness_fallback=0.92),
        "stone": wk.load_pbr_mat("MW_Stone", wk.SHARED_TEX_ROOT / "stone_wall", tint=(0.86, 0.48, 0.34), roughness_fallback=0.88),
        "obs": wk.make_solid_mat("MW_Obs", (0.14, 0.12, 0.16), roughness=0.45),
        "gold": wk.make_solid_mat("MW_Gold", (0.98, 0.72, 0.22), roughness=0.30, metallic=0.72),
        "crimson": wk.make_solid_mat("MW_Crimson", (0.86, 0.20, 0.16), roughness=0.62),
        "teal": wk.make_solid_mat("MW_Teal", (0.16, 0.72, 0.70), roughness=0.58),
        "lava": wk.make_solid_mat("MW_Lava", (1.0, 0.34, 0.06), roughness=0.25, emission=(1.0, 0.36, 0.05), emission_strength=4.2),
        "window": wk.make_solid_mat("MW_Window", (1.0, 0.78, 0.34), roughness=0.25, emission=(1.0, 0.62, 0.18), emission_strength=2.2),
    }

    core = wk.LayerBatch("natlan_core")
    mid = wk.LayerBatch("natlan_mid")
    detail = wk.LayerBatch("natlan_detail")
    tgrid = wk.build_terrain_mesh(
        core, sp, height_fn, 8.2, mats["grass"], mats["cliff"],
        water_rect=(lava_c.x - 42.0, lava_c.y - 98.0, lava_c.x + 42.0, lava_c.y + 98.0),
        water_z=-9.5, water_mat=mats["lava"], size=1850.0, n=124,
    )

    wk.add_themed_pit_complex(core, sp, mats["stone"], mats["crimson"], mats["gold"], mats["obs"], mats["window"])
    for gt, side, glen in [(0.015, -1.0, 64.0), (0.085, -1.0, 44.0)]:
        p, fwd, right = sp.sample_at_t(gt)
        gp = p + right * (side * (sp.wall_offset + 14.5))
        gp.z = 0.0
        yaw = math.atan2(fwd.y, fwd.x) - math.pi * 0.5 + (math.pi if side > 0 else 0.0)
        wk.add_themed_grandstand(core, gp, yaw, glen, mats["stone"], mats["obs"], mats["crimson"], mats["gold"], pagoda=True)

    # 2 Monumental Natural Red-Rock Canyon Arches spanning cleanly high over track (z >= 22m!)
    for at in (0.32, 0.74):
        p, fwd, right = sp.sample_at_t(at)
        yaw = math.atan2(fwd.y, fwd.x) - math.pi * 0.5
        core.add_arch_span(wk.xf(Vector((p.x, p.y, 0.0)), yaw), sp.wall_offset * 2.75, 22.0, 9.5, mats["cliff"], n_segs=9)

    # 18 Carved Obsidian Totems with glowing Pyro braziers + 12 tribal canyon lodges
    bldg_fps: list[tuple[float, float, float]] = []
    for ti in range(18):
        t = (0.05 + ti * 0.05) % 1.0
        side = -1.0 if ti % 2 == 0 else 1.0
        p, _, right = sp.sample_at_t(t)
        tp = p + right * (side * (sp.wall_offset + rng.uniform(14.0, 38.0)))
        if sp.is_on_pit_apron(tp.x, tp.y, 14.0):
            continue
        tz = max(0.0, height_fn(tp.x, tp.y))
        tm = wk.xf(Vector((tp.x, tp.y, tz - 0.3)), rng.uniform(0, math.tau))
        mid.add_box(mats["obs"], (2.2, 2.2, 11.0), tm @ Matrix.Translation((0, 0, 5.5)), 0.2)
        mid.add_box(mats["teal"] if ti % 2 == 0 else mats["crimson"], (2.6, 2.6, 1.4), tm @ Matrix.Translation((0, 0, 8.2)))
        mid.add_icosphere(mats["lava"], 1.15, (1, 1, 1.25), tm @ Matrix.Translation((0, 0, 11.6)), subdiv=1, crag=0.1)
        bldg_fps.append((tp.x, tp.y, 6.0))

    for _ in range(12):
        for _att in range(25):
            t = rng.uniform(0.10, 0.88)
            side = rng.choice([-1.0, 1.0])
            p, fwd, right = sp.sample_at_t(t)
            hp = p + right * (side * rng.uniform(32.0, 88.0))
            d, _, _ = sp.nearest_info(hp.x, hp.y)
            if d < sp.wall_offset + 22.0 or sp.is_on_pit_apron(hp.x, hp.y, 18.0):
                continue
            hz = tgrid.mesh_z(hp.x, hp.y)
            if hz < -1.0 or hz > 44.0:
                continue
            h_bot = tgrid.min_z(hp.x, hp.y, 10.0) - 7.0
            hm = wk.xf(Vector((hp.x, hp.y, hz)), math.atan2(fwd.y, fwd.x))
            wk.add_skirted_base(mid, mats["stone"], 12.2, 9.8, 2.0, h_bot - hz, hm, 0.20)
            mid.add_box(mats["stone"], (12.0, 9.5, 7.5), hm @ Matrix.Translation((0, 0, 3.75)), 0.2)
            mid.add_box(mats["window"], (12.3, 6.5, 2.4), hm @ Matrix.Translation((0, 0, 4.2)))
            mid.add_pagoda_roof(hm, 12.2, 9.8, 7.5, 4.8, mats["crimson"], mats["gold"])
            bldg_fps.append((hp.x, hp.y, 14.0))
            break

    scatter = {k: [] for k in ["red_boulder_01", "boulder_01", "jungle_palm_01", "autumn_tree_01", "shrub_sorrel_01", "fern_02"]}
    for species, count, min_ext, max_h, sc_r, sink in [
        ("red_boulder_01", 300, 5.0, 64.0, (0.90, 2.75), 0.38),
        ("boulder_01", 120, 6.0, 62.0, (0.85, 2.35), 0.35),
        ("jungle_palm_01", 160, 8.0, 42.0, (0.88, 1.38), 0.20),
        ("autumn_tree_01", 140, 8.5, 48.0, (0.90, 1.42), 0.22),
        ("shrub_sorrel_01", 140, 4.0, 38.0, (0.82, 1.42), 0.10),
        ("fern_02", 100, 3.2, 30.0, (0.88, 1.48), 0.06),
    ]:
        att = 0
        while len(scatter[species]) < count and att < count * 14:
            att += 1
            a = rng.uniform(0.0, math.tau)
            r = rng.uniform(35.0, 620.0)
            x, y = sp.center.x + math.cos(a) * r, sp.center.y + math.sin(a) * r
            d, _, _ = sp.nearest_info(x, y)
            if d < sp.wall_offset + min_ext or sp.is_on_pit_apron(x, y, 16.0):
                continue
            if any(math.hypot(x - bx, y - by) < br for bx, by, br in bldg_fps):
                continue
            z = height_fn(x, y)
            if z < -0.5 or z > max_h:
                continue
            scatter[species].append(wk.to_godot_scatter_entry(x, y, z, rng.uniform(0, math.tau), rng.uniform(*sc_r), sink))

    wk.export_scatter("natlan", scatter, rng)
    wk.export_world_layers("natlan", core, mid, detail)
    if preview_dir:
        wk.render_world_previews("natlan", sp, preview_dir, sky_rgb=(0.94, 0.56, 0.30), sun_energy=3.2, sun_rot_deg=(62.0, 16.0, 40.0))


# ===========================================================================
# 7. NOD-KRAI — Arctic Dawn Fjord, Lighthouses, Research Station & Icebergs
# ===========================================================================

def build_nodkrai(preview_dir: Path | None) -> None:
    print("\n=== BUILDING WORLD: NOD-KRAI ===")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sp = wk.TrackSpline("nodkrai")
    rng = random.Random(202608)

    sea_c = Vector((sp.center.x - 420.0, sp.center.y + 380.0))
    sea_rx, sea_ry = 460.0, 560.0

    def sea_factor(x: float, y: float) -> float:
        d = math.hypot((x - sea_c.x) / sea_rx, (y - sea_c.y) / sea_ry)
        if d >= 1.0:
            return 0.0
        dt, _, _ = sp.nearest_info(x, y)
        if dt < sp.wall_offset + 22.0:
            return 0.0
        return wk.smoothstep(1.0, 0.72, d)

    def height_fn(x: float, y: float) -> float:
        d_track, t, lat = sp.nearest_info(x, y)
        if d_track <= sp.wall_offset + 18.0:
            return -0.35
        ramp = wk.smoothstep(sp.wall_offset + 18.0, sp.wall_offset + 52.0, d_track)
        pm = wk.pit_pad_mask(sp, t, lat)
        n = wk.fbm2(x, y)
        h = max(0.0, 5.5 + n * 12.0) * ramp * pm - 0.35 * (1.0 - pm)
        dc = math.hypot(x - sp.center.x, y - sp.center.y)
        r_rel = dc - (sp.r_max + 115.0)
        if r_rel > 0.0 and sea_factor(x, y) < 0.1:
            u = max(0.0, min(1.0, r_rel / 430.0))
            ang = math.atan2(y - sp.center.y, x - sp.center.x)
            h = max(h, (u ** 1.32) * (145.0 + 44.0 * math.sin(ang * 5.0 - 0.8)))
        sf = sea_factor(x, y)
        if sf > 0.0:
            h = h * (1.0 - sf) + (-5.0) * sf
        return h

    mats = {
        "grass": wk.load_pbr_mat("MW_Grass", wk.GROUND_TEX_ROOT / "ground_nodkrai", tint=(0.76, 0.84, 0.92), roughness_fallback=0.86),
        "cliff": wk.load_pbr_mat("MW_Cliff", wk.SHARED_TEX_ROOT / "cliff_rock", tint=(0.50, 0.56, 0.66), roughness_fallback=0.90),
        "steel": wk.make_solid_mat("MW_Steel", (0.34, 0.42, 0.50), roughness=0.45, metallic=0.68),
        "white": wk.make_solid_mat("MW_White", (0.90, 0.94, 0.98), roughness=0.68),
        "ice": wk.make_solid_mat("MW_Ice", (0.68, 0.88, 0.98), roughness=0.22, metallic=0.18),
        "water": wk.make_solid_mat("MW_Water", (0.08, 0.24, 0.36), roughness=0.14, metallic=0.38),
        "beacon": wk.make_solid_mat("MW_Beacon", (0.58, 0.96, 1.0), roughness=0.1, emission=(0.48, 0.92, 1.0), emission_strength=4.0),
        "window": wk.make_solid_mat("MW_Window", (1.0, 0.86, 0.52), roughness=0.25, emission=(1.0, 0.78, 0.38), emission_strength=2.0),
    }

    core = wk.LayerBatch("nodkrai_core")
    mid = wk.LayerBatch("nodkrai_mid")
    detail = wk.LayerBatch("nodkrai_detail")
    tgrid = wk.build_terrain_mesh(
        core, sp, height_fn, 7.6, mats["grass"], mats["cliff"],
        water_rect=(sea_c.x - sea_rx, sea_c.y - sea_ry, sea_c.x + sea_rx, sea_c.y + sea_ry),
        water_z=-0.06, water_mat=mats["water"], size=1850.0, n=124,
    )

    wk.add_themed_pit_complex(core, sp, mats["white"], mats["steel"], mats["beacon"], mats["steel"], mats["window"])
    for gt, side, glen in [(0.015, -1.0, 62.0), (0.085, -1.0, 42.0)]:
        p, fwd, right = sp.sample_at_t(gt)
        gp = p + right * (side * (sp.wall_offset + 14.5))
        gp.z = 0.0
        yaw = math.atan2(fwd.y, fwd.x) - math.pi * 0.5 + (math.pi if side > 0 else 0.0)
        wk.add_themed_grandstand(core, gp, yaw, glen, mats["cliff"], mats["steel"], mats["steel"])

    # 2 Coastal Arctic Lighthouses with rotating glowing beacon beams!
    for idx, (lx, ly) in enumerate([
        (sp.center.x - 160.0, sp.center.y + 440.0),
        (sp.center.x + 210.0, sp.center.y + 490.0),
    ]):
        lz = max(0.0, height_fn(lx, ly))
        lm = wk.xf(Vector((lx, ly, lz)), 0.0)
        core.add_cyl(mats["white"], 5.2, 3.2, 34.0, 10, lm @ Matrix.Translation((0, 0, 17.0)), 0.2)
        core.add_cyl(mats["steel"], 3.9, 3.9, 2.2, 10, lm @ Matrix.Translation((0, 0, 34.8)), 0.2)
        core.add_cyl(mats["beacon"], 2.8, 2.8, 4.6, 10, lm @ Matrix.Translation((0, 0, 38.2)), 0.2)
        core.add_cyl(mats["steel"], 3.8, 0.2, 5.2, 10, lm @ Matrix.Translation((0, 0, 43.0)), 0.2)
        hub = core.add_animated_empty(f"Spin_Lighthouse_{idx}", lm @ Matrix.Translation((0, 0, 38.2)))
        core.add_child_cone(hub, f"LHBeam_{idx}_A", mats["beacon"], 0.6, 5.5, 42.0, 8, Matrix.Translation((0, 22.0, 0)) @ Matrix.Rotation(-math.pi * 0.5, 4, "X"))

    # Arctic Research Station (geodesic domes + radar + hangars)
    rs = Vector((sp.center.x + 25.0, sp.center.y + 465.0))
    rz = max(0.0, height_fn(rs.x, rs.y))
    rm = wk.xf(Vector((rs.x, rs.y, rz)), 0.15)
    core.add_box(mats["steel"], (54.0, 24.0, 11.0), rm @ Matrix.Translation((0, 0, 5.5)), 0.18)
    core.add_box(mats["window"], (48.0, 24.4, 3.2), rm @ Matrix.Translation((0, 0, 6.2)))
    for dx in (-18.0, 14.0):
        core.add_icosphere(mats["white"], 11.5, (1, 1, 0.78), rm @ Matrix.Translation((dx, 14.0, 2.0)), subdiv=2, crag=0.0)
    core.add_cyl(mats["steel"], 0.8, 0.3, 38.0, 6, rm @ Matrix.Translation((22.0, -4.0, 24.0)))

    # 20 Drifting crystalline Icebergs in the Arctic fjord bay
    for ii in range(20):
        ix = sea_c.x + rng.uniform(-sea_rx * 0.78, sea_rx * 0.78)
        iy = sea_c.y + rng.uniform(-sea_ry * 0.78, sea_ry * 0.78)
        if sea_factor(ix, iy) < 0.20:
            continue
        sc_xy = rng.uniform(10.0, 32.0)
        sc_z = rng.uniform(6.0, 26.0)
        mid.add_icosphere(mats["ice"], 1.0, (sc_xy, sc_xy * rng.uniform(0.65, 1.15), sc_z), wk.xf(Vector((ix, iy, 1.5)), rng.uniform(0, math.tau)), subdiv=1, crag=0.35, flatten_bot=0.55, rng=rng)

    scatter = {k: [] for k in ["snow_pine_01", "fir_tree_01", "boulder_01", "wine_barrel_01"]}
    for species, count, min_ext, max_h, sc_r, sink in [
        ("snow_pine_01", 320, 8.0, 62.0, (0.90, 1.50), 0.22),
        ("fir_tree_01", 180, 9.0, 64.0, (0.88, 1.42), 0.22),
        ("boulder_01", 280, 5.0, 68.0, (0.95, 2.85), 0.38),
        ("wine_barrel_01", 100, 5.5, 28.0, (0.95, 1.18), 0.04),
    ]:
        att = 0
        while len(scatter[species]) < count and att < count * 14:
            att += 1
            a = rng.uniform(0.0, math.tau)
            r = rng.uniform(35.0, 640.0)
            x, y = sp.center.x + math.cos(a) * r, sp.center.y + math.sin(a) * r
            d, _, _ = sp.nearest_info(x, y)
            if d < sp.wall_offset + min_ext or sp.is_on_pit_apron(x, y, 16.0) or sea_factor(x, y) > 0.0:
                continue
            z = height_fn(x, y)
            if z > max_h or z < -0.15:
                continue
            scatter[species].append(wk.to_godot_scatter_entry(x, y, z, rng.uniform(0, math.tau), rng.uniform(*sc_r), sink))

    wk.export_scatter("nodkrai", scatter, rng)
    wk.export_world_layers("nodkrai", core, mid, detail)
    if preview_dir:
        wk.render_world_previews("nodkrai", sp, preview_dir, sky_rgb=(0.48, 0.62, 0.78), sun_energy=2.2, look_target=Vector((rs.x, rs.y, 18.0)))


# ===========================================================================
# 8. SNEZHNAYA — Imperial Winter Night, Cathedral (9 Onion Domes) & Overpass
# ===========================================================================

def build_snezhnaya(preview_dir: Path | None) -> None:
    print("\n=== BUILDING WORLD: SNEZHNAYA ===")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sp = wk.TrackSpline("snezhnaya")
    rng = random.Random(202609)

    cath_c = Vector((sp.center.x - 165.0, sp.center.y + 520.0))

    def height_fn(x: float, y: float) -> float:
        d_track, t, lat = sp.nearest_info(x, y)
        if d_track <= sp.wall_offset + 18.0:
            return -0.35
        ramp = wk.smoothstep(sp.wall_offset + 18.0, sp.wall_offset + 52.0, d_track)
        pm = wk.pit_pad_mask(sp, t, lat)
        h = max(0.0, 4.5 + wk.fbm2(x, y) * 10.5) * ramp * pm - 0.35 * (1.0 - pm)
        dc = math.hypot(x - sp.center.x, y - sp.center.y)
        r_rel = dc - (sp.r_max + 95.0)
        if r_rel > 0.0:
            u = max(0.0, min(1.0, r_rel / 420.0))
            ang = math.atan2(y - sp.center.y, x - sp.center.x)
            h = max(h, (u ** 1.35) * (145.0 + 42.0 * math.sin(ang * 5.0 + 0.7)))
        return h

    mats = {
        "grass": wk.load_pbr_mat("MW_Grass", wk.GROUND_TEX_ROOT / "ground_snezhnaya", tint=(0.94, 0.96, 1.0), roughness_fallback=0.72),
        "cliff": wk.load_pbr_mat("MW_Cliff", wk.SHARED_TEX_ROOT / "cliff_rock", tint=(0.74, 0.80, 0.90), roughness_fallback=0.82),
        "brick": wk.make_solid_mat("MW_Brick", (0.58, 0.16, 0.16), roughness=0.76),
        "white": wk.make_solid_mat("MW_White", (0.94, 0.95, 0.98), roughness=0.68),
        "dome": wk.make_solid_mat("MW_Dome", (0.12, 0.44, 0.36), roughness=0.36, metallic=0.30),
        "gold": wk.make_solid_mat("MW_Gold", (0.98, 0.78, 0.28), roughness=0.25, metallic=0.85),
        "steel": wk.make_solid_mat("MW_Steel", (0.28, 0.32, 0.40), roughness=0.45, metallic=0.65),
        "window": wk.make_solid_mat("MW_Window", (1.0, 0.86, 0.46), roughness=0.22, emission=(1.0, 0.78, 0.34), emission_strength=2.2),
        "flood": wk.make_solid_mat("MW_Flood", (0.94, 0.97, 1.0), roughness=0.1, emission=(0.92, 0.96, 1.0), emission_strength=3.8),
    }

    core = wk.LayerBatch("snezhnaya_core")
    mid = wk.LayerBatch("snezhnaya_mid")
    detail = wk.LayerBatch("snezhnaya_detail")
    tgrid = wk.build_terrain_mesh(core, sp, height_fn, 7.6, mats["grass"], mats["cliff"], size=1850.0, n=124)

    wk.add_themed_pit_complex(core, sp, mats["white"], mats["brick"], mats["gold"], mats["steel"], mats["window"])
    for gt, side, glen in [(0.015, -1.0, 68.0), (0.085, -1.0, 44.0), (0.91, -1.0, 40.0)]:
        p, fwd, right = sp.sample_at_t(gt)
        gp = p + right * (side * (sp.wall_offset + 14.5))
        gp.z = 0.0
        yaw = math.atan2(fwd.y, fwd.x) - math.pi * 0.5 + (math.pi if side > 0 else 0.0)
        wk.add_themed_grandstand(core, gp, yaw, glen, mats["white"], mats["steel"], mats["brick"])

    # Zapolyarny Imperial Cathedral grounded deeply into winter valley!
    cz_c = tgrid.mesh_z(cath_c.x, cath_c.y)
    c_bot = tgrid.min_z(cath_c.x, cath_c.y, 44.0) - 10.0
    cm = wk.xf(Vector((cath_c.x, cath_c.y, cz_c)), 0.12)
    wk.add_skirted_base(core, mats["brick"], 78.0, 46.0, 4.0, c_bot - cz_c, cm, 0.14)
    core.add_box(mats["brick"], (76.0, 44.0, 32.0), cm @ Matrix.Translation((0, 0, 16.0)), 0.14)
    core.add_box(mats["white"], (78.0, 46.0, 4.5), cm @ Matrix.Translation((0, 0, 33.0)), 0.16)
    core.add_box(mats["window"], (68.0, 44.6, 6.2), cm @ Matrix.Translation((0, 0, 17.5)))
    # Central tall gilded dome + drum
    core.add_cyl(mats["white"], 10.5, 10.0, 22.0, 12, cm @ Matrix.Translation((0, 0, 45.0)), 0.16)
    core.add_onion_dome(cm @ Matrix.Translation((0, 0, 56.0)), 11.2, 16.5, mats["gold"], mats["gold"])
    # 8 Surrounding emerald & gold onion domes
    for di in range(8):
        ang = (di / 8.0) * math.tau
        dx, dy = math.cos(ang) * 26.0, math.sin(ang) * 14.0
        core.add_cyl(mats["white"], 5.2, 4.8, 14.0, 10, cm @ Matrix.Translation((dx, dy, 41.0)), 0.18)
        core.add_onion_dome(cm @ Matrix.Translation((dx, dy, 48.0)), 5.8, 9.5, mats["dome"] if di % 2 == 0 else mats["gold"], mats["gold"])

    # Grand snow-dusted stone Overpass Bridge spanning high over track (z >= 16.5m!)
    p_br, f_br, _ = sp.sample_at_t(0.56)
    yaw_br = math.atan2(f_br.y, f_br.x) - math.pi * 0.5
    core.add_arch_span(wk.xf(Vector((p_br.x, p_br.y, 0.0)), yaw_br), sp.wall_offset * 2.55, 16.5, 8.8, mats["white"], n_segs=9)

    # 14 Night-race Stadium Floodlight towers
    for fi in range(14):
        t = fi / 14.0
        side = -1.0 if fi % 2 == 0 else 1.0
        p, _, right = sp.sample_at_t(t)
        fp = p + right * (side * (sp.wall_offset + 9.2))
        if sp.is_on_pit_apron(fp.x, fp.y, 12.0):
            continue
        fz = max(0.0, height_fn(fp.x, fp.y))
        yaw = math.atan2(-side * right.y, -side * right.x) - math.pi * 0.5
        core.add_floodlight_tower(wk.xf(Vector((fp.x, fp.y, fz)), yaw), 22.0, mats["steel"], mats["flood"])

    # 22 Imperial winter townhouses & guild halls framing the snowy circuit
    bldg_fps: list[tuple[float, float, float]] = [(cath_c.x, cath_c.y, 58.0)]
    for _ in range(22):
        for _att in range(25):
            t = rng.uniform(0.08, 0.88)
            side = rng.choice([-1.0, 1.0])
            p, fwd, right = sp.sample_at_t(t)
            hp = p + right * (side * rng.uniform(28.0, 92.0))
            d, _, _ = sp.nearest_info(hp.x, hp.y)
            if d < sp.wall_offset + 20.0 or sp.is_on_pit_apron(hp.x, hp.y, 18.0):
                continue
            if any(math.hypot(hp.x - bx, hp.y - by) < 18.0 for bx, by, _ in bldg_fps):
                continue
            hz = tgrid.mesh_z(hp.x, hp.y)
            if hz > 36.0:
                continue
            h_bot = tgrid.min_z(hp.x, hp.y, 11.0) - 6.0
            hm = wk.xf(Vector((hp.x, hp.y, hz)), math.atan2(fwd.y, fwd.x))
            hw, hd, hh = rng.uniform(11.0, 16.5), rng.uniform(9.5, 13.0), rng.uniform(10.0, 18.0)
            wk.add_skirted_base(mid, mats["white"], hw + 0.6, hd + 0.6, 2.0, h_bot - hz, hm, 0.18)
            mid.add_box(mats["brick"] if rng.random() < 0.5 else mats["white"], (hw, hd, hh), hm @ Matrix.Translation((0, 0, hh * 0.5)), 0.18)
            mid.add_box(mats["window"], (hw + 0.35, hd * 0.72, 3.2), hm @ Matrix.Translation((0, 0, hh * 0.55)))
            mid.add_gable_roof(hm, hw, hd, hh, 4.4, mats["white"], mats["steel"], mats["white"])
            bldg_fps.append((hp.x, hp.y, 14.5))
            break

    scatter = {k: [] for k in ["snow_pine_01", "pine_tree_01", "boulder_01", "shrub_sorrel_01", "wine_barrel_01"]}
    for species, count, min_ext, max_h, sc_r, sink in [
        ("snow_pine_01", 520, 7.5, 62.0, (0.92, 1.62), 0.22),
        ("pine_tree_01", 240, 9.5, 66.0, (0.90, 1.48), 0.22),
        ("boulder_01", 220, 5.5, 64.0, (0.85, 2.35), 0.35),
        ("shrub_sorrel_01", 100, 4.0, 34.0, (0.80, 1.30), 0.10),
        ("wine_barrel_01", 70, 5.5, 24.0, (0.95, 1.15), 0.04),
    ]:
        att = 0
        while len(scatter[species]) < count and att < count * 14:
            att += 1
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

    wk.export_scatter("snezhnaya", scatter, rng)
    wk.export_world_layers("snezhnaya", core, mid, detail)
    if preview_dir:
        wk.render_world_previews("snezhnaya", sp, preview_dir, sky_rgb=(0.14, 0.20, 0.34), sun_energy=1.8, look_target=Vector((cath_c.x, cath_c.y, 44.0)))


def main() -> None:
    args = parse_args()
    pdir = Path(args.preview_dir) if args.preview_dir else None
    only = {s.strip() for s in args.only.split(",") if s.strip()}
    for wid, fn in [
        ("fontaine", build_fontaine),
        ("natlan", build_natlan),
        ("nodkrai", build_nodkrai),
        ("snezhnaya", build_snezhnaya),
    ]:
        if not only or wid in only:
            fn(pdir)


if __name__ == "__main__":
    main()
