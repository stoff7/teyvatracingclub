# Handoff — Teyvat Racing Club

## Что это за проект
Подарок на Тайного Санту: сюжетная визуальная новелла + 3D F1-аркада по 9 нациям/командам Тейвата на **Godot 4.8 Standard (GDScript)** с целевой сборкой под Windows x86_64.

## Текущее состояние (2026-12-14)
- **Git-статус:** ветка `main` обновлена (включает саундтрек/SFX, фикс дёрганья ботов, Казуал-режим Вариант A, полный редизайн UI в стиле Modern Anime Glass-Tech и пересобранный `build/`). Релей-сервер задеплоен на `https://teyvat-racing-club-relay.onrender.com`.
- **Документация:** [ROADMAP.md](../docs/ROADMAP.md), [ARCHITECTURE.md](../docs/ARCHITECTURE.md), [ASSETS_SPEC.md](../docs/ASSETS_SPEC.md), [GDD.md](../docs/GDD.md), [AGENTS.md](../AGENTS.md).
- **Готовые системы (Фазы 1–4D + мультиплеер + аудио):**
  - **Гонки и ИИ:** 9 трасс, пит-лейн, DRS/ERS, шины с клиффом, стюард Нёвиллет (`StewardSystem.gd`), бесконечная практика, реальная симуляция Q1/Q2, сложность ИИ снижена на ~15% (`rookie 0.88 / racer 1.00 / tutututu 1.11`), финишировавшие боты едут круг остывания и отключают `AICollider` (`f63506f` — больше не встают стеной на черте). Включена 3D `physics_interpolation=true`, шаг ИИ перенесён в `_physics_process`, сглажено продольное разведение ботов (`resolve_bot_overlaps`) и увеличен буфер `RemoteCarProxy` (`0.14s`) — устранено дёрганье ботов вперёд-назад на скорости.
  - **Казуал-режим (Вариант A):** добавлен в `GameState.assists["casual_mode"]`, `SaveManager`, `SettingsModal`, `MultiplayerLobby` и меню паузы `RaceScene`. Включает Авто DRS (+8.5% через `0.38s`) и Авто ERS (+4% скор. / +18% разгон на прямых, 60%→25%), сохраняя преимущество ручного Pro (+11% DRS и +6%/+28% ERS).
  - **UI и графика меню (Modern Anime Glass-Tech):** переработаны `GenshinTheme.gd`, [glass_blur.gdshader](../game/assets/shaders/glass_blur.gdshader), все экраны и гоночный HUD (`MainMenu`, `TeamSelect`, `MultiplayerLobby`, `WeekendHub`, `VNScene`, `SeasonFinale`, `SettingsModal`, `SaveLoadModal`, `TutorialModal`, `RaceScene`, `F1TimingTower`, `CarTelemetryWidget`, `MinimapWidget`). Добавлены 8 кириллических шрифтов Google Fonts (`Manrope`, `Exo 2`, `JetBrains Mono` в `game/assets/fonts/`) и 36 векторных SVG-иконок Lucide (`game/assets/2d/ui/icons/`).
  - **3D-мир и графика (`TrackMaterialLibrary.gd`, `TrackEnvironmentBuilder.gd`, `TrackBuilder.gd`, `F1CarVisual.gd`):** скульптурный болид, PBR-асфальт/гравий/отбойники, процедурные PBR-текстуры земли под 9 биомов, 101–250 скульптурных `MultiMesh`-деревьев на трассу, щиты торможения `150/100/50`, посты маршалов, трибуны с толпой, 360° горизонт гор, вода/лава, 3D-облака и полярное сияние; исправлен Z-fighting подиума (`RaceCutsceneDirector.gd`).
  - **Звук и саундтрек (`F1EngineAudio.gd`, `AudioManager.gd`):** 10 `.ogg`-треков (F1 Theme, Genshin OST, 3 евробита, подиум Бизе, джинглы **«ТУТУТУТУ»** и **«ТАМАМ»** при захвате лидерства / в ВН) + 33 `.wav`-SFX (3-слойный мотор с LPF и КПП, визг шин, поребрики, ветер, дождь, DRS/ERS, пит-лимитер, пневмогайковёрт/домкрат, обгон, молоток Нёвиллета, трибуны, UI/ВН-звуки). `AudioManager` поддерживает 8-канальный пул SFX, дакинг музыки под джинглы и динамические лупы.
  - **Онлайн-мультиплеер (до 6 игроков + ИИ-боты до 10 машин):** реализованы Python `aiohttp`-релей (`server/relay_server.py`, `server/requirements.txt`, `server/Dockerfile`, `render.yaml`) и клиентская часть в Godot (`NetworkManager.gd`, `RemoteCarProxy.gd`, `MultiplayerLobby.tscn/.gd`, кнопка в `MainMenu.gd`, режим в `RaceConfig.gd` и `RaceScene.gd` с изоляцией от карьеры и `chocolate_debt`). Релей задеплоен на Render (`wss://teyvat-racing-club-relay.onrender.com`, уже вшит в `NetworkManager.DEFAULT_SERVER_URL`).
  - **Windows-сборка:** добавлен пресет [export_presets.cfg](../game/export_presets.cfg), пересобраны [TeyvatRacingClub.exe](../build/windows/TeyvatRacingClub.exe) (`122M`) и [TeyvatRacingClub-Windows-x64.zip](../build/TeyvatRacingClub-Windows-x64.zip) (`57M`) с новым UI, Казуал-режимом, саундтреком, SFX и мультиплеером.

## Проверено vs Не проверено
- **Проверено (2026-12-14):**
  - **Живой Render-релей (`https://teyvat-racing-club-relay.onrender.com`):** `GET /health` → `200 {"status": "ok", ...}`, `wss://.../ws` → создание комнаты, вход 2-го клиента, `ping/pong`, ретрансляция `state`.
  - `python3 server/test_relay.py` → 6 одновременных WebSocket-клиентов, миграция хоста, очистка комнат (`RELAY SERVER TESTS PASSED`).
  - `HOME=/tmp/godot_home godot --headless --path game --import --quit`, `--quit` и `validate_project.gd` → `ALL CHECKS PASSED.` (включая 8 шрифтов, SVG-иконки Lucide, `glass_blur.gdshader`, физику Казуал-режима A, 10 `.ogg` саундтрека, 33 `.wav` SFX, `AudioManager`, мультиплеер, 9 трасс, физику, ИИ, 19 диалогов, сохранения).
  - Экспорт `TeyvatRacingClub.exe` (`122M`) и `TeyvatRacingClub-Windows-x64.zip` (`57M`).
- **Не проверено:**
  - Живой GUI-плейтест 2–3 окон Godot (или на реальной Windows) в заезде от старта до финиша через Render.
  - Визуальный и аудио-плейтест нового UI Glass-Tech, Казуал-режима, плавности движения ботов, саундтрека/SFX, лесов, гор и звука мотора в GUI на Mac или на реальной Windows; работа внешних 2D-портретов и логотипов.

## Следующие 1–5 шагов
1. **Живой GUI-тест нового UI, ботов, Казуал-режима и мультиплеера:** проверить плавность ботов, новый Glass-Tech UI/HUD, работу Казуал-режима и проехать 1 онлайн-заезд (создание комнаты → вход по коду → 5 огней → финиш).
2. **Редизайн экрана выбора команды (`TeamSelect.gd`) + вывод логотипов команд:** текущий `TeamSelect` пользователю пока не нравится — переделать экран выбора команды под логотипы всех 9 команд сразу после генерации `game/assets/2d/logos/<team_id>.png`, а также подключить логотипы в `WeekendHub.gd` и `SeasonFinale.gd`.
3. **Контент и мемы:** вставить шутки в 10 `[МЕМ-СЛОТ #1..#10]` + `memes.json`; положить сгенерированные ассеты (8 фонов трасс, 23 портрета, 9 логотипов) по путям из [ASSETS_SPEC.md](../docs/ASSETS_SPEC.md).
4. **Финал Фазы 5:** пересобрать `TeyvatRacingClub.exe` / `.zip` после добавления 2D-ассетов, добавить `.github/workflows/build-windows.yml`, протестировать `.exe` на Windows-ПК и оформить GitHub Release.

## Ссылки
- План мультиплеера: [multiplayer-plan.md](multiplayer-plan.md)
- Открытые задачи: [open-issues.md](open-issues.md)
- Решения: [decisions.md](decisions.md)
- Команды: [commands.md](commands.md)
