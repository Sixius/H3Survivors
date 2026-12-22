// A drop-down's choices as a row of buttons, all in sight: for a few short ones.
//   Choice.buttons(select)  puts the row in the select's place (or, for one not on the page
//                           yet, returns the row to put there)
// The select stays, hidden, and keeps the value: code reads and sets select.value, fills its
// options and hears its change as before. An option's title becomes its button's.
const Choice = (() => {
  const VALUE = Object.getOwnPropertyDescriptor(HTMLSelectElement.prototype, 'value');
  const buttons = select => {
    const row = document.createElement('span');
    row.className = 'button-row';
    row.setAttribute('role', 'group');
    if (select.title) row.title = select.title;
    if (select.parentNode) select.replaceWith(row);
    const mark = () => {
      for (const b of row.querySelectorAll('button')) {
        b.classList.toggle('on', b.value === select.value);
        b.setAttribute('aria-pressed', b.value === select.value);
      }
    };
    const fill = () => {
      row.replaceChildren(select, ...[...select.options].map(option => {
        const b = document.createElement('button');
        Object.assign(b, {type: 'button', value: option.value, textContent: option.textContent, title: option.title});
        b.onclick = () => {
          if (select.value === option.value) return;
          select.value = option.value;
          for (const event of ['input', 'change']) select.dispatchEvent(new Event(event, {bubbles: true}));
        };
        return b;
      }));
      mark();
    };
    // Set by code, the value moves the mark too.
    Object.defineProperty(select, 'value', {configurable: true, get() { return VALUE.get.call(this); },
      set(value) { VALUE.set.call(this, value); mark(); }});
    select.hidden = true;
    new MutationObserver(fill).observe(select, {childList: true});
    fill();
    return row;
  };
  return {buttons};
})();
