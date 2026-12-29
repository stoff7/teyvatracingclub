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
*(В песочнице/скриптах указывать `HOME=/tmp/godot_home`.)*

- Обновить кэш `class_name` и `.import` (обязательно после добавления новых классов или ассетов):
  ```bash
  HOME=/tmp/godot_home godot --headless --path game --import
  ```
- Проверка загрузки проекта и Autoload без ошибок GDScript:
  ```bash
  HOME=/tmp/godot_home godot --headless --path game --quit
  ```
- Полный набор автотестов (`validate_project.gd`):
  ```bash
  HOME=/tmp/godot_home godot --headless --path game --script res://tests/validate_project.gd
  ```
- GPU-захват скриншотов и метрик по трассам (macOS):
  ```bash
  HOME=/tmp/godot_home godot --path game --script res://tests/capture_track_shots.gd -- sumeru_desert v122_polish
  ```
- Обновление 1K CC0 PBR-текстур с Poly Haven:
  ```bash
  python3 tools/assets/fetch_cc0_assets.py --size 1024 --skip-hdri
  ```

## Сборка и публикация релиза Windows x64 (`v1.4.0`)
Локальные шаблоны экспорта `4.8.stable` на macOS не установлены — `.exe` собирается в GitHub Actions (`build-windows.yml`), а NSIS-установщик пакуется локально:

1. Запушить `main` (автоматически запускает `build-windows.yml`, ~1.5 мин) и дождаться завершения:
   ```bash
   git push origin main
   RUN_ID=$(gh run list --limit 1 --workflow="build-windows.yml" --json databaseId --jq '.[0].databaseId')
   gh run watch "$RUN_ID" --exit-status
   ```
2. Скачать артефакт и собрать `TeyvatRacingClub-Setup.exe`:
   ```bash
   rm -rf /tmp/trc_win_dl build/windows && mkdir -p /tmp/trc_win_dl build/windows
   gh run download "$RUN_ID" -n TeyvatRacingClub-Windows-x64 -D /tmp/trc_win_dl
   mv /tmp/trc_win_dl/TeyvatRacingClub-Windows-x64.zip build/TeyvatRacingClub-Windows-x64.zip
   unzip -o build/TeyvatRacingClub-Windows-x64.zip -d build/windows/
   rm -rf /tmp/trc_win_dl
   bash tools/installer/build_installer.sh --skip-export
   ```
3. Обновить тег и перезалить файлы в GitHub Release:
   ```bash
   git tag -fa v1.3.0 -m "Teyvat Racing Club v1.3.0"
   git push --force origin v1.3.0
   gh release upload v1.3.0 build/TeyvatRacingClub-Setup.exe build/TeyvatRacingClub-Windows-x64.zip --clobber
   ```

## Телеметрия Драйватаров
- Сохраняемые чистые круги игрока: `user://telemetry/<track_id>_<pilot>_<ms>ms.json` (в игре есть кнопка **«Папка телеметрии»** в настройках).
- Встроенные эталоны для ботов: `game/data/drivatars/<track_id>.json`.

## Мультиплеер-релей (локально)
- Запустить локальный WebSocket-релей:
  ```bash
  python3 server/relay_server.py
  ```
- Автотест релея:
  ```bash
  python3 server/test_relay.py
  ```
