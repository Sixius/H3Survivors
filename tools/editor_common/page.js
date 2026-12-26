// Save, Revert, the unsaved mark and undo, shared by the editing pages. A page
// has #save, #revert, #state and #notes, and calls Page.init({tool, load, body}):
// load(saved) (re)reads its data (saved: after a Save), body() is what Save sends. Undo (panels.js) keeps
// the page's global D by default and shows an earlier step by running load()
// with that step in place of the file's data (Page.restoring is true then: a
// page keeps its "as saved" copy). A page whose data isn't D passes snap() and
// put(data) as well, and stamps() when its snap leaves the files' stamps out.
// The windows' words as rewritten in the Window texts tab (data/ui_texts.json),
// so a preview says what the game says. T(text) is UIText.t; fmt(pattern, ...)
// fills %s and %d as GDScript's % does. Previews write the code's own words
// through T() (test/test_editors.py checks that the game has each of them).
const UI_TEXTS = {};
const T = text => UI_TEXTS[text] ?? text;
const fmt = (pattern, ...args) => {
  let i = 0;
  return pattern.replace(/%(?:[-+0 ]?\d*(?:\.\d+)?)([sdf%])/g, (m, kind) =>
    kind === '%' ? '%' : kind === 'd' ? String(Math.trunc(Number(args[i++]))) : String(args[i++]));
};
const loadTexts = async () => {
  try { Object.assign(UI_TEXTS, await (await fetch('../common/ui_texts.json')).json()); } catch (e) { /* none */ }
};

const Page = (() => {
  let opts = null, unsaved = false;
  const api = {restoring: false};
  const $ = id => document.getElementById(id);
  function mark(on, text) {
    unsaved = on;
    $('state').textContent = text ?? (on ? 'Unsaved changes' : '');
    $('state').classList.toggle('dirty', on);
    // Nothing to save or drop until something changes.
    $('save').disabled = !on;
    $('revert').disabled = !on;
    // Tells the tabs (tools/main_editor.py) which page has unsaved changes.
    if (parent !== window) parent.postMessage({tool: opts.tool, dirty: on}, '*');
    Undo.touch();
  }
  // Reads the file again, as the newest step of the history.
  async function reload(saved = false, ownSave = saved) {
    await opts.load(saved);
    Undo.loaded(ownSave);
  }
  // The default undo: the page's D, shown again through its own load().
  async function put(value) {
    const real = window.fetch;
    window.fetch = (url, ...rest) => url === 'data' ? Promise.resolve(new Response(JSON.stringify(value))) : real(url, ...rest);
    api.restoring = true;
    try { await opts.load(); } finally { window.fetch = real; api.restoring = false; }
  }
  // Tells the tabs page how a save went, for the line beside its Save button.
  function said(ok, errors) {
    if (parent !== window) parent.postMessage({tool: opts.tool, saved: {ok, errors}}, '*');
  }
  function notes(lines, ok) {
    $('notes').replaceChildren(...lines.map(text => Object.assign(document.createElement('div'), {textContent: text, className: ok ? 'ok' : ''})));
  }
  // Nothing can be typed or undone meanwhile: the page then shows the file as saved,
  // and what came in between would be lost.
  async function save() {
    if (document.body.inert) return;
    // Boxes that take their value when left (onchange) take it now: Ctrl+S
    // doesn't leave them.
    const at = document.activeElement;
    if (at && at !== document.body && at.blur) at.blur();
    const focusBack = () => { if (at && at !== document.body && at.isConnected) at.focus({preventScroll: true}); };
    if (!unsaved) { focusBack(); return; }
    const outdated = Undo.outdated();
    if (outdated) { focusBack(); notes([outdated]); mark(true, outdated); said(false, [outdated]); return; }
    // A box marked bad holds what the file wouldn't get.
    const bad = document.querySelectorAll('.f-bad')[0];
    if (bad) {
      const why = 'Not saved: "' + bad.value + '" in the marked box is not a number that fits there.';
      notes([why]); mark(true, why); said(false, [why]); bad.focus(); return;
    }
    document.body.inert = true;
    try { await send(); } finally {
      document.body.inert = false;
      focusBack();
    }
  }
  async function send() {
    $('save').disabled = true;
    $('state').textContent = 'Saving...';
    let answer;
    try {
      answer = await (await fetch('save', {method: 'POST', headers: {'Content-Type': 'application/json', 'X-Tool': opts.tool},
        body: JSON.stringify({...opts.body(), based: Undo.stamps()})})).json();
    } catch (e) {
      answer = {errors: ['The editor server did not answer: is tools/main_editor.py still running?']};
    }
    if (answer.errors.length) {
      notes(answer.errors); mark(true, 'Not saved: ' + answer.errors.length + ' problem(s), listed on the page'); said(false, answer.errors);
      return;
    }
    notes(['Saved. Run tools\\check.ps1 before committing.'], true);
    await reload(true, !answer.moved);
    mark(false, 'Saved');
    said(true, []);
  }
  return Object.assign(api, {
    init(options) {
      opts = options;
      $('save').onclick = save;
      $('revert').onclick = async () => { if (!unsaved || confirm('Drop the unsaved changes? (Undo brings them back.)')) { notes([]); await reload(); } };
      addEventListener('keydown', e => { if ((e.ctrlKey || e.metaKey) && e.key === 's') { e.preventDefault(); save(); } });
      addEventListener('beforeunload', e => { if (unsaved) e.preventDefault(); });
      Undo.attach({
        snap: opts.snap || (() => (typeof D === 'undefined' ? null : D)),
        put: opts.put || put,
        stamps: opts.stamps,
        mark: dirty => mark(dirty),
        describe: opts.describe,
      });
      loadTexts().then(() => reload());
    },
    dirty: () => mark(true),
    clean: () => mark(false),
    notes,
  });
})();
