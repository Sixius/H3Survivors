"""The game's own pictures of a spell or skill beside its words, in the Spells
and Skills tabs: its cards as the game draws them, and a spell cast in a run as
a short film with its numbers (tools/preview_shot.gd; editor_common/previews.js
shows them). Unsaved changes are drawn too; nothing is written.

    preview/<cards|effect>/<spell|skill>/<id>/<changes as base64 JSON>/<file>

index.json lists a preview's files. The first file asked for has the game draw
them all, unseen (hidden_game.py). They are kept (kept_pictures.py) until the
entry, the data in READ or the game's code changes; a film only until a part of
them changes that a cast can show (NOT_FILMED and the lists after it).
"""
import base64
import json
import re
import subprocess
import tempfile
from pathlib import Path

import hidden_game
import kept_pictures
from page_server import REPO, godot, read

SHELF = kept_pictures.Shelf("spells_skills", 200)
SCRIPT = "tools/preview_shot.gd"
ASKED = re.compile(r"preview/(cards|effect)/(spell|skill)/([a-z0-9_]+)/([A-Za-z0-9_-]*)/([a-z0-9_]+\.(?:png|webp|json))")
KINDS = {".png": "image/png", ".webp": "image/webp", ".json": "application/json"}
# What a preview is drawn from besides its entry, which comes with the address:
# a change on disk asks for a new one.
READ = ["balance.json", "feel.json", "ui_texts.json", "creatures_h3.json"]

# The game's code that no film shows: a cast for a few seconds, the windows over
# the run hidden, no enemies coming. Leave a script out here only when that is
# sure: a film would otherwise stay as it was before a change to it.
NOT_FILMED = ("ui/", "scenes/main.tscn", "scripts/siege/", "scripts/autoload/debug_", "scripts/autoload/save_data.gd",
              "scripts/debug/autoplay_bot.gd", "scripts/debug/game_commands.gd", "scripts/debug/invariants.gd",
              "scripts/debug/pixel_edges.gd",
              "scripts/debug/run_debug.gd", "scripts/art_pack.gd", "scripts/artifact_forge.gd", "scripts/background_",
              "scripts/chest_manager.gd", "scripts/data_references.gd", "scripts/data_validator.gd",
              "scripts/game_folder.gd", "scripts/game_logs.gd", "scripts/game_updates.gd", "scripts/grail_hunt.gd",
              "scripts/importer_runner.gd", "scripts/main.gd", "scripts/market_rules.gd", "scripts/playtest_handover.gd",
              "scripts/run_export.gd", "scripts/run_log.gd", "scripts/tavern_goals.gd", "scripts/uninstall.gd",
              "scripts/update_check.gd", "scripts/victory_goal.gd", "scripts/spawner.gd", "scripts/level_up_pool.gd",
              "scripts/experience_manager.gd", "scripts/skills/ballista.gd", "scripts/skills/diplomacy.gd",
              "scripts/skills/field_catapult.gd", "scripts/skills/necromancy.gd", "scripts/skills/scholar.gd",
              "scripts/skills/spell_scrolls.gd", "scripts/skills/tactics.gd")
# Of those, what draws the numbers over the creatures.
FILMED = ("ui/ui_kit.gd", "ui/homm3_theme.tres")
# The Hero's creatures: in a film only for a spell cast on them, or that calls some (preview_shot.gd).
ALLIES = ("scripts/allies/", "scenes/ally.tscn")
BEHAVIORS = "scripts/spells/behaviors/"
# The parts of the data and the kinds of art no film shows.
NOT_FILMED_DATA = {
    "balance.json": ("high_scores_kept", "resource_cap", "recent_runs_kept", "records_from", "left_runs_from_day", "audio",
                     "victory_days", "chests", "gold_rewards", "autoplay", "targets",
                     "spawner", "growth"),
    "feel.json": ("minimap", "resource_gain", "stat_change", "loading", "combat_music", "hero_note", "hero_death", "hero_victory",
                  "popup_input_guard", "cursor_scale", "grail_puzzle", "grail_dig", "level_up", "new_game", "secondary_hero",
                  "prison_show")}
NOT_FILMED_ART = ("ui/", "town/", "artifact/", "skill/", "text/", "sfx/", "music/", "font/", "video/")


def _draw(what: str, kind: str, entry: str, changes: dict) -> dict:
    """{file name: bytes} as the game draws the preview, {} when it can't."""
    exe = godot()
    if not exe:
        return {}
    with tempfile.TemporaryDirectory() as folder:
        out = Path(folder) / "out"
        out.mkdir()
        given = Path(folder) / "changes.json"
        given.write_text(json.dumps(changes), encoding="utf-8")
        try:
            # One seed, so two levels of a spell are filmed on the same ground.
            failed = hidden_game.run(exe, ["--fixed-fps", "30", "--script", SCRIPT, "--",
                                           what, kind, entry, out, given, "--seed=1"], timeout=120)
        except (OSError, subprocess.SubprocessError):
            return {}
        if failed:
            return {}
        return {f.name: f.read_bytes() for f in sorted(out.iterdir())}


def filmed_art(art: dict) -> list:
    """The jobs of the list of the art that a film can show, with only those of their items."""
    def shown(entry) -> bool:
        name = entry.get("id", entry.get("id_prefix")) if isinstance(entry, dict) else None
        return not isinstance(name, str) or not name.startswith(NOT_FILMED_ART)
    jobs = []
    for job in filter(shown, art["jobs"]):
        items = job.get("items")
        if isinstance(items, list):
            items = [item for item in items if shown(item)]
            if not items and job["items"]:
                continue
            job = {**job, "items": items}
        jobs.append(job)
    return jobs


def _source(what: str, kind: str, changes: dict) -> str:
    """A fingerprint of all a preview is drawn from but its address."""
    entry = changes.get("entry")
    names = list(READ) if isinstance(entry, dict) else [*READ, f"{kind}s.json"]
    data = {name: kept_pictures.plain(REPO / "data" / name) for name in names}
    if what != "effect":
        return kept_pictures.source(SCRIPT, data)
    for name, parts in NOT_FILMED_DATA.items():
        data[name] = {key: value for key, value in data[name].items() if key not in parts}
    own = entry.get("behavior") if isinstance(entry, dict) else None
    allies = not own or own == "guest" or '"allies"' in json.dumps(entry)
    if not allies:
        data["balance.json"].pop("allies")

    def shows(path: str) -> bool:
        # Every behavior extends SpellBase alone, and only this spell is cast.
        if own and path.startswith(BEHAVIORS):
            return path == f"{BEHAVIORS}{own}.gd"
        if not allies and path.startswith(ALLIES):
            return False
        return path in FILMED or not path.startswith(NOT_FILMED)
    return kept_pictures.source(SCRIPT, data, shows, filmed_art(read(REPO / kept_pictures.ART)))


def file(path: str):
    """(bytes, content type) of a preview's file, or None."""
    found = ASKED.fullmatch(path)
    if not found:
        return None
    what, kind, entry, code, name = found.groups()
    if what == "effect" and kind != "spell":
        return None
    try:
        changes = json.loads(base64.urlsafe_b64decode(code + "=" * (-len(code) % 4))) if code else {}
    except ValueError:
        return None
    if not isinstance(changes, dict):
        return None
    folder = SHELF.get([what, kind, entry, code, _source(what, kind, changes)], lambda: _draw(what, kind, entry, changes))
    if folder is None:
        return None
    if name == "index.json":
        return json.dumps(sorted(each.name for each in folder.iterdir())).encode("utf-8"), KINDS[".json"]
    wanted = folder / name
    return (wanted.read_bytes(), KINDS[wanted.suffix]) if wanted.is_file() else None


def with_previews(tool):
    """The tool, its page also given the previews' files."""
    tool.file = file
    return tool
