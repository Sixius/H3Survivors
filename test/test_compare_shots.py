"""tools/compare_shots.py finds where two pictures differ."""
import sys
import unittest
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "tools"))

import compare_shots  # noqa: E402


class ChangedBox(unittest.TestCase):
    def box(self, before, after):
        """The box for a 20 x 20 picture of one colour with a 4 x 4 patch of another."""
        old = Image.new("RGB", (20, 20), before)
        new = old.copy()
        new.paste(after, (5, 6, 9, 10))
        return compare_shots.changed_box(old, new)

    def test_a_change_of_one_colour_channel_is_seen(self):
        self.assertEqual(self.box((0, 0, 0), (0, 0, 70)), (5, 6, 9, 10), "blue")
        self.assertEqual(self.box((200, 180, 60), (200, 180, 125)), (5, 6, 9, 10), "yellow")

    def test_a_few_steps_count_as_the_same(self):
        self.assertIsNone(self.box((100, 100, 100), (108, 100, 92)))


if __name__ == "__main__":
    unittest.main()
