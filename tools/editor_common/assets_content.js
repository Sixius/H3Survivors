// The Assets tab, part 3: the game's content instead of files: what is enabled, tagged for a
// rework or not in the game yet, and the terms.
// ---- Not in H3 Survivors yet: one group, or every group ('') under its heading; null = the assets.
// A group with "on:" before it is one of the switches' (Enabled in H3S).
let CONTENT = [], cgroup = null, csel = null;
// "term:<group>" is the Terminology list's.
let TERMS = [];
let SWITCHES = [], ON = {}, savedOn = {}, STAMP = {}, LOCKED = {}, NAMES = {};
const switching = () => (cgroup || '').startsWith('on:');
const naming = () => (cgroup || '').startsWith('term:');
const switchesChanged = () => Object.keys(ON).some(k => ON[k] !== savedOn[k]);
// "tag:<group>" is the Rework or rebalance list's; the tags themselves are rework.js's.
let TAGGROUPS = [];
const tagging = () => (cgroup || '').startsWith('tag:');
const tagsOf = key => Rework.tags(key);
function takeContent(data) {
  CONTENT = data.content.groups;
  SWITCHES = data.switches.groups;
  TERMS = data.terms;
  ON = data.switches.on;
  savedOn = {...ON};
  STAMP = data.switches.stamp;
  TAGGROUPS = data.tags.groups;
  for (const g of SWITCHES) for (const i of g.items) { LOCKED[i.key] = i.locked; NAMES[i.key] = i.name; }
  // The picked entry may have left the list, or come back as a new one.
  csel = null;
  contentCats();
  if (cgroup !== null) drawContent();
  showBox();
}
// Undo's way in: the boxes as they were.
function putSwitches(value) { ON = value.on; contentCats(); if (cgroup !== null) drawContent(); showBox(); }
function switched(keys, on) {
  for (const k of keys) if (!LOCKED[k]) ON[k] = on;
  switchesChanged() ? Page.dirty() : Page.clean();
  contentCats(); drawContent(); showBox();
}
// The counts and the tagged lists follow the tags, changed here or in another tab.
Rework.onchange = () => { if (TAGGROUPS.length) { contentCats(); if (cgroup !== null && !naming()) drawContent(); } };
// The key of an entry that can be tagged, in any of the lists, or undefined.
function tagKey(group, item) {
  const key = item.key || group.id + '/' + item.id;
  return TAGGROUPS.some(g => key.startsWith(g.id + '/')) ? key : undefined;
}
// The switch of an entry of either view, or undefined: a Hero or a building has none.
const switchOf = (group, item) => item.key in ON ? item.key : (group.id + '/' + item.id in ON ? group.id + '/' + item.id : undefined);
function switchBox(key) {
  const locked = LOCKED[key];
  const box = el('input', {type: 'checkbox', checked: ON[key], disabled: !!locked});
  box.onchange = () => switched([key], box.checked);
  const label = el('label', {className: 'h3s-on' + (locked ? ' locked' : ON[key] ? '' : ' off'), title: locked || 'On or off in H3 Survivors. Save writes it to data/.'},
    box, 'Enabled in H3S' + (ON[key] === savedOn[key] ? '' : ' *'));
  label.onclick = e => e.stopPropagation();
  return label;
}
// The box in the panel at the right follows the tile's.
function showBox() {
  const old = document.querySelector('#info .h3s-on');
  if (old) old.replaceWith(switchBox(old.dataset.key));
  const now = document.querySelector('#info .h3s-on');
  if (old && now) now.dataset.key = old.dataset.key;
}
function contentCats() {
  const all = SWITCHES.flatMap(g => g.items);
  const line = (gid, name, items, note) => {
    const can = items.filter(i => !i.locked);
    const r = el('div', {className: 'cat' + (cgroup === gid ? ' on' : ''), title: note},
      el('span', {className: 'n', textContent: name}), el('span', {className: 'all', textContent: `${can.filter(i => ON[i.key]).length} of ${can.length}`}));
    r.onclick = () => pickContent(gid);
    return r;
  };
  const total = CONTENT.reduce((n, g) => n + g.items.length, 0), can = all.filter(i => !i.locked);
  $('n-enabled').textContent = `${can.filter(i => ON[i.key]).length} of ${can.length}`;
  $('n-rework').textContent = `${TAGGROUPS.flatMap(g => g.items).filter(i => tagsOf(i.key).length).length} tagged`;
  $('n-content').textContent = total;
  $('n-terms').textContent = TERMS.reduce((n, g) => n + g.terms.length, 0);
  $('scats').replaceChildren(line('on:', 'All of it', all, 'Every group, one under another'),
    ...SWITCHES.map(g => line('on:' + g.id, g.name, g.items, g.note)));
  const tagged = (gid, name, items) => {
    const r = el('div', {className: 'cat' + (cgroup === gid ? ' on' : '')}, el('span', {className: 'n', textContent: name}),
      el('span', {className: 'all', textContent: `${items.filter(i => tagsOf(i.key).length).length} tagged`}));
    const split = el('div', {className: 'split'});
    for (const [tag, [label]] of Object.entries(Rework.TAGS)) {
      const n = items.filter(i => tagsOf(i.key).includes(tag)).length;
      if (!n) continue;
      const chip = el('span', {className: 't-' + tag, textContent: `${label} ${n}`, title: 'Show only these'});
      chip.onclick = e => { e.stopPropagation(); $('tonly').value = tag; pickContent(gid); };
      split.append(chip);
    }
    if (split.childElementCount) r.append(split);
    // All of it opens on the reminders; a group on every entry, to tag more.
    r.onclick = () => { $('tonly').value = gid === 'tag:' ? 'any' : ''; pickContent(gid); };
    return r;
  };
  $('rcats').replaceChildren(tagged('tag:', 'All tagged', TAGGROUPS.flatMap(g => g.items)),
    ...TAGGROUPS.map(g => tagged('tag:' + g.id, g.name, g.items)));
  const row = (gid, name, n, of, note) => {
    const r = el('div', {className: 'cat' + (cgroup === gid ? ' on' : ''), title: note},
      el('span', {className: 'n', textContent: name}), el('span', {className: 'all', textContent: n}));
    if (of) r.append(el('span', {className: 'of', textContent: `unused, of ${of} in HoMM3`}));
    r.onclick = () => pickContent(gid);
    return r;
  };
  $('ccats').replaceChildren(row('', 'All of it', total, 0, 'Every group, one under another'),
    ...CONTENT.map(g => row(g.id, g.name, g.items.length, g.total, g.note)));
  $('tcats').replaceChildren(row('term:', 'All of it', TERMS.reduce((n, g) => n + g.terms.length, 0), 0, 'Every term, by group'),
    ...TERMS.map(g => row('term:' + g.id, g.name, g.terms.length, 0, g.name)));
}
function pickContent(gid) {
  large(false);
  cgroup = gid; cat = '';
  const [view, group] = gid.includes(':') ? gid.split(':') : ['', gid];
  setHash('#' + {on: 'enabled', tag: 'rework', term: 'terms', '': 'content'}[view] + (group && '=' + group));
  for (const id of ['head', 'grid', 'more', 'wait']) $(id).style.display = 'none';
  $('content').style.display = '';
  $('main').scrollTop = 0;
  openSection(switching() ? 'enabled' : tagging() ? 'rework' : naming() ? 'terms' : 'content');
  cats(); contentCats(); drawContent();
}
function leaveContent() {
  if (cgroup === null) return;
  cgroup = null; csel = null;
  setHash('');
  for (const id of ['head', 'grid']) $(id).style.display = '';
  $('content').style.display = 'none';
  contentCats();
}
let shownSwitches = [];
// A spell group's own choices: shown when only it is.
const spellBar = SpellList.bar($('spellbar'), () => drawContent());
for (const select of [...document.querySelectorAll('#spellbar select')].slice(0, 2)) Choice.buttons(select);  // school, level
const contentText = item => [item.name, item.id, item.sub, ...item.tags, ...item.why, ...item.facts.map(f => String(f[1]))].join(' ').toLowerCase();
// The terms' pictures, taken in the game: all at once, the first time they are
// looked at. termsTaken: null until asked for, 0 while the game draws them, then
// when they came, or false when it couldn't.
let termsTaken = null;
async function takeTerms(again) {
  termsTaken = 0; termState();
  let done = false;
  try { done = await (await fetch(again ? 'terms/again' : 'terms/draw')).json(); } catch (e) { /* the server is gone */ }
  termsTaken = done && Date.now();
  termState();
  if (naming()) drawContent();
}
function termState() {
  $('termsagain').disabled = termsTaken === 0;
  $('termstate').textContent = termsTaken === 0 ? 'The game is taking the pictures: about a minute...' : termsTaken === false ? "The game couldn't take the pictures." : '';
}
const termPic = t => el('div', {className: 'pic'}, ...(termsTaken ? [el('img', {src: `terms/${t.id}.png?${termsTaken}`, alt: ''})] : []));
$('termsagain').onclick = () => takeTerms(true);
// The terms of one group, or of all, that hold every word searched for.
function drawTerms(words) {
  const asked = cgroup.replace('term:', ''), kids = [];
  let n = 0;
  for (const g of TERMS.filter(g => !asked || g.id === asked)) {
    const found = g.terms.filter(t => { const all = [t.name, t.text, ...t.code].join(' ').toLowerCase(); return words.every(w => all.includes(w)); });
    n += found.length;
    if (!asked && found.length) kids.push(el('h4', {textContent: g.name}));
    for (const t of found) kids.push(el('div', {className: 'term'}, termPic(t), el('b', {textContent: t.name}), el('span', {textContent: t.text}),
      ...(t.code.length ? [el('code', {textContent: t.code.join(', '), title: 'In the code or data'})] : [])));
  }
  if (!n) kids.push(el('p', {className: 'why', textContent: 'No such term.'}));
  $('cgrid').replaceChildren(...kids);
  const g = TERMS.find(x => x.id === asked);
  $('cshow').replaceChildren('Terminology › ', el('b', {textContent: g ? g.name : 'All of it'}));
  $('ccount').textContent = `${n} shown`;
}
function drawContent() {
  const words = $('cfind').value.toLowerCase().split(/\s+/).filter(Boolean);
  $('picturebar').style.display = naming() ? 'none' : '';
  $('tagbar').style.display = tagging() ? '' : 'none';
  $('spellbar').style.display = cgroup.replace(/^(on|tag):/, '') === 'spells' ? '' : 'none';
  $('termbar').style.display = naming() ? '' : 'none';
  $('cgrid').classList.toggle('terms', naming());
  if (naming()) { $('switchbar').style.display = 'none'; drawTerms(words); if (termsTaken === null) takeTerms(false); return; }
  const asked = cgroup.replace(/^(on|tag):/, ''), source = switching() ? SWITCHES : tagging() ? TAGGROUPS : CONTENT;
  const groups = source.filter(g => !asked || g.id === asked);
  const only = $('conly').value;
  const tag = $('tonly').value;
  const wanted = i => tagging() ? !tag || (tag === 'any' ? tagsOf(i.key).length > 0 : tagsOf(i.key).includes(tag)) : !switching() || !only || (only === 'locked' ? !!i.locked : !i.locked && ON[i.key] === (only === 'on'));
  $('switchbar').style.display = switching() ? '' : 'none';
  shownSwitches = [];
  const kids = [];
  let n = 0;
  for (const g of groups) {
    const found = g.items.filter(i => { const t = contentText(i); return wanted(i) && words.every(w => t.includes(w)); });
    const items = asked === 'spells' ? spellBar.pick(found) : found;
    n += items.length;
    if (switching()) shownSwitches.push(...items.map(i => i.key));
    if (!asked && items.length) kids.push(el('h4', {textContent: g.name}, el('span', {textContent: items.length + (g.note ? ` — ${g.note}` : '')})));
    for (const item of items) kids.push(contentTile(g, item));
  }
  if (!n) kids.push(el('p', {className: 'why', textContent: tagging() ? 'Nothing tagged here. Pick a group at the left to tag its entries.' : switching() ? 'Nothing here.' : 'Nothing unused here.'}));
  $('cgrid').replaceChildren(...kids);
  const g = source.find(x => x.id === asked);
  $('cshow').replaceChildren(switching() ? 'Enabled in H3S › ' : tagging() ? 'Rework or rebalance › ' : 'Not in H3 Survivors yet › ', el('b', {textContent: g ? g.name : 'All of it'}));
  $('ccount').textContent = `${n} shown`;
}
function contentPic(item, zoom) {
  if (!item.pic) return el('span', {className: 'sym', textContent: '?'});
  const img = el('img', {src: 'file/' + item.pic, loading: 'lazy'});
  img.onload = () => { img.style.width = img.naturalWidth * zoom + 'px'; };
  return img;
}
function contentTile(group, item) {
  const key = switchOf(group, item), tkey = tagKey(group, item);
  const tile = el('div', {className: 'tile' + (csel === item ? ' sel' : '') + (switching() ? (ON[key] ? ' enabled' : ' off') : '') + (tkey && tagsOf(tkey).length ? ' tagged' : ''), title: item.why.join('\n')},
    el('div', {className: 'pic'}, contentPic(item, Number($('czoom').value))),
    el('div', {className: 'cap'}, el('b', {textContent: item.name}), el('span', {textContent: item.sub}),
      el('div', {className: 'tags'}, ...item.tags.map(t => el('span', {className: 'tag s-unused', textContent: t}))),
      ...(key && !tagging() ? [switchBox(key)] : []), ...(tkey ? [Rework.box(tkey)] : [])));
  tile.onclick = () => {
    csel = item;
    document.querySelectorAll('#cgrid .tile.sel').forEach(t => t.classList.remove('sel'));
    tile.classList.add('sel');
    showContent(group, item);
  };
  return tile;
}
function showContent(group, item) {
  stopAnim(); sel = null;
  const dl = el('dl');
  for (const [k, v] of item.facts) dl.append(el('dt', {textContent: k}), el('dd', {textContent: v}));
  const art = el('dl');
  if (item.assets.length) art.append(el('dt', {textContent: 'Imported art'}), el('dd', {}, ...item.assets.map(a => el('div', {}, link(a)))));
  const key = switchOf(group, item), box = key ? [switchBox(key)] : [];
  if (key) box[0].dataset.key = key;
  const tkey = tagKey(group, item);
  if (tkey) box.push(Rework.box(tkey));
  $('info').replaceChildren(el('h2', {textContent: item.name}), el('p', {className: 'why', textContent: item.sub}), ...box,
    el('div', {id: 'view'}, contentPic(item, 3)),
    el('p', {className: 'answer'}, el('b', {textContent: group.name + (tagging() ? '' : ': ')}), tagging() ? '' : item.key ? group.note : 'why it is unused'),
    el('ul', {className: 'whys'}, ...item.why.map(w => el('li', {textContent: w}))), dl, art);
}
