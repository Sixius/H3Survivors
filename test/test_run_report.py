"""tools/run_report.py reads runs saved by every earlier game version: each
RunLog format, a run given up, and a run from before the log existed."""
import contextlib
import io
import json
import sys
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


if __name__ == "__main__":
    unittest.main()
