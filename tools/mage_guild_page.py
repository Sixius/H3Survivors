"""A local page for editing the Mage Guild's research (data/mage_guild.json).

    python tools/mage_guild_page.py            # serves the page and opens it
    python tools/mage_guild_page.py --no-open
    python tools/main_editor.py mage_guild    # the same, among the other editors' tabs

The page shows the guild's window with every research's scroll where the game
puts it. Drag a scroll to give it a spot of its own; pick one to change its
name, text, picture, tier, what it needs first and what it gives; change a
tier's cost; add and delete researches; change the window's own words (texts:
the line under each research, the rolled scroll's name, Mana's and the lists'
words). Save writes data/mage_guild.json
(`_meta` is kept as it is), unless the file has changed since the page loaded
it. Run tools\\check.ps1 afterwards.

It serves on this computer only (127.0.0.1) and reads the art straight from
assets/imported/, so nothing of the game's is copied. The tiers' places and the
fixed things on the shelves are read from ui/mage_guild_window.gd.
"""
import argparse
import hashlib
import json
import re
import sys

from page_server import ART, REPO, Tool, serve

DATA = REPO / "data" / "mage_guild.json"
SCHEMA = REPO / "data" / "schemas" / "mage_guild.schema.json"
WINDOW = REPO / "ui" / "mage_guild_window.gd"
LAYOUTS = REPO / "data" / "window_layouts.json"
PORT = 8137
# The folders whose pictures the icon picker offers.
ICON_FOLDERS = ["spell", "skill", "artifact", "ui/primary"]
# A research's fields that aren't what it gives, in the file's order; `text`
# goes last, on a line of its own.
HEAD = ["id", "icon", "name", "tier", "requires"]
TAIL = ["spot", "text"]
# Words that aren't something it gives and aren't changed here: kept where they stand.
KEPT = ["unlock"]
ID = re.compile(r"^[a-z0-9_]+$")
VECTOR = re.compile(r"Vector2\((\d+), (\d+)\)")


def vectors(text: str) -> list:
    """Every Vector2(x, y) in a script's text, as [x, y]."""
    return [[int(x), int(y)] for x, y in VECTOR.findall(text)]


def window_layout() -> dict:
    """The tiers' places and the fixed things, from the window's constants."""
    code = WINDOW.read_text(encoding="utf-8")
    slots = {}
    block = re.search(r"^const SLOTS := \{\n(.*?)^\}", code, re.S | re.M)
    for tier, row in re.findall(r"^\t(\d+): \[(.*)\]", block.group(1) if block else "", re.M):
        slots[tier] = vectors(row)
    below = re.search(r"^const TIER_3_BELOW.*$", code, re.M)
    mana = json.loads(LAYOUTS.read_text(encoding="utf-8"))["windows"]["mage_guild"]["places"].get("mana_spot")
    mana_art = re.search(r'^const MANA_ART := "([^"]+)"', code, re.M)
    upgrades = re.search(r"^const UPGRADE_SPOTS := \{(.*?)\}", code, re.S | re.M)
    growth_art = re.search(r'^const GROWTH_ART := "([^"]+)"', code, re.M)
    if not (slots and below and mana and mana_art and upgrades and growth_art):
        raise ValueError("ui/mage_guild_window.gd or data/window_layouts.json no longer has the places this tool reads")
    ghosts = [{"name": "Spell Points", "art": mana_art.group(1), "at": [mana["x"], mana["y"]]}]
    for _id, name, art, x, y in re.findall(r'^\t\["(\w+)", "(\w+)", "([^"]+)",.*Vector2\((\d+), (\d+)\)\],', code, re.M):
        ghosts.append({"name": name, "art": art, "at": [int(x), int(y)]})
    for skill, x, y in re.findall(r'"(\w+)": Vector2\((\d+), (\d+)\)', upgrades.group(1)):
        # Growth wears the Town's own picture: the page adds the Town picked.
        art = growth_art.group(1) if skill == "growth" else "ui/primary/" + skill
        ghosts.append({"name": "Ultimate", "art": art, "at": [int(x), int(y)]})
    return {"slots": slots, "tier3": vectors(below.group(0)), "ghosts": ghosts}


def effects() -> dict:
    """What a research can give, from the schema: {field: its schema}."""
    props = json.loads(SCHEMA.read_text(encoding="utf-8"))["properties"]["researches"]["items"]["properties"]
    return {key: value for key, value in props.items() if key not in HEAD + TAIL + KEPT}


def state() -> dict:
    """The page's data: the tiers, the researches, the window's words, the icons and the
    window's layout."""
    data = json.loads(DATA.read_text(encoding="utf-8"))
    icons = []
    for folder in ICON_FOLDERS:
        icons += sorted(f"{folder}/{p.stem}" for p in (ART / folder).glob("*.png"))
    towns = sorted(p.parent.name for p in (ART / "town").glob("*/guild_view.png"))
    # The window's own words, with what the schema says of each.
    rules = json.loads(SCHEMA.read_text(encoding="utf-8"))["properties"]["texts"]["properties"]
    texts = {key: {"value": data.get("texts", {}).get(key, ""), "about": rule.get("description", "")} for key, rule in rules.items()}
    return {"tiers": data["tiers"], "researches": data["researches"], "texts": texts, "icons": icons, "towns": towns,
            "effects": list(effects()), "stamp": stamp(), **window_layout()}


def stamp() -> str:
    """Tells one state of the file from another: the page sends back the one it
    loaded, so a save can't undo a change made to the file meanwhile."""
    return hashlib.sha256(DATA.read_bytes()).hexdigest()


def check(tiers: list, researches: list) -> tuple:
    """Returns (errors, the researches with their fields in the file's order)."""
    errors = []
    old_tiers = sorted(t["tier"] for t in json.loads(DATA.read_text(encoding="utf-8"))["tiers"])
    if sorted(t.get("tier") for t in tiers) != old_tiers:
        errors.append("The tiers themselves can't be added or removed here.")
    for tier in tiers:
        for resource, amount in tier.get("cost", {}).items():
            if not isinstance(amount, int) or amount < 0:
                errors.append(f"Tier {tier.get('tier')}: the cost in {resource} must be a whole number, 0 or more.")
    gives = effects()
    ids = [r.get("id") for r in researches]
    clean = []
    for entry in researches:
        rid = entry.get("id")
        where = f"{entry.get('name') or rid}: "
        if not isinstance(rid, str) or not ID.match(rid):
            errors.append(where + "the id may only have small letters, digits and _.")
        elif ids.count(rid) > 1:
            errors.append(where + f"the id {rid} is used more than once.")
        for field in ("name", "text"):
            if not isinstance(entry.get(field), str) or not entry[field].strip():
                errors.append(where + f"the {field} is empty.")
        icon = entry.get("icon")
        if not isinstance(icon, str) or ".." in icon or not (ART / (icon + ".png")).is_file():
            errors.append(where + f"there is no picture {icon}.")
        if entry.get("tier") not in old_tiers:
            errors.append(where + f"there is no tier {entry.get('tier')}.")
        if "requires" in entry and (entry["requires"] == rid or entry["requires"] not in ids):
            errors.append(where + f"it needs {entry['requires']} first, which isn't a research (or is itself).")
        if "spot" in entry:
            spot = entry["spot"]
            if not (isinstance(spot, list) and len(spot) == 2 and all(isinstance(v, (int, float)) for v in spot)):
                errors.append(where + "the spot must be two numbers.")
            else:
                entry["spot"] = [round(v) for v in spot]
        for key, value in entry.items():
            if key in HEAD + TAIL:
                continue
            if key in KEPT:
                if not isinstance(value, str):
                    errors.append(where + f"{key} must be a word.")
                continue
            rule = gives.get(key)
            if rule is None:
                errors.append(where + f"{key} isn't something a research can give.")
            elif isinstance(value, bool) or not isinstance(value, (int, float)) \
                    or (rule["type"] == "integer" and not isinstance(value, int)) \
                    or value < rule.get("minimum", value) or value > rule.get("maximum", value):
                errors.append(where + f"{key} can't be {value}.")
        order = [k for k in HEAD if k in entry] + [k for k in entry if k not in HEAD + TAIL] + [k for k in TAIL if k in entry]
        clean.append({key: entry[key] for key in order})
    return errors, clean


def check_texts(texts: dict) -> list:
    """The window's own words: every one there, none empty, %s kept where it was."""
    rules = json.loads(SCHEMA.read_text(encoding="utf-8"))["properties"]["texts"]["properties"]
    errors = []
    for key, rule in rules.items():
        value = texts.get(key)
        if not isinstance(value, str) or not value.strip():
            errors.append(f"The window text {key} is empty.")
        elif "pattern" in rule and not re.search(rule["pattern"], value):
            errors.append(f"The window text {key} must keep one %s (where the name or amount goes).")
        elif "pattern" not in rule and "%" in value:
            errors.append(f"The window text {key} can't have a % in it.")
    for key in texts:
        if key not in rules:
            errors.append(f"There is no window text {key}.")
    return errors


def dump(value) -> str:
    """A value as one line of JSON."""
    return json.dumps(value, ensure_ascii=False)


def file_text(meta: dict, tiers: list, texts: dict, researches: list) -> str:
    """The file as it is kept: a tier a line, a window text a line, a research on two."""
    lines = ["{", '  "_meta": {']
    lines += [f"    {dump(key)}: {dump(value)}," for key, value in meta.items()]
    lines[-1] = lines[-1][:-1]
    lines += ["  },", '  "tiers": [']
    lines += [f"    {dump(tier)}," for tier in tiers]
    lines[-1] = lines[-1][:-1]
    lines += ["  ],", '  "texts": {']
    lines += [f"    {dump(key)}: {dump(value)}," for key, value in texts.items()]
    lines[-1] = lines[-1][:-1]
    lines += ["  },", '  "researches": [']
    for entry in researches:
        head = {key: value for key, value in entry.items() if key != "text"}
        lines.append(f"    {dump(head)[:-1]},")
        lines.append(f'      "text": {dump(entry["text"])}}},')
    lines[-1] = lines[-1][:-1]
    lines += ["  ]", "}", ""]
    return "\n".join(lines)


def save(body: dict) -> list:
    """Checks the page's tiers, researches and words and writes mage_guild.json in its own
    layout, if it is as the page loaded it."""
    if body.get("stamp") != stamp():
        return ["data/mage_guild.json has changed since this page loaded it, so nothing was saved. "
                "Press Revert to load the file as it is now (the changes made here are lost)."]
    errors, researches = check(body.get("tiers", []), body.get("researches", []))
    texts = body.get("texts", {})
    errors += check_texts(texts)
    if errors:
        return errors
    raw = DATA.read_bytes()
    meta = json.loads(raw.decode("utf-8")).get("_meta", {})
    text = file_text(meta, body["tiers"], texts, researches)
    if b"\r\n" in raw:
        text = text.replace("\n", "\r\n")
    DATA.write_bytes(text.encode("utf-8"))
    return []


PAGE = r"""<!doctype html>
<html lang="en">
<meta charset="utf-8">
<title>Mage Guild research</title>
<script src="../common/panels.js"></script>
<style>
  * { box-sizing: border-box; }
  body { background: #1d1d1d; color: #e8e0c8; font: calc(14px * var(--text, 1))/1.4 sans-serif; margin: 0; display: flex; height: 100vh; }
  #left { flex: 1; overflow: auto; padding: 12px 16px; }
  #right { width: 420px; overflow: auto; padding: 12px 14px 40px; background: #26221c; border-left: 2px solid #8a6a2a; }
  h1 { font-size: calc(19px * var(--text, 1)); margin: 0 0 4px; }
  h2 { font-size: calc(15px * var(--text, 1)); margin: 18px 0 6px; display: flex; align-items: center; gap: 8px; }
  p { margin: 0 0 8px; max-width: 80ch; color: #b8b09a; }
  #tools { display: flex; gap: 14px; align-items: center; flex-wrap: wrap; margin: 8px 0; }
  #stage { position: relative; width: 800px; height: 600px; transform-origin: 0 0; image-rendering: pixelated; background: #333 url(art/ui/mage_guild/bg.png); user-select: none; }
  #stage > img.view { position: absolute; }
  .item { position: absolute; width: 83px; height: 61px; cursor: grab; touch-action: none; }
  .item img { position: absolute; pointer-events: none; }
  .item .icon { left: 13px; top: 5px; width: 57px; height: 48px; object-fit: scale-down; }
  .item .plate { position: absolute; left: -4px; top: 60px; width: 91px; height: 15px; background: #1a120a url(art/ui/mage_guild/bg.png) -120px -557px; color: #f0d878; font: 11px/15px Georgia, serif; text-align: center; white-space: nowrap; overflow: hidden; pointer-events: none; }
  .outlines .item { outline: 1px dashed var(--tier); outline-offset: 1px; }
  .item.sel { outline: 2px solid #fff; outline-offset: 1px; z-index: 5; }
  .ghost { opacity: .6; cursor: default; pointer-events: none; outline: 1px dotted #999 !important; }
  .dot { width: 10px; height: 10px; border-radius: 50%; background: var(--tier); flex: none; }
  .t1 { --tier: #6cc36c; } .t2 { --tier: #6aa8ff; } .t3 { --tier: #ff8a5c; } .t4 { --tier: #d58cff; } .t5 { --tier: #ffd040; }
  .row { display: flex; align-items: center; gap: 8px; padding: 3px 6px; cursor: pointer; border-radius: 3px; }
  .row:hover { background: #332d24; } .row.sel { background: #4a3d24; }
  .row .name { flex: 1; } .row .id { color: #8a8474; font: calc(12px * var(--text, 1)) monospace; }
  .row .bad { color: #ff7a6a; font-size: calc(12px * var(--text, 1)); }
  .cost { display: flex; flex-wrap: wrap; gap: 4px 8px; margin: 0 0 6px; font-size: calc(12px * var(--text, 1)); color: #b8b09a; }
  .cost input { width: 58px; }
  label.f { display: block; margin: 8px 0 0; color: #b8b09a; font-size: calc(12px * var(--text, 1)); }
  input, select, textarea, button { font: inherit; background: #141414; color: #e8e0c8; border: 1px solid #555; padding: 4px 6px; border-radius: 3px; }
  label.f > input, label.f > select, label.f > textarea { display: block; width: 100%; margin-top: 2px; }
  textarea { height: 90px; resize: vertical; }
  button { cursor: pointer; background: #3a3226; } button:hover { background: #4a3d24; }
  button.small { padding: 0 6px; }
  .pair { display: flex; gap: 8px; align-items: end; } .pair > * { flex: 1; }
  #picker { display: flex; flex-wrap: wrap; gap: 3px; max-height: 210px; overflow: auto; margin-top: 4px; background: #141414; padding: 4px; border: 1px solid #555; }
  #picker img { width: 36px; height: 36px; object-fit: contain; cursor: pointer; border: 1px solid transparent; }
  #picker img:hover { border-color: #fff; } #picker img.sel { border-color: #ffd040; }
  #notes { margin-top: 10px; } #notes div { color: #ff9a6a; } #notes div.ok { color: #8fd08f; }
  #bar { position: sticky; top: -12px; background: #26221c; padding: 8px 0; display: flex; gap: 8px; align-items: center; z-index: 2; border-bottom: 1px solid #554a36; }
  #state { color: #b8b09a; font-size: calc(12px * var(--text, 1)); }
  /* A research's right-click card, as the window shows it (InfoCards.card). */
  .card { background: #2a2116; border: 3px solid #b08a3a; box-shadow: 0 0 0 1px #000, 0 6px 18px #000; padding: 10px 14px 14px; text-align: center; color: #f4ecd2; font: 14px/1.35 Georgia, serif; margin: 6px 0 10px; }
  .card h3 { margin: 0 0 6px; color: #f0d878; font-size: 16px; font-weight: normal; }
  .card img { max-width: 70px; max-height: 60px; object-fit: contain; display: block; margin: 0 auto 6px; }
  .card p { margin: 0 0 5px; color: #f4ecd2; white-space: pre-wrap; max-width: none; }
  .statusbar { background: #1a120a; border: 1px solid #6a5a3a; color: #f4ecd2; font: 12px Georgia, serif; text-align: center; padding: 2px 6px; margin: -4px 0 10px; }
</style>
<div id="left">
  <h1>Mage Guild research</h1>
  <p>Drag a scroll to give it a spot of its own (arrow keys move the picked one a pixel, Shift for 10). Without a spot a research takes the next free place of its tier, in the list's order. The dotted pictures are fixed things on the shelves (mana, the lists, Ultimate Upgrades) and can't be moved here.</p>
  <div id="tools">
    <label>Zoom <select id="zoom"><option>1</option><option selected>1.5</option><option>2</option></select></label>
    <label>Guild level <select id="level"></select></label>
    <label>Town <select id="town"></select></label>
    <label><input type="checkbox" id="outlines" checked> Tier outlines</label>
    <label><input type="checkbox" id="ghosts" checked> Fixed things</label>
  </div>
  <div id="wrap"><div id="stage" class="outlines"></div></div>
  <div id="notes"></div>
</div>
<div id="right">
  <div id="bar"><button id="save">Save</button><button id="revert">Revert</button><span id="state"></span></div>
  <div id="form"></div>
  <div id="list"></div>
  <div id="texts"></div>
</div>
<script>
const SCROLL = [83, 61], SIZE = [800, 600], VIEW_AT = [332, 76], ICON = [57, 48];
const RESOURCES = ['wood', 'mercury', 'ore', 'sulfur', 'crystal', 'gems', 'gold'];
const BASE = ['id', 'icon', 'name', 'tier', 'requires', 'spot', 'text', 'unlock'];
let D = null, sel = null, dirty = false, saved = [];
// Tells the tabs (tools/main_editor.py) whether there are unsaved changes.
const tell = () => {
  $('save').disabled = !dirty; $('revert').disabled = !dirty;
  $('state').classList.toggle('dirty', dirty);
  if (parent !== window) parent.postMessage({tool: 'mage_guild', dirty}, '*');
};
const $ = id => document.getElementById(id);
const el = (tag, props = {}, ...kids) => { const n = document.createElement(tag); Object.assign(n, props); n.append(...kids); return n; };
const clamp = (v, low, high) => Math.max(low, Math.min(high, v));
const zoom = () => Number($('zoom').value);
const art = id => 'art/' + id + '.png';

async function load() {
  try { Object.assign(UI_TEXTS, await (await fetch('../common/ui_texts.json')).json()); } catch (e) { /* none */ }
  D = await (await fetch('data')).json();
  sel = null; dirty = false; saved = []; tell();
  const level = $('level'), town = $('town');
  if (!level.options.length) {
    const top = Math.max(...D.tiers.map(t => t.tier));
    for (let i = 0; i <= top; i++) level.append(el('option', {value: i, textContent: i}));
    level.value = top;
    for (const t of D.towns) town.append(el('option', {textContent: t}));
  }
  draw();
}

// Where the game puts each research: its own spot, or else the next place of
// its tier; null when the tier's places have run out (the game leaves it out).
function places() {
  const at = new Map();
  for (const tier of D.tiers.map(t => t.tier).sort((a, b) => a - b)) {
    const spots = tier === 3 ? D.tier3 : (D.slots[tier] || []);
    let placed = 0;
    for (const r of D.researches) if (r.tier === tier)
      at.set(r, r.spot ? r.spot : placed < spots.length ? spots[placed++] : null);
  }
  return at;
}

function touch() { dirty = true; saved = []; $('state').textContent = 'Unsaved changes'; tell(); drawCard(); Undo.touch(); }
// What a research costs, as MageGuild.cost_text: "1000 Gold, 2 Mercury" in the game's order.
// The windows' words as rewritten in the Window texts tab (as page.js has it).
const UI_TEXTS = {};
const T = text => UI_TEXTS[text] ?? text;
const fmt = (pattern, ...args) => { let i = 0; return pattern.replace(/%(?:[-+0 ]?\d*(?:\.\d+)?)([sdf%])/g, (m, k) => k === '%' ? '%' : k === 'd' ? String(Math.trunc(Number(args[i++]))) : String(args[i++])); };
const costText = price => RESOURCES.filter(r => (price[r] || 0) > 0).map(r => `${price[r]} ${r.charAt(0).toUpperCase() + r.slice(1)}`).join(', ');
let cardState = 'available';
// The picked research's right-click card, as MageGuildWindow makes it, in the state chosen.
function drawCard() {
  const box = document.getElementById('rcard');
  if (!box || !sel) return;
  const r = sel;
  const tier = D.tiers.find(t => t.tier === r.tier) || {cost: {}};
  const needs = r.requires ? (D.researches.find(o => o.id === r.requires) || {name: r.requires}).name : '';
  // As MageGuildWindow.state_text, with the game's own words (UIText.t).
  const state = {available: `Costs ${costText(tier.cost)}.`, unaffordable: fmt(T('Costs %s. Still needed: %s.'), costText(tier.cost), '(what the save lacks)'),
    locked: needs ? fmt(T('Needs %s first'), needs) + '.' : `Costs ${costText(tier.cost)}.`, researched: 'Researched.',
    rolled: fmt(T('Needs Mage Guild Level %d'), r.tier) + '.'}[cardState];
  const rolled = cardState === 'rolled';
  const img = el('img', {src: art(rolled ? 'ui/mage_guild/scroll_rolled' : r.icon)});
  img.onerror = () => img.remove();
  // As MageGuildWindow.research_card: never a cost; that is in the status bar.
  const lines = rolled ? [state] : [r.text, D.texts.research_more.value, ...(['researched', 'locked'].includes(cardState) ? [state] : [])];
  box.replaceChildren(el('div', {className: 'card'}, el('h3', {textContent: rolled ? D.texts.rolled_name.value : r.name}), img,
    ...lines.map(t => el('p', {textContent: t}))),
    el('div', {className: 'statusbar', title: 'The status bar above the resource bar, while the pointer is on the scroll'},
      `${rolled ? D.texts.rolled_name.value : r.name}: ${state}`));
}
function draw() { drawStage(); drawList(); drawForm(); drawTexts(); drawNotes(); if (!dirty) $('state').textContent = ''; }
// The window's own words (data/mage_guild.json, texts), each with where it shows.
function drawTexts() {
  const box = $('texts');
  box.replaceChildren(el('h2', {textContent: 'The window\'s own words'}),
    el('p', {textContent: 'Besides each research\'s name and text. %s stands for the skill\'s name or the amount: keep it.'}));
  for (const [key, t] of Object.entries(D.texts)) {
    const input = el('textarea', {value: t.value});
    input.style.height = '48px';
    input.oninput = () => { t.value = input.value; touch(); };
    box.append(el('label', {className: 'f'}, `${key}: ${t.about}`, input));
  }
}
function refresh() { drawStage(); drawList(); drawNotes(); }

function drawStage() {
  const stage = $('stage'), z = zoom();
  stage.replaceChildren();
  stage.style.transform = 'scale(' + z + ')';
  stage.classList.toggle('outlines', $('outlines').checked);
  $('wrap').style.width = SIZE[0] * z + 'px'; $('wrap').style.height = SIZE[1] * z + 'px';
  if ($('town').value) {
    const view = el('img', {className: 'view', src: art('town/' + $('town').value + '/guild_view')});
    view.style.left = VIEW_AT[0] + 'px'; view.style.top = VIEW_AT[1] + 'px';
    stage.append(view);
  }
  if ($('ghosts').checked) for (const g of D.ghosts) {
    const node = el('div', {className: 'item ghost'}, el('img', {className: 'icon', src: art(g.art.endsWith('/') ? g.art + ($('town').value || 'castle') : g.art)}), el('div', {className: 'plate', textContent: g.name}));
    node.style.left = g.at[0] + 'px'; node.style.top = g.at[1] + 'px';
    stage.append(node);
  }
  const level = Number($('level').value);
  for (const [r, at] of places()) {
    if (!at) continue;
    const rolled = r.tier > level;
    const node = el('div', {className: 'item t' + r.tier + (r === sel ? ' sel' : ''), title: r.name + ' (' + r.id + ')\n' + r.text},
        el('img', {src: art(rolled ? 'ui/mage_guild/scroll_rolled' : 'ui/mage_guild/scroll')}));
    if (!rolled) node.append(el('img', {className: 'icon', src: art(r.icon), alt: '?', onload: cutToPainted}), el('div', {className: 'plate', textContent: r.name}));
    node.style.left = at[0] + 'px'; node.style.top = at[1] + 'px';
    node._r = r;
    node.onpointerdown = ev => drag(ev, r, node, at);
    stage.append(node);
  }
}

// As the game's window does: a picture too big for the scroll is cut to its
// painted part first, which may then fit at its own size.
function cutToPainted() {
  const w = this.naturalWidth, h = this.naturalHeight;
  if (this.dataset.cut || (w <= ICON[0] && h <= ICON[1])) return;
  this.dataset.cut = '1';
  const canvas = el('canvas', {width: w, height: h}), pen = canvas.getContext('2d');
  pen.drawImage(this, 0, 0);
  const alpha = pen.getImageData(0, 0, w, h).data;
  let left = w, top = h, right = -1, bottom = -1;
  for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) if (alpha[(y * w + x) * 4 + 3]) {
    left = Math.min(left, x); right = Math.max(right, x); top = Math.min(top, y); bottom = Math.max(bottom, y);
  }
  if (right < left) return;
  const cut = el('canvas', {width: right - left + 1, height: bottom - top + 1});
  cut.getContext('2d').drawImage(canvas, -left, -top);
  this.src = cut.toDataURL();
}

function drag(ev, r, node, at) {
  if (ev.button) return;
  ev.preventDefault();
  if (document.activeElement) document.activeElement.blur();
  sel = r;
  for (const n of document.querySelectorAll('#stage .item')) n.classList.toggle('sel', n._r === sel);
  drawList(); drawForm();
  const box = $('stage').getBoundingClientRect(), z = zoom() * uiScale();
  const dx = (ev.clientX - box.left) / z - at[0], dy = (ev.clientY - box.top) / z - at[1];
  let moved = false;
  node.setPointerCapture(ev.pointerId);
  node.onpointermove = m => {
    const x = clamp(Math.round((m.clientX - box.left) / z - dx), 0, SIZE[0] - SCROLL[0]);
    const y = clamp(Math.round((m.clientY - box.top) / z - dy), 0, SIZE[1] - SCROLL[1]);
    if (!moved && x === at[0] && y === at[1]) return;
    moved = true; r.spot = [x, y];
    node.style.left = x + 'px'; node.style.top = y + 'px';
    touch(); showSpot();
  };
  node.onpointerup = () => { node.onpointermove = node.onpointerup = null; if (moved) draw(); };
}

function showSpot() {
  const x = $('spot_x'), y = $('spot_y');
  if (x && sel) { x.value = sel.spot ? sel.spot[0] : ''; y.value = sel.spot ? sel.spot[1] : ''; }
}

function drawNotes() {
  const notes = $('notes'), at = places();
  notes.replaceChildren();
  for (const text of saved) notes.append(el('div', {className: text === 'Saved.' ? 'ok' : '', textContent: text}));
  for (const r of D.researches) if (!at.get(r))
    notes.append(el('div', {textContent: r.name + ': tier ' + r.tier + ' has no free place left, so the game would not show it. Type a spot for it.'}));
}

function drawList() {
  const list = $('list'), at = places();
  list.replaceChildren();
  for (const tier of D.tiers) {
    list.append(el('h2', {className: 't' + tier.tier}, el('span', {className: 'dot'}), 'Tier ' + tier.tier + ' (Mage Guild level ' + tier.tier + ')'));
    const cost = el('div', {className: 'cost'}, 'Each costs:');
    for (const res of RESOURCES) {
      const input = el('input', {type: 'number', min: 0, step: 1, value: tier.cost[res] || 0});
      input.oninput = () => {
        const next = {};
        for (const key of [...Object.keys(tier.cost), ...RESOURCES]) {
          const amount = key === res ? Math.max(0, Math.round(Number(input.value) || 0)) : (tier.cost[key] || 0);
          if (amount > 0 && !(key in next)) next[key] = amount;
        }
        tier.cost = next; touch();
      };
      cost.append(el('label', {}, res + ' ', input));
    }
    list.append(cost);
    for (const r of D.researches.filter(r => r.tier === tier.tier)) {
      const row = el('div', {className: 'row t' + r.tier + (r === sel ? ' sel' : '')},
          el('span', {className: 'name', textContent: r.name}), el('span', {className: 'id', textContent: r.id}));
      if (!at.get(r)) row.append(el('span', {className: 'bad', textContent: 'no place'}));
      for (const [text, step] of [['↑', -1], ['↓', 1]]) {
        const button = el('button', {className: 'small', textContent: text, title: 'Earlier or later in the list: the order fills the tier’s places'});
        button.onclick = ev => { ev.stopPropagation(); move(r, step); };
        row.append(button);
      }
      row.onclick = () => { sel = r; draw(); };
      list.append(row);
    }
    const add = el('button', {textContent: 'Add a tier ' + tier.tier + ' research'});
    add.onclick = () => addResearch(tier.tier);
    list.append(add);
  }
}

// Swaps a research with its neighbour of the same tier.
function move(r, step) {
  const same = D.researches.filter(o => o.tier === r.tier), other = same[same.indexOf(r) + step];
  if (!other) return;
  const a = D.researches.indexOf(r), b = D.researches.indexOf(other);
  D.researches[a] = other; D.researches[b] = r;
  touch(); draw();
}

function addResearch(tier) {
  let id = 'new_research', n = 1;
  while (D.researches.some(r => r.id === id)) id = 'new_research_' + (++n);
  const r = {id, icon: 'ui/primary/knowledge', name: 'New research', tier, text: ''};
  D.researches.push(r);
  if (!places().get(r)) r.spot = [358, 270];
  sel = r; touch(); draw();
}

function field(text, control) { return el('label', {className: 'f'}, text, control); }

function drawForm() {
  const form = $('form');
  form.replaceChildren();
  if (!sel) { form.append(el('p', {textContent: 'Pick a scroll, or a research in the list below, to change it.'})); return; }
  const r = sel;
  form.append(el('h2', {className: 't' + r.tier}, el('span', {className: 'dot'}), 'The picked research'));
  // "Needs ... first" only for a research that needs another.
  if (cardState === 'locked' && !r.requires) cardState = 'available';
  const states = el('select', {}, ...[['available', 'can be bought'], ['unaffordable', 'not enough resources'], ['locked', 'needs another research first'],
    ['rolled', 'its tier not built yet (rolled scroll)'], ['researched', 'researched']].filter(([v]) => v !== 'locked' || r.requires)
    .map(([v, t]) => el('option', {value: v, textContent: t})));
  states.value = cardState;
  states.onchange = () => { cardState = states.value; drawCard(); };
  form.append(field('Its right-click card and status bar line, when it', states), el('div', {id: 'rcard'}));
  setTimeout(drawCard);

  const name = el('input', {value: r.name});
  name.oninput = () => { r.name = name.value; touch(); refresh(); };
  form.append(field('Name (under the scroll, and the heading of its card)', name));

  const text = el('textarea', {value: r.text});
  text.oninput = () => { r.text = text.value; touch(); };
  form.append(field('Text (in its card on right-click and in the window asking to buy it)', text));

  const id = el('input', {value: r.id});
  id.onchange = () => {
    for (const o of D.researches) if (o.requires === r.id) o.requires = id.value;
    r.id = id.value; touch(); draw();
  };
  const tier = el('select');
  for (const t of D.tiers) tier.append(el('option', {value: t.tier, textContent: 'Tier ' + t.tier}));
  tier.value = r.tier;
  tier.onchange = () => { r.tier = Number(tier.value); touch(); draw(); };
  form.append(el('div', {className: 'pair'}, field('Id (a new id forgets what saves bought of it)', id), field('Tier', tier)));

  const needs = el('select', {}, el('option', {value: '', textContent: 'Nothing'}));
  for (const o of D.researches) if (o !== r) needs.append(el('option', {value: o.id, textContent: o.name + ' (' + o.id + ')'}));
  needs.value = r.requires || '';
  needs.onchange = () => { if (needs.value) r.requires = needs.value; else delete r.requires; touch(); };
  form.append(field('Needs first', needs));

  const given = Object.keys(r).filter(k => !BASE.includes(k));
  const gives = el('select', {}, el('option', {value: '', textContent: 'Nothing'}));
  for (const e of D.effects) gives.append(el('option', {textContent: e}));
  gives.value = given[0] || '';
  const amount = el('input', {type: 'number', step: 'any', value: given.length ? r[given[0]] : 1});
  const setGiven = () => {
    for (const k of given.splice(0, 1)) delete r[k];
    if (gives.value) { r[gives.value] = Number(amount.value) || 0; given.unshift(gives.value); }
    touch();
  };
  gives.onchange = setGiven; amount.oninput = setGiven;
  form.append(el('div', {className: 'pair'}, field('Gives', gives), field('How much', amount)));
  if (given.length > 1) form.append(el('p', {textContent: 'It also gives: ' + given.slice(1).join(', ') + ' (kept; change those in the file).'}));

  const x = el('input', {type: 'number', id: 'spot_x', placeholder: 'tier’s place'}), y = el('input', {type: 'number', id: 'spot_y', placeholder: 'tier’s place'});
  const setSpot = () => {
    if (x.value === '' && y.value === '') delete r.spot;
    else r.spot = [clamp(Math.round(Number(x.value) || 0), 0, SIZE[0] - SCROLL[0]), clamp(Math.round(Number(y.value) || 0), 0, SIZE[1] - SCROLL[1])];
    touch(); refresh();
  };
  x.oninput = y.oninput = setSpot;
  const back = el('button', {textContent: 'Back to the tier’s place'});
  back.onclick = () => { delete r.spot; touch(); draw(); };
  form.append(el('div', {className: 'pair'}, field('Spot: x', x), field('y', y), back));
  showSpot();

  const icon = el('input', {value: r.icon});
  const filter = el('input', {placeholder: 'Find a picture…'});
  const picker = el('div', {id: 'picker'});
  const pick = value => {
    r.icon = value; icon.value = value; touch(); refresh();
    for (const img of picker.children) img.classList.toggle('sel', img.title === value);
  };
  icon.onchange = () => pick(icon.value.trim());
  for (const value of D.icons) {
    const img = el('img', {src: art(value), title: value, loading: 'lazy', className: value === r.icon ? 'sel' : ''});
    img.onclick = () => pick(value);
    picker.append(img);
  }
  filter.oninput = () => { for (const img of picker.children) img.hidden = !img.title.includes(filter.value.trim().toLowerCase().replace(/ /g, '_')); };
  form.append(el('div', {className: 'pair'}, field('Picture (an asset id)', icon), field(' ', filter)), picker);

  const remove = el('button', {textContent: 'Delete this research'});
  remove.style.marginTop = '10px';
  remove.onclick = () => {
    if (!confirm('Delete ' + r.name + '?')) return;
    D.researches.splice(D.researches.indexOf(r), 1);
    for (const o of D.researches) if (o.requires === r.id) delete o.requires;
    sel = null; touch(); draw();
  };
  form.append(remove);
}

document.addEventListener('keydown', ev => {
  const step = {ArrowLeft: [-1, 0], ArrowRight: [1, 0], ArrowUp: [0, -1], ArrowDown: [0, 1]}[ev.key];
  if (!step || !sel || /INPUT|TEXTAREA|SELECT/.test(document.activeElement.tagName)) return;
  const at = sel.spot || places().get(sel);
  if (!at) return;
  ev.preventDefault();
  const by = ev.shiftKey ? 10 : 1;
  sel.spot = [clamp(at[0] + step[0] * by, 0, SIZE[0] - SCROLL[0]), clamp(at[1] + step[1] * by, 0, SIZE[1] - SCROLL[1])];
  touch(); refresh(); showSpot();
});

$('save').onclick = async () => {
  if (!dirty) return;
  const outdated = Undo.outdated();
  const answer = outdated ? {errors: [outdated]} : await (await fetch('save', {method: 'POST', headers: {'Content-Type': 'application/json', 'X-Tool': 'mage-guild'},
      body: JSON.stringify({tiers: D.tiers, researches: D.researches, stamp: D.stamp,
        texts: Object.fromEntries(Object.entries(D.texts).map(([k, t]) => [k, t.value]))})})).json();
  saved = answer.errors.length ? answer.errors : ['Saved.'];
  if (!answer.errors.length) { D.stamp = answer.stamp; dirty = false; tell(); $('state').textContent = 'Saved to data/mage_guild.json. Run tools\\check.ps1.'; }
  if (!answer.errors.length) Undo.loaded(true);
  if (parent !== window) parent.postMessage({tool: 'mage_guild', saved: {ok: !answer.errors.length, errors: answer.errors}}, '*');
  drawNotes();
};
$('revert').onclick = async () => { if (!dirty || confirm('Drop the changes not saved? (Undo brings them back.)')) { await load(); Undo.loaded(); } };
// Undo (panels.js): an earlier step is shown through load(), with it in place of the file's data.
Undo.attach({
  snap: () => D,
  put: async value => {
    const real = window.fetch;
    window.fetch = (url, ...rest) => url === 'data' ? Promise.resolve(new Response(JSON.stringify(value))) : real(url, ...rest);
    try { await load(); } finally { window.fetch = real; }
  },
  mark: on => { dirty = on; $('state').textContent = on ? 'Unsaved changes' : ''; tell(); },
});
for (const id of ['zoom', 'level', 'town', 'outlines', 'ghosts']) $(id).onchange = drawStage;
window.onbeforeunload = ev => { if (dirty) ev.preventDefault(); };
load().then(() => Undo.loaded());
</script>
"""


def problem() -> str:
    """Why the page can't open (no imported art), or ""."""
    return "" if (ART / "ui" / "mage_guild" / "bg.png").is_file() else \
        "No imported art (assets/imported/): run the importer first."


TOOL = Tool("mage_guild", "Mage Guild", lambda: PAGE, state, lambda body: {"errors": save(body), "stamp": stamp()}, header="mage-guild", problem=problem)


def main() -> None:
    """Serves the page on its own."""
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("--no-open", action="store_true", help="don't open the page in the browser")
    args = parser.parse_args()
    if problem():
        sys.exit("mage_guild_page: " + problem())
    state()
    serve([TOOL], PORT, not args.no_open)


if __name__ == "__main__":
    main()
