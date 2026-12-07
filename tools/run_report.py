"""A short report of exported run data (RunExport's runs-*.json), for balancing.

    python -I tools/run_report.py .runs/runs-2026-12-03_00-59-20.json [more files] [--min-came 20]

Prints one block per run that has a log, then tallies over all of them: which
skills were taken when offered (offers passed by a reroll or banish count as
offered), each creature's share of the army's damage
beside its share of the army's heads, and the enemy creatures by kind with what
they did to the Hero per 100 come (log format 7 on): dealers first, fodder last;
kinds fewer than --min-came come (default 20) are listed apart, by total harm. Runs are told apart by when they started,
so the same run in two files counts once. Runs on different game versions or
difficulties are listed together but named, never averaged.
"""

import collections
import json
import sys

MIN_CAME = 20  # an enemy kind is ranked by harm per 100 come only when this many came
FEW_SHOWN = 10  # how many of the kinds too few to rank are listed


def percent(part, whole):
    """part as a whole percentage of whole, 0 for nothing."""
    return round(100 * part / whole) if whole else 0


def short(name):
    """A source without its kind: "spell/magic_arrow" as "magic_arrow"."""
    return name.split("/", 1)[-1]


def load(paths):
    """The runs of every export, each run once though it is in more than one."""
    runs, seen = [], set()
    for path in paths:
        with open(path, encoding="utf-8") as file:
            data = json.load(file)
        print("%s: player %s, game %s, exported %s, %d runs, %d High Scores" % (
            path, data.get("player", "unknown"), data.get("game_version"), data.get("exported"), len(data["runs"]),
            len(data.get("high_scores", []))))
        for run in data["runs"]:
            key = (run.get("player", data.get("player")), run.get("log", {}).get("started"), run.get("seed"),
                   run.get("hero"))
            if key not in seen:
                seen.add(key)
                runs.append(run)
    return runs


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
    print(" weeks (kills/experience/hurt/dealt): " + " | ".join("%d: %d/%d/%d/%d" % (
        w["week"], w["kills"], w["experience"], w["hurt"], sum(w["dealt"].values())) for w in log["weeks"]))
    days = log["days"]
    print(" each 7th Day (level/army/most enemies/Hit Points %/gold): " + " ".join("%d: %d/%d/%d/%d/%d" % (
        d["day"], d["level"], d["army"], d["enemies_peak"], percent(d["hit_points"], d["max_hit_points"]), d["gold"])
        for d in days if d["day"] % 7 == 0 or d is days[-1]))
    low_key = "hit_points_low" if "hit_points_low" in days[0] else "hit_points"
    low = min(days, key=lambda d: d[low_key] / d["max_hit_points"])
    print(" lowest Hit Points (%s): %d%% on Day %d; most enemies %d; lowest fps %d" % (
        "in a Day" if low_key == "hit_points_low" else "as a Day ended", percent(low[low_key], low["max_hit_points"]),
        low["day"], log["peak_enemies"], min(d["fps_low"] for d in days)))
    jumps = ["Day %d: %d>%d" % (b["day"], a["level"], b["level"])
             for a, b in zip(days, days[1:]) if b["level"] - a["level"] >= 4]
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


def tallies(runs):
    """Prints how often each choice was taken when offered against another, and what share
    of the army's damage each creature dealt."""
    offered, taken = collections.Counter(), collections.Counter()
    shares = collections.defaultdict(list)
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
        for stack in log["end"]["army"]:
            dealt = damage.get("creature/" + stack["id"], 0)
            shares[(stack["tier"], stack["id"])].append(
                "%d/%d" % (percent(dealt, by_creatures), percent(stack["count"], heads)))
    print("\n=== Taken when offered against something else (taken/offered)")
    for name, count in sorted(offered.items(), key=lambda kv: (-taken[kv[0]] / kv[1], -kv[1])):
        print("  %-24s %2d/%2d" % (short(name), taken[name], count))
    print("\n=== The Hero's creatures: % of the army's damage / % of its heads at the end, a pair per run")
    for (tier, name), pairs in sorted(shares.items()):
        print("  %d %-20s %s" % (tier, name, "  ".join(pairs)))


def threats(runs, min_came=MIN_CAME):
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
    for name in sorted(ranked, key=lambda name: (-harm[name] / came[name], name)):
        row(name)
    if few:
        print("  fewer than %d come, too few to rank: %d kinds, %d%% of the harm; the most harm first" % (
            min_came, len(few), percent(sum(harm[name] for name in few), total)))
        for name in sorted(few, key=lambda name: (-harm[name], name))[:FEW_SHOWN]:
            row(name)


def main():
    """Reads the exports named on the command line and prints the report."""
    paths, min_came = list(sys.argv[1:]), MIN_CAME
    if "--min-came" in paths:
        at = paths.index("--min-came")
        min_came = int(paths[at + 1])
        del paths[at:at + 2]
    if not paths:
        sys.exit(__doc__)
    runs = load(paths)
    logged = [run for run in runs if run.get("log")]
    print("%d runs, %d with a log" % (len(runs), len(logged)))
    for index, run in enumerate(runs):
        one_run(index, run)
    tallies(runs)
    threats(runs, min_came)


if __name__ == "__main__":
    main()
