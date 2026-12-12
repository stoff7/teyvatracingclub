# Команды проекта — Teyvat Racing Club

## Запуск игры и редактора на macOS
- Запустить игру сразу с главного меню:
  ```bash
  godot --path game
  ```
- Открыть проект в редакторе Godot 4.8:
  ```bash
  godot -e --path game
  ```

## Проверки и тесты (Headless)
- Первичный импорт / обновление кэша `class_name` после добавления новых классов:
  ```bash
  godot --headless --path game --import --quit
  ```
- Проверка загрузки проекта и Autoload без ошибок GDScript:
  ```bash
  godot --headless --path game --quit
  ```
- Запуск автотестов данных, контрактов, `DamageSystem`, `TrackBuilder` и сцен:
  ```bash
  godot --headless --path game --script res://tests/validate_project.gd
  ```
