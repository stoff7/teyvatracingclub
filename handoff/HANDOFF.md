# Handoff — Teyvat Racing Club

## Что это за проект
Подарок на Тайного Санту: сюжетная визуальная новелла + 3D F1-аркада по 9 нациям/командам Тейвата на **Godot 4.8 Standard (GDScript)** с целевой сборкой под Windows x86_64 через GitHub Actions.

## Текущее состояние (Фазы 1–4C завершены, мемы в 4B позже)
- **Репозиторий:** git (`main`) с `.gitignore`, приватный GitHub-репозиторий `stoff7/teyvatracingclub`.
- **Документация:** [GDD.md](../docs/GDD.md), [ARCHITECTURE.md](../docs/ARCHITECTURE.md), [ASSETS_SPEC.md](../docs/ASSETS_SPEC.md) (включая §2.3 с планом 3D-апгрейда), [ROADMAP.md](../docs/ROADMAP.md), [AGENTS.md](../AGENTS.md).
- **Гоночное F1-ядро и 9 трасс (Фазы 1–2, 4A):** все 9 трасс (`mondstadt`..`snezhnaya`) в `game/data/tracks/`, биомы в `TrackBuilder.gd`, освещение/туман в `RaceScene.gd`, `default_laps` 10–14, выбор трассы в Быстром заезде (`TeamSelect.gd`), 2-полосный пит-лейн, `StewardSystem.gd`, честные повреждения/износ, заряд ERS, бесконечная практика со свободным перезапуском и симуляция ботов в квалификации (`SeasonManager.gd`, `AIDriver.gd`).
- **Сюжет ВН (Фаза 4B):** полный сценарий кампании из [docs/story/](../docs/story/STORY_OVERVIEW.md) перенесён в 19 JSON-файлов (`prologue.json` + `round_01_pre/post`..`round_09_pre/post` в `game/data/dialogues/`), добавлены `branch_by_season_rank`, `{season_rank}`, `branch_by_chocolate`, `jump`, `grant_upgrade` (`+1` к `ers_capacity`), роутинг этапов 1–9 в `RaceScene.gd` и `VNScene.gd`. Остались только временные маркеры `[МЕМ-СЛОТ #1..#10]` под локальные мемы.
- **3D-катсцены и Финал чемпионата (Фаза 4C):** `RaceCutsceneDirector.gd` (на базе `AnimationPlayer`: 5-сек пролёт по стартовой решётке с пропуском, живая орбита на пит-стопе, подиум Топ-3 с реальными ливреями команд и конфетти) и экран `SeasonFinale.tscn/.gd` (круговой 3D-подиум Топ-3 сезона, Личный зачёт P1–P10, Кубок конструкторов P1–P9 и копируемый **«Официальный Чек FIA на шоколадки»** с детализацией `chocolate_log` из `GameState`/`SaveManager`).
- **План 3D-апгрейда (Фаза 4D):** детализация болида (`f1_car.glb` + процедурный fallback), UV-текстур трассы/поребриков, 2-этажных боксов, скайлайна и `MultiMesh`-биомов зафиксирована в [ROADMAP.md](../docs/ROADMAP.md), [ASSETS_SPEC.md](../docs/ASSETS_SPEC.md) и [open-issues.md](open-issues.md).

## Проверено vs Не проверено
- **Проверено (2026-12-13):** `HOME=/tmp/godot_home godot --headless --path game --import --quit`, `--quit` и `--script res://tests/validate_project.gd` → `ALL CHECKS PASSED.` (включая все 9 трасс, физику/ИИ/стюарда, бесконечную практику, симулированную квалификацию, целостность переходов всех 19 JSON-диалогов, `RaceCutsceneDirector`, `SeasonFinale.tscn` и генерацию/сейв `chocolate_log` + «Чека FIA на шоколадки»).
- **Не проверено:** ручной прогон 3D-катсцен, финала и кампании в GUI на Mac (`godot --path game`) и сборка `.exe` под Windows в GitHub Actions.

## Следующие 1–5 шагов
1. Перейти к **Фазе 4D**: высокополигональный 3D-апгрейд (`F1CarVisual.gd` + `TrackBuilder.gd` — обтекаемый болид/Halo/диффузор/обода шин, UV-асфальт и 3D-поребрики, 2-этажные боксы, скайлайны и `MultiMesh`-трибуны/биомы) + подключение 2D/аудио-ассетов по мере их появления.
2. Когда пользователь пришлёт список локальных мемов — подставить их вместо `[МЕМ-СЛОТ #1..#10]` и в `game/data/memes.json`.
3. Выполнить **Фазу 5** (финальная полировка баланса + `export_presets.cfg` и Windows-билд в GitHub Actions).
4. Подробности и приоритеты: [open-issues.md](open-issues.md).

## Ссылки
- Открытые задачи: [open-issues.md](open-issues.md)
- Команды: [commands.md](commands.md)
- Решения: [decisions.md](decisions.md)
