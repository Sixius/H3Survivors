// The Assets tab, part 2: the panel at the right, animations, the large view, side by side.
// ------------------------------------------------------------------ the preview
let anim = null;
// What the keys do to the preview: {toggle: play or stop it, step(by): a frame on or back}.
let viewer = {};
function stopAnim() { if (anim) clearInterval(anim); anim = null; viewer = {}; }
function pick(item, tile) {
  sel = item;
  if (cgroup === null) { setHash(hashOf(item.key)); saveView(); }
  document.querySelectorAll('.tile.sel').forEach(t => t.classList.remove('sel'));
  if (tile) { tile.classList.add('sel'); tile.scrollIntoView({block: 'nearest'}); }
  stopAnim();
  const info = $('info');
  $('side').classList.add('picked');
  const view = el('div', {id: 'view', title: 'Double-click: large view'});
  view.ondblclick = () => large(!document.body.classList.contains('large'));
  const ctl = el('div', {className: 'ctl'});
  const zoom = el('select', {id: 'pzoom'}, ...[1, 2, 3, 4, 6, 8].map(z => el('option', {value: z, textContent: z + '×'})));
  zoom.value = heldZoom || (item.w && item.w < 120 ? 3 : item.w && item.w < 260 ? 2 : 1);
  zoom.addEventListener('change', () => { if (heldZoom) heldZoom = zoom.value; });
  const raw = item.status === 'not imported';
  const shut = el('button', {id: 'shut', textContent: 'Close (Esc)', onclick: () => large(false)});
  info.replaceChildren(el('h2', {textContent: item.name || item.id}), ...(item.name ? [el('code', {className: 'id', textContent: item.id})] : []), view, shut, ctl);
  const kin = KIN.get(FAMILY.get(item));
  if (kin) ctl.append(el('span', {className: 'wide kin', title: 'The same picture in each player colour'}, ...kin.map(i => {
    const b = el('button', {className: i === item ? 'on' : '', title: i.name || i.id}, el('img', {src: thumb(i)}));
    b.onclick = () => pick(i, TILES[shown.indexOf(i)] || null);
    return b;
  })));
  if (item.kind === 'animation' && animated(item)) animation(item, view, ctl, zoom);
  else if (item.kind === 'picture' || item.kind === 'animation') {
    const img = el('img', {src: raw ? (item.ext === 'def' ? rawUrl(item) + '/thumb.png' : rawUrl(item)) : 'file/' + item.files[0]});
    ctl.append('Zoom', Choice.buttons(zoom));
    const fit = () => { img.style.width = (img.naturalWidth * zoom.value) + 'px'; };
    img.onload = fit; zoom.onchange = fit;
    view.append(img);
  } else if (SOUNDS.includes(item.kind)) {
    const audio = el('audio', {controls: true, src: soundUrl(item), style: 'width:100%'});
    view.append(audio);
    viewer.toggle = () => { player.pause(); audio.paused ? audio.play().catch(() => {}) : audio.pause(); };
    if ($('play').checked) { player.pause(); audio.play().catch(() => {}); }
  } else if (item.kind === 'text' || (raw && item.ext === 'txt')) {
    const pre = el('pre', {textContent: '...'});
    fetch(raw ? rawUrl(item) : 'file/' + item.files[0]).then(r => r.text()).then(t => { pre.textContent = t.slice(0, 20000); });
    view.append(pre);
  } else view.append(el('span', {className: 'why', textContent: 'No preview for this kind.'}));
  if (thumb(item)) ctl.append(swatches());
  const st = STATUS[item.status], hm = HOMM[item.homm];
  info.append(el('p', {className: 'answer'}, el('b', {textContent: 'In H3 Survivors: '}), el('span', {className: 'tag h3s ' + st[1], textContent: st[0], title: st[2]}),
      item.seen ? 'first on ' + item.seen + (item.seen_by === 'bot' ? ', by the bot or a window tool (tools/asset-sweep.ps1)' : '') : ''),
    el('p', {className: 'answer'}, el('b', {textContent: 'In HoMM3: '}), el('span', {className: 'tag homm ' + hm[1], textContent: hm[0], title: hm[2]}),
      item.homm === 'used' ? 'named in ' + item.homm3 + '.' : (item.homm === 'cut' ? 'Nothing in HoMM3 names it.' : '') + (item.hota ? ' Horn of the Abyss names it in ' + item.hota + '.' : '')));
  const dl = el('dl');
  const row = (k, v) => { if (v !== undefined && v !== '' && !(Array.isArray(v) && !v.length)) dl.append(el('dt', {textContent: k}), el('dd', {}, ...[].concat(v))); };
  row('Group', item.cat + (item.group === item.cat ? '' : ': ' + item.group));
  row('Kind', item.kind + (item.def_type ? `, ${item.def_type} DEF` : item.ext ? ` (${item.ext})` : ''));
  row('Size', (item.w ? `${item.w} × ${item.h} px, ` : '') + sizeText(item.bytes));
  row('Frames', item.frames ? item.frames + (item.groups_n > 1 ? ` in ${item.groups_n} groups` : '') : '');
  row('Length', item.seconds ? item.seconds + ' s' : '');
  row('Source', item.origin);
  row(raw ? 'In' : 'Folder', item.folder);
  row('Same thing imported', (item.same_as || []).map(s => el('div', {}, link(s.id), ` (${STATUS[s.status][0].toLowerCase()})`))
    .concat(item.same_more ? [el('div', {textContent: `and ${item.same_more} more`})] : []));
  row('HoMM3 object', item.object || '');
  row('HoMM3 effect of', item.homm3_effect ? item.homm3_effect + " (HoMM3's own name for it, in Heroes3.exe)" : '');
  row('Named as', item.named_as ? el('code', {textContent: item.named_as}) : '');
  row('Id from', item.id_from ? 'an entry\'s id in ' + item.id_from : '');
  row('Where', item.where.map(w => el('div', {}, codeLink(w))).concat(item.named > item.where.length ? [el('div', {textContent: `and ${item.named - item.where.length} more`})] : []));
  row('Files', item.files.map(f => el('div', {}, el('code', {textContent: f}))));
  row('Parts', (item.parts || []).map(f => el('div', {}, el('code', {textContent: f}))));
  row('Made from', item.from.map(f => el('div', {}, el('code', {textContent: f.replace(/^music:/, 'Mp3/')}))));
  const copy = el('button', {className: 'small', textContent: 'Copy id'});
  copy.onclick = () => navigator.clipboard.writeText(item.id);
  const share = el('button', {className: 'small', textContent: 'Copy link', title: 'An address that opens this asset here'});
  share.onclick = () => navigator.clipboard.writeText(location.origin + '/#assets' + hashOf(item.key));
  const note = el('textarea', {id: 'note', placeholder: 'A note for the flag: what to do with it'});
  let wait = null;
  // Kept as it is typed; a note on an unflagged entry flags it.
  note.oninput = () => { clearTimeout(wait); wait = setTimeout(() => Flags.note(item.key, note.value.trim()), 400); };
  note.onblur = () => { if (wait) { clearTimeout(wait); wait = null; if (note.value.trim() !== (flagOf(item)?.note || '')) Flags.note(item.key, note.value.trim()); } };
  info.append(el('div', {className: 'ctl', id: 'flagging'}), note, copy, ' ', share);
  showFlag();
  if (!raw && SOUNDS.includes(item.kind) && /^(sfx|music)\//.test(item.id)) {
    const hash = 'pick=' + encodeURIComponent(item.id);
    const open = el('button', {className: 'small', textContent: 'Open in Sounds', title: 'When the game plays it, and choosing another for it'});
    open.onclick = () => parent !== window ? parent.postMessage({open: {tool: 'sounds', hash}}, '*') : window.open('../sounds/#' + hash);
    info.append(' ', open);
  }
  info.append(dl);
}
// The picked asset's flag: its list and its note.
function showFlag() {
  const now = sel && flagOf(sel);
  const button = (list, name, title) => {
    const b = el('button', {className: 'small' + (list ? ' f-' + list + (now?.list === list ? ' on' : '') : ''), textContent: name, title});
    b.onclick = () => flagItem(sel, now?.list === list ? null : list);
    return b;
  };
  $('flagging').replaceChildren('Flag', ...Object.entries(Flags.LISTS).map(([list, [name, title]], n) =>
    button(list, (now?.list === list ? '★ ' : '☆ ') + name, `${title} (key ${n + 1}); again: no flag`)),
    ...(Flags.failed ? [el('span', {className: 'flag-failed', textContent: Flags.failed})] : []));
  const note = $('note');
  if (document.activeElement !== note) note.value = now?.note || '';
}
// A place in the code or data ("scripts/foo.gd:12") that opens it in VS Code.
function codeLink(where) {
  const code = el('code', {textContent: where}), found = where.match(/^([\w.-]+\/[\w./-]+\.\w+)(:\d+)?$/);
  return found ? el('a', {href: `vscode://file/${encodeURI(REPO)}/${found[1]}${found[2] || ''}`, title: 'Open it in VS Code'}, code) : code;
}
// An imported id that opens its own entry when clicked.
function link(id) {
  const target = BY_ID.get(id);
  const code = el('code', {textContent: id});
  if (!target) return code;
  return el('a', {href: '#', title: 'Open it', onclick: e => { e.preventDefault(); pick(target, null); }}, code);
}
// Plays an imported animation (its sheet and meta.json) or a DEF from the install, by group,
// or every group side by side ('*').
async function animation(item, view, ctl, zoom) {
  const group = el('select', {title: 'Which of its animations'}), pickGroup = el('span', {className: 'wide'}, Choice.buttons(group));
  const fps = el('input', {type: 'number', value: 10, min: 1, max: 60, style: 'width:50px'});
  const usual = el('button', {className: 'small', title: 'Back to this speed'});
  const pause = el('button', {className: 'small', textContent: 'Pause', title: 'Space'});
  const slider = el('input', {type: 'range', min: 0, max: 0, value: 0, title: 'The frame shown'});
  const back = el('button', {className: 'small', textContent: '◀', title: 'A frame back (,)'}), on = el('button', {className: 'small', textContent: '▶', title: 'A frame on (.)'});
  const fr = el('span');
  let cells = [], i = 0, going = true, speed = 10;
  const bar = el('div', {className: 'ctl'}, back, pause, on, slider, fr);
  ctl.append(pickGroup, 'Zoom', Choice.buttons(zoom), 'fps', fps, usual);
  ctl.after(bar);
  const longest = () => Math.max(1, ...cells.map(c => c.sheet.frames.length));
  const show = () => {
    for (const c of cells) paint(c, i, Number(zoom.value));
    const n = longest(), k = (i % n + n) % n;
    slider.max = n - 1; slider.value = k;
    fr.textContent = `${k + 1}/${n}`;
  };
  const run = () => { clearInterval(anim); anim = null; if (going && longest() > 1) anim = setInterval(() => { i++; show(); }, 1000 / Math.max(1, Number(fps.value))); };
  const play = now => { going = now; pause.textContent = going ? 'Pause' : 'Play'; run(); };
  const step = by => { if (going) play(false); i += by; if (i < 0) i += longest(); show(); };
  pause.onclick = () => play(!going);
  back.onclick = () => step(-1); on.onclick = () => step(1);
  slider.oninput = () => { if (going) play(false); i = Number(slider.value); show(); };
  usual.onclick = () => { fps.value = speed; run(); };
  fps.onchange = run; zoom.onchange = show;
  viewer = {toggle: pause.onclick, step};
  let groups;
  if (item.status === 'not imported') groups = Object.entries(item.groups || {}).filter(([, n]) => n);
  else {
    const meta = await (await fetch('file/' + item.id + '/meta.json')).json();
    groups = Object.entries(meta).filter(([, v]) => v && v.frames && v.frames.length).map(([k, v]) => [k, v.frames.length]);
  }
  if (sel !== item || !view.isConnected) return;
  group.replaceChildren(...groups.map(([k, n]) => el('option', {value: k, textContent: `${k} (${n})`})),
    ...(groups.length > 1 ? [el('option', {value: '*', textContent: `all groups (${groups.length})`})] : []));
  pickGroup.hidden = groups.length < 2;
  // Start on the group a tile plays: the first that moves.
  const moving = groups.find(([k, n]) => k === 'idle' && n > 1) || groups.find(([, n]) => n > 1);
  if (moving) group.value = moving[0];
  group.onchange = async () => {
    const asked = group.value, all = asked === '*';
    const found = await Promise.all((all ? groups.map(([k]) => k) : [asked]).map(name =>
      sheetOf(item, name).then(sheet => ({sheet, name, canvas: el('canvas')}), () => null)));
    if (sel !== item || !view.isConnected || group.value !== asked) return;
    cells = found.filter(Boolean);
    view.classList.toggle('many', all);
    if (!cells.length) { view.replaceChildren(el('span', {className: 'why', textContent: 'Can\'t show this one.'})); return; }
    view.replaceChildren(...cells.map(c => all ? el('figure', {}, c.canvas, el('figcaption', {textContent: `${c.name} (${c.sheet.frames.length})`})) : c.canvas));
    speed = Math.round(cells[0].sheet.fps || 10);
    usual.textContent = item.status === 'not imported' ? `${speed} fps` : `game: ${speed} fps`;
    fps.value = speed; i = 0; show(); run();
  };
  group.onchange();
}
// One frame of a sheet on its canvas, drawn zoom times its size: {canvas, sheet}.
function paint(cell, i, zoom) {
  const frames = cell.sheet.frames, [x, y, w, h] = frames[(i % frames.length + frames.length) % frames.length];
  cell.canvas.width = w; cell.canvas.height = h;
  cell.canvas.style.width = w * zoom + 'px';
  cell.canvas.getContext('2d').drawImage(cell.sheet.img, x, y, w, h, 0, 0, w, h);
}
// What stands behind the pictures: kept, for the preview and the tiles.
const BACKS = {'': 'Checkered', black: 'Black', grass: 'Grass green', magenta: 'Magenta'};
function setBack(back) {
  for (const name of Object.keys(BACKS)) if (name) document.body.classList.toggle('back-' + name, name === back);
  for (const b of document.querySelectorAll('.swatch')) b.classList.toggle('on', b.dataset.back === back);
}
function swatches() {
  const now = kept('back') || '';
  return el('span', {style: 'display:flex;gap:4px'}, ...Object.entries(BACKS).map(([back, title]) => {
    const b = el('button', {className: 'swatch' + (back ? ' back-' + back : '') + (back === now ? ' on' : ''), title: title + ' behind the pictures'});
    if (!back) b.style.background = 'repeating-conic-gradient(#555 0 25%, #222 0 50%) 0 0 / 8px 8px';
    b.dataset.back = back;
    b.onclick = () => { keep('back', back); setBack(back); };
    return b;
  }));
}
// The large view: the preview over the main area. The zoom it opens with holds for what is picked in it.
let heldZoom = null;
function large(on) {
  if (on && (!sel || cgroup !== null)) return;
  heldZoom = on ? $('pzoom')?.value || 1 : null;
  document.body.classList.toggle('large', on);
  fitLarge();
}
function fitLarge() {
  const box = $('main').getBoundingClientRect(), style = document.body.style;
  for (const [name, size] of [['--mx', box.left], ['--my', box.top], ['--mw', box.width], ['--mh', box.height]]) style.setProperty(name, size / uiScale() + 'px');
}
new ResizeObserver(fitLarge).observe($('main'));
// Up to four pictures or animations side by side, all on the same frame: their keys.
let COMPARED = [], comparing = null;
async function compareWith(item) {
  // The first one joins the picked one.
  if (!COMPARED.length && sel && sel !== item && thumb(sel)) COMPARED = [sel.key];
  if (COMPARED.includes(item.key)) COMPARED = COMPARED.filter(key => key !== item.key);
  else if (thumb(item)) COMPARED = [...COMPARED, item.key].slice(-4);
  for (const tile of TILES) tile.classList.toggle('compared', COMPARED.includes(tile._item.key));
  const asked = COMPARED, items = asked.map(key => ITEMS.find(i => i.key === key)).filter(Boolean);
  const cells = (await Promise.all(items.map(async one => {
    try {
      if (animated(one)) return {item: one, canvas: el('canvas'), sheet: await sheetOf(one)};
      const img = new Image(); img.src = thumb(one); await img.decode();
      return {item: one, canvas: el('canvas'), sheet: {img, frames: [[0, 0, img.naturalWidth, img.naturalHeight]]}};
    } catch (e) { return null; }
  }))).filter(Boolean);
  if (asked !== COMPARED) return;
  clearInterval(comparing); comparing = null;
  $('compare').hidden = !cells.length;
  const none = el('button', {className: 'small', textContent: 'Close'});
  none.onclick = () => { COMPARED = [item.key]; compareWith(item); };
  const zoom = el('select', {}, ...[1, 2, 3, 4].map(z => el('option', {value: z, textContent: z + '×'})));
  zoom.value = cells.every(c => c.sheet.frames[0][2] < 110) ? 2 : 1;
  let i = 0;
  const show = () => { for (const c of cells) paint(c, i, Number(zoom.value)); };
  zoom.onchange = show;
  $('compare').replaceChildren(el('div', {className: 'ctl'}, `Side by side (${cells.length} of 4)`, Choice.buttons(zoom), none),
    el('div', {className: 'cells'}, ...cells.map(c => {
      const box = el('figure', {title: 'Click: pick it. Ctrl+click: take it away'}, el('div', {}, c.canvas), el('figcaption', {textContent: c.item.id}));
      box.onclick = e => e.ctrlKey || e.metaKey ? compareWith(c.item) : pick(c.item, TILES[shown.indexOf(c.item)] || null);
      return box;
    })));
  show();
  if (cells.some(c => c.sheet.frames.length > 1)) comparing = setInterval(() => { i++; show(); }, 100);
}
