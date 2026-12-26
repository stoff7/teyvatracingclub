# Handoff — Teyvat Racing Club

## Что это за проект
Подарок на Тайного Санту: сюжетная визуальная новелла + 3D F1-аркада по 9 нациям/командам Тейвата на **Godot 4.8 Standard (GDScript)** с целевой сборкой под Windows x86_64.

## Текущее состояние (2026-12-26)
- **Git-статус:** базовый коммит `2addc22` (`main`); сверху в рабочем дереве все изменения спринта E1–E5, E7, логирования, шоурума, баланса R&D, симулятора сюжета, обновлённой физики/ИИ, режима наблюдения, МП-чата/пранка, озвучки радио, SFX, UI-редизайна `S0–S5`, Blender 3D-ассетов, фиксов по Windows-логам и `.github/workflows/build-windows.yml`.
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
- **Windows-сборка (2026-12-26 23:17):**
  - Свежий релизный экспорт с `GL Compatibility`, UI-редизайном `S0–S5`, Blender 3D-ассетами, Soft в квалификации и ребалансом ИИ:
    - Установщик (NSIS MUI2, LZMA): `build/TeyvatRacingClub-Setup.exe` (**`95M`**, `99 603 705` байт, SHA-256 `068a0243930388101162a80fd1296cf5cccba160699f064d91c6aca3c1c4d26c`) — установка без прав администратора в `%LOCALAPPDATA%\Teyvat Racing Club`, ярлыки на рабочем столе и в «Пуск», деинсталлятор сохраняет `%APPDATA%\Godot\app_userdata\Teyvat Racing Club`.
    - Портативный архив: `build/TeyvatRacingClub-Windows-x64.zip` (**`104M`**, `unzip -t` OK).
    - Исполняемый файл: `build/windows/TeyvatRacingClub.exe` (**`170M`**, PE32+ x86-64).
  - Пайплайн пересборки: `tools/installer/generate_installer_art.py`, `tools/installer/installer.nsi`, `tools/installer/build_installer.sh`.

## Проверено vs Не проверено
- **Проверено (2026-12-26):**
  - `HOME=/tmp/godot_home godot --headless --path game --quit` (exit `0`).
  - `HOME=/tmp/godot_home godot --headless --path game --script res://tests/validate_project.gd` → **`ALL CHECKS PASSED.`** (включая новые проверки GL Compatibility / без FSR / Soft в Q1–Q2 / разброс Q1 `1.09s` / Кинич `tutututu` < DRS+ERS игрока).
  - Двухпроходная нормализация всех 60 `.ogg` радио-клипов (`ffmpeg -af volumedetect`).
  - Экспорт `TeyvatRacingClub.exe` (PE32+), `unzip -t TeyvatRacingClub-Windows-x64.zip` OK, компиляция `TeyvatRacingClub-Setup.exe` (NSIS 3.13, PE32 Nullsoft Installer).
- **Не проверено:**
  - Запуск установщика и игры на реальной Windows с Intel UHD Graphics (проверить отсутствие TDR-вылетов на `GL Compatibility`, ярлыки/удаление и SmartScreen), живой баланс ИИ на 12 кругах, живой онлайн-плейтест 2–3 окон.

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