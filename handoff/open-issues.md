# Открытые задачи (Open Issues) — Teyvat Racing Club

## 1. Онлайн-мультиплеер (до 6 игроков + боты до 10 машин)
1. **Живой GUI-плейтест мультиплеера:**
   - Код сервера и клиента реализован и прошёл автотесты; релей задеплоен на `https://teyvat-racing-club-relay.onrender.com` и проверен по HTTP/WSS.
   - Осталось: прогнать живой GUI-тест 2–3 окон (старт → обгон → финиш).

## 2. UI и кодовые хуки под будущие ассеты (Фаза 4D / 5)
2. **Редизайн экрана выбора команды (`TeamSelect.gd`) под логотипы 9 команд:** текущий `TeamSelect` пользователю пока не нравится — переделать композицию и визуал экрана выбора команды сразу после того, как будут сгенерированы логотипы всех 9 команд (`res://assets/2d/logos/<team_id>.png`), плюс вывести логотипы команд с fallback в `WeekendHub.gd` и `SeasonFinale.gd`.
*(Гоночная музыка, саундтрек, расширенные SFX, фикс дёрганья ботов, Казуал-режим Вариант A и редизайн остальных экранов UI/HUD в стиле Modern Anime Glass-Tech с кириллическими шрифтами и SVG-иконками Lucide уже выполнены и собраны в `build/`.)*

## 3. Контент и внешние ассеты
3. **Локальные мемы:** заменить 10 маркеров `[МЕМ-СЛОТ #1..#10]` в `game/data/dialogues/*.json` и наполнить `game/data/memes.json` после получения списка шуток от пользователя.
4. **Недостающие 2D-ассеты** (промпты готовы; см. [ASSETS_SPEC.md](../docs/ASSETS_SPEC.md)):
   - 8 фонов трасс (`track_liyue.png`, `track_inazuma.png`, `track_sumeru_forest.png`, `track_sumeru_desert.png`, `track_fontaine.png`, `track_natlan.png`, `track_nodkrai.png`, `track_snezhnaya.png`).
   - Портреты 23 персонажей в `game/assets/2d/portraits/<char_id>/<emotion>.png` (51 файл PNG RGBA).
   - Логотипы 9 команд в `game/assets/2d/logos/<team_id>.png` (PNG RGBA `512×512`).
   - *(Опционально)* внешняя модель `game/assets/3d/cars/f1_car.glb`.

## 4. Финальная сборка, CI и проверка на Windows (Фаза 5)
7. **Финальная пересборка после добавления ассетов и редизайна `TeamSelect`:** локально уже пересобран `build/windows/TeyvatRacingClub.exe` (включая саундтрек, SFX, фикс ботов, Казуал-режим и Glass-Tech UI); после генерации 2D-ассетов (в т.ч. логотипов), переделки `TeamSelect` и вставки мемов потребуется финальная пересборка и пуш.
8. **GitHub Actions CI:** создать `.github/workflows/build-windows.yml` для автосборки `TeyvatRacingClub-Windows-x64.zip`.
9. **Плейтест на реальной Windows:** проверить запуск `.exe` (включая fallback `--rendering-driver opengl3`), FPS среди лесов и гор, новый многослойный звук мотора, сохранения и финальный чек, затем выпустить финальный GitHub Release.
10. **Опционально (stretch goal):** элементальные фишки трасс (молнии Инадзумы, перегрев Натлана, лёд Снежной).
