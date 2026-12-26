"""tools/run_report.py reads runs saved by every earlier game version: each
RunLog format, a run given up, and a run from before the log existed."""
import contextlib
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO / "tools"))

import run_report  # noqa: E402

OLD_RUNS = REPO / "test" / "fixtures" / "runs" / "old-runs.json"


class OldRuns(unittest.TestCase):
    def report(self) -> str:
        out = io.StringIO()
        argv = sys.argv
        sys.argv = ["run_report.py", str(OLD_RUNS)]
        try:
            with contextlib.redirect_stdout(out):
                run_report.main()
        finally:
            sys.argv = argv
        return out.getvalue()

    def test_every_log_format_is_reported(self):
        runs = json.loads(OLD_RUNS.read_text(encoding="utf-8"))["runs"]
        formats = {run["log"]["format"] for run in runs if "log" in run}
        self.assertTrue(set(range(1, 8)) <= formats, "a run of each format 1-7: %s" % sorted(formats))
        text = self.report()
        self.assertIn("%d runs, %d with a log" % (len(runs), sum("log" in run for run in runs)), text)
        for run in runs:
            self.assertIn(": %s, " % run["hero"], text)

    def test_brief_is_a_few_lines_a_run(self):
        out = io.StringIO()
        argv = sys.argv
        sys.argv = ["run_report.py", str(OLD_RUNS), "--brief"]
        try:
            with contextlib.redirect_stdout(out):
                run_report.main()
        finally:
            sys.argv = argv
        brief, full = out.getvalue(), self.report()
        runs = json.loads(OLD_RUNS.read_text(encoding="utf-8"))["runs"]
        for run in runs:
            self.assertIn(": %s, " % run["hero"], brief)
        self.assertIn("hurt each Week:", brief)
        self.assertLess(len(brief), len(full) / 2, "much shorter than the whole report")

    def test_pandora_only_where_the_log_has_it(self):
        self.assertEqual(self.report().count("Pandora's Box opened on Day 5"), 2, "formats 6 and 7")

    def test_enemy_creatures_by_harm_per_100_come(self):
        text = self.report()
        table = text[text.index("=== Enemy creatures"):]
        self.assertIn("over 1 run(s)", table, "only the run that counts its creatures")
        ranked, few = table.split("too few to rank")
        rows = [line.split()[0] for line in ranked.splitlines()[2:-1] if line.strip()]
        self.assertEqual(rows, ["gnoll", "peasant"], "the most harm for each one come first, fodder last")
        self.assertIn("gnoll_marauder/boss", few, "1 come is too few to rank")
        self.assertNotIn("gnoll_marauder/boss", ranked)


def format_9(run):
    """A copy of a format 7 run with what log format 9 adds."""
    run = json.loads(json.dumps(run))
    log = run["log"]
    log["format"] = 9
    log["siege_fight"] = {"day": 30, "seconds": 320.0, "garrison": 12, "garrison_value": 5400, "top_level": 5,
                          "near_seconds": 41.5, "hero_hurt": 22.0, "taken": True, "took": 60.0, "taken_day": 36}
    log["bank_fights"] = [{"bank": "crypt", "level": 2, "day": 12, "seconds": 130.0, "guards": 4, "guard_value": 900,
                           "awake_seconds": 15.0, "hero_hurt": 8.0, "beaten": True, "took": 18.0}]
    log["slowed"] = {"all": {"seconds": 30.0, "average": 0.25}, "molasses": {"seconds": 28.0, "average": 0.2},
                     "effects": {"seconds": 4.0, "average": 0.3}, "most": 0.55}
    log["mana"] = {"regenerated": 900.0, "wasted": 300.0, "wasted_by": {"bless": 300.0}}
    for week in log["weeks"]:
        week.update({"slowed_seconds": 2.0, "slowed_average": 0.2, "held_average": 1.5, "held_peak": 4,
                     "alive_at_end": 40, "heads_at_end": 55})
    return run


class Format9AndTargets(unittest.TestCase):
    def setUp(self):
        runs = json.loads(OLD_RUNS.read_text(encoding="utf-8"))["runs"]
        self.seven = next(run for run in runs if run.get("log", {}).get("format") == 7)
        self.folder = tempfile.TemporaryDirectory()

    def tearDown(self):
        self.folder.cleanup()

    def write(self, name, data):
        (Path(self.folder.name) / name).write_text(json.dumps(data), encoding="utf-8")
        return str(Path(self.folder.name) / name)

    def run_report(self, *args):
        out = io.StringIO()
        argv = sys.argv
        sys.argv = ["run_report.py", *args]
        try:
            with contextlib.redirect_stdout(out):
                run_report.main()
        finally:
            sys.argv = argv
        return out.getvalue()

    def test_format_9_is_reported(self):
        text = self.run_report(self.write("runs.json", {"player": "x", "runs": [format_9(self.seven)]}))
        self.assertIn("siege: woke Day 30, 12 defenders worth 5400", text)
        self.assertIn("crypt L2 worth 900", text)
        self.assertIn("slowed by enemies: 30 s at 25% on average (most 55%)", text)
        self.assertIn("mana: 900 regenerated, 300 lost on full meters: bless 300", text)

    def test_targets_tell_the_bot_and_the_players_apart(self):
        good = json.loads((REPO / "data" / "balance.json").read_text(encoding="utf-8"))["targets"]["good_players"][0]
        player, bot = format_9(self.seven), format_9(self.seven)
        player["difficulty"] = bot["difficulty"] = "Hard"
        bot["victory"] = not player.get("victory")
        self.write("good.json", {"player": good, "runs": [player]})
        self.write("bot.json", {"player": "bot", "bot": {"town": "half"}, "runs": [bot]})
        text = self.run_report(self.folder.name, "--targets", "--calibrate")
        hard = text[text.index("=== Hard"):text.index("=== Expert")]
        self.assertIn("good players", hard)
        self.assertIn("bot, half Town", hard)
        self.assertIn("hard       wins", text)
        self.assertIn("suggested targets.by_difficulty.hard.bot", text)

    def bot_run(self, difficulty, lowest):
        """A won bot run from a new Town whose Hero fell to that share of Hit Points on Day 1 only."""
        run = format_9(self.seven)
        run["difficulty"], run["victory"] = difficulty, True
        for day in run["log"]["days"]:
            day["max_hit_points"], day["hit_points"], day["hit_points_low"] = 100, 100, 100
        run["log"]["days"][0]["hit_points_low"] = 100 * lowest
        return run

    def test_the_bot_is_counted_at_the_threshold_printed(self):
        target = run_report.balance()["targets"]["by_difficulty"]["normal"]
        moved = run_report.bot_target(target)["low_hit_points"]
        self.assertLess(moved, target["low_hit_points"], "the bot's gap moves it down on Normal")
        for lowest, runs in ((moved + 0.05, 0), (moved - 0.05, 1)):
            self.write("bot.json", {"player": "bot", "bot": {"town": "new"}, "runs": [self.bot_run("Normal", lowest)]})
            self.assertIn("below %d%% in %d runs" % (100 * moved, runs), self.run_report(self.folder.name, "--targets"))

    def test_bot_runs_started_in_the_same_second_all_count(self):
        """The bot plays several at once: the same seed and Hero on two difficulties, or from two Towns."""
        hard, expert, built = (self.bot_run(name, 0.5) for name in ("Hard", "Expert", "Hard"))
        built["days"] = hard["days"] - 1
        names = ("hard.json", "expert.json", "built.json", "hard-again.json")
        for name, run in zip(names, (hard, expert, built, hard)):
            self.write(name, {"player": "bot", "bot": {"town": "half"}, "runs": [run]})
        self.assertEqual(3, len(run_report.load([self.folder.name], quiet=True)), "the same run in two files is one")

    def test_impossible_plus_runs_are_not_counted_as_impossible(self):
        plain, plus = self.bot_run("Impossible", 0.5), self.bot_run("Impossible+5", 0.5)
        plus["log"]["settings"]["impossible_plus"] = 5
        plus["seed"] = 5
        plus["victory"] = False
        self.write("bot.json", {"player": "bot", "bot": {"town": "built"}, "runs": [plain, plus]})
        text = self.run_report(self.folder.name, "--targets")
        self.assertIn("1 Impossible+N run(s) left out", text)
        self.assertRegex(text, r"bot, built Town +1 runs")

    def test_a_tier_left_set_does_not_make_a_hard_run_impossible_plus(self):
        run = self.bot_run("Hard", 0.5)
        run["log"]["settings"]["impossible_plus"] = 3
        self.assertEqual(0, run_report.plus_of(run))

    def test_a_gap_without_won_runs_is_not_suggested(self):
        good = run_report.balance()["targets"]["good_players"][0]
        player, bot = self.bot_run("Hard", 0.5), self.bot_run("Hard", 0.5)
        bot["victory"] = False
        self.write("good.json", {"player": good, "runs": [player]})
        self.write("bot.json", {"player": "bot", "bot": {"town": "half"}, "runs": [bot]})
        text = self.run_report(self.folder.name, "--targets", "--calibrate")
        self.assertIn("lowest Hit Points when won not measured", text)
        self.assertNotIn("lowest_gap", text)

    def test_runs_played_with_the_debug_console_are_left_out(self):
        plain, typed = format_9(self.seven), format_9(self.seven)
        plain["log"]["console"] = []
        typed["seed"], typed["log"]["console"] = 5, ["set_day", "give_spell"]
        self.write("runs.json", {"player": "x", "runs": [plain, typed]})
        text = self.run_report(self.folder.name)
        said = "1 run(s) left out, played with the debug console: give_spell, set_day"
        self.assertIn(said, text)
        self.assertIn("1 runs, 1 with a log", text)
        self.assertIn(said, self.run_report(self.folder.name, "--targets"))
        self.write("runs.json", {"player": "x", "runs": [plain, format_9(self.seven)]})
        self.assertNotIn("debug console", self.run_report(self.folder.name))

    def test_other_json_in_the_folder_is_left_out(self):
        self.write("seen.json", ["a run"])
        self.write("runs.json", {"player": "x", "runs": [format_9(self.seven)]})
        self.assertIn("seen.json: holds no runs", self.run_report(self.folder.name))


class NewTallies(unittest.TestCase):
    """Gains line, spells that deal damage, Month bosses and the creature specialist's mark."""

    def setUp(self):
        runs = json.loads(OLD_RUNS.read_text(encoding="utf-8"))["runs"]
        self.seven = next(run for run in runs if run.get("log", {}).get("format") == 7)
        self.folder = tempfile.TemporaryDirectory()

    def tearDown(self):
        self.folder.cleanup()

    def report(self, runs, *flags):
        path = Path(self.folder.name) / "runs.json"
        path.write_text(json.dumps({"player": "x", "runs": runs}), encoding="utf-8")
        out = io.StringIO()
        argv = sys.argv
        sys.argv = ["run_report.py", str(path), *flags]
        try:
            with contextlib.redirect_stdout(out):
                run_report.main()
        finally:
            sys.argv = argv
        return out.getvalue()

    def specialists(self):
        heroes = json.loads((REPO / "data" / "heroes.json").read_text(encoding="utf-8"))["heroes"]
        spell = next(h for h in heroes if "spell" in (h.get("specialty") or {}))
        creature = next(h for h in heroes if "creature" in (h.get("specialty") or {}))
        return spell, creature

    def runs(self):
        spell_hero, creature_hero = self.specialists()
        spell = spell_hero["specialty"]["spell"]
        upgraded = run_report.upgrades()
        upgrade = next(k for k, v in upgraded.items() if v == creature_hero["specialty"]["creature"] and k != v)
        one = json.loads(json.dumps(self.seven))
        one["hero"] = spell_hero["id"]
        one["difficulty"] = "Impossible"
        one["damage"] = {"spell/" + spell: 1000.0, "creature/x": 1000.0, "spell/other": 0.0}
        one["excess_damage"] = {"spell/" + spell: 500.0}
        one["log"]["casts"] = {spell: {"casts": 10, "mana": 200, "full_seconds": 0}}
        one["log"]["end"]["spells"] = {spell: 3}
        one["log"]["settings"]["impossible_plus"] = 0
        one["log"]["bosses"] = [{"day": 22, "id": "a", "hit_points": 1, "lived": 12.0, "hero_hurt": 0, "slain": True},
                                {"day": 50, "id": "b", "hit_points": 1, "lived": 90.0, "hero_hurt": 0, "slain": False}]
        one["mines_captured"] = 3
        one["mine_bonus"] = {"gold": 0, "ore": 7}
        one["scrolls_read"] = 2
        one["log"]["end"]["skills"] = {"eagle_eye": 2}
        two = json.loads(json.dumps(self.seven))
        two["hero"] = creature_hero["id"]
        two["difficulty"] = "Impossible+5"
        two["log"]["settings"]["impossible_plus"] = 5
        two["log"]["end"]["army"] = [{"id": upgrade, "tier": 3, "count": 10}]
        two["damage"] = {"creature/" + upgrade: 100.0}
        two["log"]["bosses"] = [{"day": 10, "id": "c", "hit_points": 1, "lived": 30.0, "hero_hurt": 0, "slain": True,
                                 "rule": "life"}]
        two["raised"] = 4
        return [one, two], spell, upgrade

    def test_new_tallies(self):
        runs, spell, upgrade = self.runs()
        for flags in ((), ("--brief",)):
            text = self.report(runs, *flags)
            self.assertIn("mines captured 3, mines added at the end ore 7; scrolls read 2, Eagle Eye 2", text)
            self.assertIn(" raised 4", text)
            table = text[text.index("=== Spells that deal damage"):text.index("=== Month bosses")]
            line = next(row for row in table.splitlines() if row.strip().startswith(spell + " "))
            self.assertEqual(line.split()[1:], ["0", runs[0]["hero"], "impossible", "L3", "10", "200", "100", "5.0",
                                                "150", "7.5", "50%", "*"])
            self.assertNotIn("other", table, "a spell with no damage is left out")
            bosses = text[text.index("=== Month bosses"):]
            self.assertIn("impossible   Month 1: 12; median 12 s, not slain 0; data", bosses)
            self.assertIn("impossible   Month 2: none; median -, not slain 1; data", bosses)
            self.assertIn("impossible+  Month 1: 30; median 30 s, not slain 0", bosses)
            plus_line = next(row for row in bosses.splitlines() if row.strip().startswith("impossible+"))
            self.assertTrue(plus_line.endswith("; Hit Points by life 1"), plus_line)
            self.assertNotIn("Hit Points by", bosses.splitlines()[1])
            self.assertRegex(text, r"%s +100/100\*" % upgrade)

    def test_enemy_abilities_show_what_landed(self):
        runs, _spell, _upgrade = self.runs()
        runs[0]["log"]["enemy_abilities"] = {
            "hatred": {}, "landed": {"curse": 3, "dispel": 2}, "landed_creatures": {"curse": 4, "disease": 1},
            "tally": {"curse": {"creatures": 9, "times": 0, "amount": 0}, "breath": {"creatures": 5, "times": 6, "amount": 7},
                      "dispel": {"creatures": 8, "times": 2, "amount": 5}, "morale": {"creatures": 2, "times": 0, "amount": 0}}}
        # An older log: no tally and nothing on the Hero's creatures.
        runs[1]["log"]["enemy_abilities"] = {"hatred": {}, "landed": {"curse": 1}}
        text = self.report(runs, "--brief")
        table = text[text.index("=== Enemy abilities, all runs"):text.index("=== Taken when offered")]
        rows = {line.split()[0]: line.split()[1:] for line in table.splitlines()[3:] if line.strip()}
        self.assertEqual(rows, {"curse": ["9", "-", "-", "4", "4", "2"], "breath": ["5", "6", "7", "0", "0", "1"],
                                "dispel": ["8", "2", "5", "2", "0", "1"], "disease": ["0", "-", "-", "0", "1", "1"],
                                "morale": ["2", "0", "0", "0", "0", "1"]})
        self.assertEqual(list(rows)[:2], ["curse", "breath"], "what lands counts as much as what is tallied")

    def test_old_runs_and_help(self):
        out = io.StringIO()
        argv = sys.argv
        sys.argv = ["run_report.py", "--help"]
        try:
            with contextlib.redirect_stdout(out):
                run_report.main()
        finally:
            sys.argv = argv
        self.assertIn("--help", out.getvalue())
        runs = json.loads(OLD_RUNS.read_text(encoding="utf-8"))["runs"]
        text = self.report(runs, "--brief")
        self.assertIn("=== Spells that deal damage", text)
        self.assertIn("=== Month bosses", text)


if __name__ == "__main__":
    unittest.main()
