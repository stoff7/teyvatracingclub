/* ==========================================================================
   Teyvat Racing Club — Interactive Promo Landing Script
   ========================================================================== */

// Прямая ссылка на установщик Windows x64 в GitHub Releases
const DOWNLOAD_URL = "https://github.com/stoff7/teyvatracingclub/releases/download/v1.0.0/TeyvatRacingClub-Setup.exe";

const VN_SCENES = [
  {
    speaker: "Юрио",
    color: "#4FD1B5",
    location: "Паддок · Мондштадт",
    sprite: "assets/portraits/yurio_happy.webp",
    text: "Говорят, в этом сезоне на решётке девять наций и ни одной спокойной гонки. Ну что ж — проверим, кто быстрее ветра!"
  },
  {
    speaker: "Нин Гуан",
    color: "#E8A93B",
    location: "Лаунж Ли Юэ · Вечер перед стартом",
    sprite: "assets/portraits/ningguang_neutral.webp",
    text: "Контракт простой: скорость приносит очки, но титул выигрывают те, кто замечает чужие ошибки раньше стюардов."
  },
  {
    speaker: "Варка",
    color: "#C9D6F2",
    location: "Боксы Нод-Края · Шейкдаун",
    sprite: "assets/portraits/varka_tense.webp",
    text: "Держи руль крепче. За этим чемпионатом прячется кое-что покрупнее обычного кубка — и погода на трассах нам ещё аукнется."
  }
];

const CHARACTERS = [
  {
    id: "yurio",
    name: "Юрио",
    region: "Мондштадт",
    role: "Главная героиня · Пилот",
    color: "#4FD1B5",
    aura: "rgba(79, 209, 181, 0.28)",
    quote: "«Если на первом круге станет страшно — просто не отпускай газ. Ветер сам подскажет апекс.»",
    bio: "Талантливая дебютантка, оказавшаяся в самом центре первого объединённого Гран-при Тейвата. Тебе предстоит выбрать команду, сработаться с напарником и добраться до финала сезона.",
    emotions: [
      { key: "neutral", label: "Спокойствие", src: "assets/portraits/yurio_neutral.webp" },
      { key: "happy", label: "Улыбка", src: "assets/portraits/yurio_happy.webp" },
      { key: "tense", label: "Напряжение", src: "assets/portraits/yurio_tense.webp" }
    ]
  },
  {
    id: "ningguang",
    name: "Нин Гуан",
    region: "Ли Юэ",
    role: "Глава Scuderia Liyue Jade",
    color: "#E8A93B",
    aura: "rgba(232, 169, 59, 0.28)",
    quote: "«Каждая секунда на пит-стопе стоит целого состояния. Но репутация в паддоке — дороже.»",
    bio: "Руководительница самой богатой конюшни чемпионата. Просчитывает стратегию на три гонки вперёд и внимательно следит за каждым подписанным контрактом.",
    emotions: [
      { key: "neutral", label: "Спокойствие", src: "assets/portraits/ningguang_neutral.webp" },
      { key: "happy", label: "Улыбка", src: "assets/portraits/ningguang_happy.webp" },
      { key: "tense", label: "Напряжение", src: "assets/portraits/ningguang_tense.webp" }
    ]
  },
  {
    id: "zhongli",
    name: "Чжун Ли",
    region: "Ли Юэ",
    role: "Пилот · Ветеран паддока",
    color: "#E8A93B",
    aura: "rgba(232, 169, 59, 0.25)",
    quote: "«План прост: беречь резину, уважать контракт с трассой и дождаться своего круга.»",
    bio: "Живая легенда автоспорта с невероятным чувством ритма. Его спокойствие по тим-радио выручает даже тогда, когда стратегический мостик берёт паузу.",
    emotions: [
      { key: "neutral", label: "Спокойствие", src: "assets/portraits/zhongli_neutral.webp" },
      { key: "happy", label: "Улыбка", src: "assets/portraits/zhongli_happy.webp" },
      { key: "tense", label: "Напряжение", src: "assets/portraits/zhongli_tense.webp" }
    ]
  },
  {
    id: "neuvillette",
    name: "Нёвиллет",
    region: "Фонтейн",
    role: "Главный стюард ФИА",
    color: "#3FA9F5",
    aura: "rgba(63, 169, 245, 0.28)",
    quote: "«Вердикт будет вынесен строго по регламенту. Никакие эмоции не изменят телеметрию.»",
    bio: "Беспристрастный судья чемпионата. Следит за границами трассы, инцидентами в первом повороте и загадочными техническими новинками команд.",
    emotions: [
      { key: "neutral", label: "Спокойствие", src: "assets/portraits/neuvillette_neutral.webp" },
      { key: "happy", label: "Улыбка", src: "assets/portraits/neuvillette_happy.webp" },
      { key: "tense", label: "Напряжение", src: "assets/portraits/neuvillette_tense.webp" }
    ]
  },
  {
    id: "furina",
    name: "Фурина",
    region: "Фонтейн",
    role: "Босс Fontaine Silver Arrows",
    color: "#3FA9F5",
    aura: "rgba(63, 169, 245, 0.26)",
    quote: "«Гран-при — это грандиозный спектакль! И сегодня наш болид заслуживает стоячих оваций!»",
    bio: "Самый эмоциональный босс на пит-уолле. Каждое спорное решение судей превращается в театральный монолог, а за яркой подачей скрывается железная воля к победе.",
    emotions: [
      { key: "neutral", label: "Спокойствие", src: "assets/portraits/furina_neutral.webp" },
      { key: "happy", label: "Улыбка", src: "assets/portraits/furina_happy.webp" },
      { key: "tense", label: "Напряжение", src: "assets/portraits/furina_tense.webp" }
    ]
  },
  {
    id: "varka",
    name: "Варка",
    region: "Нод-Край",
    role: "Наставник · Глава экспедиции",
    color: "#C9D6F2",
    aura: "rgba(201, 214, 242, 0.25)",
    quote: "«Не верь красивым отчётам. Настоящую правду о болиде слышно только на торможении.»",
    bio: "Привёз на чемпионат загадочную команду с севера и взял над Юрио шефство. Знает о закулисной борьбе в паддоке куда больше, чем говорит вслух.",
    emotions: [
      { key: "neutral", label: "Спокойствие", src: "assets/portraits/varka_neutral.webp" },
      { key: "happy", label: "Улыбка", src: "assets/portraits/varka_happy.webp" },
      { key: "tense", label: "Напряжение", src: "assets/portraits/varka_tense.webp" }
    ]
  },
  {
    id: "kinich",
    name: "Кинич",
    region: "Натлан",
    role: "Фаворит · Red Boar Racing",
    color: "#F0643C",
    aura: "rgba(240, 100, 60, 0.28)",
    quote: "«Держись за мной, напарница. Услышишь «ТУТУТУТУ» в эфире — значит, я снова впереди.»",
    bio: "Хладнокровный лидер действующих чемпионов. Безупречный темп в квалификации и молниеносные обгоны на прямых превращают каждую дуэль с ним в испытание.",
    emotions: [
      { key: "tense", label: "Боевой настрой", src: "assets/portraits/kinich_tense.webp" }
    ]
  },
  {
    id: "mavuika",
    name: "Мавуика",
    region: "Натлан",
    role: "Босс Red Boar Racing",
    color: "#F0643C",
    aura: "rgba(240, 100, 60, 0.30)",
    quote: "«Огонь любит скорость. Выходи на трассу так, чтобы зрители запомнили каждый круг!»",
    bio: "Харизматичная руководительница самых грозных соперников сезона. Заряжает команду азартом и никогда не боится рискованных решений.",
    emotions: [
      { key: "happy", label: "Азарт", src: "assets/portraits/mavuika_happy.webp" }
    ]
  }
];

const TEAMS = [
  {
    id: "barbatos_williams",
    nation: "Мондштадт",
    accent: "#4FD1B5",
    name: "Barbatos Williams GP",
    boss: "Венти",
    lead: "Дилюк",
    desc: "Легендарная конюшня со старейшей историей. Болид заточен под максимальную скорость на прямых ветрах Мондштадта.",
    stats: { speed: 9, downforce: 6, tire_care: 7, ers: 7 }
  },
  {
    id: "liyue_jade",
    nation: "Ли Юэ",
    accent: "#E8A93B",
    name: "Scuderia Liyue Jade",
    boss: "Нин Гуан",
    lead: "Чжун Ли",
    desc: "Самая богатая команда паддока. Могучий двигатель и мудрость ветерана Чжун Ли — плюс фирменное «We are checking...».",
    stats: { speed: 9, downforce: 8, tire_care: 6, ers: 8 }
  },
  {
    id: "narukami_electro",
    nation: "Инадзума",
    accent: "#A97CF5",
    name: "Narukami Electro Racing",
    boss: "Райдэн Эи",
    lead: "Камисато Аято",
    desc: "Электро-установка мгновенного отклика и блестящий баланс в быстрых связках. Особенно опасны под дождём.",
    stats: { speed: 7, downforce: 8, tire_care: 8, ers: 9 }
  },
  {
    id: "akademiya_green",
    nation: "Сумеру (Лес)",
    accent: "#7BC74D",
    name: "Akademiya Green GP",
    boss: "Нахида",
    lead: "Аль-Хайтам",
    desc: "Учёные Даршана просчитали деградацию резины до миллиметра — короли длинных отрезков и бережного темпа.",
    stats: { speed: 6, downforce: 8, tire_care: 10, ers: 9 }
  },
  {
    id: "deshret_papaya",
    nation: "Сумеру (Пустыня)",
    accent: "#D9A45B",
    name: "Deshret Papaya Racing",
    boss: "Сайно",
    lead: "Сайно",
    desc: "Быстрая оранжевая ракета из песков: каламбуры на каждый обгон и бури прямо посреди заезда.",
    stats: { speed: 8, downforce: 8, tire_care: 8, ers: 7 }
  },
  {
    id: "fontaine_arrows",
    nation: "Фонтейн",
    accent: "#3FA9F5",
    name: "Fontaine Silver Arrows",
    boss: "Фурина",
    lead: "Ризли",
    desc: "Театральный лоск и феноменальная прижимная сила. Идеальны в техничных поворотах под пристальным взглядом стюардов.",
    stats: { speed: 7, downforce: 10, tire_care: 8, ers: 8 }
  },
  {
    id: "red_boar",
    nation: "Натлан",
    accent: "#F0643C",
    name: "Red Boar Racing",
    boss: "Мавуика",
    lead: "Кинич",
    desc: "Действующие фавориты чемпионата. Безумный разгон, мощный DRS и пугающее «ТУТУТУТУ» в зеркалах заднего вида.",
    stats: { speed: 9, downforce: 9, tire_care: 7, ers: 9 }
  },
  {
    id: "fatui_haas",
    nation: "Снежная",
    accent: "#9ED8F0",
    name: "Fatui Haas-Motors",
    boss: "Панталоне",
    lead: "Тарталья",
    desc: "Брутальный характер и смелые атаки в первом повороте. Панталоне считает каждую мору за сбитые передние крылья.",
    stats: { speed: 8, downforce: 7, tire_care: 6, ers: 8 }
  },
  {
    id: "nodkrai_gp",
    nation: "Нод-Край",
    accent: "#C9D6F2",
    name: "Nod-Krai Expedition GP",
    boss: "Варка",
    lead: "Флинс",
    desc: "Сенсация сезона из северной экспедиции с загадочным мотором, к которому у Нёвиллета есть немало вопросов.",
    stats: { speed: 8, downforce: 8, tire_care: 8, ers: 8 }
  }
];

const TRACKS = [
  {
    short: "Мондштадт",
    region: "Мондштадт",
    name: "Гран-при Мондштадта — Трасса Соколиных ветров",
    img: "assets/backgrounds/track_mondstadt.webp",
    desc: "Старт сезона среди ветряных мельниц и открытых скоростных прямых. Здесь пройдёт первый шейкдаун и дебютная гонка."
  },
  {
    short: "Ли Юэ",
    region: "Ли Юэ",
    name: "Гран-при Ли Юэ — Гавань Нефрита",
    img: "assets/backgrounds/track_liyue.webp",
    desc: "Золотые огни порта, резкие торможения у набережной и длинная стартовая прямая для рискованных обгонов с DRS."
  },
  {
    short: "Инадзума",
    region: "Инадзума",
    name: "Гран-при Инадзумы — Остров Наруками",
    img: "assets/backgrounds/track_inazuma.webp",
    desc: "Узкие связки поворотов на фоне грозового неба. Дождевые шины и тонкое чувство баланса здесь решают всё."
  },
  {
    short: "Сумеру · Лес",
    region: "Сумеру (Лес)",
    name: "Гран-при Сумеру: Лес — Зелёная дуга",
    img: "assets/backgrounds/track_sumeru_forest.webp",
    desc: "Плавные скоростные дуги среди тропических куполов и деревьев. Побеждает тот, кто лучше всех сохранит резину."
  },
  {
    short: "Пустыня",
    region: "Сумеру (Пустыня)",
    name: "Гран-при Сумеру: Пустыня — Дюны Дешрета",
    img: "assets/backgrounds/track_sumeru_desert.webp",
    desc: "Раскалённый асфальт, песчаная дымка и внезапные порывы ветра, испытывающие охлаждение силовой установки."
  },
  {
    short: "Фонтейн",
    region: "Фонтейн",
    name: "Гран-при Фонтейна — Бульвар Кур-де-Фонтейн",
    img: "assets/backgrounds/track_fontaine.webp",
    desc: "Элегантная городская трасса с акведуками и жёсткими границами трека под неусыпным контролем стюардов."
  },
  {
    short: "Натлан",
    region: "Натлан",
    name: "Гран-при Натлана — Кольцо Священного Пламени",
    img: "assets/backgrounds/track_natlan.webp",
    desc: "Перепады высот, вулканический горизонт и бескомпромиссный темп — один из самых драматичных этапов сезона."
  },
  {
    short: "Снежная",
    region: "Снежная",
    name: "Гран-при Снежной — Дворец Заполярья",
    img: "assets/backgrounds/track_snezhnaya.webp",
    desc: "Ледяной воздух, скользкий держак и предфинальная дуэль, где каждая ошибка в тактике стоит подиума."
  },
  {
    short: "Нод-Край",
    region: "Нод-Край",
    name: "Гран-при Нод-Края — Северный рубеж",
    img: "assets/backgrounds/track_nodkrai.webp",
    desc: "Кульминация чемпионата на краю света под северным сиянием. Здесь решится судьба кубка и главной тайны паддока."
  }
];

/* Helpers */
const $ = (sel) => document.querySelector(sel);

const _swapTokens = new WeakMap();

async function swapImage(imgEl, src, alt, onSwap) {
  if (!imgEl) return;
  const token = (_swapTokens.get(imgEl) || 0) + 1;
  _swapTokens.set(imgEl, token);

  imgEl.classList.add("swapping");

  const preload = new Image();
  preload.src = src;
  try {
    await preload.decode();
  } catch {
    // Fallback if decode fails or image is already broken; still update src
  }

  if (_swapTokens.get(imgEl) !== token) return;
  imgEl.src = src;
  if (alt !== undefined) imgEl.alt = alt;
  if (onSwap) onSwap();
  imgEl.classList.remove("swapping");
}

function showToast(message) {
  const toast = $("#toast");
  if (!toast) return;
  toast.textContent = message;
  toast.classList.add("show");
  clearTimeout(showToast._t);
  showToast._t = setTimeout(() => toast.classList.remove("show"), 3600);
}

/* Header scroll & mobile nav */
function initHeader() {
  const header = $("#siteHeader");
  const toggle = $("#navToggle");
  const mobile = $("#navMobile");

  const onScroll = () => {
    header.classList.toggle("scrolled", window.scrollY > 40);
  };
  onScroll();
  window.addEventListener("scroll", onScroll, { passive: true });

  if (toggle && mobile) {
    toggle.addEventListener("click", () => {
      const open = mobile.classList.toggle("open");
      toggle.setAttribute("aria-expanded", String(open));
      mobile.setAttribute("aria-hidden", String(!open));
    });

    mobile.querySelectorAll("a").forEach((a) => {
      a.addEventListener("click", () => {
        mobile.classList.remove("open");
        toggle.setAttribute("aria-expanded", "false");
        mobile.setAttribute("aria-hidden", "true");
      });
    });

    window.addEventListener("resize", () => {
      if (window.innerWidth > 920 && mobile.classList.contains("open")) {
        mobile.classList.remove("open");
        toggle.setAttribute("aria-expanded", "false");
        mobile.setAttribute("aria-hidden", "true");
      }
    });
  }
}

/* Hero golden sparks */
function initParticles() {
  const container = $("#heroParticles");
  if (!container) return;
  const count = 18;
  for (let i = 0; i < count; i++) {
    const p = document.createElement("span");
    p.className = "particle";
    const size = 2 + Math.random() * 4;
    p.style.width = `${size}px`;
    p.style.height = `${size}px`;
    p.style.left = `${8 + Math.random() * 86}%`;
    p.style.bottom = `${-4 + Math.random() * 55}%`;
    p.style.animationDuration = `${6 + Math.random() * 9}s`;
    p.style.animationDelay = `${Math.random() * 8}s`;
    container.appendChild(p);
  }
}

/* Interactive Mini-VN Preview */
function initVnPreview() {
  const card = $("#vnPreview");
  const sprite = $("#vnPreviewSprite");
  const plate = $("#vnSpeakerPlate");
  const text = $("#vnDialogueText");
  const loc = $("#vnPreviewLocation");
  const counter = $("#vnPreviewCounter");
  if (!card) return;

  let index = 0;

  const render = (animate = false) => {
    const s = VN_SCENES[index];
    const updateText = () => {
      plate.textContent = s.speaker;
      plate.style.borderColor = s.color;
      text.textContent = s.text;
      loc.textContent = s.location;
      counter.textContent = `${index + 1} / ${VN_SCENES.length}`;
    };

    if (animate) {
      swapImage(sprite, s.sprite, s.speaker, updateText);
    } else {
      sprite.src = s.sprite;
      sprite.alt = s.speaker;
      updateText();
    }
  };

  const next = () => {
    index = (index + 1) % VN_SCENES.length;
    render(true);
  };

  card.addEventListener("click", next);
  card.addEventListener("keydown", (e) => {
    if (e.key === "Enter" || e.key === " ") {
      e.preventDefault();
      next();
    }
  });

  render(false);
}

/* Character Showcase */
function initCharacters() {
  const stageBg = $("#charStageBg");
  const region = $("#charRegion");
  const role = $("#charRole");
  const name = $("#charName");
  const quote = $("#charQuote");
  const bio = $("#charBio");
  const emotionsWrap = $("#charEmotions");
  const portrait = $("#charPortraitImg");
  const showcase = $("#charShowcase");
  const ribbon = $("#charRibbon");
  if (!ribbon) return;

  let activeCharIndex = 0;
  let activeEmoIndex = 0;

  const setPortrait = (src, alt, animate = true) => {
    if (!animate) {
      portrait.src = src;
      portrait.alt = alt;
      return;
    }
    swapImage(portrait, src, alt);
  };

  const renderEmotions = (ch) => {
    emotionsWrap.innerHTML = "";
    ch.emotions.forEach((emo, i) => {
      const btn = document.createElement("button");
      btn.type = "button";
      btn.className = `emo-btn${i === activeEmoIndex ? " active" : ""}`;
      btn.setAttribute("aria-pressed", String(i === activeEmoIndex));
      btn.textContent = emo.label;
      btn.addEventListener("click", () => {
        activeEmoIndex = i;
        emotionsWrap.querySelectorAll(".emo-btn").forEach((b, bi) => {
          b.classList.toggle("active", bi === i);
          b.setAttribute("aria-pressed", String(bi === i));
        });
        setPortrait(emo.src, `${ch.name} — ${emo.label}`, true);
      });
      emotionsWrap.appendChild(btn);
    });
  };

  const selectChar = (idx, animate = true) => {
    activeCharIndex = idx;
    activeEmoIndex = 0;
    const ch = CHARACTERS[idx];

    showcase.style.setProperty("--active-accent", ch.color);
    showcase.style.setProperty("--active-accent-soft", ch.aura);
    stageBg.style.background = `radial-gradient(circle at 72% 45%, ${ch.aura} 0%, transparent 52%)`;

    region.textContent = ch.region;
    role.textContent = ch.role;
    name.textContent = ch.name;
    quote.textContent = ch.quote;
    bio.textContent = ch.bio;

    renderEmotions(ch);
    setPortrait(ch.emotions[0].src, ch.name, animate);

    ribbon.querySelectorAll(".char-tab").forEach((t, ti) => {
      t.classList.toggle("active", ti === idx);
      t.setAttribute("aria-pressed", String(ti === idx));
    });
  };

  CHARACTERS.forEach((ch, idx) => {
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "char-tab";
    btn.setAttribute("aria-pressed", String(idx === 0));
    btn.style.setProperty("--tab-color", ch.color);
    btn.innerHTML = `
      <span class="char-tab-thumb">
        <img src="${ch.emotions[0].src}" alt="${ch.name}" loading="lazy" />
      </span>
      <span class="char-tab-name">${ch.name}</span>
    `;
    btn.addEventListener("click", () => selectChar(idx, true));
    ribbon.appendChild(btn);
  });

  selectChar(0, false);
}

/* 9 Teams Grid */
function initTeams() {
  const grid = $("#teamsGrid");
  if (!grid) return;

  TEAMS.forEach((t) => {
    const card = document.createElement("article");
    card.className = "team-card";
    card.style.setProperty("--team-accent", t.accent);

    card.innerHTML = `
      <div class="team-head">
        <div class="team-logo-wrap">
          <img src="assets/logos/${t.id}.webp" alt="Эмблема ${t.name}" loading="lazy" />
        </div>
        <div>
          <span class="team-nation">${t.nation}</span>
          <h3 class="team-name">${t.name}</h3>
        </div>
      </div>
      <div class="team-roster">
        <span>Босс: <strong>${t.boss}</strong></span>
        <span>Лидер: <strong>${t.lead}</strong></span>
      </div>
      <p class="team-desc">${t.desc}</p>
      <div class="team-stats">
        ${renderStatRow("Скорость", t.stats.speed)}
        ${renderStatRow("Прижим", t.stats.downforce)}
        ${renderStatRow("Резина", t.stats.tire_care)}
        ${renderStatRow("ERS", t.stats.ers)}
      </div>
    `;
    grid.appendChild(card);
  });
}

function renderStatRow(label, value) {
  return `
    <div class="stat-row">
      <span>${label}</span>
      <div class="stat-bar"><span style="width: ${value * 10}%"></span></div>
      <span class="stat-val">${value}</span>
    </div>
  `;
}

/* 9 Tracks Carousel */
function initTracks() {
  const img = $("#trackImg");
  const pill = $("#trackStagePill");
  const region = $("#trackRegionPill");
  const name = $("#trackName");
  const desc = $("#trackDesc");
  const selector = $("#trackSelector");
  const prev = $("#trackPrev");
  const next = $("#trackNext");
  if (!selector) return;

  let index = 0;

  const preloadNeighbors = (idx) => {
    const nextIdx = (idx + 1) % TRACKS.length;
    const prevIdx = (idx + TRACKS.length - 1) % TRACKS.length;
    [nextIdx, prevIdx].forEach((ni) => {
      const p = new Image();
      p.src = TRACKS[ni].img;
    });
  };

  const select = (idx, animate = true) => {
    index = (idx + TRACKS.length) % TRACKS.length;
    const t = TRACKS[index];

    const updateText = () => {
      pill.textContent = `ЭТАП ${String(index + 1).padStart(2, "0")} / 09`;
      region.textContent = t.region;
      name.textContent = t.name;
      desc.textContent = t.desc;
    };

    if (animate) {
      swapImage(img, t.img, t.name, updateText);
    } else {
      img.src = t.img;
      img.alt = t.name;
      updateText();
    }

    preloadNeighbors(index);

    selector.querySelectorAll(".track-chip").forEach((c, ci) => {
      c.classList.toggle("active", ci === index);
      c.setAttribute("aria-pressed", String(ci === index));
    });
  };

  TRACKS.forEach((t, idx) => {
    const btn = document.createElement("button");
    btn.type = "button";
    btn.className = "track-chip";
    btn.setAttribute("aria-pressed", String(idx === 0));
    btn.innerHTML = `
      <span>${String(idx + 1).padStart(2, "0")}</span>
      <strong>${t.short}</strong>
    `;
    btn.addEventListener("click", () => select(idx, true));
    selector.appendChild(btn);
  });

  prev.addEventListener("click", () => select(index - 1, true));
  next.addEventListener("click", () => select(index + 1, true));

  select(0, false);
}

/* Download Button */
function initDownload() {
  const btn = $("#downloadBtn");
  if (!btn) return;
  btn.href = DOWNLOAD_URL;

  btn.addEventListener("click", (e) => {
    if (DOWNLOAD_URL === "#download-link") {
      e.preventDefault();
      showToast("Финальный установщик скоро появится — загляни сюда чуть позже!");
    }
  });
}

/* Scroll reveal */
function initReveal() {
  const els = document.querySelectorAll(".reveal");
  if (!("IntersectionObserver" in window)) {
    els.forEach((el) => el.classList.add("visible"));
    return;
  }

  const io = new IntersectionObserver(
    (entries) => {
      entries.forEach((entry) => {
        if (entry.isIntersecting) {
          entry.target.classList.add("visible");
          io.unobserve(entry.target);
        }
      });
    },
    { threshold: 0.05, rootMargin: "0px 0px -16px 0px" }
  );

  els.forEach((el) => io.observe(el));
}

document.addEventListener("DOMContentLoaded", () => {
  initHeader();
  initParticles();
  initVnPreview();
  initCharacters();
  initTeams();
  initTracks();
  initDownload();
  initReveal();
});
