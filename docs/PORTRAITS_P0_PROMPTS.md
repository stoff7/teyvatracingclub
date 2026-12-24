# Промпты для следующих 9 ассетов — P0-портреты (`yurio`, `ningguang`, `varka`)

> **Почему именно эти 9 файлов:** в сценариях `game/data/dialogues/*.json` эти 3 главных героя дают **101 из 177** появлений портретов (~57% всей визуальной новеллы):
> - `yurio` (47 реплик) — `neutral`, `happy`, `tense`
> - `ningguang` (34 реплики) — `neutral`, `happy`, `tense`
> - `varka` (20 реплик) — `neutral`, `happy`, `tense`
>
> **Целевые пути:** `game/assets/2d/portraits/<char_id>/<emotion>.png` (прозрачный RGBA PNG, целевой размер при нарезке ~`1024 × 1536 px` или вертикальный спрайт по пояс).
>
> **Что вшито в промпт для лёгкой автоматической нарезки:**
> - Строгая **невидимая** сетка `3×3` (или `1×3` в Варианте Б) на вертикальном холсте `2:3` (`1024×1536`);
> - Широкие пустые прозрачные поля (`12–15%`) между каждой колонкой и строкой — спрайты не касаются друг друга и краёв;
> - Чёткий прямой горизонтальный срез по пояс над нижним краем каждой ячейки;
> - Компактная укладка волос, плащей и рук в пределах ширины плеч;
> - **Никаких** линий сетки, рамок, подписей и **никаких** летающих частиц/искр/лепестков вокруг — каждый из 9 портретов остаётся одним связным силуэтом на чистом прозрачном фоне.

---

## Вариант А — 1 картинка (3×3 лист, все 9 портретов сразу)

Скопируй и отправь этот промпт одним сообщением в ChatGPT в браузере:

```text
Create a vertical 2:3 sprite sheet (1024x1536) containing an exact invisible 3 columns x 3 rows grid (9 isolated waist-up anime visual novel character portraits) for a Genshin-inspired Formula 1 racing game ("Teyvat Racing Club").

CRITICAL SLICING & TRANSPARENCY RULES (MUST OBEY STRICTLY):
- Background: PURE TRANSPARENT PNG background (alpha = 0 everywhere around the characters). NO painted checkerboard pattern, NO colored backdrop, NO gradients, NO floor shadows, NO outer drop shadow.
- Strict invisible 3x3 grid: 3 columns wide x 3 rows tall. Center each character cleanly inside its own cell.
- Wide empty gutters: Leave at least 12-15% empty transparent margin separating every row and every column, and generous transparent padding from the outer edges of the image. ZERO overlap and ZERO touching between cells.
- Clean waist-up cut: End every sprite with a crisp, straight horizontal cut at waist level just above the bottom margin of its cell (not fading out, not ragged).
- Compact silhouettes: Keep hair, coats, sleeves, elbows, and hands tucked neatly within shoulder width so NO limb, hairpin, or hair strand sticks out into an adjacent cell.
- Single contiguous shape per cell: NO grid lines, NO borders, NO dividing boxes, NO text/names/numbers, NO floating sparkles, petals, dust, wind wisps, aura effects, or detached floating objects anywhere.

ART STYLE & CONSISTENCY:
- Unified modern high-budget anime visual novel character art inspired by Genshin Impact illustrations: crisp cel-shaded linework, vibrant clean anime lighting, expressive eyes, sharp contrast that reads cleanly against dark glass UI panels.
- Within EACH row (3 columns), keep the exact same face, hairstyle, proportions, camera distance, and outfit — ONLY change facial expression and subtle hand/shoulder pose across the 3 columns.

ROW 1 — YURIO (Lumine-inspired rookie F1 driver):
- Design: Short golden-blonde bob haircut with two white Inteyvat-style hair flowers pinned on the left side, bright golden-amber eyes, youthful determined rookie look. Wearing a sleek white-and-sky-cyan F1 racing suit with subtle gold star-motif trim (collar slightly unzipped, dark navy undershirt, fitted racing gloves, team-neutral design).
- Cell (Row 1, Col 1 - neutral): Calm confident rookie half-smile, relaxed upright posture, looking at viewer.
- Cell (Row 1, Col 2 - happy): Bright joyful triumphant smile, eyes sparkling, one gloved hand lightly raised near chest in an upbeat gesture (kept compact inside shoulder width).
- Cell (Row 1, Col 3 - tense): Furrowed brows, serious focused frown, intense race-start grit.

ROW 2 — NINGGUANG (F1 Championship Commissioner & Liyue mogul):
- Design: Long flowing platinum-white hair neatly gathered behind her back with ornate gold hairpin and compact red-gold tassel (kept tucked close to shoulders), sharp crimson-amber eyes, regal aristocratic poise. Wearing a tailored white, imperial-gold, and crimson F1 paddock executive coat/blazer over high-collar vest, subtle geometric Liyue gold trim and a sleek VIP paddock pass lanyard.
- Cell (Row 2, Col 1 - neutral): Poised regal composure, subtle knowing half-smile, composed upright stance.
- Cell (Row 2, Col 2 - happy): Pleased aristocratic smile, confident amused gaze, slight elegant head tilt.
- Cell (Row 2, Col 3 - tense): Sharp narrowed eyes, stern commanding frown, intimidating executive negotiation glare.

ROW 3 — VARKA (Grand Master & Nod-Krai Expedition GP team principal):
- Design: Tall broad-shouldered charismatic veteran captain (mature handsome man), tousled ash-blond/platinum hair, keen ice-blue eyes, subtle small scar, rugged dark slate-steel (#334155) and aurora-cyan (#38BDF8) fur-trimmed northern expedition F1 pit-wall team jacket over a tactical charcoal racing pullover, slim comms headset resting around his neck.
- Cell (Row 3, Col 1 - neutral): Steady relaxed smirk, confident hands-on-hips or relaxed pit-wall stance (elbows tucked compactly).
- Cell (Row 3, Col 2 - happy): Hearty warm laugh / broad triumphant grin, lively relaxed shoulders.
- Cell (Row 3, Col 3 - tense): Stern serious scowl, intense lowered brow, arms crossed compactly in front of chest.

Generate one clean transparent PNG 3x3 sprite sheet with all 9 waist-up portraits strictly aligned inside their invisible grid cells.
```

---

## Вариант Б — повышенное разрешение (3 картинки `1×3`, по 1 персонажу на лист)

Если на общем `3×3` листе лица или мелкие детали окажутся слишком мелкими, сделай 3 отдельных широких листа `3:2` (`1536×1024`) **в одном чате** — каждый портрет получит в ~2 раза больше пикселей (`~512×1024`), а резать строку `1×3` ещё проще.

### Шаг 0 (отправить первым сообщением в новый чат)

```text
You are a senior anime character artist creating 3 matching 1x3 horizontal sprite sheets (3 landscape images total, one character per image) for a Genshin-inspired F1 visual novel ("Teyvat Racing Club").

STRICT RULES FOR EVERY 1x3 SHEET:
- Format: Landscape 3:2 (1536x1024), PURE TRANSPARENT PNG background (alpha = 0 everywhere around characters; NO checkerboard, NO backdrop color, NO shadows).
- Layout: Exact invisible 3 columns x 1 row grid (left = neutral, center = happy, right = tense). Leave at least 12% empty transparent gutter between columns and around all outer edges.
- Clean waist-up cut: Crisp straight horizontal cut at waist level above the bottom edge. Keep hair, sleeves, and arms tucked compactly inside shoulder width so cells NEVER touch or overlap.
- Single contiguous silhouette per cell: NO grid lines, NO borders, NO text/labels, NO floating particles, sparkles, petals, or detached objects.
- Art style: Modern high-budget anime visual novel sprites inspired by Genshin Impact art direction, crisp cel-shaded linework, vibrant lighting for dark glass UI. Same face, hairstyle, outfit, and scale across all 3 poses.

Reply "Ready" and wait for Sheet 1/3.
```

### Лист 1/3 — `yurio` (`neutral`, `happy`, `tense`)

```text
Create Sheet 1/3 (3:2 landscape transparent PNG, 1x3 invisible grid) for YURIO (Lumine-inspired rookie F1 driver):
- Design: Short golden-blonde bob haircut with two white Inteyvat-style flowers pinned on the left side, bright golden-amber eyes, sleek white-and-sky-cyan F1 racing suit with subtle gold star-motif trim (collar slightly unzipped, dark navy undershirt, fitted racing gloves, team-neutral).
- Left (neutral): Calm confident rookie half-smile, relaxed upright posture.
- Center (happy): Bright joyful triumphant smile, gloved hand lightly raised near chest inside shoulder width.
- Right (tense): Furrowed brows, focused determined frown, race-start intensity.
Remember: PURE transparent PNG, wide empty gutters between the 3 poses, straight waist-up cut, zero text/lines/particles.
```

### Лист 2/3 — `ningguang` (`neutral`, `happy`, `tense`)

```text
Create Sheet 2/3 (3:2 landscape transparent PNG, 1x3 invisible grid) for NINGGUANG (F1 Championship Commissioner & Liyue mogul):
- Design: Long flowing platinum-white hair neatly styled behind shoulders with gold hairpins and compact red-gold tassel (tucked within shoulder width), sharp crimson-amber eyes, tailored white, imperial-gold, and crimson F1 paddock executive coat/blazer with subtle Liyue geometric gold trim and VIP paddock lanyard.
- Left (neutral): Poised regal composure, subtle knowing half-smile.
- Center (happy): Pleased aristocratic smile, amused confident gaze.
- Right (tense): Sharp narrowed eyes, stern commanding frown, executive negotiation glare.
Remember: exact same scale/style as Sheet 1/3, PURE transparent PNG, wide empty gutters, straight waist-up cut, zero text/lines/particles.
```

### Лист 3/3 — `varka` (`neutral`, `happy`, `tense`)

```text
Create Sheet 3/3 (3:2 landscape transparent PNG, 1x3 invisible grid) for VARKA (Grand Master & Nod-Krai Expedition GP team principal):
- Design: Tall broad-shouldered charismatic veteran captain (mature handsome man), tousled ash-blond/platinum hair, keen ice-blue eyes, subtle small scar, rugged dark slate-steel (#334155) and aurora-cyan (#38BDF8) fur-trimmed northern expedition F1 pit-wall jacket over tactical charcoal pullover, slim comms headset around neck.
- Left (neutral): Steady relaxed smirk, confident pit-wall stance with elbows tucked in.
- Center (happy): Hearty warm laugh / broad triumphant grin.
- Right (tense): Stern serious scowl, lowered focused brow, arms crossed compactly across chest.
Remember: exact same scale/style as Sheets 1-2, PURE transparent PNG, wide empty gutters, straight waist-up cut, zero text/lines/particles.
```

---

## Чек-лист сохранения после нарезки

После генерации просто скинь полученный PNG (или 3 PNG) в чат — нарежем и положим по целевым путям:

- `game/assets/2d/portraits/yurio/`
  - [ ] `neutral.png`
  - [ ] `happy.png`
  - [ ] `tense.png`
- `game/assets/2d/portraits/ningguang/`
  - [ ] `neutral.png`
  - [ ] `happy.png`
  - [ ] `tense.png`
- `game/assets/2d/portraits/varka/`
  - [ ] `neutral.png`
  - [ ] `happy.png`
  - [ ] `tense.png`
