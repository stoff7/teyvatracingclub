# Credits & Licenses — Teyvat Racing Club

Этот файл фиксирует сторонние ресурсы и лицензии проекта.

## Движок и базовые компоненты

| Компонент | Автор / Источник | Лицензия |
|---|---|---|
| Godot Engine 4.8 Standard | Godot Engine Contributors | MIT |
| Шрифт **Manrope** | Mikhail Sharanda / Google Fonts | SIL Open Font License 1.1 |
| Шрифт **Cormorant Garamond** (`CormorantGaramond.ttf`) | Christian Thalmann (Catharsis Fonts) / Google Fonts | SIL Open Font License 1.1 |
| Шрифт **Exo 2** (`Exo2-Bold.ttf`, `Exo2-SemiBold.ttf`, `Exo2-Italic.ttf`) | Natanael Gama / Google Fonts | SIL Open Font License 1.1 |
| Шрифт **JetBrains Mono** | JetBrains | SIL Open Font License 1.1 |
| Иконки **Lucide Icons** (`game/assets/2d/ui/icons/`) | Lucide Contributors | ISC |

## 3D-ассеты (подключаемые слоты с Graceful Fallback)

В репозитории по умолчанию 3D-объекты, болиды, небо и текстуры строятся процедурно. При добавлении внешних моделей в `game/assets/3d/` каждый файл должен быть **CC0** или **CC-BY** и внесён в таблицу ниже.

| Путь | Источник | Автор | Лицензия |
|---|---|---|---|
| `game/assets/3d/cars/f1_car.glb` | Процедурная генерация (`tools/blender/build_trc_assets.py`, Blender 5.2.2 LTS) | Teyvat Racing Club | Собственный ассет проекта |
| `game/assets/3d/props/*.glb` (13 файлов) | Процедурная генерация (`tools/blender/build_trc_assets.py`, Blender 5.2.2 LTS) | Teyvat Racing Club | Собственный ассет проекта |
| `game/assets/3d/hdri/*.hdr` | *(опциональный слот, Poly Haven recommended)* | — | CC0 |
| `game/assets/3d/textures/*` | *(опциональный слот, ambientCG / Poly Haven recommended)* | — | CC0 |

### Ограничения
- **Запрещено** включать в публичный репозиторий и релизы рипнутые модели персонажей Genshin Impact (MMD / Sketchfab и т. п., собственность miHoYo).
- Сырые `.blend`-файлы и архивы исходников не коммитятся (исключены через `.gitignore`). В git попадают только оптимизированные `.glb`, обработанные через `tools/blender/prepare_asset.py`.

## Аудио и процедурная графика
- Звуковые эффекты (`.wav`), саундтрек (`.ogg`) и процедурные PBR-текстуры трасс подготовлены специально для проекта.
