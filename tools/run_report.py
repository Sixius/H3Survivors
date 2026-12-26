"""A short report of exported run data (RunExport's runs-*.json), for balancing.

    python -I tools/run_report.py .runs/runs-2026-12-03_00-59-20.json [more files] [--min-came 20]
    python -I tools/run_report.py exports/merged/runs-all.json .runs/calibration --targets [--calibrate]
    python -I tools/run_report.py --help

Prints one block per run that has a log, then tallies over all of them: which
skills were taken when offered (offers passed by a reroll or banish count as
offered), each creature's share of the army's damage
beside its share of the army's heads, and the enemy creatures by kind with what
they did to the Hero per 100 come (log format 7 on): dealers first, fodder last;
kinds fewer than --min-came come (default 20) are listed apart, by total harm. Runs are told apart by when they started,
their seed, Hero and difficulty and how they ended, so the same run in two files counts once. Runs on different game versions or
difficulties are listed together but named, never averaged. A folder stands for
its *.json files. Runs in which the player typed debug commands (the log's "console",
log format 14 on) are left out everywhere, and their number is printed.

Each run's block (and its brief lines) also gives the mines captured (with the
resources the mines held added at the end, which a mine specialty raises, when
any), the scrolls read (with
the Hero's Eagle Eye level when taken) and the creatures raised. In the creatures'
tally, * marks the pair from a run whose Hero is that creature's specialist (the
creature named in data/heroes.json or its upgrade, as data/towns.json pairs them).
Three more tallies follow: "Spells that deal damage", a line per spell per run
(the spell's level at the end, casts, Spell Points spent, damage per cast and per
Spell Point, the same with overkill added, and its share of the run's damage; *
when the Hero is that spell's specialist), and "Month bosses", by difficulty
(Impossible+N runs pooled) and Month: the seconds the slain bosses lived, their
median and how many lived on, beside data/balance.json's
enemies.life.boss_seconds; and "Mini bosses" (log format 12 on), by difficulty,
Month and speed (below the Hero's base speed or not): how many came, the
seconds the slain ones lived (median and longest) and how many lived on. Both
end with what set those bosses' Hit Points (log format 13 on; the rules of
EnemyFactory.boss_life() and mini_boss_life()).

--brief prints a few lines per run in place of its block (how it ended, the
build, what hurt the Hero and what dealt the damage, siege and banks, the worst
Week, the last hits), and only the BRIEF_KINDS enemy kinds that harmed most per
100 come: enough to judge many runs at once; read a run's whole block when its
brief lines call for it.

--help (or -h) prints this text.

--targets prints, instead of the blocks and tallies, each difficulty's runs set
against data/balance.json's targets: the good players
(targets.good_players), the other players and the bot (exports with player
"bot", from tools\autoplay-seeds.ps1 -Export) apart, the bot by Town profile.
The bot is judged against the targets moved by its difficulty's calibration (the
targets' bot block); where the moved win share is 0 or less (it loses almost every
run there), by survival instead: the Day its runs reach, set beside the Day they
reached on today's game, and how many fall before the first danger Month.
--calibrate adds the gap between the bot and the good players on each difficulty,
and the bot blocks it suggests.
"""

import collections
import json
import statistics
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
DIFFICULTIES = ("easy", "normal", "hard", "expert", "impossible")
DAYS_PER_MONTH = 28

MIN_CAME = 20  # an enemy kind is ranked by harm per 100 come only when this many came
FEW_SHOWN = 10  # how many of the kinds too few to rank are listed
BRIEF_TOP = 5  # sources listed per line in --brief
BRIEF_KINDS = 20  # ranked enemy kinds listed in --brief


_BALANCE = None


def balance():
    """data/balance.json, read once; {} when it can't be read."""
    global _BALANCE
    if _BALANCE is None:
        try:
            with open(REPO / "data" / "balance.json", encoding="utf-8") as file:
                _BALANCE = json.load(file)
        except (OSError, ValueError):
            _BALANCE = {}
    return _BALANCE


def life_seconds(kind, difficulty, month):
    """The seconds data/balance.json's enemies.life gives a "boss" or "mini_boss" on a
    difficulty: a list's entry for the Month (its last for later Months) or a number;
    None where not listed."""
    try:
        seconds = balance()["enemies"]["life"][kind + "_seconds"].get(difficulty)
    except (KeyError, AttributeError, TypeError):
        return None
    if isinstance(seconds, list):
        return seconds[min(month, len(seconds)) - 1] if seconds else None
    return seconds


def rules_text(rules):
    """What set the Hit Points of a group's bosses (log format 13 on), as "; Hit Points by
    life 3, ai_value 1"; "" for older logs."""
    if not rules:
        return ""
    return "; Hit Points by " + ", ".join("%s %d" % pair for pair in sorted(rules.items()))


def percent(part, whole):
    """part as a whole percentage of whole, 0 for nothing."""
    return round(100 * part / whole) if whole else 0


def short(name):
    """A source without its kind: "spell/magic_arrow" as "magic_arrow"."""
    return name.split("/", 1)[-1]


def files(paths):
    """The files named, a folder standing for its *.json files."""
    result = []
    for name in paths:
        path = Path(name)
        result.extend(sorted(path.glob("*.json")) if path.is_dir() else [path])
    return result


def specialties():
    """Hero id -> its specialty dict, from data/heroes.json ({} when it cannot be read)."""
    try:
        with open(REPO / "data" / "heroes.json", encoding="utf-8") as file:
            heroes = json.load(file)["heroes"]
    except (OSError, ValueError, KeyError):
        return {}
    return {hero["id"]: hero.get("specialty") or {} for hero in heroes if "id" in hero}


def upgrades():
    """Creature id -> its base creature's id, from data/towns.json's base/upgraded pairs
    (a base creature maps to itself)."""
    try:
        with open(REPO / "data" / "towns.json", encoding="utf-8") as file:
            towns = json.load(file)
    except (OSError, ValueError):
        return {}
    towns = towns.get("towns", towns) if isinstance(towns, dict) else towns
    result = {}
    for town in towns.values() if isinstance(towns, dict) else towns:
        if not isinstance(town, dict):
            continue
        for pair in town.get("creatures", []):
            base = pair.get("base")
            if base:
                result[base] = base
                if pair.get("upgraded"):
                    result[pair["upgraded"]] = base
    return result


def plus_of(run):
    """The run's Impossible+ tier, 0 when plain. The log keeps the setting as it is,
    also through a run on another difficulty."""
    if difficulty_id(run) != "impossible":
        return 0
    plus = ((run.get("log") or {}).get("settings") or {}).get("impossible_plus")
    if plus is None:
        tail = str(run.get("difficulty", "")).partition("+")[2].strip()
        plus = int(tail) if tail.isdigit() else 0
    return int(plus or 0)


def difficulty_label(run):
    """The run's difficulty id, with +N when Impossible+."""
    plus = plus_of(run)
    return difficulty_id(run) + ("+%d" % plus if plus else "")


def gains_line(run):
    """A line of the mines captured (and what the mines held added at the end), the
    scrolls read (and Eagle Eye's level) and the creatures raised, or "" when all are 0."""
    parts = []
    mines = run.get("mines_captured") or 0
    bonus = {k: v for k, v in (run.get("mine_bonus") or {}).items() if v and v > 0}
    if mines or bonus:
        parts.append("mines captured %d%s" % (mines, ", mines added at the end " + ", ".join(
            "%s %d" % item for item in sorted(bonus.items())) if bonus else ""))
    scrolls = run.get("scrolls_read") or 0
    eagle = (((run.get("log") or {}).get("end") or {}).get("skills") or {}).get("eagle_eye")
    if scrolls:
        parts.append("scrolls read %d%s" % (scrolls, ", Eagle Eye %d" % eagle if eagle else ""))
    if (run.get("raised") or 0) > 0:
        parts.append("raised %d" % run["raised"])
    return " " + "; ".join(parts) if parts else ""


def load(paths, quiet=False):
    """The runs of every export, each run once though it is in more than one. Each run
    carries _player (its export's player, or its own in a merged file) and, from the
    bot's exports, _town (the Town profile it started from)."""
    runs, seen = [], set()
    for path in files(paths):
        with open(path, encoding="utf-8") as file:
            data = json.load(file)
        if not isinstance(data, dict) or "runs" not in data:  # run_logs.py's seen.json lies among the exports
            if not quiet:
                print("%s: holds no runs, left out" % path)
            continue
        if not quiet:
            print("%s: player %s, game %s, exported %s, %d runs, %d High Scores" % (
                path, data.get("player", "unknown"), data.get("game_version"), data.get("exported"),
                len(data["runs"]), len(data.get("high_scores", []))))
        for run in data["runs"]:
            key = (run.get("player", data.get("player")), run.get("log", {}).get("started"), run.get("seed"),
                   run.get("hero"), run.get("difficulty"), run.get("days"), run.get("creatures_defeated"))
            if key not in seen:
                seen.add(key)
                run["_player"] = run.get("player", data.get("player", "unknown"))
                if "bot" in data:
                    run["_town"] = data["bot"].get("town") or "save"
                runs.append(run)
    return runs


def without_console(runs):
    """The runs in which no debug command was typed (the log's "console"); prints how many
    were left out, and for which commands."""
    kept, used = [], collections.Counter()
    for run in runs:
        commands = (run.get("log") or {}).get("console")
        if commands:
            used.update(commands)
        else:
            kept.append(run)
    if used:
        print("%d run(s) left out, played with the debug console: %s" % (
            len(runs) - len(kept), ", ".join(sorted(used))))
    return kept


def one_run(index, run):
    """Prints one run's block: how it ended, damage, the start and end, hurt, Weeks, Days
    and picks."""
    log = run.get("log")
    goal = run.get("goal", {})
    goal_name = goal.get("name") if isinstance(goal, dict) else goal
    print("\n=== %d: %s, %s, %s on Day %s, level %s, %s slain, goal %s, seed %s" % (
        index, run["hero"], run.get("difficulty"),
        "LEFT (%s)" % run["left"] if "left" in run else "VICTORY" if run.get("victory") else "DEFEAT", run["days"],
        run.get("level"), run["creatures_defeated"], goal_name, run.get("seed")))
    damage = run.get("damage", {})
    total = sum(damage.values())
    kinds = collections.Counter()
    for source, amount in damage.items():
        kinds[source.split("/")[0]] += amount
    print(" dealt %d: %s" % (total, ", ".join("%s %d%%" % (k, percent(v, total)) for k, v in kinds.most_common())))
    print(" dealt most: " + ", ".join(
        "%s %d%%" % (short(k), percent(v, total)) for k, v in sorted(damage.items(), key=lambda kv: -kv[1])[:8]))
    if gains_line(run):
        print(gains_line(run))
    if not log:
        print(" (no log)")
        return
    settings = log["settings"]
    print(" game %s (log format %s), started %s, %s s, data %s" % (
        log["game_version"], log.get("format"), log["started"], log["seconds"],
        " ".join("%s=%s" % (k, v[:6]) for k, v in sorted(log.get("data_md5", {}).items()))))
    print(" settings: " + ", ".join("%s=%s" % item for item in sorted(settings.items())))
    start, end = log["start"], log["end"]
    print(" start: %s %s, primary %s, skills %s, spells %s, %d artifacts, war machines %s, %d buildings" % (
        start.get("town"), start.get("hero_class"), list(start["primary_skills"].values()), start["skills"],
        start["spells"], len(start["artifacts"]), start["war_machines"], len(start.get("town_buildings", []))))
    print(" end:   primary %s, skills %s, spells %s, war machines %s, backpack %d" % (
        list(end["primary_skills"].values()), end["skills"], end["spells"], end["war_machines"], len(end["backpack"])))
    print(" artifacts: " + ", ".join(end["artifacts"]))
    print(" army: " + ", ".join("%s %d>%d" % (a["id"], next(
        (b["count"] for b in start["army"] if b["tier"] == a["tier"]), 0), a["count"]) for a in end["army"]))
    changed = {k: (start["stats"].get(k), v) for k, v in end["stats"].items() if start["stats"].get(k) != v}
    print(" stats changed: " + ", ".join("%s %s>%s" % (k, a, b) for k, (a, b) in sorted(changed.items())))
    hurt = log["hurt"]
    print(" hurt %d in %d hits%s; most: %s" % (
        sum(v["damage"] for v in hurt.values()), sum(v["hits"] for v in hurt.values()),
        ", healed %d" % log["healed"] if "healed" in log else "",
        ", ".join("%s %d (%d)" % (k, v["damage"], v["hits"])
                  for k, v in sorted(hurt.items(), key=lambda kv: -kv[1]["damage"])[:7])))
    if "healed_by" in log:
        print(" healed by: " + ", ".join("%s %d" % item for item in sorted(log["healed_by"].items())))
        print(" experience by: " + ", ".join("%s %d" % item for item in sorted(log["experience_by"].items())))
        print(" spells (casts/mana spent/seconds full and waiting): " + ", ".join("%s %d/%d/%d" % (
            k, v["casts"], v["mana"], v["full_seconds"]) for k, v in sorted(log["casts"].items())))
        print(" bosses: " + "; ".join("Day %d %s (%d Hit Points) %s after %d s, Hero hurt %d" % (
            b["day"], b["id"], b["hit_points"], "slain" if b["slain"] else "ALIVE", b["lived"], b["hero_hurt"])
            for b in log["bosses"]))
        print(" artifacts found: " + ", ".join("Day %d %s" % (a["day"], a["id"]) for a in log["artifacts_found"]))
        print(" Learning Stones on Day: %s; redraws %d, banished %s" % (
            ", ".join(str(v["day"]) for v in log["visits"] if v["place"] == "learning_stone") or "none",
            log["redraws"], ", ".join(log["banished"]) or "none"))
        weeks = [w for w in log["weeks"] if w.get("dealt_by")]
        if weeks:
            print(" dealt most each Week: " + " | ".join("%d: %s" % (w["week"], ", ".join(
                "%s %d%%" % (short(k), percent(v, sum(w["dealt_by"].values())))
                for k, v in sorted(w["dealt_by"].items(), key=lambda kv: -kv[1])[:3])) for w in weeks))
    abilities = log.get("enemy_abilities")
    if abilities:
        hatred = abilities["hatred"]
        added = sum(v["damage"] for v in hatred.values())
        print(" hatred: +%d damage (%d%% of all hurt) in %d blows%s" % (
            added, percent(added, sum(v["damage"] for v in hurt.values())), sum(v["blows"] for v in hatred.values()),
            "; " + ", ".join("%s x%s %d (%d)" % (k, v["mult"], v["damage"], v["blows"])
                             for k, v in sorted(hatred.items(), key=lambda kv: -kv[1]["damage"])) if hatred else ""))
        print(" enemy abilities landed: " + (", ".join(
            "%s %d" % item for item in sorted(abilities["landed"].items(), key=lambda kv: -kv[1])) or "none"))
        on_creatures = abilities.get("landed_creatures", {})
        if on_creatures:
            print(" landed on the Hero's creatures: " + ", ".join(
                "%s %d" % item for item in sorted(on_creatures.items(), key=lambda kv: -kv[1])))
        tally = abilities.get("tally", {})
        if tally:
            print(" enemy abilities (creatures/times/amount): " + ", ".join(
                "%s %d/%d/%d" % (k, v["creatures"], v["times"], v["amount"])
                for k, v in sorted(tally.items(), key=lambda kv: -kv[1]["times"])))
        if abilities.get("off"):
            print(" enemy abilities off: " + ", ".join(abilities["off"]))
    log9(log)
    print(" weeks (kills/experience/hurt/dealt): " + " | ".join("%d: %d/%d/%d/%d" % (
        w["week"], w["kills"], w["experience"], w["hurt"], sum(w["dealt"].values())) for w in log["weeks"]))
    days = log["days"]
    if not days:
        print(" no Day in the log")
        return
    print(" each 7th Day (level/army/most enemies/Hit Points %/gold): " + " ".join("%d: %d/%d/%d/%d/%d" % (
        d["day"], d["level"], d["army"], d["enemies_peak"], percent(d["hit_points"], d["max_hit_points"]), d["gold"])
        for d in days if d["day"] % 7 == 0 or d is days[-1]))
    low_key = "hit_points_low" if "hit_points_low" in days[0] else "hit_points"
    low = min(days, key=lambda d: d[low_key] / d["max_hit_points"])
    print(" lowest Hit Points (%s): %d%% on Day %d; most enemies %d; lowest fps %d" % (
        "in a Day" if low_key == "hit_points_low" else "as a Day ended", percent(low[low_key], low["max_hit_points"]),
        low["day"], log["peak_enemies"], min(d["fps_low"] for d in days)))
    jumps = ["Day %d: %d>%d" % (b["day"], a["level"], b["level"])
             for a, b in zip(days, days[1:]) if b["day"] == a["day"] + 1 and b["level"] - a["level"] >= 4]
    if jumps:
        print(" four levels or more in a Day: " + ", ".join(jumps))
    if not run.get("victory") and "left" not in run:
        print(" last hits: " + "; ".join("Day %d %s %.1f, %.0f left" % (
            h["day"], h["source"], h["damage"], h["hit_points_left"]) for h in log["last_hits"]))
    print(" picks (taken <not taken>): " + "; ".join("L%d %s%s%s" % (
        p["level"], short(p["taken"]),
        " <%s>" % ",".join(short(o) for o in p["offered"] if o != p["taken"]) if len(p["offered"]) > 1 else "",
        " passed <%s>" % " / ".join(",".join(short(o) for o in drawn) for drawn in p["passed"]) if "passed" in p else "")
        for p in log["picks"]))
    print(" levels gained %d, chests %s, siege %s" % (len(log["levels"]), log["chests"], log.get("siege")))
    # Since log format 6; earlier runs say nothing of it.
    pandora = log.get("pandora")
    if pandora and pandora.get("opened"):
        print(" Pandora's Box opened on Day %s, score x%s" % (pandora.get("day"), pandora.get("score_mult")))
    print(" places: " + ", ".join("%s %d" % item for item in sorted(log["places"].items())))
    print(" slain most: " + ", ".join(
        "%s %d" % item for item in sorted(log["kills"].items(), key=lambda kv: -kv[1])[:8]))


def shares(counts, top=BRIEF_TOP):
    """The largest counts as "name share%", sources of one name (contact and shot) as one."""
    merged = collections.Counter()
    for name, value in counts.items():
        merged[short(name)] += value
    total = sum(merged.values())
    return ", ".join("%s %d%%" % (name, percent(value, total))
                     for name, value in sorted(merged.items(), key=lambda kv: -kv[1])[:top])


def one_run_brief(index, run):
    """Prints a few lines for one run: how it ended, the build, what hurt the Hero and
    what dealt the damage, siege and banks, the worst Week and the last hits."""
    log = run.get("log") or {}
    goal = run.get("goal", {})
    print("\n=== %d: %s, %s, %s on Day %s, level %s, %s slain, goal %s; game %s, log %s, player %s" % (
        index, run["hero"], run.get("difficulty"),
        "LEFT (%s)" % run["left"] if "left" in run else "VICTORY" if run.get("victory") else "DEFEAT", run["days"],
        run.get("level"), run["creatures_defeated"], goal.get("name") if isinstance(goal, dict) else goal,
        log.get("game_version", run.get("game_version", "?")), log.get("format", "none"), run.get("_player")))
    print(" dealt %d: %s" % (sum(run.get("damage", {}).values()), shares(run.get("damage", {}))))
    if gains_line(run):
        print(gains_line(run))
    if not log:
        return
    start, end = log["start"], log["end"]
    print(" %s %s; skills %s; spells %s; army %s" % (
        start.get("town"), start.get("hero_class"),
        " ".join("%s%d" % item for item in sorted(end["skills"].items())),
        " ".join(sorted(end["spells"])) or "none",
        " ".join("%s %d" % (a["id"], a["count"]) for a in end["army"])))
    hurt = {name: entry["damage"] for name, entry in log["hurt"].items()}
    print(" hurt %d, healed %d; most: %s" % (sum(hurt.values()), log.get("healed", 0), shares(hurt)))
    days = log.get("days") or []
    if days:
        low_key = "hit_points_low" if "hit_points_low" in days[0] else "hit_points"
        low = min(days, key=lambda d: d[low_key] / max(d["max_hit_points"], 1))
        line = " lowest Hit Points %d%% on Day %d; most enemies %d" % (
            percent(low[low_key], low["max_hit_points"]), low["day"], log.get("peak_enemies", 0))
        siege = log.get("siege_fight")
        if "siege_fight" in log:
            line += "; siege %s" % ("not woken" if not siege else "taken Day %d" % siege["taken_day"]
                                    if siege["taken"] else "woke Day %d, not taken" % siege["day"])
        banks = log.get("bank_fights") or []
        if banks:
            line += "; banks %d/%d beaten, Hero hurt %d" % (
                sum(1 for b in banks if b["beaten"]), len(banks), sum(b["hero_hurt"] for b in banks))
        print(line)
    weeks = log.get("weeks") or []
    if weeks:
        print(" hurt each Week: " + " ".join("%d:%d" % (w["week"], w["hurt"]) for w in weeks))
        worst = max(weeks, key=lambda w: w["hurt"])
        if worst.get("hurt_by"):
            print(" worst Week %d: %s" % (worst["week"], shares(worst["hurt_by"], 3)))
    if not run.get("victory") and "left" not in run and log.get("last_hits"):
        last = collections.Counter()
        for hit in log["last_hits"]:
            last[hit["source"]] += hit["damage"]
        print(" last hits: %s" % shares(last, 3))


def log9(log):
    """Prints what log format 9 added: the siege and bank fights, the Hero slowed, enemies
    held, enemies alive as each Week ended, mana lost on full meters."""
    if "slowed" not in log:
        return
    siege = log["siege_fight"]
    if siege:
        print(" siege: woke Day %d, %d defenders worth %d (top level %d); %d s near, Hero hurt %d there; %s" % (
            siege["day"], siege["garrison"], siege["garrison_value"], siege["top_level"], siege["near_seconds"],
            siege["hero_hurt"], "taken on Day %d after %d s" % (siege["taken_day"], siege["took"])
            if siege["taken"] else "not taken"))
    else:
        print(" siege: the garrison never woke")
    if log["bank_fights"]:
        print(" bank fights: " + "; ".join("Day %d %s L%d worth %d, %d s awake, Hero hurt %d, %s" % (
            b["day"], b["bank"], b["level"], b["guard_value"], b["awake_seconds"], b["hero_hurt"],
            "beaten after %d s" % b["took"] if b["beaten"] else "not beaten") for b in log["bank_fights"]))
    slowed = log["slowed"]
    print(" slowed by enemies: %d s at %d%% on average (most %d%%); shoving %d s at %d%%, abilities %d s at %d%%" % (
        slowed["all"]["seconds"], 100 * slowed["all"]["average"], 100 * slowed["most"],
        slowed["molasses"]["seconds"], 100 * slowed["molasses"]["average"],
        slowed["effects"]["seconds"], 100 * slowed["effects"]["average"]))
    mana = log["mana"]
    print(" mana: %d regenerated, %d lost on full meters%s" % (mana["regenerated"], mana["wasted"], (": " + ", ".join(
        "%s %d" % item for item in sorted(mana["wasted_by"].items(), key=lambda kv: -kv[1]))) if mana["wasted_by"] else ""))
    print(" each Week (alive at the end bodies/creatures, held average/most, slowed s): " + " | ".join(
        "%d: %s/%s %s/%s %d" % (w["week"], w.get("alive_at_end", "-"), w.get("heads_at_end", "-"),
                                 w.get("held_average", "-"), w.get("held_peak", "-"), w.get("slowed_seconds", 0))
        for w in log["weeks"]))


def difficulty_id(run):
    """The run's difficulty id, its name lowered without an Impossible+ tier."""
    return str(run.get("difficulty", "")).lower().split("+")[0].strip()


def start_town(run):
    """The Town profile a run's start is nearest: a bot's own, or by the Town's buildings
    and artifacts (the bot's profiles have 0, 11, 23 and 24 buildings)."""
    if "_town" in run:
        return run["_town"]
    start = run["log"]["start"]
    buildings = len(start.get("town_buildings", []))
    if buildings <= 5:
        return "new"
    if buildings <= 17:
        return "half"
    return "built_finds" if len(start["artifacts"]) >= 11 else "built"


def measure(run, target):
    """One run's numbers to set against a target: won, enemies alive in the last Month
    (the average of the Days' end counts there), the lowest Hit Points share, how many
    Days went below the target's low share, which Months held one, and how long each
    boss lived."""
    log = run["log"]
    days = log["days"]
    last_month = max(1, (int(run["days"]) - 1) // DAYS_PER_MONTH + 1)
    month_days = [d for d in days if (d["day"] - 1) // DAYS_PER_MONTH + 1 == min(last_month, 3)]
    low_key = "hit_points_low" if "hit_points_low" in days[0] else "hit_points"
    shares = [(d["day"], d[low_key] / max(d["max_hit_points"], 1)) for d in days]
    low = target.get("low_hit_points")
    below = [day for day, share in shares if low is not None and share < low]
    first_danger = min(target.get("danger_months") or [0])
    return {"won": bool(run.get("victory")), "days": int(run["days"]),
            "early": not run.get("victory") and first_danger > 0
            and int(run["days"]) <= (first_danger - 1) * DAYS_PER_MONTH,
            "alive": statistics.mean(d["enemies"] for d in month_days) if month_days and "enemies" in days[0] else None,
            "peak": statistics.mean(d["enemies_peak"] for d in month_days) if month_days else None,
            "lowest": min(share for _, share in shares),
            "low_days": len(below),
            "months": sorted({(day - 1) // DAYS_PER_MONTH + 1 for day in below}),
            "bosses": [b["lived"] for b in log.get("bosses", []) if b.get("slain")],
            "sampled": len(days) < int(run["days"])}


def summary(measured):
    """A group of runs' numbers: how many, the win share, the last Month's enemies alive
    (Days' end counts and Days' most, averaged), the lowest Hit Points averaged over
    the runs won (a Defeat's 0 would swamp it) and how many runs fell below the target's
    low share, average Days below, and the bosses' median life."""
    alive = [m["alive"] for m in measured if m["alive"] is not None]
    peak = [m["peak"] for m in measured if m["peak"] is not None]
    won = [m["lowest"] for m in measured if m["won"]]
    bosses = [s for m in measured for s in m["bosses"]]
    return {"runs": len(measured), "wins": sum(m["won"] for m in measured) / len(measured),
            "days": statistics.median(m["days"] for m in measured), "early": sum(m["early"] for m in measured),
            "alive": statistics.mean(alive) if alive else None,
            "peak": statistics.mean(peak) if peak else None,
            "lowest": statistics.mean(won) if won else None,
            "dipped": sum(m["low_days"] > 0 for m in measured),
            "low_days": statistics.mean(m["low_days"] for m in measured),
            "bosses": statistics.median(bosses) if bosses else None,
            "sampled": any(m["sampled"] for m in measured)}


def show(label, line, target, bot=None, good_wins=None):
    """Prints a group's summary beside its target. For the bot (bot: its difficulty's
    calibration; target: its bot_target) the wins are moved by its gap, and where the moved share is
    0 or less it is judged by survival: the Day reached against today's, which should
    fall when the targets ask fewer wins of the good players than they have now
    (good_wins), and the runs lost before the first danger Month."""
    wins = target["wins"] + (bot["wins_gap"] if bot else 0.0)
    low = target.get("low_hit_points")
    boss = target.get("boss_seconds")
    if bot and wins <= 0.0:
        way = "" if good_wins is None else ", should fall" if target["wins"] < good_wins \
            else ", should rise" if target["wins"] > good_wins else ", should hold"
        first = min(target.get("danger_months") or [0])
        judged = "survival: reaches Day %d (today %d%s)%s" % (line["days"], bot["days_today"], way,
                                                           ", %d lost before Month %d" % (line["early"], first)
                                                           if first > 1 else "")
    else:
        judged = "won %3d%% (target %3d%%)" % (100 * line["wins"], 100 * min(max(wins, 0.0), 1.0))
    print("  %-26s %3d runs  %s  alive last Month %s, most %s (target %s)  "
          "lowest HP when won %s; below %s in %d runs, Days below %.1f (target %s)  boss lives %s (target %s)%s" % (
              label, line["runs"], judged,
              "-" if line["alive"] is None else "%d" % line["alive"],
              "-" if line["peak"] is None else "%d" % line["peak"],
              "as now" if target.get("alive_last_month") is None else target["alive_last_month"],
              "-" if line["lowest"] is None else "%d%%" % (100 * line["lowest"]),
              "-" if low is None else "%d%%" % (100 * low), line["dipped"], line["low_days"],
              "as now" if target.get("low_days") is None else target["low_days"],
              "-" if line["bosses"] is None else "%d s" % line["bosses"],
              "as now" if boss is None else "%d-%d s" % tuple(boss),
              ", Days sampled (lowest Hit Points and Days below miss some)" if line["sampled"] else ""))


def bot_target(target):
    """A difficulty's target with its low Hit Points share moved by the bot's gap, for
    measuring the bot's runs and printing them alike."""
    low = target.get("low_hit_points")
    if low is None:
        return target
    return dict(target, low_hit_points=min(max(low + target.get("bot", {}).get("lowest_gap", 0.0), 0.0), 1.0))


def targets_report(runs, calibrate=False):
    """Each difficulty's runs against data/balance.json's targets: the good players, the
    other players and the bot by Town profile, apart. Runs left from System Options,
    runs without a log or a Day in it and Impossible+N runs (they have no target) are left out."""
    targets = balance()["targets"]
    good = set(targets["good_players"])
    groups = collections.defaultdict(list)
    plus_runs = 0
    for run in runs:
        if not (run.get("log") or {}).get("days") or "left" in run or difficulty_id(run) not in targets["by_difficulty"]:
            continue
        if plus_of(run):
            plus_runs += 1
            continue
        who = "bot" if run["_player"] == "bot" else "good" if run["_player"] in good else "other"
        groups[(difficulty_id(run), who, start_town(run) if who == "bot" else "")].append(run)
    if plus_runs:
        print("\n%d Impossible+N run(s) left out: the targets are for plain Impossible" % plus_runs)
    gaps = {}
    for difficulty in DIFFICULTIES:
        target = targets["by_difficulty"].get(difficulty)
        if target is None:
            continue
        print("\n=== %s, meant for a %s Town; danger in Month %s" % (
            difficulty.capitalize(), " or ".join(target["towns"]),
            ", ".join(map(str, target["danger_months"])) or "none"))
        lines = {}
        for who, label in (("good", "good players"), ("other", "other players")):
            runs_here = groups.get((difficulty, who, ""), [])
            if runs_here:
                lines[who] = summary([measure(run, target) for run in runs_here])
                towns = collections.Counter(start_town(run) for run in runs_here)
                show("%s (%s)" % (label, ", ".join("%s %d" % item for item in sorted(towns.items()))),
                     lines[who], target)
        for town in sorted({key[2] for key in groups if key[0] == difficulty and key[1] == "bot"}):
            line = summary([measure(run, bot_target(target)) for run in groups[(difficulty, "bot", town)]])
            show("bot, %s Town" % town, line, bot_target(target), target.get("bot", {"wins_gap": 0.0, "lowest_gap": 0.0, "days_today": 0}),
                 lines["good"]["wins"] if "good" in lines else None)
            if town in target["towns"]:
                lines.setdefault("bot", line)
        if calibrate and "bot" in lines and "good" in lines:
            lowest = (lines["bot"]["lowest"] - lines["good"]["lowest"]) \
                if lines["bot"]["lowest"] is not None and lines["good"]["lowest"] is not None else None
            gaps[difficulty] = {"wins": lines["bot"]["wins"] - lines["good"]["wins"], "low_hit_points": lowest,
                                "days": lines["bot"]["days"], "runs": (lines["bot"]["runs"], lines["good"]["runs"])}
    if calibrate:
        print("\n=== The bot against the good players on today's game (bot less good players)")
        for difficulty, entry in gaps.items():
            print("  %-10s wins %+4d points, lowest Hit Points when won %s (%d bot runs, %d good players' runs)" % (
                difficulty, 100 * entry["wins"], "not measured (needs a won run of each)" if entry["low_hit_points"] is None
                else "%+4d points" % (100 * entry["low_hit_points"]), *entry["runs"]))
        for difficulty, entry in gaps.items():
            suggested = {"wins_gap": round(entry["wins"], 2)}
            if entry["low_hit_points"] is not None:
                suggested["lowest_gap"] = round(entry["low_hit_points"], 2)
            suggested["days_today"] = entry["days"]
            print("  suggested targets.by_difficulty.%s.bot: %s" % (difficulty, json.dumps(suggested)))


def tallies(runs):
    """Prints how often each choice was taken when offered against another, and what share
    of the army's damage each creature dealt."""
    offered, taken = collections.Counter(), collections.Counter()
    shares = collections.defaultdict(list)
    specialty, base_of = specialties(), upgrades()
    for run in runs:
        log = run.get("log")
        if not log:
            continue
        for pick in log["picks"]:
            shown = set(pick["offered"]) | {pick["taken"]}
            for drawn in pick.get("passed", []):
                shown |= set(drawn)
            if len(shown) < 2:
                continue
            for offer in shown:
                offered[offer] += 1
            taken[pick["taken"]] += 1
        damage = run.get("damage", {})
        by_creatures = sum(v for k, v in damage.items() if k.startswith("creature/"))
        heads = sum(stack["count"] for stack in log["end"]["army"])
        special = specialty.get(run.get("hero"), {}).get("creature")
        for stack in log["end"]["army"]:
            dealt = damage.get("creature/" + stack["id"], 0)
            mark = "*" if special and base_of.get(stack["id"], stack["id"]) == base_of.get(special, special) else ""
            shares[(stack["tier"], stack["id"])].append(
                "%d/%d%s" % (percent(dealt, by_creatures), percent(stack["count"], heads), mark))
    hated = collections.defaultdict(lambda: [0, 0.0, 0.0])
    for run in runs:
        log = run.get("log") or {}
        for name, entry in log.get("enemy_abilities", {}).get("hatred", {}).items():
            hated[name][0] += entry["blows"]
            hated[name][1] += entry["damage"]
            hated[name][2] = entry["mult"]
    if hated:
        print("\n=== Hatred, all runs: creature, its multiplier, damage added, blows")
        for name, (blows, damage, mult) in sorted(hated.items(), key=lambda kv: -kv[1][1]):
            print("  %-20s x%s %6d %5d" % (name, mult, damage, blows))
    # What leaves an effect is counted apart from the tally: `landed` on the Hero, `landed_creatures`
    # on their creatures. Older logs lack some of the three.
    counted = collections.defaultdict(lambda: {"creatures": 0, "times": 0, "amount": 0.0, "hero": 0, "army": 0, "runs": 0})
    for run in runs:
        abilities = (run.get("log") or {}).get("enemy_abilities") or {}
        tally = abilities.get("tally") or {}
        on_hero = abilities.get("landed") or {}
        on_army = abilities.get("landed_creatures") or {}
        for name, entry in tally.items():
            for key in ("creatures", "times", "amount"):
                counted[name][key] += entry[key]
        for name, count in on_hero.items():
            counted[name]["hero"] += count
        for name, count in on_army.items():
            counted[name]["army"] += count
        for name in {*tally, *on_hero, *on_army}:
            counted[name]["runs"] += 1
    if counted:
        print("\n=== Enemy abilities, all runs: creatures with it, times it did something, how much,"
              " landings on the Hero and on their creatures, runs it was in")
        print("    (how much: Hit Points added to blows, healed, taken or kept off; mana; spells ended; creatures struck."
              " - for an ability that only leaves an effect: see its landings)")
        print("  %-26s %8s %6s %8s %6s %9s %4s" % ("", "with it", "times", "how much", "Hero", "creatures", "runs"))
        for name, row in sorted(counted.items(), key=lambda kv: (-max(kv[1]["times"], kv[1]["hero"] + kv[1]["army"]), kv[0])):
            only_lands = not row["times"] and row["hero"] + row["army"]
            print("  %-26s %8d %6s %8s %6d %9d %4d" % (name, row["creatures"], "-" if only_lands else row["times"],
                  "-" if only_lands else "%d" % row["amount"], row["hero"], row["army"], row["runs"]))
    print("\n=== Taken when offered against something else (taken/offered)")
    for name, count in sorted(offered.items(), key=lambda kv: (-taken[kv[0]] / kv[1], -kv[1])):
        print("  %-24s %2d/%2d" % (short(name), taken[name], count))
    print("\n=== The Hero's creatures: % of the army's damage / % of its heads at the end, a pair per run"
          " (* the Hero is its specialist)")
    for (tier, name), pairs in sorted(shares.items()):
        print("  %d %-20s %s" % (tier, name, "  ".join(pairs)))


def spell_damage(runs):
    """Prints a line per spell per run whose Hero cast it and dealt damage with it: the spell's level at
    the end, casts, Spell Points, damage per cast and per Spell Point, the same with
    overkill added, and its share of the run's damage; * when the Hero is the spell's
    specialist. Never averaged over runs."""
    specialty = specialties()
    rows = []
    for index, run in enumerate(runs):
        damage = run.get("damage") or {}
        excess = run.get("excess_damage") or {}
        total = sum(damage.values())
        log = run.get("log") or {}
        casts = log.get("casts") or {}
        levels = (log.get("end") or {}).get("spells") or {}
        for source, amount in damage.items():
            if not source.startswith("spell/") or not amount:
                continue
            spell = short(source)
            cast = casts.get(spell) or {}
            count, mana = cast.get("casts", 0), cast.get("mana", 0)
            if not count:  # a scroll's or a creature's spell: nothing to set its damage against
                continue
            whole = amount + excess.get(source, 0)
            rows.append((spell, index, "%-18s %3d %-14s %-15s %3s %5d %6d %8s %6s %8s %6s %4d%%%s" % (
                spell, index, run.get("hero"), difficulty_label(run),
                "L%d" % levels[spell] if spell in levels else "-", count, mana,
                "%d" % (amount / count) if count else "-", "%.1f" % (amount / mana) if mana else "-",
                "%d" % (whole / count) if count else "-", "%.1f" % (whole / mana) if mana else "-",
                percent(amount, total), " *" if specialty.get(run.get("hero"), {}).get("spell") == spell else "")))
    print("\n=== Spells that deal damage, a line per run (* the Hero is its specialist; casts and Spell Points are"
          " the Hero's own casts, damage is from every source of the spell)")
    print("  %-18s %3s %-14s %-15s %3s %5s %6s %8s %6s %8s %6s %5s" % (
        "spell", "run", "hero", "difficulty", "lvl", "casts", "SP", "dmg/cast", "dmg/SP", "+over/c", "+o/SP", "share"))
    for _, _, line in sorted(rows):
        print("  " + line)


def month_bosses(runs):
    """Prints, by difficulty (Impossible+N pooled apart from plain) and Month, the
    seconds the slain Month bosses lived, their median and how many were not slain,
    beside the seconds the data gives, and what set their Hit Points (log format 13 on)."""
    groups = collections.defaultdict(lambda: ([], [0], collections.Counter()))
    for run in runs:
        log = run.get("log") or {}
        group = difficulty_id(run) + ("+" if plus_of(run) else "")
        for boss in log.get("bosses") or []:
            month = (int(boss.get("day", 1)) + DAYS_PER_MONTH - 1) // DAYS_PER_MONTH
            lived, alive, rules = groups[(group, month)]
            if boss.get("rule"):
                rules[boss["rule"]] += 1
            if boss.get("slain"):
                lived.append(boss.get("lived", 0))
            else:
                alive[0] += 1
    print("\n=== Month bosses: seconds the slain ones lived, their median, not slain; data's boss_seconds")
    order = {name: at for at, name in enumerate(DIFFICULTIES)}
    for (group, month), (lived, alive, rules) in sorted(groups.items(), key=lambda kv: (
            order.get(kv[0][0].rstrip("+"), 99), kv[0][0], kv[0][1])):
        wanted = life_seconds("boss", group.rstrip("+"), month)
        print("  %-12s Month %d: %s; median %s, not slain %d; data %s%s" % (
            group, month, " ".join("%.0f" % s for s in sorted(lived)) or "none",
            "%.0f s" % statistics.median(lived) if lived else "-", alive[0],
            "-" if wanted is None else "%s s" % wanted, rules_text(rules)))


def hero_base_speed():
    """The Hero's base speed in data/balance.json (stats.base.move_speed), or None."""
    try:
        return float(balance()["stats"]["base"]["move_speed"])
    except (ValueError, KeyError, TypeError):
        return None


def mini_bosses(runs):
    """Prints, by difficulty (Impossible+N pooled apart from plain), Month and speed
    (slower than the Hero's base speed or not), how many mini bosses came, the
    seconds the slain ones lived (median and longest) and how many lived on, beside
    data/balance.json's enemies.life.mini_boss_seconds, and what set their Hit Points
    (log format 13 on). Log format 12 on."""
    hero = hero_base_speed()
    groups = collections.defaultdict(lambda: ([], [0], collections.Counter()))
    for run in runs:
        log = run.get("log") or {}
        group = difficulty_id(run) + ("+" if plus_of(run) else "")
        for boss in log.get("mini_bosses") or []:
            month = (int(boss.get("day", 1)) + DAYS_PER_MONTH - 1) // DAYS_PER_MONTH
            slow = hero is not None and float(boss.get("speed", 0)) < hero
            lived, alive, rules = groups[(group, month, "slow" if slow else "fast")]
            if boss.get("rule"):
                rules[boss["rule"]] += 1
            if boss.get("slain"):
                lived.append(boss.get("lived", 0))
            else:
                alive[0] += 1
    print("\n=== Mini bosses (log format 12 on): slow = below the Hero's base speed (%s);"
          " came, seconds the slain ones lived (median, longest), not slain; data's mini_boss_seconds"
          % ("-" if hero is None else "%.0f" % hero))
    order = {name: at for at, name in enumerate(DIFFICULTIES)}
    for (group, month, speed), (lived, alive, rules) in sorted(groups.items(), key=lambda kv: (
            order.get(kv[0][0].rstrip("+"), 99), kv[0][0], kv[0][1], kv[0][2] != "slow")):
        data = life_seconds("mini_boss", group.rstrip("+"), month)
        print("  %-12s Month %d %-4s: came %3d; median %s, longest %s, not slain %d; data %s%s" % (
            group, month, speed, len(lived) + alive[0],
            "%.0f s" % statistics.median(lived) if lived else "-",
            "%.0f s" % max(lived) if lived else "-", alive[0], "-" if data is None else "%s s" % data,
            rules_text(rules)))


def threats(runs, min_came=MIN_CAME, ranked_shown=None):
    """Enemy creatures by kind over every run whose log counts them (format 7 on):
    how many came and died, what they did to the Hero by contact, shot and
    collision, and that per 100 come, the line between dealers and fodder."""
    came, slain = collections.Counter(), collections.Counter()
    hurt = collections.defaultdict(collections.Counter)
    counted = 0
    for run in runs:
        log = run.get("log") or {}
        if "spawned" not in log:
            continue
        counted += 1
        came.update(log["spawned"])
        slain.update(log.get("slain", {}))
        for source, entry in log.get("hurt", {}).items():
            how, _, creature = source.partition("/")
            if creature and how in ("contact", "shot", "collision"):
                hurt[creature][how] += entry["damage"]
    print("\n=== Enemy creatures over %d run(s) with counts (log format 7 on), most harm per 100 come first;"
          " %d or more come to be ranked" % (counted, min_came))
    if not counted:
        return
    names = set(came) | set(hurt)
    harm = {name: sum(hurt[name].values()) for name in names}
    total = sum(harm.values())

    def row(name):
        per = harm[name] * 100 / came[name] if came[name] else 0
        print("  %-28s %7d %7d %8d %8d %8d %9d %5d%%" % (name, came[name], slain[name], hurt[name]["contact"],
                                                        hurt[name]["shot"], hurt[name]["collision"], per,
                                                        percent(harm[name], total)))
    print("  %-28s %7s %7s %8s %8s %8s %9s %6s" % (
        "creature/kind", "came", "slain", "contact", "shot", "crowd", "per 100", "share"))
    ranked = [name for name in names if came[name] >= min_came]
    few = [name for name in names if came[name] < min_came]
    for name in sorted(ranked, key=lambda name: (-harm[name] / came[name], name))[:ranked_shown]:
        row(name)
    if ranked_shown is not None and len(ranked) > ranked_shown:
        print("  and %d kinds more that did less" % (len(ranked) - ranked_shown))
    if few and ranked_shown is None:
        print("  fewer than %d come, too few to rank: %d kinds, %d%% of the harm; the most harm first" % (
            min_came, len(few), percent(sum(harm[name] for name in few), total)))
        for name in sorted(few, key=lambda name: (-harm[name], name))[:FEW_SHOWN]:
            row(name)


def main():
    """Reads the exports named on the command line and prints the report."""
    paths, min_came = list(sys.argv[1:]), MIN_CAME
    if "--help" in paths or "-h" in paths:
        print(__doc__)
        return
    if "--min-came" in paths:
        at = paths.index("--min-came")
        min_came = int(paths[at + 1])
        del paths[at:at + 2]
    flags = {flag for flag in paths if flag in ("--targets", "--calibrate", "--brief")}
    paths = [path for path in paths if path not in flags]
    if not paths:
        sys.exit(__doc__)
    if flags - {"--brief"}:
        targets_report(without_console(load(paths, quiet=True)), "--calibrate" in flags)
        return
    runs = without_console(load(paths))
    logged = [run for run in runs if run.get("log")]
    print("%d runs, %d with a log" % (len(runs), len(logged)))
    brief = "--brief" in flags
    for index, run in enumerate(runs):
        (one_run_brief if brief else one_run)(index, run)
    tallies(runs)
    threats(runs, min_came, BRIEF_KINDS if brief else None)
    spell_damage(runs)
    month_bosses(runs)
    mini_bosses(runs)


if __name__ == "__main__":
    main()
