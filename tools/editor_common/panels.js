// What every editing page shares (tools/main_editor.py), loaded first by each:
// - Side panels: a page's #left, #right or #side panel with a set width gets a
//   grip on its inner edge to resize it; kept per tab, double-click for the
//   page's own width.
// - Zoom: a page's select#zoom gets larger steps and is kept per tab.
// - Town picker: a page's select#town is shown as a row of town portraits,
//   one click each (the select stays, hidden, for the page's own code).
// - Help: the paragraphs under a page's heading fold behind "How to use".
// - Sizes: the interface size (CSS zoom) and text size (--text) set in the
//   tabs page's header; uiScale() is the zoom, for pointer maths.
// - Undo: Undo.attach({snap, put, mark}) keeps a history of the page's data,
//   one step per change, named after what changed. Ctrl+Z, Ctrl+Y.
// - Gold: the header's button or Ctrl+G puts {braces} round the selected words
//   of a text box, which the game writes in gold; on gold words, takes them off.
// - Inside the tabs page: the page's own Save bar is hidden (the tabs page's
//   header saves it), and the menu's keys are passed up.
(() => {
  const tab = location.pathname.split('/').filter(Boolean)[0] || 'page';
  const keep = (key, value) => { try { value === null ? localStorage.removeItem(key) : localStorage.setItem(key, value); } catch (e) { /* private window */ } };
  const kept = key => { try { return localStorage.getItem(key); } catch (e) { return null; } };
  const embedded = parent !== window;
  const tell = message => { if (embedded) parent.postMessage({tool: tab, ...message}, '*'); };
  const style = document.createElement('style');
  style.textContent = `
    .panel-grip { width: 6px; flex: none; cursor: col-resize; align-self: stretch; z-index: 4; background: transparent; }
    .panel-grip:hover, .panel-grip.on { background: #8a6a2a88; }
    body.panel-dragging { user-select: none; cursor: col-resize; }
    body.panel-dragging iframe, body.panel-dragging canvas { pointer-events: none; }
    .embedded #save, .embedded #revert, .embedded #state, .embedded .page-bar-gone { display: none !important; }
    .page-help { border-left: 3px solid #8a6a2a; background: #241f18; padding: 6px 10px 2px; margin: 4px 0 10px; border-radius: 0 4px 4px 0; max-width: 100ch; }
    .page-help p { color: #c8c0a8; }
    h1 .help-toggle { vertical-align: middle; margin-left: 6px; font: calc(12px * var(--text, 1)) sans-serif; padding: 1px 8px; background: #3a3226; color: #e8e0c8; border: 1px solid #554a36; border-radius: 3px; cursor: pointer; }
    h1 .help-toggle:hover { background: #4a3d24; }
    #state.dirty { color: #ffd040; }
    .town-picker { display: inline-flex; gap: 4px; flex-wrap: wrap; vertical-align: middle; }
    .town-picker button { display: flex; flex-direction: column; align-items: center; gap: 1px; padding: 3px 4px 2px; min-width: 52px;
      background: #26221c; border: 1px solid #4a4030; border-radius: 4px; cursor: pointer; color: #b8b09a; font: calc(11px * var(--text, 1)) sans-serif; text-transform: capitalize; }
    .town-picker button:hover { background: #332d24; border-color: #8a7a5a; color: #e8e0c8; }
    .town-picker button.on { background: #4a3d24; border-color: #ffd040; color: #fff; box-shadow: 0 0 0 1px #ffd040; }
    .town-picker img { height: 40px; width: auto; image-rendering: pixelated; display: block; }
    .town-picker .none { height: 40px; width: 36px; display: flex; align-items: center; justify-content: center; font-size: 20px; color: #6f6858; }`;
  document.head.append(style);

  // ------------------------------------------------------------ a tab that can't load
  // The server says why its data can't be read (page_server.py); the page says it.
  const plainFetch = window.fetch;
  window.fetch = async (url, ...rest) => {
    const answer = await plainFetch.call(window, url, ...rest);
    if (url === 'data' && !answer.ok) {
      const why = (await answer.clone().json().catch(() => ({}))).error || 'error ' + answer.status;
      const box = Object.assign(document.createElement('div'), {textContent: 'This tab can\'t load its data: ' + why
        + '. Fix the file it names, then reload the tab.'});
      box.style.cssText = 'position:fixed;inset:0 0 auto 0;z-index:99;background:#5a2018;color:#fff;padding:12px 16px;font:calc(14px * var(--text, 1)) sans-serif';
      document.body.append(box);
    }
    return answer;
  };

  // ------------------------------------------------------------ sizes
  const sizes = () => {
    document.documentElement.style.zoom = kept('editors.ui') || '';
    document.documentElement.style.setProperty('--text', kept('editors.text') || '1');
  };
  sizes();
  addEventListener('storage', e => {
    if (e.key === 'editors.ui' || e.key === 'editors.text') { sizes(); dispatchEvent(new Event('resize')); }
  });
  // The interface zoom: mouse positions and boxes come in zoomed pixels.
  window.uiScale = () => parseFloat(document.documentElement.style.zoom) || 1;

  // ------------------------------------------------------------ panels and zoom
  function grip(panel) {
    const outer = getComputedStyle(panel.parentElement), look = getComputedStyle(panel);
    if (!outer.display.includes('flex') || outer.flexDirection.startsWith('column') || Number(look.flexGrow) > 0) return;
    const leftSide = panel.id === 'left';
    const key = `editors.panel.${tab}.${panel.id}`;
    const own = panel.style.width;
    const set = width => { panel.style.width = width + 'px'; panel.style.flex = 'none'; panel.style.maxWidth = 'none'; dispatchEvent(new Event('resize')); };
    const was = Number(kept(key));
    if (was > 0) set(was);
    const g = document.createElement('div');
    g.className = 'panel-grip';
    g.title = 'Drag to resize; double-click for the page\'s own width';
    leftSide ? panel.after(g) : panel.before(g);
    g.onpointerdown = e => { g.setPointerCapture(e.pointerId); g.classList.add('on'); document.body.classList.add('panel-dragging'); e.preventDefault(); };
    g.onpointermove = e => {
      if (!g.classList.contains('on')) return;
      const box = panel.getBoundingClientRect();
      const width = (leftSide ? e.clientX - box.left : box.right - e.clientX) / uiScale();
      set(Math.round(Math.max(160, Math.min(innerWidth / uiScale() - 240, width))));
    };
    g.onpointerup = () => {
      g.classList.remove('on');
      document.body.classList.remove('panel-dragging');
      keep(key, Math.round(panel.getBoundingClientRect().width / uiScale()));
    };
    g.ondblclick = () => { panel.style.width = own; panel.style.flex = ''; panel.style.maxWidth = ''; keep(key, null); dispatchEvent(new Event('resize')); };
  }
  function zoom(select) {
    const steps = [...select.options].map(o => Number(o.value || o.textContent));
    for (const step of [2, 2.5, 3, 4]) if (step > Math.max(...steps)) select.append(new Option(String(step)));
    const key = `editors.zoom.${tab}`, was = kept(key);
    if (was && [...select.options].some(o => o.value === was)) select.value = was;
    select.addEventListener('change', () => keep(key, select.value));
  }

  // ------------------------------------------------------------ town picker
  // The portraits come from the imported art: town/<id>/portrait (the Town
  // list's), else town/<id> (the small one).
  function towns(select) {
    const bar = document.createElement('span');
    bar.className = 'town-picker';
    const label = select.closest('label');
    if (label) { label.style.display = 'none'; label.after(bar); } else { select.style.display = 'none'; select.after(bar); }
    const pick = value => { if (select.value === value) return; select.value = value; select.dispatchEvent(new Event('change', {bubbles: true})); mark(); };
    const mark = () => { for (const b of bar.children) b.classList.toggle('on', b.dataset.value === select.value); };
    const build = () => {
      bar.replaceChildren(...[...select.options].map(option => {
        const b = document.createElement('button');
        b.type = 'button';
        b.dataset.value = option.value;
        b.title = option.textContent;
        if (option.value) {
          const img = document.createElement('img');
          img.alt = '';
          img.src = `art/town/${option.value}/portrait.png`;
          img.onerror = () => { if (!img.dataset.second) { img.dataset.second = '1'; img.src = `art/town/${option.value}.png`; } else img.replaceWith(Object.assign(document.createElement('span'), {className: 'none', textContent: '?'})); };
          b.append(img);
        } else b.append(Object.assign(document.createElement('span'), {className: 'none', textContent: '∅'}));
        b.append(option.textContent.replace(/\s*\(.*\)$/, ''));
        b.onclick = () => pick(option.value);
        return b;
      }));
      mark();
    };
    new MutationObserver(build).observe(select, {childList: true});
    // The page may set the value itself.
    let last = null;
    setInterval(() => { if (select.value !== last) { last = select.value; mark(); } }, 200);
    build();
  }

  // ------------------------------------------------------------ help
  function help() {
    const heading = [...document.querySelectorAll('h1')].find(h => !h.id);
    if (!heading) return;
    const paragraphs = [];
    for (let next = heading.nextElementSibling; next && next.tagName === 'P'; next = next.nextElementSibling) paragraphs.push(next);
    if (!paragraphs.length) return;
    const box = document.createElement('div');
    box.className = 'page-help';
    heading.after(box);
    box.append(...paragraphs);
    const button = document.createElement('button');
    button.className = 'small help-toggle';
    heading.append(' ', button);
    const key = `editors.help.${tab}`;
    const set = shown => {
      box.hidden = !shown;
      button.textContent = shown ? 'Hide help' : '? How to use';
      keep(key, shown ? null : '0');
    };
    button.onclick = () => set(box.hidden);
    set(kept(key) !== '0');
  }

  // ------------------------------------------------------------ undo
  // A page attaches {snap: () => its data, put: data => shows it (may be async),
  // mark: dirty => shows whether it differs from the file, and optionally
  // describe: (before, after) => a step's name, or null for the usual one}. It calls
  // Undo.loaded() after reading the file and Undo.touch() after a change
  // (page.js does both). Keys ending in "stamp" or "stamps" are the files' fingerprints:
  // never undone. Every step remembers those it was made on: once a file was changed
  // elsewhere, an older step can still be looked at, but not saved (Undo.outdated()).
  // A page whose snap leaves the fingerprints out also attaches stamps: () => {name: them}.
  const Undo = (() => {
    const LIMIT = 100, JOIN_MS = 1200;
    let src = null, items = [], at = -1, savedSnap = null, fileState = '', lastTime = 0, busy = false, queued = false;
    const strip = value => {
      if (!value || typeof value !== 'object' || Array.isArray(value)) return value;
      const out = {};
      for (const [k, v] of Object.entries(value)) if (!/stamps?$/.test(k)) out[k] = v;
      return out;
    };
    const take = () => JSON.stringify(strip(src.snap()));
    const stamps = () => src.stamps ? src.stamps()
      : Object.fromEntries(Object.entries(src.snap() || {}).filter(([k]) => /stamps?$/.test(k)));
    const clock = () => new Date().toLocaleTimeString([], {hour: '2-digit', minute: '2-digit', second: '2-digit'});
    // The name of a step: the first changed place, with old and new values.
    const short = v => { const s = typeof v === 'string' ? JSON.stringify(v) : JSON.stringify(v) ?? 'nothing'; return s.length > 32 ? s.slice(0, 30) + '…' : s; };
    function differences(a, b, path, out) {
      if (out.length > 20) return;
      if (JSON.stringify(a) === JSON.stringify(b)) return;
      // A short list of plain values, such as a spot [x, y], is one value.
      const plain = v => Array.isArray(v) && v.length <= 4 && v.every(x => x === null || typeof x !== 'object');
      if (plain(a) && plain(b)) { out.push({path, what: 'changed', a, b}); return; }
      if (a && b && typeof a === 'object' && typeof b === 'object' && Array.isArray(a) === Array.isArray(b)) {
        if (Array.isArray(a) && a.length !== b.length) { out.push({path, what: b.length > a.length ? 'added' : 'removed', a, b}); return; }
        for (const k of new Set([...Object.keys(a), ...Object.keys(b)])) {
          const item = Array.isArray(a) ? (b[k] ?? a[k]) : null;
          const name = item && typeof item === 'object' ? (item.name || item.id || item.text || Number(k) + 1) : Array.isArray(a) ? Number(k) + 1 : k;
          differences(a[k], b[k], [...path, typeof name === 'string' && name.length > 30 ? name.slice(0, 28) + '…' : name], out);
        }
        return;
      }
      out.push({path, what: 'changed', a, b});
    }
    function describe(before, after) {
      const own = src.describe?.(before, after);
      if (own) return own;
      const out = [];
      differences(before, after, [], out);
      if (!out.length) return 'Changed';
      const first = out[0];
      const inner = first.path.filter(p => !['data', 'towns', 'entries', 'texts', 'changes'].includes(p));
      const where = (inner.length ? inner : first.path).join(' › ') || 'everything';
      const text = first.what === 'changed' ? `${where}: ${short(first.a)} → ${short(first.b)}` : `${where}: ${first.what}`;
      return out.length > 1 ? `${text} (+${out.length - 1} more)` : text;
    }
    const post = () => tell({history: {items: items.map(i => ({label: i.label, time: i.time, saved: i.snap === savedSnap})), at}});
    // The file state a step was made on; one that shows what the file holds is on the file as it is.
    const baseOf = item => item.snap === savedSnap ? fileState : item.base;
    function push(snap, label, base) {
      items = items.slice(0, at + 1);
      items.push({snap, label, base, time: clock()});
      if (items.length > LIMIT) items.shift();
      at = items.length - 1;
      lastTime = Date.now();
    }
    function check() {
      queued = false;
      if (!src || busy || at < 0) return;
      const snap = take();
      const top = items[at];
      if (snap === top.snap) return;
      const label = describe(JSON.parse(top.snap), JSON.parse(snap));
      // Typing in one field makes one step, not one a letter.
      if (at > 0 && at === items.length - 1 && top.label.split(':')[0] === label.split(':')[0] && top.snap !== savedSnap
          && Date.now() - lastTime < JOIN_MS) {
        const before = JSON.parse(items[at - 1].snap);
        Object.assign(top, {snap, label: describe(before, JSON.parse(snap)), time: clock()});
        lastTime = Date.now();
      } else push(snap, label, baseOf(top));
      post();
    }
    async function go(to) {
      if (!src || busy || document.body.inert || to < 0 || to >= items.length || to === at) return;
      busy = true;
      at = to;
      const value = JSON.parse(items[at].snap), now = src.snap();
      if (now && typeof now === 'object') for (const k of Object.keys(now)) if (/stamps?$/.test(k)) value[k] = now[k];
      try { await src.put(value); } finally { busy = false; }
      src.mark?.(items[at].snap !== savedSnap);
      lastTime = 0;
      post();
    }
    return {
      attach(source) { src = source; },
      attached: () => !!src,
      // After reading the file: the first step, or back at the saved state
      // (after Save), or a new step (after Revert, so it can be undone).
      // ownSave: only this page changed the files, so the steps made on them as they
      // were can still be saved.
      loaded(ownSave = false) {
        if (!src || busy) return;
        const snap = take(), before = at < 0 ? '' : baseOf(items[at]);
        fileState = JSON.stringify(stamps());
        if (ownSave) for (const item of items) if (item.base === before) item.base = fileState;
        savedSnap = snap;
        if (at < 0 || items[at].snap !== snap) push(snap, at < 0 ? 'Opened' : 'Read from the file (Revert)', fileState);
        items[at].base = fileState;
        lastTime = 0;
        post();
      },
      touch() { if (src && !busy && !queued) { queued = true; setTimeout(check, 0); } },
      undo: () => go(at - 1),
      redo: () => go(at + 1),
      go,
      busy: () => busy,
      // The files' fingerprints as the page last read them.
      stamps: () => src ? stamps() : {},
      // Why the step shown can't be saved, or ''.
      outdated: () => at >= 0 && baseOf(items[at]) !== fileState
        ? 'Not saved: this step is from before the file was changed elsewhere. Copy what you need from it, then press Revert and make the change again.' : '',
    };
  })();
  window.Undo = Undo;

  // ------------------------------------------------------------ gold words
  const isText = n => n && (n.tagName === 'TEXTAREA' || (n.tagName === 'INPUT' && n.type === 'text')) && !n.readOnly && !n.disabled;
  // The selected part of a box as [from, to, gold already]: the word at the
  // cursor when nothing is selected, without the spaces at its ends. Null when
  // there is none.
  function goldPart(box) {
    const text = box.value;
    let from = box.selectionStart, to = box.selectionEnd;
    const open = text.lastIndexOf('{', from - 1), close = text.indexOf('}', to);
    // Inside gold words, or all of them with a brace: the whole of them.
    if (open >= 0 && close >= 0 && !text.slice(open + 1, close).match(/[{}]/)) return [open, close + 1, true];
    if (from === to) {
      while (from > 0 && /[^\s{}]/.test(text[from - 1])) from--;
      while (to < text.length && /[^\s{}]/.test(text[to])) to++;
    }
    while (from < to && /\s/.test(text[from])) from++;
    while (to > from && /\s/.test(text[to - 1])) to--;
    if (from === to) return null;
    const part = text.slice(from, to);
    return [from, to, /^\{[^{}]*\}$/.test(part)];
  }
  function gild() {
    const box = document.activeElement;
    const part = isText(box) ? goldPart(box) : null;
    if (!part) return;
    const [from, to, was] = part;
    const words = box.value.slice(from, to).replace(/[{}]/g, '');
    box.focus();
    box.setSelectionRange(from, to);
    // As typed, so the page's own listeners and undo hear of it.
    document.execCommand('insertText', false, was ? words : `{${words}}`);
    if (document.activeElement === box) box.setSelectionRange(from, from + words.length + (was ? 0 : 2));
  }
  const tellGold = () => {
    const box = document.activeElement, part = isText(box) ? goldPart(box) : null;
    tell({gold: part ? (part[2] ? 'off' : 'on') : ''});
  };
  ['selectionchange', 'select', 'keyup', 'mouseup', 'focusin', 'focusout'].forEach(what => document.addEventListener(what, () => setTimeout(tellGold, 0)));

  // ------------------------------------------------------------ inside the tabs page
  function embed() {
    document.documentElement.classList.add('embedded');
    const save = document.getElementById('save'), revert = document.getElementById('revert');
    tell({page: {save: !!save, undo: Undo.attached()}});
    if (save) {
      const bar = save.parentElement;
      const notes = bar.querySelector('#notes');
      if (notes) bar.after(notes);
      const others = [...bar.children].filter(n => !['save', 'revert', 'state'].includes(n.id));
      if (!others.length) bar.classList.add('page-bar-gone');
    }
    addEventListener('message', e => {
      if (e.source !== parent || !e.data) return;
      const d = e.data.do;
      if (d === 'save' && save && !save.disabled) save.click();
      if (d === 'revert' && revert && !revert.disabled) revert.click();
      if (d === 'gold') gild();
      if (d === 'undo') Undo.undo();
      if (d === 'redo') Undo.redo();
      if (d === 'goto') Undo.go(e.data.to);
    });
  }
  const start = () => {
    ['left', 'right', 'side'].forEach(id => { const panel = document.getElementById(id); if (panel) grip(panel); });
    const zoomBox = document.getElementById('zoom');
    if (zoomBox && zoomBox.tagName === 'SELECT') zoom(zoomBox);
    const townBox = document.getElementById('town');
    if (townBox && townBox.tagName === 'SELECT') towns(townBox);
    help();
    if (embedded) embed();
  };
  document.readyState === 'loading' ? addEventListener('DOMContentLoaded', start) : start();

  addEventListener('keydown', e => {
    const ctrl = e.ctrlKey || e.metaKey, k = e.key.toLowerCase();
    // Ctrl+S saves on a page that doesn't do it itself (page.js does).
    if (ctrl && k === 's' && typeof Page === 'undefined') {
      const save = document.getElementById('save');
      if (save) { e.preventDefault(); if (!save.disabled) save.click(); }
      return;
    }
    if (ctrl && k === 'g') { e.preventDefault(); gild(); return; }
    if (ctrl && Undo.attached() && (k === 'z' || k === 'y')) {
      e.preventDefault();
      (k === 'y' || e.shiftKey) ? Undo.redo() : Undo.undo();
      return;
    }
    if (!embedded) return;
    const menuKey = (e.altKey && (/^[0-9]$/.test(e.key) || e.key === 'ArrowUp' || e.key === 'ArrowDown')) || (ctrl && !e.shiftKey && (k === 'k' || k === 'b'));
    if (!menuKey) return;
    e.preventDefault();
    parent.postMessage({key: {key: e.key, alt: e.altKey, ctrl}}, '*');
  });
})();
