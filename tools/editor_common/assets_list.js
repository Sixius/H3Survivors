// The Assets tab (assets_page.html), part 1: the assets read from the server, the filters and
// quick lists, and the tiles. The parts share one scope and load in this order:
// assets_list.js, assets_preview.js, assets_content.js, assets_controls.js.
const $ = id => document.getElementById(id);
const el = (tag, props = {}, ...kids) => { const n = document.createElement(tag); Object.assign(n, props); n.append(...kids); return n; };
const STATUS = {played: ['Seen in play', 's-played', 'The game loaded it while you played (the play record, scripts/asset_use.gd), or while the bot and the window tools played it through (tools/asset-sweep.ps1).'],
  used: ['Used', 's-used', 'Its id is written in the game\'s code or data, or the code builds it from the id of an entry in data/ of that kind ("artifact/" + an artifact\'s id).'],
  maybe: ['Maybe used', 's-maybe', 'It fits a name the code builds (a pattern such as town/%s/icon/%s, or a folder plus an id). Probably used, if that id exists.'],
  unused: ['Unused', 's-unused', 'Imported, but never seen in play and no sign of it in the code or data. Check before removing it from the asset map: some names are built in ways the browser cannot follow.'],
  'not imported': ['Not imported', 's-not', 'In the HoMM3 install (its archives, a mod\'s archives or loose files), but the importer never reads it.']};
// Sorting by status puts the ones to look at first.
const STATUS_ORDER = {unused: 0, 'not imported': 1, maybe: 2, used: 3, played: 4};
const ORIGIN = {HoMM3: 'The game\'s own archives and music.',
  'HD mod': 'The HD mod\'s files in this install.', Other: 'Other files in the install.'};
const SYM = {sound: '♪', music: '♫', font: 'Aa', text: '≣', video: '▶', other: '?', animation: '↻', picture: '▣'};
const SPRITES = ['picture', 'animation'], SOUNDS = ['sound', 'music'];
const SORTS = {group: 'Group', id: 'Name', last: 'Last part of the name', folder: 'Folder', kind: 'Kind', status: 'Status (unused first)',
  homm: 'Use in HoMM3', origin: 'Source', from: 'Install file', def_type: 'DEF type', bytes: 'File size', w: 'Width', h: 'Height', area: 'Area',
  aspect: 'Width / height', frames: 'Frames', groups: 'Groups', seconds: 'Length', named: 'Times named in code and data',
  seen: 'First seen in play', flag: 'Flagged first'};
// BY_ID: an imported id -> its entry; COUNTS: a category -> how many of each status, and all.
let REPO = '';  // the checkout's folder, for links that open the code
let ITEMS = [], BY_ID = new Map(), COUNTS = {}, shown = [], limit = 300, sel = null, desc = false, desc2 = false;
// Does HoMM3 itself use it (tools/homm3_names.py): named somewhere in HoMM3, named nowhere, or not HoMM3's art.
const HOMM = {used: ['Used', 'h-used', "Named in HoMM3's programs, text tables, campaigns or maps.", 'HoMM3 used'],
  cut: ['Not used (cut?)', 'h-cut', "HoMM3's own art or sound that nothing in HoMM3 names: likely cut content. A guess: some names HoMM3 builds in ways the browser cannot follow.", 'HoMM3 cut'],
  none: ['Not checked', 'h-none', "Not HoMM3's own art or sound (a mod's files, texts, data), so not checked.", '']};
// Short words for the tile's H3 Survivors label.
const H3S = {played: 'H3S seen', used: 'H3S used', maybe: 'H3S maybe', unused: 'H3S unused', 'not imported': 'H3S not imported'};
// The chip rows: each one's values, and which are on.
const GROUPS = ['status', 'homm', 'kind', 'origin'];
let EVERY = {};
const on = {}, ALL = {};  // ALL: how many chips a row had when last read
const isAll = group => on[group].size >= EVERY[group].length;
// The flags (flags.js), by an entry's key. #flagged's choices tell how many each list has.
const flagOf = item => Flags.get(item.key);
const isNever = item => flagOf(item)?.list === 'never';
const flagRank = item => flagOf(item) ? Object.keys(Flags.LISTS).indexOf(flagOf(item).list) : 9;
function flagLists() {
  const all = Object.values(Flags.all()), box = $('flagged'), was = box.value, some = all.filter(f => f.list !== 'never');
  box.replaceChildren(el('option', {value: '', textContent: 'all'}), el('option', {value: '*', textContent: `any list (${some.length})`}),
    ...Object.entries(Flags.LISTS).map(([list, [name]]) => el('option', {value: list, textContent: `${name} (${all.filter(f => f.list === list).length})`})));
  box.value = was;
}
Flags.onchange = () => {
  flagLists();
  for (const tile of TILES) Flags.mark(tile.querySelector('.flag'), tile._item.key);
  if ($('flagging')) showFlag();
  if (ITEMS.length && EVERY.status && relive()) draw(true);
};
// The entries every list and count goes by: all but those flagged Not interested. Returns
// whether that changed.
let LIVE = [];
function relive() {
  const now = ITEMS.filter(item => !isNever(item));
  if (now.length === LIVE.length && now.every((item, n) => item === LIVE[n])) return false;
  LIVE = now;
  count();
  return true;
}
// Flags an entry, with the other colours folded under its tile.
function flagItem(item, list) { Flags.setAll([item, ...(UNDER.get(item) || [])].map(i => i.key), list); }
// A name that stays the same after a rescan: the imported id, or where in the install.
const keyOf = item => item.status === 'not imported' ? item.top + '/' + item.id : item.id;
const rawUrl = item => 'raw/' + item.src + '/' + encodeURIComponent(item.id);

const SORT_HEADS = {'Name and place': ['group', 'id', 'last', 'folder', 'from', 'origin'],
  'What it is': ['kind', 'def_type', 'status', 'homm', 'named', 'seen', 'flag'],
  'Size': ['bytes', 'w', 'h', 'area', 'aspect', 'frames', 'groups', 'seconds']};
const heads = groups => Object.entries(groups).filter(([, options]) => options.length).map(([label, options]) => el('optgroup', {label}, ...options));
for (const box of ['sort', 'sort2']) $(box).replaceChildren(...(box === 'sort2' ? [el('option', {value: '', textContent: '-'})] : []),
  ...heads(Object.fromEntries(Object.entries(SORT_HEADS).map(([head, keys]) => [head, keys.map(key => el('option', {value: key, textContent: SORTS[key]}))]))));
$('sort').value = 'group'; $('sort2').value = '';

async function readAssets() {
  $('wait').style.display = '';
  const data = await (await fetch('data')).json();
  const first = !ITEMS.length;
  ITEMS = data.items;
  REPO = data.repo;
  $('log').textContent = data.log.files ? `Play record: ${data.log.files} files seen since ${data.log.since}.`
    : 'No play record yet: each session played in a window adds what it loads (the asset_use console command saves it at once).';
  $('log').textContent += data.log.bot_runs ? ` Bot: ${data.log.bot_files} files in ${data.log.bot_runs} runs.` : ' No bot sweep yet (tools/asset-sweep.ps1).';
  $('log').title = data.log.path;
  $('unreadable').textContent = data.unreadable.length ? `${data.unreadable.length} archive(s) can't be read` : '';
  $('unreadable').title = data.unreadable.join('\n');
  for (const item of ITEMS) {
    item.origin = item.origin || 'HoMM3';
    item.homm = item.homm3 === undefined ? 'none' : item.homm3 ? 'used' : 'cut';
    item.area = (item.w || 0) * (item.h || 0) || undefined;
    item.aspect = item.w && item.h ? item.w / item.h : undefined;
    item.groups_n = item.groups ? Object.keys(item.groups).length : undefined;
    item.last = item.id.split('/').pop();
    item.src_name = item.status === 'not imported' ? item.id : (item.from[0] || '');
    item.key = keyOf(item);
    [item.cat, item.group] = placeOf(item);
    item.name = nameOf(item);
    item.text = [item.id, item.folder, item.from.join(' '), item.named_as || '', item.def_type || '', item.origin, (item.parts || []).join(' '), (item.same_as || []).map(s => s.id).join(' '), item.homm3_effect || '', item.object || '', item.cat, item.group, item.name].join(' ').toLowerCase();
  }
  BY_ID = new Map(ITEMS.filter(i => i.status !== 'not imported').map(i => [i.id, i]));
  FAMILY = families(ITEMS);
  KIN = new Map();
  for (const [item, family] of FAMILY) KIN.has(family) ? KIN.get(family).push(item) : KIN.set(family, [item]);
  MARKED.clear();
  LIVE = [];
  Flags.failed = data.flags_broken;
  EVERY.status = null;
  Flags.show(data.flags);
  relive();
  // The picked entry is a new object after a rescan.
  const picked = sel && ITEMS.find(i => i.key === sel.key);
  if (sel) { sel = picked || null; if (picked) pick(picked, null); else { stopAnim(); $('info').replaceChildren(); $('side').classList.remove('picked'); } }
  // A row with every chip on keeps them all on, also one a rescan brought.
  for (const group of GROUPS) if (!on[group] || on[group].size >= ALL[group]) on[group] = null;
  EVERY = {status: Object.keys(STATUS), homm: Object.keys(HOMM), kind: [...new Set(ITEMS.map(i => i.kind))].sort(),
    origin: Object.keys(ORIGIN).filter(o => ITEMS.some(i => i.origin === o))};
  for (const group of GROUPS) { on[group] ??= new Set(EVERY[group]); ALL[group] = EVERY[group].length; }
  const counted = (items, key) => Object.entries(Object.groupBy(items.filter(i => i[key]), i => i[key])).sort(([a], [b]) => a.localeCompare(b))
    .map(([value, all]) => el('option', {value, textContent: `${value} (${all.length})`}));
  const raw = i => i.status === 'not imported';
  $('top').replaceChildren(el('option', {value: '', textContent: 'All'}),
    ...heads({Imported: counted(ITEMS.filter(i => !raw(i)), 'top'), 'In the install, not imported': counted(ITEMS.filter(raw), 'top')}));
  $('deftype').replaceChildren(el('option', {value: '', textContent: 'any'}), ...counted(ITEMS, 'def_type'));
  folders();
  // A rescan keeps the boxes changed and not saved yet.
  if (!switchesChanged()) takeContent(data);
  $('wait').style.display = 'none';
  const was = first && restoreView();
  draw();
  if (was) openAsset(was, false);
}
// Page.init's load: the assets once, then (after Save or Revert) only the game's content.
async function load() {
  if (!ITEMS.length) {
    const asked = location.hash;  // picking the kept asset changes it
    await readAssets();
    fromHash(asked);
  } else takeContent(await (await fetch('content')).json());
  Page.clean();
}
// What the address asks for: #id=<asset id, or an install file's archive and name> opens that asset,
// #content or #content=<group> the content view, #enabled=<group> the switches, #rework=<group> the
// rework tags, #terms=<group> the terms. In the tabs page it stands behind the tab's name.
function fromHash(hash = location.hash) {
  const asked = hash.replace(/^#assets#/, '#').match(/^#(id|content|enabled|rework|terms)(?:=(.+))?$/);
  if (!asked) return;
  let what = asked[2] || '';
  try { what = decodeURIComponent(what); } catch (e) { /* a lone % */ }
  if (asked[1] !== 'id') { pickContent({content: '', enabled: 'on:', rework: 'tag:', terms: 'term:'}[asked[1]] + what); return; }
  // The asset picked last stays in the view kept with it.
  if (sel && sel.key === what && cgroup === null) return;
  openAsset(what, true);
}
addEventListener('hashchange', () => { if (ITEMS.length) fromHash(); });
const hashOf = key => '#id=' + encodeURIComponent(key).replaceAll('%2F', '/');
function setHash(hash) { history.replaceState(null, '', hash || location.pathname); }
// Picks an asset by its key and brings its tile into sight; clear: out of every filter.
function openAsset(key, clear) {
  const item = BY_ID.get(key) || ITEMS.find(i => i.key === key) || ITEMS.find(i => i.key.toLowerCase() === key.toLowerCase());
  if (!item) { if (clear) $('info').replaceChildren(el('p', {className: 'why', textContent: `No asset ${key} in the list.`})); return; }
  if (clear) { leaveContent(); clearFilters(); setSort('id'); sel = item; draw(); }
  // Folded under another colour: opened.
  if (!shown.includes(item) && FAMILY.has(item) && !OPEN.has(FAMILY.get(item)) && [...UNDER.values()].some(all => all.includes(item))) openColours(FAMILY.get(item));
  const at = shown.indexOf(item);
  if (at >= limit) { const from = limit; limit = at + 100; tiles(from); }
  pick(item, TILES[at] || null);
  TILES[at]?.scrollIntoView({block: 'center'});
}
// The filters, sorts and picked asset, kept in this browser.
const BOXES = ['flagged', 'top', 'folder', 'deftype', 'minw', 'minh', 'minf', 'find', 'sort', 'sort2'];
function saveView() {
  const view = {cat, group, desc, desc2, sel: sel ? sel.key : ''};
  for (const id of BOXES) view[id] = $(id).value;
  for (const group of GROUPS) if (!isAll(group)) view[group] = [...on[group]];
  keep('view', JSON.stringify(view));
}
// Puts the kept view back; returns the picked asset's key. What is no longer there is left out.
function restoreView() {
  let view = null;
  try { view = JSON.parse(kept('view')); } catch (e) { /* not ours */ }
  if (!view) return '';
  cat = COUNTS[view.cat] ? view.cat : '';
  group = COUNTS[cat]?.groups[view.group] ? view.group : '';
  for (const group of GROUPS) {
    const values = (view[group] || []).filter(v => EVERY[group].includes(v));
    if (values.length) on[group] = new Set(values);
  }
  for (const id of BOXES) {
    if (id === 'folder') folders();
    const box = $(id), value = view[id] ?? '';
    if (box.tagName !== 'SELECT' || [...box.options].some(o => o.value === value)) box.value = value;
  }
  setSort($('sort').value || 'group', !!view.desc, $('sort2').value, !!view.desc2);
  return view.sel || '';
}
// The use groups of the category list: in use (seen in play, named or fitting
// a name the code builds), imported but unused, never imported.
const USE = {inuse: ['In use', 's-inuse', ['played', 'used', 'maybe']], unused: ['Unused', 's-unused', ['unused']],
  not: ['Not imported', 's-not', ['not imported']]};
let cat = '', group = '';  // the category shown, and the one group of it; '' = all
// How many entries have each value the lists and chips show, in one pass.
const TOTAL = {};
function count() {
  COUNTS = {};
  for (const group of GROUPS) TOTAL[group] = {};
  for (const i of LIVE) {
    const mine = COUNTS[i.cat] ??= {all: 0, groups: {}};
    mine.all++;
    mine.groups[i.group] = (mine.groups[i.group] || 0) + 1;
    mine[i.status] = (mine[i.status] || 0) + 1;
    for (const group of GROUPS) TOTAL[group][i[group]] = (TOTAL[group][i[group]] || 0) + 1;
  }
}
function cats() {
  const rows = CATS.map(name => {
    const mine = COUNTS[name];
    if (!mine) return null;
    const isOn = cat === name;
    const statusOnly = group => USE[group][2].length === on.status.size && USE[group][2].every(s => on.status.has(s));
    const row = el('div', {className: 'cat' + (isOn ? ' on' : ''), title: 'All ' + name.toLowerCase()},
      el('span', {className: 'n', textContent: name}), el('span', {className: 'all', textContent: mine.all}));
    const split = el('div', {className: 'split'});
    for (const [group, [label, cls, statuses]] of Object.entries(USE)) {
      const n = statuses.reduce((sum, s) => sum + (mine[s] || 0), 0);
      if (!n) continue;
      const chip = el('span', {className: cls + (isOn && statusOnly(group) ? ' on' : ''), textContent: n, title: `${label}: ${name.toLowerCase()}`});
      chip.onclick = e => { e.stopPropagation(); pickCat(name, statuses); };
      split.append(chip);
    }
    row.append(split);
    row.onclick = () => pickCat(isOn && !group && isAll('status') ? '' : name, EVERY.status);
    return isOn ? [row, ...groupRows(name, mine.groups)] : [row];
  }).filter(Boolean).flat();
  const all = el('div', {className: 'cat' + (parts().length || cgroup !== null ? '' : ' on')}, el('span', {className: 'n', textContent: 'Everything'}), el('span', {className: 'all', textContent: LIVE.length}));
  all.onclick = () => pickCat('', Object.keys(STATUS));
  $('cats').replaceChildren(all, ...rows);
  $('n-assets').textContent = LIVE.length;
  quick();
}
// The picked category's groups, under it; a click shows one, again: the whole category.
function groupRows(name, groups) {
  const names = Object.keys(groups).sort(byGroup);
  return names.length < 2 ? [] : names.map(g => {
    const row = el('div', {className: 'cat sub' + (group === g ? ' on' : ''), title: `${name}: ${g}`},
      el('span', {className: 'n', textContent: g}), el('span', {className: 'all', textContent: groups[g]}));
    row.onclick = () => { group = group === g ? '' : g; draw(); };
    return row;
  });
}
function clearFilters() {
  for (const group of GROUPS) on[group] = new Set(EVERY[group]);
  cat = group = '';
  $('top').value = ''; folders(); $('deftype').value = $('flagged').value = '';
  $('find').value = ''; $('minw').value = $('minh').value = $('minf').value = '';
}
function setSort(key, down = false, key2 = '', down2 = false) {
  $('sort').value = key; desc = down; $('sort2').value = key2; desc2 = down2;
  directions();
}
function directions() { $('dir').textContent = desc ? '\u2193' : '\u2191'; $('dir2').textContent = desc2 ? '\u2193' : '\u2191'; }
// One category and the statuses to show; the other filters go back to all.
function pickCat(name, statuses) {
  leaveContent();
  clearFilters();
  cat = name;
  on.status = new Set(statuses);
  setSort('group');
  draw();
}
// The filters on now: [its words, what takes it off, whether the folded block holds it].
function parts() {
  const out = [], names = (group, name) => [...on[group]].map(name).join(' or ') || 'nothing';
  const row = (group, words) => { if (!isAll(group)) out.push([words, () => { on[group] = new Set(EVERY[group]); }, true]); };
  const box = (words, ids, folded = true) => { if (ids.some(id => $(id).value)) out.push([words, () => ids.forEach(id => { $(id).value = ''; }), folded]); };
  if (cat) out.push([cat, () => { cat = group = ''; }, false]);
  if (group) out.push([group, () => { group = ''; }, false]);
  row('status', names('status', s => STATUS[s][0]));
  row('homm', 'in HoMM3: ' + names('homm', h => HOMM[h][0].toLowerCase()));
  row('kind', names('kind', k => k));
  row('origin', 'from ' + names('origin', o => o));
  if ($('top').value) out.push(['in ' + ($('folder').value || $('top').value), () => { $('top').value = ''; folders(); }, true]);
  box('DEF type ' + $('deftype').value, ['deftype']);
  box('\u201c' + $('find').value + '\u201d', ['find'], false);
  box(`at least ${$('minw').value || 'any'} \u00d7 ${$('minh').value || 'any'} px`, ['minw', 'minh']);
  box(`${$('minf').value} frames or more`, ['minf']);
  box('flagged' + ($('flagged').value === '*' ? '' : ': ' + Flags.LISTS[$('flagged').value]?.[0].toLowerCase()), ['flagged']);
  return out;
}
// What is shown, in words: each filter with a way off it, and a way back to everything.
function showing() {
  const now = parts();
  const kids = now.map(([words, off]) => {
    const x = el('button', {textContent: '\u00d7', title: 'Take this filter off'});
    x.onclick = () => { off(); draw(); };
    return el('span', {className: 'part'}, words, x);
  });
  $('showing').replaceChildren(el('span', {}, 'Showing ', ...(kids.length ? [] : [el('b', {textContent: 'everything'})])), ...kids);
  if (shown.length) $('showing').append(el('button', {className: 'small x', textContent: 'Choose all shown', title: 'To flag them together. Shift+click chooses from one tile to another.',
    onclick: () => { for (const i of shown) MARKED.add(i); marking(); }}));
  if (now.length) {
    const clear = el('button', {className: 'small', textContent: 'Show everything'});
    clear.onclick = () => { pickCat('', EVERY.status); try { localStorage.removeItem('editors.assets.view'); } catch (e) { /* private window */ } };
    $('showing').append(clear);
  }
  const inside = now.filter(part => part[2]).length;
  $('fold').textContent = `Filters${inside ? ` (${inside})` : ''} ${$('more-filters').hidden ? '\u25be' : '\u25b4'}`;
}
const LABEL = {status: 'In H3 Survivors', homm: 'In HoMM3', kind: 'Kind', origin: 'Source'};
// A chip's number: how many would show with it on, by the other filters (FACET, from sift).
function chips(box, group, label, cls, tip) {
  const values = EVERY[group];
  $(box).replaceChildren(el('span', {textContent: LABEL[group]}), ...values.map(v => {
    const n = FACET[group][v] || 0;
    const c = el('span', {className: 'chip ' + cls(v) + (on[group].has(v) ? ' on' : '') + (n ? '' : ' none'), title: [tip(v), `${TOTAL[group][v] || 0} in all.`].filter(Boolean).join('\n')},
      label(v), el('i', {textContent: n}));
    c.onclick = e => {
      // A click picks only this one; Ctrl or Shift adds or removes it.
      if (e.ctrlKey || e.shiftKey || e.metaKey) on[group].has(v) ? on[group].delete(v) : on[group].add(v);
      else on[group] = new Set(on[group].size === 1 && on[group].has(v) ? values : [v]);
      draw();
    };
    return c;
  }), ...(group === 'status' ? [el('span', {textContent: 'click: only this, again: all, Ctrl+click: add or remove', style: 'color:#6e6858'})] : []));
}
function allChips() {
  chips('statuses', 'status', s => STATUS[s][0], s => 'st ' + STATUS[s][1], s => STATUS[s][2]);
  chips('homms', 'homm', h => HOMM[h][0], h => 'st ' + HOMM[h][1], h => HOMM[h][2]);
  chips('kinds', 'kind', k => k, () => '', () => '');
  chips('origins', 'origin', o => o, () => '', o => ORIGIN[o]);
}
// The lists worth going through, at the left: [name, what it is, the filters, the sort].
const QUICK = [
  ['Unused sprites', 'Imported pictures and animations with no sign of use', {status: ['unused'], kind: SPRITES}, ['group']],
  ['Unused sounds', 'Imported sounds and music with no sign of use', {status: ['unused'], kind: SOUNDS}, ['group']],
  ['Unused map objects', "Map object sprites the game doesn't use: imported but unused, or never imported", {cat: 'Map objects', status: ['unused', 'not imported']}, ['group']],
  ['Not imported sprites', 'Pictures and animations in the install the importer never reads, by DEF type (creatures, map objects...), most frames first',
    {status: ['not imported'], kind: SPRITES}, ['def_type', false, 'frames', true]],
  ['Not imported sounds', 'Sounds and music in the install the importer never reads, longest first', {status: ['not imported'], kind: SOUNDS}, ['seconds', true]],
  ['Unused or not imported', "Everything the game doesn't use", {status: ['unused', 'not imported']}, ['status']],
  ['Unused by HoMM3', "HoMM3's own art and sound that nothing in HoMM3 names: likely cut content, imported or not, by kind and folder", {homm: ['cut']}, ['kind', false, 'folder']],
];
function quick() {
  const now = parts().length;
  $('quick').replaceChildren(...QUICK.map(([name, title, want, sort]) => {
    const rows = GROUPS.filter(g => want[g]);
    const n = LIVE.filter(i => (!want.cat || i.cat === want.cat) && rows.every(g => want[g].includes(i[g]))).length;
    // On when these filters are, and no other.
    const isOn = cgroup === null && cat === (want.cat || '') && now === rows.length + (want.cat ? 1 : 0)
      && rows.every(g => on[g].size === want[g].length && want[g].every(v => on[g].has(v)));
    const row = el('div', {className: 'cat' + (isOn ? ' on' : ''), title}, el('span', {className: 'n', textContent: name}), el('span', {className: 'all', textContent: n}));
    row.onclick = () => {
      if (isOn) { pickCat('', EVERY.status); return; }
      leaveContent();
      clearFilters();
      cat = want.cat || '';
      for (const g of rows) on[g] = new Set(want[g]);
      setSort(...sort);
      draw();
    };
    return row;
  }));
}
// The tile's labels: in H3 Survivors, and in HoMM3 when nothing there names it.
function tags(item) {
  const box = el('div', {className: 'tags'}, el('span', {className: 'tag h3s ' + STATUS[item.status][1], textContent: H3S[item.status], title: 'In H3 Survivors: ' + STATUS[item.status][2]}));
  if (item.homm === 'cut') box.append(el('span', {className: 'tag homm ' + HOMM[item.homm][1], textContent: HOMM[item.homm][3], title: 'In HoMM3: ' + HOMM[item.homm][2]}));
  return box;
}
function folders() {
  const top = $('top').value;
  const inside = {};
  if (top) for (const i of ITEMS) if (i.top === top) inside[i.folder] = (inside[i.folder] || 0) + 1;
  const list = Object.keys(inside).sort();
  $('folder').replaceChildren(el('option', {value: '', textContent: 'every sub-folder'}), ...list.map(f => el('option', {value: f, textContent: `${f} (${inside[f]})`})));
  $('folder').hidden = list.length < 2;
}
// Makes shown, by every filter, and FACET: for each chip, how many pass all but its own row.
let FACET = {};
function sift(tests) {
  const top = $('top').value, folder = $('folder').value, type = $('deftype').value, flagged = $('flagged').value;
  const w = Number($('minw').value), h = Number($('minh').value), frames = Number($('minf').value);
  FACET = Object.fromEntries(GROUPS.map(g => [g, {}]));
  const add = (group, item) => { FACET[group][item[group]] = (FACET[group][item[group]] || 0) + 1; };
  shown = (flagged === 'never' ? ITEMS : LIVE).filter(item => {
    if (cat && item.cat !== cat || group && item.group !== group || top && item.top !== top || folder && item.folder !== folder || type && item.def_type !== type) return false;
    if (w && (item.w || 0) < w || h && (item.h || 0) < h || frames && (item.frames || 0) < frames) return false;
    if (flagged && (flagged === '*' ? !flagOf(item) : flagOf(item)?.list !== flagged) || !tests.every(test => test(item))) return false;
    const off = GROUPS.filter(g => !on[g].has(item[g]));
    if (off.length === 1) add(off[0], item);
    if (off.length) return false;
    for (const g of GROUPS) add(g, item);
    return true;
  });
}
// Groups by name, the ones for what is left over last.
const byGroup = (a, b) => /^(Other|No name|Not imported)/.test(a) - /^(Other|No name|Not imported)/.test(b) || a.localeCompare(b);
// The value to sort by; undefined ones always go last.
function value(item, key) {
  switch (key) {
    case 'status': return STATUS_ORDER[item.status];
    case 'homm': return EVERY.homm.indexOf(item.homm);
    case 'groups': return item.groups_n;
    case 'group': return CATS.indexOf(item.cat);
    case 'from': return item.src_name || undefined;
    case 'flag': return flagRank(item);
    case 'seen': return item.seen || undefined;
    case 'named': return item.status === 'not imported' ? undefined : item.named || 0;
    case 'def_type': return item.def_type || undefined;
    default: return item[key] === '' ? undefined : item[key];
  }
}
function compare(a, b, key, down) {
  if (!key) return 0;
  const x = value(a, key), y = value(b, key);
  if (x === undefined || y === undefined) return (x === undefined) - (y === undefined);
  const c = key === 'group' ? x - y || byGroup(a.group, b.group) : typeof x === 'string' ? x.localeCompare(y) : x - y;
  return down ? -c : c;
}
// keep: the same lists again, after a flag or an opened badge: the place and what is chosen stay.
function draw(keep = false) {
  keep = keep === true;  // not an event
  const key = $('sort').value, key2 = $('sort2').value;
  sift(searchTests($('find').value));
  shown.sort((a, b) => compare(a, b, key, desc) || compare(a, b, key2, desc2) || a.id.localeCompare(b.id));
  const all = shown.length;
  foldColours();
  if (!keep) { limit = 300; MARKED.clear(); }
  $('count').textContent = `${all} of ${LIVE.length}` + (all > shown.length ? ` (${shown.length} tiles)` : '');
  $('count').title = ITEMS.length > LIVE.length ? `${ITEMS.length - LIVE.length} hidden: flagged Not interested` : '';
  showing();
  allChips();
  cats();
  columns();
  tiles();
  marking();
  saveView();
}
// ------------------------------------------------------------------ one picture in several player colours
// An entry's family (asset_names.js), a family's entries, the ones opened by their badge, and
// what is folded under a shown entry.
let FAMILY = new Map(), KIN = new Map(), UNDER = new Map();
const OPEN = new Set();
function foldColours() {
  UNDER = new Map();
  if ($('colours').value !== 'fold') return;
  const first = new Map();
  shown = shown.filter(item => {
    const family = FAMILY.get(item);
    if (!family || OPEN.has(family)) return true;
    if (!first.has(family)) { first.set(family, item); return true; }
    const over = first.get(family);
    UNDER.has(over) ? UNDER.get(over).push(item) : UNDER.set(over, [item]);
    return false;
  });
}
function openColours(family) { OPEN.has(family) ? OPEN.delete(family) : OPEN.add(family); draw(true); }

// ------------------------------------------------------------------ several at once
const MARKED = new Set();
let anchor = null;  // where a Shift+click starts from
// Shift+click: everything from the last one clicked to this; on a chosen one, that one off.
function markTo(item) {
  if (MARKED.has(item)) MARKED.delete(item);
  else {
    const to = shown.indexOf(item), from = shown.indexOf(anchor || sel), first = from < 0 ? to : Math.min(from, to);
    for (const i of shown.slice(first, Math.max(from, to) + 1)) MARKED.add(i);
  }
  anchor = item;
  marking();
}
// The chosen ones' outlines, and the bar that flags them.
function marking() {
  for (const tile of TILES) tile.classList.toggle('marked', MARKED.has(tile._item));
  const box = $('marks');
  box.hidden = !MARKED.size;
  if (!MARKED.size) return;
  const all = [...MARKED].flatMap(i => [i, ...(UNDER.get(i) || [])]);
  const button = (words, title, act, cls = '') => el('button', {className: 'small ' + cls, textContent: words, title, onclick: act});
  const flag = list => () => {
    const noted = list === null ? all.filter(i => flagOf(i)?.note).length : 0;
    if (noted && !confirm(`Take the flags off, with ${noted} note(s)?`)) return;
    MARKED.clear();
    Flags.setAll(all.map(i => i.key), list);
    marking();
  };
  box.replaceChildren(el('b', {textContent: `${all.length} chosen`}), 'Flag them:',
    ...Object.entries(Flags.LISTS).map(([list, [name, title]]) => button('\u2605 ' + name, title, flag(list), 'f-' + list)),
    button('No flag', 'Take their flags off', flag(null)),
    button('Choose none (Esc)', '', () => { MARKED.clear(); marking(); }));
}

// The list view's header: a click sorts by that column, again the other way.
const COLUMNS = [['', ''], ['Name', 'id'], ['H3 Survivors', 'status'], ['HoMM3', 'homm'], ['Folder', 'folder'], ['Type', 'def_type'], ['Source', 'origin'], ['Size', 'bytes']];
function columns() {
  $('columns').hidden = $('mode').value !== 'list';
  $('columns').replaceChildren(...COLUMNS.map(([name, key]) => {
    const now = key && $('sort').value === key;
    const c = el('span', {textContent: name + (now ? desc ? ' \u2193' : ' \u2191' : ''), title: key ? 'Sort by it; again: the other way' : ''});
    if (key) c.onclick = () => { setSort(key, now && !desc, $('sort2').value, desc2); draw(); };
    return c;
  }));
}
// Tiles sorted by one of these stand under a heading for each value.
const HEADED = {group: i => cat ? i.group : `${i.cat}: ${i.group}`, folder: i => i.folder, kind: i => i.kind, def_type: i => i.def_type || 'No DEF type', status: i => STATUS[i.status][0], origin: i => i.origin};
const sizeText = n => n > 1e6 ? (n / 1e6).toFixed(1) + ' MB' : n > 1e3 ? Math.round(n / 1e3) + ' KB' : n + ' B';
function thumb(item) {
  if (item.status === 'not imported') {
    if (item.ext === 'def') return rawUrl(item) + '/thumb.png';
    if (['pcx', 'bmp', 'png'].includes(item.ext)) return rawUrl(item);
    return null;
  }
  if (item.kind === 'picture') return 'file/' + item.files[0];
  if (item.kind === 'animation') return 'file/' + item.still;
  return null;
}

// ------------------------------------------------------------------ animations: one strip or sheet each
// {img, frames: [[x, y, w, h]], fps} for an entry: an imported sheet and its meta.json, or a DEF's group as a strip.
const sheets = new Map();
function sheetOf(item, group) {
  const key = item.key + '|' + (group ?? '');
  if (!sheets.has(key)) sheets.set(key, (async () => {
    if (item.status === 'not imported') {
      const groups = Object.entries(item.groups || {});
      const g = group ?? (groups.find(([, n]) => n > 1) || groups[0] || [0])[0];
      const img = new Image(); img.src = `${rawUrl(item)}/strip/${g}.png`;
      await img.decode();
      const n = Math.min(item.groups?.[g] || 1, Math.max(1, Math.floor(16384 / Math.max(1, item.w || img.naturalWidth))));
      const w = img.naturalWidth / n;
      return {img, frames: Array.from({length: n}, (_, k) => [k * w, 0, w, img.naturalHeight]), fps: 10};
    }
    const meta = await (await fetch('file/' + item.id + '/meta.json')).json();
    const img = new Image(); img.src = 'file/' + item.id + '/sheet.png';
    await img.decode();
    const groups = Object.entries(meta).filter(([, v]) => v && v.frames && v.frames.length);
    const pickd = group != null ? meta[group] : (meta.idle?.frames?.length > 1 ? meta.idle : (groups.find(([, v]) => v.frames.length > 1) || groups[0])[1]);
    return {img, frames: pickd.frames, fps: pickd.fps || 10};
  })());
  return sheets.get(key);
}
const animated = item => item.kind === 'animation' && (item.status !== 'not imported' || item.ext === 'def');
// Tiles playing now: canvas -> {sheet, i, next}. One timer draws them all.
const playing = new Map();
let ticker = null;
function tick() {
  const now = performance.now();
  for (const [canvas, a] of playing) {
    if (!canvas.isConnected) { playing.delete(canvas); continue; }
    if (now < a.next) continue;
    a.i = (a.i + 1) % a.sheet.frames.length; a.next = now + 1000 / a.sheet.fps;
    drawFrame(canvas, a.sheet, a.i, a.zoom);
  }
  if (!playing.size) { clearInterval(ticker); ticker = null; }
}
function drawFrame(canvas, sheet, i, zoom) {
  const [x, y, w, h] = sheet.frames[i];
  if (canvas.width !== w || canvas.height !== h) { canvas.width = w; canvas.height = h; if (zoom) { canvas.style.width = w * zoom + 'px'; canvas.style.height = h * zoom + 'px'; } }
  const g = canvas.getContext('2d'); g.imageSmoothingEnabled = false;
  g.clearRect(0, 0, w, h); g.drawImage(sheet.img, x, y, w, h, 0, 0, w, h);
}
async function startTile(tile, item) {
  if (tile._canvas) return;
  const canvas = el('canvas'); tile._canvas = canvas;
  let sheet;
  try { sheet = await sheetOf(item); } catch { tile._canvas = null; return; }
  if (tile._canvas !== canvas || sheet.frames.length < 2) { if (tile._canvas === canvas) tile._canvas = null; return; }
  const pic = tile.querySelector('.pic');
  tile._still = [...pic.childNodes];
  const zoom = Number($('zoom').value);
  drawFrame(canvas, sheet, 0, zoom);
  pic.replaceChildren(canvas);
  playing.set(canvas, {sheet, i: 0, next: 0, zoom});
  if (!ticker) ticker = setInterval(tick, 30);
}
function stopTile(tile) {
  const canvas = tile._canvas; tile._canvas = null;
  if (!canvas) return;
  playing.delete(canvas);
  if (tile._still && canvas.isConnected) tile.querySelector('.pic').replaceChildren(...tile._still);
}
const watcher = new IntersectionObserver(entries => {
  for (const e of entries) e.isIntersecting ? startTile(e.target, e.target._item) : stopTile(e.target);
}, {rootMargin: '100px'});

// ------------------------------------------------------------------ sounds from a tile
const player = new Audio();
let playingTile = null;
function soundUrl(item) { return item.status === 'not imported' ? rawUrl(item) : 'file/' + item.files[0]; }
function toggleSound(item, button) {
  if (playingTile === button) { player.pause(); button.textContent = '▶'; playingTile = null; return; }
  if (playingTile) playingTile.textContent = '▶';
  player.src = soundUrl(item); player.play().catch(() => {});
  button.textContent = '■'; playingTile = button;
}
player.onended = () => { if (playingTile) playingTile.textContent = '▶'; playingTile = null; };

let TILES = [];  // the tiles drawn, in shown's order
let GROUPED = new Map();  // a heading -> how many stand under it
// Draws the list's first tiles; from: adds those after that many, keeping the rest.
function tiles(from = 0) {
  const grid = $('grid');
  const zoom = Number($('zoom').value);
  const list = $('mode').value === 'list';
  grid.className = (list ? 'list' : '') + (zoom ? ' zoomed' : '') + ($('names').value === 'short' ? ' short' : '');
  grid.style.setProperty('--tile', $('tile').value + 'px');
  if (!from) { watcher.disconnect(); playing.clear(); }
  const mode = $('animate').value;
  const heading = list ? null : HEADED[$('sort').value];
  if (!from) {
    TILES = []; GROUPED = new Map();
    if (heading) for (const item of shown) GROUPED.set(heading(item), (GROUPED.get(heading(item)) || 0) + 1 + (UNDER.get(item)?.length || 0));
  }
  const drawn = shown.slice(from, limit).map(item => {
    const pic = el('div', {className: 'pic'});
    const src = thumb(item);
    if (src) {
      const img = el('img', {src, loading: 'lazy'});
      img.onerror = () => img.replaceWith(el('span', {className: 'sym', textContent: SYM[item.kind]}));
      // At a zoom: the picture's own size times it, crisp.
      if (zoom) img.onload = () => { img.style.width = img.naturalWidth * zoom + 'px'; img.style.height = img.naturalHeight * zoom + 'px'; };
      pic.append(img);
    } else pic.append(el('span', {className: 'sym', textContent: SYM[item.kind] || '?'}));
    // The name to tell me about an asset by is its id (selectable), alone or under a name to read.
    const names = $('names').value, name = names === 'plain' ? item.name || item.last : names === 'id' ? item.id : item.last;
    const facts = [item.w ? item.w + '×' + item.h : '', item.frames > 1 ? item.frames + ' fr' : '', item.seconds ? item.seconds + ' s' : ''].filter(Boolean).join(' ');
    // What a file with only the install's name shows.
    const called = names !== 'plain' && item.status === 'not imported' && (item.object || item.homm3_effect);
    const flag = Flags.mark(el('span', {className: 'flag', textContent: '★'}), item.key);
    flag.onclick = e => { e.stopPropagation(); flagItem(item, flagOf(item) ? null : ''); };
    flag.oncontextmenu = e => Flags.menu(e, item.key, list => flagItem(item, list));
    const tile = el('div', {className: 'tile ' + STATUS[item.status][1] + (item === sel ? ' sel' : ''), title: item.id + (item.def_type ? ' (' + item.def_type + ')' : '')},
      pic, el('div', {className: 'cap'}, el('b', {textContent: name}), ...(names === 'plain' && item.name ? [el('span', {className: 'id', textContent: item.id})] : []), ...(called ? [el('span', {className: 'called', textContent: called})] : []), el('span', {textContent: ' ' + facts})), flag);
    tile.querySelector('.cap').append(tags(item));
    tile._item = item;
    const family = FAMILY.get(item), folded = UNDER.get(item)?.length;
    if (folded || family && OPEN.has(family)) {
      const badge = el('button', {className: 'small colours', textContent: folded ? `${folded + 1} colours` : 'fold', title: folded ? 'Show each colour; flags set on this tile are set on all of them' : 'Back to one tile'});
      badge.onclick = e => { e.stopPropagation(); openColours(family); };
      pic.append(badge);
    }
    if (animated(item) && (item.frames || 2) > 1) {
      tile.append(el('span', {className: 'anim', textContent: '↻'}));
      if (mode === 'hover') { tile.onmouseenter = () => startTile(tile, item); tile.onmouseleave = () => stopTile(tile); }
      else if (mode === 'always') watcher.observe(tile);
    }
    if (SOUNDS.includes(item.kind)) {
      const b = el('button', {className: 'small play', textContent: playingTile && player.src.endsWith(soundUrl(item)) ? '■' : '▶', title: 'Listen'});
      b.onclick = e => { e.stopPropagation(); toggleSound(item, b); };
      if (b.textContent === '■') playingTile = b;  // the tile drawn before is gone
      pic.append(b);
    }
    if (list) tile.append(el('span', {className: 'col ' + STATUS[item.status][1], style: 'color:var(--c)', textContent: STATUS[item.status][0]}),
      el('span', {className: 'col ' + HOMM[item.homm][1], style: 'color:var(--c)', textContent: item.homm === 'none' ? '' : 'HoMM3: ' + HOMM[item.homm][0].toLowerCase()}),
      el('span', {className: 'col', textContent: item.folder}), el('span', {className: 'col', textContent: item.def_type || item.kind}),
      el('span', {className: 'col', textContent: item.origin}), el('span', {className: 'col', textContent: sizeText(item.bytes)}));
    tile.classList.toggle('compared', COMPARED.includes(item.key));
    tile.classList.toggle('marked', MARKED.has(item));
    tile.onmousedown = e => { if (e.shiftKey) e.preventDefault(); };  // no text selection
    tile.onclick = e => { if (e.shiftKey) markTo(item); else if (e.ctrlKey || e.metaKey) compareWith(item); else { anchor = item; pick(item, tile); } };
    tile.ondblclick = e => { if (!e.ctrlKey && !e.target.closest('button, .flag')) large(true); };
    return tile;
  });
  TILES.push(...drawn);
  const kids = !heading ? drawn : drawn.flatMap((tile, n) => {
    const name = heading(tile._item), before = shown[from + n - 1];
    return before && heading(before) === name ? [tile] : [el('h4', {textContent: name}, el('span', {textContent: GROUPED.get(name)})), tile];
  });
  if (from) grid.append(...kids); else grid.replaceChildren(...kids);
  $('more').style.display = shown.length > limit ? '' : 'none';
  $('more').textContent = `Show more (${shown.length - limit} left)`;
}
