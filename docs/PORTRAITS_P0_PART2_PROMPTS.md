# Промпты для следующей пачки 9 ассетов — P0-портреты, часть 2 (`furina`, `neuvillette`, `zhongli`)

> **Почему именно эти 9 файлов:** это оставшиеся **3 главных P0-персонажа** из [ASSETS_SPEC.md](ASSETS_SPEC.md). Вместе с [первой частью (yurio, ningguang, varka)](PORTRAITS_P0_PROMPTS.md) они полностью закрывают все **6 P0-героев (18 спрайтов, ~70% всех появлений в ВН)**:
> - `furina` — Босс **Fontaine Silver Arrows** (архетип Тото Вольффа, драматично бьёт наушники на пит-уолле) — `neutral`, `happy`, `tense`
> - `neuvillette` — **Главный Стюард FIA** (Верховный судья Оперы Эпиклез, раздаёт 5-секундные штрафы) — `neutral`, `happy`, `tense`
> - `zhongli` — Пилот #1 **Scuderia Liyue Jade** (архетип Фернандо Алонсо / «El Plan», 6000-летний ветеран) — `neutral`, `happy`, `tense`
>
> **Целевые пути:** `game/assets/2d/portraits/<char_id>/<emotion>.png` (прозрачный RGBA PNG, вертикальный спрайт по пояс).
>
> **Правила для лёгкой нарезки (те же, что в части 1):**
> - Строгая **невидимая** сетка `3×3` (или `1×3` в Варианте Б) на вертикальном холсте `2:3` (`1024×1536`);
> - Широкие пустые прозрачные поля (`12–15%`) со всех 4 сторон каждой ячейки — ни шляпа Фурины, ни длинные волосы Нёвиллета, ни руки/локти не заходят на соседей;
> - Чёткий прямой горизонтальный срез по пояс над нижним краем каждой ячейки;
> - **Никаких** линий сетки, рамок, подписей и **никаких** летающих капель, искр или ауры — каждый из 9 портретов остаётся одним связным силуэтом на чистом прозрачном фоне (`alpha = 0`).

---

## Вариант А — 1 картинка (`3×3` лист, все 9 портретов сразу)

Скопируй и отправь этот промпт одним сообщением в ChatGPT в браузере (желательно в том же стиле, что и часть 1):

```text
Create a vertical 2:3 sprite sheet (1024x1536) containing an exact invisible 3 columns x 3 rows grid (9 isolated waist-up anime visual novel character portraits) for a Genshin-inspired Formula 1 racing game ("Teyvat Racing Club").

CRITICAL SLICING & TRANSPARENCY RULES (MUST OBEY STRICTLY):
- Background: PURE TRANSPARENT PNG background (alpha = 0 everywhere around the characters). NO painted checkerboard pattern, NO colored backdrop, NO gradients, NO floor shadows, NO outer drop shadow.
- Strict invisible 3x3 grid: 3 columns wide x 3 rows tall. Center each character cleanly inside its own cell.
- Wide empty gutters: Leave at least 12-15% empty transparent margin separating every row and every column, and generous transparent padding from the outer edges of the image. ZERO overlap and ZERO touching between cells.
- Clean waist-up cut: End every sprite with a crisp, straight horizontal cut at waist level just above the bottom margin of its cell (not fading out, not ragged).
- Compact silhouettes: Keep hats, long hair, coats, sleeves, elbows, and hands tucked neatly within shoulder width and strictly below each cell's top margin so NO element sticks out into an adjacent cell.
- Single contiguous shape per cell: NO grid lines, NO borders, NO dividing boxes, NO text/names/numbers, NO floating water droplets, sparkles, dust, wind wisps, aura effects, or detached floating objects anywhere.

ART STYLE & CONSISTENCY:
- Unified modern high-budget anime visual novel character art inspired by Genshin Impact illustrations: crisp cel-shaded linework, vibrant clean anime lighting, expressive eyes, sharp contrast that reads cleanly against dark glass UI panels.
- Within EACH row (3 columns), keep the exact same face, hairstyle, proportions, camera distance, and outfit — ONLY change facial expression and subtle hand/shoulder pose across the 3 columns.

ROW 1 — FURINA (Fontaine Silver Arrows F1 Team Principal, Toto Wolff archetype):
- Design: White-and-pale-blue asymmetrical bob haircut with subtle hydro-blue streaks, expressive heterochromatic blue eyes, signature compact miniature navy-and-gold tilted top hat sitting low and tight on her head (kept well below the top cell margin). Wearing a theatrical tailored Fontaine Silver Arrows F1 pit-wall team jacket in brushed silver-white (#E2E8F0), deep navy (#0F172A), and hydro sky blue (#0284C7) with crisp ruffled collar accent, gold trim, and a sleek F1 pit-wall comms headset.
- Cell (Row 1, Col 1 - neutral): Dramatic confident poise, slightly smug theatrical half-smile, headset resting neatly around her neck.
- Cell (Row 1, Col 2 - happy): Radiant triumphant theatrical grin, sparkling eyes, one gloved hand lightly raised near chest in a proud celebratory gesture (compact within shoulder width).
- Cell (Row 1, Col 3 - tense): Hilariously dramatic outraged pit-wall scowl (Toto Wolff protest vibe), gripping her comms headset near her chest with both hands, elbows tucked tightly inside shoulder width.

ROW 2 — NEUVILLETTE (Chief FIA Race Steward / Opera Epiclese Judge):
- Design: Dignified tall nobleman, long pure-white hair neatly gathered behind his shoulders with two soft hydro-blue strands framing his face (strictly tucked inside shoulder width), luminous pale violet-blue eyes, calm solemn bearing. Wearing a formal tailored FIA Chief Race Steward judicial coat in deep midnight navy (#0F172A), silver-white, and refined gold trim over a crisp white cravat and glowing hydro-blue FIA Steward lapel insignia.
- Cell (Row 2, Col 1 - neutral): Impassive solemn judge expression, calm authoritative gaze, poised upright posture.
- Cell (Row 2, Col 2 - happy): Subtle warm dignified smile, gentle approving eyes, refined composed posture.
- Cell (Row 2, Col 3 - tense): Stern commanding verdict glare, furrowed brows, austere unyielding expression delivering an imminent 5-second penalty judgment.

ROW 3 — ZHONGLI (Veteran Lead Driver of Scuderia Liyue Jade, Fernando Alonso / "El Plan" archetype):
- Design: Refined charismatic veteran F1 driver, sleek dark-brown hair with subtle warm amber-gold tips (ponytail neatly tucked behind shoulders), glowing golden-amber eyes, serene 6000-year-old master aura. Wearing a luxury Scuderia Liyue Jade F1 racing suit in racing crimson (#C81E1E), deep charcoal, imperial gold (#EAB308), and emerald jade (#10B981) geometric trim, collar slightly unzipped over a dark fireproof undershirt, sleek racing gloves.
- Cell (Row 3, Col 1 - neutral): Calm knowing veteran composure, subtle wise half-smile, poised upright stance.
- Cell (Row 3, Col 2 - happy): Warm satisfied master's smile ("El Plan" worked), relaxed confident eyes, subtle composed nod.
- Cell (Row 3, Col 3 - tense): Cool focused race-intensity frown, sharp narrowed amber eyes, arms crossed compactly across chest in stoic displeasure.

Generate one clean transparent PNG 3x3 sprite sheet with all 9 waist-up portraits strictly aligned inside their invisible grid cells.
```

---

## Вариант Б — повышенное разрешение (3 картинки `1×3`, по 1 персонажу на лист)

Если хочется максимальной чёткости лиц (в ~2 раза больше пикселей на портрет) — сгенерируй 3 широких листа `3:2` (`1536×1024`) **в одном чате**.

### Шаг 0 (отправить первым сообщением)

```text
You are a senior anime character artist creating 3 matching 1x3 horizontal sprite sheets (3 landscape images total, one character per image) for a Genshin-inspired F1 visual novel ("Teyvat Racing Club").

STRICT RULES FOR EVERY 1x3 SHEET:
- Format: Landscape 3:2 (1536x1024), PURE TRANSPARENT PNG background (alpha = 0 everywhere around characters; NO checkerboard, NO backdrop color, NO shadows).
- Layout: Exact invisible 3 columns x 1 row grid (left = neutral, center = happy, right = tense). Leave at least 12% empty transparent gutter between columns and around all outer edges.
- Clean waist-up cut: Crisp straight horizontal cut at waist level above the bottom edge. Keep hats, hair, sleeves, and arms tucked compactly inside shoulder width and below top margin so cells NEVER touch or overlap.
- Single contiguous silhouette per cell: NO grid lines, NO borders, NO text/labels, NO floating water droplets, sparkles, petals, or detached objects.
- Art style: Modern high-budget anime visual novel sprites inspired by Genshin Impact art direction, crisp cel-shaded linework, vibrant lighting for dark glass UI. Same face, hairstyle, outfit, and scale across all 3 poses.

Reply "Ready" and wait for Sheet 1/3.
```

### Лист 1/3 — `furina` (`neutral`, `happy`, `tense`)

```text
Create Sheet 1/3 (3:2 landscape transparent PNG, 1x3 invisible grid) for FURINA (Fontaine Silver Arrows F1 Team Principal, Toto Wolff archetype):
- Design: White-and-pale-blue asymmetrical bob haircut with hydro-blue streaks, heterochromatic blue eyes, compact miniature navy-and-gold tilted top hat low and tight on her head, tailored silver-white (#E2E8F0) / deep navy (#0F172A) / hydro sky-blue (#0284C7) F1 pit-wall jacket with gold trim, ruffled collar accent, and F1 comms headset.
- Left (neutral): Dramatic confident poise, slightly smug theatrical half-smile, headset neatly around neck.
- Center (happy): Radiant triumphant theatrical grin, sparkling eyes, one gloved hand lightly raised near chest inside shoulder width.
- Right (tense): Dramatic outraged pit-wall protest scowl, gripping her comms headset near her chest with both hands, elbows tucked in.
Remember: PURE transparent PNG, wide empty gutters between the 3 poses, straight waist-up cut, zero text/lines/particles.
```

### Лист 2/3 — `neuvillette` (`neutral`, `happy`, `tense`)

```text
Create Sheet 2/3 (3:2 landscape transparent PNG, 1x3 invisible grid) for NEUVILLETTE (Chief FIA Race Steward / Opera Epiclese Judge):
- Design: Dignified tall nobleman, long pure-white hair neatly gathered behind shoulders with two soft hydro-blue strands framing his face (strictly tucked inside shoulder width), pale violet-blue eyes, formal tailored FIA Chief Race Steward coat in midnight navy (#0F172A), silver-white, and gold trim, crisp white cravat, glowing hydro-blue FIA Steward lapel badge.
- Left (neutral): Impassive solemn judge expression, calm authoritative gaze, poised upright stance.
- Center (happy): Subtle warm dignified smile, gentle approving eyes.
- Right (tense): Stern commanding verdict glare, furrowed brows, austere unyielding expression of 5-second penalty judgment.
Remember: exact same scale/style as Sheet 1/3, PURE transparent PNG, wide empty gutters, straight waist-up cut, zero text/lines/particles.
```

### Лист 3/3 — `zhongli` (`neutral`, `happy`, `tense`)

```text
Create Sheet 3/3 (3:2 landscape transparent PNG, 1x3 invisible grid) for ZHONGLI (Veteran Lead Driver of Scuderia Liyue Jade, Alonso / "El Plan" archetype):
- Design: Refined charismatic veteran F1 driver, sleek dark-brown hair with warm amber-gold tips (ponytail neatly tucked behind shoulders), glowing golden-amber eyes, luxury Scuderia Liyue Jade F1 racing suit in crimson (#C81E1E), charcoal, imperial gold (#EAB308), and emerald jade (#10B981) geometric trim, slightly unzipped collar, racing gloves.
- Left (neutral): Calm knowing veteran composure, subtle wise half-smile.
- Center (happy): Warm satisfied master's smile ("El Plan" worked), relaxed confident eyes.
- Right (tense): Cool focused race-intensity frown, sharp narrowed amber eyes, arms crossed compactly across chest.
Remember: exact same scale/style as Sheets 1-2, PURE transparent PNG, wide empty gutters, straight waist-up cut, zero text/lines/particles.
```

---

## Чек-лист сохранения после нарезки

После генерации скинь полученный PNG (или 3 PNG) сюда — нарежем и разложим по целевым путям:

- `game/assets/2d/portraits/furina/`
  - [ ] `neutral.png`
  - [ ] `happy.png`
  - [ ] `tense.png`
- `game/assets/2d/portraits/neuvillette/`
  - [ ] `neutral.png`
  - [ ] `happy.png`
  - [ ] `tense.png`
- `game/assets/2d/portraits/zhongli/`
  - [ ] `neutral.png`
  - [ ] `happy.png`
  - [ ] `tense.png`
