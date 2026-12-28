# Техническая архитектура и ADR — Teyvat Racing Club

Этот документ фиксирует технические решения, структуру проекта Godot 4, контракты данных между модулями, физику и инфографику болида, генерацию трасс и конвейер сборки под Windows.

---

## 1. Ключевые архитектурные решения (ADR)

### ADR-01: Godot 4 Standard (GDScript) + Forward+ с fallback на OpenGL 3
- **Целевая версия движка:** Godot 4.8 Standard (`4.8.stable.official.6b1d9928d`, без C#/.NET; единая версия для локальной разработки и GitHub Actions CI).
- **Рендеринг по умолчанию:** `Forward+` (Vulkan) для красивого освещения, теней, частиц дождя и bloom на современных ПК с Windows.
- **Fallback-совместимость:** в дистрибутив для Windows прикладывается альтернативный ярлык/bat-скрипт запуска `TeyvatRacingClub.exe --rendering-driver opengl3` на случай запуска на ноутбуках со старыми драйверами Vulkan.
- **Разрешение UI:** базовое `1920 × 1080`, режим масштабирования `canvas_items`, aspect `expand`.

### ADR-02: Строгое разделение ВН/Карьеры и 3D-гонок
- ВН, экраны уик-энда (практика, стратегия, таблица чемпионата) и система сохранений живут в отдельном слое и взаимодействуют с 3D-гонкой **только через контракты `RaceConfig` (вход) и `RaceResult` (выход)**.
- Это позволяет:
  - тестировать любую трассу и режим гонки изолированно (даже запуском сцены напрямую);
  - безопасно дописывать сюжет и диалоги без риска сломать 3D-физику.

### ADR-03: Параметрический `@tool`-генератор трасс вместо ручной сборки 9 карт
- Все 9 трасс используют одну сцену-генератор (`TrackBuilder` на базе `Path3D` + процедурный меш дороги/поребриков/отбойников + маркеры пит-лейна, чекпоинтов и зон DRS).
- Геометрия поворотов, цвета, свет и набор декораций загружаются из JSON (`game/data/tracks/<track_id>.json`), а в редакторе Godot дизайнер может свободно двигать точки `Path3D` мышкой.

### ADR-04: Кастомный F1-контроллер (НЕ `VehicleBody3D`)
- Встроенный `VehicleBody3D` в Godot 4 нестабилен на высоких скоростях и поребриках.
- Используется кастомный контроллер на базе `CharacterBody3D` (или кинематической модели по лучу к земле `RayCast3D`), где продольная тяга, боковое сцепление, занос, DRS, ERS, износ шин и 5 узлов повреждений рассчитываются явно по понятным кривым и коэффициентам.

### ADR-05: Пресетная модель повреждений и векторный HUD через `_draw()`
- Повреждения болида не вычисляются через физическую симуляцию крыльев/аэродинамики — они меняют состояние 5 фиксированных узлов (`ok` / `warning` / `critical`), для каждого из которых заданы константные штрафы.
- Схема болида в HUD рисуется процедурно методом `Control._draw()` (`CarTelemetryWidget`), что гарантирует идеальную чёткость на любом экране и мгновенную перекраску узлов (`зелёный → жёлтый → красный`).

### ADR-06: Graceful Fallback для всех внешних ассетов
- Вспомогательный загрузчик `AssetResolver` при запросе портрета, фона, логотипа, 3D-модели или звука сначала ищет файл в `res://assets/...`. Если файл ещё не добавлен — возвращает сгенерированный программно плейсхолдер (цветную плашку с подписью, примитивный болид в цветах команды, тишину).

### ADR-07: Изолированный 6-игроковый онлайн-мультиплеер (`WebSocketPeer` + внешний релей)
- Онлайн-режим «Быстрый Гран-при (до 6 игроков + ИИ-боты до 10 машин)» выделяется в отдельный модуль (`NetworkManager`, `MultiplayerLobby`, `RemoteCarProxy`) поверх встроенного `WebSocketPeer` (`wss://`) и тонкого Python-релея (`server/relay_server.py` на `aiohttp` для Render.com Free / локального запуска `ws://127.0.0.1:8765`), не затрагивая одиночную ВН-кампанию, `SeasonManager` и `chocolate_debt` (подробный план в `handoff/multiplayer-plan.md`).
- Клиенты передают свои снапшоты состояния (20 Hz), хост симулирует недостающих ИИ-ботов и рассылает `bots_state` (15 Hz) и события старта/погоды/финиша (`race_event`), а гости отображают удалённые болиды через сглаживающие прокси `RemoteCarProxy`. При выходе хоста сервер автоматически передаёт роль хоста следующему живому игроку.

---

## 2. Структура директорий проекта

```text
teyvatracingclub/
├── README.md
├── AGENTS.md
├── render.yaml                  # Конфиг Render.com Web Service для WS-релея
├── .github/workflows/
│   └── build-windows.yml        # Автосборка Windows x86_64 .exe + .pck
├── docs/
│   ├── GDD.md
│   ├── ARCHITECTURE.md
│   ├── ASSETS_SPEC.md
│   └── ROADMAP.md
├── server/
│   ├── relay_server.py          # Тонкий Python aiohttp WebSocket-релей комнат (до 6 игроков)
│   ├── requirements.txt         # Зависимости сервера (aiohttp)
│   ├── Dockerfile               # Контейнер релея для облака/локального запуска
│   └── test_relay.py            # Автотест 6-игрокового релея
└── game/                        # Корень Godot 4 проекта
    ├── project.godot
    ├── export_presets.cfg
    ├── autoload/
    │   ├── GameState.gd         # Текущая карьера, команда, флаги сюжета, chocolate_debt
    │   ├── SeasonManager.gd     # Календарь 9 этапов, очки F1, генерация погоды сезона
    │   ├── SaveManager.gd       # JSON-сохранения в user://save_slot_1.json
    │   ├── AudioManager.gd      # Шины Master / Music / Engine / SFX + тим-радио
    │   ├── AssetResolver.gd     # Загрузка ассетов с fallback-заглушками
    │   ├── NetworkManager.gd    # WebSocket-клиент, пробуждение сервера, состояние комнаты
    │   └── SceneRouter.gd       # Плавные переходы между экранами
    ├── data/
    │   ├── teams.json           # 9 команд, цвета ливрей, пилоты, боссы, статы
    │   ├── upgrades.json        # Апгрейды из Свободной практики
    │   ├── tutorials.json       # 6 карточек обучения
    │   ├── memes.json           # Локальные шутки для радио/загрузки/ВН
    │   ├── tracks/              # 9 JSON-конфигов трасс (точки Path3D, палитра, DRS)
    │   └── dialogues/           # JSON-сценарии ВН по главам и командным веткам
    ├── scenes/
    │   ├── menu/                # Главное меню, выбор команды
    │   ├── multiplayer/         # Онлайн-лобби (создание/вход по коду, 6 слотов, настройки)
    │   ├── vn/                  # Сцена визуальной новеллы (VNRunner)
    │   ├── weekend/             # Экран уик-энда (практика, Q1/Q2, стратегия, таблица)
    │   ├── race/                # 3D-мир гонки, пит-лейн, HUD
    │   └── finale/              # Финал чемпионата и «Чек FIA на шоколадки»
    ├── scripts/
    │   ├── contracts/           # RaceConfig.gd, RaceResult.gd
    │   ├── cutscenes/           # RaceCutsceneDirector.gd (5-сек AnimationPlayer катсцены)
    │   ├── multiplayer/         # RemoteCarProxy.gd (интерполяция/экстраполяция, Label3D)
    │   ├── physics/             # F1CarController.gd, F1CarVisual.gd, F1EngineAudio.gd, DamageSystem.gd, TireSystem.gd, StewardSystem.gd
    │   ├── ai/                  # AIDriver.gd
    │   ├── track/               # TrackBuilder.gd (@tool), TrackMaterialLibrary.gd, TrackEnvironmentBuilder.gd, WeatherController.gd
    │   ├── telemetry/           # CarTelemetryWidget.gd, F1TimingTower.gd, MinimapWidget.gd
    │   └── ui/                  # TRCTheme.gd (план, см. UI_DESIGN_SYSTEM.md), GenshinTheme.gd, SaveLoadModal.gd, SettingsModal.gd, TutorialModal.gd
    ├── assets/                  # Подключаемые 2D, 3D, Audio, Video файлы (см. ASSETS_SPEC.md)
    └── tests/                   # Headless-скрипты валидации JSON, контрактов и физики
```

---

## 3. Autoload-сервисы и поток данных

```text
[MainMenu / TeamSelect]
         │
         ▼
  [VNRunner (Сюжет)] ◄─────────────────────────────┐
         │ (start_session: practice / q1 / q2 / race)
         ▼                                         │
  [SeasonManager] ── собирает RaceConfig ──► [RaceScene3D]
         ▲                                         │
         └──────── возвращает RaceResult ──────────┘
         │
         ▼
  [SaveManager] (автосейв в user://save_slot_1.json)
```

### Основные обязанности Autoload
1. **`GameState`**:
   - `player_name: String = "Юрио"`
   - `selected_team_id: String`
   - `difficulty: String` (`"rookie" | "racer" | "tutututu"`)
   - `assists: Dictionary` (`racing_line`, `tc`, `abs`)
   - `chocolate_debt: int` — инкрементируется на `+1` при каждом нажатии **«Переиграть за шоколадку»**; пишется на диск немедленно, чтобы не сбрасывался при перезапуске сессии.
   - `story_flags: Dictionary` — решения из развилок ВН.
   - `car_upgrades: Dictionary` — уровни прокачки (`speed`, `downforce`, `tire_wear`, `ers_capacity`).
2. **`SeasonManager`**:
   - Хранит календарь 9 Гран-при (`current_round: int`, `0..8`) и текущую фазу уик-энда (`"vn_pre" | "practice" | "q1" | "q2" | "strategy" | "race" | "vn_post"`).
   - На старте новой кампании выбирает этап для **1 случайного дождя** из разрешённого списка (по умолчанию: Инадзума, Сумеру: Лес или Нод-Край) и сохраняет его в `random_rain_round`.
   - Ведёт очки Личного зачёта (10 пилотов) и Кубка конструкторов (9 команд). Система очков: `[25, 18, 15, 12, 10, 8, 6, 4, 2, 1]` + `1` очко за лучший круг (если финиш в топ-10).
3. **`SaveManager`**:
   - Формат `user://save_slot_1.json` с полем `"schema_version": 1`.
   - Сохраняет состояние перед каждой сессией и сразу при изменении `chocolate_debt`.

---

## 4. Контракты данных

### 4.1. `RaceConfig` (Вход в 3D-сцену)
Передаётся в `RaceScene3D` при запуске Практики, Q1, Q2 или Гонки:

```json
{
  "session_type": "race",
  "round_index": 5,
  "track_id": "fontaine",
  "laps": 8,
  "player_team_id": "liyue_jade",
  "difficulty": "racer",
  "assists": { "racing_line": true, "tc": true, "abs": true },
  "upgrades": { "speed": 2, "downforce": 1, "tire_wear": 2, "ers_capacity": 1 },
  "starting_grid": ["red_boar", "liyue_jade", "fontaine_arrows", "..."],
  "player_strategy": {
    "start_compound": "medium",
    "planned_pit_lap": 4,
    "next_compound": "hard"
  },
  "weather_plan": {
    "mode": "planned_rain",
    "start_state": "dry",
    "rain_start_lap": 3,
    "rain_end_lap": 7,
    "is_fake_shamachurl": false
  },
  "multiplayer_mode": false,
  "multiplayer_roster": [],
  "player_grid_slot": 0
}
```

### 4.2. `RaceResult` (Выход из 3D-сцены)
Возвращается по завершении сессии (включая симулированную практику или досрочный финиш):

```json
{
  "session_type": "race",
  "round_index": 5,
  "completed": true,
  "player_position": 2,
  "fastest_lap_driver_id": "liyue_jade_player",
  "standings": [
    { "driver_id": "red_boar_1", "team_id": "red_boar", "total_time_sec": 492.4, "best_lap_sec": 59.1, "penalties_sec": 0 },
    { "driver_id": "liyue_jade_player", "team_id": "liyue_jade", "total_time_sec": 494.1, "best_lap_sec": 58.9, "penalties_sec": 5 }
  ],
  "player_telemetry": {
    "damage": {
      "front_wing_left": 85,
      "front_wing_right": 42,
      "rear_wing": 100,
      "power_unit": 92,
      "suspension": 100
    },
    "pit_stops_count": 1,
    "compounds_used": ["medium", "inter"],
    "had_crash": true,
    "neuvillette_penalties": 1
  }
}
```

### 4.3. Схема ВН-сценария (`game/data/dialogues/*.json`)
Поддерживаемые типы шагов (`type`):
- `bg`: смена фона (`bg_id`, переход).
- `portrait`: показать/сменить/убрать персонажа слева (`left`), справа (`right`) или в центре (`center`) с эмоцией (`neutral | happy | tense`).
- `say`: реплика с подстановками `{player_name}`, `{team_name}`, `{boss_name}`, `{teammate_name}` (= `lead_driver` команды: Юрио занимает кресло второго пилота), `{engineer_name}`, `{last_place}`, `{chocolate_debt}`; планируется `{season_rank}` для финала.
- `choice`: массив вариантов ответа с `set_flags` и переходом на `next_node`.
- `branch_by_team`: ветвление под выбранную команду (`cases` + `default`).
- `branch_by_place`: ветвление по итогам последней гонки: `podium` (P1–3) / `points` (P4–6) / `outside` (хвост P7–10; на решётке 10 машин).
- `branch_by_flag`: проверка сюжетного флага.
- `start_session`: передача управления в `practice` / `q1` / `q2` / `strategy` / `race`.
- `play_cutscene`: запуск 5-секундной 3D-катсцены или `.ogv`.
- `music` / `sfx`: управление звуковым фоном.

---

## 5. Гоночное ядро и модель F1

### 5.1. Параметрический генератор трасс (`TrackBuilder.gd`, `@tool`)
- На входе — замкнутый `Curve3D` (точки заданы в JSON трассы и редактируются визуально в инспекторе Godot).
- Скрипт с заданным шагом сэмплирования генерирует:
  1. Дорожное полотно (`ArrayMesh` с UV-развёрткой под разметку асфальта и полосу старта/финиша);
  2. Поребрики (красно-белые или в цветах нации на апексах);
  3. Боковые отбойники с `StaticBody3D` коллизиями;
  4. Параллельную ветку **пит-лейна** (въезд, зона пит-стопа с маркером, выезд);
  5. Невидимые `Area3D`-ворота секторов (исключают читерские срезки круга и считают сплиты) + зоны детекции/активации **DRS**;
  6. Процедурную расстановку декора (`grandstand`, деревья биома, арки) с безопасным отступом от трассы;
  7. Для кастомных 3D-миров (`game/assets/3d/worlds/<id>_{core,mid,detail}.glb`) — опциональный сплат-рельеф `MW_Terrain` с вершинными весами `COLOR_0` (`R=rock`, `G=detail`, `B=macro`), описанный в необязательном блоке `terrain` внутри `game/data/tracks/<id>.json`:
     ```json
     "terrain": {
       "base":   { "tex": "ground_liyue", "tint": "#F2CC8F", "uv": 0.045 },
       "rock":   { "tex": "rock_generic", "tint": "#F0C79A", "uv": 0.030 },
       "detail": { "tex": "dirt_dry",     "tint": "#C89B6A", "uv": 0.060 },
       "macro_variation": 0.18
     }
     ```
     Без блока `terrain` или без меша `MW_Terrain` используется прежний путь `MW_Grass`/`MW_Cliff` (`terrain_detail.gdshader`). При отсутствии текстур шейдер `terrain_splat.gdshader` плавно откатывается к плоским тонам `tint` (Graceful Fallback).

**Бюджеты окружения трасс (Tier A, целевой пресет `Medium`):**
- `core`: ≤ 60 000 треугольников (рельеф ≤ 45 000), `mid`: ≤ 40 000, `detail`: ≤ 25 000;
- процедурный горизонт (`HorizonMountains`): ≤ 8 000 треугольников, без теней;
- разброс `*_scatter.json`: ≤ 2 600 экземпляров (из них мелких ≤ 1 200);
- текстуры рельефа: 3 слоя × 1K (1024×1024) с VRAM-сжатием (`compress/mode=2`, mipmaps, `normal_map=1` для нормалей);
- прирост установщика: ≤ +25 МБ; время постройки трассы: ≤ +20 % к замеру «до»;
- FPS на `Medium` (1080p): ≥ 90 % от базового замера и ≥ 60 FPS.
- **Оптимизация под `gl_compatibility` (v1.3.0):** `terrain_splat.gdshader` ограничен до **≤ 6 `sampler2D`** (шероховатость передаётся скалярами); для `MW_Water` используется 1-сэмплеровый шейдер `water_surface.gdshader` (Френель к `sky_horizon` + 2 волны нормалей, статично на `low`). Контактные тени, объёмные лучи прожекторов, гоночные частицы (`RainSpray` / `Spark` / `TireSmoke`), цветокоррекция `color_grade` и `SpeedLinesOverlay` масштабируются пресетами `GraphicsSettings`.

### 5.2. Физика болида, шины и повреждения
- За один физический тик (`_physics_process`) болид вычисляет:
  - целевой вектор тяги и торможения (с учётом мощности команды, уровня апгрейда `speed`, активного `DRS` и `ERS`);
  - боковое трение (grip) = `базовый_прижим × коэффициент_шины × коэффициент_влажности_трассы × штраф_повреждений`;
  - клифф шин: при ресурсе `< 25%` коэффициент сцепления нелинейно падает и усиливается скольжение кормы;
  - при столкновении с барьером/машиной угол удара относительно носа болида определяет поражённый узел (Перед Л / Перед П / Зад / Шасси / СУ) с коротким кулдауном 0.5 сек, чтобы не нанести двойной урон за одно касание.

### 5.3. ИИ соперников (`AIDriver.gd`) и Драйватары (`DrivatarSystem.gd`)
- 9 ИИ-болидов двигаются по предрасчитанной кривой трассы с индивидуальным боковым смещением (`lane_offset`) для уворотов, обгонов, обороны и пит-стопов в 2-полосном пит-лейне.
- **Скорость по Backward Pass:** при загрузке трассы `TrackBuilder._build_ai_speed_profile()` строит массив `v_opt[0..255]` по реальной кривизне сплайна ($\sqrt{a_{\text{lat}} / \kappa}$) с 2 круговыми обратными проходами торможения (`A_BRAKE = 54.0`). Поперечная скорость перестроения ограничена (`max_lat_spd`), а `sync_transform_from_progress(delta)` сглаживает поворот корпуса через `slerp`.
- **Множители сложности:** `rookie: 0.90`, `racer: 1.02`, `tutututu: 1.055` (с `diff_corner_mult`: `0.88` / `0.98` / `1.035`).
- **Драйватары (`trc_drivatar_v1`):** `DrivatarSystem.gd` записывает лучший чистый круг игрока в `user://telemetry/<track_id>_<pilot>_<ms>ms.json` (200 точек) и подгружает `res://data/drivatars/<track_id>.json` (или лучший локальный круг) с мягким подмешиванием до системы объезда препятствий.
- **Пит-лейн без дедлоков:** финишировавшие машины отключают коллизию (`AICollider`), а очередь Fast Lane проверяет строго коридор `9.2..15.2`/`15.8` и игнорирует финишировавшего игрока, `yielding_pit_release` и стоящих ботов; во время `in_pit_stop` болид доводится до `PIT_BOX_X` (`19.2`).
- Питы ИИ планируются по стратегии старта (`soft`/`medium`/`hard`), деградации шин, критическим повреждениям крыльев и дождю.

### 5.4. Погода и сценарий шамачурлов
- `WeatherController.gd` управляет параметром `track_wetness` (`0.0` сухо → `1.0` ливень), интенсивностью частиц дождя, туманом и освещением.
- В начале каждого этапа на HUD выводится виджет прогноза. На **5-м этапе (Сумеру: Пустыня)** метеорадар показывает вероятность осадков `90%` и инженер выдаёт панические радиосообщения про шамачурлов, однако `is_fake_shamachurl = true` удерживает `track_wetness = 0.0` всю гонку.

---

## 6. Сборка и CI/CD (GitHub Actions → Windows `.exe` + NSIS)

Файл `.github/workflows/build-windows.yml`:
1. Запускается на `ubuntu-latest` (по push в `main` или ручному `workflow_dispatch`).
2. Скачивает и кэширует **Godot 4.8-stable Linux Headless** и соответствующие **Export Templates**.
3. Прогоняет импорт, загрузку проекта и `validate_project.gd`.
4. Выполняет экспорт пресета `"Windows Desktop"` (`opengl3_angle` / `export_angle=1` — **ANGLE / Direct3D 11** поверх `gl_compatibility`) в `build/windows/TeyvatRacingClub.exe` и упаковывает `TeyvatRacingClub-Windows-x64.zip` (с автоматическим подхватом `*.dll`, если они присутствуют).
5. Локально на macOS артефакт скачивается через `gh run download` и пакуется в LZMA-установщик `build/TeyvatRacingClub-Setup.exe` (`bash tools/installer/build_installer.sh --skip-export`).

---

## 7. Нефункциональные требования (NFR) и критерии качества

- **Производительность:** стабильные **60 FPS** в 1080p при 10 болидах на среднем ПК/ноутбуке (умеренное число полигонов трассы, инстансинг декора).
- **Устойчивость к отсутствию ассетов:** 0 фатальных ошибок при пустой папке `game/assets/`.
- **Сохранность «долга по шоколадкам»:** счётчик `chocolate_debt` сохраняется немедленно при нажатии кнопки переигровки и не откатывается при загрузке автосейва.
- **Тестируемость:** перед завершением каждой фазы выполняются headless-проверка Godot и валидатор JSON-схем (`teams`, `tracks`, `dialogues`).
