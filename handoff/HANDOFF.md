# Handoff — Teyvat Racing Club

## Что это за проект
Подарок на Тайного Санту: сюжетная визуальная новелла + 3D F1-аркада по 9 нациям/командам Тейвата на **Godot 4.8 Standard (GDScript)** с целевой сборкой под Windows x86_64 через GitHub Actions.

## Текущее состояние (Фазы 1–4B завершены, мемы в 4B позже)
- **Репозиторий:** git (`main`) с `.gitignore`, приватный GitHub-репозиторий `stoff7/teyvatracingclub`.
- **Документация:** [GDD.md](../docs/GDD.md), [ARCHITECTURE.md](../docs/ARCHITECTURE.md), [ASSETS_SPEC.md](../docs/ASSETS_SPEC.md) (включая §2.3 с планом 3D-апгрейда), [ROADMAP.md](../docs/ROADMAP.md) (Фаза 4 разделена на 4A–4D), [AGENTS.md](../AGENTS.md).
- **Гоночное F1-ядро и 9 трасс (Фазы 1–2, 4A):** все 9 трасс (`mondstadt`..`snezhnaya`) в `game/data/tracks/`, биомы с процедурным декором в `TrackBuilder.gd`, туман/освещение/glow в `RaceScene.gd`, `default_laps` 10–14, выбор трассы в Быстром заезде (`TeamSelect.gd`), 2-полосный пит-лейн, `StewardSystem.gd`, честные повреждения/износ, заряд ERS, бесконечная практика со свободным перезапуском и реальная симуляция круга каждого бота в квалификации (`SeasonManager.gd`, `AIDriver.gd`).
- **Сюжет ВН (Фаза 4B — конвертация в JSON выполнена):** полный сценарий кампании из [docs/story/](../docs/story/STORY_OVERVIEW.md) перенесён в **19 JSON-файлов** (`prologue.json` + `round_01_pre/post`..`round_09_pre/post` в `game/data/dialogues/`). В `VNScene.gd`, `SeasonManager.gd` и `RaceScene.gd` добавлены `branch_by_season_rank`, `{season_rank}`, `branch_by_chocolate`, `jump`, `grant_upgrade` (`+1` к `ers_capacity` при `risky_upgrade`), роутинг всех 9 этапов `pre`/`post`. Остались только временные маркеры `[МЕМ-СЛОТ #1..#10]` для подстановки локальных шуток друга позже.
- **Состав команды игрока:** Юрио сидит в кресле второго пилота; её напарник — `lead_driver` команды (`RaceScene._spawn_ai_grid`, `SeasonManager`, `{teammate_name}` в `VNScene`). `branch_by_place`: P1–3 / P4–6 / P7–10.
- **План 3D-апгрейда (Фаза 4D):** детализация болида (`f1_car.glb` + процедурный fallback), UV-текстур трассы/поребриков, 2-этажных боксов, скайлайна и `MultiMesh`-биомов зафиксирована в [ROADMAP.md](../docs/ROADMAP.md), [ASSETS_SPEC.md](../docs/ASSETS_SPEC.md) и [open-issues.md](open-issues.md).
- **Готовые 6 базовых фонов (`game/assets/2d/backgrounds/`):** `menu_key_art.png`, `paddock_day.png`, `garage_pitwall.png`, `podium_ceremony.png`, `track_mondstadt.png`, `steward_office.png`.

## Проверено vs Не проверено
- **Проверено (2026-12-13):** `HOME=/tmp/godot_home godot --headless --path game --import --quit`, `--quit` и `--script res://tests/validate_project.gd` → `ALL CHECKS PASSED.` (включая все 9 трасс, физику/ИИ/стюарда, бесконечную практику, симулированную квалификацию и проверку парсинга + целостности переходов всех 19 JSON-диалогов и новых ВН-шагов).
- **Не проверено:** ручной прогон кампании в GUI на Mac (`godot --path game`) и сборка `.exe` под Windows в GitHub Actions.

## Следующие 1–5 шагов
1. Перейти к **Фазе 4C**: 5-секундные 3D-катсцены на `AnimationPlayer` (решётка, пит-стоп, подиум топ-3) и финальный экран чемпионата `SeasonFinale` с таблицами и печатаемым **«Чеком FIA на шоколадки»** (`open_season_finale`).
2. Когда пользователь пришлёт список локальных мемов — подставить их вместо `[МЕМ-СЛОТ #1..#10]` и в `game/data/memes.json`.
3. Выполнить **Фазу 4D** (интеграция 2D/аудио-ассетов + высокополигональный 3D-апгрейд болида, трасс, боксов и биомов).
4. Выполнить **Фазу 5** (финальная полировка баланса + `export_presets.cfg` и Windows-билд в GitHub Actions).
5. Подробности и приоритеты: [open-issues.md](open-issues.md).

## Ссылки
- Открытые задачи: [open-issues.md](open-issues.md)
- Команды: [commands.md](commands.md)
- Решения: [decisions.md](decisions.md)
