# Открытые задачи (Open Issues) — Teyvat Racing Club

## P0 (В первую очередь в следующей сессии)
1. **Редизайн UX/UI предгоночного хаба (`game/scenes/weekend/WeekendHub.gd`):**
   - Текущий экран уик-энда не понравился пользователю: «не интуитивно, напичкано много».
   - Сделать чище, проще и нагляднее: меньше текста и карточек одновременно, понятная пошаговая карточка текущего шага (Практика → Квала → Стратегия → Гонка), компактные апгрейды в отдельной вкладке/модалке.
2. **Догенерировать оставшиеся базовые фоны (`game/assets/2d/backgrounds/`):**
   - Сейчас готовы 3 фона: `menu_key_art.png`, `paddock_day.png`, `garage_pitwall.png`.
   - Квота `image-generator` упёрлась в 429 (сброс через ~4ч45м). После сброса сгенерировать по одному: `podium_ceremony.png`, `track_mondstadt.png`, `steward_office.png`.

## P1 (Фаза 4 — Контент на 9 этапов)
3. **8 остальных трасс** в `game/data/tracks/` (`liyue`, `inazuma`, `sumeru_forest`, `sumeru_desert`, `fontaine`, `natlan`, `nodkrai`, `snezhnaya`) на `TrackBuilder`.
4. **Полный сюжет ВН** (`game/data/dialogues/`) на 9 этапов + командные ветки + вставка локальных мемов от пользователя в `memes.json`.
5. **5-секундные 3D-катсцены** на `AnimationPlayer` (стартовая решётка, пит-стоп, подиум) + финальный «Чек FIA на шоколадки».
6. **Ассеты P0/P1:** портреты ключевых персонажей, базовая 3D-модель болида `.glb`, музыка и SFX.

## P1 (Фаза 5 — Сборка и тест под Windows)
7. **GitHub Actions (`.github/workflows/build-windows.yml`)** и `export_presets.cfg` для сборки `TeyvatRacingClub-Windows.zip` и проверки на Windows-ноутбуке.
