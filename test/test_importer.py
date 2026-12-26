"""Smoke tests for the asset importer, on made-up data (no game files needed).

    python -B -m unittest discover test
"""
import json
import os
import struct
import sys
import tempfile
import unittest
import zlib
from pathlib import Path
from unittest import mock

sys.dont_write_bytecode = True
IMPORTER = Path(__file__).resolve().parent.parent / "tools" / "importer"
sys.path.insert(0, str(IMPORTER))

import audio  # noqa: E402
import converters  # noqa: E402
import import_assets  # noqa: E402
from archives import ArchiveError, open_archive  # noqa: E402
from audio import to_pcm_wav  # noqa: E402
from converters import CONVERTERS, cycle_steps, paint_markers, shadowed, snake_case  # noqa: E402
from converters import _shift_hues, find_puzzle_table  # noqa: E402
from converters import climax_frame, launch_points  # noqa: E402
from images import Def, Image, decode_pcx, pack_sheet, sprite_colors  # noqa: E402
from relettering import Button, reletter  # noqa: E402
import siege_faults  # noqa: E402
import siege_preview  # noqa: E402


def make_def(compression, pixels):
    """A one-frame DEF: a 2x1 rectangle at (1, 1) on a 4x3 canvas."""
    palette = bytearray(768)
    palette[0:3] = bytes((0, 255, 255))  # transparent marker
    palette[24:27] = bytes((10, 20, 30))  # index 8
    head = struct.pack("<IIII", 0x42, 4, 3, 1) + bytes(palette)
    group = struct.pack("<IIII", 0, 1, 0, 0) + b"frame.pcx".ljust(13, b"\0")
    offset = len(head) + len(group) + 4
    frame = struct.pack("<IIIIIIii", len(pixels), compression, 4, 3, 2, 1, 1, 1) + pixels
    return head + group + struct.pack("<I", offset) + frame


class PlayerColors(unittest.TestCase):
    def test_art_in_the_first_players_colour_is_made_for_the_others_too(self):
        jobs = [
            {"type": "image", "id": "ui/frame", "source": "a.pcx", "player_color": 0},
            {"type": "image", "id": "ui/blue", "source": "b.pcx", "player_color": 1},
            {"type": "frames", "def": "k.def", "player_color": 0, "items": {"ui/knob": 0}},
            {"type": "animations", "items": {"ui/stone": {"def": "s.def"}, "ui/flag": {"def": "f.def", "player_color": 0}}},
            {"type": "image", "id": "ui/plain", "source": "c.pcx"},
        ]
        more = import_assets.player_color_jobs(jobs)
        self.assertEqual(len(more), 3 * 7)
        self.assertEqual(more[0], {"type": "image", "id": "ui/frame_player1", "source": "a.pcx", "player_color": 1})
        knobs = [job for job in more if job["type"] == "frames"]
        self.assertEqual(knobs[6]["items"], {"ui/knob_player7": 0})
        self.assertEqual(knobs[6]["player_color"], 7)
        flags = [job for job in more if job["type"] == "animations"]
        self.assertEqual(flags[2]["items"], {"ui/flag_player3": {"def": "f.def", "player_color": 3}})


class LaunchTable(unittest.TestCase):
    """CRANIM.TXT's layout: two heading lines, then a row per creature."""
    ROW = "\t".join(["1.00"] * 4 + ["38", "-65", "36", "-59", "21", "-50"]
                    + ["90.0", "72.0", "45.0", "27.0", "0.0", "-27.0", "-45.0", "-72.0", "-90.0", "0.0", "0.0", "0.0"]
                    + ["0", "7", "Light Crossboman"])
    TABLE = "\r\n".join(["heading", "heading", "pikeman", ROW]).encode("cp1252")

    def test_the_climax_frame_comes_from_its_column(self):
        self.assertEqual(climax_frame(self.TABLE, 1), 7)

    def test_launch_points_are_from_the_anchor(self):
        points = launch_points(self.TABLE, 1, [200, 260])
        self.assertEqual(points["up"], [197 + 38 - 200, 265 - 65 - 260])
        self.assertEqual(points["down"], [197 + 21 - 200, 265 - 50 - 260])


class Archives(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.folder = Path(self.temp.name)

    def write(self, name, data):
        path = self.folder / name
        path.write_bytes(data)
        return path

    def test_lod_plain_and_compressed(self):
        packed = zlib.compress(b"world" * 10)
        data_at = 92 + 2 * 32
        table = struct.pack("<16sIIII", b"A.TXT", data_at, 5, 0, 0)
        table += struct.pack("<16sIIII", b"b.txt", data_at + 5, 50, 0, len(packed))
        head = struct.pack("<4sII", b"LOD\0", 200, 2).ljust(92, b"\0")
        lod = open_archive(self.write("x.lod", head + table + b"hello" + packed))
        self.assertEqual(lod.read("a.txt"), b"hello")
        self.assertEqual(lod.read("B.TXT"), b"world" * 10)

    def test_scrambled_names_are_refused(self):
        head = struct.pack("<4sII", b"LOD\0", 200, 1).ljust(92, b"\0")
        table = struct.pack("<16sIIII", b"\x9f\x18\x01", 124, 0, 0, 0)
        with self.assertRaises(ArchiveError):
            open_archive(self.write("x.lod", head + table))

    def test_snd_and_vid(self):
        snd = struct.pack("<I40sII", 1, b"HIT\0wav", 52, 3) + b"abc"
        self.assertEqual(open_archive(self.write("x.snd", snd)).read("hit.wav"), b"abc")
        vid = struct.pack("<I40sI40sI", 2, b"a.smk", 92, b"b.smk", 94) + b"aabbb"
        archive = open_archive(self.write("x.vid", vid))
        self.assertEqual((archive.read("a.smk"), archive.read("b.smk")), (b"aa", b"bbb"))


    def test_empty_and_cut_short_archives_say_which(self):
        cut = struct.pack("<I40sI40sI", 2, b"a.smk", 92, b"b.smk", 200) + b"aabbb"
        for name, data in (("x.vid", b""), ("x.snd", b""), ("x.lod", b"LOD\0"), ("cut.vid", cut)):
            with self.assertRaisesRegex(ArchiveError, name):
                open_archive(self.write(name, data))

    def test_only_a_required_archive_that_cannot_be_read_stops_the_import(self):
        self.write("main.snd", struct.pack("<I40sII", 1, b"HIT\0wav", 52, 3) + b"abc")
        self.write("extra.vid", b"")
        asset_map = {"music_dir": "Mp3", "install": {"required": ["main.snd"]},
                     "archives": {"sounds": ["main.snd"], "videos": ["extra.vid", "absent.vid"]}}
        game = import_assets.Game(self.folder, asset_map)
        self.assertEqual(game.read("sounds", "hit.wav"), b"abc")
        self.assertFalse(game.has("videos", "a.smk"))
        self.assertEqual(len(game.notes), 1)
        self.assertIn("extra.vid", game.notes[0])
        asset_map["install"]["required"] = ["extra.vid"]
        with self.assertRaises(ArchiveError):
            import_assets.Game(self.folder, asset_map)

    def test_a_short_table_is_one_missing_asset(self):
        class Game:
            def read(self, _kind, _name):
                return b"one\r\ntwo"

        job = {"type": "texts", "id": "text/x", "column": 0, "tables": {"GENRLTXT.TXT": {"quit": 40}}}
        output = import_assets.Output(self.folder)
        tasks = list(CONVERTERS["texts"](Game(), output, job))
        files, missing = import_assets.run_task(tasks, output, 0)
        self.assertEqual((files, missing["id"]), ([], "text/x"))

    def test_a_cut_short_video_is_one_missing_asset(self):
        from smacker import decode_smk
        output = import_assets.Output(self.folder)
        _files, missing = import_assets.run_task([("ui/film", lambda: decode_smk(b"SMK2" + b"\0" * 20))], output, 0)
        self.assertEqual(missing["id"], "ui/film")


class Videos(unittest.TestCase):
    def test_a_smacker_frame_filled_with_one_palette_color(self):
        from smacker import decode_smk
        bits = []

        def put(value, count):
            bits.extend((value >> i) & 1 for i in range(count))

        # The first three trees are left out. The last, of block kinds, is
        # one leaf: "fill two blocks with colour 5".
        put(0, 3)
        put(1, 1)
        for byte in (1 << 2 | 3, 5):
            put(1, 1), put(0, 1), put(byte, 8), put(0, 1)
        for _ in range(3):
            put(0xFFFF, 16)
        put(0, 1), put(0, 1)
        bits.extend([0] * (-len(bits) % 8))
        trees = bytes(sum(bit << i for i, bit in enumerate(bits[at:at + 8])) for at in range(0, len(bits), 8))
        # Colour 5 is set; the rest stay as they were.
        frame = bytes([2, 0x84, 63, 0, 32, 0xFF, 0xFF, 0])
        header = b"SMK2" + struct.pack("<IIIiI", 8, 4, 1, -6666, 0) + struct.pack("<7I", *[0] * 7)
        header += struct.pack("<5I", len(trees), 0, 0, 0, 0) + struct.pack("<7I", *[0] * 7) + struct.pack("<I", 0)
        data = header + struct.pack("<I", len(frame)) + b"" + trees + frame
        frames = decode_smk(data)
        self.assertEqual(len(frames), 1)
        self.assertEqual((frames[0].width, frames[0].height), (8, 4))
        self.assertEqual(bytes(frames[0].pixels), bytes([255, 0, 130, 255]) * 32)


class Images(unittest.TestCase):
    def test_all_def_compressions(self):
        # The same two pixels (palette index 8, then 0) in each encoding.
        encodings = {
            0: bytes((8, 0)),
            1: struct.pack("<I", 4) + bytes((0xFF, 1, 8, 0)),
            2: struct.pack("<H", 2) + bytes((0xE1, 8, 0)),
            3: struct.pack("<H", 2) + bytes((0xE1, 8, 0)),
        }
        for compression, pixels in encodings.items():
            with self.subTest(compression=compression):
                if compression == 3:
                    continue  # needs a width of at least 32, covered below
                sprite = Def(make_def(compression, pixels))
                image = sprite.frame(0, 0, sprite_colors(sprite.palette))
                self.assertEqual((image.width, image.height), (4, 3))
                self.assertEqual(image.bounds(), (1, 1, 2, 2))
                self.assertEqual(bytes(image.pixels[20:24]), bytes((10, 20, 30, 255)))

    def test_compression_3(self):
        width = 32
        data = bytearray(make_def(3, struct.pack("<H", 2) + bytes((0x1F,))))
        frame = len(data) - 32 - 3
        struct.pack_into("<IIIIii", data, frame + 8, width, 1, width, 1, 0, 0)
        sprite = Def(bytes(data))
        self.assertIsNone(sprite.frame(0, 0, sprite_colors(sprite.palette)).bounds())

    def test_pcx_indexed_and_true_color(self):
        palette = bytes((0, 0, 0, 9, 8, 7)).ljust(768, b"\0")
        indexed = decode_pcx(struct.pack("<III", 2, 2, 1) + bytes((1, 0)) + palette)
        self.assertEqual(bytes(indexed.pixels[:4]), bytes((9, 8, 7, 255)))
        color = decode_pcx(struct.pack("<III", 3, 1, 1) + bytes((1, 2, 3)))
        self.assertEqual(bytes(color.pixels), bytes((3, 2, 1, 255)))
        self.assertTrue(color.to_png().startswith(b"\x89PNG"))

    def test_a_pcx_key_color_is_see_through(self):
        palette = bytes((0, 0, 0, 9, 8, 7)).ljust(768, b"\0")
        indexed = decode_pcx(struct.pack("<III", 2, 2, 1) + bytes((1, 0)) + palette, key=bytes((9, 8, 7)))
        self.assertEqual(list(indexed.pixels), [9, 8, 7, 0, 0, 0, 0, 255])
        # Stored blue first. The key's bytes also lie across the first two pixels.
        body = bytes((255, 7, 5, 9, 8, 255, 7, 8, 9))
        color = decode_pcx(struct.pack("<III", 9, 3, 1) + body, key=bytes((9, 8, 7)))
        self.assertEqual(list(color.pixels), [5, 7, 255, 255, 255, 8, 9, 255, 9, 8, 7, 0])

    def test_paste_skips_see_through_pixels_and_what_falls_outside(self):
        base = Image(3, 2, bytearray([1, 1, 1, 255] * 6))
        source = Image(3, 2, bytearray([5, 5, 5, 255, 6, 6, 6, 0, 7, 7, 7, 9] * 2))
        base.paste(source, 1, 1)
        self.assertEqual(list(base.pixels), [1, 1, 1, 255] * 4 + [5, 5, 5, 255, 1, 1, 1, 255])
        base.paste(source, -2, -1)
        self.assertEqual(list(base.pixels[:4]), [7, 7, 7, 9])
        base.paste(source, 3, 0)
        base.paste(source, 0, -2)
        self.assertEqual(list(base.pixels[4:12]), [1, 1, 1, 255] * 2)


class Kitbash(unittest.TestCase):
    def test_a_round_tower_from_flat_stone(self):
        stone = struct.pack("<III", 6 * 6 * 3, 6, 6) + bytes([200] * 6 * 6 * 3)
        written = {}

        class Game:
            def read(self, folder, name):
                return stone

        class Output:
            def write(self, name, data):
                written[name] = data

        steps = [{"do": "stack", "source": "stone.pcx", "boxes": [[0, 0, 6, 2]], "at": [0, 1]},
                 {"do": "shade_round", "columns": [1, 4], "rows": [0, 6], "light": 0, "dark": 0.5},
                 {"do": "round_foot", "columns": [1, 4], "sag": 2},
                 {"do": "erase", "boxes": [[0, 1, 6, 1]]}]
        out = {}
        job = {"items": {"tower": {"size": [6, 6], "steps": steps}}}
        for asset_id, work in CONVERTERS["kitbash"](Game(), Output(), job):
            work()
            out[asset_id] = True
        self.assertEqual(list(out), ["tower"])
        self.assertTrue(written["tower.png"].startswith(b"\x89PNG"))

        # The same steps by hand on an image, to look at the pixels.
        from converters import _KITBASH_STEPS
        image = Image(6, 6)
        source = lambda name: decode_pcx(stone, name, sprite=True)
        for step in steps:
            _KITBASH_STEPS[step["do"]](image, step, source)
        pixel = lambda x, y: list(image.pixels[(y * 6 + x) * 4:(y * 6 + x + 1) * 4])
        self.assertEqual(pixel(2, 0)[3], 0, "the stack starts at its row")
        self.assertEqual(pixel(2, 1)[3], 0, "erased")
        self.assertEqual(pixel(0, 3)[3], 0, "outside the tower's columns")
        self.assertGreater(pixel(2, 3)[0], pixel(1, 3)[0], "the middle faces the light, the side less")
        self.assertEqual(pixel(2, 3)[3], 255)
        self.assertEqual(pixel(2, 5)[3], 255, "the foot is lowest in the middle")
        self.assertEqual(pixel(1, 5)[3], 0, "and rises at the sides")

    def test_water_turned_on_its_side_keeps_level_ripples(self):
        from converters import _KITBASH_STEPS
        # 2x3 true-color picture: column 0 red, column 1 blue; row 2 green.
        rows = [[(255, 0, 0), (0, 0, 255)], [(255, 0, 0), (0, 0, 255)], [(0, 255, 0), (0, 255, 0)]]
        body = bytes(c for row in rows for (r, g, b) in row for c in (b, g, r))
        water = struct.pack("<III", 2 * 3 * 3, 2, 3) + body
        source = lambda name: decode_pcx(water, name)
        image = Image(3, 2)
        _KITBASH_STEPS["paste"](image, {"source": "w", "box": [0, 0, 2, 3], "turn": 3, "at": [0, 0]}, source)
        pixel = lambda x, y: list(image.pixels[(y * 3 + x) * 4:(y * 3 + x) * 4 + 3])
        # A quarter turn left: the left column (red) ends at the bottom, the last row (green) on the right.
        self.assertEqual([pixel(0, 1), pixel(0, 0), pixel(2, 0)], [[255, 0, 0], [0, 0, 255], [0, 255, 0]])
        _KITBASH_STEPS["paste"](image, {"source": "w", "box": [0, 0, 2, 3], "turn": 3, "flip": True, "at": [0, 0]},
                                source)
        self.assertEqual(pixel(0, 0), [0, 255, 0], "flipped left to right")
        _KITBASH_STEPS["retexture"](image, {"source": "w", "boxes": [[0, 0, 1, 1], [1, 0, 1, 1]], "blend": 0,
                                            "area": [0, 0, 3, 2]}, source)
        self.assertEqual([pixel(0, 0), pixel(1, 0), pixel(2, 1)], [[255, 0, 0], [0, 0, 255], [255, 0, 0]],
                         "the patches take turns along the row")

    def test_a_bank_fades_away_from_its_moat(self):
        from converters import _KITBASH_STEPS
        image = Image(8, 1, bytearray(bytes((9, 9, 9, 255)) * 8))
        moat = Image(8, 1)
        moat.pixels[0:4] = bytes((1, 1, 1, 255))  # the moat is the first pixel
        _KITBASH_STEPS["fade_away"](image, {"mask": {"base": "moat"}, "full": 2, "fade": 4}, lambda name: moat)
        alpha = [image.pixels[x * 4 + 3] for x in range(8)]
        self.assertEqual(alpha[:3], [255, 255, 255], "whole near the moat")
        self.assertTrue(255 > alpha[3] > alpha[4] > alpha[5] > 0, "fading with distance")
        self.assertEqual(alpha[6:], [0, 0], "gone beyond")

    def test_a_wobbly_bank_settles_on_one_line(self):
        from converters import _KITBASH_STEPS
        image = Image(3, 5)
        for x, bottom in [(0, 1), (1, 3), (2, 2)]:  # one stone per column, at different depths
            image.pixels[(bottom * 3 + x) * 4:(bottom * 3 + x + 1) * 4] = bytes((9, 9, 9, 255))
        _KITBASH_STEPS["settle"](image, {"area": [0, 0, 3, 5], "line": 4}, None)
        alpha = lambda x, y: image.pixels[(y * 3 + x) * 4 + 3]
        self.assertEqual([alpha(x, 4) for x in range(3)], [255, 255, 255], "every stone on the line")
        self.assertEqual(sum(alpha(x, y) for x in range(3) for y in range(4)), 0, "and none left above")



class MoatBend(unittest.TestCase):
    """A made-up moat 12 wide with a red outer rim, sloping 1 across for 2 down, run on round a corner."""

    WATER, RIM = (0, 0, 200, 255), (200, 0, 0, 255)

    def step(self, **more):
        return {"do": "bend", "layers": [["moat", [0, 0]]], "rows": [0, 200], "join": 150, "from": [[10, 190]],
                "outside": 4, "width": 16, "bottom": 240, "bend": 20, "overlap": 12, "piece": 90, "smooth": 5,
                "seam_x": 170, "mirror_x": 200, "layer": 0, "corner": [0, 0], "part": "side", **more}

    def source(self, name):
        moat = Image(130, 200)
        for y in range(200):
            for x in range(12):
                moat.pixels[(y * 130 + y // 2 + x) * 4:(y * 130 + y // 2 + x + 1) * 4] = bytes(
                    self.RIM if x < 3 else self.WATER)
        return moat

    def bent(self, size, **more):
        from converters import _KITBASH_STEPS
        self.kept = getattr(self, "kept", None) or self.source("moat")
        out = Image(*size)
        _KITBASH_STEPS["bend"](out, self.step(**more), lambda name: self.kept)
        return lambda x, y: tuple(out.pixels[(y * out.width + x) * 4:(y * out.width + x + 1) * 4])

    def test_it_runs_down_the_slope_and_level_along_the_bottom(self):
        side = self.bent((170, 246))
        self.assertEqual([side(x, 100) for x in (49, 50, 58, 62)], [(0, 0, 0, 0), self.RIM, self.WATER, (0, 0, 0, 0)],
                         "the old moat above the join")
        self.assertEqual(side(168, 239)[:3], self.RIM[:3], "its rim is the bottom's lower edge")
        self.assertEqual(side(168, 233)[:3], self.WATER[:3])
        self.assertEqual(side(168, 220)[3], 0, "no wider than before")

    def test_the_bottom_meets_both_sides(self):
        side, bottom = self.bent((170, 246)), self.bent((60, 246), part="bottom", corner=[170, 0])
        rows = lambda picture, x: [y for y in range(200, 246) if picture(x, y)[3]]
        here = rows(side, 169)
        for name, there in (("west", rows(bottom, 0)), ("east", rows(bottom, 59))):
            self.assertAlmostEqual(here[0], there[0], delta=1, msg=f"{name} seam, inner edge")
            self.assertAlmostEqual(here[-1], there[-1], delta=1, msg=f"{name} seam, outer edge")

    def test_every_pixel_is_one_of_the_old_ones(self):
        side = self.bent((170, 246))
        seen = {side(x, y) for y in range(246) for x in range(170)}
        self.assertEqual(seen, {(0, 0, 0, 0), self.WATER, self.RIM})

    def test_the_inner_rocks_run_straight_on(self):
        rocks = Image(140, 200)
        for y in range(200):
            for x in range(12, 16):
                rocks.pixels[(y * 140 + y // 2 + x) * 4:(y * 140 + y // 2 + x + 1) * 4] = bytes((90, 90, 90, 255))
        moat = self.source("moat")
        from converters import _KITBASH_STEPS
        out = Image(170, 246)
        _KITBASH_STEPS["bend"](out, self.step(layers=[["moat", [0, 0]], ["rocks", [0, 0]]], layer=1, width=20, inner={
            "from": 10, "step": [10, 20], "last_row": 190, "until": [125, 215]}),
            lambda name: moat if name == "moat" else rocks)
        for y in range(180, 214):
            drawn = [x for x in range(170) if out.pixels[(y * 170 + x) * 4]]
            self.assertEqual((drawn[0], drawn[-1]), (y // 2 + 12, y // 2 + 15), f"row {y}: on down the slope")
        self.assertFalse(any(out.pixels[y * 170 * 4 + 160 * 4 + 3] and out.pixels[(y * 170 + 160) * 4] == 90
                             for y in range(246)), "and not along the bottom")

    def test_shared_settings_lie_under_a_step_and_its_mask(self):
        from converters import kitbash_recipes
        job = {"shared": {"moat": {"width": 9, "layer": 0}},
               "items": {"a": {"size": [1, 1], "steps": [
                   {"do": "bend", "shared": "moat", "layer": 1},
                   {"do": "fade_away", "mask": {"steps": [{"do": "bend", "shared": "moat"}]}}]}}}
        steps = kitbash_recipes(job)["a"]["steps"]
        self.assertEqual(steps[0], {"do": "bend", "width": 9, "layer": 1})
        self.assertEqual(steps[1]["mask"]["steps"], [{"do": "bend", "width": 9, "layer": 0}])


class SiegeFaults(unittest.TestCase):
    """The faults command's finders, on made-up pictures."""

    def test_shut_in_ground_but_not_the_courtyard(self):
        rows = ["##########", "#    ## ##", "#    ## ##", "##########", "          "]
        drawn = bytearray(c == "#" for row in rows for c in row)
        found = siege_faults.gaps(drawn, 10, 5, 100, 200, least=2)
        self.assertEqual([(f.kind, f.box, f.size) for f in found], [("gap", (107, 201, 1, 2), 2)])

    def test_a_pasted_edge_is_straight(self):
        drawn = bytearray(20 * 10)
        for y in range(2, 6):
            for x in range(3, 17):
                drawn[y * 20 + x] = 1
        found = siege_faults.straight_cuts(drawn, drawn, 20, 10, 0, 0, least=10)
        self.assertEqual(sorted(f.box for f in found), [(3, 2, 14, 1), (3, 5, 14, 1)], "its sides are too short to count")

    def test_a_copy_and_a_mirrored_part(self):
        import random
        roll = random.Random(3)
        patch = [[bytes((roll.randrange(256), roll.randrange(256), 9, 255)) for _ in range(16)] for _ in range(16)]
        image, shown = Image(80, 16), bytearray(80 * 16)
        for y in range(16):
            for x in range(16):
                for at, color in ((x, patch[y][x]), (24 + x, patch[y][x]), (48 + x, patch[y][15 - x])):
                    image.pixels[(y * 80 + at) * 4:(y * 80 + at + 1) * 4] = color
                    shown[y * 80 + at] = 1
        found = siege_faults.copies(image, shown, 0, 0, mirror_x=32, near=34, least=100)
        self.assertEqual([(f.kind, f.box) for f in found], [("copy", (0, 0, 16, 16)), ("mirror", (24, 0, 16, 16))],
                         "the first and last are the castle's own mirror image, and too far apart")


class SiegePreview(unittest.TestCase):
    """Castle previews for kitbashing, with made-up pictures instead of the install."""

    RULES = {"town": "castle", "mirror_x": 10, "towns": {"tower": {"mirror_x": 12, "garrison": {"x": 2}}},
             "garrison": {"x": 1, "y": 1},
             "pieces": [{"art": "wall", "at": [2, 1], "section": "bottom", "destroyed": "rubble"},
                        {"art": "bridge", "at": [0, 3], "flat": True, "bridge": "gate"},
                        {"art": "moat", "at": [0, 0], "flat": True}]}

    class Pictures:
        def __init__(self, colors):
            self.colors = colors

        def get(self, art):
            return Image(2, 1, bytearray(bytes(self.colors[art]) * 2))

    def test_a_town_lays_its_entry_over_the_file(self):
        rules = siege_preview.town_rules(self.RULES, "tower")
        self.assertEqual((rules["town"], rules["mirror_x"]), ("tower", 12))
        self.assertEqual(rules["garrison"], {"x": 2, "y": 1}, "dictionaries merged key by key")
        self.assertNotIn("towns", rules)
        self.assertEqual(siege_preview.town_rules(self.RULES)["town"], "castle")
        with self.assertRaises(siege_preview.PreviewError):
            siege_preview.town_rules(self.RULES, "nowhere")

    def test_flat_pieces_first_each_followed_by_its_mirror_image(self):
        order = siege_preview.placed(self.RULES)
        self.assertEqual(order, [("moat", 0, 0, False), ("moat", 0, 0, True),
                                 ("wall", 2, 1, False), ("wall", 2, 1, True)], "a shut gate's bridge is left out")
        arts = [art for art, *_ in siege_preview.placed(self.RULES, "destroyed", gate_open=True)]
        self.assertEqual(arts, ["bridge", "bridge", "moat", "moat", "rubble", "rubble"])
        arts = [art for art, *_ in siege_preview.placed(self.RULES, "destroyed", sections=["upper"])]
        self.assertEqual(arts, ["moat", "moat", "wall", "wall"], "only the named sections change")

    def test_a_whole_piece_is_drawn_once(self):
        rules = {**self.RULES, "pieces": [{"art": "moat", "at": [8, 0], "flat": True, "whole": True}]}
        self.assertEqual(siege_preview.placed(rules), [("moat", 8, 0, False)])

    def test_the_mirror_image_lies_across_mirror_x(self):
        pictures = self.Pictures({"moat": (0, 0, 255, 255), "wall": (255, 0, 0, 255)})
        image = siege_preview.compose(self.RULES, pictures, box=[0, 0, 20, 4])
        pixel = lambda x, y: tuple(image.pixels[(y * 20 + x) * 4:(y * 20 + x) * 4 + 4])
        self.assertEqual(pixel(2, 1), (255, 0, 0, 255), "the wall at its spot")
        self.assertEqual(pixel(17, 1), (255, 0, 0, 255), "and mirrored: 2 * 10 - 2 - 2 wide = 16 to 17")
        self.assertEqual(pixel(19, 0), (0, 0, 255, 255), "the moat mirrored at the far edge")
        self.assertEqual(pixel(10, 3), (96, 96, 96, 255), "the background shows between")

    def test_a_shooter_is_cut_at_its_battlement(self):
        rules = {"mirror_x": 50, "garrison": {"towers": {"shooter": "mage", "posts": [
            {"stand": [20, 10], "cut": 6, "covers": []}, {"stand": [50, 10], "middle": True, "covers": []}]}}}

        class Pictures:
            def creature(self, creature_id):
                return Image(4, 10, bytearray(bytes((1, 2, 3, 255)) * 40)), (2, 10)

        drawn = siege_preview.tower_shooters(rules, Pictures())
        self.assertEqual(len(drawn), 3, "a tower each side and one in the middle")
        picture, x, y = drawn[0]
        self.assertEqual((picture.height, x, y), (6, 18, 0), "rows from its top down to the cut")
        self.assertEqual(drawn[1][1], 78, "the east one at the mirrored spot")

    def test_a_slanted_pattern_repeats_where_it_was_drawn(self):
        # Diagonal stripes 3 wide, sloping 1 across for every 2 down: repeats at (0, 6), (1, 2)...
        width, height = 24, 30
        image = Image(width, height)
        for y in range(height):
            for x in range(width):
                shade = 40 + 80 * (((x - y // 2) // 3) % 2)
                image.pixels[(y * width + x) * 4:(y * width + x + 1) * 4] = bytes((shade, shade, shade, 255))
        found = siege_preview.find_repeats(image, dx_range=(0, 4), dy_range=(1, 8), least_overlap=50)
        self.assertEqual(found[0][0], 0.0, "a perfect match")
        self.assertIn((found[0][1], found[0][2]), [(1, 2), (2, 4), (3, 6), (4, 8), (0, 6), (3, 0)])
        grown = siege_preview.run_on(image, 1, 2, times=3)
        self.assertEqual((grown.width, grown.height), (27, 36))



class OutputFolder(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.game = Path(self.temp.name) / "HoMM3"
        (self.game / "Data").mkdir(parents=True)

    def tearDown(self):
        self.temp.cleanup()

    def test_never_the_game_folder_or_its_own_folders(self):
        self.assertIsNotNone(import_assets.output_problem(self.game, self.game))
        self.assertIsNotNone(import_assets.output_problem(self.game / "Data" / "imported", self.game))
        self.assertIsNotNone(import_assets.output_problem(self.game / "imported", self.game))

    def test_the_games_install_inside_it_is_fine(self):
        install = self.game / "H3Survivors"
        self.assertIsNotNone(import_assets.output_problem(install / "imported", self.game), "not before it is installed")
        install.mkdir()
        (install / import_assets.INSTALL_MARKER).write_text("{}", encoding="utf-8")
        self.assertIsNone(import_assets.output_problem(install / "imported", self.game))
        self.assertIsNotNone(import_assets.output_problem(install, self.game), "below the install, not the install itself")

    def test_elsewhere_is_fine(self):
        self.assertIsNone(import_assets.output_problem(Path(self.temp.name) / "Game" / "imported", self.game))


class Language(unittest.TestCase):
    """Only a HoMM3 clearly in another language is refused."""

    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.folder = Path(temp.name)
        self.known = import_assets.load_map()["install"]["english"]

    def table(self, table, renamed=0, other="Zauber"):
        """A whole table of that shape, that many of the known names in other words."""
        names = [f"{other} {n}" if n < renamed else name for n, name in enumerate(self.known[table])]
        rows = ["\tDescription", "Name\tBasic"] + [f'{name}\t"{{x}}\n\ntext"' for name in names + [f"{other} more {n}" for n in range(20)]]
        return "\r\n".join(rows).encode("cp1251")

    def refused(self, tables):
        class Game:
            def read(self, _kind, name):
                if name not in tables:
                    raise ArchiveError(name)
                return tables[name]
        return import_assets.is_translated(Game(), {"install": {"english": self.known}})

    def test_translated_tables_are_refused(self):
        for other in ("Zauber", "Магия"):
            self.assertTrue(self.refused({name: self.table(name, 10, other) for name in self.known}), other)
            self.assertTrue(self.refused({name: self.table(name, 9, other) for name in self.known}), "one name alike")

    def test_anything_less_clear_passes(self):
        english = {name: self.table(name) for name in self.known}
        self.assertFalse(self.refused(english))
        self.assertFalse(self.refused({name: self.table(name, 7) for name in self.known}), "a mod's names")
        self.assertFalse(self.refused({name: table.upper() for name, table in english.items()}))
        for name in self.known:
            self.assertFalse(self.refused({**english, name: self.table(name, 10)}), "one table only")
        self.assertFalse(self.refused({}), "no tables")
        self.assertFalse(self.refused({name: b"Zauber\tx\r\n" for name in self.known}), "cut short")

    def test_the_import_stops_before_it_touches_anything(self):
        game, art = self.folder / "game", self.folder / "art"
        for folder in (game / "Data", art):
            folder.mkdir(parents=True)
        for name in ("H3sprite.lod", "Heroes3.snd", "H3bitmap.lod"):
            entries = [(table, self.table(table, 10)) for table in self.known] if name == "H3bitmap.lod" else []
            data, place = b"LOD\0" + bytes(4) + struct.pack("<I", len(entries)) + bytes(80), 92 + 32 * 10000
            for table, text in entries:
                data += struct.pack("<16sIIII", table.encode(), place, len(text), 0, 0)
                place += len(text)
            data = data.ljust(92 + 32 * 10000, b"\0") + b"".join(text for _table, text in entries)
            (game / "Data" / name).write_bytes(struct.pack("<I", 0) if name.endswith("snd") else data)
        (art / "import_report.json").write_text('{"files": ["kept.png"]}', encoding="utf-8")
        (art / "kept.png").write_bytes(b"art")
        progress = self.folder / "import_progress.json"
        argv = sys.argv
        sys.argv = ["import_assets.py", "import", "--game", str(game), "--out", str(art), "--progress", str(progress)]
        try:
            self.assertEqual(import_assets.main(), 1)
        finally:
            sys.argv = argv
        self.assertIn("needs an English install", json.loads(progress.read_text(encoding="utf-8"))["error"])
        self.assertEqual({p.name: p.read_bytes() for p in art.iterdir()},
                         {"import_report.json": b'{"files": ["kept.png"]}', "kept.png": b"art"})


class UnexpectedFailure(unittest.TestCase):
    def test_the_game_hears_of_it_and_a_log_is_kept(self):
        with tempfile.TemporaryDirectory() as temp:
            progress = Path(temp) / "import_progress.json"
            real_run, real_argv = import_assets.run_import, sys.argv

            def broken(*_args):
                raise ValueError("something unforeseen")

            import_assets.run_import = broken
            sys.argv = ["import_assets.py", "import", "--progress", str(progress)]
            try:
                self.assertEqual(import_assets.main(), 1)
            finally:
                import_assets.run_import, sys.argv = real_run, real_argv
            error = json.loads(progress.read_text(encoding="utf-8"))["error"]
            self.assertTrue(error.startswith("ValueError: something unforeseen"), error)
            self.assertIn(import_assets.LOG_FILE, error)
            self.assertIn("something unforeseen", (Path(temp) / import_assets.LOG_FILE).read_text(encoding="utf-8"))


class Only(unittest.TestCase):
    """Which jobs --only picks."""

    JOBS = [{"type": "sprites", "items": {"ui/siege/tower/arch": "a.pcx", "ui/siege/tower/keep": "k.pcx"}},
            {"type": "sprites", "items": {"ui/siege/castle/arch": "c.pcx"}},
            {"type": "image", "id": "ui/siege/tower/background", "source": "b.pcx"},
            {"type": "animations", "id_prefix": "creature/", "groups": {}, "items": {"mage": {}}},
            {"type": "sounds", "items": {"sfx/button": "button"}}]

    def picked(self, pattern):
        return [n for n, job in enumerate(self.JOBS) if import_assets.job_matches(job, pattern)]

    def test_one_towns_jobs_by_their_items(self):
        self.assertEqual(self.picked("ui/siege/tower/"), [0, 2], "its sprites job and its image, not Castle's")
        self.assertEqual(self.picked("ui/siege/*/arch"), [0, 1], "wildcards match item ids too")
        self.assertEqual(self.picked("ui/siege/castle/arch"), [1], "one item picks its job")

    def test_labels_still_match(self):
        self.assertEqual(self.picked("creature/"), [3])
        self.assertEqual(self.picked("sounds"), [4])
        self.assertEqual(self.picked("creature/mage"), [3], "an animation's id is its prefix and name")
        self.assertEqual(self.picked("ui/siege/necropolis/"), [])


class CreatureSounds(unittest.TestCase):
    """An animations item's "sounds" puts another sound in one action's place."""

    def test_an_action_takes_its_own_sound(self):
        class Game:
            def has(self, kind, name):
                return name in {"impattk.wav", "impkill.wav", "dragshot.wav"}

        job = {"type": "animations", "id_prefix": "creature/", "sound_prefix": "sfx/creature/",
               "sound_suffixes": {"attack": "attk", "death": "kill", "shoot": "shot"},
               "items": {"imp": {"def": "cimp.def", "sound": "imp", "sounds": {"death": "dragshot", "shoot": "dragshot"}}}}
        made = [asset_id for asset_id, _work in CONVERTERS["animations"](Game(), None, job)]
        self.assertEqual(made, ["creature/imp", "sfx/creature/imp/attack", "sfx/creature/imp/death", "sfx/creature/imp/shoot"])


class LayOver(unittest.TestCase):
    def test_frames_keep_what_is_below(self):
        wall, shadow = [200, 100, 40, 255], [0, 0, 0, 128]
        base = Image(3, 1, bytearray(wall + shadow + wall))
        # A later frame storing only its moving part: one new pixel, the same shadow.
        base.lay_over(Image(2, 1, bytearray([9, 9, 9, 255] + shadow)), 0, 0)
        self.assertEqual(list(base.pixels), [9, 9, 9, 255] + shadow + wall)
        base.lay_over(Image(1, 1, bytearray(shadow)), 2, 0)
        self.assertEqual(list(base.pixels[8:]), [100, 50, 20, 255])


class Sheets(unittest.TestCase):
    def test_frames_are_trimmed_shared_and_found_again(self):
        red, blue = [255, 0, 0, 255], [0, 0, 255, 255]

        def frame(x, y, color):
            image = Image(4, 3)
            image.pixels[(y * 4 + x) * 4:(y * 4 + x + 1) * 4] = bytes(color)
            return image

        frames = [frame(1, 2, red), frame(3, 0, blue), frame(1, 2, red), Image(4, 3)]
        sheet, places = pack_sheet(frames)
        self.assertEqual(places[0], places[2])  # the same picture is stored once
        for source, (x, y, w, h, left, top) in zip(frames, places):
            piece = sheet.crop(x, y, w, h)
            restored = Image(4, 3)
            if source.bounds():
                restored.copy_into(piece, left, top)
            self.assertEqual(restored.pixels, source.pixels)
        self.assertEqual(places[3][2:4], [1, 1])  # an empty frame is one clear pixel


class PuzzleTable(unittest.TestCase):
    def test_the_table_is_found_by_its_shape(self):
        towns = ["castle", "rampart"]
        spots = b""
        orders = b""
        for t in range(2):
            xs = [8 + (k * 7 + t) % 500 for k in range(48)]
            ys = [8 + (k * 11) % 500 for k in range(48)]
            spots += struct.pack("<48h", *xs) + struct.pack("<48h", *ys)
            order = [(k * 5 + t) % 48 for k in range(48)]
            orders += struct.pack("<48h", *order)
        # Something that looks like an order table but stands alone comes first.
        decoy = struct.pack("<48h", *range(48))
        program = b"\x90" * 301 + decoy + b"\xcc" * 1000 + spots + orders + b"\x00" * 64
        program = program[1:]
        table = find_puzzle_table(program, towns)
        self.assertEqual(sorted(table), towns)
        self.assertEqual(table["castle"][0], [8, 8, 0], "piece 0 is uncovered first")
        self.assertEqual(table["castle"][5][2], 1, "piece 5 second")
        self.assertEqual(table["rampart"][1][:2], [16, 19])
        self.assertEqual(sorted(p[2] for p in table["rampart"]), list(range(48)))

    def test_no_table_is_an_error(self):
        with self.assertRaises(ValueError):
            find_puzzle_table(b"\x00\x01" * 5000, ["castle"])


class Markers(unittest.TestCase):
    def test_markers_take_the_color_around_them(self):
        around, shadow = [200, 100, 40, 255], [255, 150, 255, 255]
        painted = paint_markers(Image(3, 1, bytearray(around + shadow + around)))
        self.assertEqual(list(painted.pixels), around + [150, 75, 30, 255] + around)


class ShiftHues(unittest.TestCase):
    def test_only_colors_in_the_hue_range_change(self):
        palette = bytearray(768)
        palette[4 * 3:4 * 3 + 3] = bytes((255, 0, 255))      # a marker: kept
        palette[10 * 3:10 * 3 + 3] = bytes((200, 100, 200))  # purple, hue 300
        palette[11 * 3:11 * 3 + 3] = bytes((100, 100, 200))  # blue, hue 240: kept
        palette[12 * 3:12 * 3 + 3] = bytes((255, 255, 255))  # white: kept
        shifted = _shift_hues(bytes(palette), {"from": [255, 345], "to": 225})
        self.assertEqual(shifted[4 * 3:4 * 3 + 3], bytes((255, 0, 255)))
        self.assertEqual(shifted[10 * 3:10 * 3 + 3], bytes((100, 125, 200)))
        self.assertEqual(shifted[11 * 3:12 * 3 + 3], bytes((100, 100, 200, 255, 255, 255)))


class Relettering(unittest.TestCase):
    """A button 60x40: a halo of backdrop, a blue picture and a gold word across both."""
    BACKDROP, BLUE, GOLD, LIT = (150, 75, 90), (20, 40, 200), (255, 255, 200), (200, 150, 160)

    def frame(self, halo, picture):
        image = Image(60, 40)
        for y in range(2, 38):
            for x in range(2, 58):
                color = halo
                if 22 <= x <= 37 and 5 <= y <= 35:
                    color = picture
                if 15 <= y <= 22 and 6 <= x <= 53:
                    color = self.GOLD
                at = (y * 60 + x) * 4
                image.pixels[at:at + 4] = bytes(color + (255,))
        return image

    def test_old_word_goes_and_new_letter_comes(self):
        backdrop = Image(80, 50, bytearray(bytes(self.BACKDROP + (255,)) * 80 * 50))
        normal = self.frame(self.BACKDROP, self.BLUE)
        button = Button([normal, normal, self.frame(self.LIT, (60, 80, 240))], backdrop, (0, 0), 0)
        letter = button.letter((6, 14, 9, 23))
        self.assertEqual(letter[1], 4)
        normal_out, _, hover_out = reletter(button, [letter], 15)
        pad = (normal_out.width - 60) // 2

        def at(image, x, y):
            index = (y * image.width + x + pad) * 4
            return tuple(image.pixels[index:index + 4])

        self.assertEqual(at(normal_out, 50, 18)[3], 0, "the old word over the halo is gone")
        self.assertEqual(at(normal_out, 30, 18), self.GOLD + (255,), "the new letter is in the middle")
        self.assertEqual(at(normal_out, 24, 18), self.BLUE + (255,), "the picture is filled in behind")
        self.assertEqual(at(normal_out, 30, 8), self.BLUE + (255,))
        self.assertGreater(at(hover_out, 30, 3)[3], 0, "hover lights the halo again")


class Audio(unittest.TestCase):
    def test_adpcm_becomes_pcm(self):
        fmt = struct.pack("<HHIIHHHH", 0x11, 1, 22050, 11100, 8, 4, 2, 9)
        block = struct.pack("<hBB", 100, 0, 0) + bytes(4)
        body = b"fmt " + struct.pack("<I", len(fmt)) + fmt + b"data" + struct.pack("<I", 8) + block
        wav = to_pcm_wav(b"RIFF" + struct.pack("<I", 4 + len(body)) + b"WAVE" + body)
        self.assertEqual(struct.unpack_from("<H", wav, 20)[0], 1)
        samples = struct.unpack(f"<{(len(wav) - 44) // 2}h", wav[44:])
        self.assertEqual(samples, (100,) * 9)

    @unittest.skipIf(audio.audioop is None, "this Python has no audioop")
    def test_the_fast_decoder_gives_the_same_samples(self):
        data = bytes((i * 37 + i // 7 * 91) % 256 for i in range(4000))
        for sample, index in ((0, 0), (-32768, 88), (12345, 40)):
            fast = audio._samples(sample, index, data)
            real, audio.audioop = audio.audioop, None
            try:
                slow = audio._samples(sample, index, data)
            finally:
                audio.audioop = real
            self.assertEqual(list(fast), slow)


class ProgressFile(unittest.TestCase):
    def test_updates_are_spaced_out_but_the_last_one_arrives(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / "import_progress.json"
            progress = import_assets.Progress(path)
            progress.update(done=1, total=3)
            progress.update(done=2, total=3)
            self.assertEqual(json.loads(path.read_text(encoding="utf-8"))["done"], 1)
            progress.update(finished=True)
            self.assertTrue(json.loads(path.read_text(encoding="utf-8"))["finished"])


class Bevel(unittest.TestCase):
    def test_the_whole_texture_lies_inside_the_margin(self):
        body = bytes(value for i in range(15 * 12) for value in (i, 0, 0))
        stone = struct.pack("<III", len(body), 15, 12) + body
        written = {}
        game = type("Game", (), {"read": lambda self, kind, name: stone})()
        output = type("Output", (), {"write": lambda self, name, data: written.update({name: data})})()
        job = {"id": "ui/box", "fill": "stone.pcx", "margin": 6, "brightness": 1.0, "edge": "flat",
               "border": [255, 255, 255]}
        for _, work in CONVERTERS["bevel"](game, output, job):
            work()
        width, height = struct.unpack(">II", written["ui/box.png"][16:24])
        self.assertEqual((width, height), (15 + 12, 12 + 12))


class PaintedFromATile(unittest.TestCase):
    """Pictures painted from a repeating texture, as HoMM3's windows are from diboxbck.pcx."""
    AT = (3, 2)

    def setUp(self):
        self.tile = [[(20 * x + 7 * y,) * 3 for x in range(8)] for y in range(6)]
        # The window: the tile from pixel AT on, recoloured, with a red word at (4, 4).
        self.window = [[self.blue(self.at(x, y)) for x in range(12)] for y in range(10)]
        self.window[4][4] = (250, 0, 0)

    def at(self, x, y):
        return self.tile[(y + self.AT[1]) % 6][(x + self.AT[0]) % 8]

    @staticmethod
    def blue(color):
        return (color[0] // 2, color[0] // 2, color[0] // 2 + 60)

    @staticmethod
    def pcx(rows):
        body = bytes(value for row in rows for pixel in row for value in reversed(pixel))
        return struct.pack("<III", len(body), len(rows[0]), len(rows)) + body

    def made(self, job, window):
        files, written = {"tile.pcx": self.pcx(self.tile), "window.pcx": self.pcx(window)}, {}
        game = type("Game", (), {"read": lambda self, kind, name: files[name]})()
        output = type("Output", (), {"write": lambda self, name, data: written.update({name: data})})()
        for _, work in CONVERTERS[job["type"]](game, output, job):
            work()
        png = written["ui/new.png"]
        width, height = struct.unpack(">II", png[16:24])
        at = png.index(b"IDAT")
        rows = zlib.decompress(png[at + 4:at + 4 + struct.unpack(">I", png[at - 4:at])[0]])
        stride = width * 4 + 1  # each row starts with its filter, always 0 here
        return Image(width, height, bytearray(b"".join(rows[y * stride + 1:(y + 1) * stride] for y in range(height))))

    def test_the_tile_takes_the_windows_colours(self):
        job = {"type": "recolored_tile", "id": "ui/new", "fill": "tile.pcx", "source": "window.pcx",
               "box": [0, 0, 12, 3], "at": self.AT}
        art = self.made(job, self.window)
        self.assertEqual((art.width, art.height), (8, 6))
        for y in range(6):
            for x in range(8):
                got = art.pixels[(y * 8 + x) * 4:(y * 8 + x) * 4 + 3]
                for a, b in zip(got, self.blue(self.tile[y][x])):
                    self.assertLessEqual(abs(a - b), 1)

    def test_only_the_bare_texture_is_emptied(self):
        window = [[self.at(x, y) for x in range(12)] for y in range(10)]
        window[4][4] = (250, 0, 0)
        job = {"type": "image", "id": "ui/new", "source": "window.pcx",
               "clear_tile": {"fill": "tile.pcx", "at": self.AT, "box": [2, 2, 6, 6], "within": 4}}
        art = self.made(job, window)
        clear = {(x, y) for y in range(10) for x in range(12) if art.pixels[(y * 12 + x) * 4 + 3] == 0}
        self.assertEqual(clear, {(x, y) for y in range(2, 8) for x in range(2, 8)} - {(4, 4)})


class WindowFrame(unittest.TestCase):
    """The dialog border's pieces, each a colour of its own, round a fill or a see-through middle."""

    def made(self, job):
        piece = lambda index: Image(8, 8, bytearray([index + 1, 0, 0, 255] * 64))
        sprite = type("Sprite", (), {"width": 8, "height": 8, "palette": None, "frame": lambda self, group, index, colors: piece(index)})()
        written = {}
        output = type("Output", (), {"write": lambda self, name, data: written.update({name: data})})()
        with mock.patch.multiple(converters, _load_def=lambda *_: sprite, _player_palette=lambda *_: None,
                                 sprite_colors=lambda _: None), mock.patch.object(Image, "to_png", lambda self: self):
            for _, work in CONVERTERS["window_frame"](None, output, job):
                work()
        return written["ui/new.png"]

    def test_without_a_fill_the_middle_is_see_through(self):
        art = self.made({"type": "window_frame", "id": "ui/new", "def": "x.def", "size": 20, "margin": 3,
                         "corners": [0, 1, 2, 3], "edges": {"left": 4, "right": 5, "top": 6, "bottom": 7}})
        self.assertEqual((art.width, art.height), (26, 26))
        at = lambda x, y: tuple(art.pixels[(y * 26 + x) * 4:(y * 26 + x) * 4 + 4])
        self.assertEqual([at(1, 1)[0], at(24, 1)[0], at(1, 24)[0], at(24, 24)[0]], [1, 2, 3, 4])
        self.assertEqual([at(1, 12)[0], at(24, 12)[0], at(12, 1)[0], at(12, 24)[0]], [5, 6, 7, 8])
        self.assertTrue(all(at(x, y)[3] == 0 for y in range(3, 23) for x in range(3, 23)))


class LevelTexts(unittest.TestCase):
    def test_three_texts_without_their_headings(self):
        table = ('Name\tLevel\tNormal\tBasic\tAdvanced\tExpert\tAttributes\r\n'
                 'Fly\t5\t"{Fly}\n\nOne."\t"{Basic Fly}\n\nTwo."\t"{Advanced Fly}\n\nThree."\t'
                 '"{Expert Fly}\n\nFour.\n"\tx\r\n').encode("cp1252")
        written = {}

        class Game:
            def read(self, folder, name):
                return table

        class Output:
            def write_json(self, name, data):
                written[name] = data

        job = {"id": "text/spells", "source": "table.txt", "items": {"fly": "Fly"}}
        for _, work in CONVERTERS["level_texts"](Game(), Output(), job):
            work()
        self.assertEqual(written["text/spells.json"], {"fly": ["Two.", "Three.", "Four."]})


class Scenery(unittest.TestCase):
    def test_footprints_terrains_and_sets_come_from_the_object_table(self):
        mask = "0" + "1" * 47  # only the bottom right tile is covered
        rows = ["1221",
                f"avltr1.def {mask} {'0' * 48} 111111111 000000101 135 0 0 0",  # dirt and grass
                f"avltr2.def {mask} {'0' * 48} 111111111 000000100 135 0 0 0",  # grass
                f"avlrk1.def {mask} {'0' * 48} 111111111 000000001 147 0 0 0",  # dirt, too few for a family
                f"avlhol.def {'1' * 48} {'0' * 48} 111111111 000000001 124 0 0 0",  # covers nothing
                f"avlboat.def {mask} {'0' * 48} 111111111 000000001 999 0 0 0"]  # not scenery
        written = {}

        class Game:
            def read(self, folder, name):
                return "\r\n".join(rows).encode("cp1252") if folder == "bitmaps" else make_def(1, bytes(6))

        class Output:
            def write(self, name, data):
                written[name] = data

            def write_json(self, name, data):
                written[name] = data

        job = {"table": "objects.txt", "prefix": "avl", "id_prefix": "ui/scenery/", "tile": 2, "family_size": 2,
               "terrain_order": ["dirt", "sand", "grass"], "terrains": ["grass", "dirt"],
               "kinds": {"forest": [135], "rock": [147]}}
        for _, work in CONVERTERS["scenery"](Game(), Output(), job):
            work()
        catalog = written["ui/scenery/catalog.json"]
        # The 4x3 picture is 2x2 tiles; the mask's corner is its bottom right.
        self.assertEqual(catalog["dirt"], [
            {"id": "ui/scenery/avlrk1", "kind": "rock", "set": "class_147", "size": [2, 2], "blocked": [[1, 1]]},
            {"id": "ui/scenery/avltr1", "kind": "forest", "set": "avltr", "size": [2, 2], "blocked": [[1, 1]]}])
        self.assertEqual([piece["id"] for piece in catalog["grass"]], ["ui/scenery/avltr1", "ui/scenery/avltr2"])
        self.assertEqual(sorted(name for name in written if name.endswith(".png")),
                         ["ui/scenery/avlrk1.png", "ui/scenery/avltr1.png", "ui/scenery/avltr2.png"])


class Map(unittest.TestCase):
    def test_every_job_type_has_a_converter(self):
        asset_map = import_assets.load_map()
        self.assertEqual({j["type"] for j in asset_map["jobs"]} - set(CONVERTERS), set())

    def test_ids_from_names(self):
        self.assertEqual(snake_case("Titan's Lightning Bolt"), "titans_lightning_bolt")
        self.assertEqual(snake_case("Torosar "), "torosar")

    def test_reimport_removes_only_what_it_no_longer_makes(self):
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp).resolve()
            output = import_assets.Output(folder)
            output.write("old/deep/a.png", b"x")
            output.write("kept/b.png", b"x")
            output.write("kept/c.png", b"x")
            (folder / "kept" / "mine.png").write_bytes(b"x")
            output.remove_stale(output.files + ["../outside.png"], ["kept/c.png"])
            self.assertFalse((folder / "old").exists())
            self.assertEqual(sorted(p.name for p in (folder / "kept").iterdir()), ["c.png", "mine.png"])

    def test_unchanged_jobs_are_kept(self):
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp).resolve()
            (folder / "a.png").write_bytes(b"x")
            jobs = {0: {"type": "sounds", "items": {"a": "A"}}, 1: {"type": "sounds", "items": {"b": "B"}},
                    2: {"type": "sounds", "items": {"c": "C"}}}
            prints = {n: import_assets.fingerprint(job, "stamp") for n, job in jobs.items()}
            previous = {"jobs": {prints[0]: {"files": ["a.png"]},  # unchanged and there
                                 prints[1]: {"files": ["b.png"]},  # its file was deleted
                                 import_assets.fingerprint(jobs[2], "other"): {"files": []}}}
            self.assertEqual(import_assets.reusable_jobs(previous, prints, folder), {0})

    def test_files_of_an_import_cut_short_are_made_again(self):
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp).resolve()
            for number, name in enumerate(("a.png", "b.png")):
                (folder / name).write_bytes(b"x")
                os.utime(folder / name, ns=(number * 100000, number * 100000))
            previous = {"jobs": {"a": {"files": ["a.png"]}, "b": {"files": ["b.png"]}, "c": {"files": ["c.png"]}}}
            prints = {0: "a", 1: "b", 2: "c"}
            self.assertEqual(import_assets.reusable_jobs(previous, prints, folder, {"b.png", "c.png"}, 50000), {0, 2},
                             "b.png was written since, though the pack has one")

    def test_a_job_with_something_missing_is_tried_again(self):
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp).resolve()
            (folder / "a.png").write_bytes(b"x")
            gone = [{"id": "b", "reason": "music file 'b' is missing"}]
            previous = {"jobs": {"none": {"files": [], "missing": gone}, "some": {"files": ["a.png"], "missing": gone},
                                 "all": {"files": ["a.png"], "missing": []}}}
            prints = {0: "none", 1: "some", 2: "all"}
            self.assertEqual(import_assets.reusable_jobs(previous, prints, folder), {2})

    def test_jobs_kept_in_the_games_pack_count_as_there(self):
        with tempfile.TemporaryDirectory() as temp:
            folder = Path(temp).resolve()
            jobs = {0: {"type": "sounds", "items": {"a": "A"}}, 1: {"type": "sounds", "items": {"b": "B"}}}
            prints = {n: import_assets.fingerprint(job, "stamp") for n, job in jobs.items()}
            previous = {"files": ["a.png"], "jobs": {prints[0]: {"files": ["a.png"]},
                                                     prints[1]: {"files": ["b.png"]}}}
            elsewhere = import_assets.previous_files(previous)
            self.assertEqual(import_assets.reusable_jobs(previous, prints, folder, elsewhere), {0},
                             "b.png is in neither the pack nor the folder")
            self.assertEqual(import_assets.previous_files({"files": "bad"}), set())

    def test_slow_tasks_go_first_and_alone(self):
        self.assertEqual(import_assets.make_batches([0, 1, 2, 3, 4, 5, 6], [2, 5], size=2),
                         [[2], [5], [0, 1], [3, 4], [6]])
        self.assertEqual(import_assets.make_batches([0, 1, 3], [2], size=4), [[0, 1, 3]])

    def test_partial_import_keeps_the_rest(self):
        previous = {"map_version": 1, "imported": 2, "files": ["a.png", "b.wav"],
                    "missing": [{"id": "x", "reason": "old"}]}
        partial = {"map_version": 2, "imported": 1, "files": ["b.wav", "c.wav"], "missing": []}
        merged = import_assets.merge_reports(previous, partial)
        self.assertEqual(merged["files"], ["a.png", "b.wav", "c.wav"])
        self.assertEqual((merged["map_version"], merged["imported"]), (1, 2))
        self.assertEqual(merged["missing"], previous["missing"])
        self.assertEqual(import_assets.merge_reports({}, partial)["map_version"], 0)

    def test_partial_import_takes_over_its_files_and_failures(self):
        previous = {"map_version": 1, "imported": 2, "files": ["a.png", "b.png"],
                    "missing": [{"id": "x", "reason": "old"}, {"id": "y", "reason": "old"}],
                    "jobs": {"a as it was": {"files": ["a.png"], "missing": []}, "b": {"files": ["b.png"], "missing": []}}}
        partial = {"map_version": 1, "imported": 2, "files": ["a.png", "x.png"], "missing": [],
                   "jobs": {"a on trial": {"files": ["a.png", "x.png"], "missing": []}}}
        merged = import_assets.merge_reports(previous, partial, {"a", "x"})
        self.assertEqual(sorted(merged["jobs"]), ["a on trial", "b"],
                         "a's entry put back must not count as unchanged")
        self.assertEqual(merged["missing"], [{"id": "y", "reason": "old"}], "x was repaired")

    def test_output_cannot_escape(self):
        with tempfile.TemporaryDirectory() as temp:
            output = import_assets.Output(Path(temp).resolve())
            for outside in ("../out.png", "a/../../out.png", str(Path(temp).resolve() / "x.png"), ""):
                with self.assertRaises(ValueError):
                    output.write(outside, b"x")
            output.write("a/b.png", b"x")
            self.assertEqual(output.files, ["a/b.png"])



class PaletteCycleTest(unittest.TestCase):
    def test_steps_turn_each_run_until_it_repeats(self):
        colors = [bytes((i, 0, 0, 255)) for i in range(256)]
        steps = cycle_steps(colors, [[10, 3], [20, 2]])
        self.assertEqual(len(steps), 6)
        self.assertEqual(steps[0], colors)
        # At step 1 entry 10 shows at 11, and 12 wraps round to 10.
        self.assertEqual([steps[1][i][0] for i in (10, 11, 12, 20, 21)], [12, 10, 11, 21, 20])
        self.assertEqual(steps[1][9], colors[9])

    def test_leftover_markers_become_shadow(self):
        colors = [bytes((i, i, i, 255)) for i in range(12)]
        self.assertEqual(shadowed(colors, [9]), colors[:9] + [bytes((0, 0, 0, 64))] + colors[10:])
        self.assertEqual(shadowed(colors, []), colors)

    def test_no_cycle_is_one_step(self):
        colors = [bytes((i, 0, 0, 255)) for i in range(256)]
        self.assertEqual(cycle_steps(colors, []), [colors])


if __name__ == "__main__":
    unittest.main()
