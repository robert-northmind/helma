// Drives the handheld on the page: the look (as Settings → Theme does on
// the device), and which screen it shows. Scrolling to a paragraph shows its
// screen; the buttons and the arrow keys step through the same screens.
(function () {
  const LOOKS = [
    { id: 'cassette', name: 'Cassette', a: '#f26b1d', b: '#1a8f8a' },
    { id: 'pocket', name: 'Pocket', a: '#f2709c', b: '#ffe07a' },
    { id: 'book', name: 'Picture book', a: '#c9314a', b: '#7fae79' },
  ];
  // In the order a visit to the page reads them. learn-* look the same in
  // every look, as on the device.
  const TOUR = [
    'home', 'stories', 'page', 'now-playing', 'music', 'songs',
    'learn-menu', 'learn-count', 'learn-clock', 'learn-letters',
    'settings', 'parent-mode', 'timer', 'max-volume', 'manage-library',
    'bluetooth-playing', 'wifi', 'update-available',
  ];

  const root = document.documentElement;
  let look = LOOKS.find((l) => l.id === root.dataset.look) || LOOKS[0];
  let index = 0;

  const src = (name) => 'screens/' + (name.startsWith('learn-') ? name : look.id + '-' + name) + '.png';

  const holder = document.getElementById('device');
  const value = document.querySelector('.themerow-value');
  let screen;

  function draw() {
    holder.innerHTML = window.helmaDevice({ screen: src(TOUR[index]), stripeA: look.a, stripeB: look.b });
    screen = holder.querySelector('.hd-screen');
    holder.querySelectorAll('.hd-btn').forEach((b) => {
      b.addEventListener('pointerdown', (e) => { e.preventDefault(); press(b.dataset.key); });
    });
  }

  function show(i) {
    index = (i + TOUR.length) % TOUR.length;
    screen.setAttribute('href', src(TOUR[index]));
  }

  function setLook(next) {
    look = next;
    root.dataset.look = look.id;
    try { localStorage.setItem('helma-look', look.id); } catch (e) { /* private window */ }
    value.textContent = look.name;
    document.querySelectorAll('[data-shot]').forEach((img) => { img.src = src(img.dataset.shot); });
    draw();
  }

  function stepLook(d) {
    setLook(LOOKS[(LOOKS.indexOf(look) + d + LOOKS.length) % LOOKS.length]);
  }

  function goto(name) {
    const i = TOUR.indexOf(name);
    if (i >= 0) show(i);
  }

  // What each control does here; X and B follow the player (now playing, back).
  function press(key) {
    const el = holder.querySelector('[data-key="' + key + '"]');
    const pad = holder.querySelector('.hd-dpad');
    const arm = ['up', 'down', 'left', 'right'].includes(key);
    if (arm) pad.classList.add('is-down'); else if (el) el.classList.add('is-down');
    setTimeout(() => {
      const again = holder.querySelector('[data-key="' + key + '"]');
      if (again) again.classList.remove('is-down');
      const p = holder.querySelector('.hd-dpad');
      if (p) p.classList.remove('is-down');
    }, 110);
    if (key === 'right' || key === 'a') show(index + 1);
    else if (key === 'left' || key === 'b') show(index - 1);
    else if (key === 'up') stepLook(-1);
    else if (key === 'down') stepLook(1);
    else if (key === 'x') goto('now-playing');
    else if (key === 'y') goto('learn-menu');
    else if (key === 'start' || key === 'select') goto('home');
  }

  document.querySelectorAll('.themerow-step').forEach((b) => {
    b.addEventListener('click', () => stepLook(Number(b.dataset.step)));
  });

  const KEYS = { ArrowLeft: 'left', ArrowRight: 'right', a: 'a', b: 'b', x: 'x', y: 'y' };
  document.addEventListener('keydown', (e) => {
    if (e.metaKey || e.ctrlKey || e.altKey) return;
    if (e.target.closest('video, input, textarea')) return;
    const key = KEYS[e.key];
    if (key) press(key);
  });

  // Reading a paragraph puts its screen on the handheld.
  const beats = [...document.querySelectorAll('[data-screen]')];
  if ('IntersectionObserver' in window) {
    const seen = new IntersectionObserver((entries) => {
      entries.forEach((entry) => {
        if (!entry.isIntersecting) return;
        beats.forEach((b) => b.classList.toggle('is-on', b === entry.target));
        goto(entry.target.dataset.screen);
      });
    }, { rootMargin: '-45% 0px -45% 0px' });
    beats.forEach((b) => seen.observe(b));
  }

  setLook(look);
})();
