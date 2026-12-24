# Промпты для финальных 8 персонажей — P1-персонажи, часть 2 (Мондштадт, Инадзума, Ризли, Шамачурл)

> **Что закрывает этот файл:** последние **8 персонажей** из [ASSETS_SPEC.md](ASSETS_SPEC.md) и `game/data/dialogues/*.json`. После их добавления вместе с предыдущими пачками в игре будут **все 23 персонажа с живыми аниме-портретами (100% ростера ВН без карточек-заглушек)**:
> - **Ряд 1 (`Barbatos Williams GP` + `Fontaine Silver Arrows`):** `venti` (`happy`), `diluc` (`tense`), `kaeya` (`happy`), `wriothesley` (`happy`)
> - **Ряд 2 (`Narukami Electro Racing` + Мем):** `raiden` (`neutral`), `ayato` (`happy`), `yaemiko` (`happy`), `shamachurl` (`neutral`)
>
> **Почему сетка `4×2` (`1536×1024`), а не `3×3`:** ровно 8 персонажей без пустой 9-й клетки — каждая ячейка получается `384×512` (шире и детальнее, чем в `3×3`), с широкими прозрачными отступами между колонками и рядами.

---

## Вариант А — 1 картинка (`4×2` лист, сразу все 8 персонажей)

Скопируй и отправь одним сообщением в ChatGPT в браузере:

```text
Create a horizontal 3:2 sprite sheet (1536x1024) containing an exact invisible 4 columns x 2 rows grid (8 isolated waist-up anime visual novel character portraits — 8 DIFFERENT characters) for a Genshin-inspired Formula 1 racing game ("Teyvat Racing Club").

CRITICAL SLICING & TRANSPARENCY RULES (MUST OBEY STRICTLY):
- Background: PURE TRANSPARENT PNG background (alpha = 0 everywhere around the characters). NO painted checkerboard pattern, NO colored backdrop, NO gradients, NO floor shadows, NO outer drop shadow.
- Strict invisible 4x2 grid: 4 columns wide x 2 rows tall. Center each character cleanly inside its own cell at the exact same camera scale.
- Wide empty gutters: Leave at least 12-15% empty transparent margin separating every row and every column, and generous transparent padding from the outer edges of the image. ZERO overlap and ZERO touching between cells.
- Clean waist-up cut: End every sprite with a crisp, straight horizontal cut at waist level just above the bottom margin of its cell (not fading out, not ragged).
- Compact silhouettes: Keep hats, fox ears, hair braids, staffs, elbows, and crossed arms tucked neatly within shoulder width and strictly below each cell's top margin so NO element sticks out into an adjacent cell.
- Single contiguous shape per cell: NO grid lines, NO borders, NO dividing boxes, NO text/names/numbers, NO floating music notes, leaves, sakura petals, lightning sparks, water droplets, or detached floating objects anywhere.

ART STYLE:
- Unified modern high-budget anime visual novel character art inspired by Genshin Impact illustrations: crisp cel-shaded linework, vibrant clean anime lighting, expressive eyes, sharp contrast against dark glass UI panels.

ROW 1 — MONDSTADT & FONTAINE:
- Cell (Row 1, Col 1) — VENTI (happy): Barbatos Williams GP Team Principal. Dark navy-black twin braids with glowing anemo-turquoise tips tucked inside shoulder width, bright teal eyes, playful mischievous wink/grin, compact low teal-navy beret with a tiny white Cecilia flower kept well below the top margin. Wearing a royal-blue (#1B4FD8), anemo-turquoise (#38D9C0), and white (#F8FAFC) Barbatos Williams F1 pit-wall jacket.
- Cell (Row 1, Col 2) — DILUC (tense): Barbatos Williams GP Lead Driver. Fiery crimson-red hair (low ponytail tucked behind shoulders), intense ruby-red eyes, stoic serious frown, wearing a dark-navy, royal-blue (#1B4FD8), and crimson-accented Barbatos Williams F1 racing suit, arms crossed compactly across chest.
- Cell (Row 1, Col 3) — KAEYA (happy): Barbatos Williams GP Engineer / Teammate. Dark cobalt-blue hair with pale cyan streaks, iconic black eyepatch over his right eye, charming smirking left eye, wearing a royal-blue (#1B4FD8), turquoise (#38D9C0), and crisp white Barbatos Williams F1 pit-wall engineer jacket with subtle fluffy collar trim and a comms headset around his neck.
- Cell (Row 1, Col 4) — WRIOTHESLEY (happy): Fontaine Silver Arrows Lead Driver. Broad-shouldered athletic man, tousled black hair with subtle silver streaks, steel-blue eyes, tiny subtle cheek scar, confident charismatic smirk, wearing a brushed chrome-silver (#94A3B8), deep navy (#0F172A), dark-crimson collar accent, and hydro-blue (#0284C7) Fontaine Silver Arrows F1 racing suit.

ROW 2 — INAZUMA & WEATHER SHAMACHURL:
- Cell (Row 2, Col 1) — RAIDEN EI (neutral): Narukami Electro Racing Team Principal. Long deep-violet hair neatly braided behind her shoulder with a compact violet ornamental hairpin, luminous electro-violet eyes, serene regal impassive expression, wearing a tailored deep-violet (#6D28D9), silver-white (#E2E8F0), and sakura-pink (#F472B6) kimono-collared Narukami Electro F1 executive pit-wall jacket.
- Cell (Row 2, Col 2) — KAMISATO AYATO (happy): Narukami Electro Lead Driver. Sleek pale periwinkle-blue hair, refined aristocratic violet-blue eyes, calm diplomatic smile, wearing a silver-white (#E2E8F0), deep-violet (#6D28D9), and sakura-pink (#F472B6) Narukami Electro F1 racing suit with subtle geometric wave lapel trim.
- Cell (Row 2, Col 3) — YAE MIKO (happy): Narukami Electro Radio Engineer (playful radio troll). Long soft sakura-pink hair neatly tucked behind shoulders, compact drooping pink fox ears kept tight inside her silhouette, sly teasing violet eyes and knowing fox-like smirk, wearing a deep-violet (#6D28D9), crisp white, and sakura-pink (#F472B6) Narukami pit-wall engineer jacket with a sleek comms headset.
- Cell (Row 2, Col 4) — HYDRO SAMACHURL WEATHER MARSHAL (neutral): Comical mascot Genshin-style Hydro Samachurl weather forecaster in matching clean anime cel-shaded art style. Classic wooden ceremonial mask with glowing cyan eyes and small mossy hood, wearing a bright neon-yellow high-visibility FIA trackside weather-marshal safety vest and tiny lanyard badge over its weathered cloak, clutching a compact miniature weather-vane/rain-dance staff vertically tight in front of its chest (strictly inside shoulder width and well below the top cell margin).

Generate one clean transparent PNG 4x2 sprite sheet with all 8 distinct waist-up portraits strictly aligned inside their invisible grid cells.
```

---

## Вариант Б — повышенное разрешение (2 картинки `2×2`, по 4 персонажа на лист `1024×1536`)

Если хочется ещё более крупные лица — сделай 2 вертикальных листа `2×2` (`2:3`, `1024×1536`) **в одном чате**.

### Шаг 0 (отправить первым сообщением)

```text
You are a senior anime character artist creating 2 matching 2x2 vertical sprite sheets (2 images total, 4 DIFFERENT characters per image) for a Genshin-inspired F1 visual novel ("Teyvat Racing Club").

STRICT RULES FOR EVERY 2x2 SHEET:
- Format: Vertical 2:3 (1024x1536), PURE TRANSPARENT PNG background (alpha = 0 everywhere around characters; NO checkerboard, NO backdrop color, NO shadows).
- Layout: Exact invisible 2 columns x 2 rows grid. Leave at least 12-15% empty transparent gutter between columns, between rows, and around all outer edges.
- Clean waist-up cut: Crisp straight horizontal cut at waist level above each cell's bottom margin. Keep hats, ears, hair, staffs, and arms tucked compactly inside shoulder width and strictly below each cell's top margin so cells NEVER touch or overlap.
- Single contiguous silhouette per cell: NO grid lines, NO borders, NO text/labels, NO floating particles, sparkles, petals, or detached objects.
- Art style: Modern high-budget anime visual novel sprites inspired by Genshin Impact illustrations, crisp cel-shaded linework, vibrant lighting for dark glass UI, consistent camera scale across all 4 cells.

Reply "Ready" and wait for Sheet 1/2.
```

### Лист 1/2 — `venti`, `diluc`, `kaeya`, `wriothesley`

```text
Create Sheet 1/2 (2:3 vertical transparent PNG, 2x2 invisible grid):
- Top-Left — VENTI (happy): Barbatos Williams GP Team Principal. Dark navy-black twin braids with turquoise tips inside shoulder width, teal eyes, playful wink/grin, compact low beret with tiny white Cecilia flower below top margin, royal-blue (#1B4FD8) and turquoise (#38D9C0) F1 pit-wall jacket.
- Top-Right — DILUC (tense): Barbatos Williams Lead Driver. Fiery crimson hair (ponytail tucked behind shoulders), ruby-red eyes, stoic serious frown, dark-navy, royal-blue (#1B4FD8), and crimson-accented F1 racing suit, arms crossed compactly.
- Bottom-Left — KAEYA (happy): Barbatos Williams Engineer. Dark blue hair with pale cyan streaks, black eyepatch over right eye, charming smirk, royal-blue (#1B4FD8), turquoise (#38D9C0), and white F1 pit-wall jacket with fur collar trim and comms headset around neck.
- Bottom-Right — WRIOTHESLEY (happy): Fontaine Silver Arrows Lead Driver. Broad-shouldered athletic man, black hair with subtle silver streaks, steel-blue eyes, subtle cheek scar, confident smirk, brushed silver (#94A3B8), deep navy (#0F172A), and hydro-blue (#0284C7) F1 racing suit.
Remember: PURE transparent PNG, wide empty gutters, straight waist-up cut, zero text/lines/particles.
```

### Лист 2/2 — `raiden`, `ayato`, `yaemiko`, `shamachurl`

```text
Create Sheet 2/2 (2:3 vertical transparent PNG, 2x2 invisible grid):
- Top-Left — RAIDEN EI (neutral): Narukami Electro Team Principal. Long deep-violet hair braided behind shoulder with compact hairpin, luminous violet eyes, serene regal impassive expression, deep-violet (#6D28D9), silver (#E2E8F0), and sakura-pink (#F472B6) kimono-collared F1 pit-wall jacket.
- Top-Right — KAMISATO AYATO (happy): Narukami Electro Lead Driver. Pale periwinkle-blue hair, refined violet-blue eyes, calm diplomatic smile, silver-white (#E2E8F0), deep-violet (#6D28D9), and sakura-pink (#F472B6) F1 racing suit.
- Bottom-Left — YAE MIKO (happy): Narukami Electro Engineer. Soft sakura-pink hair behind shoulders, compact drooping pink fox ears inside hair silhouette, sly teasing violet eyes and fox smirk, deep-violet (#6D28D9), white, and sakura-pink F1 pit-wall jacket with comms headset.
- Bottom-Right — HYDRO SAMACHURL WEATHER MARSHAL (neutral): Comical anime cel-shaded Hydro Samachurl wearing a bright neon-yellow FIA trackside weather-marshal safety vest and tiny lanyard over its mossy cloak, wooden mask with glowing cyan eyes, holding a compact miniature weather-vane staff vertically tight in front of its chest inside shoulder width and well below top cell margin.
Remember: exact same scale/style as Sheet 1/2, PURE transparent PNG, wide empty gutters, straight waist-up cut, zero text/lines/particles.
```

---

## Чек-лист сохранения после нарезки

После генерации скинь PNG сюда — нарежем и разложим по целевым путям:

- [ ] `game/assets/2d/portraits/venti/happy.png`
- [ ] `game/assets/2d/portraits/diluc/tense.png`
- [ ] `game/assets/2d/portraits/kaeya/happy.png`
- [ ] `game/assets/2d/portraits/wriothesley/happy.png`
- [ ] `game/assets/2d/portraits/raiden/neutral.png`
- [ ] `game/assets/2d/portraits/ayato/happy.png`
- [ ] `game/assets/2d/portraits/yaemiko/happy.png`
- [ ] `game/assets/2d/portraits/shamachurl/neutral.png`
