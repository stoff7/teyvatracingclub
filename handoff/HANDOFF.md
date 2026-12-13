# Handoff — Teyvat Racing Club

## Что это за проект
Подарок на Тайного Санту: сюжетная визуальная новелла + 3D F1-аркада по 9 нациям/командам Тейвата на **Godot 4.8 Standard (GDScript)** с целевой сборкой под Windows x86_64 через GitHub Actions.

## Текущее состояние (Фазы 1–4A полностью завершены)
- **Репозиторий:** git (`main`) с `.gitignore`, приватный GitHub-репозиторий `stoff7/teyvatracingclub`.
- **Документация:** [GDD.md](../docs/GDD.md), [ARCHITECTURE.md](../docs/ARCHITECTURE.md), [ASSETS_SPEC.md](../docs/ASSETS_SPEC.md), [ROADMAP.md](../docs/ROADMAP.md) (Фаза 4 разделена на 4A–4D), [AGENTS.md](../AGENTS.md).
- **Гоночное F1-ядро и 9 трасс (Фазы 1–2, 4A):** все 9 трасс (`mondstadt`, `liyue`, `inazuma`, `sumeru_forest`, `sumeru_desert`, `fontaine`, `natlan`, `nodkrai`, `snezhnaya`) в `game/data/tracks/`, биомы с процедурным декором в `TrackBuilder.gd`, туман/освещение/glow в `RaceScene.gd`, `default_laps` и выбор любой из 9 трасс в Быстром заезде (`TeamSelect.gd`), честные повороты/коллизии/обязательные пит-стопы `AIDriver.gd`, жёсткий пит-лимитер (`PitInGate` на `t=0.940`) и отзывчивое руление `F1CarController.gd`.
- **Сюжет ВН (Фаза 4B — сценарий вычищен, закоммичен в `c781773`):** полный сценарий кампании (Пролог + 9 этапов + 9 командных веток + 4 развилки + фейк-дождь шамачурлов + 4 финала + чек на шоколадки + `[МЕМ-СЛОТ #1..#10]`) в [STORY_OVERVIEW.md](../docs/story/STORY_OVERVIEW.md), [ACT_1_ROUNDS_1_3.md](../docs/story/ACT_1_ROUNDS_1_3.md), [ACT_2_ROUNDS_4_6.md](../docs/story/ACT_2_ROUNDS_4_6.md) и [ACT_3_ROUNDS_7_9_ENDINGS.md](../docs/story/ACT_3_ROUNDS_7_9_ENDINGS.md). Сюжетные дыры закрыты (см. [decisions.md](decisions.md) от 2026-12-13). Мем-слоты ещё заглушки; в JSON перенесены только `prologue`, `round_01_pre/post` (старая версия текстов).
- **Состав команды игрока:** Юрио сидит в кресле второго пилота; её напарник — `lead_driver` команды (`RaceScene._spawn_ai_grid`, `SeasonManager`, `{teammate_name}` в `VNScene`). `branch_by_place`: P1–3 / P4–6 / P7–10.
- **Незакоммичено:** код и данные Фазы 4A и редизайна `WeekendHub` (8 трасс, `StewardSystem.gd`, фоны, правки физики/ИИ, `ASSETS_SPEC.md`, `ROADMAP.md` и др.) лежат в рабочем дереве `main` с прошлых сессий — их нужно закоммитить отдельно.
- **ВН, меню и уик-энд (Фаза 3):** `GenshinTheme.gd`, `MainMenu.gd`, `TeamSelect.gd` (с выбором трассы для быстрого заезда), `VNScene.gd`, `WeekendHub.gd`, `SettingsModal.gd`, `SaveLoadModal.gd`, `SeasonManager.gd`.
- **План 3D-апгрейда (перенесён в Фазу 4D):** детализация болида, UV-текстур трассы/поребриков, 2-этажных боксов, скайлайна и `MultiMesh`-биомов зафиксирована в [ROADMAP.md](../docs/ROADMAP.md) и [open-issues.md](open-issues.md).
- **Готовые 6 базовых фонов (`game/assets/2d/backgrounds/`):** `menu_key_art.png`, `paddock_day.png`, `garage_pitwall.png`, `podium_ceremony.png`, `track_mondstadt.png`, `steward_office.png`.

## Проверено vs Не проверено
- **Проверено (2026-12-13, после правки состава команды):** `godot --headless --path game --quit` и `--script res://tests/validate_project.gd` → `ALL CHECKS PASSED.` (тесты не покрывают подстановку `{teammate_name}` и пороги `branch_by_place`). Ранее: `HOME=/tmp/godot_home godot --headless --path game --import --quit`, `--quit` и `--script res://tests/validate_project.gd` (`ALL CHECKS PASSED.`, включая валидацию всех 9 трасс, пит-лимитер на `PitInGate`, торможение ИИ в Фонтейне, `resolve_bot_overlaps` и обязательные пит-стопы ИИ).
- **Не проверено:** визуальный проезд в GUI на Mac (`godot --path game`) после правок физики/ИИ; сборка `.exe` под Windows в GitHub Actions.

## Следующие 1–5 шагов
1. Получить от пользователя локальные мемы и заполнить `[МЕМ-СЛОТ #1..#10]`; отдельно закоммитить накопленную работу Фазы 4A.
2. Добавить в `VNScene.gd` `branch_by_season_rank` и `{season_rank}`, затем конвертировать сценарий в `game/data/dialogues/*.json` + `memes.json` (включая перепись устаревших `prologue`/`round_01_*`) и проверить прохождение кампании (финал **Фазы 4B**).
3. Перейти к **4C** (5-сек 3D-катсцены + финальный экран «Чека FIA на шоколадки»), **4D** (2D/3D/аудио-ассеты и 3D-полигонизация), **5** (баланс + Windows-сборка).
4. Подробности и приоритеты: [open-issues.md](open-issues.md).

## Ссылки
- Открытые задачи: [open-issues.md](open-issues.md)
- Команды: [commands.md](commands.md)
- Решения: [decisions.md](decisions.md)
