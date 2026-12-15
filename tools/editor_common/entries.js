// A list of entries in one data file (spells, skills) to browse and edit:
// a searchable list, the entry's words, every field in the shared form, and
// cards drawn as the game draws them. Used by spells_page.html and
// skills_page.html with Entries.init(options):
//   tool      the tab's name (tools/main_editor.py)
//   icon(e)   the picture for an entry, or ''
//   tag(e)    a few words after its name
//   texts(e)  [{label, help, path}]: its words, path inside the entry
//   cards(e)  [{title, node}]: previews
//   preview(e, cards)  optional, in place of drawing cards(e): the page shows its
//             own previews (previews.js); cards() gives the drawn ones
//   inGame(e) whether it works in the game (the "Only in the game" filter)
//   pick(entries)  optional: which of the entries found the list shows, in order
//   blank()   a new entry
//   parts(e)  optional [{label, help, path} or {label, help, node}]: more to edit
//             beside the words, a part of the entry in the shared form (path)
//             or the page's own editor (node, which calls Entries.changed())
//   notes     optional {kind, label, help}: a box for change notes
//             on each entry (notes.js, tools/change_notes.py), saved with Save
// A page without #add, #copy and #del can't add or remove entries.
const Entries = (() => {
  const $ = id => document.getElementById(id);
  const el = (tag, props = {}, ...kids) => { const n = document.createElement(tag); Object.assign(n, props); n.append(...kids); return n; };
  let opts = null, D = null, sel = null, saved = '', notesLoaded = {}, allOpen = false;
  const api = {};

  const get = (obj, path) => path.reduce((o, k) => (o == null ? undefined : o[k]), obj);
  const put = (obj, path, value) => { const last = path[path.length - 1]; get(obj, path.slice(0, -1))[last] = value; };
  const itemSchema = () => Form.resolve(D.schema.properties[D.key].items);
  const savedEntry = e => (JSON.parse(saved).find(x => x.id === e.id) || null);
  const notesDirty = () => opts.notes && Notes.dirty(D.notes, notesLoaded);
  function touched() { JSON.stringify(D.entries) === saved && !notesDirty() ? Page.clean() : Page.dirty(); list(); cards(); }

  async function load() {
    D = await (await fetch('data')).json();
    D.notes ||= {};
    if (!Page.restoring) { saved = JSON.stringify(D.entries); notesLoaded = JSON.parse(JSON.stringify(D.notes)); }
    api.D = D;
    sel = sel ? D.entries.find(e => e.id === sel.id) : null;
    sel = sel || D.entries.find(e => opts.inGame(e)) || D.entries[0];
    list(); show();
    Page.clean();
  }
  function list() {
    const find = $('find').value.toLowerCase();
    const found = D.entries.filter(e => (!$('ingame').checked || opts.inGame(e))
        && (!find || (e.name + ' ' + e.id + ' ' + opts.tag(e)).toLowerCase().includes(find)));
    const rows = (opts.pick ? opts.pick(found) : found).map(e => {
      const icon = el('img', {src: opts.icon(e)});
      icon.onerror = () => { icon.style.visibility = 'hidden'; };
      const was = savedEntry(e);
      const noted = opts.notes && ((D.notes[opts.notes.kind] || {})[e.id] || '').trim() !== ((notesLoaded[opts.notes.kind] || {})[e.id] || '').trim();
      const r = el('div', {className: 'row' + (e === sel ? ' sel' : '') + (JSON.stringify(was) === JSON.stringify(e) && !noted ? '' : ' changed')
          + (opts.inGame(e) ? '' : ' off')}, icon, el('span', {className: 'name', textContent: e.name}), el('span', {className: 'tag', textContent: opts.tag(e)}));
      r.onclick = () => { sel = e; list(); show(); };
      return r;
    });
    $('list').replaceChildren(...rows);
    if ($('count')) $('count').textContent = rows.length + ' of ' + D.entries.length;
  }
  function words() {
    const box = $('words');
    box.replaceChildren();
    for (const t of opts.texts(sel)) {
      const value = get(sel, t.path);
      if (typeof value !== 'string') continue;
      const long = t.path[t.path.length - 1] !== 'name';
      const input = el(long ? 'textarea' : 'input', {value});
      if (!long) input.type = 'text';
      const was = get(savedEntry(sel), t.path);
      const fit = () => { if (long) { input.style.height = 'auto'; input.style.height = input.scrollHeight + 2 + 'px'; } };
      input.classList.toggle('changed-field', was !== value);
      input.oninput = () => { put(sel, t.path, input.value); input.classList.toggle('changed-field', was !== input.value); fit(); touched(); };
      input.onchange = () => { if (allOpen) fields(); };
      requestAnimationFrame(fit);
      box.append(el('label', {className: 'f'}, t.label, t.help ? el('small', {textContent: '  ' + t.help}) : ''), input);
    }
    for (const part of opts.parts ? opts.parts(sel) : []) {
      let node = part.node;
      if (!node) {
        const schema = part.path.reduce((s, k) => Form.resolve(s.properties ? s.properties[k] : (s.items || {})), itemSchema());
        node = Form.build(D.schema, schema, get(sel, part.path), v => put(sel, part.path, v), part.path[part.path.length - 1]);
      }
      box.append(el('label', {className: 'f'}, part.label, part.help ? el('small', {textContent: '  ' + part.help}) : ''), node);
    }
    if (opts.notes) box.append(Notes.box({live: D.notes, loaded: notesLoaded, kind: opts.notes.kind, id: sel.id,
      label: opts.notes.label, help: opts.notes.help, changed: touched}));
  }
  function fields() {
    $('all').replaceChildren(Form.build(D.schema, itemSchema(), sel));
  }
  // The entry's name with its picture.
  function title() {
    const icon = el('img', {src: opts.icon(sel)});
    icon.onerror = () => icon.remove();
    $('title').replaceChildren(icon, sel.name);
  }
  function show() {
    if (!sel) return;
    title();
    $('sub').textContent = opts.sub ? opts.sub(sel) : sel.id;
    words();
    if (allOpen) fields(); else $('all').replaceChildren();
    cards();
  }
  function cards() {
    if (!sel) return;
    const drawn = () => opts.cards(sel).map(c => el('div', {}, el('h4', {textContent: c.title}), c.node));
    if (opts.preview) opts.preview(sel, drawn); else $('cards').replaceChildren(...drawn());
  }
  Form.changed = () => {
    touched();
    if (document.activeElement && !$('words').contains(document.activeElement)) words();
    else if (allOpen) fields();
    title();
    $('sub').textContent = opts.sub ? opts.sub(sel) : sel.id;
  };

  api.init = options => {
    opts = options;
    $('find').oninput = list;
    // Up and down move through the list when no field has the keys.
    addEventListener('keydown', ev => {
      if (!['ArrowUp', 'ArrowDown'].includes(ev.key) || ev.altKey || ev.ctrlKey) return;
      const at = document.activeElement;
      if (at && at !== $('find') && /^(INPUT|TEXTAREA|SELECT)$/.test(at.tagName)) return;
      const shown = [...$('list').children], i = shown.findIndex(r => r.classList.contains('sel'));
      const next = shown[Math.max(0, Math.min(shown.length - 1, i + (ev.key === 'ArrowDown' ? 1 : -1)))];
      if (next) { ev.preventDefault(); next.click(); $('list').querySelector('.sel')?.scrollIntoView({block: 'nearest'}); }
    });
    $('ingame').onchange = list;
    // Whether every field is shown is kept in this browser, per tab.
    const openKey = 'editors.allOpen.' + opts.tool;
    const setOpen = on => {
      allOpen = on;
      $('toggle').textContent = allOpen ? 'Hide every field' : 'Show every field';
      try { localStorage.setItem(openKey, on ? '1' : '0'); } catch (e) { /* private window */ }
    };
    let wasOpen = null;
    try { wasOpen = localStorage.getItem(openKey); } catch (e) { /* private window */ }
    // Shown at first when the window is wide enough for it beside the words.
    setOpen(wasOpen === null ? innerWidth >= 1800 : wasOpen === '1');
    $('toggle').onclick = () => { setOpen(!allOpen); show(); };
    if ($('add')) $('add').onclick = () => {
      const id = prompt('The new id (small letters, digits and _):');
      if (!id) return;
      const entry = Object.assign(Form.blank(itemSchema()), opts.blank ? opts.blank(id) : {}, {id});
      D.entries.push(entry); sel = entry; touched(); show();
    };
    if ($('copy')) $('copy').onclick = () => {
      const id = prompt('The copy\'s id:', sel.id + '_copy');
      if (!id) return;
      const entry = Object.assign(JSON.parse(JSON.stringify(sel)), {id});
      D.entries.splice(D.entries.indexOf(sel) + 1, 0, entry); sel = entry; touched(); show();
    };
    if ($('del')) $('del').onclick = () => {
      if (!confirm('Delete ' + sel.name + '? The game may name it elsewhere (the checks will say).')) return;
      D.entries.splice(D.entries.indexOf(sel), 1); sel = D.entries[0]; touched(); show();
    };
    Page.init({tool: opts.tool, load,
      body: () => ({stamp: D.stamp, entries: D.entries, ...(opts.notes ? {notes: Notes.changes(D.notes, notesLoaded)} : {})}),
      // Undo keeps the entries and notes; the rest of D is the file's schema.
      snap: () => (D ? {stamp: D.stamp, entries: D.entries, notes: D.notes} : null),
      put: value => {
        D.entries = value.entries;
        D.notes = value.notes || {};
        sel = (sel && D.entries.find(e => e.id === sel.id)) || D.entries[0];
        list(); show();
      }});
  };
  api.selected = () => sel;
  // Draws the list again, after the page's own choices for it changed (pick).
  api.list = () => list();
  // For a page's own editor (parts' node): after it changed the entry.
  api.changed = () => Form.changed();
  // Shows the entry again, as after picking it (a page's own editor that changes its shape).
  api.show = () => show();
  api.el = el;
  // A line of a card, with {keywords} in gold.
  api.line = text => {
    const p = el('p');
    String(text ?? '').split(/(\{[^}]*\})/).forEach(part => p.append(part.startsWith('{') ? el('span', {className: 'k', textContent: part.slice(1, -1)}) : part));
    return p;
  };
  api.card = (title, icon, lines, wide) => {
    const img = el('img', {src: icon});
    img.onerror = () => img.remove();
    return el('div', {className: 'card' + (wide ? ' wide' : '')}, el('h3', {textContent: title}), img, ...lines.map(api.line));
  };
  return api;
})();
