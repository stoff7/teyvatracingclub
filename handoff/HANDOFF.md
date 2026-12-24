# Handoff — Teyvat Racing Club

## Что это за проект
Подарок на Тайного Санту: сюжетная визуальная новелла + 3D F1-аркада по 9 нациям/командам Тейвата на **Godot 4.8 Standard (GDScript)** с целевой сборкой под Windows x86_64.

## Текущее состояние (2026-12-24)
- **Git-статус:** ветка `main` совпадает с локальным tracking ref `origin/main` на коммите `a70e631` (`feat(ui,audio,physics): Glass-Tech UI redesign, Casual Mode A, soundtrack/SFX, and bot jitter fix`, без `fetch` с сервера), один worktree `/Users/staslisicin/Projects/teyvatracingclub`. В рабочем дереве есть **незакоммиченные изменения поверх `a70e631`**:
  - 15 изменённых файлов (`+868/-193`): логотипы команд (`GenshinTheme.gd`, `WeekendHub.gd`, `SeasonFinale.gd`, `MultiplayerLobby.gd`), 3D-барабан болидов (`TeamSelect.gd`), фоллбэк портретов (`VNScene.gd`), прочность оси/днища + полный ремонт (`DamageSystem.gd`, `RaceScene.gd`, `AIDriver.gd`, `CarTelemetryWidget.gd`), автотесты (`validate_project.gd`), `docs/` и `handoff/`;
  - неотслеживаемые: `game/assets/2d/logos/` (9 логотипов), `game/assets/2d/backgrounds/track_*.png` + `.import` (8 новых фонов трасс; всего 9 трасс + 5 общих), `game/assets/2d/portraits/` (35 портретов 23 персонажей) и 6 файлов промптов `docs/*_PROMPTS.md`.
- **Документация:** [ROADMAP.md](../docs/ROADMAP.md), [ARCHITECTURE.md](../docs/ARCHITECTURE.md), [ASSETS_SPEC.md](../docs/ASSETS_SPEC.md), [GDD.md](../docs/GDD.md), [AGENTS.md](../AGENTS.md).
- **Готовые системы (Фазы 1–4D + мультиплеер + аудио):**
  - **Гонки и ИИ:** 9 трасс, пит-лейн, DRS/ERS, шины с клиффом, стюард Нёвиллет (`StewardSystem.gd`), бесконечная практика, реальная симуляция Q1/Q2, сложность ИИ снижена на ~15% (`rookie 0.88 / racer 1.00 / tutututu 1.11`), финишировавшие боты едут круг остывания и отключают `AICollider` (`f63506f`). Включена 3D `physics_interpolation=true`, шаг ИИ перенесён в `_physics_process`, сглажено продольное разведение ботов (`resolve_bot_overlaps`) и увеличен буфер `RemoteCarProxy` (`0.14s`). Повышена прочность оси/днища (`suspension ×0.42`, порог скользящих ударов `12.5 м/с`) и мотора (`power_unit ×0.48`), а пит-стоп выполняет **полный ремонт всех 5 узлов** (`DamageSystem.repair_all()`, автоактивация, `+3с`).
  - **Казуал-режим (Вариант A):** добавлен в `GameState.assists["casual_mode"]`, `SaveManager`, `SettingsModal`, `MultiplayerLobby` и меню паузы `RaceScene`. Включает Авто DRS (+8.5% через `0.38s`) и Авто ERS (+4% скор. / +18% разгон на прямых, 60%→25%), сохраняя преимущество ручного Pro (+11% DRS и +6%/+28% ERS).
  - **UI и 2D-графика (`Modern Anime Glass-Tech`):** переработаны `GenshinTheme.gd`, [glass_blur.gdshader](../game/assets/shaders/glass_blur.gdshader), все экраны и гоночный HUD (`MainMenu`, 3D-барабан болидов на фоне домашних регионов + док 9 эмблем и досье в `TeamSelect`, `MultiplayerLobby`, `WeekendHub`, `VNScene` с фоллбэком эмоций, `SeasonFinale`, `SettingsModal`, `SaveLoadModal`, `TutorialModal`, `RaceScene`, `F1TimingTower`, `CarTelemetryWidget`, `MinimapWidget`). Добавлены 8 кириллических шрифтов Google Fonts (`game/assets/fonts/`), 36 SVG-иконок Lucide (`game/assets/2d/ui/icons/`), 9 эмблем команд `512×512` (`game/assets/2d/logos/`), **35 портретов для всех 23 героев ВН** (`game/assets/2d/portraits/`) и **все 9 фонов трасс** + 5 общих фонов (`game/assets/2d/backgrounds/`).
  - **3D-мир и графика (`TrackMaterialLibrary.gd`, `TrackEnvironmentBuilder.gd`, `TrackBuilder.gd`, `F1CarVisual.gd`):** скульптурный болид, PBR-асфальт/гравий/отбойники, процедурные PBR-текстуры земли под 9 биомов, 101–250 скульптурных `MultiMesh`-деревьев на трассу, щиты торможения `150/100/50`, посты маршалов, трибуны с толпой, 360° горизонт гор, вода/лава, 3D-облака и полярное сияние; исправлен Z-fighting подиума (`RaceCutsceneDirector.gd`).
  - **Звук и саундтрек (`F1EngineAudio.gd`, `AudioManager.gd`):** 10 `.ogg`-треков (F1 Theme, Genshin OST, 3 евробита, подиум Бизе, джинглы **«ТУТУТУТУ»** и **«ТАМАМ»** при захвате лидерства / в ВН) + 33 `.wav`-SFX (3-слойный мотор с LPF и КПП, визг шин, поребрики, ветер, дождь, DRS/ERS, пит-лимитер, пневмогайковёрт/домкрат, обгон, молоток Нёвиллета, трибуны, UI/ВН-звуки). `AudioManager` поддерживает 8-канальный пул SFX, дакинг музыки под джинглы и динамические лупы.
  - **Онлайн-мультиплеер (до 6 игроков + ИИ-боты до 10 машин):** реализованы Python `aiohttp`-релей (`server/relay_server.py`, `server/requirements.txt`, `server/Dockerfile`, `render.yaml`) и клиентская часть в Godot (`NetworkManager.gd`, `RemoteCarProxy.gd`, `MultiplayerLobby.tscn/.gd`, кнопка в `MainMenu.gd`, режим в `RaceConfig.gd` и `RaceScene.gd` с изоляцией от карьеры и `chocolate_debt`). Релей задеплоен на Render (`wss://teyvat-racing-club-relay.onrender.com`, уже вшит в `NetworkManager.DEFAULT_SERVER_URL`).
  - **Windows-сборка:** добавлен пресет [export_presets.cfg](../game/export_presets.cfg), локально пересобраны [TeyvatRacingClub.exe](../build/windows/TeyvatRacingClub.exe) (`155M`) и [TeyvatRacingClub-Windows-x64.zip](../build/TeyvatRacingClub-Windows-x64.zip) (`90M`) со всеми 2D-ассетами, 3D-барабаном `TeamSelect`, прочностью оси/днища, полным ремонтом в боксах, Glass-Tech UI, Казуал-режимом, саундтреком, SFX и мультиплеером (папка `build/` не отслеживается git).

## Проверено vs Не проверено
- **Проверено (2026-12-14):**
  - **Живой Render-релей (`https://teyvat-racing-club-relay.onrender.com`):** `GET /health` → `200 {"status": "ok", ...}`, `wss://.../ws` → создание комнаты, вход 2-го клиента, `ping/pong`, ретрансляция `state`.
  - `python3 server/test_relay.py` → 6 одновременных WebSocket-клиентов, миграция хоста, очистка комнат (`RELAY SERVER TESTS PASSED`).
  - `HOME=/tmp/godot_home godot --headless --path game --import --quit`, `--quit` и `validate_project.gd` → `ALL CHECKS PASSED.` (включая 8 шрифтов, SVG-иконки Lucide, 9 логотипов, 9 фонов трасс, 35 портретов 23 персонажей, 3D-барабан `TeamSelect`, прочность оси/днища + `repair_all`, физику Казуал-режима A, 10 `.ogg` саундтрека, 33 `.wav` SFX, `AudioManager`, мультиплеер, 9 трасс, ИИ, 19 диалогов, сохранения).
  - Экспорт `TeyvatRacingClub.exe` (`155M`) и `TeyvatRacingClub-Windows-x64.zip` (`90M`).
- **Не проверено:**
  - Живой GUI-плейтест 2–3 окон Godot (или на реальной Windows) в заезде от старта до финиша через Render.
  - Визуальный и аудио-плейтест 3D-барабана команд, всех 35 портретов и 9 фонов в ВН, полного ремонта в боксах, Казуал-режима, саундтрека/SFX и FPS на реальном GPU/Windows.

## Следующие 1–4 шагов
1. **Проверить в GUI и закоммитить:** осмотреть 3D-барабан `TeamSelect`, портреты/фоны в ВН, прочность оси/днища и полный ремонт в боксах (`godot --path game`), затем закоммитить и запушить текущую пачку изменений поверх `a70e631`.
2. **Контент и мемы:** вставить локальные шутки в 10 `[МЕМ-СЛОТ #1..#10]` и `game/data/memes.json`.
3. **Плейтест на Windows и CI:** пройти живой тест `.exe` на Windows (вкл. онлайн-заезд через Render) и добавить `.github/workflows/build-windows.yml`.
4. **Релиз:** оформить финальный GitHub Release с актуальным `TeyvatRacingClub-Windows-x64.zip`.

## Ссылки
- План мультиплеера: [multiplayer-plan.md](multiplayer-plan.md)
- Открытые задачи: [open-issues.md](open-issues.md)
- Решения: [decisions.md](decisions.md)
- Команды: [commands.md](commands.md)
