// Which spells a list shows and in what order: by school and level, for the
// Spells tab (spells_page.html) and the Assets tab's spell lists (assets_page.html).
//   const bar = SpellList.bar(node, changed)   puts the choices into node
//   bar.pick(spells)  the spells to show, in order; each needs school, level and name
const SpellList = (() => {
  // Each order's own key first, then the rest, so every order is a full one.
  const SCHOOLS = ['air', 'fire', 'earth', 'water', 'all'];
  const SCHOOL_NAMES = {air: 'Air', fire: 'Fire', earth: 'Earth', water: 'Water', all: 'Every school'};
  const LEVELS = [1, 2, 3, 4, 5];
  const by = {
    school: (a, b) => SCHOOLS.indexOf(a.school) - SCHOOLS.indexOf(b.school),
    level: (a, b) => a.level - b.level,
    name: (a, b) => a.name.localeCompare(b.name),
  };
  const ORDERS = {'': ['As in the file', []], name: ['Name', ['name']], school: ['School, then level', ['school', 'level', 'name']],
    level: ['Level, then school', ['level', 'school', 'name']]};
  const select = (title, options, changed) => {
    const node = document.createElement('select');
    node.append(...options.map(([value, text]) => new Option(text, value)));
    node.onchange = changed;
    const label = document.createElement('label');
    label.append(title + ' ', node);
    return {node, label};
  };
  const bar = (box, changed) => {
    const school = select('School', [['', 'all'], ...SCHOOLS.map(s => [s, SCHOOL_NAMES[s]])], changed);
    const level = select('Level', [['', 'all'], ...LEVELS.map(n => [n, n])], changed);
    const sort = select('Sort', Object.entries(ORDERS).map(([id, [name]]) => [id, name]), changed);
    box.replaceChildren(school.label, ' ', level.label, ' ', sort.label);
    return {pick: spells => spells
      .filter(s => (!school.node.value || s.school === school.node.value) && (!level.node.value || s.level === Number(level.node.value)))
      .sort((a, b) => { for (const key of ORDERS[sort.node.value][1]) { const d = by[key](a, b); if (d) return d; } return 0; })};
  };
  return {bar};
})();
