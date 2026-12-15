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


if __name__ == "__main__":
    unittest.main()
