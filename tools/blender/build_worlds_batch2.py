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
        water_z=-0.85, water_mat=mats["water"], size=1800.0, n=150,
        legacy_split=False, rock_slope_lo=0.26, rock_slope_hi=0.58,
        detail_fn=lambda x, y, d: 1.0 - wk.smoothstep(sp.wall_offset + 24.0, sp.wall_offset + 62.0, d),
        water_mask=canal_factor,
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
        # Rusticated stone plinth + plaster main facade + cornice bands + framed tall windows + mansard roof
        wk.add_skirted_base(mid, mats["stone"], hw + 0.8, hd + 0.8, 3.8, h_bot - hz, hm, 0.18)
        mid.add_box(mats["plaster"], (hw, hd, hh - 3.8), hm @ Matrix.Translation((0, 0, 3.8 + (hh - 3.8) * 0.5)), 0.16)
        # Horizontal stone stringcourses / cornice
        for cz_band in (3.8, 3.8 + (hh - 3.8) * 0.52, hh):
            mid.add_box(mats["stone"], (hw + 0.7, hd + 0.7, 0.55), hm @ Matrix.Translation((0, 0, cz_band)), 0.22)
        # Framed vertical window bays across 2-3 stories
        n_bays = max(3, int(hw // 4.2))
        n_floors = 3 if hh >= 22.0 else 2
        for fl in range(n_floors):
            wz = 6.2 + fl * ((hh - 7.5) / max(1, n_floors))
            for bi in range(n_bays):
                wx = -hw * 0.36 + bi * (hw * 0.72 / max(1, n_bays - 1))
                for fy_s in (-1.0, 1.0):
                    wy = fy_s * (hd * 0.5 + 0.14)
                    mid.add_box(mats["slate"], (1.95, 0.22, 3.2), hm @ Matrix.Translation((wx, wy, wz)), 0.3)
                    mid.add_box(mats["window"], (1.45, 0.28, 2.7), hm @ Matrix.Translation((wx, wy, wz)))
        # Iron balcony rail on track-facing side
        mid.add_box(mats["blue"] if ti % 2 == 0 else mats["dome"], (hw * 0.88, 1.35, 0.35), hm @ Matrix.Translation((0, -side * (hd * 0.5 + 0.65), 4.0)))
        mid.add_box(mats["slate"], (hw * 0.88, 0.18, 0.85), hm @ Matrix.Translation((0, -side * (hd * 0.5 + 1.25), 4.5)))
        # Tapered mansard roof + dormers + chimneys
        mid.add_cyl(mats["slate"], max(hw, hd) * 0.64, max(hw, hd) * 0.46, 4.6, 4, hm @ Matrix.Translation((0, 0, hh + 2.5)) @ Matrix.Rotation(math.pi * 0.25, 4, "Z") @ Matrix.Diagonal((hw / max(hw, hd), hd / max(hw, hd), 1.0, 1.0)), 0.22)
        for dx_c in (-hw * 0.30, hw * 0.30):
            mid.add_box(mats["stone"], (1.1, 1.1, 2.2), hm @ Matrix.Translation((dx_c, 0, hh + 5.6)), 0.3)
        mid.add_box(mats["window"], (1.4, hd * 0.72, 1.6), hm @ Matrix.Translation((0, 0, hh + 2.2)))
        bldg_fps.append((hp.x, hp.y, 13.5))
        placed += 1

    # 48 Ornate golden Fontaine street lamps + park benches + stone flowerbed planters
    for li in range(48):
        t = li / 48.0
        side = -1.0 if li % 2 == 0 else 1.0
        p, fwd, right = sp.sample_at_t(t)
        lp = p + right * (side * (sp.wall_offset + 3.6))
        if sp.is_on_pit_apron(lp.x, lp.y, 8.0) or canal_factor(lp.x, lp.y) > 0.0:
            continue
        detail.add_cyl(mats["slate"], 0.18, 0.11, 6.2, 6, wk.xf(Vector((lp.x, lp.y, 3.1))))
        detail.add_icosphere(mats["window"], 0.48, (1, 1, 1.2), wk.xf(Vector((lp.x, lp.y, 6.5))), subdiv=1, crag=0.0)
        if li % 3 == 0:
            bp = p + right * (side * (sp.wall_offset + 5.4))
            if not sp.is_on_pit_apron(bp.x, bp.y, 10.0) and canal_factor(bp.x, bp.y) <= 0.0:
                bm_m = wk.xf(Vector((bp.x, bp.y, max(0.0, tgrid.mesh_z(bp.x, bp.y)))), math.atan2(fwd.y, fwd.x))
                detail.add_box(mats["plaster"], (2.8, 0.68, 0.48), bm_m @ Matrix.Translation((0, 0, 0.45)), 0.4)
                detail.add_box(mats["slate"], (2.8, 0.14, 0.55), bm_m @ Matrix.Translation((0, 0.28, 0.85)), 0.4)
        if li % 4 == 1:
            fp_p = p + right * (side * (sp.wall_offset + 6.4))
            if not sp.is_on_pit_apron(fp_p.x, fp_p.y, 10.0) and canal_factor(fp_p.x, fp_p.y) <= 0.0:
                fm_m = wk.xf(Vector((fp_p.x, fp_p.y, max(0.0, tgrid.mesh_z(fp_p.x, fp_p.y)))), math.atan2(fwd.y, fwd.x))
                detail.add_box(mats["stone"], (3.4, 1.5, 0.85), fm_m @ Matrix.Translation((0, 0, 0.42)), 0.35)
                detail.add_icosphere(mats["dome"], 0.65, (1.8, 0.85, 0.65), fm_m @ Matrix.Translation((0, 0, 0.95)), subdiv=1, crag=0.18)

    scatter_specs = [
        ("tree_small_02",   260, "trackside", dict(band=(10.5, 58.0), min_ext=9.0, max_h=52.0, sc_r=(0.88, 1.32), sink=0.22, min_spacing=5.2)),
        ("island_tree_01",  240, "forest", dict(mask_scale=0.0058, mask_thr=0.45, min_ext=10.5, max_h=54.0, sc_r=(0.88, 1.35), sink=0.24, min_spacing=5.5)),
        ("boulder_01",       90, "grove",  dict(groups=(2, 4), radius=9.0, slope_bias=0.7, min_ext=6.5, max_h=52.0, sc_r=(0.75, 1.85), sink=0.35, min_spacing=3.5)),
        ("shrub_sorrel_01", 220, "trackside", dict(band=(5.2, 40.0), min_ext=5.0, max_h=42.0, sc_r=(0.85, 1.35), sink=0.12, min_spacing=2.0)),
        ("dandelion_01",    140, "trackside", dict(band=(4.8, 30.0), min_ext=4.8, max_h=34.0, sc_r=(0.85, 1.30), sink=0.06, min_spacing=1.6)),
        ("grass_clump_01",  520, "trackside", dict(band=(4.6, 52.0), min_ext=4.6, max_h=40.0, sc_r=(0.90, 1.50), sink=0.06, min_spacing=1.2)),
    ]
    scatter = wk.scatter_species(sp, tgrid, height_fn, scatter_specs, rng, exclude=canal_factor, bldg_fps=bldg_fps)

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
        water_z=-9.5, water_mat=mats["lava"], size=1850.0, n=150,
        legacy_split=False, rock_slope_lo=0.26, rock_slope_hi=0.58,
        water_mask=lambda x, y: 1.0 if math.hypot((x - lava_c.x) / 52.0, (y - lava_c.y) / 118.0) < 1.0 else 0.0,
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

    # Detail layer: volcanic basalt rocks with glowing lava veins, rope banner poles & fire braziers
    for bi in range(24):
        t = (0.04 + bi * 0.039) % 1.0
        side = -1.0 if bi % 2 == 0 else 1.0
        p, _, right = sp.sample_at_t(t)
        bp = p + right * (side * (sp.wall_offset + rng.uniform(8.0, 26.0)))
        if sp.is_on_pit_apron(bp.x, bp.y, 12.0):
            continue
        bz = tgrid.mesh_z(bp.x, bp.y)
        if bz < -1.0:
            continue
        bm_v = wk.xf(Vector((bp.x, bp.y, bz - 0.4)), rng.uniform(0, math.tau))
        detail.add_icosphere(mats["obs"], rng.uniform(1.6, 3.2), (1.3, 1.0, 0.85), bm_v, subdiv=1, crag=0.35, flatten_bot=0.5, rng=rng)
        detail.add_box(mats["lava"], (0.35, 2.2, 0.65), bm_m_v if False else bm_v @ Matrix.Translation((0, 0, 0.6)) @ Matrix.Rotation(rng.uniform(-0.4, 0.4), 4, "Z"))
    for fi in range(20):
        t = (0.02 + fi * 0.048) % 1.0
        side = 1.0 if fi % 2 == 0 else -1.0
        p, fwd, right = sp.sample_at_t(t)
        fp_p = p + right * (side * (sp.wall_offset + 5.2))
        if sp.is_on_pit_apron(fp_p.x, fp_p.y, 10.0):
            continue
        fz = max(0.0, tgrid.mesh_z(fp_p.x, fp_p.y))
        fm_p = wk.xf(Vector((fp_p.x, fp_p.y, fz)), math.atan2(fwd.y, fwd.x))
        detail.add_cyl(mats["obs"], 0.14, 0.10, 6.2, 6, fm_p @ Matrix.Translation((0, 0, 3.1)))
        detail.add_box(mats["crimson"] if fi % 2 == 0 else mats["teal"], (0.12, 1.4, 2.2), fm_p @ Matrix.Translation((0, 0.72, 4.9)))
    for bri in range(12):
        t = (0.08 + bri * 0.078) % 1.0
        side = -1.0 if bri % 2 == 0 else 1.0
        p, _, right = sp.sample_at_t(t)
        brp = p + right * (side * (sp.wall_offset + 6.8))
        if sp.is_on_pit_apron(brp.x, brp.y, 10.0):
            continue
        brz = max(0.0, tgrid.mesh_z(brp.x, brp.y))
        detail.add_cyl(mats["stone"], 0.85, 0.55, 1.9, 6, wk.xf(Vector((brp.x, brp.y, brz + 0.95))))
        detail.add_icosphere(mats["lava"], 0.62, (1.0, 1.0, 0.9), wk.xf(Vector((brp.x, brp.y, brz + 2.1))), subdiv=1, crag=0.15)

    scatter_specs = [
        ("red_boulder_01",  360, "grove", dict(groups=(3, 7), radius=16.0, slope_bias=0.9, min_ext=5.5, max_h=64.0, sc_r=(0.90, 2.75), sink=0.38, min_spacing=3.8)),
        ("boulder_01",      160, "grove", dict(groups=(2, 5), radius=12.0, slope_bias=0.7, min_ext=6.0, max_h=62.0, sc_r=(0.85, 2.35), sink=0.35, min_spacing=3.5)),
        ("jungle_palm_01",  220, "grove", dict(groups=(4, 8), radius=18.0, min_ext=8.0, max_h=42.0, sc_r=(0.88, 1.38), sink=0.22, min_spacing=4.2)),
        ("autumn_tree_01",  220, "forest", dict(mask_scale=0.0058, mask_thr=0.45, min_ext=8.5, max_h=48.0, sc_r=(0.90, 1.42), sink=0.24, min_spacing=5.2)),
        ("shrub_sorrel_01", 200, "trackside", dict(band=(5.2, 42.0), min_ext=5.0, max_h=38.0, sc_r=(0.82, 1.42), sink=0.10, min_spacing=2.0)),
        ("fern_02",         140, "trackside", dict(band=(4.8, 34.0), min_ext=4.8, max_h=30.0, sc_r=(0.88, 1.48), sink=0.08, min_spacing=1.8)),
        ("grass_clump_01",  480, "trackside", dict(band=(4.6, 48.0), min_ext=4.6, max_h=36.0, sc_r=(0.85, 1.45), sink=0.06, min_spacing=1.4)),
    ]
    scatter = wk.scatter_species(sp, tgrid, height_fn, scatter_specs, rng, bldg_fps=bldg_fps)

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
        water_z=-0.85, water_mat=mats["water"], size=1850.0, n=150,
        legacy_split=False, rock_slope_lo=0.25, rock_slope_hi=0.56,
        water_mask=sea_factor,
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

    # 20 Drifting crystalline Icebergs in the Arctic fjord bay + shore ice hummocks + buoys + wooden piers + fishing huts
    for ii in range(20):
        ix = sea_c.x + rng.uniform(-sea_rx * 0.78, sea_rx * 0.78)
        iy = sea_c.y + rng.uniform(-sea_ry * 0.78, sea_ry * 0.78)
        if sea_factor(ix, iy) < 0.20:
            continue
        sc_xy = rng.uniform(10.0, 32.0)
        sc_z = rng.uniform(6.0, 26.0)
        mid.add_icosphere(mats["ice"], 1.0, (sc_xy, sc_xy * rng.uniform(0.65, 1.15), sc_z), wk.xf(Vector((ix, iy, 0.8)), rng.uniform(0, math.tau)), subdiv=1, crag=0.35, flatten_bot=0.55, rng=rng)

    wood_nk = wk.load_pbr_mat("MW_Wood", wk.SHARED_TEX_ROOT / "wood_planks", tint=(0.62, 0.50, 0.40), roughness_fallback=0.88)
    red_nk = wk.make_solid_mat("MW_BuoyRed", (0.82, 0.18, 0.16), roughness=0.55)
    bldg_fps: list[tuple[float, float, float]] = [(rs.x, rs.y, 44.0)]

    # 3 coastal wooden piers on pilings
    pier_pts = []
    for pi in range(3):
        ang = -0.35 + pi * 0.42
        px = sea_c.x + math.cos(ang) * (sea_rx * 0.74)
        py = sea_c.y + math.sin(ang) * (sea_ry * 0.70)
        d_tr, _, _ = sp.nearest_info(px, py)
        if d_tr < sp.wall_offset + 24.0:
            continue
        pm_nk = wk.xf(Vector((px, py, 0.65)), ang + math.pi * 0.5)
        mid.add_box(wood_nk, (6.5, 28.0, 0.6), pm_nk, 0.24)
        for py_off in (-11.0, -3.5, 4.0, 11.5):
            for px_off in (-2.6, 2.6):
                mid.add_cyl(wood_nk, 0.32, 0.28, 6.5, 6, pm_nk @ Matrix.Translation((px_off, py_off, -2.8)))
        pier_pts.append((px, py, ang + math.pi * 0.5))

    # 8 timber fishing huts near the fjord & circuit
    for _ in range(8):
        for _att in range(25):
            t = rng.uniform(0.10, 0.85)
            side = rng.choice([-1.0, 1.0])
            p, fwd, right = sp.sample_at_t(t)
            hp = p + right * (side * rng.uniform(28.0, 76.0))
            d_tr, _, _ = sp.nearest_info(hp.x, hp.y)
            if d_tr < sp.wall_offset + 18.0 or sp.is_on_pit_apron(hp.x, hp.y, 18.0) or sea_factor(hp.x, hp.y) > 0.0:
                continue
            if any(math.hypot(hp.x - bx, hp.y - by) < 16.0 for bx, by, _ in bldg_fps):
                continue
            hz = tgrid.mesh_z(hp.x, hp.y)
            if hz > 30.0:
                continue
            h_bot = tgrid.min_z(hp.x, hp.y, 8.0) - 5.0
            hm = wk.xf(Vector((hp.x, hp.y, hz)), math.atan2(fwd.y, fwd.x))
            wk.add_skirted_base(mid, mats["cliff"], 9.4, 7.6, 1.6, h_bot - hz, hm, 0.22)
            mid.add_box(wood_nk, (9.0, 7.0, 5.2), hm @ Matrix.Translation((0, 0, 1.6 + 2.6)), 0.22)
            mid.add_box(mats["window"], (9.2, 3.8, 1.8), hm @ Matrix.Translation((0, 0, 4.2)))
            mid.add_gable_roof(hm, 9.0, 7.0, 6.8, 3.2, mats["steel"], mats["white"], wood_nk)
            bldg_fps.append((hp.x, hp.y, 12.0))
            # Snowdrift beside hut (detail layer)
            detail.add_icosphere(mats["white"], 1.0, (3.2, 2.2, 1.0), hm @ Matrix.Translation((5.2, 0.0, 0.2)), subdiv=1, crag=0.18, flatten_bot=0.6, rng=rng)
            break

    # 6 red/white navigation buoys in the bay
    for bi in range(6):
        bx = sea_c.x + rng.uniform(-sea_rx * 0.55, sea_rx * 0.55)
        by = sea_c.y + rng.uniform(-sea_ry * 0.55, sea_ry * 0.55)
        if sea_factor(bx, by) < 0.30:
            continue
        bm_b = wk.xf(Vector((bx, by, -0.5)), rng.uniform(0, math.tau))
        mid.add_cyl(red_nk, 1.1, 0.85, 1.6, 8, bm_b @ Matrix.Translation((0, 0, 0.5)))
        mid.add_cyl(mats["white"], 0.45, 0.15, 2.8, 6, bm_b @ Matrix.Translation((0, 0, 2.6)))
        mid.add_icosphere(mats["beacon"], 0.32, (1, 1, 1), bm_b @ Matrix.Translation((0, 0, 4.2)), subdiv=1, crag=0.0)

    # Detail layer: pier crates/barrels/net racks, 18 small ice floes, trackside snowdrifts
    for px, py, pang in pier_pts:
        pm_nk = wk.xf(Vector((px, py, 0.95)), pang)
        for dy_c in (-8.0, -4.0, 2.5, 7.0):
            detail.add_box(wood_nk, (1.2, 1.2, 1.1), pm_nk @ Matrix.Translation((rng.uniform(-1.8, 1.8), dy_c, 0.55)), 0.4)
        detail.add_box(mats["steel"], (0.2, 5.0, 2.4), pm_nk @ Matrix.Translation((-2.2, 0.0, 1.2)))
    for _ in range(18):
        fx = sea_c.x + rng.uniform(-sea_rx * 0.82, sea_rx * 0.82)
        fy = sea_c.y + rng.uniform(-sea_ry * 0.82, sea_ry * 0.82)
        if sea_factor(fx, fy) < 0.18:
            continue
        detail.add_icosphere(mats["ice"], 1.0, (rng.uniform(3.5, 9.5), rng.uniform(2.5, 7.5), 0.7), wk.xf(Vector((fx, fy, -0.82)), rng.uniform(0, math.tau)), subdiv=1, crag=0.25, flatten_bot=0.7, rng=rng)
    for si in range(28):
        t = si / 28.0
        side = -1.0 if si % 2 == 0 else 1.0
        p, _, right = sp.sample_at_t(t)
        sp_p = p + right * (side * (sp.wall_offset + rng.uniform(5.5, 16.0)))
        if sp.is_on_pit_apron(sp_p.x, sp_p.y, 12.0) or sea_factor(sp_p.x, sp_p.y) > 0.0:
            continue
        detail.add_icosphere(mats["white"], 1.0, (rng.uniform(2.4, 4.8), rng.uniform(1.8, 3.6), rng.uniform(0.7, 1.3)), wk.xf(Vector((sp_p.x, sp_p.y, max(0.0, tgrid.mesh_z(sp_p.x, sp_p.y)) - 0.1)), rng.uniform(0, math.tau)), subdiv=1, crag=0.18, flatten_bot=0.6, rng=rng)

    scatter_specs = [
        ("snow_pine_01",   420, "forest", dict(mask_scale=0.0056, mask_thr=0.44, min_ext=8.0, max_h=64.0, sc_r=(0.90, 1.50), sink=0.24, min_spacing=5.2)),
        ("fir_tree_01",    240, "grove",  dict(groups=(4, 9), radius=22.0, min_ext=9.0, max_h=64.0, sc_r=(0.88, 1.42), sink=0.24, min_spacing=5.0)),
        ("boulder_01",     320, "grove",  dict(groups=(3, 6), radius=14.0, slope_bias=0.7, min_ext=5.5, max_h=68.0, sc_r=(0.95, 2.85), sink=0.38, min_spacing=3.5)),
        ("wine_barrel_01", 100, "trackside", dict(band=(5.5, 28.0), min_ext=5.5, max_h=28.0, sc_r=(0.95, 1.18), sink=0.06, min_spacing=1.8)),
    ]
    scatter = wk.scatter_species(sp, tgrid, height_fn, scatter_specs, rng, exclude=sea_factor, bldg_fps=bldg_fps)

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
    tgrid = wk.build_terrain_mesh(core, sp, height_fn, 7.6, mats["grass"], mats["cliff"], size=1850.0, n=150, legacy_split=False, rock_slope_lo=0.26, rock_slope_hi=0.58)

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

    # Detail layer: winter street lanterns, picket fences, snowdrifts & wooden sleds
    wood_sn = wk.load_pbr_mat("MW_Wood", wk.SHARED_TEX_ROOT / "wood_planks", tint=(0.66, 0.44, 0.28), roughness_fallback=0.86)
    for li in range(36):
        t = li / 36.0
        side = -1.0 if li % 2 == 0 else 1.0
        p, fwd, right = sp.sample_at_t(t)
        lp = p + right * (side * (sp.wall_offset + 4.4))
        if sp.is_on_pit_apron(lp.x, lp.y, 10.0):
            continue
        lz = max(0.0, tgrid.mesh_z(lp.x, lp.y))
        detail.add_cyl(mats["steel"], 0.16, 0.11, 5.8, 6, wk.xf(Vector((lp.x, lp.y, lz + 2.9))))
        detail.add_box(mats["window"], (0.58, 0.58, 0.90), wk.xf(Vector((lp.x, lp.y, lz + 5.7))))
        detail.add_cyl(mats["steel"], 0.52, 0.10, 0.42, 4, wk.xf(Vector((lp.x, lp.y, lz + 6.3))))
        if li % 3 == 0:
            fp_s = p + right * (side * (sp.wall_offset + 6.2))
            if not sp.is_on_pit_apron(fp_s.x, fp_s.y, 12.0):
                fm_s = wk.xf(Vector((fp_s.x, fp_s.y, max(0.0, tgrid.mesh_z(fp_s.x, fp_s.y)))), math.atan2(fwd.y, fwd.x))
                for py_f in (-3.2, -1.6, 0.0, 1.6, 3.2):
                    detail.add_box(wood_sn, (0.14, 0.22, 1.35), fm_s @ Matrix.Translation((0, py_f, 0.68)), 0.4)
                detail.add_box(wood_sn, (0.16, 7.2, 0.16), fm_s @ Matrix.Translation((0, 0, 0.95)), 0.4)
        if li % 4 == 2:
            dp_s = p + right * (side * (sp.wall_offset + 8.5))
            if not sp.is_on_pit_apron(dp_s.x, dp_s.y, 12.0):
                detail.add_icosphere(mats["white"], 1.0, (rng.uniform(2.6, 4.8), rng.uniform(1.8, 3.2), rng.uniform(0.65, 1.2)), wk.xf(Vector((dp_s.x, dp_s.y, max(0.0, tgrid.mesh_z(dp_s.x, dp_s.y)) - 0.1)), rng.uniform(0, math.tau)), subdiv=1, crag=0.18, flatten_bot=0.6, rng=rng)
    for bx, by, _ in bldg_fps[1:11]:
        sm_s = wk.xf(Vector((bx + 6.8, by - 4.0, max(0.0, tgrid.mesh_z(bx + 6.8, by - 4.0)))), rng.uniform(0, math.tau))
        detail.add_box(wood_sn, (1.4, 3.2, 0.22), sm_s @ Matrix.Translation((0, 0, 0.45)), 0.4)
        for rx_s in (-0.58, 0.58):
            detail.add_box(mats["steel"], (0.10, 3.6, 0.14), sm_s @ Matrix.Translation((rx_s, 0, 0.12)), 0.4)

    scatter_specs = [
        ("snow_pine_01",    620, "forest", dict(mask_scale=0.0055, mask_thr=0.38, min_ext=7.5, max_h=64.0, sc_r=(0.92, 1.62), sink=0.24, min_spacing=5.2)),
        ("pine_tree_01",    300, "grove",  dict(groups=(4, 9), radius=22.0, min_ext=9.5, max_h=66.0, sc_r=(0.90, 1.48), sink=0.24, min_spacing=5.0)),
        ("boulder_01",      240, "grove",  dict(groups=(2, 5), radius=12.0, slope_bias=0.7, min_ext=5.5, max_h=64.0, sc_r=(0.85, 2.35), sink=0.35, min_spacing=3.5)),
        ("shrub_sorrel_01", 120, "trackside", dict(band=(5.2, 34.0), min_ext=5.0, max_h=34.0, sc_r=(0.80, 1.30), sink=0.10, min_spacing=2.0)),
        ("wine_barrel_01",   80, "trackside", dict(band=(5.5, 26.0), min_ext=5.5, max_h=24.0, sc_r=(0.95, 1.15), sink=0.06, min_spacing=1.8)),
    ]
    scatter = wk.scatter_species(sp, tgrid, height_fn, scatter_specs, rng, bldg_fps=bldg_fps)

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
