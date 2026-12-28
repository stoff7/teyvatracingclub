# Ловушки и уроки (Lessons Learned) — Teyvat Racing Club

## Рендер и Windows (`gl_compatibility`)
- **Мерцание / пропадание 3D на 1 кадр на Intel UHD Graphics:**
  - *Симптом:* в `BugReport.mp4` (`00:08.333`) на пит-лейне на 1 кадр исчезают все непрозрачные 3D-меши (остаются небо, молнии, 3D-надпись и один квадрат). В логе `OpenGL API 3.3.0 - Build 27.20.100.9664`.
  - *Причина:* баг старого драйвера Intel OpenGL 3.3 ICD при обновлении шейдеров/пайплайнов.
  - *Решение:* в `game/project.godot` задать `gl_compatibility/driver.windows="opengl3_angle"` и в `game/export_presets.cfg` поставить `application/export_angle=1` (рендер работает через Direct3D 11). Дополнительно держать кастомные spatial-шейдеры в пределах `<= 6` `sampler2D`.
- **Тёмный асфальт и правые поребрики в Godot 4:**
  - *Симптом:* асфальт и правые поребрики выглядят почти чёрными при направленном свете.
  - *Причина:* квады в `SurfaceTool` были закручены против часовой стрелки (CCW), а Godot 4 считает лицевой гранью **CW**; при `CULL_DISABLED` нормаль инвертировалась вниз, плюс не хватало `generate_tangents()` для normal map.
  - *Решение:* автоориентация квадов по `(p2 - p0).cross(p1 - p0).dot(norm) >= 0.0` и вызов `generate_tangents()`.
- **Скачок цвета/шероховатости асфальта на 1-м кадре после старта:**
  - *Симптом:* после гаснущих стартовых огней асфальт резко меняет тон.
  - *Причина:* `set_wetness_visual(0.0)` сбрасывал материал на базовый `_base_asphalt_color` и `roughness = 0.85`, затирая сухие PBR-значения (`lerp(Color.WHITE, 0.55)` и `roughness = 1.0`).
  - *Решение:* сохранять точные стартовые `_dry_road_color`, `_dry_pit_color`, `_dry_road_roughness`, `_dry_pit_roughness` и интерполировать только от них.

## Физика, трасса и ИИ
- **Болид визуально «утоплен» в асфальт:**
  - *Причина:* `BoxShape3D` высотой `0.85` имел `col.position.y = 0.50`, поэтому низ коллайдера был на `+0.075`, и на земле `y = 0.0` корпус проседал до `y = -0.075` (на `9.5 см` ниже `RoadMesh` на `y = 0.02`).
  - *Решение:* `col.position.y = 0.405` в `F1CarController.gd`, `target_pos.y = 0.025` в `AIDriver.gd`, `ContactShadow.position.y = 0.030` в `F1CarVisual.gd`.
- **Дедлок очереди на пит-лейне после финиша игрока:**
  - *Причина:* `RaceScene.gd` передавал `"on_pit_lane": ... or _race_finished`, и финишировавший игрок с `lane_offset ≈ 0` блокировал Fast Lane ботов; плюс проверки Fast Lane смотрели `lane_offset < 16.5` без нижней границы и не игнорировали `yielding_pit_release`.
  - *Решение:* явный флаг `"finished": _race_finished`, `"on_pit_lane": (not _race_finished) and _track.is_on_pit_lane(...)`, строгий коридор Fast Lane (`9.2..15.2`/`15.8`) и подтягивание машин в `in_pit_stop` к `PIT_BOX_X` (`19.2`).
- **Ложный слипстрим от машин в боксах:**
  - *Причина:* `TrackBuilder.is_on_pit_lane()` проверяет только `lat > 9.2` без верхней границы, а старая проверка слипстрима была сферической.
  - *Решение:* прямоугольный след `RaceScene.is_in_slipstream_wake()` позади соперника + ограничение пит-коридора `lat > 9.2 and lat < 42.0`.

## Godot Headless и тесты
- **Новые `class_name` не видны в `--script`:** после добавления нового `.gd` с `class_name` сначала прогнать `HOME=/tmp/godot_home godot --headless --path game --import`, иначе `validate_project.gd` упадёт с `Identifier "..." not declared`.
- **Явная типизация с `floor()`:** в GDScript 4.8 выражения вроде `var frac := fidx - floor(fidx)` дают ошибку вывода типа — писать `var frac: float = fidx - floor(fidx)`.
- **Пропы в `BiomeScenery`:** тест зазоров в `validate_project.gd` проверяет позицию каждого `Node3D` внутри `BiomeScenery`; навесные элементы (арки, конусы света прожекторов) должны иметь `set_meta("overhead_arch", true)`.
- **Сборка Windows с macOS:** локально шаблонов экспорта `4.8.stable` нет — экспортировать через GitHub Actions (`build-windows.yml`), скачивать `.zip` через `gh run download` и упаковывать NSIS-установщик локально (`--skip-export`).
