// AbilityText.fill (scripts/ability_text.gd) for the pages: an ability's text
// with its own numbers put in.
const AbilityText = (() => {
  const TARGETS = {
    "hero": "the Hero",
    "creatures": "the Hero's creatures nearby",
    "both": "the Hero and their creatures nearby",
  };
  const number = value => { const text = value.toFixed(2).replace(/0+$/, '').replace(/\.$/, ''); return text === '-0' ? '0' : text; };
  const seconds = value => number(value) + (Math.abs(value - 1) < 1e-5 ? ' second' : ' seconds');
  function value(key, data, round) {
    if (key === 'round') return seconds(round);
    if (key === 'seconds') return seconds((data.rounds ?? 0) * round);
    if (key === 'every') return seconds((data.every_rounds ?? 0) * round);
    if (key === 'target') return TARGETS[data.lands_on ?? 'hero'] ?? '';
    const form = ['+%', '-%', '%'].find(end => key.endsWith(end)) ?? '';
    const found = key.slice(0, key.length - form.length).split('.')
      .reduce((at, part) => (at && typeof at === 'object' ? at[part] : undefined), data);
    if (typeof found !== 'number') return '{' + key + '}';
    return number(form === '%' ? found * 100 : form === '+%' ? (found - 1) * 100 : form === '-%' ? (1 - found) * 100 : found) + (form ? '%' : '');
  }
  return {
    fill: (template, data, round) => (template || '').replace(/\{([^}]*)\}/g, (_, key) => value(key, data, round)),
    // The placeholders of a template that nothing in data fills.
    missing: (template, data, round) => [...(template || '').matchAll(/\{([^}]*)\}/g)].map(m => m[1]).filter(key => value(key, data, round) === '{' + key + '}'),
  };
})();
