// Where the Assets tab (assets_page.html) files an entry: its category, and the group inside it.
// An imported entry goes by its id, one never imported by its DEF type, HoMM3's name for the map
// object, or how HoMM3 starts its file names. No page needed, so test/test_editors.py can run it.
const CATS = ['Map objects', 'Creatures', 'Heroes', 'Towns', 'Spells & effects', 'Artifacts', 'Skills', 'Battlefields', 'Terrain',
  'Interface', 'Campaigns', 'Sounds', 'Music', 'Videos', 'Fonts & texts', 'Other files'];
const TOWNS = ['castle', 'rampart', 'tower', 'inferno', 'necropolis', 'dungeon', 'stronghold', 'fortress', 'conflux'];
const words = name => (name.charAt(0).toUpperCase() + name.slice(1)).replaceAll('_', ' ');

// HoMM3's file names, by how they start: [pattern, category, group]. The first that fits counts.
const FILES = [
  // The campaign maps' regions (ara_cobl: map, region, state and player colour) and their backgrounds.
  [/^((ar|bb|br|el|hs|is|kr|nb|ni|rn|sp|ta|ua|e1|e2|g[123]|n1|s1)[a-z0-9]{0,2}_|e1p\d_)/, 'Campaigns', 'Map regions'],
  [/^(bo[a-z]{3,}|bo\d\d[a-z]|cbon)\w*\.pcx$/, 'Campaigns', 'Starting bonuses'],
  [/^(csl|cam|cmpscan|css|hiscc)|\.h3c$/, 'Campaigns', 'Screens and files'],
  [/^hp[sl]/, 'Heroes', 'Portraits'],
  [/^cmbk/, 'Battlefields', 'Backgrounds'],
  [/^sg(cs|dn|el|fr|in|nc|rm|st|tw)/, 'Battlefields', 'Siege walls'],
  [/^ob[a-z]{3}\w*\.(def|pcx)$/, 'Battlefields', 'Obstacles'],
  [/^(tp|tb|tz|to)[a-z]|^town/, 'Towns', 'Town windows'],
];
const INTERFACE = [
  [/^(adv|adop|iam|icm|ihm|ilck|imrl|imana|imobil|ad(stat|roll)|kresbar|vw|ov|radar)/, 'Adventure map'],
  [/^(sc|ran|gsp|gt|newgame|loadgame|mainmenu|his|gamsel)/, 'New Game and menus'],
  [/^(mu|irc|chat)/, 'Multiplayer'],
  [/^(so|sysop)/, 'System Options'],
];
const VOICES = /^(abvo|h3x2|[egns]\d)/;

// What a map object is, by HoMM3's name for it: "Gold Mine (Mine)" names the class last.
function mapGroup(object) {
  if (/\(Mine\)|^Mine$/.test(object)) return 'Mines';
  if (/Creature Generator|Dwelling|Refugee Camp/.test(object)) return 'Dwellings';
  if (/Artifact|Relic|Spell Scroll/.test(object)) return 'Artifacts';
  if (/Monster/.test(object)) return 'Creatures';
  if (/Town\b|Garrison/.test(object)) return 'Towns';
  if (/Border|Keymaster|Monolith|Subterranean Gate/.test(object)) return 'Gates and monoliths';
  if (/Clover Field|Cursed Ground|Evil Fog|Fiery Fields|Favorable Winds|Holy Ground|Lucid Pools|Magic Clouds|Magic Plains|Rocklands/.test(object)) return 'Magic terrain';
  if (/^(Trees|.* Trees|Rock|Mountain|Crater|Shrub|Dead Vegetation|Lava.*|Flowers|Outcropping|River Delta|Cactus|Lake|Mushrooms|.* Hills|Subterranean Rocks|Swamp Foliage|Hole|Kelp|Mound|Reef|Mandrake|Stump|Volcano|Moss|Vines|Sand Dune|Sand Pit|Skull|Log|Frozen Lake|Canyon|Barrels|.*Bush.*|Plant|Yucca Trees)$/.test(object)) return 'Scenery';
  return object ? 'Places' : 'No name in HoMM3';
}

// [category, group] of an entry.
function placeOf(item) {
  const id = item.id, [top, sub, third] = id.split('/'), type = item.def_type || '';
  if (item.status !== 'not imported') {
    const ui = top === 'ui';
    if (ui && sub === 'scenery') return ['Map objects', 'Scenery'];
    if (ui && sub === 'map_object') return ['Map objects', third === 'dwelling' ? 'Dwellings' : item.object ? mapGroup(item.object) : 'Places'];
    if (ui && sub === 'siege' && third && type !== 'spell') return ['Battlefields', TOWNS.includes(third) ? 'Siege: ' + words(third) : 'Siege'];
    if (top === 'creature') return ['Creatures', 'In battle'];
    if (ui && sub.startsWith('creature_')) return ['Creatures', sub === 'creature_big' ? 'Portraits, big' : sub === 'creature_small' ? 'Portraits, small' : 'Other'];
    if (top === 'hero') return ['Heroes', 'Portraits'];
    if (top === 'spell') return ['Spells & effects', 'Spells'];
    if (ui && sub === 'effect') return ['Spells & effects', 'Effects'];
    if (top === 'town') return ['Towns', TOWNS.includes(sub) ? words(sub) : 'All Towns'];
    if (top === 'artifact') return ['Artifacts', 'Artifacts'];
    if (top === 'skill') return ['Skills', 'Skills'];
    if (ui && /^(ground|road|river)/.test(sub)) return ['Terrain', {road: 'Roads', river: 'Rivers'}[sub] || 'Ground'];
    if (item.kind === 'music') return ['Music', 'In H3 Survivors'];
    if (item.kind === 'sound') return ['Sounds', sub === 'creature' ? 'Creatures' : third ? words(sub) : 'Moments and buttons'];
    if (item.kind === 'font') return ['Fonts & texts', 'Fonts'];
    if (item.kind === 'text') return ['Fonts & texts', 'Texts'];
  }
  if (type === 'map object') return ['Map objects', item.status === 'not imported' ? mapGroup(item.object || '') : 'Other'];
  if (type === 'creature') return ['Creatures', item.status === 'not imported' ? 'In battle' : 'Other'];
  if (type === 'map hero') return ['Heroes', 'On the map'];
  if (type === 'battle hero') return ['Heroes', 'In battle'];
  if (type === 'spell') return ['Spells & effects', item.status === 'not imported' ? 'Not imported' : 'Effects'];
  if (type === 'terrain') return ['Terrain', item.status === 'not imported' ? 'Not imported' : 'Ground'];
  if (item.status !== 'not imported') {
    if (top !== 'ui') return ['Other files', 'Other files'];
    return ['Interface', third ? words(sub.replace(/_small$/, '')) : 'Single pictures'];
  }
  const name = id.toLowerCase();
  if (item.kind === 'music') return ['Music', 'Not imported'];
  if (item.kind === 'video') return ['Videos', words(item.ext || 'video')];
  if (item.kind === 'sound') return ['Sounds', VOICES.test(name) ? 'Campaign voices' : name.startsWith('loop') ? 'Ambient, not imported' : 'Other, not imported'];
  if (item.kind === 'font') return ['Fonts & texts', 'Fonts'];
  if (item.kind === 'text') return ['Fonts & texts', 'Texts'];
  // A mod's file goes by the mod, whatever its name starts with.
  if (item.origin && item.origin !== 'HoMM3' && item.kind !== 'other') return ['Interface', item.origin === 'Other' ? 'Other, not imported' : item.origin];
  const file = FILES.find(([pattern]) => pattern.test(name));
  if (file) return file.slice(1);
  if (item.kind === 'other') return ['Other files', words(item.ext || 'other')];
  return ['Interface', INTERFACE.find(([pattern]) => pattern.test(name))?.[1] || 'Other, not imported'];
}
if (typeof module !== 'undefined') module.exports = {CATS, placeOf};
