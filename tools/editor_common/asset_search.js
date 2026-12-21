// The Assets tab's search box (assets_page.html): its words as tests of an entry, every one of
// which must hold. No page needed, so test/test_editors.py can run it.
//   boat          the id, folder, install file, DEF type, HoMM3's name... holds it
//   -boat         it doesn't; also before any of the ones below
//   kind:sound    status:unused    in:town/castle (a folder)    from:avxboat (an install file)
//   w>200  h<=64  frames>1  bytes>1000000  seconds>30
// A word still being typed (kind:, w>) asks for nothing yet.
const SEARCH_KEYS = {
  kind: (item, value) => item.kind.startsWith(value),
  // status:not is Not imported, status:seen Seen in play.
  status: (item, value) => item.status.replace(' ', '').startsWith(value.replace(/[_-]/g, '')) || (item.status === 'played' && value === 'seen'),
  in: (item, value) => ('/' + item.folder.toLowerCase()).includes('/' + value),
  from: (item, value) => [...item.from, ...(item.status === 'not imported' ? [item.id] : [])].some(name => name.toLowerCase().includes(value)),
};
const SEARCH_SIZES = {'>': (a, b) => a > b, '<': (a, b) => a < b, '>=': (a, b) => a >= b, '<=': (a, b) => a <= b, '=': (a, b) => a === b};
function searchTests(text) {
  return text.toLowerCase().split(/\s+/).map(whole => {
    const not = whole.startsWith('-'), word = not ? whole.slice(1) : whole;
    if (!word) return null;
    const key = word.match(/^(kind|status|in|from):(.*)$/), size = word.match(/^(w|h|frames|bytes|seconds)([<>]=?|=)(\d*\.?\d*)$/);
    let test = item => item.text.includes(word);
    if (key) {
      if (!key[2]) return null;
      test = item => SEARCH_KEYS[key[1]](item, key[2]);
    } else if (size) {
      if (!size[3]) return null;
      test = item => item[size[1]] !== undefined && SEARCH_SIZES[size[2]](item[size[1]], Number(size[3]));
    }
    return not ? item => !test(item) : test;
  }).filter(Boolean);
}
if (typeof module !== 'undefined') module.exports = {searchTests};
