# Промпты для следующей пачки 9 ассетов — P1-персонажи, часть 1 (4 команды паддока)

> **Почему здесь 9 разных персонажей (по 1 сигнатурному портрету на каждого):**
> Все 6 главных P0-героев уже получили свои 3-эмоциональные листы в [Части 1](PORTRAITS_P0_PROMPTS.md) и [Части 2](PORTRAITS_P0_PART2_PROMPTS.md). Оставшиеся 17 второстепенных персонажей появляются по 1–7 раз за игру, поэтому формат «1 лист = 9 персонажей» позволяет за два таких захода (этот + следующий) закрыть **100% ростера ВН** живыми аниме-портретами без заглушек (при подключении спрайтов добавим в `VNScene.gd` автоматический фоллбэк `emotion -> neutral -> любой доступный портрет персонажа`).
>
> **Кто входит в эту девятку:**
> - **Строка 1 — Akademiya Green GP:** `nahida` (`neutral`), `alhaitham` (`neutral`), `kaveh` (`tense`)
> - **Строка 2 — Deshret Papaya + Red Boar:** `cyno` (`neutral`), `tighnari` (`tense`), `mavuika` (`happy`)
> - **Строка 3 — Red Boar + Fatui Haas:** `kinich` (`tense`), `tartaglia` (`happy`), `pantalone` (`tense`)
>
> **Правила для лёгкой нарезки:**
> - Строгая **невидимая** сетка `3×3` (или `1×3` в Варианте Б) на вертикальном холсте `2:3` (`1024×1536`);
> - Пустые прозрачные поля `12–15%` со всех 4 сторон каждой ячейки;
> - Капюшон-шакал Сайно и уши Тигнари явно ограничены по высоте (остаются ниже верхнего поля ячейки), волосы Мавуики и руки Панталоне собраны внутри ширины плеч;
> - Ровный горизонтальный срез по пояс, чистый альфа-фон (`alpha = 0`), **без** рамок, линий сетки, подписей и летающих частиц.

---

## Вариант А — 1 картинка (`3×3` лист, сразу 9 персонажей)

Скопируй и отправь этот промпт одним сообщением в ChatGPT в браузере (в том же стиле, что и P0-листы):

```text
Create a vertical 2:3 sprite sheet (1024x1536) containing an exact invisible 3 columns x 3 rows grid (9 isolated waist-up anime visual novel character portraits — 9 DIFFERENT characters) for a Genshin-inspired Formula 1 racing game ("Teyvat Racing Club").

CRITICAL SLICING & TRANSPARENCY RULES (MUST OBEY STRICTLY):
- Background: PURE TRANSPARENT PNG background (alpha = 0 everywhere around the characters). NO painted checkerboard pattern, NO colored backdrop, NO gradients, NO floor shadows, NO outer drop shadow.
- Strict invisible 3x3 grid: 3 columns wide x 3 rows tall. Center each character cleanly inside its own cell at the exact same camera scale.
- Wide empty gutters: Leave at least 12-15% empty transparent margin separating every row and every column, and generous transparent padding from the outer edges of the image. ZERO overlap and ZERO touching between cells.
- Clean waist-up cut: End every sprite with a crisp, straight horizontal cut at waist level just above the bottom margin of its cell (not fading out, not ragged).
- Compact silhouettes: Keep hoods, animal ears, long hair, capes, glasses, elbows, and crossed arms tucked neatly within shoulder width and strictly below each cell's top margin so NO element sticks out into an adjacent cell.
- Single contiguous shape per cell: NO grid lines, NO borders, NO dividing boxes, NO text/names/numbers, NO floating sparkles, petals, leaves, fire embers, frost crystals, or detached floating objects anywhere.

ART STYLE:
- Unified modern high-budget anime visual novel character art inspired by Genshin Impact illustrations: crisp cel-shaded linework, vibrant clean anime lighting, expressive eyes, sharp contrast against dark glass UI panels.

ROW 1 — AKADEMIYA GREEN GP:
- Cell (Row 1, Col 1) — NAHIDA (neutral): Team Principal. Silver-white hair with soft pale-green tips in a compact side ponytail, luminous emerald-green eyes, gentle wise smile. Wearing a tailored emerald-green (#059669), mint-white (#ECFDF5), and scholar-gold (#FBBF24) Akademiya F1 pit-wall capelet jacket with sleek mini comms earpiece.
- Cell (Row 1, Col 2) — ALHAITHAM (neutral): Aloof Lead Driver (Kimi Raikkonen vibe). Silver-grey hair with teal-green highlights, sharp calm turquoise-orange eyes, cool stoic unbothered poker-face, sleek green-and-gold noise-canceling headphones over his ears, wearing a tailored emerald-green (#059669), charcoal, and gold Akademiya F1 racing suit.
- Cell (Row 1, Col 3) — KAVEH (tense): Stressed Engineer / Teammate. Golden-blond hair with compact red hairclips and a small feather tucked tightly close to his head, expressive crimson-red eyes, dramatic exasperated arguing frown (team-radio frustration), wearing an emerald-green, white, and gold Akademiya pit-wall engineer jacket with F1 comms headset around his neck.

ROW 2 — DESHRET PAPAYA & RED BOAR:
- Cell (Row 2, Col 1) — CYNO (neutral): Deshret Papaya Boss & Driver (deadpan pun-teller). Silver-white hair under a compact sleek obsidian-and-gold jackal racing hood/cap kept LOW and compact (short ears strictly below top cell margin), piercing crimson eyes, intense deadpan poker-face, wearing a vibrant papaya-orange (#F97316), obsidian-slate (#1E293B), and desert-gold (#FACC15) Deshret Papaya F1 racing suit.
- Cell (Row 2, Col 2) — TIGHNARI (tense): Grumpy Weather Engineer. Dark forest-black bob hair with compact dark fox ears kept strictly below top cell margin (not sticking into the row above), warm amber-green eyes, annoyed furrowed-brow scowl, wearing a papaya-orange (#F97316), dark slate (#1E293B), and gold Deshret Papaya pit-wall engineer jacket with sleek comms headset.
- Cell (Row 2, Col 3) — MAVUIKA (happy): Red Boar Racing Team Principal (bold Christian Horner energy). Radiant fiery red-to-gold hair tucked compactly inside shoulder width, glowing sun-gold eyes, bold charismatic winning grin, wearing a dark midnight-navy (#1E293B), aggressive racing-red (#EF4444), and sun-yellow (#FACC15) Red Boar F1 pit-wall biker jacket with gold trim and sleek sunglasses hooked on collar.

ROW 3 — RED BOAR & FATUI HAAS-MOTORS:
- Cell (Row 3, Col 1) — KINICH (tense): Red Boar Lead Driver (Max Verstappen rival vibe). Sharp dark green-black spiky hair with subtle lime accents, piercing cool yellow-green eyes, cold hyper-focused race-start glare, wearing a dark midnight-navy (#1E293B), racing-red (#EF4444), and sun-yellow (#FACC15) Red Boar F1 racing suit with clean geometric flame accents.
- Cell (Row 3, Col 2) — TARTAGLIA / CHILDE (happy): Fatui Haas-Motors Lead Driver (fearless divebomber). Tousled ginger-orange hair, bright deep-blue eyes, compact crimson Fatui half-mask clipped neatly to the side of his head, reckless excited battle-ready grin, wearing an ice-white (#E2E8F0), stark crimson-red (#DC2626), and gunmetal-black (#111827) Fatui Haas F1 racing suit.
- Cell (Row 3, Col 3) — PANTALONE (tense): Fatui Haas-Motors Team Manager (Guenther Steiner budget-rage vibe). Sleek dark violet-black hair, refined round gold-rimmed glasses with sharp exasperated eyes behind them, aristocratic furious grimace, wearing a tailored gunmetal-black (#111827), ice-white (#E2E8F0), and crimson Fatui Haas fur-collared executive pit-wall coat with arms crossed compactly across his chest.

Generate one clean transparent PNG 3x3 sprite sheet with all 9 distinct waist-up portraits strictly aligned inside their invisible grid cells.
```

---

## Вариант Б — повышенное разрешение (3 картинки `1×3`, по 3 персонажа в строке)

Если нужны более крупные лица и детали костюмов — сгенерируй 3 широких листа `3:2` (`1536×1024`) **в одном чате**.

### Шаг 0 (отправить первым сообщением)

```text
You are a senior anime character artist creating 3 matching 1x3 horizontal sprite sheets (3 landscape images total, 3 DIFFERENT characters per image) for a Genshin-inspired F1 visual novel ("Teyvat Racing Club").

STRICT RULES FOR EVERY 1x3 SHEET:
- Format: Landscape 3:2 (1536x1024), PURE TRANSPARENT PNG background (alpha = 0 everywhere around characters; NO checkerboard, NO backdrop color, NO shadows).
- Layout: Exact invisible 3 columns x 1 row grid. Leave at least 12% empty transparent gutter between columns and around all outer edges.
- Clean waist-up cut: Crisp straight horizontal cut at waist level above the bottom edge. Keep hoods, animal ears, long hair, elbows, and arms tucked compactly inside shoulder width and strictly below the top margin so cells NEVER touch or overlap.
- Single contiguous silhouette per cell: NO grid lines, NO borders, NO text/labels, NO floating particles, sparkles, embers, or detached objects.
- Art style: Modern high-budget anime visual novel sprites inspired by Genshin Impact art direction, crisp cel-shaded linework, vibrant lighting for dark glass UI, identical camera scale across all 3 columns.

Reply "Ready" and wait for Sheet 1/3.
```

### Лист 1/3 — `nahida`, `alhaitham`, `kaveh` (Akademiya Green GP)

```text
Create Sheet 1/3 (3:2 landscape transparent PNG, 1x3 invisible grid) for AKADEMIYA GREEN GP:
- Left — NAHIDA (neutral): Team Principal. Silver-white hair with pale-green tips in a compact side ponytail, emerald-green eyes, gentle wise smile, emerald-green (#059669), mint-white (#ECFDF5), and gold (#FBBF24) F1 pit-wall capelet jacket with mini comms earpiece.
- Center — ALHAITHAM (neutral): Aloof Lead Driver. Silver-grey hair with teal highlights, turquoise-orange eyes, cool stoic poker-face, green-and-gold noise-canceling headphones over ears, emerald (#059669), charcoal, and gold F1 racing suit.
- Right — KAVEH (tense): Stressed Engineer. Golden-blond hair with compact red hairclips and small feather tucked close to head, crimson eyes, exasperated arguing frown, emerald, white, and gold F1 pit-wall engineer jacket with comms headset around neck.
Remember: PURE transparent PNG, wide empty gutters between the 3 characters, straight waist-up cut, zero text/lines/particles.
```

### Лист 2/3 — `cyno`, `tighnari`, `mavuika` (Deshret Papaya & Red Boar)

```text
Create Sheet 2/3 (3:2 landscape transparent PNG, 1x3 invisible grid) for DESHRET PAPAYA & RED BOAR:
- Left — CYNO (neutral): Deshret Papaya Boss & Driver. Silver-white hair under a compact low-profile obsidian-and-gold jackal racing hood (short ears strictly below top cell margin), crimson eyes, deadpan poker-face, papaya-orange (#F97316), slate (#1E293B), and desert-gold (#FACC15) F1 racing suit.
- Center — TIGHNARI (tense): Grumpy Engineer. Dark forest-black bob hair with compact dark fox ears kept well below top margin, amber-green eyes, annoyed furrowed scowl, papaya-orange (#F97316), dark slate (#1E293B), and gold pit-wall engineer jacket with comms headset.
- Right — MAVUIKA (happy): Red Boar Team Principal. Fiery red-to-gold hair tucked within shoulder width, sun-gold eyes, charismatic winning grin, dark midnight-navy (#1E293B), racing-red (#EF4444), and sun-yellow (#FACC15) F1 pit-wall biker jacket with sunglasses hooked on collar.
Remember: exact same scale/style as Sheet 1/3, PURE transparent PNG, wide empty gutters, straight waist-up cut, zero text/lines/particles.
```

### Лист 3/3 — `kinich`, `tartaglia`, `pantalone` (Red Boar & Fatui Haas)

```text
Create Sheet 3/3 (3:2 landscape transparent PNG, 1x3 invisible grid) for RED BOAR & FATUI HAAS-MOTORS:
- Left — KINICH (tense): Red Boar Lead Driver. Sharp dark green-black spiky hair with subtle lime accents, yellow-green eyes, cold hyper-focused glare, dark midnight-navy (#1E293B), racing-red (#EF4444), and sun-yellow (#FACC15) F1 racing suit.
- Center — TARTAGLIA / CHILDE (happy): Fatui Haas Lead Driver. Tousled ginger hair, deep-blue eyes, compact crimson Fatui half-mask clipped to side of head, excited battle-ready grin, ice-white (#E2E8F0), crimson-red (#DC2626), and gunmetal-black (#111827) F1 racing suit.
- Right — PANTALONE (tense): Fatui Haas Team Manager. Sleek dark violet-black hair, round gold-rimmed glasses, aristocratic furious grimace, tailored gunmetal-black (#111827), ice-white (#E2E8F0), and crimson fur-collared F1 pit-wall coat, arms crossed compactly across chest.
Remember: exact same scale/style as Sheets 1-2, PURE transparent PNG, wide empty gutters, straight waist-up cut, zero text/lines/particles.
```

---

## Чек-лист сохранения после нарезки

После генерации скинь PNG сюда — нарежем и разложим по целевым путям:

- [ ] `game/assets/2d/portraits/nahida/neutral.png`
- [ ] `game/assets/2d/portraits/alhaitham/neutral.png`
- [ ] `game/assets/2d/portraits/kaveh/tense.png`
- [ ] `game/assets/2d/portraits/cyno/neutral.png`
- [ ] `game/assets/2d/portraits/tighnari/tense.png`
- [ ] `game/assets/2d/portraits/mavuika/happy.png`
- [ ] `game/assets/2d/portraits/kinich/tense.png`
- [ ] `game/assets/2d/portraits/tartaglia/happy.png`
- [ ] `game/assets/2d/portraits/pantalone/tense.png`
