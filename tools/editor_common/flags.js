// The stars of the Assets and Sounds tabs (tools/asset_flags.py, user_data/asset_flags.json):
// the author's lists of files to import, remove, look at or leave out, each with a note, which a session
// can read. Kept at once, without the tab's Save or Undo, and every open tab shows it. A key is
// an imported id ("sfx/button") or an install file's archive or folder and its name
// ("Data/Heroes3.snd/chest.wav"). Include it after page.js.
//   Flags.all()             {key: {list, note, ...}}
//   Flags.get(key)          one of them, or undefined
//   Flags.set(key, list)    flags it on that list; null takes the flag off, '' picks the list by its key
//   Flags.setAll(keys, list)  the same for many at once, written together
//   Flags.note(key, text)   its note
//   Flags.clear(keys)       takes those flags off
//   Flags.mark(node, key)   gives a star its colour and words
//   Flags.onchange          set by a page that shows them
const Flags = (() => {
  const LISTS = {import: ['Import', 'Bring it into the game'], remove: ['Remove', 'Take it out of the import'], look: ['Look at', 'Worth a look'],
    never: ['Not interested', 'Leave it out of every list and count of the Assets tab']};
  document.head.append(Object.assign(document.createElement('style'), {textContent:
    '.f-import { --f: #ffd040; } .f-remove { --f: #ff7a6a; } .f-look { --f: #6ac8ff; } .f-never { --f: #8a8474; } .flag-failed { color: #ff9a6a; }'}));
  let now = {}, queue = Promise.resolve();
  // The notes of flags taken off, for a second thought.
  const notes = {};
  const channel = new BroadcastChannel('editors.flags');
  const changed = () => { if (api.onchange) api.onchange(); };
  function show(flags) {
    if (flags) { now = flags; changed(); return; }
    // No file yet: the stars this browser kept before there was one.
    let old = [];
    try { old = JSON.parse(localStorage.getItem('assets.flags') || '[]'); } catch (e) { /* private window */ }
    now = {};
    if (old.length) put(Object.fromEntries(old.map(key => [key, {list: usual(key), note: ''}])));
    else changed();
  }
  const load = async () => {
    const answer = await (await fetch('../assets/flags')).json();
    if (answer.error) throw new Error(answer.error);
    show(answer.flags);
  };
  // An install file is flagged to import it, an imported one to look at it.
  const usual = key => /\.\w+$/.test(key) ? 'import' : 'look';
  function put(changes) {
    for (const [key, flag] of Object.entries(changes)) {
      if (flag) now[key] = {...now[key], ...flag};
      else { if (now[key]?.note) notes[key] = now[key].note; delete now[key]; }
    }
    api.failed = '';
    changed();
    // One after another, so quick clicks are each written over the one before.
    queue = queue.then(() => keep(changes));
  }
  async function keep(changes) {
    let errors;
    try {
      errors = (await (await fetch('../assets/flags', {method: 'POST', headers: {'Content-Type': 'application/json', 'X-Tool': 'assets'},
        body: JSON.stringify({set: changes})})).json()).errors;
    } catch (e) {
      errors = ['the editor server did not answer (is tools/main_editor.py still running?)'];
    }
    if (errors.length) { api.failed = 'Flag not kept: ' + errors.join(' '); changed(); } else channel.postMessage('changed');
  }
  channel.onmessage = () => load().catch(() => {});
  const api = {
    LISTS, onchange: null, failed: '', load, show,
    all: () => now,
    get: key => now[key],
    set: (key, list) => api.setAll([key], list),
    setAll: (keys, list) => put(Object.fromEntries(keys.map(key => [key, list === null ? null : {list: list || usual(key), note: now[key]?.note ?? notes[key] ?? ''}]))),
    note: (key, text) => (now[key] || text) && put({[key]: {list: now[key]?.list || usual(key), note: text}}),
    clear: keys => put(Object.fromEntries(keys.map(key => [key, null]))),
    mark(node, key) {
      const flag = now[key];
      node.classList.remove('on', ...Object.keys(LISTS).map(list => 'f-' + list));
      if (flag) node.classList.add('on', 'f-' + flag.list);
      node.title = flag ? `Flagged: ${LISTS[flag.list][0].toLowerCase()}${flag.note ? '\n' + flag.note : ''}\nClick to take it off; right-click for the lists`
        : 'Flag it, to import, remove or look at (kept in user_data/asset_flags.json); right-click for the lists';
      return node;
    },
    // A small menu of the lists under the mouse; set: what a choice does, if not api.set.
    menu(event, key, set = list => api.set(key, list)) {
      event.preventDefault(); event.stopPropagation();
      document.querySelector('.flag-menu')?.remove();
      const box = Object.assign(document.createElement('div'), {className: 'flag-menu'});
      const zoom = typeof uiScale === 'function' ? uiScale() : 1;
      box.style.cssText = `position:fixed;left:${event.clientX / zoom}px;top:${event.clientY / zoom}px;z-index:30;background:#2a251d;border:1px solid #8a6a2a;border-radius:4px;display:flex;flex-direction:column;padding:3px;font-size:calc(13px * var(--text, 1))`;
      const line = (words, cls, act) => {
        const b = Object.assign(document.createElement('button'), {className: 'small ' + cls, textContent: words, onclick: act});
        b.style.cssText = 'text-align:left;border:0;background:none;color:var(--f, #b8b09a);padding:3px 10px';
        box.append(b);
      };
      for (const [list, [name]] of Object.entries(LISTS)) line('\u2605 ' + name, 'f-' + list, () => set(list));
      if (now[key]) line('No flag', '', () => set(null));
      document.body.append(box);
      const size = box.getBoundingClientRect();
      if (size.right > innerWidth) box.style.left = (innerWidth - size.width) / zoom + 'px';
      if (size.bottom > innerHeight) box.style.top = (innerHeight - size.height) / zoom + 'px';
      const away = () => { box.remove(); for (const name of ['click', 'scroll', 'contextmenu', 'keydown']) removeEventListener(name, away, true); };
      setTimeout(() => {
        addEventListener('click', () => setTimeout(away), {once: true, capture: true});
        for (const name of ['scroll', 'contextmenu', 'keydown']) addEventListener(name, away, true);
      });
    },
  };
  return api;
})();
