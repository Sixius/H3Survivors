// A form for any part of a data file, built from the file's JSON schema
// (tools/page_server.py). Lists and objects are changed in place; Form.changed()
// is called after every change. A null in the file shows as null and can't be
// edited here, so it stays null.
const Form = (() => {
  let root = {};
  // hint(key, value): a few words shown after a number, such as the game's own value.
  // showHelp: each field's schema description written under it, not only on hover.
  const api = {changed: () => {}, art: id => 'art/' + id + '.png', hint: () => '', showHelp: false};
  const LONG = ['text', 'description', 'note'];
  const PICTURE = ['icon', 'art', 'picture', 'portrait'];
  const el = (tag, props = {}, ...kids) => { const n = document.createElement(tag); Object.assign(n, props); n.append(...kids); return n; };

  function resolve(s) {
    for (let i = 0; s && s.$ref && i < 20; i++) s = s.$ref.replace(/^#\//, '').split('/').reduce((o, k) => o[k], root);
    return s || {};
  }
  function kind(s, v) {
    s = resolve(s);
    if (s.enum) return 'enum';
    let t = Array.isArray(s.type) ? s.type.find(x => x !== 'null') : s.type;
    if (v === null) return 'null';
    if (t) return t;
    if (Array.isArray(v)) return 'array';
    if (typeof v === 'boolean') return 'boolean';
    if (typeof v === 'number') return Number.isInteger(v) ? 'integer' : 'number';
    if (v && typeof v === 'object') return 'object';
    return 'string';
  }
  function blank(s) {
    s = resolve(s);
    if (s.enum) return s.enum[0];
    switch (kind(s)) {
      case 'object': { const o = {}; for (const k of s.required || []) o[k] = blank((s.properties || {})[k] || {}); return o; }
      case 'array': return [];
      case 'integer': case 'number': return s.minimum ?? 0;
      case 'boolean': return false;
      default: return '';
    }
  }
  const scalar = t => ['string', 'integer', 'number', 'enum', 'boolean'].includes(t);
  const tip = s => resolve(s).description || '';

  // One field: the editor for value; set(v) puts a new scalar in its place.
  function field(s, value, set, key = '') {
    s = resolve(s);
    const t = kind(s, value);
    if (t === 'null') return el('span', {className: 'f-null', textContent: 'null', title: 'Left null on purpose: not editable here'});
    if (t === 'object') return object(s, value);
    if (t === 'array') return array(s, value, key);
    if (t === 'boolean') {
      const box = el('input', {type: 'checkbox', checked: !!value});
      box.onchange = () => { set(box.checked); api.changed(); };
      return box;
    }
    if (t === 'enum') {
      const pick = el('select');
      for (const option of s.enum) pick.append(el('option', {value: JSON.stringify(option), textContent: String(option)}));
      pick.value = JSON.stringify(value);
      pick.onchange = () => { set(JSON.parse(pick.value)); api.changed(); };
      return pick;
    }
    if (t === 'integer' || t === 'number') {
      const box = el('input', {type: 'number', value: value ?? '', step: t === 'integer' ? 1 : 'any'});
      if (s.minimum !== undefined) box.min = s.minimum;
      if (s.maximum !== undefined) box.max = s.maximum;
      box.oninput = () => {
        const n = Number(box.value);
        const ok = box.value !== '' && Number.isFinite(n) && (t !== 'integer' || Number.isInteger(n));
        box.classList.toggle('f-bad', !ok);
        if (ok) { set(n); api.changed(); }
        if (note) note.textContent = api.hint(key, n);
      };
      const note = api.hint(key, value) ? el('span', {className: 'f-hint', textContent: api.hint(key, value)}) : null;
      return note ? el('span', {style: 'display:contents'}, box, note) : box;
    }
    const long = LONG.includes(key) || String(value).length > 60;
    const box = el(long ? 'textarea' : 'input', {value: value ?? ''});
    if (!long) box.type = 'text';
    const wrap = [box];
    if (PICTURE.includes(key)) {
      const img = el('img', {className: 'preview', src: api.art(value), title: value});
      img.onerror = () => { img.style.visibility = 'hidden'; };
      img.onload = () => { img.style.visibility = ''; };
      wrap.unshift(img);
      box.addEventListener('change', () => { img.src = api.art(box.value); });
    }
    box.oninput = () => { set(box.value); api.changed(); };
    if (wrap.length === 1) return box;
    const span = el('span', {style: 'display:contents'}, ...wrap);
    return span;
  }

  function object(s, obj) {
    const node = el('div', {className: 'f-obj'});
    const props = s.properties || {};
    const extra = s.additionalProperties;
    const required = s.required || [];
    function render() {
      node.replaceChildren();
      for (const key of Object.keys(obj)) {
        const sub = props[key] || (typeof extra === 'object' ? extra : {});
        const label = el('div', {className: 'f-key', textContent: key});
        if (tip(sub)) label.title = tip(sub);
        if (!required.includes(key)) {
          const x = el('button', {className: 'x', textContent: '✕', title: 'Remove ' + key});
          x.onclick = () => { delete obj[key]; api.changed(); render(); };
          label.append(x);
        }
        const value = el('div', {className: 'f-val'});
        value.append(field(sub, obj[key], v => { obj[key] = v; }, key));
        if (api.showHelp && tip(sub)) value.append(el('div', {className: 'f-help', textContent: tip(sub)}));
        node.append(label, value);
      }
      const missing = Object.keys(props).filter(k => !(k in obj));
      if (missing.length || (typeof extra === 'object' && !Object.keys(props).length)) {
        const add = el('div', {className: 'f-add'});
        if (missing.length) {
          const pick = el('select', {}, el('option', {textContent: '+ add a field', value: ''}),
            ...missing.map(k => el('option', {textContent: k, value: k, title: tip(props[k])})));
          pick.onchange = () => { if (pick.value) { obj[pick.value] = blank(props[pick.value]); api.changed(); render(); } };
          add.append(pick);
        } else {
          const name = el('input', {placeholder: 'new key', size: 10});
          const go = el('button', {className: 'small', textContent: '+ add'});
          go.onclick = () => { const k = name.value.trim(); if (k && !(k in obj)) { obj[k] = blank(extra); api.changed(); render(); } };
          add.append(name, go);
        }
        node.append(add);
      }
    }
    render();
    return node;
  }

  // What an object in a list is called in its closed header.
  function summary(item, i) {
    if (!item || typeof item !== 'object' || Array.isArray(item)) return [el('b', {textContent: '#' + (i + 1)})];
    const head = item.name ?? item.id ?? item.stat ?? item.kind ?? '#' + (i + 1);
    const rest = item.name !== undefined && item.id !== undefined ? item.id : '';
    return [el('b', {textContent: String(head)}), el('i', {textContent: rest})];
  }

  // A list of texts: a box for each, with one to take it out and one to add.
  function textList(arr) {
    const node = el('div', {className: 'f-list f-texts'});
    function render() {
      node.replaceChildren(...arr.map((value, i) => {
        const box = el('textarea', {value});
        box.oninput = () => { arr[i] = box.value; api.changed(); };
        const x = el('button', {className: 'small', textContent: '✕', title: 'Delete text ' + (i + 1)});
        x.onclick = () => { if (confirm('Delete text ' + (i + 1) + '?')) { arr.splice(i, 1); api.changed(); render(); } };
        return el('div', {className: 'f-text'}, box, x);
      }));
      const add = el('button', {className: 'small', textContent: '+ add', style: 'align-self:flex-start'});
      add.onclick = () => { arr.push(''); api.changed(); render(); };
      node.append(add);
    }
    render();
    return node;
  }

  function array(s, arr, key) {
    const item = resolve(s.items || {});
    const t = kind(item, arr.find(v => v !== undefined));
    // Texts with commas or line breaks of their own: a box each.
    if (t === 'string' && (key === 'level_descriptions' || arr.some(v => /[,\n]/.test(v)))) return textList(arr);
    if (scalar(t)) {
      // A list of plain values is one line: "a, b, c". A mixed one with no kind
      // of its own ([5, "several"]) keeps each place's kind.
      const number = t === 'integer' || t === 'number';
      const kinds = item.type || !arr.length ? [number ? 'number' : 'string'] : arr.map(v => typeof v);
      const box = el('input', {type: 'text', value: arr.join(', '), title: (item.enum ? 'One of: ' + item.enum.join(', ') : '') + ' (separated by commas)'});
      box.oninput = () => {
        const parts = box.value.split(',').map(p => p.trim()).filter(p => p !== '');
        const values = parts.map((p, i) => (kinds[i] ?? kinds[0]) === 'number' ? Number(p) : p);
        const ok = values.every(v => typeof v !== 'number' || Number.isFinite(v));
        box.classList.toggle('f-bad', !ok);
        if (ok) { arr.splice(0, arr.length, ...values); api.changed(); }
      };
      return box;
    }
    const node = el('div', {className: 'f-list'});
    const open = new Set();
    function render() {
      node.replaceChildren();
      arr.forEach((value, i) => {
        const box = el('div', {className: 'f-item' + (open.has(value) ? '' : ' shut')});
        const sum = el('span', {className: 'sum'}, ...summary(value, i));
        const button = (text, title, act, off) => {
          const b = el('button', {className: 'small', textContent: text, title, disabled: !!off});
          b.onclick = e => { e.stopPropagation(); act(); api.changed(); render(); };
          return b;
        };
        const head = el('div', {className: 'f-head'}, sum,
          button('▲', 'Move up', () => arr.splice(i - 1, 0, ...arr.splice(i, 1)), i === 0),
          button('▼', 'Move down', () => arr.splice(i + 1, 0, ...arr.splice(i, 1)), i === arr.length - 1),
          button('⧉', 'Duplicate', () => { const copy = JSON.parse(JSON.stringify(value)); arr.splice(i + 1, 0, copy); open.add(copy); }),
          button('✕', 'Delete', () => { if (confirm('Delete ' + sum.textContent + '?')) arr.splice(i, 1); }));
        head.onclick = () => { open.has(value) ? open.delete(value) : open.add(value); box.classList.toggle('shut'); };
        const body = el('div', {className: 'f-body'});
        body.append(field(item, value, v => { arr[i] = v; }, key));
        box.append(head, body);
        node.append(box);
      });
      const add = el('button', {className: 'small', textContent: '+ add', style: 'align-self:flex-start'});
      add.onclick = () => { const v = blank(item); arr.push(v); open.add(v); api.changed(); render(); };
      node.append(add);
    }
    render();
    return node;
  }

  api.build = (rootSchema, schema, value, set = () => {}, key = '') => { root = rootSchema; return field(schema, value, set, key); };
  api.resolve = s => resolve(s);
  api.blank = s => blank(s);
  return api;
})();
