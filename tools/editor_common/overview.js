// A table of many entries at once, in place of a page's #pane, with a note box
// for each (Heroes, Creature abilities). Overview.init({button, pane, columns,
// rows, open, note, rework}):
//   button   the button that shows and hides it; kept per tab in this browser
//   pane     what it takes the place of
//   columns  () => [{label, cell(row), sort(row)}]: cell gives text or a node;
//            a click on the heading sorts by sort(row), again the other way round
//   rows     () => the rows, as the page's list shows them now
//   open     (row) a click on a row: the page picks it, and the table closes
//   note     optional (row) => what Notes.box() takes, for the last column
//   rework   optional (row) => its key in the Rework and Rebalance buttons (rework.js)
// draw() draws it again, if shown: after the list's filters or the data changed.
// Typing in a note doesn't call it, so the box keeps the cursor.
const Overview = (() => {
  const el = (tag, props = {}, ...kids) => { const n = document.createElement(tag); Object.assign(n, props); n.append(...kids); return n; };
  document.head.append(el('style', {textContent: `
    #overview { padding: 0 16px 60px; }
    #overview table { border-collapse: collapse; width: 100%; font-size: calc(13px * var(--text, 1)); }
    #overview th { position: sticky; top: 0; background: #26221c; color: #b8b09a; text-align: left; cursor: pointer; padding: 6px 8px; border-bottom: 1px solid #8a6a2a; white-space: nowrap; z-index: 2; }
    #overview th.still { cursor: default; } #overview th:not(.still):hover { color: #f0d878; }
    #overview td { padding: 5px 8px; border-bottom: 1px solid #2c271f; vertical-align: top; }
    #overview td.to > span { display: flex; align-items: center; }
    #overview tr:hover > td { background: #28231b; } #overview td.to { cursor: pointer; }
    #overview img { max-width: 44px; max-height: 44px; object-fit: contain; image-rendering: pixelated; vertical-align: middle; margin-right: 6px; }
    #overview img.little { max-width: 26px; max-height: 26px; margin-right: 2px; }
    #overview td.note { width: 26%; min-width: 220px; }
    #overview .claude-notes { margin: 0; padding: 0; border: 0; background: none; } #overview .claude-notes label { display: none; }
    #overview .claude-notes textarea { min-height: 34px; }
    #overview .none { color: #8a8474; margin-top: 12px; }`}));
  let opts = null, on = false, by = null, down = false;
  const key = 'editors.overview.' + (location.pathname.split('/').filter(Boolean)[0] || 'page');
  const box = el('div', {id: 'overview', hidden: true});

  function draw() {
    if (!on) return;
    // Inside the tabs page the bar above is hidden, so the headings stick at 0.
    const bar = document.querySelector('.bar');
    const top = bar && getComputedStyle(bar).position === 'sticky' ? bar.offsetHeight : 0;
    const columns = opts.columns();
    const rows = [...opts.rows()];
    const column = columns.find(c => c.label === by && c.sort);
    if (column) {
      const turn = down ? -1 : 1;
      rows.sort((a, b) => {
        const x = column.sort(a), y = column.sort(b);
        return turn * (typeof x === 'number' && typeof y === 'number' ? x - y : String(x).localeCompare(String(y)));
      });
    }
    const head = el('tr', {}, ...columns.map(c => {
      const th = el('th', {textContent: c.label + (column === c ? (down ? ' ▼' : ' ▲') : ''), className: c.sort ? '' : 'still'});
      if (c.sort) th.onclick = () => { down = by === c.label && !down; by = c.label; draw(); };
      return th;
    }));
    if (opts.rework) head.append(el('th', {className: 'still', textContent: 'Tags'}));
    if (opts.note) head.append(el('th', {className: 'still', textContent: 'Change notes'}));
    for (const th of head.children) th.style.top = top + 'px';
    const lines = rows.map(row => {
      const tr = el('tr', {}, ...columns.map(c => {
        const td = el('td', {className: 'to'}, c.cell(row) ?? '');
        td.onclick = () => { show(false); opts.open(row); };
        return td;
      }));
      const key = opts.rework && opts.rework(row);
      if (opts.rework) tr.append(el('td', {}, key ? Rework.box(key) : ''));
      if (opts.note) tr.append(el('td', {className: 'note'}, Notes.box(opts.note(row))));
      return tr;
    });
    box.replaceChildren(el('table', {}, el('thead', {}, head), el('tbody', {}, ...lines)),
      ...(rows.length ? [] : [el('p', {className: 'none', textContent: 'Nothing matches the search and filters on the left.'})]));
  }
  function set(value) {
    on = value;
    opts.button.classList.toggle('on', on);
    opts.button.textContent = on ? 'Close the table' : 'All in a table';
    opts.button.title = 'Everything the list shows, side by side, with the notes';
    opts.pane.hidden = on;
    box.hidden = !on;
  }
  function show(value) {
    set(value);
    try { localStorage.setItem(key, on ? '1' : '0'); } catch (e) { /* private window */ }
    draw();
  }
  return {
    init(options) {
      opts = options;
      opts.pane.after(box);
      opts.button.onclick = () => show(!on);
      let was = null;
      try { was = localStorage.getItem(key); } catch (e) { /* private window */ }
      set(was === '1');
    },
    draw,
    shown: () => on,
    picture: (src, little) => { const img = el('img', {src, loading: 'lazy', className: little ? 'little' : ''}); img.onerror = () => img.remove(); return img; },
  };
})();
