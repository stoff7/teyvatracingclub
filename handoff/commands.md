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
*(В песочнице/автоматических скриптах удобно указывать `HOME=/tmp/godot_home`, чтобы Godot не упирался в домашние конфиги).*

- Первичный импорт / обновление кэша `class_name` и `.import` после добавления ассетов или классов:
  ```bash
  HOME=/tmp/godot_home godot --headless --path game --import --quit
  ```
- Проверка загрузки проекта и Autoload без ошибок GDScript:
  ```bash
  HOME=/tmp/godot_home godot --headless --path game --quit
  ```
- Запуск полного набора автотестов (JSON, 9 трасс, бюджеты Tier A, физика, ИИ, стюард, аудио мотора, ВН, сохранения, сцены):
  ```bash
  HOME=/tmp/godot_home godot --headless --path game --script res://tests/validate_project.gd
  ```
- GPU-захват скриншотов и метрик по трассам (вне песочницы на macOS):
  ```bash
  godot --path game --resolution 1280x720 --script res://tests/capture_track_shots.gd -- all after
  ```
- Обновление 1K CC0 PBR-текстур с Poly Haven:
  ```bash
  python3 tools/assets/fetch_cc0_assets.py --size 1024 --skip-hdri
  ```

## Сборка под Windows x64 (`build/`)
*(Требуются шаблоны Godot `4.8.stable` в `Export Templates/4.8.stable` внутри `$HOME/Library/Application Support/Godot/export_templates/4.8.stable` — для `HOME=/tmp/godot_home` уже распакованы Windows-шаблоны).*

- Экспорт standalone `.exe` (со вшитым `.pck`) и упаковка ZIP-архива:
  ```bash
  mkdir -p build/windows
  HOME=/tmp/godot_home godot --headless --path game --import --quit
  HOME=/tmp/godot_home godot --headless --path game --export-release "Windows Desktop" ../build/windows/TeyvatRacingClub.exe
  (cd build/windows && zip -9 ../TeyvatRacingClub-Windows-x64.zip TeyvatRacingClub.exe)
  ```

## Мультиплеер-релей (локально)
- Запустить локальный WebSocket-релей (`http://127.0.0.1:8765/health` и `ws://127.0.0.1:8765/ws`):
  ```bash
  python3 server/relay_server.py
  ```
- Запустить автотест релея (6 игроков, смена настроек, ретрансляция, миграция хоста):
  ```bash
  python3 server/test_relay.py
  ```

## Прочие локальные инструменты
- Yandex Cloud CLI (если понадобится перелогин для проекта `music maker`):
  ```bash
  /Users/staslisicin/yandex-cloud/bin/yc resource-manager folder list
  ```
