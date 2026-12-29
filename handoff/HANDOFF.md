# Handoff — Teyvat Racing Club

## Что это за проект
Подарок на Тайного Санту: сюжетная визуальная новелла + 3D F1-аркада по 9 нациям/командам Тейвата на **Godot 4.8 Standard (GDScript)**, десктопный рендер **`forward_plus`** (с fallback на `gl_compatibility` через `--rendering-driver opengl3`, на Windows поверх **ANGLE / Direct3D 11** `opengl3_angle`).

## Текущее состояние (2026-12-29)
- **Ветка и релиз:** `v1.4.0` (слияние `feat/forward-plus-graphics-upgrade` → `main`).
- **Незакоммиченные файлы:** только локальный отладочный ролик `Bug.mp4` (не коммитится).
- **Ссылки на релиз:** `site/index.html`, `site/app.js` и `tools/installer/installer.nsi` обновлены на **`v1.4.0`** / **`1.4.0.0`**.
- **Что добавлено в `v1.4.0`:**
  - **Forward+ графика (этапы 1 и 2):** `forward_plus` на десктопе, `AgX`, HDR `Glow`, `SSAO`/`SSIL`/`SSR` на `high`/`ultra`, каскады `PSSM 4 splits`, `ReflectionProbe`, процедурный шейдер асфальта (`road_surface.gdshader` с накаткой и лужами), `SkidmarkRibbon`, мигающий HDR `rain-light`, camera juice (динамический FOV и микротряска) и студийный свет в `TeamSelect`.
  - **Баланс ИИ:** отказ от +4% максималки у ИИ на Soft, калибровка `tutututu` под достижимый поул (рядом с «золотом» практики), зеркалирование апгрейдов `0.50` на `tutututu` (`0.40` / `0.25`) с явным ограничением `0..5`.
  - **Фиксы МП и пит-лейна:** `collisions_enabled = false` применяется ко всем ботам/стюардам/промоутнутым ботам и не затирается пустым `settings.mp_rules`; `R` в пит-коридоре возвращает внутри пит-лейна с лимитером, а во время пит-стопа заблокирован.
  - **Полная поддержка геймпада в меню:** `MenuControllerNav` (стек scope-ов, повтор левого стика, защита гонки и чтения ВН), `TRCTheme` focus-стили + hover SFX, привязки `LB`/`RB`, `A`/`B`, D-Pad, правый стик в шоуруме, управление пит-меню с D-Pad Up/Down и пропуск карточек обучения с геймпада.
- **Что вошло в `v1.3.0` (`364c826..a76fcc8`):**
  - **ANGLE (D3D11) на Windows (`2ccc9a4`):** `gl_compatibility/driver.windows="opengl3_angle"` + `application/export_angle=1` — обходит баг старого OpenGL 3.3 ICD на Intel(R) UHD Graphics (`BugReport.mp4` `00:08.333`).
  - **Пит-лейн без дедлока (`a76fcc8`):** финишировавший игрок больше не ставит ложный `on_pit_lane = true`; Fast Lane отделён от Working Lane (`9.2..15.2`/`15.8`), игнорирует `yielding_pit_release` и стоящих ботов; `in_pit_stop` плавно заводит машину на `PIT_BOX_X` (`19.2`).
  - **Визуал по пресетам `GraphicsSettings` (`25cb3d1`):** контактные тени под болидами (`F1CarVisual`), 8 аддитивных лучей прожекторов на ночных/сумеречных трассах, гоночные частицы (`RainSpray` / `Spark` / `TireSmoke`), цветокоррекция по биомам (`color_grade` во всех 9 JSON) и 2D-линии скорости `SpeedLinesOverlay`.
  - **Шейдер воды (`25cb3d1`):** `game/assets/shaders/water_surface.gdshader` (1 `sampler2D`, Френель к `sky_horizon`, 2 волны нормалей; на `low` волны статичны).
  - **ИИ и Драйватары (`25cb3d1`):** Backward Pass профиль `_ai_speed_profile[256]`, ограничение боковой скорости и `slerp`-поворота корпуса; чуть ослаблен `tutututu` (`1.055`, `diff_corner_mult = 1.035`); система `DrivatarSystem.gd` (`trc_drivatar_v1`, запись в `user://telemetry/`, кнопка «Папка телеметрии» в `SettingsModal.gd`).
  - **Прочие фиксы (`364c826`, `25cb3d1`):** `terrain_splat.gdshader` (`9 → 6` сэмплеров), прямоугольный слипстрим, CW-ориентация и тангенты `RoadMesh`, ночной свет и emissive DRS в пустыне Сумеру, убран скачок цвета/шероховатости асфальта после старта, исправлена посадка колёс (`col.position.y = 0.405`, ИИ `y = 0.025`).

## Проверено vs Не проверено
- **Проверено:**
  - Headless: `godot --headless --path game --quit` + `validate_project.gd` → **`ALL CHECKS PASSED.`** (включая `v121`, `v122`, `v123` тесты и Fast Lane queue).
  - GitHub Actions `Build Windows x64` (`52396075194`): `success` (`1m31s`, с валидацией и экспортом).
  - GPU-захват macOS (Apple M2): `sumeru_desert` (`114.9 FPS`, мягкие лучи прожекторов, DRS, асфальт) и `fontaine` (`115.1 FPS`, шейдер воды без ошибок).
  - GitHub Release `v1.3.0`: загружены `TeyvatRacingClub-Setup.exe` (`216.9 МБ`) и `TeyvatRacingClub-Windows-x64.zip` (`269 МБ`).
- **Не проверено:**
  - Живой запуск `v1.3.0` на Windows с **Intel(R) UHD Graphics** (проверка, что `opengl3_angle` убрал мерцание на пит-лейне).
  - Полный 12-круговой заезд с питами на последних кругах и ощущением нового темпа `tutututu`.
  - Визуальный осмотр поверхности `MW_Water` с берега `liyue` / `fontaine` (в ракурсе `capture_track_shots.gd` на `fontaine` канал был вне кадра).

## Следующие шаги
1. Проверить `v1.3.0` на Windows (Intel UHD Graphics): убедиться по `godot_engine.log`, что активен ANGLE/D3D11 и мерцание ушло.
2. Прогнать полный 12-круговой заезд (проверка очереди на пит-лейне, темпа `tutututu`, посадки болида в Снежной).
3. По желанию: накатать чистые круги, забрать JSON из `user://telemetry/` и положить в `game/data/drivatars/<track_id>.json`.
4. При необходимости: оптимизация E8 (кэш `TrackMaterialLibrary.gd`) и удаление локального `Bug.mp4`.

## Навигация
- Открытые задачи: [open-issues.md](open-issues.md)
- Решения (ADR): [decisions.md](decisions.md)
- Ловушки и уроки: [lessons.md](lessons.md)
- Команды и релиз-пайплайн: [commands.md](commands.md)
- Архив прежнего входа: [HANDOFF_2026-12-27_v1.2.0.md](archive/HANDOFF_2026-12-27_v1.2.0.md)
- Документация: [ARCHITECTURE.md](../docs/ARCHITECTURE.md), [UI_DESIGN_SYSTEM.md](../docs/UI_DESIGN_SYSTEM.md), [IMPROVEMENT_PLAN.md](../docs/IMPROVEMENT_PLAN.md), [AGENTS.md](../AGENTS.md)
