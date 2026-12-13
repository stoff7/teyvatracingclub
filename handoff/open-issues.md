# Открытые задачи (Open Issues) — Teyvat Racing Club

## 1. Онлайн-мультиплеер (до 6 игроков + боты до 10 машин)
1. **Реализация по [multiplayer-plan.md](multiplayer-plan.md):**
   - `server/relay_server.py` + `server/requirements.txt` + `server/Dockerfile` + `render.yaml` (бесплатный WebSocket-релей с `/health` для пробуждения Render Free).
   - `game/autoload/NetworkManager.gd`, `game/scenes/multiplayer/MultiplayerLobby.tscn/.gd`, `game/scripts/multiplayer/RemoteCarProxy.gd`.
   - Кнопка мультиплеера в `MainMenu.gd` и синхронизированный заезд в `RaceConfig.gd` / `RaceScene.gd` (хост симулирует недостающих ИИ-ботов).
   - Локальный тест 2–6 окон + деплой на Render (`wss://`).

## 2. Кодовые хуки под будущие ассеты (Фаза 4D / 5)
2. **Логотипы команд в UI:** подключить загрузку `res://assets/2d/logos/<team_id>.png` с fallback в `TeamSelect.gd`, `WeekendHub.gd` и `SeasonFinale.gd` (сейчас файлы не подгружаются кодом).
3. **Фоновая музыка в гонке:** подключить запуск `race_01.ogg` / `race_02.ogg` в `RaceScene.gd` (сейчас в гонке вызывается только джингл `tutututu_meme.ogg`).
4. **Опциональные дополнительные SFX:** при добавлении `tire_screech.wav`, `rain_loop.wav`, `ui_click.wav` завести их вызовы в `F1CarController.gd`, `RaceScene.gd` и `GenshinTheme.gd`.

## 3. Контент и внешние ассеты
5. **Локальные мемы:** заменить 10 маркеров `[МЕМ-СЛОТ #1..#10]` в `game/data/dialogues/*.json` и наполнить `game/data/memes.json` после получения списка шуток от пользователя.
6. **Недостающие 2D и аудио-ассеты** (промпты готовы; см. [ASSETS_SPEC.md](../docs/ASSETS_SPEC.md)):
   - 8 фонов трасс (`track_liyue.png`, `track_inazuma.png`, `track_sumeru_forest.png`, `track_sumeru_desert.png`, `track_fontaine.png`, `track_natlan.png`, `track_nodkrai.png`, `track_snezhnaya.png`).
   - Портреты 23 персонажей в `game/assets/2d/portraits/<char_id>/<emotion>.png` (51 файл PNG RGBA).
   - Логотипы 9 команд в `game/assets/2d/logos/<team_id>.png` (PNG RGBA `512×512`).
   - 7 треков `.ogg` в `game/assets/audio/music/` (`menu_theme`, `vn_paddock`, `vn_tension`, `race_01`, `race_02`, `podium_fanfare`, `tutututu_meme`).
   - *(Опционально)* внешняя модель `game/assets/3d/cars/f1_car.glb`.

## 4. Финальная сборка, CI и проверка на Windows (Фаза 5)
7. **Пересборка `TeyvatRacingClub.exe` и пуш `main`:** текущие `build/windows/TeyvatRacingClub.exe` и `origin/main` собраны/запушены до коммитов `2d2ab12` (сложность −15%) и `f63506f` (круг остывания финишировавших ботов) — нужно пересобрать билд и запушить обновления.
8. **GitHub Actions CI:** создать `.github/workflows/build-windows.yml` для автосборки `TeyvatRacingClub-Windows-x64.zip`.
9. **Плейтест на реальной Windows:** проверить запуск `.exe` (включая fallback `--rendering-driver opengl3`), FPS среди лесов и гор, новый многослойный звук мотора, сохранения и финальный чек, затем выпустить финальный GitHub Release.
10. **Опционально (stretch goal):** элементальные фишки трасс (молнии Инадзумы, перегрев Натлана, лёд Снежной).
