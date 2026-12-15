// The game's own pictures beside an entry's words (tools/previews.py): cards(),
// the cards as the game draws them; film(), a spell cast in a run; and charts of
// its numbers: power(), levels(). One preview is drawn at a time: while the game
// draws, only the last change waits.
const Previews = (() => {
  const el = (tag, props = {}, ...kids) => { const n = document.createElement(tag); Object.assign(n, props); n.append(...kids); return n; };
  const LEVELS = ['Basic', 'Advanced', 'Expert', 'Ultimate'];
  // One hue, darker to lighter with the level (dataviz's ordinal check, on #1d1d1d).
  const INKS = ['#85601f', '#b5862f', '#deb14c', '#f9e3a6'];
  const number = v => { const n = Number(v); return Math.abs(n) >= 100 ? String(Math.round(n)) : String(Math.round(n * 100) / 100); };
  const address = (what, kind, id, changes) => `preview/${what}/${kind}/${id}/` + btoa(unescape(encodeURIComponent(JSON.stringify(changes))))
    .replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '') + '/';

  // Draws the last thing asked for, some moments after the last change.
  function drawer(wait, start, done) {
    let timer = null, busy = false, next = null, shown = '';
    async function go() {
      if (busy || !next) return;
      const {base} = next;
      next = null;
      if (base === shown) return;
      busy = true;
      start();
      let files = null;
      try { const answer = await fetch(base + 'index.json'); if (answer.ok) files = await answer.json(); } catch (e) { /* the server stopped */ }
      busy = false;
      if (next && next.base !== base) { go(); return; }
      next = null;
      shown = files ? base : '';
      await done(files, base);
    }
    return {ask(base, now) { next = {base}; clearTimeout(timer); timer = setTimeout(go, now ? 0 : wait); if (base !== shown && !busy) start(); }};
  }

  // ---------------------------------------------------------------- the cards
  // titles: {file name: heading}. fallback(): nodes to show when the game can't draw.
  function cards({titles, fallback}) {
    const state = el('div', {className: 'pv-state'}), box = el('div', {className: 'pv-cards'});
    let of = '';
    const draw = drawer(500, () => { state.textContent = 'The game is drawing the cards…'; box.classList.add('old'); }, async (files, base) => {
      box.classList.remove('old');
      if (!files) { state.textContent = 'The game couldn\'t draw the cards (Godot not found, or it failed): drawn by the page instead.'; box.replaceChildren(...fallback()); return; }
      state.textContent = '';
      box.replaceChildren(...files.filter(f => f.endsWith('.png')).map(f =>
        el('div', {}, el('h4', {textContent: titles[f.slice(0, -4)] || f}), el('img', {src: base + f}))));
    });
    return {node: el('div', {}, state, box), ask(kind, entry, settings) {
      if (of !== entry.id) { of = entry.id; box.replaceChildren(...fallback()); }
      draw.ask(address('cards', kind, entry.id, {entry, settings}));
    }};
  }

  // ---------------------------------------------------------------- the film
  // got(stats) is told the numbers of each new film.
  function film({got}) {
    const state = el('div', {className: 'pv-state'}), canvas = el('canvas', {width: 480, height: 360});
    const what = el('div', {className: 'pv-did'}), bar = el('input', {type: 'range', min: 0, max: 59, value: 0});
    const play = el('button', {className: 'small', textContent: 'Pause'});
    let sheet = null, stats = null, frame = 0, playing = true, last = 0;
    const show = () => {
      if (!sheet) return;
      const f = stats.film;
      canvas.width = f.width; canvas.height = f.height;
      canvas.getContext('2d').drawImage(sheet, frame % f.columns * f.width, Math.floor(frame / f.columns) * f.height, f.width, f.height, 0, 0, f.width, f.height);
      bar.max = f.frames - 1; bar.value = frame;
    };
    const tick = at => {
      requestAnimationFrame(tick);
      if (!sheet || !playing || document.hidden || at - last < 1000 / stats.film.fps) return;
      last = at; frame = (frame + 1) % stats.film.frames; show();
    };
    requestAnimationFrame(tick);
    play.onclick = () => { playing = !playing; play.textContent = playing ? 'Pause' : 'Play'; };
    bar.oninput = () => { playing = false; play.textContent = 'Play'; frame = Number(bar.value); show(); };
    const forget = () => { sheet = null; stats = null; what.textContent = ''; canvas.getContext('2d').clearRect(0, 0, canvas.width, canvas.height); got(null); };
    const draw = drawer(900, () => { state.textContent = 'The game is casting it (about 10 seconds)…'; canvas.classList.add('old'); }, async (files, base) => {
      canvas.classList.remove('old');
      if (!files) { forget(); state.textContent = 'The game couldn\'t cast this one (Godot not found, or it failed).'; return; }
      const said = await (await fetch(base + 'stats.json')).json(), img = new Image();
      img.src = base + 'sheet.webp';
      await img.decode();
      sheet = img; stats = said; frame = 0; state.textContent = '';
      const c = said.cast;
      what.textContent = !c.done ? 'It found nothing to be cast at here.'
        : [c.damage > 0 ? `${number(c.damage)} damage to ${c.hurt} of ${c.enemies} enemies in ${number(c.seconds)} s` : '', c.healed > 0 ? `${number(c.healed)} Hit Points healed` : '', c.immune ? `${c.immune} immune` : '']
          .filter(Boolean).join(' · ') || 'Cast; it deals no damage.';
      show(); got(said);
    });
    let of = '';
    return {node: el('div', {className: 'pv-film'}, state, canvas, el('div', {className: 'pv-row'}, play, bar), what),
      ask(entry, settings, level, power) {
        if (of !== entry.id) { of = entry.id; forget(); }
        if (entry.status !== 'enabled' || !entry.behavior) { state.textContent = 'Not in the game yet: nothing to cast.'; return; }
        draw.ask(address('effect', 'spell', entry.id, {entry, settings, level, power}));
      }};
  }

  // ---------------------------------------------------------------- the charts
  const svg = (tag, attrs = {}, text) => { const n = document.createElementNS('http://www.w3.org/2000/svg', tag); for (const [k, v] of Object.entries(attrs)) n.setAttribute(k, v); if (text !== undefined) n.textContent = text; return n; };
  const stepFor = top => { const p = 10 ** Math.floor(Math.log10(top / 5)); return [1, 2, 2.5, 5, 10].map(m => m * p).find(v => v * 5 >= top); };
  // A line per level of one hit's damage by Spell Power, a dashed line at the
  // Hero's. Levels that deal the same share a line and a name.
  function power(curves, at) {
    const W = 480, H = 230, L = 44, R = 12, T = 10, B = 34, most = curves[0].length - 1;
    const lines = [];
    curves.forEach((c, i) => { const same = lines.find(l => l.c.every((v, p) => Math.abs(v - c[p]) < 0.01)); if (same) same.names.push(LEVELS[i]); else lines.push({c, ink: INKS[i], names: [LEVELS[i]]}); });
    const most_damage = Math.max(1, ...curves.flat()), step = stepFor(most_damage), steps = Math.ceil(most_damage / step), top = step * steps;
    const x = p => L + p / most * (W - L - R), y = v => H - B - v / top * (H - T - B);
    const pic = svg('svg', {viewBox: `0 0 ${W} ${H}`, class: 'pv-chart', role: 'img', 'aria-label': 'Damage of one hit by Spell Power'});
    for (let i = 0; i <= steps; i++) pic.append(svg('line', {x1: L, x2: W - R, y1: y(step * i), y2: y(step * i), class: 'grid'}), svg('text', {x: L - 6, y: y(step * i) + 4, 'text-anchor': 'end'}, number(step * i)));
    for (let p = 0; p <= most; p += 5) pic.append(svg('text', {x: x(p), y: H - B + 15, 'text-anchor': 'middle'}, p));
    pic.append(svg('text', {x: (L + W - R) / 2, y: H - 3, 'text-anchor': 'middle'}, 'Spell Power'), svg('line', {x1: x(at), x2: x(at), y1: T, y2: H - B, class: 'now'}));
    for (const l of lines) pic.append(svg('polyline', {points: l.c.map((v, p) => x(p) + ',' + y(v)).join(' '), fill: 'none', stroke: l.ink, 'stroke-width': 2, 'stroke-linejoin': 'round'}));
    const hair = svg('line', {y1: T, y2: H - B, class: 'hair', visibility: 'hidden'}), tip = el('div', {className: 'pv-tip', hidden: true});
    pic.append(hair);
    const key = ink => { const k = el('i'); k.style.background = ink; return k; };
    const box = el('div', {className: 'pv-plot'}, pic, tip);
    pic.onpointermove = e => {
      const r = pic.getBoundingClientRect(), p = Math.max(0, Math.min(most, Math.round(((e.clientX - r.left) / r.width * W - L) / (W - L - R) * most)));
      hair.setAttribute('x1', x(p)); hair.setAttribute('x2', x(p)); hair.setAttribute('visibility', 'visible');
      tip.replaceChildren(el('div', {textContent: 'Spell Power ' + p}), ...[...lines].reverse().map(l => el('div', {}, key(l.ink), el('b', {textContent: number(l.c[p])}), ' ' + l.names.join(', '))));
      tip.hidden = false;
      tip.style.left = x(p) / W * 100 + '%'; tip.classList.toggle('left', p > most / 2);
    };
    pic.onpointerleave = () => { hair.setAttribute('visibility', 'hidden'); tip.hidden = true; };
    return el('div', {}, el('h4', {textContent: 'Damage of one hit, by Spell Power (dashed: the Hero in the film)'}), box,
      el('div', {className: 'pv-legend'}, ...lines.map(l => el('span', {}, key(l.ink), l.names.join(', ')))));
  }
  // rows: [{name, values: [by level], text: [as shown]}]: a table, each value with
  // a bar as long as its share of the row's largest.
  function levels(title, rows) {
    const count = Math.max(0, ...rows.map(r => r.values.length));
    return el('div', {}, el('h4', {textContent: title}), el('table', {className: 'pv-table'},
      el('tr', {}, el('th'), ...LEVELS.slice(0, count).map(l => el('th', {textContent: l}))),
      ...rows.map(r => {
        const top = Math.max(...r.values.map(v => Math.abs(v ?? 0)));
        return el('tr', {}, el('td', {textContent: r.name, title: r.help || ''}), ...Array.from({length: count}, (_, i) => {
          const v = r.values[i], bar = el('i');
          bar.style.width = (top ? Math.abs(v ?? 0) / top * 100 : 0) + '%'; bar.style.background = INKS[i];
          return el('td', {}, el('span', {textContent: v == null ? '–' : r.text ? r.text[i] : number(v)}), bar);
        }));
      })));
  }
  return {cards, film, power, levels, number, LEVELS};
})();
