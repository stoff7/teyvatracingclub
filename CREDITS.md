# Credits & Licenses — Teyvat Racing Club

Этот файл фиксирует сторонние ресурсы и лицензии проекта.

## Движок и базовые компоненты

| Компонент | Автор / Источник | Лицензия |
|---|---|---|
| Godot Engine 4.8 Standard | Godot Engine Contributors | MIT |
| Шрифт **Manrope** | Mikhail Sharanda / Google Fonts | SIL Open Font License 1.1 |
| Шрифт **Cormorant Garamond** (`CormorantGaramond.ttf`) | Christian Thalmann (Catharsis Fonts) / Google Fonts | SIL Open Font License 1.1 |
| Шрифт **Exo 2** (`Exo2-Bold.ttf`, `Exo2-SemiBold.ttf`, `Exo2-Italic.ttf`) | Natanael Gama / Google Fonts | SIL Open Font License 1.1 |
| Шрифт **JetBrains Mono** | JetBrains | SIL Open Font License 1.1 |
| Иконки **Lucide Icons** (`game/assets/2d/ui/icons/`) | Lucide Contributors | ISC |

## 3D-ассеты (подключаемые слоты с Graceful Fallback)

В репозитории по умолчанию 3D-объекты, болиды, небо и текстуры строятся процедурно. При добавлении внешних моделей в `game/assets/3d/` каждый файл должен быть **CC0** или **CC-BY** и внесён в таблицу ниже.

| Путь | Источник | Автор | Лицензия |
|---|---|---|---|
| `game/assets/3d/cars/f1_car.glb` | Процедурная генерация (`tools/blender/build_trc_assets.py`, Blender 5.2.2 LTS) | Teyvat Racing Club | Собственный ассет проекта |
| `game/assets/3d/props/*.glb` (13 файлов) | Органическая генерация (`tools/blender/build_foliage_props.py`, Blender 5.2.2 LTS) | Teyvat Racing Club | Собственный ассет проекта |
| `game/assets/3d/landmarks/*.glb` (41 файл) | Архитектурные ориентиры 9 наций и F1 (`tools/blender/build_track_landmarks.py`, Blender 5.2.2 LTS) | Teyvat Racing Club | Собственный ассет проекта |
| `game/assets/3d/worlds/{mondstadt,liyue,inazuma,sumeru_forest,sumeru_desert,fontaine,natlan,nodkrai,snezhnaya}_{core,mid,detail}.glb` | Цельные UV-текстурированные 3D-миры всех 9 наций (`tools/blender/build_world_mondstadt.py`, `world_kit.py`, `build_worlds_batch1.py`, `build_worlds_batch2.py`, встроенные CC0 PBR-текстуры Poly Haven) | Teyvat Racing Club / Poly Haven | Собственный ассет / CC0 |
| `game/assets/3d/nature/{shrub_sorrel_01,boulder_01,red_boulder_01,fern_02,dandelion_01,wine_barrel_01}.glb` | [Poly Haven 3D Models](https://polyhaven.com/models) (`shrub_sorrel_01`, `boulder_01`, `fern_02`, `dandelion_01`, `wine_barrel_01`, оптимизированы в `tools/blender/prepare_nature_pack.py` и `build_biome_nature.py`) | Rico Cilliers, Rob Tuytel, James Ray Cock | CC0 |
| `game/assets/3d/nature/{pine_tree_01,fir_tree_01,island_tree_01,tree_small_02,sakura_tree_01,autumn_tree_01,jungle_palm_01,jungle_canopy_01,snow_pine_01}.glb` | Ветвистые alpha-card деревья (15-видовой пакет природы, `tools/blender/prepare_nature_pack.py`, `build_biome_nature.py`) с фотограмметрическими текстурами коры и листвы [Poly Haven](https://polyhaven.com/models) | Teyvat Racing Club / Rob Tuytel, Rico Cilliers | Собственный меш / CC0 текстуры |
| `game/assets/3d/nature/grass_clump_01.glb` | Процедурные alpha-cutout пучки травы (16 тр., `tools/blender/build_biome_nature.py`) | Teyvat Racing Club | Собственный ассет проекта |
| `game/assets/3d/hdri/day.hdr` | [Poly Haven `kloppenheim_06_puresky`](https://polyhaven.com/a/kloppenheim_06_puresky) | Greg Zaal, Jarod Guest | CC0 |
| `game/assets/3d/hdri/sunset.hdr` | [Poly Haven `kloofendal_48d_partly_cloudy_puresky`](https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky) | Greg Zaal, Jarod Guest | CC0 |
| `game/assets/3d/hdri/overcast.hdr` | [Poly Haven `overcast_soil_puresky`](https://polyhaven.com/a/overcast_soil_puresky) | Jarod Guest, Sergej Majboroda | CC0 |
| `game/assets/3d/hdri/dusk.hdr` | [Poly Haven `evening_road_01_puresky`](https://polyhaven.com/a/evening_road_01_puresky) | Jarod Guest, Sergej Majboroda | CC0 |
| `game/assets/3d/hdri/dawn.hdr` | [Poly Haven `kiara_1_dawn`](https://polyhaven.com/a/kiara_1_dawn) | Greg Zaal | CC0 |
| `game/assets/3d/hdri/night.hdr` | [Poly Haven `moonless_golf`](https://polyhaven.com/a/moonless_golf) | Greg Zaal | CC0 |
| `game/assets/3d/textures/asphalt/*` | [Poly Haven `asphalt_02`](https://polyhaven.com/a/asphalt_02) | Rob Tuytel | CC0 |
| `game/assets/3d/textures/runoff/*` | [Poly Haven `gravel_road`](https://polyhaven.com/a/gravel_road) | Amal Kumar | CC0 |
| `game/assets/3d/textures/ground_mondstadt/*` | [Poly Haven `aerial_grass_rock`](https://polyhaven.com/a/aerial_grass_rock) | Rob Tuytel | CC0 |
| `game/assets/3d/textures/ground_liyue/*` | [Poly Haven `brown_mud_leaves_01`](https://polyhaven.com/a/brown_mud_leaves_01) | Rob Tuytel | CC0 |
| `game/assets/3d/textures/ground_inazuma/*` | [Poly Haven `forest_ground_04`](https://polyhaven.com/a/forest_ground_04) | Rob Tuytel, Rico Cilliers | CC0 |
| `game/assets/3d/textures/ground_sumeru_forest/*` | [Poly Haven `forest_leaves_02`](https://polyhaven.com/a/forest_leaves_02) | Rob Tuytel | CC0 |
| `game/assets/3d/textures/ground_sumeru_desert/*` | [Poly Haven `sand_01`](https://polyhaven.com/a/sand_01) | Rob Tuytel | CC0 |
| `game/assets/3d/textures/ground_fontaine/*` | [Poly Haven `cobblestone_floor_04`](https://polyhaven.com/a/cobblestone_floor_04) | Rob Tuytel | CC0 |
| `game/assets/3d/textures/ground_natlan/*` | [Poly Haven `red_sand`](https://polyhaven.com/a/red_sand) | Rohit Seervi | CC0 |
| `game/assets/3d/textures/ground_nodkrai/*` | [Poly Haven `rock_ground_02`](https://polyhaven.com/a/rock_ground_02) | Rob Tuytel | CC0 |
| `game/assets/3d/textures/ground_snezhnaya/*` | [Poly Haven `snow_02`](https://polyhaven.com/a/snow_02) | Rob Tuytel | CC0 |
| `game/assets/3d/textures/rock_generic/*` | [Poly Haven `rock_face_03`](https://polyhaven.com/a/rock_face_03) | Dario Barresi, Rico Cilliers | CC0 |
| `game/assets/3d/textures/dirt_dry/*` | [Poly Haven `dry_ground_01`](https://polyhaven.com/a/dry_ground_01) | Rob Tuytel | CC0 |
| `game/assets/3d/textures/forest_floor/*` | [Poly Haven `forest_ground_04`](https://polyhaven.com/a/forest_ground_04) | Rob Tuytel, Rico Cilliers | CC0 |
| `game/assets/3d/textures/meadow_grass/*` | [Poly Haven `aerial_grass_rock`](https://polyhaven.com/a/aerial_grass_rock) | Rob Tuytel | CC0 |
| `game/assets/3d/textures/snow_rock/*` | [Poly Haven `snow_02`](https://polyhaven.com/a/snow_02) | Rob Tuytel | CC0 |

*(Скрипт загрузки и манифест: `tools/assets/fetch_cc0_assets.py`, `tools/assets/cc0_manifest.json`. Powered by Poly Haven.)*

### Ограничения
- **Запрещено** включать в публичный репозиторий и релизы рипнутые модели персонажей Genshin Impact (MMD / Sketchfab и т. п., собственность miHoYo).
- Сырые `.blend`-файлы и архивы исходников не коммитятся (исключены через `.gitignore`). В git попадают только оптимизированные `.glb`, обработанные через `tools/blender/prepare_asset.py`.

## Аудио и процедурная графика
- Звуковые эффекты (`.wav`), саундтрек (`.ogg`) и процедурные PBR-текстуры трасс подготовлены специально для проекта.
