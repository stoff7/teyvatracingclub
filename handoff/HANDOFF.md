# Handoff — Teyvat Racing Club

## Что это за проект
Подарок на Тайного Санту: сюжетная визуальная новелла + 3D F1-аркада по 9 нациям/командам Тейвата на **Godot 4.8 Standard (GDScript)** с целевой сборкой под Windows x86_64.

## Текущее состояние (2026-12-26)
- **Git-статус:** релиз **`v1.2.0`** смержен в `main` (`feat/tracks-tier-a` + `v1.1.1`).
- **Документация:** [UI_DESIGN_SYSTEM.md](../docs/UI_DESIGN_SYSTEM.md), [IMPROVEMENT_PLAN.md](../docs/IMPROVEMENT_PLAN.md), [RADIO_VOICE_SCRIPT.md](../docs/RADIO_VOICE_SCRIPT.md), [ROADMAP.md](../docs/ROADMAP.md), [ARCHITECTURE.md](../docs/ARCHITECTURE.md), [ASSETS_SPEC.md](../docs/ASSETS_SPEC.md), [GDD.md](../docs/GDD.md), [AGENTS.md](../AGENTS.md), [CREDITS.md](../CREDITS.md).
- **Выполнено:**
  - **E1 (Графика и пресеты):** `GraphicsSettings.gd`, `TrackBuilder.apply_graphics_settings()`, 4 вкладки в `SettingsModal.gd`, хуки HDRI/PBR с fallback.
  - **E2 (Blender-пайплайн и 3D-хуки):** `tools/blender/prepare_asset.py`, `AssetResolver.load_prop_mesh_or_null()`, [CREDITS.md](../CREDITS.md).
  - **E3 (Звуковые шины и 3D-звук):** `default_bus_layout.tres` (6 шин), `OpponentEngineAudio3D.gd` с Доплером, перцептивные ползунки.
  - **E4 (Физика `тест2` + шины):** в [handling.json](../game/data/handling.json) и `F1CarController.gd` уменьшен базовый занос задней оси (`lateral_grip_scale: 3.05`, `no_tc_oversteer_gain: 0.09`), добавлен прогрессивный занос на почти мёртвых (`<30%`) и убитых (`<15%`) шинах (`compute_worn_tire_slide_factors()`). `TireSystem.gd` (Hard) не тронут.
  - **ИИ-гонщики:** в `AIDriver.gd` заменено случайное рысканье на оптимальную гоночную траекторию (`compute_optimal_racing_line()`: вход снаружи → апекс внутри → выход наружу) и профили 9 наций/команд (`_apply_nation_profile()`).
  - **Пост-финиш, наблюдение и досимуляция:** в `RaceScene.gd` добавлен режим наблюдения (вращение камеры мышью, зум, `Q/E`/`←→`, `C`: Орбита / Задний / T-Cam) и кнопка **«Досимулировать гонку»** в сюжете. Финишировавшие болиды исчезают с трассы (`AIDriver`, `RemoteCarProxy`, игрок) и не мешают оставшимся; в `F1TimingTower.gd` добавлены клетчатый флаг (шапка + строки финишировавших) и подсветка + иконка глазика для наблюдаемого пилота; в `MinimapWidget.gd` скрываются финишировавшие и подсвечивается наблюдаемый с глазиком.
  - **Мультиплеер — чат, `/bandasha` и сюрприз:** общий чат `MultiplayerChatWidget.gd` (лобби, гонка, наблюдение) через существующий `race_event` (без редеплоя Render), секретная команда `/bandasha` (не улетает в чат, всплывашка со всеми никами в комнате), нормализация RU/EN/mixed/leet в `MultiplayerPrank.gd`, косметический разворот 180° (`"rev": 1`), убитые шины и ось (пит-стопы не помогают), инвертированное управление.
  - **Озвучка тим-радио и SFX (ElevenLabs):**
    - 60 реплик (`6` `steward/` + `27` `engineer_m/` + `27` `engineer_f/`) в `game/assets/audio/radio/`, прогнанных через **двухпроходную нормализацию громкости** `tools/audio/process_f1_radio.py` (разброс сокращён с `5.3 dB` до `1.6 dB`, уровень `-13.6..-12.0 dB`, в `AudioManager.gd` `_radio_player.volume_db = 2.0`).
    - 10 новых F1 SFX (`pit_wheelgun`, `pit_jack_release`, `whoosh_overtake`, `crash_heavy`, `crash_light`, `drs_open`, `drs_close`, `penalty_gavel`, `crowd_cheer`, `tire_screech`) через `tools/audio/generate_elevenlabs_sfx.py`; старые заглушки сохранены в `tools/audio/raw/sfx_backup/`.
    - Скрипт-генератор радио: `tools/audio/generate_elevenlabs_radio.py`. Таблица реплик: [RADIO_VOICE_SCRIPT.md](../docs/RADIO_VOICE_SCRIPT.md).
  - **Баланс прокачки и симуляция сюжета:** R&D прогресс ИИ по сезону (`SeasonManager.get_ai_season_upgrade_bonus()`), меню `StorySimulatorModal.gd`.
  - **UI-редизайн по [UI_DESIGN_SYSTEM.md](../docs/UI_DESIGN_SYSTEM.md) — ГОТОВО (`S0–S5`, 2026-12-26):**
    - Полностью мигрированы все экраны, HUD, телеметрия, катсцены и модалки на `TRCTheme.gd` («Паддок» + «Трансляция», тёплое золото): `MainMenu.gd`, `VNScene.gd`, `TeamSelect.gd`, `RaceScene.gd`, `F1TimingTower.gd`, `MinimapWidget.gd`, `CarTelemetryWidget.gd`, `RaceCutsceneDirector.gd`, `WeekendHub.gd`, `MultiplayerLobby.gd`, `MultiplayerChatWidget.gd`, `SeasonFinale.gd`, `SettingsModal.gd`, `SaveLoadModal.gd`, `StorySimulatorModal.gd`, `TutorialModal.gd`, `DrivingTutorialOverlay.gd`, `TireSystem.gd`, `RemoteCarProxy.gd`.
    - `RaceScene.gd`: удалена дублирующая верхне-левая панель, все блоки HUD переведены на якоря (`1920×1080`, `1920×1200`, `2560×1080`), объединённая шапка в `F1TimingTower`, чип DRS скрыт в ожидании, добавлено 5-плиточное пит-меню и единый BR-кластер пилота, чистый русский язык; `DrivingTutorialOverlay` временно показывает скрытый DRS-чип на шаге обучения.
    - `GenshinTheme.gd` удалён (`0` ссылок в `game/`), `0` хардкодных `Color("#...")` в UI/сценах/телеметрии/катсценах/мультиплеере.
    - Фирменная эмблема (`branding/trc-emblem.png` / `.ico`) подключена в `game/project.godot` и `game/export_presets.cfg`.
  - **Blender 3D-ассеты (`E2`, 2026-12-26):**
    - Создан воспроизводимый headless-генератор `tools/blender/build_trc_assets.py` (Blender 5.2.2 LTS):
      - `game/assets/3d/cars/f1_car.glb` (`14 616` треугольников, `373 KB`) — скульптурный Subsurf-монокок, подрезанные понтоны, Halo, диффузор, задний фонарь `brake_light`, подвижный `DRS_Flap`, 4 колеса с пивотами поворота и материалами `primary`/`secondary`/`accent`/`tire_ring`.
      - 13 оптимизированных пропов окружения в `game/assets/3d/props/*.glb` (`28–326` треугольников) для `MultiMesh`.
    - Доработан загрузчик `F1CarVisual._setup_custom_glb()` (обёртка передних пивотов, `DRS_Flap`, `tire_ring`, `brake_light`, безопасный поиск `AssetResolver`).
    - Все `.glb` импортированы в Godot 4.8 и покрыты автотестами в `validate_project.gd` (Graceful Fallback сохранён).
  - **Переделка 2D-портретов ВН (высокое качество, стоячие `2:3`):**
    - Новый стандарт: стоячие спрайты по бёдра **`1024×1536` RGBA PNG**, выровненные по нижнему краю под окно диалога (вместо старых обрезанных `540×680` бюстов). Генерация по 1 персонажу на плоском `#00FF00` хромакее (явно просить `image-generator` **строго 1 генерацию без автоповторов**, чтобы не тратить 5ч-квоту картинок), вырезка с despill и зачисткой зазоров.
    - **Готово (`58 / 58` v2-ассетов — 100%!):**
      - **Логотипы:** `9 / 9` (`512×512` RGBA PNG).
      - **Фоны (ключевые + трассы):** `14 / 14` (`1920×1080` RGB PNG).
      - **Портреты P1/P2:** `17 / 17` (`1024×1536` RGBA PNG, стоячие по бёдра).
      - **Портреты P0:** `18 / 18` (`yurio`, `ningguang`, `zhongli`, `neuvillette`, `varka`, `furina` — по 3 эмоции).
    - **Полная таблица промптов (v1 → v2):** [ASSETS_V2_PROMPTS.md](../docs/ASSETS_V2_PROMPTS.md).
  - **Сюжет, новогодние правки и обучение (2026-12-25):**
    - В `VNScene.gd` добавлены полноэкранные интерлюдии (`"type": "interlude"`), клик в любом месте экрана и кнопка «Назад» (`←` / `Backspace`).
    - Во всех 19 `game/data/dialogues/*.json` расширен сюжет: перелёты между этапами, закулисные сцены «Тем временем...», заговор Панталоне × Шамачурл («Операция Туча»), раскрытие Варки, красный флаг/саботаж в Натлане; везде убрано «С наступающим Тайным Сантой» — теперь игра подаётся как **подарок от Тайного Санты на Новый год**.
    - Первая переигровка каждой гонки/сессии — **бесплатно**, со 2-й — по 1 шоколадке (`GameState.free_replays_used`, `SaveManager.gd`, `RaceScene.gd`).
    - В Пролог добавлен интерактивный шейкдаун (`DrivingTutorialOverlay.gd`, `session_type == "tutorial"`) с паузами, затемнением и точным spotlight-прожектором по реальным координатам HUD; при первом появлении Кинича (`round_01_pre.json`) звучит `tutututu_meme`.
  - **Фикс вылетов Windows (Intel UHD), Soft в квалификации и ребаланс ИИ (2026-12-26):**
    - По всем 5 логам `godot_engine*.log` причина случайных зависаний/вылетов — `Vulkan device was lost (TDR)` на Intel UHD Graphics (`Forward+` без `VK_EXT_device_fault`).
    - Переключён рендер по умолчанию на **`GL Compatibility` (`OpenGL 3.3`)** в `game/project.godot`, убран `SCALING_3D_MODE_FSR` (заменён на `SCALING_3D_MODE_BILINEAR`) в `game/autoload/GraphicsSettings.gd` (также обновлён FPS-оверлей под `TRCTheme`), отключён `glass_blur.gdshader` на пресете `low` в `TRCTheme.create_modal_backdrop()`.
    - **Soft в квалификации (`q1` / `q2`):** `SeasonManager.build_race_config()` и `RaceScene._ready()` автоматически ставят `start_compound = "soft"`, описания в `WeekendHub.gd` обновлены.
    - **Ребаланс ИИ (`AIDriver.gd`):** сжата формула `base_speed` (`73.6 + speed*0.62 + downforce*0.28`), обновлены множители сложности (`rookie: 0.90`, `racer: 1.02`, `tutututu: 1.07`), бонус Кинича (`red_boar`) снижен с `+0.03` до `+0.008`, выровнены национальные профили (при сохранении `Williams straight > Fontaine corner`).
    - Проверки добавлены в `validate_project.gd`: разброс Q1 на `racer` **`1.09s`** (цель `< 2.50s`, ~13s на 12 кругах), скорость Кинича на `tutututu` **`89.13`** < игрок с DRS+ERS **`99.57`**.
  - **E5 (Сюжет без мемов), E7 (детализация и `TONE_MAPPER_AGX`), UX/логи (`LogManager.gd`, `SceneRouter.gd`, шоурум `TeamSelect.gd`).**
- **Динамическая камера, взгляд назад и переработка всех 9 трасс (2026-12-27):**
  - **Динамическая камера (`F1CarController.compute_dynamic_camera_offsets`):** tail-swing наружу поворота, доворот взгляда в апекс (look-to-apex), лёгкий крен (`±2.5°`), продольный G-сдвиг на разгоне/торможении и бонус FOV при DRS/ERS. Переключатель «Динамическая камера в поворотах» в `SettingsModal.gd` (`GameState.assists["dynamic_camera"] = true`, синхронизируется на лету в `apply_assists_dict`).
  - **Взгляд назад (`look_back`):** бинды **`Q` / `V`** + **`R3`** (`JOY_BUTTON_RIGHT_STICK`). Мгновенный переброс камеры назад с `reset_physics_interpolation()` во всех 3 режимах (`Chase`, `T-Cam`, `Bumper`), индикатор `◀ ВИД НАЗАД` в `RaceScene.gd`.
  - **CC0 PBR и HDRI (Poly Haven API, `tools/assets/fetch_cc0_assets.py`):** 11 комплектов 512×512 PBR-текстур (`2.1 MB`: `asphalt`, `runoff`, все 9 биомов) + 6 1K HDRI-небосводов (`7.9 MB`: `day`, `sunset`, `overcast`, `dusk`, `dawn`, `night`). Внесены в `CREDITS.md` и `tools/assets/cc0_manifest.json`.
  - **13 органических деревьев/скал (`tools/blender/build_foliage_props.py`, `276 KB`):** корни-подпорки, ветвистые стволы, ярусные площадки сакуры, зубчатые ярусы елей, изогнутые перья пальм, слоистые валуны и плоские облака (визуально проверено `/tmp/trc_foliage_preview.png`).
  - **41 многоматериальный 3D-ориентир (`tools/blender/build_track_landmarks.py`, `1.2 MB`):** по референсам всех 9 `track_*.png` (Собор Барбатоса + 5-лопастные мельницы, парящий Нефритовый дворец + джонки, замок Тэнсюкаку + Тории + 3D-молнии, Академия с вращающейся сферой + арки корней, Мавзолей Дешрета с кристаллом, Дворец Мермония с водопадами + акведук, арки каньона + крылатые трибуны Натлана, полярная станция + маяки с лучом + айсберги Нод-Края, Заполярный собор с луковичными куполами + мосты Снежной, F1 стартовая арка / трибуна / будки маршалов / мачты света).
  - **Оптимизация `GraphicsSettings`:** теги `detail_tier` (`hero` / `major` / `detail`), `visibility_range_end`, `cast_shadow`, `animated_landmarks` и `use_hdri_sky` (на `low` — `ProceduralSkyMaterial` и скрыты `detail`-объекты). Поребрики в 7 `game/data/tracks/*.json` синхронизированы с референсами.
  - **Цельная UV-текстурированная 3D-карта Мондштадта (`tools/blender/build_world_mondstadt.py`, пилот 3D-сима):**
    - Собирается в Blender 5.2 точно по кубическому сплайну `game/data/tracks/mondstadt.json` и референсу `track_mondstadt.png`, встроены 8 CC0 PBR-текстур Poly Haven (`castle_wall_slates`, `clay_roof_tiles_02`, `wood_planks`, `plastered_wall`, `rock_face_03`, `fabric_pattern_07`, `concrete_wall_008`, `aerial_grass_rock`).
    - 3 LOD-слоя (`160 690 tris` суммарно, `55` mesh-объектов, `14.1 MB`):
      - `mondstadt_core.glb` (`42 870 tris`, `3.6 MB`): рельеф 1.8×1.8 км, озеро Сидер, обрыв Звездопада, горное кольцо 360°, крепость-остров и собор Барбатоса, 2-этажный пит-комплекс, 3 деревянные трибуны, 4 hero-мельницы с вращающимися `Blades_*`.
      - `mondstadt_mid.glb` (`66 436 tris`, `5.9 MB`): 4 доп. мельницы, непрерывные каменные стенки вдоль поворотов, 64 флага, 16 коттеджей на холмах, 420 деревьев.
      - `mondstadt_detail.glb` (`51 384 tris`, `4.6 MB`): ещё 300 деревьев, 240 кустов, 120 валунов, 240 луговых цветов и парусники на озере.
    - Подключено через `AssetResolver.load_world_layer_or_null()` и `TrackBuilder._build_custom_world_scenery()` (`Low` = `core`, `Medium` = `core + mid`, `High/Ultra` = `core + mid + detail`).
  - **Мягкая динамическая камера (`F1CarController.gd`):** отфильтровано продольное ускорение (`rate 3.2`), снижены амплитуды (`lat_x ±0.42`, `apex_x ±1.15`, `roll ±1.38°`), плавная инерция `2.6–3.2` вместо `8.5` — без рывков на клавиатуре `A/D`.
  - **Апгрейд окружения Мондштадта v2 и фикс HUD (2026-12-27):**
    - **HUD (`RaceScene.gd`):** `_driver_cluster.grow_horizontal = Control.GROW_DIRECTION_BEGIN`, ширина `468px` (`offset_left = -492.0`), компактные шкалы `ТОРМ/ГАЗ/ERS` и подпись камеры `"[C] сзади · [Q] назад"` — ничего не выезжает за правый край экрана.
    - **Облака и Jumbotron (`TrackEnvironmentBuilder.gd`, `TrackBuilder.gd`):** процедурные 3D-облака `CloudLayer` скрыты при активном HDRI-небе (`use_hdri_sky == true`); убраны пустые голубые экраны Jumbotron в `CustomWorld` Мондштадта (на остальных трассах используется `TrackMaterialLibrary.get_billboard_material`).
    - **Анти-тайлинг шейдер и атмосфера (`game/assets/shaders/terrain_detail.gdshader`, `mondstadt.json`):** GL-Compatibility-безопасный шейдер двойного масштаба (ближний + повёрнутый макро-UV + мировая вариация) применён к `MW_Grass` и `MW_Cliff`; включена лёгкая воздушная дымка (`fog_enabled: true`, `fog_color: "#C8E3F8"`, `fog_density: 0.00055`, `fog_aerial_perspective: 0.68`).
    - **Фахверковые деревни и собор (`tools/blender/build_world_mondstadt.py`):** удалены старые low-poly икосферные деревья/кусты/валуны; построены настоящие **фахверковые дома Тюдоров** (цоколь, дубовые балки, двускатные крыши с выносом, ставни, крыльцо, дымоходы) + 2 усадьбы в 5 кластерах; приподнят и увеличен собор Барбатоса (`base_z = 11.5`, масштаб `1.22×`) с арочным каменным мостом через озеро Сидер; экспортирован `game/data/worlds/mondstadt_scatter.json` (**`1 283`** инстанса, 9 видов).
    - **Гибридный CC0 Poly Haven пакет природы (`game/assets/3d/nature/*.glb`, `5.86 МБ`):**
      - 5 полноценных 3D-моделей (`tools/assets/fetch_polyhaven_models.py`, `tools/blender/prepare_nature_pack.py`): `shrub_sorrel_01`, `boulder_01`, `fern_02`, `dandelion_01`, `wine_barrel_01`.
      - 4 ветвистых alpha-card дерева с реальными фотограмметрическими текстурами коры и листвы Poly Haven: `pine_tree_01`, `fir_tree_01`, `island_tree_01`, `tree_small_02` (визуально проверены `/tmp/nature_pack_preview.png`).
      - Подключены через GPU-инстансинг **`MultiMeshInstance3D`** (`WorldScatter_*` в `TrackBuilder.gd`) с alpha-scissor (`0.42`, `CULL_DISABLED`), тенями и LOD по `GraphicsSettings`.
    - **Обновлена документация:** `CREDITS.md` и `tools/assets/cc0_manifest.json` (`models_3d`).
  - **Все 9 полноценных 3D-миров + 15 видов природы CC0 Poly Haven (2026-12-27):**
    - Общий Blender-кит `tools/blender/world_kit.py`, расширенный пакет природы `tools/blender/build_biome_nature.py` + `tools/assets/make_biome_tree_tex.py` (`15` `.glb`, **`9.55 МБ`**): добавлены `sakura_tree_01`, `autumn_tree_01`, `jungle_palm_01`, `jungle_canopy_01`, `snow_pine_01`, `red_boulder_01`.
    - `tools/blender/build_worlds_batch1.py` & `build_worlds_batch2.py` — все 8 оставшихся трасс переведены на полноразмерные UV-текстурированные 3D-миры (`core`/`mid`/`detail`) + `game/data/worlds/<id>_scatter.json` (**`9 197`** GPU-инстансов суммарно):
      - `mondstadt` (1 283 инстанса), `liyue` (1 074, парящий `Bob_JadeChamber`), `inazuma` (1 110, `460` сакур, Тэнсюкаку, молнии), `sumeru_forest` (1 300, `Spin_Astrolabe`, арки корней), `sumeru_desert` (760, `Spin_DeshretCore`, пирамиды, прожекторы), `fontaine` (680, дворец Мермония, водопады, акведук, 34 дома), `natlan` (960, месы, лавовый разлом `MW_Lava`, арки, тотемы), `nodkrai` (880, 2 маяка `Spin_Lighthouse_*`, айсберги, станция), `snezhnaya` (1 150, собор с 9 луковичными куполами, мост, `520` заснеженных елей, сияние).
    - `TrackBuilder.gd`: добавлена анимация `Spin_*` (`spin_y`) и `Bob_*` (`bob_y`), исключён `MW_Lava` из теней, расширен `_is_foliage_species()` на все новые виды деревьев.
    - Обновлён `CREDITS.md`.
  - **Фиксы всех 9 трасс, оптимизация камней и возврат камеры (кандидат на `v1.1.1`, 2026-12-27):**
    - **15× ускорение рендера камней (Натлан и Пустыня Сумеру):** в `tools/blender/optimize_nature_tris.py` сварены вершины и децимированы `boulder_01`/`red_boulder_01` (`26 612 → 1 762 tris`, `282 KB`) и `dandelion_01` (`19 167 → 1 545 tris`).
    - **Правки геометрии и коллизий на 9 трассах:** стартовая арка `StartGantry` вынесена за пит-лейн, расширена траншея под трассой (`wall_offset + 18m` на `z = -0.35m`), отключены legacy `SideGrandstand_*` на `CustomWorld`, расширена маска паддока `[-42..+56]` и сдвинут пит-комплекс на `lat = +39.5m`, убраны левитирующие постройки (глубокие фундаменты `-5..-16m`), перенесены ворота Ли Юэ в залив, исправлен каньон Натлана (`ALL CLEAR!` в Blender-аудите).
    - **Асимметричный возврат динамической камеры (`F1CarController.gd`):** добавлен `step_camera_axis()` — плавный вход в поворот (`4.2/s`, крен `3.6/s`) и быстрый возврат к центру при выходе на прямую или перекладке руля (`12.5/s`, крен `11.5/s`, `camera.position.lerp` ускорен с `10.0` до `14.0`). Уменьшен вклад остаточного бокового скольжения (`lat_speed / 22.0`) и слегка подтянуты амплитуды Chase (`lat_x ±0.34`, `apex_x ±0.85`, `roll ±0.020`). Покрыто юнит-тестами в `validate_project.gd` (остаточное смещение `< 0.04` за `0.25s`).
  - **Улучшение окружения 9 трасс — Уровень A (ветка `feat/tracks-tier-a`, 2026-12-27):**
    - **Текстуры 1K с VRAM-сжатием:** `tools/assets/fetch_cc0_assets.py` обновлён (`--size 1024`, `--only`, `--force`, `--skip-hdri`, строгая проверка слагов), все 11 старых и 5 новых папок (`rock_generic`, `dirt_dry`, `forest_floor`, `meadow_grass`, `snow_rock`) скачаны в `1024×1024` и переимпортированы с `compress/mode=2`, mipmaps и `normal_map=1`.
    - **Сплат-рельеф (`MW_Terrain`, `COLOR_0`):** в `tools/blender/world_kit.py` и `build_world_mondstadt.py` включён единый меш `MW_Terrain` с вершинными весами (`R=rock`, `G=detail`, `B=macro`, `n=150`, `export_vertex_color="ACTIVE"`), новый `gl_compatibility`-шейдер `game/assets/shaders/terrain_splat.gdshader` (9 сэмплеров, трипланарные скалы с отключением на `Low`, двухчастотная макровариация, fallback на `tint`), блоки `terrain` во всех 9 `game/data/tracks/*.json`.
    - **Кластерный разброс и трава:** добавлены `wk.scatter_species()` (`forest`/`grove`/`trackside` + spatial hash) и `game/assets/3d/nature/grass_clump_01.glb` (`16 tris`). Все 9 трасс в пределах бюджетов (`core ≤ 53.3k`, `mid ≤ 31.8k`, `detail ≤ 2.6k`, `scatter ≤ 2220`, `small ≤ 1156`, `pit_hits=0`).
    - **Фикс воды и `wk.smoothstep()`:** исправлен `wk.smoothstep()` для убывающих границ (вернулись карстовые пики Ли Юэ, холмы/каналы/айсберги/лавовый каньон); добавлена сетчатая маска воды `water_mask` и `water_z=-0.85` на Ли Юэ, Фонтейне и Нод-Крае — вода полностью убрана с трасс и паддоков.
    - **Заполнение пустых слоёв и фасады Фонтейна:** 34 дома Фонтейна заменены на фасады Beaux-Arts (цоколь, карнизы, окна с рамами, балконы, мансарды + луговая основа за городом, скамейки/клумбы); заполнены `mid`/`detail` Нод-Края (причалы, хижины, буи, льдины, сугробы), `detail` Натлана (базальт с лавой, флаги, жаровни) и Снежной (фонари, штакетник, сугробы, сани).
    - **Горизонт и обочина:** подключены дальние горы (`HorizonMountains`), сплошные шинные стенки (`TyreWalls`) и сетка-ограждение (`CatchFencePosts`/`CatchFencePanels`, тёмная сталь `#3B424D`); `camera_far` поднят (`Low 1500 / Med 2200 / High 2400 / Ultra 2600`).
    - **Автотесты и съёмка:** добавлены `game/tests/capture_track_shots.gd` (с `frame_post_draw`) и `_test_tier_a_tracks_and_budgets()` в `validate_project.gd` (`ALL CHECKS PASSED`). Средний FPS на Medium (`3420×2146`, Apple M2): **74.6 – 89.1 FPS** на всех 9 трассах.
- **Windows-сборка (2026-12-27 16:59, релиз `v1.2.0`, отладочные кнопки скрыты через `OS.is_debug_build()`):**
  - Установщик (NSIS MUI2, LZMA): `build/TeyvatRacingClub-Setup.exe` (**`216M`**, SHA-256 `8758c168867cbd4ce1a15b4bf288e161d44c12464a1c7df32df72e769fb0a6bf`).
  - Портативный архив: `build/TeyvatRacingClub-Windows-x64.zip` (**`268M`**).
  - Исполняемый файл: `build/windows/TeyvatRacingClub.exe` (**`348M`**, PE32+ x86-64).
  - Пайплайн пересборки: `tools/installer/generate_installer_art.py`, `tools/installer/installer.nsi`, `tools/installer/build_installer.sh`.

## Проверено vs Не проверено
- **Проверено (2026-12-27):**
  - `HOME=/tmp/godot_home godot --headless --path game --quit` (exit `0`).
  - `HOME=/tmp/godot_home godot --headless --path game --script res://tests/validate_project.gd` → **`ALL CHECKS PASSED.`** (`0` падений, `0` `SCRIPT ERROR`), включая `_test_tier_a_tracks_and_budgets()` и release-gate проверки `OS.is_debug_build()`.
  - Пересборка `build/TeyvatRacingClub-Setup.exe` (`216M`, SHA-256 `8758c168867cbd4ce1a15b4bf288e161d44c12464a1c7df32df72e769fb0a6bf`).
- **Не проверено:**
  - Живой проезд на реальной Windows с Intel UHD Graphics (FPS, визуал PBR/HDRI под `GL Compatibility`, SmartScreen, ощущение быстрого возврата камеры и взгляда назад в борьбе).

## Следующие шаги
1. **Протестировать релиз `v1.0.0`** (`https://github.com/stoff7/teyvatracingclub/releases/tag/v1.0.0`) и лендинг (`https://stoff7.github.io/teyvatracingclub/`) на Windows (в т.ч. Intel UHD Graphics, SmartScreen и баланс ИИ на 12 кругах).
2. **При правках** обновлять релиз / патч `v1.0.x` через `tools/installer/build_installer.sh`.
3. **Пересборка Windows-сборки** после финальной проверки новых правок.
4. **E8 (оптимизация загрузки трасс и FPS)** из [IMPROVEMENT_PLAN.md](../docs/IMPROVEMENT_PLAN.md).

## Ссылки
- Дизайн-система UI: [UI_DESIGN_SYSTEM.md](../docs/UI_DESIGN_SYSTEM.md)
- Промпты 2D-ассетов v2 (58 шт.): [ASSETS_V2_PROMPTS.md](../docs/ASSETS_V2_PROMPTS.md)
- План улучшений: [IMPROVEMENT_PLAN.md](../docs/IMPROVEMENT_PLAN.md)
- Скрипт радио: [RADIO_VOICE_SCRIPT.md](../docs/RADIO_VOICE_SCRIPT.md)
- Лицензии: [CREDITS.md](../CREDITS.md)
- Открытые задачи: [open-issues.md](open-issues.md)
- Решения: [decisions.md](decisions.md)
- Команды: [commands.md](commands.md)