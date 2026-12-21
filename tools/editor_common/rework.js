// The Rework and Rebalance buttons of a spell, skill, Hero specialty or creature
// ability (tools/rework_tags.py, docs/REWORK-TAGS.md): the author's reminders,
// shown in every tab that has the entry. A click is kept at once, without the
// tab's Save or Undo, and every open tab shows it. A key is "<group>/<id>", as
// "spells/fireball". A spell or skill is tagged for every level (Full) or for its
// Ultimate only, one of them a kind. Include it after page.js.
//   Rework.box(key)    the buttons
//   Rework.marks(key)  a small mark for each tag, for a list's row: a dot, or a U
//                      in a ring for the Ultimate only
//   Rework.tags(key)   its tags
//   Rework.TAGS        {tag: [name, what it means]}
//   Rework.onchange    set by a page that counts or filters by them
// Boxes and marks on the page follow the tags by themselves.
const Rework = (() => {
  const el = (tag, props = {}, ...kids) => { const n = document.createElement(tag); Object.assign(n, props); n.append(...kids); return n; };
  const KINDS = {rework: ['Rework', 'How it works should change'], rebalance: ['Rebalance', 'Its numbers should change']};
  const TAGS = {};
  for (const [kind, [name, help]] of Object.entries(KINDS)) {
    TAGS[kind] = [name, help];
    TAGS[kind + '_ultimate'] = [name + ': Ultimate only', help + ', at Ultimate only'];
  }
  // The groups with an Ultimate level (rework_tags.WITH_ULTIMATE).
  const hasUltimate = key => /^(spells|skills)\//.test(key);
  const isUltimate = tag => tag.endsWith('_ultimate');
  const kindOf = tag => tag.replace('_ultimate', '');
  document.head.append(el('style', {textContent: `
    .t-rework, .t-rework_ultimate { --c: #ff9a4a; } .t-rebalance, .t-rebalance_ultimate { --c: #6ac8ff; }
    .reworks { display: flex; gap: 4px; flex-wrap: wrap; align-items: center; margin: 3px 0; }
    .reworks button { font: calc(11px * var(--text, 1)) sans-serif; padding: 0 7px; border-radius: 9px; border: 1px solid #4a4030; background: #1d1d1d; color: #8a8474; cursor: pointer; }
    .reworks button:hover { border-color: var(--c); color: var(--c); }
    .reworks button.on { border-color: var(--c); background: var(--c); color: #1d1d1d; font-weight: bold; }
    .reworks .kind { display: inline-flex; align-items: center; border: 1px solid #4a4030; border-radius: 9px; background: #1d1d1d; overflow: hidden; white-space: nowrap; }
    .reworks .kind.on { border-color: var(--c); }
    .reworks .kind > span { font: calc(11px * var(--text, 1)) sans-serif; padding: 0 5px 0 7px; color: #8a8474; } .reworks .kind.on > span { color: var(--c); }
    .reworks .kind button { border: 0; border-left: 1px solid #4a4030; border-radius: 0; padding: 0 6px; }
    .reworks .kind button:focus-visible { outline: 1px solid var(--c); outline-offset: -2px; }
    .reworks .failed { color: #ff9a6a; font: calc(12px * var(--text, 1)) sans-serif; }
    .rework-marks { white-space: nowrap; } .rework-marks i { display: inline-block; width: 9px; height: 9px; border-radius: 50%; background: var(--c); margin-left: 3px; }
    .rework-marks i.ultimate { box-sizing: border-box; width: 14px; height: 14px; border: 1px solid var(--c); background: none; color: var(--c); font: bold 9px/12px sans-serif; text-align: center; vertical-align: middle; }`}));
  let now = {}, failed = null, queue = Promise.resolve();
  const channel = new BroadcastChannel('editors.rework');
  const tags = key => now[key] || [];

  function fill(box) {
    const key = box.dataset.key;
    const button = (tag, label) => {
      const on = tags(key).includes(tag);
      const b = el('button', {type: 'button', className: 't-' + tag + (on ? ' on' : ''), textContent: label,
        title: `${TAGS[tag][1]}. Click to ${on ? 'remove the tag' : 'tag it'}: kept at once, no Save needed.`});
      b.setAttribute('aria-label', TAGS[tag][0]);
      b.setAttribute('aria-pressed', on);
      b.onclick = e => { e.stopPropagation(); turn(key, tag); };
      return b;
    };
    box.replaceChildren(...Object.entries(KINDS).map(([kind, [name]]) => hasUltimate(key)
      ? el('span', {className: `kind t-${kind}` + (tags(key).some(t => kindOf(t) === kind) ? ' on' : '')}, el('span', {textContent: name}),
        button(kind, 'Full'), button(kind + '_ultimate', 'Ultimate only'))
      : button(kind, name)), ...(failed && failed.key === key ? [el('span', {className: 'failed', textContent: failed.why})] : []));
    return box;
  }
  function dots(span) {
    const on = tags(span.dataset.marks);
    span.replaceChildren(...on.map(tag => el('i', {className: 't-' + tag + (isUltimate(tag) ? ' ultimate' : ''), textContent: isUltimate(tag) ? 'U' : '', title: 'Tagged: ' + TAGS[tag][0]})));
    return span;
  }
  function refresh() {
    document.querySelectorAll('.reworks').forEach(fill);
    document.querySelectorAll('.rework-marks').forEach(dots);
    if (api.onchange) api.onchange();
  }
  async function load() {
    now = await (await fetch('../assets/tags')).json();
    refresh();
  }
  function turn(key, tag) {
    const was = tags(key), next = was.includes(tag) ? was.filter(t => t !== tag) : [...was.filter(t => kindOf(t) !== kindOf(tag)), tag];
    if (next.length) now[key] = next; else delete now[key];
    failed = null;
    refresh();
    // One after another, so quick clicks are each written over the one before.
    queue = queue.then(() => keep(key, was, next));
  }
  async function keep(key, was, next) {
    let errors;
    try {
      errors = (await (await fetch('../assets/save', {method: 'POST', headers: {'Content-Type': 'application/json', 'X-Tool': 'assets'},
        body: JSON.stringify({on: {}, stamp: {}, tags: {[key]: [was, next]}})})).json()).errors;
    } catch (e) {
      errors = ['the editor server did not answer (is tools/main_editor.py still running?)'];
    }
    if (errors.length) {
      failed = {key, why: 'Not kept: ' + errors.join(' ')};
      if (next.length || was.length) { if (was.length) now[key] = was; else delete now[key]; }
      refresh();
      load().catch(() => {});
    } else channel.postMessage('changed');
  }
  channel.onmessage = () => load().catch(() => {});
  const api = {
    TAGS, tags, onchange: null,
    box: key => { const box = el('div', {className: 'reworks'}); box.dataset.key = key; return fill(box); },
    marks: key => { const span = el('span', {className: 'rework-marks'}); span.dataset.marks = key; return dots(span); },
    load,
  };
  load().catch(() => {});
  return api;
})();
