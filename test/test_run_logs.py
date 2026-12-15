"""tools/run_logs.py merges exports: each run once, pruned, filtered and sorted, in a
file tools/run_report.py still reads."""
import contextlib
import copy
import io
import json
import sys
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO / "tools"))

import run_logs  # noqa: E402
import run_report  # noqa: E402

OLD_RUNS = REPO / "test" / "fixtures" / "runs" / "old-runs.json"


class MergedRuns(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.dir = Path(self.folder.name)
        data = json.loads(OLD_RUNS.read_text(encoding="utf-8"))
        older = dict(copy.deepcopy(data), player="aaaa", exported="2026-12-01T00:00:00")
        newer = dict(copy.deepcopy(data), player="aaaa", exported="2026-12-02T00:00:00")
        other = dict(copy.deepcopy(data), player="bbbb", exported="2026-12-01T00:00:00")
        for name, export in (("runs-1.json", older), ("runs-2.json", newer), ("runs-3.json", other)):
            (self.dir / name).write_text(json.dumps(export), encoding="utf-8")
        self.count = len(data["runs"])

    def tearDown(self):
        self.folder.cleanup()

    def merge(self, *flags):
        with contextlib.redirect_stdout(io.StringIO()):
            return run_logs.main([str(self.dir), *flags])

    def test_each_run_once_per_player_from_the_newest_export(self):
        merged = self.merge()
        self.assertEqual(len(merged["runs"]), 2 * self.count, "the same runs, two players")
        mine = [run for run in merged["runs"] if run["player"] == "aaaa"]
        self.assertTrue(all(run["export"] == "runs-2.json" for run in mine))
        self.assertEqual(sorted(merged["players"]), ["aaaa", "bbbb"])

    def test_pruned_days_and_history(self):
        merged = self.merge("--days-every", "7")
        for run in merged["runs"]:
            if run.get("log"):
                self.assertNotIn("history", run)
                self.assertLessEqual(len(run["log"].get("days", [])), 2)
            else:
                self.assertIn("history", run, "a run without a log keeps its history")
        self.assertTrue(all("days" not in (run.get("log") or {}) for run in self.merge("--days-every", "0")["runs"]))

    def test_filters_and_sort(self):
        merged = self.merge("--player", "aaaa", "--min-format", "5", "--sort", "version", "--ascending")
        formats = [run["log"]["format"] for run in merged["runs"]]
        self.assertTrue(formats and min(formats) >= 5)
        versions = [run_logs.version_key(run_logs.run_version(run)) for run in merged["runs"]]
        self.assertEqual(versions, sorted(versions))
        self.assertEqual(merged["players"], ["aaaa"])

    def test_new_skips_the_runs_seen(self):
        seen = str(self.dir / "seen.json")
        first = self.merge("--new", "--seen", seen, "--mark-seen", "--player", "aaaa")
        self.assertEqual(len(first["runs"]), self.count, "nothing seen yet: every run")
        self.assertEqual(len(self.merge("--new", "--seen", seen, "--player", "aaaa")["runs"]), 0,
                         "the runs marked are skipped next time")
        self.assertEqual(len(self.merge("--new", "--seen", seen)["runs"]), self.count, "another player's still come")
        self.assertEqual(len(self.merge("--seen", seen, "--player", "aaaa")["runs"]), self.count,
                         "without --new the seen list changes nothing")

    def test_days_kept_as_the_game_keeps_them(self):
        days = [{"day": day, "hit_points_low": 20.0 if day == 20 else 80.0, "max_hit_points": 100.0}
                for day in range(1, 61)]
        kept = [d["day"] for d in run_logs.kept_days(days)]
        self.assertEqual(kept, [1, 2, 3, 4, 5, 6, 7, 14, 20, 21, 28] + list(range(33, 61)))
        self.assertEqual(run_logs.kept_days(run_logs.kept_days(days)), run_logs.kept_days(days),
                         "a log of format 11 is cut no further")

    def test_version_order_is_numeric(self):
        self.assertLess(run_logs.version_key("0.5.9"), run_logs.version_key("0.5.14"))

    def test_report_reads_the_merged_file_and_merges_skip_it(self):
        out = self.dir / "runs-merged.json"
        self.merge("--out", str(out))
        text = io.StringIO()
        argv = sys.argv
        sys.argv = ["run_report.py", str(out)]
        try:
            with contextlib.redirect_stdout(text):
                run_report.main()
        finally:
            sys.argv = argv
        logged = 2 * sum("log" in run for run in json.loads(OLD_RUNS.read_text(encoding="utf-8"))["runs"])
        self.assertIn("%d runs, %d with a log" % (2 * self.count, logged), text.getvalue())
        with contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(len(self.merge()["runs"]), 2 * self.count, "the merged file is not read again")


if __name__ == "__main__":
    unittest.main()
