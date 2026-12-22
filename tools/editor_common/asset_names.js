// The Assets tab's plain names, and which entries are one picture in several player colours. By
// the id, HoMM3's name for the object, or how HoMM3 names its campaign regions. No page needed,
// so test/test_editors.py can run it.
const PLAYERS = ['red', 'blue', 'tan', 'green', 'orange', 'purple', 'teal', 'pink'];
// The endings of HoMM3's own files in a player's colour.
const COLOURS = {bl: 'blue', br: 'tan', gr: 'green', or: 'orange', pi: 'pink', re: 'red', te: 'teal', vi: 'purple',
  b: 'blue', n: 'tan', g: 'green', o: 'orange', p: 'pink', r: 'red', t: 'teal', v: 'purple'};
const STATES = {co: 'conquered', en: 'enabled', se: 'selected'};
const REGION = /^([a-z0-9]{2,4})_(co|en|se)(bl|br|gr|or|pi|re|te|vi|[bgnoprtv])?\.pcx$/;
// Flags, buttons and dialog frames: a name, a letter or word for the colour, the ending.
const COLOURED = [/^(abf0\d)[a-z](\.def)$/, /^(adopb\d)[a-z](\.def)$/, /^(adopflg)[a-z](\.pcx)$/, /^(af0)[0-7](e?\.def)$/,
  /^(pr)(?:blue|green|orange|purple|red|rose|tan|teal)(\.pcx)$/];

// What the colours of one picture have in common, or '' for an entry with no colours.
function familyOf(item) {
  if (item.status !== 'not imported') return /_player\d+/.test(item.id) ? item.id.replace(/_player\d+/, '') : '';
  const name = item.id.toLowerCase(), region = name.match(REGION);
  if (region) return `${region[1]}_${region[2]}*.pcx`;
  for (const pattern of COLOURED) {
    const found = name.match(pattern);
    if (found) return found[1] + '*' + found[2];
  }
  return '';
}

// {entry: its family} for the entries that are one picture in two or more colours: the same name
// but for the colour, archive, size, and all in use, unused or not imported.
function families(items) {
  const bases = new Set(items.map(familyOf).filter(Boolean)), found = new Map();
  for (const item of items) {
    const name = familyOf(item) || (item.status !== 'not imported' && bases.has(item.id) ? item.id : '');
    if (!name) continue;
    const use = ['unused', 'not imported'].includes(item.status) ? item.status : 'in use';
    const key = [item.top, name, item.w, item.h, use].join('|');
    if (!found.has(key)) found.set(key, []);
    found.get(key).push(item);
  }
  return new Map([...found].filter(([, all]) => all.length > 1).flatMap(([key, all]) => all.map(item => [item, key])));
}

// Folders that say nothing a name needs: "ui/creature_big/pikeman" is a Pikeman.
const SILENT = /^(ui|map_object|dwelling|scenery|creature_big|creature_small|resource|resource_small|resource_pile|effect|primary|sfx|music|text|town|hero|creature|artifact|skill|spell|ground|road|river|ambient|hoof|font)$/;
const plain = part => part.replace(/(^|_)bg(?=_|$)/, '$1background').replaceAll('_', ' ');
const capital = text => text.charAt(0).toUpperCase() + text.slice(1);

// A name to read, or '' when only the file's own name is known.
function nameOf(item) {
  if (item.status === 'not imported') {
    const region = item.id.toLowerCase().match(REGION);
    if (region) return `Region ${region[1].toUpperCase()}, ${STATES[region[2]]}${region[3] ? ', ' + COLOURS[region[3]] : ''}`;
    // "Pikeman (Monster)": the class in brackets is for the search and the panel.
    return (item.object || '').replace(/ \([^)]*\)$/, '') || item.homm3_effect || '';
  }
  const player = item.id.match(/_player(\d+)/);
  const parts = item.id.replace(/_player\d+/, '').split('/'), last = parts.pop(), folder = parts.at(-1) || '';
  let name;
  // A scenery file keeps HoMM3's short name: the object it draws says more.
  if (folder === 'scenery') name = item.object ? item.object.replace(/ \([^)]*\)$/, '') : last;
  else if (['icon', 'area', 'outline'].includes(folder)) name = `${capital(plain(parts.at(-2)))}: ${plain(last)}, ${folder}`;
  else if (/^\d+$/.test(last)) name = capital(plain(folder)) + ' ' + last;
  else name = SILENT.test(folder) ? capital(plain(last)) : `${capital(plain(folder))}: ${plain(last)}`;
  return name + (player ? `, ${PLAYERS[player[1]] || 'player ' + player[1]}` : '');
}
if (typeof module !== 'undefined') module.exports = {families, nameOf};
