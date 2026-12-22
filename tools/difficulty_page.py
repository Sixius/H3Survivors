"""A tab of tools/main_editor.py (python tools/main_editor.py difficulty): each
difficulty's waves by Week, set beside the targets of the 0.6 rebalance
(data/balance.json's targets).

For each difficulty and Week, worked out from data/balance.json as the game's
Spawner and WeekMonthEvents do: the AI value a wave may spend (spawner.wave_budget
at the difficulty's week_pace, times its heads) and in a whole Week, the
Week's creature's aimed AI value (week_values) and so the heads that come, the
share of buys that become blue and red stacks and a red stack's count, and the
Hit Points of the Months' bosses (a level 7 creature, upgraded from
upgraded_bosses_from_month) and of the Week's mini boss (the upgrade of a creature
the Week may draw): by enemies.life where it lists the difficulty, else by their
multipliers and a boss's AI value (enemies.boss.by_value), more for slow ones
(slow_life). Heads are an estimate: the AI value a Week spends over the aim, as if every creature cost the aim; stacks, the terrain's creatures and the
alive limit (spawner.max_alive) aren't counted.

The difficulties' heads, heads per Week and Week pace, the stack chances and red counts,
the wave budgets, the Weeks' aims, the bosses' and mini bosses' Hit Points and the
targets can be changed in place, the curves redrawn at once; Save writes only what
changed, checked against the schema.
"""
from page_server import COMMON, REPO, Tool, check, file_stamp, read, write_changes

DATA = REPO / "data"
BALANCE = DATA / "balance.json"
SPAWNER_KEYS = ("interval", "wave_budget", "wave_budget_after", "max_alive", "week_values", "week_aims", "week_band",
                "week_band_widen", "stacks", "upgraded_from_value", "week_pace", "bosses_by_week_of_month",
                "upgraded_bosses_from_month", "rare_creatures", "single_limit", "crowded_red", "crowded")
SHOWN_ENEMIES = ("hp_scale", "boss", "mini_boss", "stacks", "life", "slow_life", "speed_curve")
# What Save may change: spawner and enemies keys, and the whole of these.
EDITABLE_SPAWNER = ("wave_budget", "week_values", "week_pace", "stacks", "single_limit", "crowded_red", "crowded")
EDITABLE_ENEMIES = ("boss", "mini_boss")


def state() -> dict:
    """The page's data: the difficulties, the spawner's and enemies' numbers, the
    calendar, the targets and every creature that may come."""
    balance = read(BALANCE)
    towns = {t["id"] for t in read(DATA / "towns.json")["towns"]}
    creatures = [{key: c[key] for key in ("id", "name", "town", "level", "upgraded", "hp", "speed", "ai_value")}
                 for c in read(DATA / "creatures_h3.json")["creatures"] if c["town"] == "neutral" or c["town"] in towns]
    return {
        "difficulties": balance["difficulties"],
        "spawner": {key: balance["spawner"].get(key) for key in SPAWNER_KEYS},
        "enemies": {key: balance["enemies"].get(key) for key in SHOWN_ENEMIES},
        "hero_speed": balance["stats"]["base"]["move_speed"],
        "calendar": balance["calendar"], "victory_days": balance["victory_days"],
        "targets": balance.get("targets", {}), "profiles": list(balance["autoplay"].get("towns", {})),
        "creatures": creatures, "stamp": file_stamp(BALANCE),
    }


def save(body: dict) -> list:
    """Writes the parts the page changed into data/balance.json, keeping its layout."""
    if body.get("stamp") != file_stamp(BALANCE):
        return ["data/balance.json was changed on disk since this page loaded. Reload to see it "
                "(your changes here are lost)."]
    balance = read(BALANCE)
    changes = body.get("changes", {})
    for key, value in changes.get("difficulties", {}).items():
        if key not in balance["difficulties"]:
            return [f"No difficulty {key}."]
        balance["difficulties"][key] = value
    for key, value in changes.get("spawner", {}).items():
        if key not in EDITABLE_SPAWNER:
            return [f"spawner.{key} isn't changed on this page."]
        balance["spawner"][key] = value
    for key, value in changes.get("enemies", {}).items():
        if key not in EDITABLE_ENEMIES:
            return [f"enemies.{key} isn't changed on this page."]
        balance["enemies"][key] = value
    if "targets" in changes:
        balance["targets"] = changes["targets"]
    return write_changes(BALANCE, balance, read(DATA / "schemas" / "balance.schema.json"))


TOOL = Tool("difficulty", "Difficulty", lambda: (COMMON / "difficulty_page.html").read_text(encoding="utf-8"),
            state, save)
