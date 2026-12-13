# План реализации онлайн-мультиплеера (до 6 игроков) — Teyvat Racing Club

> **Цель:** Бесшовный онлайн-режим «Быстрый Гран-при (до 6 игроков + ИИ-боты до 10 машин)» в одном `TeyvatRacingClub.exe` — без консолей, VPN, проброса портов и `ngrok` у игроков.

---

## 1. Выбранная архитектура и обоснование

- **Транспорт:** встроенный в Godot 4 `WebSocketPeer` поверх `wss://` (HTTPS/SSL).
  - Почему не `ENetMultiplayerPeer` (UDP): для друзей за разными домашними роутерами без VPN/белого IP UDP требует проброса портов или отдельного UDP-сервера; WebSocket работает через любой роутер/NAT и бесплатный SSL-хостинг.
- **Сервер-релей (тонкий роутер комнат):** маленький Python-скрипт на **Render.com (Free Web Service, регион Frankfurt EU Central)**:
  - Постоянный адрес `wss://<app-name>.onrender.com/ws` + HTTP `GET /health` для пробуждения.
  - 750 бесплатных часов/мес, без тарификации за число WebSocket-сообщений (в отличие от Yandex API Gateway Free Tier, где лимит `100k` сообщений/мес сгорит за ~18–20 минут гонки на 6 человек).
  - Нюанс Render Free — сон после 15 мин простоя и холодный старт ~30–60 сек: в игре при входе в лобби автоматически делается `HTTPRequest` на `/health` со статусом «Пробуждаем сервер…», а во время гонки 25-секундный heartbeat держит контейнер активным.
- **Режим в игре строго изолирован от одиночной кампании:** ВН, `SeasonManager` и `chocolate_debt` не затрагиваются; всё идёт через отдельный вход из `MainMenu.tscn` и расширенный флаг `multiplayer_mode` в `RaceConfig`.

---

## 2. Серверная часть (`server/`)

1. **`server/relay_server.py`** (`~120` строк на `aiohttp` или `websockets` + встроенный HTTP `/health`):
   - `GET /health` → `200 OK {"status": "ok"}`.
   - `WS /ws`:
     - `create_room` (`player_name`, `team_id`, `compound`) → генерирует 4-символьный код (например, `TR4K`, исключая похожие `O/0`, `I/1`), назначает отправителя хостом (`peer_id = 1`), отвечает `room_created`.
     - `join_room` (`code`, `player_name`, `team_id`, `compound`) → проверяет наличие комнаты и лимит `< 6` игроков, выдаёт уникальный `peer_id` (`2..6`), рассылает обновлённый `lobby_state`.
     - `set_lobby_settings` (только хост: `track_id`, `laps`, `weather_mode`, `ai_difficulty`), `set_player_ready` (команда/шины/готовность).
     - `start_race` (только хост: фиксирует `starting_grid` из 10 слотов, отправляет всем `race_starting`).
     - Ретрансляция игровых сообщений внутри комнаты (`state` от клиента → всем; `bots_state` / `race_event` от хоста → клиентам).
     - Авто-удаление пустых комнат, миграция/уведомление при выходе хоста.
     - Ограничение размера комнаты = `6`, пинг/таймаут мёртвых сокетов `45 с`.
2. **`server/requirements.txt`**, **`server/Dockerfile`**, **`render.yaml`** в корне репозитория (автодеплой Web Service из ветки `main`).

---

## 3. Клиентская архитектура в Godot (`game/`)

### 3.1. `game/autoload/NetworkManager.gd` (добавить в `project.godot`)
- URL по умолчанию: `const DEFAULT_SERVER_URL := "wss://<render-app>.onrender.com"` (с сохранением пользовательского override в настройках/лобби для локального теста `ws://127.0.0.1:8765`).
- Состояние:
  - `is_online: bool`, `is_host: bool`, `room_code: String`, `my_peer_id: int`
  - `players: Dictionary` (`peer_id -> {name, team_id, compound, ready, slot}`)
  - `lobby_settings: Dictionary` (`track_id`, `laps`, `weather_mode`, `difficulty`)
- Методы:
  - `wake_and_connect(server_url: String)` (сначала `HTTPRequest` на `/health`, затем `WebSocketPeer.connect_to_url`)
  - `create_room(player_name: String, team_id: String)`
  - `join_room(code: String, player_name: String, team_id: String)`
  - `send_player_state(snapshot: Dictionary)` (20 Hz: `pos`, `rot_y`, `speed`, `steer`, `braking`, `drs`, `progress`, `total_progress`, `lap`, `best_lap`, `compound`, `on_pit`, `finished`, `penalties`)
  - `send_bots_snapshot(bots: Array)` (только хост, 15 Hz)
  - `send_race_event(kind: String, payload: Dictionary)` (`start_go`, `weather_change`, `car_finished`)
- Сигналы: `server_status_changed(text)`, `lobby_updated()`, `race_started(config_dict)`, `remote_state_received(peer_id, data)`, `bots_snapshot_received(bots)`, `player_left(peer_id)`, `connection_error(msg)`.

### 3.2. `game/scenes/multiplayer/MultiplayerLobby.tscn` + `MultiplayerLobby.gd`
- Кнопка входа из `MainMenu.gd`: **«Мультиплеер (до 6 игроков)»** (сразу под «Новая карьера / Продолжить»).
- UI в едином стиле `GenshinTheme.gd`:
  - Поле имени игрока, выбор команды (9 конюшен с превью цветов и статов), выбор стартовых шин (`Soft` / `Medium` / `Hard`).
  - Вход: кнопки «Создать комнату» и «Войти по коду» + отображение кода комнаты `TR4K` с кнопкой **«Копировать код»**.
  - Список 6 слотов игроков (`[P1 Хост]`, `[P2..P6]`, статус готовности, команда, шины, пинг `ms`). Оставшиеся из 10 мест автоматически заполняются ИИ-ботами.
  - Настройки заезда (активны у хоста, read-only у гостей): трасса (9 на выбор), круги (`3 / 5 / 10 / 12`), погода (`dry` / `rain` / `random`), сложность ИИ (`rookie` / `racer` / `tutututu`).
  - Сворачиваемое поле «Сервер» (`DEFAULT_SERVER_URL` или `ws://127.0.0.1:8765`).

### 3.3. `game/scripts/multiplayer/RemoteCarProxy.gd`
- Узел `Node3D`, содержащий:
  - `F1CarVisual` (раскрашенный в ливрею команды удалённого игрока и с реальными кольцами шин);
  - `Label3D` над болидом (ник + короткий тег команды/позиции, читаемый на расстоянии);
  - опциональный мягкий `StaticBody3D` / радиусная проверка контакта (с защитой от сильного сетевого пихания при лагах);
  - буфер сглаживания (интерполяция позиции `lerp` + угла `lerp_angle` с задержкой ~80–100 ms + экстраполяция скорости до 150 ms при потере пакета).

### 3.4. Интеграция в `RaceConfig.gd` и `RaceScene.gd`
- В `RaceConfig.gd`: добавить `multiplayer_mode: bool = false`, `multiplayer_roster: Array = []`, `player_grid_slot: int = 0`.
- В `RaceScene.gd` при `multiplayer_mode == true`:
  - Игрок спавнится на своём `player_grid_slot`, остальные живые игроки — как `RemoteCarProxy`.
  - Если текущий клиент — **Хост**, он симулирует недостающих до 10 `AIDriver` и шлёт `bots_snapshot` (15 Hz) и `weather` события; если **Гость** — вместо `AIDriver` создаёт `RemoteCarProxy` под каждый `bot_id` и двигает их по снапшотам хоста.
  - Синхронный старт: все ждут `all_loaded` (с таймаутом 8 сек), затем хост запускает 5 стартовых огней и рассылает отсчёт.
  - Таблица тайминга (`F1TimingTower`), миникарта (`MinimapWidget`) и итоговый подиум Top-3 собирают единый список из локального игрока + удалённых игроков + ботов.
  - Кнопка выхода возвращает в лобби / главное меню (без сохранения в одиночную кампанию).

---

## 4. Порядок реализации и проверки в следующей сессии

1. **Сервер и деплой-файлы:** написать `server/relay_server.py`, `requirements.txt`, `Dockerfile`, `render.yaml`; прогнать автоматический локальный Python-тест на 6 одновременных WebSocket-клиентов (создание комнаты, вход 5 друзей, ретрансляция пакетов, отключение, уборка комнаты).
2. **Клиент и лобби:** написать `NetworkManager.gd`, `RemoteCarProxy.gd`, `MultiplayerLobby.tscn/.gd`, подключить кнопку в `MainMenu.gd` и поддержку мультиплеера в `RaceConfig.gd` + `RaceScene.gd`.
3. **Автотесты (`validate_project.gd`):** добавить проверки сериализации/десериализации пакетов `NetworkManager`, сглаживания `RemoteCarProxy`, загрузки `MultiplayerLobby.tscn` и отсутствия влияния на сингл.
4. **Локальный живой тест на Mac:** поднять локально `python3 server/relay_server.py` и запустить 2–3 окна `godot --path game` с `ws://127.0.0.1:8765`, проехать старт → обгон → финиш.
5. **Деплой на Render.com:** задеплоить Web Service из GitHub-репо, вшить `wss://<app>.onrender.com` в `DEFAULT_SERVER_URL`, пересобрать `build/windows/TeyvatRacingClub.exe` (+ `TeyvatRacingClub-Windows-x64.zip`) и запушить в `main`.
