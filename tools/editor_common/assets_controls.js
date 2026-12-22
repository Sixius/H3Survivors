// The Assets tab, part 4: what the buttons, boxes and keys do, and the start.
$('cfind').oninput = () => { clearTimeout(typing); typing = setTimeout(drawContent, 150); };
$('ctile').oninput = () => $('cgrid').style.setProperty('--ctile', $('ctile').value + 'px');
$('czoom').onchange = drawContent;
$('conly').onchange = drawContent;
$('tonly').onchange = drawContent;
$('allon').onclick = () => switched(shownSwitches, true);
$('alloff').onclick = () => switched(shownSwitches, false);

let typing = null;
$('find').oninput = () => { clearTimeout(typing); typing = setTimeout(draw, 150); };
for (const id of ['sort', 'sort2', 'folder', 'minw', 'minh', 'minf', 'deftype', 'flagged']) $(id).onchange = draw;
$('top').onchange = () => { folders(); draw(); };
$('dir').onclick = () => { desc = !desc; directions(); draw(); };
$('dir2').onclick = () => { desc2 = !desc2; directions(); draw(); };
// Flagged first: the sort you had moves to "then"; a second click puts it back.
$('starfirst').onclick = () => {
  if ($('sort').value === 'flag') setSort($('sort2').value || 'id', desc2);
  else setSort('flag', false, $('sort').value, desc);
  draw();
};
// The left lists fold, each with its own help; which are open is kept in this browser.
const keep = (key, value) => { try { localStorage.setItem('editors.assets.' + key, value); } catch (e) { /* private window */ } };
const kept = key => { try { return localStorage.getItem('editors.assets.' + key); } catch (e) { return null; } };
for (const section of document.querySelectorAll('#left details')) {
  const was = kept('sec.' + section.dataset.sec);
  if (was !== null) section.open = was === '1';
  section.ontoggle = () => keep('sec.' + section.dataset.sec, section.open ? '1' : '0');
  section.querySelector('.help').onclick = e => {
    e.preventDefault();  // not the fold
    const about = section.querySelector('.about');
    about.hidden = section.open && !about.hidden;
    section.open = true;
  };
}
for (const id of ['mode', 'flagged', 'zoom', 'names', 'animate', 'colours', 'czoom', 'conly', 'tonly']) Choice.buttons($(id));
setBack(kept('back') || '');
function openSection(id) { document.querySelector(`#left details[data-sec=${id}]`).open = true; }
$('more-filters').hidden = kept('filters') !== '1';
$('fold').onclick = () => { $('more-filters').hidden = !$('more-filters').hidden; keep('filters', $('more-filters').hidden ? '0' : '1'); showing(); };
// How the tiles look is kept in this browser.
for (const id of ['mode', 'tile', 'zoom', 'names', 'animate', 'colours', 'play']) {
  const box = $(id), key = 'editors.assets.' + id, own = id === 'play' ? 'checked' : 'value';
  let was = null;
  try { was = localStorage.getItem(key); } catch (e) { /* private window */ }
  if (was !== null) box[own] = id === 'play' ? was === 'true' : was;
  box.addEventListener('change', () => { try { localStorage.setItem(key, box[own]); } catch (e) { /* private window */ } });
}
$('mode').onchange = () => { columns(); tiles(); };
$('tile').oninput = () => $('grid').style.setProperty('--tile', $('tile').value + 'px');
$('zoom').onchange = () => tiles();
$('names').onchange = () => tiles();
$('animate').onchange = () => tiles();
$('colours').onchange = () => { OPEN.clear(); draw(); };
const flaggedKeys = () => Object.entries(Flags.all()).filter(([, f]) => ['', '*', f.list].includes($('flagged').value)).map(([key]) => key).sort();
$('copyflags').onclick = () => navigator.clipboard.writeText(flaggedKeys().join('\n'));
$('clearflags').onclick = () => { const keys = flaggedKeys(); if (keys.length && confirm(`Take ${keys.length} flag(s) off, with their notes?`)) { Flags.clear(keys); draw(); } };
const showMore = () => { const from = limit; limit += 300; tiles(from); };
$('more').onclick = showMore;
// The next tiles come as the end of the list nears.
new IntersectionObserver(seen => { if (seen[0].isIntersecting && shown.length > limit) showMore(); }, {root: $('main'), rootMargin: '600px'}).observe($('more'));
$('rescan').onclick = async e => {
  $('rescan').disabled = true; $('rescan').textContent = e.shiftKey ? 'Reading everything...' : 'Rescanning...';
  sheets.clear();
  await fetch(e.shiftKey ? 'rescan/full' : 'rescan');
  await readAssets();
  if (!switchesChanged()) Undo.loaded();  // the switches were read again too
  $('rescan').disabled = false; $('rescan').textContent = 'Rescan'; $('stale').hidden = true;
};
// Coming back to the tab: says so when something changed since the list was read.
let asked = 0;
addEventListener('focus', async () => {
  if (!ITEMS.length || $('rescan').disabled || Date.now() - asked < 2000) return;
  asked = Date.now();
  try {
    const {changed} = await (await fetch('fresh')).json();
    $('stale').hidden = !changed.length;
    $('stale').title = 'Changed: ' + changed.join(', ');
  } catch (e) { /* the server is gone */ }
});
// The tile an arrow key leads to from tiles[at], or undefined: Left and Right go by one, Up
// and Down to the nearest of the next row (past headings and short rows).
function neighbour(tiles, at, key) {
  const way = key === 'ArrowDown' || key === 'ArrowRight' ? 1 : -1, here = tiles[at];
  let to = at + way;
  if (key === 'ArrowDown' || key === 'ArrowUp') {
    while (tiles[to] && tiles[to].offsetTop === here.offsetTop) to += way;
    const row = tiles[to]?.offsetTop, off = n => Math.abs(tiles[n].offsetLeft - here.offsetLeft);
    for (let n = to; tiles[n] && tiles[n].offsetTop === row; n += way) if (off(n) < off(to)) to = n;
  }
  return tiles[to];
}
function arrow(key) {
  if (cgroup !== null) {
    const all = [...document.querySelectorAll('#cgrid .tile')], at = all.findIndex(t => t.classList.contains('sel'));
    const next = at < 0 ? all[0] : neighbour(all, at, key);
    if (next) { next.onclick(); next.scrollIntoView({block: 'nearest'}); }
    return;
  }
  const at = shown.indexOf(sel);
  if (!TILES[at]) { if (TILES.length) pick(shown[0], TILES[0]); return; }
  let next = neighbour(TILES, at, key);
  // At the end of the tiles drawn: the next ones, then the same move.
  if (!next && shown.length > limit) { showMore(); next = neighbour(TILES, at, key); }
  if (next) pick(next._item, next);
}
// Flags the picked one by a key. Hidden by it, the next one is picked, to go through a list.
function flagKey(list) {
  const at = shown.indexOf(sel), next = shown[at + 1] || shown[at - 1];
  flagItem(sel, list);
  if (at >= 0 && !shown.includes(sel) && next) pick(next, TILES[shown.indexOf(next)] || null);
}
addEventListener('keydown', e => {
  const find = $(cgroup === null ? 'find' : 'cfind'), now = document.activeElement;
  if (e.altKey || e.ctrlKey || e.metaKey) return;
  if (e.key === 'Escape' && document.body.classList.contains('large')) { e.preventDefault(); large(false); return; }
  if (e.key === 'Escape' && MARKED.size && now !== find) { e.preventDefault(); MARKED.clear(); marking(); return; }
  if (e.key === 'Escape' && (now === find || now === document.body) && find.value) {
    e.preventDefault(); find.value = ''; cgroup === null ? draw() : drawContent();
    return;
  }
  if (e.key === 'Escape' && now === find) { find.blur(); return; }
  if (['INPUT', 'SELECT', 'TEXTAREA', 'AUDIO'].includes(now.tagName) && now.type !== 'checkbox') return;
  const picked = cgroup === null && sel;
  const act = e.key.startsWith('Arrow') ? () => arrow(e.key)
    : e.key === '/' ? () => { find.focus(); find.select(); }
    : e.key === 'Enter' && picked && !['BUTTON', 'SUMMARY', 'INPUT', 'A'].includes(now.tagName) ? () => large(!document.body.classList.contains('large'))
    // Space on a button or a box is its own.
    : e.key === ' ' && picked && viewer.toggle && !['BUTTON', 'SUMMARY', 'INPUT'].includes(now.tagName) ? viewer.toggle
    : (e.key === ',' || e.key === '.') && picked && viewer.step ? () => viewer.step(e.key === '.' ? 1 : -1)
    : e.key.toLowerCase() === 'f' && picked && !e.repeat ? () => flagItem(sel, flagOf(sel) ? null : '')
    : '1234'.includes(e.key) && picked ? () => flagKey(Object.keys(Flags.LISTS)[e.key - 1])
    : e.key.toLowerCase() === 'c' && picked ? () => navigator.clipboard.writeText(sel.id) : null;
  if (act) { e.preventDefault(); act(); }
});
Page.init({tool: 'assets', load, body: () => ({on: ON, stamp: STAMP}),
  snap: () => ({on: {...ON}}), stamps: () => ({stamp: STAMP}), put: putSwitches,
  describe: (a, b) => {
    const keys = Object.keys(b.on).filter(k => a.on[k] !== b.on[k]);
    return keys.length ? `${NAMES[keys[0]]}: ${b.on[keys[0]] ? 'enabled' : 'disabled'}` + (keys.length > 1 ? ` (+${keys.length - 1} more)` : '') : null;
  }});
