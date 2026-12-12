# Handoff — Teyvat Racing Club

## Что это за проект
Подарок на Тайного Санту: сюжетная визуальная новелла + 3D F1-аркада по 9 нациям/командам Тейвата на **Godot 4.8 Standard (GDScript)** с целевой сборкой под Windows x86_64 через GitHub Actions.

## Текущее состояние (Фазы 1–3 завершены)
- **Репозиторий:** инициализирован git (`main`), настроен `.gitignore` (без `game/.godot/`), закоммичен и запушен в приватный GitHub-репозиторий.
- **Документация:** [GDD.md](../docs/GDD.md), [ARCHITECTURE.md](../docs/ARCHITECTURE.md), [ASSETS_SPEC.md](../docs/ASSETS_SPEC.md), [ROADMAP.md](../docs/ROADMAP.md), [AGENTS.md](../AGENTS.md).
- **Гоночное F1-ядро (Фазы 1–2):** `TrackBuilder.gd` (Мондштадт 2092.9 м + 3D пит-лейн с 9 боксами команд), `F1CarController.gd`, `DamageSystem.gd` (5 узлов), `TireSystem.gd` (4 состава + клифф), `WeatherController.gd` (дождь + шамачурлы), `AIDriver.gd` (9 ботов с 200–250 мс реакцией и стратегиями), гоночный HUD (`CarTelemetryWidget`, `MinimapWidget` справа сверху, `F1TimingTower` слева, компактная линия скорости внизу по центру).
- **ВН, меню и уик-энд (Фаза 3):** `GenshinTheme.gd`, обновлённые `MainMenu.gd` (открытый арт справа), `TeamSelect.gd`, `VNScene.gd` (верхние полупрозрачные кнопки + 3 JSON-диалога), `WeekendHub.gd`, `SettingsModal.gd` (`user://settings.json`), `SaveLoadModal.gd` (4 слота), откалиброванная квала (`SeasonManager.get_reference_lap_sec()`).
- **Готовые фоны (`game/assets/2d/backgrounds/`):** `menu_key_art.png`, `paddock_day.png`, `garage_pitwall.png`.

## Проверено vs Не проверено
- **Проверено:** `HOME=/tmp/godot_home godot --headless --path game --import --quit`, `--quit` и `--script res://tests/validate_project.gd` (`ALL CHECKS PASSED.`, включая реалистичный разброс квалы `< 3.5с`, 3 фоновых PNG, 3 диалога, `VNScene`, `WeekendHub`, `SettingsModal`, `SaveLoadModal`, `SaveManager`).
- **Не проверено:** обновлённые `MainMenu`, `VNScene` и баланс квалы в GUI на Mac; сборка `.exe` под Windows в GitHub Actions.

## Следующие 1–5 шагов
1. Переделать UX/UI `WeekendHub.gd` (сделать предгоночный экран проще и интуитивнее).
2. После сброса квоты догенерировать `podium_ceremony.png`, `track_mondstadt.png`, `steward_office.png`.
3. Перейти к **Фазе 4** (8 остальных трасс, полный сюжет на 9 этапов, 3D-катсцены, локальные мемы).
4. Подробности и приоритеты: [open-issues.md](open-issues.md).

## Ссылки
- Открытые задачи: [open-issues.md](open-issues.md)
- Команды: [commands.md](commands.md)
- Решения: [decisions.md](decisions.md)
