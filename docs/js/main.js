(() => {
  'use strict';

  const $ = (selector, root = document) => root.querySelector(selector);
  const $$ = (selector, root = document) => Array.from(root.querySelectorAll(selector));
  const prefersReduced = window.matchMedia('(prefers-reduced-motion: reduce)');
  const WORDS = ['we', 'are', 'golden', 'in', 'the', 'afterglow'];

  /* ------------------------------------------------------------------------
     Navigation, reveal on scroll, download toast
     ------------------------------------------------------------------------ */
  const nav = $('#nav');
  const syncNav = () => nav.classList.toggle('is-scrolled', window.scrollY > 24);
  window.addEventListener('scroll', syncNav, { passive: true });
  syncNav();

  const revealObserver = new IntersectionObserver((entries) => {
    entries.forEach((entry) => {
      if (entry.isIntersecting) {
        entry.target.classList.add('is-visible');
        revealObserver.unobserve(entry.target);
      }
    });
  }, { threshold: 0.1, rootMargin: '0px 0px -5% 0px' });
  $$('.reveal').forEach((el) => revealObserver.observe(el));

  const toast = $('#toast');
  let toastTimer = 0;
  const showToast = (message) => {
    toast.textContent = message;
    toast.classList.add('is-shown');
    window.clearTimeout(toastTimer);
    toastTimer = window.setTimeout(() => toast.classList.remove('is-shown'), 4000);
  };
  $$('[data-download]').forEach((link) => {
    link.addEventListener('click', () => {
      showToast('Download started. Look for NotchPlayer-0.1.0-macOS.zip in your Downloads folder.');
    });
  });

  /* ------------------------------------------------------------------------
     Hero desktop: island states, pages, transport, desktop lyric
     ------------------------------------------------------------------------ */
  const heroIsland = $('#heroIsland');
  const heroDesktop = $('#heroDesktop');
  const heroPlay = $('#heroPlay');
  const heroTime = $('#heroTime');
  const heroProgress = $('#heroProgress');
  const heroWords = $$('#heroLyric [data-hero-w]');

  let islandState = 'open';
  let islandPage = 'now';
  let heroPlaying = true;
  let heroPosition = 84;
  const heroDuration = 222;
  let peekTimer = 0;
  let heroTickerTimer = 0;

  const formatClock = (seconds) => {
    const whole = Math.max(0, Math.round(seconds));
    return `${Math.floor(whole / 60)}:${String(whole % 60).padStart(2, '0')}`;
  };

  const syncIslandState = () => {
    heroIsland.classList.toggle('is-open', islandState === 'open');
    heroIsland.classList.toggle('is-peek', islandState === 'peek');
    heroIsland.classList.toggle('is-collapsed', islandState === 'collapsed');
    const open = islandState === 'open';
    $$('.island-switch-btn', heroIsland).forEach((button) => {
      button.tabIndex = open ? 0 : -1;
    });
    heroIsland.querySelectorAll('.island-page button').forEach((button) => {
      button.tabIndex = open ? 0 : -1;
    });
  };

  const setHeroPage = (page) => {
    islandPage = page;
    heroIsland.dataset.page = page;
    $$('.island-switch-btn', heroIsland).forEach((button) => {
      const active = button.dataset.islandPage === page;
      button.classList.toggle('is-active', active);
      button.setAttribute('aria-pressed', String(active));
    });
    $$('.island-page', heroIsland).forEach((panel) => {
      panel.classList.toggle('is-active', panel.dataset.islandPanel === page);
    });
  };

  const paintHeroProgress = () => {
    heroTime.textContent = formatClock(heroPosition);
    heroProgress.style.width = `${(heroPosition / heroDuration) * 100}%`;
  };
  paintHeroProgress();

  window.setInterval(() => {
    if (!heroPlaying) return;
    heroPosition = (heroPosition + 1) % heroDuration;
    paintHeroProgress();
  }, 1000);

  heroIsland.addEventListener('mouseenter', () => {
    if (islandState === 'open') return;
    window.clearTimeout(peekTimer);
    peekTimer = window.setTimeout(() => {
      if (islandState === 'collapsed') {
        islandState = 'peek';
        syncIslandState();
      }
    }, 70);
  });

  heroIsland.addEventListener('mouseleave', () => {
    window.clearTimeout(peekTimer);
    if (islandState === 'peek') {
      islandState = 'collapsed';
      syncIslandState();
    }
  });

  heroIsland.addEventListener('click', (event) => {
    event.stopPropagation();
    const pageButton = event.target.closest('.island-switch-btn');
    if (pageButton) {
      setHeroPage(pageButton.dataset.islandPage);
      return;
    }
    if (event.target.closest('#heroPlay')) {
      heroPlaying = !heroPlaying;
      heroIsland.classList.toggle('is-paused', !heroPlaying);
      heroPlay.setAttribute('aria-pressed', String(heroPlaying));
      heroPlay.setAttribute('aria-label', heroPlaying ? 'Pause' : 'Play');
      return;
    }
    const transport = event.target.closest('.island-ctl');
    if (transport) {
      if (transport.getAttribute('aria-label') === 'Previous track') {
        heroPosition = 0;
      } else {
        heroPosition = Math.min(heroDuration - 1, heroPosition + 30);
      }
      paintHeroProgress();
      return;
    }
    if (islandState !== 'open') {
      window.clearTimeout(peekTimer);
      islandState = 'open';
      syncIslandState();
    }
  });

  heroIsland.addEventListener('keydown', (event) => {
    if (event.key === 'Escape' && islandState === 'open') {
      islandState = 'collapsed';
      syncIslandState();
    }
  });

  heroDesktop.addEventListener('click', (event) => {
    if (!heroIsland.contains(event.target) && islandState === 'open') {
      islandState = 'collapsed';
      syncIslandState();
    }
  });

  syncIslandState();
  setHeroPage('now');

  // Desktop lyric: cycles word by word, mirroring the Lines style.
  const startHeroLyric = () => {
    window.clearTimeout(heroTickerTimer);
    if (prefersReduced.matches) {
      heroWords.forEach((word) => {
        word.classList.add('is-sung');
        word.classList.remove('is-on');
      });
      return;
    }
    let index = 0;
    const step = () => {
      heroWords.forEach((word, i) => {
        word.classList.toggle('is-sung', i < index);
        word.classList.toggle('is-on', i === index);
      });
      if (index < heroWords.length - 1) {
        index += 1;
        heroTickerTimer = window.setTimeout(step, 560);
      } else {
        heroTickerTimer = window.setTimeout(() => {
          index = 0;
          step();
        }, 2600);
      }
    };
    step();
  };
  startHeroLyric();

  /* ------------------------------------------------------------------------
     Island lab: Classic / Floating shape switcher
     ------------------------------------------------------------------------ */
  const labIsland = $('#labIsland');
  const labChip = $('#labChip');
  const shapeDesc = $('#shapeDesc');
  const SHAPES = {
    classic: {
      desc: 'Round the notch, from the top edge. On a Mac without a notch, it becomes a bar at the top edge.',
      chip: 'Classic / open card',
    },
    floating: {
      desc: 'An oval just under the top, like on iPhone. It hangs free of the menu bar with soft, fully rounded ends.',
      chip: 'Floating / open card',
    },
  };
  $$('[data-shape]').forEach((button) => {
    button.addEventListener('click', () => {
      const shape = button.dataset.shape;
      $$('[data-shape]').forEach((other) => {
        const active = other === button;
        other.classList.toggle('is-active', active);
        other.setAttribute('aria-pressed', String(active));
      });
      labIsland.classList.toggle('is-floating', shape === 'floating');
      shapeDesc.textContent = SHAPES[shape].desc;
      const [label, detail] = SHAPES[shape].chip.split(' / ');
      labChip.innerHTML = `<span class="dot"></span> ${label} <span class="slash">/</span> ${detail}`;
    });
  });

  /* ------------------------------------------------------------------------
     Lyric gallery
     ------------------------------------------------------------------------ */
  const STYLES = {
    lines: {
      name: 'Lines',
      desc: 'The line fills in, word by word. The word being sung takes the accent, then settles into the line.',
      tip: 'Also on the notch lyric page and the full-screen desktop stage.',
      bg: ['black', 'white'], accent: true, ticker: true,
    },
    bigWords: {
      name: 'Big Words',
      desc: 'One word stands huge in rounded bold type, while the full line sits small beneath it.',
      tip: 'The large word changes with the voice; the line stays in place.',
      bg: ['black', 'white'], accent: false, ticker: true,
    },
    lens: {
      name: 'Lens',
      desc: 'A lens follows the voice. The current word stays sharp and grows, while the words on either side blur and fade.',
      tip: 'The focus moves from word to word as the line is sung.',
      bg: ['black', 'white'], accent: false, ticker: true,
    },
    crawl: {
      name: 'Crawl',
      desc: 'The current line flies toward you out of deep space, while the lines before and after hang in the distance.',
      tip: 'An original perspective treatment, with nothing borrowed from a film.',
      bg: ['black', 'white'], accent: false, ticker: false,
    },
    stars: {
      name: 'Stars',
      desc: 'Every word becomes a star in a constellation. The sung word lights up with orbit rings and a crosshair.',
      tip: 'The shape is seeded from the line, so the same words always draw the same sky.',
      bg: ['black', 'white'], accent: true, ticker: true,
    },
    beacon: {
      name: 'Beacon',
      desc: 'One word at a time, held large and lit from the inside with the accent color.',
      tip: 'The empty space around it is on purpose: nothing competes with the word.',
      bg: ['black', 'white'], accent: true, ticker: true,
    },
    collage: {
      name: 'Collage',
      desc: 'Each word is torn onto its own paper slip, colored from the album palette and tilted at its own angle.',
      tip: 'The slip colors stay fixed for the same line, so the collage never reshuffles.',
      bg: ['black', 'white'], accent: false, ticker: true,
    },
    flowers: {
      name: 'Flowers',
      desc: 'The line grows into a garden. Vines curl around the words, roses open as they are sung, and the sung word brings its blooms to life.',
      tip: 'Ten garden papers plus a cover match pick the paper, roses, vines, and ink.',
      bg: [], accent: false, ticker: false, extra: 'garden',
    },
    neonTitle: {
      name: 'Neon Title',
      desc: 'The line becomes a neon marquee. Each word’s tubes wake up as it is sung, then stay glowing in the accent.',
      tip: 'Monoton gives the tubes their folded glass look.',
      bg: ['black', 'white'], accent: true, ticker: true,
    },
    clouds: {
      name: 'Clouds',
      desc: 'The line as soft cloud letters, with rounded Sniglet bodies, a diffused navy shadow, and a sky that can be blue or neutral.',
      tip: 'Pick Black, White, or Sky for the backdrop. Default turns warm gold on the sky.',
      bg: ['black', 'white', 'sky'], accent: true, ticker: true,
    },
    arcade: {
      name: 'Arcade',
      desc: 'Pixel letters on a neon cabinet screen. A striped sun, a grid floor, and scanlines sit behind the sung word.',
      tip: 'Arcade has its own cabinet screen, so the Black and White papers never show through.',
      bg: [], accent: true, ticker: true, extra: 'arcade',
    },
    terminal: {
      name: 'Terminal',
      desc: 'Each lyric line becomes a call in real code. The sung line types in word by word in Python, Java, C++, Ruby, or Swift.',
      tip: 'The syntax colors change with the language; the words stay the same.',
      bg: [], accent: false, ticker: true, lang: true, extra: 'terminal',
    },
    newspaper: {
      name: 'Newspaper Match Cut',
      desc: 'The line is cut into a headline clipping on a fresh front page. Each new line cuts to a new page layout, while the clipping stays in place.',
      tip: 'The page behind the clipping changes with every line. The sung word is marked in yellow.',
      bg: [], accent: false, ticker: true,
    },
    native: {
      name: 'Native Apps',
      desc: 'The lines stack as native chat bubbles and a note, and the line being sung sits in a now playing card tinted from the album.',
      tip: 'Each line becomes a message on its own side; every fourth one is a note. The sung line is the now playing card.',
      bg: [], accent: false, ticker: true, extra: 'native',
    },
  };

  const TERMINAL_LANGS = {
    python: { file: 'lyrics.py', cmd: 'python lyrics.py', keyword: 'print', opener: '("', closer: '")' },
    java: { file: 'Lyrics.java', cmd: 'javac Lyrics.java && java Lyrics', keyword: 'System.out.println', opener: '("', closer: '");' },
    cpp: { file: 'lyrics.cpp', cmd: 'g++ lyrics.cpp -o lyrics && ./lyrics', keyword: 'std::cout', opener: ' << "', closer: '" << std::endl;' },
    ruby: { file: 'lyrics.rb', cmd: 'ruby lyrics.rb', keyword: 'puts', opener: ' "', closer: '"' },
    swift: { file: 'Lyrics.swift', cmd: 'swift Lyrics.swift', keyword: 'print', opener: '("', closer: '")' },
  };

  const ACCENT_HEX = {
    red: { bright: '#ff5a63', dark: '#bd1424' },
    orange: { bright: '#ffa64d', dark: '#ad4f08' },
    yellow: { bright: '#ffd15c', dark: '#8a6200' },
    green: { bright: '#55df7c', dark: '#12753a' },
    blue: { bright: '#66aaff', dark: '#174dbf' },
    purple: { bright: '#c08bff', dark: '#781fc7' },
    pink: { bright: '#ff8cc2', dark: '#b81457' },
  };

  // Album follows the cover: the hue that covers most of the sleeve wins, then
  // it is kept light enough for the black theme and dark enough for the white.
  // These two colours are the fallback when the browser will not sample the image.
  const ALBUM_ACCENT = { black: '#7b60f0', white: '#1b1535' };
  const toLinear = (channel) => (channel <= 0.04045 ? channel / 12.92 : ((channel + 0.055) / 1.055) ** 2.4);
  const luminance = (r, g, b) => 0.2126 * toLinear(r) + 0.7152 * toLinear(g) + 0.0722 * toLinear(b);
  const rgbToHsb = (r, g, b) => {
    const max = Math.max(r, g, b);
    const min = Math.min(r, g, b);
    const delta = max - min;
    let hue = 0;
    if (delta > 0) {
      if (max === r) hue = ((g - b) / delta) % 6;
      else if (max === g) hue = (b - r) / delta + 2;
      else hue = (r - g) / delta + 4;
      hue = (hue / 6 + 1) % 1;
    }
    return { hue, saturation: max === 0 ? 0 : delta / max, brightness: max };
  };
  const hsbToRgb = (hue, saturation, brightness) => {
    const channel = (n) => {
      const k = (n + hue * 6) % 6;
      return brightness - brightness * saturation * Math.max(0, Math.min(k, 4 - k, 1));
    };
    return [channel(5), channel(3), channel(1)];
  };
  const toHex = (r, g, b) => `#${[r, g, b]
    .map((c) => Math.round(Math.max(0, Math.min(1, c)) * 255).toString(16).padStart(2, '0'))
    .join('')}`;
  const adjustCoverColor = (r, g, b, dark) => {
    const hsb = rgbToHsb(r, g, b);
    const saturation = Math.max(hsb.saturation, 0.6);
    let brightness = dark ? Math.max(hsb.brightness, 0.82) : Math.min(hsb.brightness, 0.55);
    const lumAt = (value) => {
      const [rr, gg, bb] = hsbToRgb(hsb.hue, saturation, value);
      return luminance(rr, gg, bb);
    };
    const needsStep = () => (dark
      ? lumAt(brightness) < 0.18 && brightness < 1
      : lumAt(brightness) > 0.18 && brightness > 0.1);
    let steps = 0;
    while (needsStep() && steps < 100) {
      brightness += dark ? 0.02 : -0.02;
      steps += 1;
    }
    const [rr, gg, bb] = hsbToRgb(hsb.hue, saturation, brightness);
    return toHex(rr, gg, bb);
  };


  const GARDEN_PAPERS = [
    ['Rose Noir', '#000000', '#ff1400'],
    ['Paper', '#c9c4b8', '#b23a22'],
    ['Midnight', '#101c42', '#b24b50'],
    ['Olive', '#0e1b12', '#b86e12'],
    ['Orchid', '#130819', '#a21ebb'],
    ['Forest', '#0b2a1d', '#c18d8d'],
    ['Scarlet', '#b3210b', '#cfc8ba'],
    ['Wheat', '#c2b487', '#8e142a'],
    ['Blush', '#c8a6ac', '#96182d'],
    ['Graphite', '#1c1c1e', '#b7b7bc'],
  ];

  const stage = $('#lyricStage');
  const state = { style: 'lines', bg: 'black', accent: 'default', lang: 'python' };
  const html = document.documentElement;

  const els = {
    styleName: $('#stageStyleName'),
    track: $('.stage-track'),
    title: $('#lyricTitle'),
    desc: $('#lyricDesc'),
    tip: $('#lyricTip'),
    extra: $('#lyricExtra'),
    replay: $('#lyricReplay'),
    bgGroup: $('[data-control="background"]'),
    accentGroup: $('[data-control="accent"]'),
    langGroup: $('[data-control="language"]'),
    bgButtons: $$('#bgSeg button'),
    accentButtons: $$('#accentSwatches .swatch'),
    defaultSwatch: $('#accentSwatches [data-accent="default"]'),
    langButtons: $$('#langSeg button'),
    railButtons: $$('.style-btn'),
    bigWord: $('[data-big-word]'),
    beaconWord: $('[data-beacon-word]'),
    crawlScene: $('.scene-crawl'),
    flowersScene: $('.scene-flowers'),
    termWindow: $('#termWindow'),
    termFile: $('#termFile'),
    termCmd: $('#termCmd'),
    termKw: $('#termKw'),
    termOpen: $('#termOpen'),
    termClose: $('#termClose'),
    termActive: $('#termActive'),
    termPrev: $('#termPrev'),
    termNext: $('#termNext'),
  };

  let activeIndex = -1;
  let tickTimer = 0;
  let loopTimer = 0;

  const clearTicker = () => {
    window.clearTimeout(tickTimer);
    window.clearTimeout(loopTimer);
    tickTimer = 0;
    loopTimer = 0;
  };

  const effectiveTheme = (styleKey, bg) => {
    if (styleKey === 'flowers' || styleKey === 'arcade' || styleKey === 'terminal' || styleKey === 'newspaper' || styleKey === 'native') return 'black';
    if (styleKey === 'clouds') return ['black', 'white', 'sky'].includes(bg) ? bg : 'sky';
    return bg === 'white' ? 'white' : 'black';
  };

  const resolveAccent = (styleKey, theme, accentKey) => {
    const style = STYLES[styleKey];
    if (!style.accent) return null;
    if (accentKey === 'default') {
      if (styleKey === 'neonTitle') return '#ff3d9a';
      if (styleKey === 'arcade') return '#ffd647';
      if (styleKey === 'clouds') return theme === 'white' ? '#8a5a00' : '#ffd15c';
      return theme === 'white' ? '#111113' : '#f5f1e8';
    }
    const darkBoard = styleKey === 'arcade' || styleKey === 'neonTitle' || theme === 'black' || theme === 'sky';
    if (accentKey === 'album') return darkBoard ? ALBUM_ACCENT.black : ALBUM_ACCENT.white;
    return darkBoard ? ACCENT_HEX[accentKey].bright : ACCENT_HEX[accentKey].dark;
  };

  const escapeHTML = (value) => value
    .replace(/&/g, '&amp;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
    .replace(/"/g, '&quot;');

  const renderTerminal = () => {
    const lang = TERMINAL_LANGS[state.lang] || TERMINAL_LANGS.python;
    els.termWindow.dataset.lang = state.lang;
    els.termFile.textContent = lang.file;
    els.termCmd.textContent = lang.cmd;

    const codeLine = (text) => (
      `<span class="term-kw">${escapeHTML(lang.keyword)}</span>` +
      `<span class="term-p">${escapeHTML(lang.opener)}</span>` +
      `<span class="term-str">${escapeHTML(text)}</span>` +
      `<span class="term-p">${escapeHTML(lang.closer)}</span>`
    );
    els.termPrev.innerHTML = codeLine('I keep the record spinning');
    els.termNext.innerHTML = codeLine('every word arrives on time');
    els.termKw.textContent = lang.keyword;
    els.termOpen.textContent = lang.opener;
    els.termClose.textContent = lang.closer;
    els.termActive.innerHTML = WORDS
      .map((word, index) => (index <= activeIndex ? `<span class="tw${index === activeIndex ? ' is-on' : ''}">${word}</span>` : ''))
      .join('');
  };

  const updateBigWord = (index) => {
    const el = els.bigWord;
    if (index < 0) {
      el.classList.remove('is-live', 'is-pop');
      el.textContent = WORDS[0];
      return;
    }
    el.textContent = WORDS[index];
    el.classList.add('is-live');
    el.classList.remove('is-pop');
    void el.offsetWidth;
    el.classList.add('is-pop');
  };

  const updateBeacon = (index) => {
    const el = els.beaconWord;
    if (index < 0) {
      el.classList.remove('is-live', 'is-swap');
      el.textContent = WORDS[0];
      return;
    }
    el.textContent = WORDS[index];
    el.classList.add('is-live');
    el.classList.remove('is-swap');
    void el.offsetWidth;
    el.classList.add('is-swap');
  };

  const setActive = (index) => {
    activeIndex = index;
    stage.querySelectorAll('[data-w]').forEach((el) => {
      const wordIndex = Number(el.dataset.w);
      el.classList.toggle('is-sung', wordIndex < index);
      el.classList.toggle('is-on', wordIndex === index);
    });
    stage.querySelectorAll('.constellation line').forEach((line) => {
      line.classList.toggle('is-sung', index >= 0 && Number(line.dataset.to) <= index);
    });
    if (state.style === 'bigWords') updateBigWord(index);
    if (state.style === 'beacon') updateBeacon(index);
    if (state.style === 'terminal') renderTerminal();
  };

  const stepTicker = () => {
    activeIndex += 1;
    if (activeIndex >= WORDS.length) {
      loopTimer = window.setTimeout(startTicker, 3000);
      return;
    }
    setActive(activeIndex);
    tickTimer = window.setTimeout(stepTicker, 540);
  };

  function startTicker() {
    clearTicker();
    activeIndex = -1;
    if (prefersReduced.matches) {
      setActive(WORDS.length - 1);
      return;
    }
    setActive(-1);
    tickTimer = window.setTimeout(stepTicker, 420);
  }

  const restartCrawl = () => {
    els.crawlScene.classList.remove('is-playing');
    void els.crawlScene.offsetWidth;
    if (!prefersReduced.matches) els.crawlScene.classList.add('is-playing');
  };

  const flashFlowers = () => {
    els.flowersScene.classList.remove('is-flash');
    void els.flowersScene.offsetWidth;
    els.flowersScene.classList.add('is-flash');
  };

  const buildExtra = (styleKey) => {
    const style = STYLES[styleKey];
    if (!style.extra) return '';
    if (style.extra === 'garden') {
      const dots = GARDEN_PAPERS.map(([name, paper, rose], index) => (
        `<span class="garden-dot${index === 0 ? ' is-active' : ''}" title="${name}" style="--paper:${paper};--rose:${rose}"></span>`
      )).join('');
      return `<span class="control-label">Garden papers</span><div class="garden-row" role="img" aria-label="Ten garden papers plus an automatic match for the album cover">${dots}<span class="garden-cover"><i></i>Cover</span></div>`;
    }
    if (style.extra === 'arcade') {
      return '<span class="control-label">Background</span><span class="fixed-tag"><i style="--sw:linear-gradient(135deg,#1d0b40,#ff3db8 55%,#38ecff)"></i>Arcade cabinet · fixed screen</span>';
    }
    if (style.extra === 'terminal') {
      return '<span class="control-label">Background</span><span class="fixed-tag"><i style="--sw:#0b0e13;color:#7cc2ff">&gt;_</i>Dark screen · fixed</span>';
    }
    if (style.extra === 'native') {
      return '<span class="control-label">Background</span><span class="fixed-tag"><i style="--sw:#08080a"></i>Chat board · fixed</span>';
    }
    return '';
  };

  const applyStyle = (restart) => {
    const key = state.style;
    const style = STYLES[key];
    if (!style) return;

    const theme = effectiveTheme(key, state.bg);
    stage.dataset.style = key;
    stage.dataset.theme = theme;
    stage.dataset.accent = state.accent;

    els.railButtons.forEach((button) => {
      const active = button.dataset.style === key;
      button.classList.toggle('is-active', active);
      button.setAttribute('aria-pressed', String(active));
    });

    els.styleName.textContent = style.name.toUpperCase();
    els.track.textContent = key === 'flowers'
      ? 'Sample lyric — under the light of the notch'
      : 'Afterglow — Mira Vale';
    els.title.textContent = style.name;
    els.desc.textContent = style.desc;
    els.tip.textContent = style.tip || '';

    const hasBackground = style.bg.length > 0;
    els.bgGroup.hidden = !hasBackground;
    els.accentGroup.hidden = !style.accent;
    els.langGroup.hidden = !style.lang;

    els.bgButtons.forEach((button) => {
      const value = button.dataset.bg;
      const supported = style.bg.includes(value);
      button.hidden = !supported;
      const active = supported && value === theme;
      button.classList.toggle('is-active', active);
      button.setAttribute('aria-pressed', String(active));
    });

    const extraHTML = buildExtra(key);
    els.extra.innerHTML = extraHTML;
    els.extra.classList.toggle('is-shown', Boolean(extraHTML));

    const accentColor = resolveAccent(key, theme, state.accent);
    if (accentColor) {
      stage.style.setProperty('--accent', accentColor);
      els.defaultSwatch.style.setProperty('--sw', resolveAccent(key, theme, 'default'));
    } else {
      stage.style.removeProperty('--accent');
    }

    els.accentButtons.forEach((button) => {
      const active = button.dataset.accent === state.accent;
      button.classList.toggle('is-active', active);
      button.setAttribute('aria-pressed', String(active));
    });
    els.langButtons.forEach((button) => {
      const active = button.dataset.lang === state.lang;
      button.classList.toggle('is-active', active);
      button.setAttribute('aria-pressed', String(active));
    });

    if (restart) {
      if (key === 'crawl') {
        clearTicker();
        setActive(-1);
        restartCrawl();
      } else if (key === 'flowers') {
        clearTicker();
        els.crawlScene.classList.remove('is-playing');
        setActive(-1);
      } else {
        els.crawlScene.classList.remove('is-playing');
        startTicker();
      }
    }
  };

  const selectStyle = (key) => {
    if (!STYLES[key]) return;
    const previous = state.style;
    if (previous === 'clouds' && key !== 'clouds' && state.bg === 'sky') state.bg = 'black';
    state.style = key;
    if (key === 'clouds') state.bg = 'sky';
    applyStyle(true);
  };

  els.railButtons.forEach((button) => {
    button.addEventListener('click', () => selectStyle(button.dataset.style));
  });

  els.bgButtons.forEach((button) => {
    button.addEventListener('click', () => {
      state.bg = button.dataset.bg;
      applyStyle(false);
    });
  });

  els.accentButtons.forEach((button) => {
    button.addEventListener('click', () => {
      state.accent = button.dataset.accent;
      applyStyle(false);
    });
  });

  els.langButtons.forEach((button) => {
    button.addEventListener('click', () => {
      state.lang = button.dataset.lang;
      els.langButtons.forEach((other) => {
        const active = other === button;
        other.classList.toggle('is-active', active);
        other.setAttribute('aria-pressed', String(active));
      });
      renderTerminal();
    });
  });

  els.replay.addEventListener('click', () => {
    if (state.style === 'crawl') {
      restartCrawl();
    } else if (state.style === 'flowers') {
      flashFlowers();
    } else {
      startTicker();
    }
  });

  // The accent swatch called Album uses the cover's main colour, the same
  // rule as the app. If the image cannot be read, the fixed colours stay.
  const sampleAlbumAccent = () => {
    const image = new Image();
    image.onload = () => {
      try {
        const side = 32;
        const bucketCount = 24;
        const canvas = document.createElement('canvas');
        canvas.width = side;
        canvas.height = side;
        const context = canvas.getContext('2d', { willReadFrequently: true });
        context.drawImage(image, 0, 0, side, side);
        const { data } = context.getImageData(0, 0, side, side);
        const weight = new Array(bucketCount).fill(0);
        const red = new Array(bucketCount).fill(0);
        const green = new Array(bucketCount).fill(0);
        const blue = new Array(bucketCount).fill(0);
        for (let i = 0; i < data.length; i += 4) {
          const r = data[i] / 255;
          const g = data[i + 1] / 255;
          const b = data[i + 2] / 255;
          const hsb = rgbToHsb(r, g, b);
          if (!(hsb.saturation > 0.03 && hsb.brightness > 0.06)) continue;
          const index = Math.min(bucketCount - 1, Math.floor(hsb.hue * bucketCount));
          const bucketWeight = 0.15 + hsb.saturation;
          weight[index] += bucketWeight;
          red[index] += r * bucketWeight;
          green[index] += g * bucketWeight;
          blue[index] += b * bucketWeight;
        }
        // A hue split across two buckets counts as one family.
        let best = -1;
        let bestScore = 0;
        for (let i = 0; i < bucketCount; i += 1) {
          const score = weight[(i + bucketCount - 1) % bucketCount]
            + weight[i]
            + weight[(i + 1) % bucketCount];
          if (score > bestScore) {
            bestScore = score;
            best = i;
          }
        }
        if (best < 0) return;
        let total = 0;
        let sumR = 0;
        let sumG = 0;
        let sumB = 0;
        for (let offset = -1; offset <= 1; offset += 1) {
          const index = (best + offset + bucketCount) % bucketCount;
          total += weight[index];
          sumR += red[index];
          sumG += green[index];
          sumB += blue[index];
        }
        if (total <= 0) return;
        const baseR = sumR / total;
        const baseG = sumG / total;
        const baseB = sumB / total;
        ALBUM_ACCENT.black = adjustCoverColor(baseR, baseG, baseB, true);
        ALBUM_ACCENT.white = adjustCoverColor(baseR, baseG, baseB, false);
        if (state.accent === 'album') applyStyle(false);
      } catch (error) {
        // Keep the fixed cover colours.
      }
    };
    image.src = 'assets/img/cover-afterglow.jpg';
  };

  // Initialize the gallery.
  applyStyle(true);
  sampleAlbumAccent();

  if (typeof prefersReduced.addEventListener === 'function') {
    prefersReduced.addEventListener('change', () => {
      if (state.style === 'crawl' || state.style === 'flowers') return;
      applyStyle(true);
    });
  }

  /* ------------------------------------------------------------------------
     Album art desktop demo
     ------------------------------------------------------------------------ */
  const artScreen = $('#artScreen');
  const artButtons = $$('#artSeg button');
  const artLyrics = $('#artLyrics');
  const artCaption = $('#artCaption');
  const artBlur = $('#artBlur');
  const artBlurGroup = $('#artBlurGroup');
  const artBlurValue = $('#artBlurValue');
  const ART_CAPTIONS = {
    off: 'Off: the desktop keeps your wallpaper, with the lyrics on top.',
    cover: 'Cover: the whole cover fits the screen, not cropped, over a soft blurred fill.',
    blur: 'Blur: the cover becomes a soft, full-screen wash behind the words.',
    vinyl: 'Vinyl: a spinning record with the cover as its centre label.',
  };
  const paintArt = () => {
    const mode = artScreen.dataset.art;
    const withLyrics = artLyrics.checked;
    const blur = Math.max(0, Math.min(100, Number(artBlur.value) || 0));
    artScreen.dataset.lyrics = withLyrics ? 'on' : 'off';
    artScreen.style.setProperty('--art-blur', `${(blur * 0.36).toFixed(1)}px`);
    artBlurValue.textContent = `${blur}%`;
    artBlurGroup.hidden = mode !== 'custom';
    if (mode === 'off') {
      artCaption.textContent = withLyrics
        ? 'Off: the desktop keeps your wallpaper, with the lyrics on top.'
        : 'Off: no album art and no lyrics, so the desktop keeps your wallpaper.';
      return;
    }
    const base = mode === 'custom'
      ? `Custom: the blurred cover fills the screen at ${blur}%. Drag the slider to set how soft it is.`
      : ART_CAPTIONS[mode];
    artCaption.textContent = `${base}${withLyrics
      ? ' The lyrics sit on top in any style.'
      : ' The lyrics are off, so only the art shows.'}`;
  };
  artButtons.forEach((button) => {
    button.addEventListener('click', () => {
      artScreen.dataset.art = button.dataset.art;
      artButtons.forEach((other) => {
        const active = other === button;
        other.classList.toggle('is-active', active);
        other.setAttribute('aria-pressed', String(active));
      });
      paintArt();
    });
  });
  artLyrics.addEventListener('change', paintArt);
  artBlur.addEventListener('input', paintArt);
  paintArt();

  /* ------------------------------------------------------------------------
     Beat Glow style picker
     ------------------------------------------------------------------------ */
  const glowScreen = $('#glowScreen');
  const glowStyleName = $('#glowStyleName');
  const glowCaption = $('#glowCaption');
  const glowSub = $('.glow-sub');
  const GLOW_STYLES = {
    rim: { name: 'Rim', sub: 'A line of light running round the screen' },
    edges: { name: 'Edges', sub: 'Light along every edge' },
    corners: { name: 'Corners', sub: 'Out of the four corners' },
    sides: { name: 'Sides', sub: 'Smooth lines down both sides' },
  };
  $$('[data-glow-style]').forEach((button) => {
    button.addEventListener('click', () => {
      const key = button.dataset.glowStyle;
      const item = GLOW_STYLES[key];
      if (!item) return;
      glowScreen.dataset.glow = key;
      $$('[data-glow-style]').forEach((other) => {
        const active = other === button;
        other.classList.toggle('is-active', active);
        other.setAttribute('aria-pressed', String(active));
      });
      glowStyleName.textContent = item.name;
      glowSub.textContent = item.sub;
      glowCaption.textContent = item.name;
    });
  });

  /* ------------------------------------------------------------------------
     Equalizer demo
     ------------------------------------------------------------------------ */
  const EQ_PRESETS = {
    flat: [0, 0, 0, 0, 0],
    bass: [7, 4, 0, -1, 0],
    vocal: [-3, -1, 3, 4, 1],
    bright: [0, 0, 1, 4, 7],
    warm: [3, 4, 1, -2, -2],
  };
  const eqInputs = $$('.eq-band input');
  const eqValues = $$('.eq-val');
  const eqPresetButtons = $$('.eq-presets button');
  const eqCurve = $('#eqCurve');
  const eqPreamp = $('#eqPreamp');
  const preampVal = $('#preampVal');
  const eqReset = $('#eqReset');

  const formatGain = (value) => {
    if (value === 0) return '0.0';
    const sign = value > 0 ? '+' : '−';
    return `${sign}${Math.abs(value).toFixed(1)}`;
  };

  const formatDb = (value) => {
    if (value === 0) return '0.0 dB';
    return `${value > 0 ? '+' : '−'}${Math.abs(value).toFixed(1)} dB`;
  };

  const matchingPreset = (gains) => Object.keys(EQ_PRESETS)
    .find((key) => EQ_PRESETS[key].every((value, index) => Math.abs(value - gains[index]) < 0.001)) || null;

  const paintPreamp = () => {
    const value = parseFloat(eqPreamp.value);
    preampVal.textContent = formatDb(value);
    eqPreamp.style.setProperty('--pre', `${((value + 12) / 12) * 100}%`);
  };

  const paintEq = () => {
    const gains = eqInputs.map((input) => parseFloat(input.value));
    eqInputs.forEach((input, index) => {
      const value = gains[index];
      eqValues[index].textContent = formatGain(value);
      input.closest('.eq-band').classList.toggle('is-zero', value === 0);
      const thumb = ((12 - value) / 24) * 100;
      input.style.setProperty('--a', `${Math.min(50, thumb)}%`);
      input.style.setProperty('--b', `${Math.max(50, thumb)}%`);
      input.setAttribute('aria-valuetext', `${formatGain(value)} decibels`);
    });
    const match = matchingPreset(gains);
    eqPresetButtons.forEach((button) => {
      const active = button.dataset.preset === match;
      button.classList.toggle('is-active', active);
      button.setAttribute('aria-pressed', String(active));
    });
    eqCurve.textContent = match ? match.charAt(0).toUpperCase() + match.slice(1) : 'Custom';
  };

  eqInputs.forEach((input) => {
    input.addEventListener('input', paintEq);
    input.addEventListener('dblclick', () => {
      input.value = '0';
      paintEq();
    });
  });

  eqPresetButtons.forEach((button) => {
    button.addEventListener('click', () => {
      const gains = EQ_PRESETS[button.dataset.preset];
      if (!gains) return;
      eqInputs.forEach((input, index) => { input.value = String(gains[index]); });
      paintEq();
    });
  });

  eqPreamp.addEventListener('input', paintPreamp);

  eqReset.addEventListener('click', () => {
    eqInputs.forEach((input, index) => { input.value = String(EQ_PRESETS.flat[index]); });
    eqPreamp.value = '0';
    paintPreamp();
    paintEq();
  });

  paintPreamp();
  paintEq();

  /* ------------------------------------------------------------------------
     Wallpapers demo
     ------------------------------------------------------------------------ */
  const wallScreen = $('#wallScreen');
  const wallPhoto = $('#wallPhoto');
  const wallCredit = $('#wallCredit');
  const wallMode = $('#wallModeCaption');
  const wallTiles = $$('#wallPicker [data-wall]');
  const wallOverlayButtons = $$('#wallOverlay [data-wall-overlay]');
  const WALLS = {
    off: {
      name: 'Your own desktop',
      src: 'assets/img/wallpaper.jpg',
      credit: 'Your own desktop picture shows behind your icons and windows.',
    },
    'landers-peak': {
      name: 'Lander’s Peak',
      credit: 'The Rocky Mountains, Lander’s Peak. Albert Bierstadt, 1863. The Metropolitan Museum of Art, Open Access (CC0 1.0).',
    },
    'lake-louise': {
      name: 'Lake Louise',
      credit: 'Canadian Rockies (Lake Louise). Albert Bierstadt, about 1889. The Metropolitan Museum of Art, Open Access (CC0 1.0).',
    },
    'river-scene': {
      name: 'River Scene',
      credit: 'River Scene. Asher Brown Durand, 1854. The Metropolitan Museum of Art, Open Access (CC0 1.0).',
    },
    'merced-river': {
      name: 'Merced River',
      credit: 'Merced River, Yosemite Valley. Albert Bierstadt, 1866. The Metropolitan Museum of Art, Open Access (CC0 1.0).',
    },
    'landscape-with-stars': {
      name: 'Landscape with Stars',
      credit: 'Landscape with Stars. Henri-Edmond Cross, about 1905–1908. The Metropolitan Museum of Art, Open Access (CC0 1.0).',
    },
    'the-oxbow': {
      name: 'The Oxbow',
      credit: 'View from Mount Holyoke, Northampton, Massachusetts, after a Thunderstorm—The Oxbow. Thomas Cole, 1836. The Metropolitan Museum of Art, Open Access (CC0 1.0).',
    },
    'wheat-field-with-cypresses': {
      name: 'Wheat Field with Cypresses',
      credit: 'Wheat Field with Cypresses. Vincent van Gogh, 1889. The Metropolitan Museum of Art, Open Access (CC0 1.0).',
    },
    'the-harvesters': {
      name: 'The Harvesters',
      credit: 'The Harvesters. Pieter Bruegel the Elder, 1565. The Metropolitan Museum of Art, Open Access (CC0 1.0).',
    },
    'harvest-at-pontoise': {
      name: 'The Harvest, Pontoise',
      credit: 'The Harvest, Pontoise. Camille Pissarro, 1881. The Metropolitan Museum of Art, Open Access (CC0 1.0).',
    },
    'landscape-at-sunset': {
      name: 'Landscape at Sunset',
      credit: 'Landscape at Sunset. Aert van der Neer, 1650s. The Metropolitan Museum of Art, Open Access (CC0 1.0).',
    },
    'women-picking-olives': {
      name: 'Women Picking Olives',
      credit: 'Women Picking Olives. Vincent van Gogh, 1889. The Metropolitan Museum of Art, Open Access (CC0 1.0).',
    },
    'norway-sunset': {
      name: 'Norway Sunset',
      credit: 'Norway Sunset. Photo by Kristaps Ungurs on Unsplash. Unsplash License.',
    },
    'white-sands': {
      name: 'White Sands',
      credit: 'White Sands. Photo by Joseph Corl on Unsplash. Unsplash License.',
    },
    'dune-sunset': {
      name: 'Dune Sunset',
      credit: 'Dune Sunset. Photo by Philipp on Unsplash. Unsplash License.',
    },
    'pastel-shore': {
      name: 'Pastel Shore',
      credit: 'Pastel Shore. Photo by Karl Moore on Unsplash. Unsplash License.',
    },
  };
  const WALL_MODES = {
    off: 'Off: only the wallpaper shows.',
    album: 'Album: the cover sits over the wallpaper while music plays.',
    vinyl: 'Vinyl: a record spins over the wallpaper while music plays.',
    cd: 'CD: a disc spins over the wallpaper while music plays.',
  };
  const paintWallMode = () => {
    const mode = wallScreen.dataset.overlay;
    wallMode.textContent = WALL_MODES[mode] || WALL_MODES.off;
  };
  wallOverlayButtons.forEach((button) => {
    button.addEventListener('click', () => {
      const mode = button.dataset.wallOverlay;
      if (!WALL_MODES[mode]) return;
      wallScreen.dataset.overlay = mode;
      wallOverlayButtons.forEach((other) => {
        const active = other === button;
        other.classList.toggle('is-active', active);
        other.setAttribute('aria-pressed', String(active));
      });
      paintWallMode();
    });
  });
  wallTiles.forEach((tile) => {
    tile.addEventListener('click', () => {
      const key = tile.dataset.wall;
      const wall = WALLS[key];
      if (!wall) return;
      wallScreen.dataset.wall = key;
      wallPhoto.src = wall.src || `assets/img/wallpapers/${key}-lg.jpg`;
      wallPhoto.alt = `${wall.name} wallpaper behind the desktop icons and lyrics`;
      wallCredit.textContent = wall.credit;
      wallTiles.forEach((other) => {
        const active = other === tile;
        other.classList.toggle('is-active', active);
        other.setAttribute('aria-pressed', String(active));
      });
      paintWallMode();
    });
  });
  paintWallMode();

  /* ------------------------------------------------------------------------
     Headphones demo: 360° model or plain icon in the open player
     ------------------------------------------------------------------------ */
  const hpScene = $('#hpScene');
  const hpCaption = $('#hpCaption');
  const HP_CAPTIONS = {
    turning: 'The 360° model turns while music plays in your headphones.',
    icon: 'A plain headphones icon shows in the open player.',
  };
  $$('[data-hp-style]').forEach((button) => {
    button.addEventListener('click', () => {
      const styleKey = button.dataset.hpStyle;
      if (!HP_CAPTIONS[styleKey]) return;
      hpScene.dataset.style = styleKey;
      $$('[data-hp-style]').forEach((other) => {
        const active = other === button;
        other.classList.toggle('is-active', active);
        other.setAttribute('aria-pressed', String(active));
      });
      hpCaption.textContent = HP_CAPTIONS[styleKey];
    });
  });

  /* ------------------------------------------------------------------------
     Keys demo: record, clear, and restore global shortcuts
     ------------------------------------------------------------------------ */
  const keysPane = $('#keysPane');
  const keysHint = $('#keysHint');
  const keysCount = $('#keysCount');
  const keysRestore = $('#keysRestore');
  const keyRows = $$('.key-row', keysPane);
  const KEY_ACTIONS = {
    playPause: 'Play or Pause',
    nextTrack: 'Next Track',
    previousTrack: 'Previous Track',
    earlierLyrics: 'Earlier Lyrics',
    laterLyrics: 'Later Lyrics',
    toggleDesktopLyrics: 'Lyrics on the Desktop',
    toggleNotch: 'Show or Hide Notch',
    showDashboard: 'Open Dashboard',
  };
  // Defaults from the app: every action starts with Option and Command.
  const KEY_DEFAULTS = {
    playPause: { mods: '⌥⌘', key: 'P' },
    nextTrack: { mods: '⌥⌘', key: '→' },
    previousTrack: { mods: '⌥⌘', key: '←' },
    earlierLyrics: { mods: '⌥⌘', key: '[' },
    laterLyrics: { mods: '⌥⌘', key: ']' },
    toggleDesktopLyrics: { mods: '⌥⌘', key: 'L' },
    toggleNotch: { mods: '⌥⌘', key: 'N' },
    showDashboard: { mods: '⌥⌘', key: ',' },
  };
  const KEY_HINT = 'Click a shortcut, then press ⌃ with your key.';
  const cloneShortcuts = (source) => Object.fromEntries(
    Object.entries(source).map(([id, combo]) => [id, { ...combo }]),
  );
  const comboText = (combo) => `${combo.mods}${combo.key}`;
  const comboSame = (a, b) => Boolean(a && b) && a.mods === b.mods && a.key === b.key;
  let shortcuts = cloneShortcuts(KEY_DEFAULTS);
  let recordingKey = null;

  const setKeysHint = (text, warn = false) => {
    keysHint.textContent = text;
    keysHint.classList.toggle('is-warn', warn);
  };

  const renderKeys = () => {
    let setCount = 0;
    keyRows.forEach((row) => {
      const action = row.dataset.keyAction;
      const combo = shortcuts[action];
      const button = $('[data-key-btn]', row);
      const clear = $('[data-key-clear]', row);
      const isRecording = recordingKey === action;
      const isSet = Boolean(combo);
      if (isSet) setCount += 1;
      row.classList.toggle('is-recording', isRecording);
      button.classList.toggle('is-recording', isRecording);
      button.classList.toggle('is-empty', !isSet && !isRecording);
      button.textContent = isRecording ? 'Press keys…' : isSet ? comboText(combo) : 'Not set';
      button.setAttribute('aria-pressed', String(isRecording));
      clear.disabled = !isSet;
    });
    keysCount.textContent = `${setCount} of ${keyRows.length} set`;
    const atDefaults = keyRows.every((row) => {
      const action = row.dataset.keyAction;
      return comboSame(shortcuts[action], KEY_DEFAULTS[action]);
    });
    keysRestore.disabled = atDefaults;
  };

  const stopRecording = () => {
    if (recordingKey === null) return;
    recordingKey = null;
    renderKeys();
  };

  const startRecording = (action) => {
    recordingKey = action;
    setKeysHint('Press the new keys now. Esc cancels.', false);
    renderKeys();
  };

  const MODIFIER_KEYS = ['Shift', 'Control', 'Alt', 'Meta', 'CapsLock', 'Fn'];
  const KEY_LABELS = {
    Space: 'Space', Enter: '↩', NumpadEnter: '↩', Tab: '⇥', Backspace: '⌫', Delete: '⌦',
    Escape: 'Esc', ArrowLeft: '←', ArrowRight: '→', ArrowUp: '↑', ArrowDown: '↓',
    Home: '↖', PageUp: '⇞', PageDown: '⇟', End: '↘',
    Comma: ',', Period: '.', Slash: '/', Semicolon: ';', Quote: "'", BracketLeft: '[',
    BracketRight: ']', Backslash: '\\', Minus: '-', Equal: '=', Backquote: '`',
  };
  const keyLabel = (event) => {
    const code = event.code || '';
    if (/^Key[A-Z]$/.test(code)) return code.slice(3);
    if (/^Digit[0-9]$/.test(code)) return code.slice(5);
    if (/^Numpad[0-9]$/.test(code)) return code.slice(6);
    if (KEY_LABELS[code]) return KEY_LABELS[code];
    if (event.key && event.key.length === 1) return event.key.toUpperCase();
    return event.key || 'Key';
  };
  const modifierText = (event) => `${event.ctrlKey ? '⌃' : ''}${event.altKey ? '⌥' : ''}${event.shiftKey ? '⇧' : ''}${event.metaKey ? '⌘' : ''}`;

  keyRows.forEach((row) => {
    const action = row.dataset.keyAction;
    $('[data-key-btn]', row).addEventListener('click', () => {
      if (recordingKey === action) {
        stopRecording();
        setKeysHint(KEY_HINT);
      } else {
        startRecording(action);
      }
    });
    $('[data-key-clear]', row).addEventListener('click', () => {
      if (!shortcuts[action]) return;
      shortcuts[action] = null;
      if (recordingKey === action) recordingKey = null;
      setKeysHint(`${KEY_ACTIONS[action]} shortcut cleared.`);
      renderKeys();
    });
  });

  keysRestore.addEventListener('click', () => {
    shortcuts = cloneShortcuts(KEY_DEFAULTS);
    recordingKey = null;
    setKeysHint('Defaults restored.');
    renderKeys();
  });

  document.addEventListener('click', (event) => {
    if (recordingKey === null) return;
    if (event.target.closest('[data-key-btn]') || event.target.closest('[data-key-clear]') || event.target.closest('#keysRestore')) return;
    stopRecording();
    setKeysHint(KEY_HINT);
  });

  window.addEventListener('blur', () => {
    if (recordingKey === null) return;
    stopRecording();
    setKeysHint(KEY_HINT);
  });

  // The demo asks for Control so the browser keeps its own Command shortcuts.
  document.addEventListener('keydown', (event) => {
    if (recordingKey === null) return;
    const action = recordingKey;
    if (MODIFIER_KEYS.includes(event.key)) {
      event.preventDefault();
      return;
    }
    event.preventDefault();
    event.stopPropagation();
    const mods = modifierText(event);
    const plain = mods === '';
    if (event.key === 'Escape' && plain) {
      stopRecording();
      setKeysHint(KEY_HINT);
      return;
    }
    if ((event.code === 'Backspace' || event.code === 'Delete') && plain) {
      shortcuts[action] = null;
      recordingKey = null;
      setKeysHint(`${KEY_ACTIONS[action]} shortcut cleared.`);
      renderKeys();
      return;
    }
    if (!event.ctrlKey) {
      setKeysHint('Hold ⌃ with the key in this demo.', true);
      return;
    }
    const next = { mods, key: keyLabel(event) };
    let movedFrom = null;
    Object.keys(shortcuts).forEach((id) => {
      if (id !== action && comboSame(shortcuts[id], next)) {
        shortcuts[id] = null;
        movedFrom = KEY_ACTIONS[id];
      }
    });
    shortcuts[action] = next;
    recordingKey = null;
    renderKeys();
    const moved = movedFrom ? ` It moved from ${movedFrom}.` : '';
    setKeysHint(`${KEY_ACTIONS[action]} is now ${comboText(next)}.${moved}`);
  });

  renderKeys();
})();
