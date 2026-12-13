# Handoff — Teyvat Racing Club

## Что это за проект
Подарок на Тайного Санту: сюжетная визуальная новелла + 3D F1-аркада по 9 нациям/командам Тейвата на **Godot 4.8 Standard (GDScript)** с целевой сборкой под Windows x86_64.

## Текущее состояние (2026-12-14)
- **Git-статус:** ветка `main`, `HEAD = f63506f`, локально на **2 коммита впереди `origin/main`** (`2d968bd` уже на GitHub; `2d2ab12` и `f63506f` ещё не запушены).
- **Документация:** [ROADMAP.md](../docs/ROADMAP.md), [ARCHITECTURE.md](../docs/ARCHITECTURE.md), [ASSETS_SPEC.md](../docs/ASSETS_SPEC.md), [GDD.md](../docs/GDD.md), [AGENTS.md](../AGENTS.md).
- **Готовые системы (Фазы 1–4D + багфиксы после плейтеста):**
  - **Гонки и ИИ:** 9 трасс, пит-лейн, DRS/ERS, шины с клиффом, стюард Нёвиллет (`StewardSystem.gd`), бесконечная практика, реальная симуляция Q1/Q2, сложность ИИ снижена на ~15% (`rookie 0.88 / racer 1.00 / tutututu 1.11`), финишировавшие боты едут круг остывания и отключают `AICollider` (`f63506f` — больше не встают стеной на черте).
  - **3D-мир и графика (`TrackMaterialLibrary.gd`, `TrackEnvironmentBuilder.gd`, `TrackBuilder.gd`, `F1CarVisual.gd`):** скульптурный болид, PBR-асфальт/гравий/отбойники, процедурные PBR-текстуры земли под 9 биомов (с магическими/лавовыми трещинами Натлана, сакурой Инадзумы, дюнами, сугробами), 101–250 скульптурных `MultiMesh`-деревьев на трассу, щиты торможения `150/100/50`, посты маршалов, трибуны с толпой, 360° горизонт гор, вода/лава, 3D-облака и полярное сияние; исправлен Z-fighting подиума (`RaceCutsceneDirector.gd`).
  - **Звук (`F1EngineAudio.gd`, `AudioManager.gd`):** многослойный звук мотора на CC0-семплах OpenGameArt (`domasx2`, сведены в `scipy` как `engine_idle/mid/high/loop.wav` + `engine_shift_up/down.wav`), шина `"Engine"` с динамическим Low-Pass фильтром и компрессором, прогрессивная 8-ступенчатая КПП; исправлен цикличный писк радио в `RaceScene.gd`.
  - **Онлайн-мультиплеер (до 6 игроков + ИИ-боты до 10 машин):** реализованы Python `aiohttp`-релей (`server/relay_server.py`, `server/requirements.txt`, `server/Dockerfile`, `render.yaml`) и клиентская часть в Godot (`NetworkManager.gd`, `RemoteCarProxy.gd`, `MultiplayerLobby.tscn/.gd`, кнопка в `MainMenu.gd`, режим в `RaceConfig.gd` и `RaceScene.gd` с изоляцией от карьеры и `chocolate_debt`).
  - **Windows-сборка:** добавлен пресет [export_presets.cfg](../game/export_presets.cfg), локально собраны [TeyvatRacingClub.exe](../build/windows/TeyvatRacingClub.exe) (`107 MB`) и [TeyvatRacingClub-Windows-x64.zip](../build/TeyvatRacingClub-Windows-x64.zip) (`43 MB`) на коммите `2d968bd` (требуют пересборки, чтобы включить `2d2ab12` и `f63506f`).

## Проверено vs Не проверено
- **Проверено (2026-12-14):**
  - `python3 server/test_relay.py` → 6 одновременных WebSocket-клиентов, лимит комнаты (7-й отклонён), настройки хоста, `ping/pong`, `start_race`, ретрансляция `state` / `bots_state` / `race_event`, миграция хоста при выходе, очистка комнат (`RELAY SERVER TESTS PASSED`).
  - `HOME=/tmp/godot_home godot --headless --path game --import --quit`, `--quit` и `validate_project.gd` → `ALL CHECKS PASSED.` (включая `NetworkManager`, `RemoteCarProxy`, `MultiplayerLobby.tscn`, спавн `RaceScene` в режимах Host/Guest на 10 машин, 9 трасс, физику, ИИ, 19 диалогов, сохранения).
  - На `2d968bd` также проверен экспорт `TeyvatRacingClub.exe` (`PE32+ x86-64`) и наличие всех 150 файлов внутри embedded PCK.
- **Не проверено:**
  - Живой GUI-плейтест 2–3 окон Godot против локального `relay_server.py` и задеплоенного Render.com `wss://teyvat-racing-club-relay.onrender.com` (Render-сервис ещё не задеплоен из GitHub).
  - Визуальный и аудио-плейтест обновлённых лесов, гор, звука мотора и круга остывания ботов в GUI на Mac или на реальной Windows; работа внешних 2D-портретов/логотипов/музыки.

## Следующие 1–5 шагов
1. **Деплой релея и живой тест мультиплеера:** задеплоить `render.yaml` на Render.com (или обновить `NetworkManager.DEFAULT_SERVER_URL` под выданный URL), проверить 2–3 окна `godot --path game` против локального и облачного релея.
2. **Кодовые хуки под ассеты:** вывести логотипы команд (`assets/2d/logos/<team_id>.png`) в `TeamSelect`, `WeekendHub` и `SeasonFinale`; подключить гоночную музыку (`race_01.ogg` / `race_02.ogg`) в `RaceScene.gd`.
3. **Контент и мемы:** вставить шутки в 10 `[МЕМ-СЛОТ #1..#10]` + `memes.json`; положить сгенерированные ассеты (8 фонов трасс, 23 портрета, 9 логотипов, 7 треков `.ogg`) по путям из [ASSETS_SPEC.md](../docs/ASSETS_SPEC.md).
4. **Финал Фазы 5:** пересобрать `TeyvatRacingClub.exe` / `.zip` с актуальными фиксами и мультиплеером, добавить `.github/workflows/build-windows.yml`, протестировать `.exe` на Windows-ПК и запушить/оформить Release.

## Ссылки
- План мультиплеера: [multiplayer-plan.md](multiplayer-plan.md)
- Открытые задачи: [open-issues.md](open-issues.md)
- Решения: [decisions.md](decisions.md)
- Команды: [commands.md](commands.md)
