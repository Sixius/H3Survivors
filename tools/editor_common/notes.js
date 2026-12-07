// Change notes (tools/change_notes.py, docs/CHANGE-NOTES.md): a box per
// entry, saved with the tab's Save. A page keeps the notes it was sent as live
// ({kind: {id: note}}, changed by the boxes) and a copy as loaded; Save sends
// Notes.changes(live, loaded), only the notes changed, each with the text it
// started from.
const Notes = (() => {
  const el = (tag, props = {}, ...kids) => { const n = document.createElement(tag); Object.assign(n, props); n.append(...kids); return n; };
  const text = (notes, kind, id) => ((notes || {})[kind] || {})[id] || '';
  return {
    // {kind: {id: [as loaded, now]}} for the notes that differ.
    changes(live, loaded) {
      const out = {};
      for (const kind of new Set([...Object.keys(live || {}), ...Object.keys(loaded || {})])) {
        for (const id of new Set([...Object.keys((live || {})[kind] || {}), ...Object.keys((loaded || {})[kind] || {})])) {
          const was = text(loaded, kind, id), now = text(live, kind, id);
          if (was.trim() !== now.trim()) (out[kind] ||= {})[id] = [was, now];
        }
      }
      return out;
    },
    dirty(live, loaded) { return Object.keys(this.changes(live, loaded)).length > 0; },
    // The box for one entry's note. changed() runs after each keystroke.
    box({live, loaded, kind, id, label, help, changed}) {
      const area = el('textarea', {value: text(live, kind, id), placeholder: 'What should change'});
      const fit = () => { area.style.height = 'auto'; area.style.height = Math.max(54, area.scrollHeight + 2) + 'px'; };
      const mark = () => area.classList.toggle('changed-field', area.value.trim() !== text(loaded, kind, id).trim());
      area.oninput = () => {
        ((live[kind] ||= {}))[id] = area.value;
        if (!area.value.trim()) delete live[kind][id];
        mark(); fit(); changed();
      };
      mark(); requestAnimationFrame(fit);
      return el('div', {className: 'claude-notes'},
        el('label', {className: 'f'}, label || 'Change notes',
          el('small', {textContent: '  ' + (help || 'saved to docs/CHANGE-NOTES.md with Save')})), area);
    },
  };
})();
