"""One function per job type in asset_map.json.

A converter takes (game, output, job) and yields one (id, work) pair per asset,
where work() reads, converts and writes that asset. To support a new kind of
asset, write a function and decorate it with @converter("name").
"""
import colorsys
import csv
import io
import json
import math
import re
import struct

import moat_bend
from audio import to_pcm_wav
from images import Def, Image, ImageError, decode_pcx, pack_sheet, sprite_colors
from relettering import Button, reletter
from smacker import decode_smk

# The palette entry a map place's owner's flag is drawn in.
FLAG_ENTRY = 5

CONVERTERS = {}


def converter(kind):
    """Registers the decorated function as the converter of a job type."""
    def register(function):
        CONVERTERS[kind] = function
        return function
    return register


def snake_case(name):
    """A name as an id: lower case, runs of other characters made one underscore."""
    return re.sub(r"[^a-z0-9]+", "_", name.lower().replace("'", "")).strip("_")


def _player_palette(game, palette, player):
    """Interface art keeps the owner's color in palette entries 224-255."""
    data = game.read("bitmaps", "players.pal")
    start = 24 + player * 32 * 4  # RIFF palette: 24-byte header, 4 bytes per color
    colors = b"".join(data[i:i + 3] for i in range(start, start + 32 * 4, 4))
    return palette[:224 * 3] + colors


def _load_def(game, name):
    """A DEF sprite from the game's sprites archive."""
    return Def(game.read("sprites", name), name)


def _write_animation(output, asset_id, groups, meta):
    """All frames of {group: [Image]} on one <id>/sheet.png, and <id>/meta.json:
    meta's {group: {fps, anchor}} plus each group's frame "size" and its
    "frames" as [x, y, w, h, left, top] (see pack_sheet)."""
    order = [(group, frame) for group, frames in groups.items() for frame in frames]
    sheet, places = pack_sheet([frame for _, frame in order])
    output.write(f"{asset_id}/sheet.png", sheet.to_png())
    for group, frames in groups.items():
        meta[group]["size"] = [frames[0].width, frames[0].height]
        meta[group]["frames"] = []
    for (group, _), place in zip(order, places):
        meta[group]["frames"].append(place)
    output.write(f"{asset_id}/meta.json", json.dumps(meta, separators=(",", ":")).encode("utf-8"))


@converter("animations")
def animations(game, output, job):
    for key, item in job["items"].items():
        asset_id = job["id_prefix"] + key
        yield asset_id, lambda i=asset_id, item=item: _animation(game, output, job, i, item)
        if "sound" in item or "sounds" in item:
            for action, suffix in job["sound_suffixes"].items():
                # "sounds" puts another of the install's sounds in one action's place (tools/sounds_page.py).
                own = item.get("sounds", {}).get(action)
                name = f"{own}.wav" if own else f"{item.get('sound', '')}{suffix}.wav"
                # Not every creature has every sound (only shooters can shoot).
                if game.has("sounds", name):
                    sound_id = f"{job['sound_prefix']}{key}/{action}"
                    yield sound_id, lambda i=sound_id, n=name: _sound(game, output, i, n)


@converter("heroes")
def heroes(game, output, job):
    """Per hero: the class's rider as hero/<name>, the portrait as hero/<name>/portrait
    and the small one as hero/<name>/portrait_small; and who is of which class as
    <roster_id>.json: {class: [{id, name}]}. The ids come from the game's hero table, which lists the heroes class by class."""
    rows = game.read("bitmaps", job["table"]).decode("cp1252").split("\r\n")
    names = [row.split("\t")[0] for row in rows[job["skip_rows"]:]]
    roster = {}
    riders = {}  # class DEF -> the files of its animation, the same for each of its heroes

    def rider(asset_id, item):
        """Each class's mount is converted once and written for every Hero of the class."""
        if item["def"] not in riders:
            kept = _Kept()
            _animation(game, kept, job, "", item)
            riders[item["def"]] = kept.files
        for name, data in riders[item["def"]].items():
            output.write(asset_id + name, data)

    for group in job["classes"]:
        for number in range(job["heroes_per_class"]):
            index = group["first_hero"] + number
            if index >= len(names) or not names[index].strip():
                raise ImageError(f"{job['table']}: no hero at position {index}")
            asset_id = job["id_prefix"] + snake_case(names[index])
            picture = f"{group['first_portrait'] + number:03}{group['code']}.pcx"
            roster.setdefault(group["class"], []).append(
                {"id": snake_case(names[index]), "name": names[index].strip()})
            item = {"def": group["def"], "anchor": job.get("anchor")}
            yield asset_id, lambda i=asset_id, it=item: rider(i, it)
            for size, prefix in (("portrait", "hpl"), ("portrait_small", "hps")):
                yield f"{asset_id}/{size}", lambda i=f"{asset_id}/{size}", p=prefix + picture: output.write(
                    f"{i}.png", decode_pcx(game.read("bitmaps", p), p).to_png())
    yield job["roster_id"], lambda: output.write_json(f"{job['roster_id']}.json", roster)


# Where HoMM3 lets a shot go from a creature's DEF canvas, before the table's
# offsets: VCMI's shot origin (client/battle/BattleAnimationClasses.cpp), the
# frame's top left plus (222, 265), less 25 across. The table holds the rest.
LAUNCH_BASE = (197, 265)
# The table's columns of the up, straight and down offsets, as (x, y).
LAUNCH_COLUMNS = {"up": (4, 5), "middle": (6, 7), "down": (8, 9)}
# The table's column of the climax frame: the frame of the shooting animation,
# counted from 1, at which the shot leaves (VCMI's attackClimaxFrame).
CLIMAX_COLUMN = 23


def _launch_fields(table, row):
    """A creature's row of the animation table, as its tab-separated fields (two heading
    lines come first)."""
    lines = table.decode("cp1252").split("\r\n")
    if row + 2 >= len(lines):
        raise ImageError(f"launch table: no row {row}")
    return lines[row + 2].split("\t")


def climax_frame(table, row):
    """The frame of a shooter's shooting animation, counted from 1, at which its
    shot leaves, from the same row of the creature animation table."""
    return int(_launch_fields(table, row)[CLIMAX_COLUMN])


def launch_points(table, row, anchor_on_canvas):
    """A shooter's three launch points from the creature animation table (rows
    in the game's creature order after two heading lines), as {aim: [x, y]}
    from the anchor, for art facing right."""
    fields = _launch_fields(table, row)
    points = {}
    for aim, (x, y) in LAUNCH_COLUMNS.items():
        points[aim] = [LAUNCH_BASE[0] + int(fields[x]) - anchor_on_canvas[0],
                       LAUNCH_BASE[1] + int(fields[y]) - anchor_on_canvas[1]]
    return points


class _Kept:
    """Stands in for an Output and keeps the files, as {name: data}."""

    def __init__(self):
        self.files = {}

    def write(self, relative, data):
        self.files[relative] = data


def _crop_box(sprite, sources):
    """(left, top, width, height) round every non-empty frame of the DEF's groups; None
    when all are empty."""
    rects = [sprite.rect(g, i) for g in sources for i in range(len(sprite.groups[g]))]
    rects = [r for r in rects if r[2] and r[3]]
    if not rects:
        return None
    left = min(r[0] for r in rects)
    top = min(r[1] for r in rects)
    return left, top, max(r[0] + r[2] for r in rects) - left, max(r[1] + r[3] for r in rects) - top


def _middles(sprite, source):
    """The column of the body's middle in each frame of a DEF group."""
    colors = sprite_colors(sprite.palette, shadows=False)
    found = [sprite.frame(source, i, colors).middle() for i in range(len(sprite.groups[source]))]
    return [m for m in found if m is not None] or [sprite.width / 2]


def _centring(sprite, chosen, anchor):
    """How far sideways each frame moves so a turning creature stays on its spot:
    {group: [pixels per frame]}. Each turning frame has its body's middle on the
    anchor, and so has the walk or flight on the whole; the steps into and out of
    it pass from one to the other."""
    shifts = {"turn": [round(anchor - m) for m in _middles(sprite, chosen["turn"])]}
    if "move" not in chosen:
        return shifts
    middles = _middles(sprite, chosen["move"])
    moving = round(anchor - sum(middles) / len(middles))
    shifts["move"] = [moving] * len(sprite.groups[chosen["move"]])
    for group in ("move_start", "move_stop"):
        if group in chosen:
            count = len(sprite.groups[chosen[group]])
            steps = [round(moving * (i + 1) / (count + 1)) for i in range(count)]
            shifts[group] = steps if group == "move_start" else steps[::-1]
    return shifts


def _animation(game, output, job, asset_id, item):
    """One creature or Hero mount: the job's groups found in its DEF, all cropped alike
    around the frames, the anchor between the feet (or fixed), and a shooter's launch
    points; written as <id>.png and its sheet."""
    sprite = _load_def(game, item["def"])
    chosen = {}  # our group -> game group
    for group, candidates in job["groups"].items():
        found = next((c for c in item.get("groups", {}).get(group, candidates)
                      if sprite.groups.get(c)), None)
        if found is not None:
            chosen[group] = found
    if "idle" not in chosen:
        raise ImageError(f"{item['def']}: no idle animation")

    # One crop for all frames, so the unit doesn't jump when the animation changes.
    # The job's "own_crop" groups are cropped round their own frames instead, anchored
    # at the same point, so adding them leaves the other groups' pictures as they were.
    own = set(job.get("own_crop", []))
    shared = [g for name, g in chosen.items() if name not in own]
    box = _crop_box(sprite, shared)
    if box is None:
        raise ImageError(f"{item['def']}: every frame is empty")
    left, top, width, height = box

    if item.get("anchor"):
        # A fixed point on the DEF's canvas, for sprites that share one layout.
        anchor = [item["anchor"][0] - left, item["anchor"][1] - top]
    else:
        # Under the body: bottom of the idle pose without shadow, and its centre, or
        # for a creature that turns, its body's middle (Image.middle()), as the game
        # mirrors it there.
        body = sprite.frame(chosen["idle"], 0, sprite_colors(sprite.palette, shadows=False)).bounds()
        if body is None:
            raise ImageError(f"{item['def']}: the idle frame is empty")
        middle = (body[0] + body[2]) // 2
        if "turn" in chosen:
            middles = _middles(sprite, chosen["idle"])
            middle = round(sum(middles) / len(middles))
        anchor = [middle - left, body[3] - top]

    shifts = _centring(sprite, chosen, anchor[0] + left) if "turn" in chosen else {}
    colors = sprite_colors(sprite.palette)
    groups, meta = {}, {}
    for group, source in chosen.items():
        g_left, g_top, g_width, g_height = left, top, width, height
        if group in own:
            g_left, g_top, g_width, g_height = _crop_box(sprite, [source]) or box
        moved = shifts.get(group, [0] * len(sprite.groups[source]))
        if group in own:
            room = max(map(abs, moved))
            g_left, g_width = g_left - room, g_width + 2 * room
        groups[group] = []
        for index in range(len(sprite.groups[source])):
            canvas = Image(g_width, g_height)
            x, y, w, h = sprite.rect(source, index)
            if w and h:
                canvas.copy_into(sprite.part(source, index, colors),
                                 x - g_left + (moved[index] if group in own else 0), y - g_top)
            groups[group].append(canvas)
        meta[group] = {"fps": job["fps"][group],
                       "anchor": [anchor[0] + left - g_left - (0 if group in own else moved[0]),
                                  anchor[1] + top - g_top]}
    if "launch_row" in item:
        table = game.read("bitmaps", job["launch_table"])
        meta["launch"] = launch_points(table, item["launch_row"], [anchor[0] + left, anchor[1] + top])
        meta["climax"] = climax_frame(table, item["launch_row"])
    output.write(f"{asset_id}.png", groups["idle"][0].to_png())
    _write_animation(output, asset_id, groups, meta)


@converter("named_icons")
def named_icons(game, output, job):
    """Icons whose ids come from the names in a game text table, in sprite order."""
    rows = [line.split("\t")
            for line in game.read("bitmaps", job["table"]).decode("cp1252").split("\r\n")]
    rows = rows[job.get("skip_rows", 0):]
    column = job.get("numeric_column")
    if column is not None:
        rows = [r for r in rows if len(r) > column and r[column].isdigit()]
    names = [snake_case(r[0]) for r in rows if r[0].strip()]

    sprite = _load_def(game, job["def"])
    group = min(sprite.groups)
    suffixes = job.get("suffixes", [""])
    colors = sprite_colors(sprite.palette)
    frame = job.get("first_frame", 0)
    for name in names:
        name = job.get("rename", {}).get(name, name)
        for suffix in suffixes:
            if frame >= len(sprite.groups[group]):
                return
            asset_id = job["id_prefix"] + name + suffix
            yield asset_id, lambda i=asset_id, f=frame: output.write(
                f"{i}.png", sprite.frame(group, f, colors).to_png())
            frame += 1


@converter("frames")
def frames(game, output, job):
    """Single DEF frames picked by number. "trim" cuts off the empty border;
    "player_color" recolors interface art."""
    def work(asset_id, index):
        sprite = _load_def(game, job["def"])
        palette = sprite.palette
        if "player_color" in job:
            palette = _player_palette(game, palette, job["player_color"])
        image = sprite.frame(job.get("group", 0), index, sprite_colors(palette))
        if job.get("trim"):
            box = image.bounds()
            if box is None:
                raise ImageError(f"{job['def']}: frame {index} is empty")
            image = image.crop(box[0], box[1], box[2] - box[0], box[3] - box[1])
        output.write(f"{asset_id}.png", image.to_png())

    for asset_id, index in job["items"].items():
        yield asset_id, lambda i=asset_id, n=index: work(i, n)


@converter("menu_words")
def menu_words(game, output, job):
    """Main-menu buttons with another word, spelled with letters cut from the
    buttons in "buttons" ({DEF: [x, y] where it sits on the backdrop}). "letters"
    is {letter: {def, box: [left, top, right, bottom], erase?: [boxes]}}; each word
    is {def, word, top (its letters' first row), id}, written as <id>_normal,
    <id>_pressed and <id>_hover."""
    loaded = {}

    def button(name):
        if name not in loaded:
            sprite = _load_def(game, name)
            frames = [sprite.frame(0, i, sprite_colors(sprite.palette)) for i in range(3)]
            backdrop = decode_pcx(game.read("bitmaps", job["backdrop"]), job["backdrop"])
            loaded[name] = Button(frames, backdrop, tuple(job["buttons"][name]), job["pressed_shift"])
        return loaded[name]

    def work(word):
        letters = []
        for letter in word["word"]:
            source = job["letters"][letter]
            letters.append(button(source["def"]).letter(source["box"], source.get("erase", ())))
        frames = reletter(button(word["def"]), letters, word["top"])
        for state, image in zip(("normal", "pressed", "hover"), frames):
            output.write(f"{word['id']}_{state}.png", image.to_png())

    for word in job["words"]:
        yield word["id"], lambda w=word: work(w)


@converter("pictures")
def pictures(game, output, job):
    """The first frame of one DEF per id, such as map scenery and its shadows.
    "flag_color" [r, g, b] fills the owner's flag of a map place, left out
    otherwise. With it, "mirrored" also writes <id>_mirrored.png: the picture
    turned left to right with its flag still flying the way it did. With "fps",
    a DEF of more than one frame also becomes the animation <id>/ (and
    <id>_mirrored/), its "idle" group at that speed, anchored at the bottom left
    as the picture stands."""
    def work(asset_id, name):
        sprite = _load_def(game, name)
        flag = tuple(job["flag_color"]) if "flag_color" in job else None
        group = min(sprite.groups)
        count = len(sprite.groups[group]) if "fps" in job else 1
        images = [sprite.frame(group, i, sprite_colors(sprite.palette, flag)) for i in range(count)]
        output.write(f"{asset_id}.png", images[0].to_png())
        mirrored = []
        if flag and job.get("mirrored"):
            for index, image in enumerate(images):
                bare = sprite.frame(group, index, sprite_colors(sprite.palette))
                mirrored.append(_mirrored_keeping_flag(image, bare))
            output.write(f"{asset_id}_mirrored.png", mirrored[0].to_png())
        if count > 1:
            meta = {"fps": job["fps"], "anchor": [0, images[0].height]}
            _write_animation(output, asset_id, {"idle": images}, {"idle": dict(meta)})
            if mirrored:
                _write_animation(output, f"{asset_id}_mirrored", {"idle": mirrored}, {"idle": dict(meta)})

    for asset_id, name in job["items"].items():
        yield asset_id, lambda i=asset_id, n=name: work(i, n)


def _mirrored_keeping_flag(image, bare):
    """image turned left to right, its flag put back flying the way it did, from
    the mirrored pole. bare is the same picture without the flag: where the two
    differ is flag. The flag's dark outline (the pixels round it, up to the
    pole) moves with it. Where the turned flag lay, the picture is mended from
    the nearest pixels beside it if it lay over the building, or left empty if
    it flew in the open."""
    width, height = image.width, image.height

    def at(source, x, y):
        i = (y * width + x) * 4
        return bytes(source.pixels[i:i + 4])

    flag = {(x, y) for y in range(height) for x in range(width) if at(image, x, y) != at(bare, x, y)}
    out = Image(width, height)
    row = width * 4
    for y in range(height):
        line = image.pixels[y * row:(y + 1) * row]
        out.pixels[y * row:(y + 1) * row] = b"".join(reversed([line[x:x + 4] for x in range(0, row, 4)]))
    if not flag:
        return out
    pole = max(x for x, _ in flag)
    patch = set(flag)
    for x, y in flag:
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                if 0 <= x + dx <= pole and 0 <= y + dy < height:
                    patch.add((x + dx, y + dy))
    turned = {(width - 1 - x, y) for x, y in patch}

    def put(x, y, color):
        i = (y * width + x) * 4
        out.pixels[i:i + 4] = color

    def solid(x, y):
        return 0 <= x < width and 0 <= y < height and (x, y) not in turned and out.pixels[(y * width + x) * 4 + 3] == 255

    fills = {}
    for x, y in turned:
        found = []
        for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)):
            for step in range(1, 17):
                if solid(x + dx * step, y + dy * step):
                    found.append((step, at(out, x + dx * step, y + dy * step)))
                    break
        # Over the building: wall on at least three sides.
        fills[(x, y)] = min(found)[1] if len(found) >= 3 else bytes(4)
    for (x, y), color in fills.items():
        put(x, y, color)
    # The pole is two pixels wide and the flag's top row ends on its left one.
    shift = width - 2 - 2 * pole
    for x, y in patch:
        if 0 <= x + shift < width:
            put(x + shift, y, at(image, x, y))
    return out


@converter("scenery")
def scenery(game, output, job):
    """Map scenery from the game's object table: the first frame of each piece as
    <id_prefix><def name> (and every frame as <id_prefix><def name>/ where it has
    more than one), and <id_prefix>catalog.json:
    {terrain: [{id, kind, set, size: [w, h] in tiles, blocked: [[x, y], ...]}]}.
    blocked counts from the picture's top left. A set is a family of pieces named
    alike (avlautr0 to avlautr7), or those of one class where a family is too
    small. Which terrain a piece belongs to is the editor's, not where it may stand."""
    tile = job["tile"]
    classes = {number: kind for kind, numbers in job["kinds"].items() for number in numbers}
    pieces = {}
    rows = game.read("bitmaps", job["table"]).decode("cp1252").split("\r\n")
    for row in rows[1:]:
        columns = row.split()
        if len(columns) < 9 or not columns[0].lower().startswith(job["prefix"]):
            continue
        number = int(columns[5])
        if number not in classes:
            continue
        name = re.sub(r"\.def$", "", columns[0].lower())
        # The mask is 8 by 6 tiles, written from its bottom right corner.
        blocked = [(7 - i % 8, 5 - i // 8) for i, mark in enumerate(columns[1]) if mark == "0"]
        terrains = [job["terrain_order"][i] for i, mark in enumerate(reversed(columns[4]))
                    if mark == "1" and job["terrain_order"][i] in job["terrains"]]
        if blocked and terrains:
            pieces[name] = {"kind": classes[number], "class": number, "mask": blocked, "terrains": terrains}

    families = {}
    for name in pieces:
        families.setdefault(re.sub(r"\d+$", "", name), []).append(name)
    for family, names in families.items():
        for name in names:
            piece = pieces[name]
            piece["set"] = family if len(names) >= job["family_size"] else f"class_{piece['class']}"

    def picture(asset_id, name):
        sprite = _load_def(game, f"{name}.def")
        group, colors = min(sprite.groups), sprite_colors(sprite.palette)
        frames = [sprite.frame(group, i, colors) for i in range(len(sprite.groups[group]))]
        output.write(f"{asset_id}.png", frames[0].to_png())
        if len(frames) > 1:
            # Lava pools, volcanoes, kelp: <id>/ plays them, drawn like the still.
            _write_animation(output, asset_id, {"idle": frames},
                             {"idle": {"fps": job["fps"], "anchor": [0, 0]}})

    def catalog():
        found = {terrain: [] for terrain in job["terrains"]}
        for name, piece in sorted(pieces.items()):
            sprite = _load_def(game, f"{name}.def")
            size = [-(-sprite.width // tile), -(-sprite.height // tile)]
            # The mask's corner is the picture's.
            blocked = sorted({(x + size[0] - 8, y + size[1] - 6) for x, y in piece["mask"]
                              if x + size[0] - 8 >= 0 and y + size[1] - 6 >= 0})
            if not blocked:
                continue
            for terrain in piece["terrains"]:
                found[terrain].append({"id": job["id_prefix"] + name, "kind": piece["kind"],
                                       "set": piece["set"], "size": size,
                                       "blocked": [list(cell) for cell in blocked]})
        output.write_json(f"{job['id_prefix']}catalog.json", found)

    for name in sorted(pieces):
        asset_id = job["id_prefix"] + name
        yield asset_id, lambda i=asset_id, n=name: picture(i, n)
    yield job["id_prefix"] + "catalog", catalog


@converter("effects")
def effects(game, output, job):
    """Spell animations as <id>/sheet.png, anchored at the middle or bottom of the
    drawn area, or at "anchor_at" [x, y] in the DEF's own frame (such as the
    middle of a land mine whose blast is drawn off centre). "rotate" turns
    upright art to point right; "player_color" recolors art drawn in the
    owner's color (as for frames); "shift_hues" {"from": [low, high], "to": hue}
    turns palette colors with a hue in that range (degrees) to the given hue,
    keeping their brightness and strength (Cure's purple sparkles made blue).
    "group" takes that group of the DEF instead of its first (the battle Hero's
    casting). "trim" cuts off the empty border all its frames share (not with
    "rotate", "anchor_at" or "flag_mask"). "flag_mask" also writes <id>_flag, frame for frame on the same
    canvas: only the owner's flag of a map place (palette entry 5), in white, for
    the game to tint in the owner's colour."""
    def work(asset_id, item):
        sprite = _load_def(game, item["def"])
        group = item.get("group", min(sprite.groups))
        count = len(sprite.groups[group])
        rects = [sprite.rect(group, i) for i in range(count)]
        drawn = [r for r in rects if r[2] and r[3]]
        if not drawn:
            raise ImageError(f"{item['def']}: every frame is empty")
        left = min(r[0] for r in drawn)
        top = min(r[1] for r in drawn)
        width = max(r[0] + r[2] for r in drawn) - left
        height = max(r[1] + r[3] for r in drawn) - top
        palette = sprite.palette
        if "player_color" in item:
            palette = _player_palette(game, palette, item["player_color"])
        if "shift_hues" in item:
            palette = _shift_hues(palette, item["shift_hues"])
        colors = sprite_colors(palette)
        turn = item.get("rotate", False)
        def drawn_frames(frame_colors):
            frames = []
            for index, (x, y, w, h) in enumerate(rects):
                canvas = Image(width, height)
                if w and h:
                    canvas.copy_into(sprite.part(group, index, frame_colors), x - left, y - top)
                frames.append(canvas.rotated() if turn else canvas)
            return frames

        frames = drawn_frames(colors)
        if item.get("trim"):
            boxes = [b for b in (frame.bounds() for frame in frames) if b]
            x, y = min(b[0] for b in boxes), min(b[1] for b in boxes)
            width, height = max(b[2] for b in boxes) - x, max(b[3] for b in boxes) - y
            frames = [frame.crop(x, y, width, height) for frame in frames]
        output.write(f"{asset_id}.png", frames[count // 2].to_png())
        size = (height, width) if turn else (width, height)
        bottom = item.get("anchor") == "bottom"
        anchor = [size[0] // 2, size[1] if bottom else size[1] // 2]
        if "anchor_at" in item and not turn:
            anchor = [item["anchor_at"][0] - left, item["anchor_at"][1] - top]
        _write_animation(output, asset_id, {"idle": frames},
                         {"idle": {"fps": item["fps"], "anchor": anchor}})
        if item.get("flag_mask"):
            mask = [bytes((0, 0, 0, 0))] * 256
            mask[FLAG_ENTRY] = bytes((255, 255, 255, 255))
            flags = drawn_frames(mask)
            output.write(f"{asset_id}_flag.png", flags[count // 2].to_png())
            _write_animation(output, f"{asset_id}_flag", {"idle": flags},
                             {"idle": {"fps": item["fps"], "anchor": list(anchor)}})

    for asset_id, item in job["items"].items():
        yield asset_id, lambda i=asset_id, it=item: work(i, it)


def _shift_hues(palette, rule):
    """The palette with colors whose hue is within rule["from"] turned to
    rule["to"]. The marker colors (0-7) are left alone."""
    low, high = rule["from"]
    to = rule["to"] / 360.0
    out = bytearray(palette)
    for index in range(8, 256):
        r, g, b = (c / 255.0 for c in palette[index * 3:index * 3 + 3])
        hue, saturation, value = colorsys.rgb_to_hsv(r, g, b)
        if saturation > 0.0 and low <= hue * 360.0 <= high:
            out[index * 3:index * 3 + 3] = bytes(round(c * 255.0) for c in colorsys.hsv_to_rgb(to, saturation, value))
    return bytes(out)


@converter("fonts")
def fonts(game, output, job):
    """HoMM3's bitmap fonts as AngelCode BMFont: <id>.fnt beside <id>.png.
    A file holds the height at byte 5, 256 (left, width, right) records from byte
    32, then 256 offsets, then one byte per pixel: 0 clear, 1 shadow, 255 text."""
    def work(asset_id, name):
        data = game.read("bitmaps", name)
        height = data[5]
        metrics = [struct.unpack_from("<iIi", data, 32 + i * 12) for i in range(256)]
        offsets = struct.unpack_from("<256I", data, 32 + 256 * 12)
        start = 32 + 256 * 16
        glyph = lambda i: data[start + offsets[i]:start + offsets[i] + metrics[i][1] * height]

        # Sixteen glyphs a row, with a clear pixel around each.
        cell = max(m[1] for m in metrics) + 2
        atlas = Image(cell * 16, (height + 2) * 16)
        chars = []
        for code in range(32, 256):
            left, width, right = metrics[code]
            pixels = glyph(code)
            if len(pixels) != width * height:
                raise ImageError(f"{name}: glyph {code} runs past the end")
            try:
                point = ord(bytes([code]).decode("cp1252"))
            except UnicodeDecodeError:
                continue
            x, y = code % 16 * cell + 1, code // 16 * (height + 2) + 1
            for at, value in enumerate(pixels):
                if value:
                    color = (0, 0, 0, 255) if value == 1 else (255, 255, 255, value)
                    to = ((y + at // width) * atlas.width + x + at % width) * 4
                    atlas.pixels[to:to + 4] = bytes(color)
            chars.append(f"char id={point} x={x} y={y} width={width} height={height} "
                         f"xoffset={left} yoffset=0 xadvance={left + width + right} page=0 chnl=15")

        # The baseline is under the lowest text pixel of a capital.
        capital = glyph(ord("H"))
        base = max(at // metrics[ord("H")][1] for at, value in enumerate(capital) if value == 255) + 1
        page = asset_id.rsplit("/", 1)[-1] + ".png"
        text = [f'info face="{asset_id}" size={height} unicode=1',
                f"common lineHeight={height} base={base} scaleW={atlas.width} scaleH={atlas.height} pages=1",
                f'page id=0 file="{page}"', f"chars count={len(chars)}", *chars]
        output.write(f"{asset_id}.png", atlas.to_png())
        output.write(f"{asset_id}.fnt", ("\n".join(text) + "\n").encode("ascii"))

    for asset_id, name in job["items"].items():
        yield asset_id, lambda i=asset_id, n=name: work(i, n)


@converter("layers")
def layers(game, output, job):
    """Pictures that are placed on a scene, such as town buildings: every frame on
    the DEF's whole canvas, so the position they are given is the game's own.
    The game draws frame 0 under every frame, and some DEFs (Castle's hall,
    the Necromancy Amplifier) store only the moving part in the later frames,
    so each frame is laid over frame 0 here."""
    def work(asset_id, name):
        sprite = _load_def(game, name)
        group = min(sprite.groups)
        colors = sprite_colors(sprite.palette)
        frames = []
        for index in range(len(sprite.groups[group])):
            canvas = Image(sprite.width, sprite.height) if not frames \
                else Image(sprite.width, sprite.height, bytearray(frames[0].pixels))
            x, y, w, h = sprite.rect(group, index)
            if w and h:
                canvas.lay_over(sprite.part(group, index, colors), x, y)
            frames.append(canvas)
        output.write(f"{asset_id}.png", frames[0].to_png())
        _write_animation(output, asset_id, {"idle": frames},
                         {"idle": {"fps": job["fps"], "anchor": [0, 0]}})

    for asset_id, name in job["items"].items():
        yield asset_id, lambda i=asset_id, n=name: work(i, n)


@converter("tiles")
def tiles(game, output, job):
    """Same-sized DEF frames laid out in a grid, as one larger repeating tile.
    With "palette_cycle", <id>_<n>.png are its later steps (see cycle_steps).
    "shadow_colors" lists palette entries drawn as a shadow's edge: marker colors
    left over in the art."""
    def work():
        sprite = _load_def(game, job["def"])
        columns = job["columns"]
        rows = -(-len(job["frames"]) // columns)
        colors = shadowed(sprite_colors(sprite.palette), job.get("shadow_colors", []))
        steps = cycle_steps(colors, job.get("palette_cycle", []))
        for step, colors in enumerate(steps):
            out = Image(sprite.width * columns, sprite.height * rows)
            for position, index in enumerate(job["frames"]):
                out.copy_into(sprite.frame(job.get("group", 0), index, colors),
                              position % columns * sprite.width, position // columns * sprite.height)
            output.write(f"{job['id']}{f'_{step}' if step else ''}.png", out.to_png())

    yield job["id"], work


def shadowed(colors, entries):
    """The colors with these palette entries drawn as a shadow's edge."""
    return [bytes((0, 0, 0, 64)) if i in entries else color for i, color in enumerate(colors)]


def cycle_steps(colors, cycles):
    """HoMM3 animates water, lava and rivers by turning runs of palette entries:
    cycles is [[first, length], ...]. Returns the colors of every step until the
    picture repeats; at step n entry first + i shows as first + (i + n) % length."""
    count = 1
    for _, length in cycles:
        count = count * length // math.gcd(count, length)
    steps = []
    for step in range(count):
        shifted = list(colors)
        for first, length in cycles:
            for i in range(length):
                shifted[first + (i + step) % length] = colors[first + i]
        steps.append(shifted)
    return steps


@converter("cycled_frames")
def cycled_frames(game, output, job):
    """Each frame of a DEF as <id_prefix><frame>.png; with "palette_cycle", also as
    an animation <id_prefix><frame>/ of its palette steps at "fps" (rivers)."""
    sprite = _load_def(game, job["def"])
    group = min(sprite.groups)

    def work(asset_id, index):
        steps = cycle_steps(sprite_colors(sprite.palette), job.get("palette_cycle", []))
        frames = [sprite.frame(group, index, colors) for colors in steps]
        output.write(f"{asset_id}.png", frames[0].to_png())
        if len(frames) > 1:
            _write_animation(output, asset_id, {"idle": frames},
                             {"idle": {"fps": job["fps"], "anchor": [frames[0].width // 2, frames[0].height // 2]}})

    for index in range(len(sprite.groups[group])):
        asset_id = f"{job['id_prefix']}{index}"
        yield asset_id, lambda i=asset_id, n=index: work(i, n)


# The most pixels a leftover speck in a cleared area may have.
_SPECK_SIZE = 16


def clear_from(picture, x, y):
    """Makes the black area around (x, y) see-through, such as a frame's middle,
    and the specks left in it: the few near-black pixels HoMM3 has there that
    are a shade too light to count as black."""
    width, height, pixels = picture.width, picture.height, picture.pixels

    def neighbours(x, y):
        for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
            if 0 <= nx < width and 0 <= ny < height:
                yield nx, ny

    waiting = [(x, y)]
    while waiting:
        x, y = waiting.pop()
        at = (y * width + x) * 4
        if pixels[at + 3] and max(pixels[at:at + 3]) < 8:
            pixels[at + 3] = 0
            waiting.extend(neighbours(x, y))
    # A speck: a few opaque pixels, away from the picture's sides, that only
    # see-through pixels surround. The frame itself reaches the sides.
    seen = set()
    for start in range(width * height):
        if not pixels[start * 4 + 3] or start in seen:
            continue
        seen.add(start)
        group, waiting = [], [start]
        while waiting:
            at = waiting.pop()
            group.append(at)
            for nx, ny in neighbours(at % width, at // width):
                near = ny * width + nx
                if near not in seen and pixels[near * 4 + 3]:
                    seen.add(near)
                    waiting.append(near)
        if len(group) <= _SPECK_SIZE and not any(
                at % width in (0, width - 1) or at // width in (0, height - 1) for at in group):
            for at in group:
                pixels[at * 4 + 3] = 0
    return picture


# Colors a few pictures carry to mark see-through and shadow pixels, with how
# much of what is around each one stays.
_PICTURE_MARKERS = {
    bytes((0, 255, 255)): 1.0,
    bytes((255, 150, 255)): 0.75,
    bytes((255, 100, 255)): 0.5,
    bytes((255, 128, 255)): 0.5,
    bytes((0, 255, 0)): 0.75,
}


def paint_markers(picture):
    """Replaces marker pixels with the color around them, darkened for shadows,
    for pictures that have nothing under them to show through to."""
    width, height, pixels = picture.width, picture.height, picture.pixels
    waiting = {at // 4: _PICTURE_MARKERS[bytes(pixels[at:at + 3])]
               for at in range(0, len(pixels), 4) if bytes(pixels[at:at + 3]) in _PICTURE_MARKERS}
    # From the edges of each patch inwards.
    while waiting:
        painted = {}
        for index, kept in waiting.items():
            x, y = index % width, index // width
            around = [ny * width + nx
                      for ny in range(max(y - 1, 0), min(y + 2, height))
                      for nx in range(max(x - 1, 0), min(x + 2, width))
                      if ny * width + nx not in waiting]
            if around:
                painted[index] = bytes(
                    round(sum(pixels[i * 4 + c] for i in around) / len(around) * kept)
                    for c in range(3))
        if not painted:
            break
        for index, color in painted.items():
            pixels[index * 4:index * 4 + 3] = color
            del waiting[index]
    return picture


@converter("keyed")
def keyed(game, output, job):
    """PCX pictures with one color see-through, such as building outlines."""
    key = bytes(job["key"])

    def work(asset_id, name):
        picture = decode_pcx(game.read("bitmaps", name), name, key=key)
        output.write(f"{asset_id}.png", picture.to_png())

    for asset_id, name in job["items"].items():
        yield asset_id, lambda i=asset_id, n=name: work(i, n)


@converter("video")
def video(game, output, job):
    """Smacker videos as animations of one group, idle, at the video's own
    speed: HoMM3's turning spell book pages."""
    def work(asset_id, name):
        data = game.read("videos", name)
        rate, = struct.unpack_from("<i", data, 16)
        # Below zero: hundred-thousandths of a second a frame; above: thousandths.
        fps = 100000.0 / -rate if rate < 0 else 1000.0 / rate if rate > 0 else 10.0
        meta = {"idle": {"fps": round(fps, 2), "anchor": [0, 0]}}
        _write_animation(output, asset_id, {"idle": decode_smk(data, name)}, meta)

    for asset_id, name in job["items"].items():
        yield asset_id, lambda i=asset_id, n=name: work(i, n)


@converter("sprites")
def sprites(game, output, job):
    """PCX pictures with the sprites' see-through and shadow colors, such as the
    siege walls."""
    def work(asset_id, name):
        picture = decode_pcx(game.read("bitmaps", name), name, sprite=True)
        output.write(f"{asset_id}.png", picture.to_png())

    for asset_id, name in job["items"].items():
        yield asset_id, lambda i=asset_id, n=name: work(i, n)


@converter("kitbash")
def kitbash(game, output, job):
    """New sprite pictures put together from pieces of the game's own sprite
    PCXs, for art the game never drew, such as the bottom of a siege castle
    (docs/SIEGE-PLAN.md, "Kitbashing missing art"). Each item starts from a PCX
    ("base", in the top left corner of a canvas "size" [w, h] if given, so it
    can grow) or an empty canvas ("size") and runs its "steps" in order:

    - paste: source, box [x, y, w, h], at [x, y]; see-through pixels are skipped.
      Optional turn (quarter turns clockwise, done first) and flip (left to
      right), such as a straight stretch of moat turned to run along a wall.
    - stack: source, boxes, at [x, y]; the boxes are laid one under the other,
      round and round, down to the bottom of the canvas.
    - shade_round: columns [left, right], rows [top, bottom], light, dark. Makes
      a flat strip look like the front of a round tower: each column is darkened
      by how far it faces away from the light (light -1 is from the left, 0 from
      the front, 1 from the right; dark is the darkest factor), and columns
      outside are emptied.
    - round_foot: columns [left, right], sag. Empties what is below the tower's
      curved foot, which rises sag pixels from the middle to the sides.
    - erase: boxes [[x, y, w, h], ...] emptied, such as where a wall runs on
      behind a tower that now stands in front of it.
    - retexture: source, boxes, area [x, y, w, h]. Keeps the shape in area and
      refills its colors from the boxes, laid side by side in turn, each
      fading into the next over blend pixels: water turned on its side keeps
      its ripples level this way.
    - settle: area, optional line and ramp. Lowers each column in area until
      its lowest pixel is on the line (the area's deepest by default): a wobbly
      bank laid straight; over the first ramp columns only part of the way;
      smooth evens the drop over that many columns either side.
    - fade_away: mask {base and/or steps, built on a canvas of this size},
      full, fade. Keeps the picture whole within full pixels of the mask's
      pixels, fades it out over the next fade pixels and empties the rest: a
      wide bank cut down to a rim round its moat that melts into the ground.
    - bend: one layer of a moat run on round the castle's corner and along its
      closing wall (moat_bend.py, and the README's "Bending a moat").

    A step's "shared" names an entry of the job's own "shared", laid under it,
    so a moat and its bank are bent alike.
    """
    def work(asset_id, recipe):
        output.write(f"{asset_id}.png", build_kitbash(game, recipe).to_png())

    for asset_id, recipe in kitbash_recipes(job).items():
        yield asset_id, lambda i=asset_id, r=recipe: work(i, r)


def kitbash_recipes(job):
    """A kitbash job's items with each step's "shared" settings filled in, those
    of a fade_away's mask too."""
    shared = job.get("shared", {})

    def filled(recipe):
        out = dict(recipe)
        out["steps"] = []
        for step in recipe.get("steps", []):
            step = {**shared[step["shared"]], **step} if "shared" in step else dict(step)
            step.pop("shared", None)
            if "mask" in step:
                step["mask"] = filled(step["mask"])
            out["steps"].append(step)
        return out

    return {asset_id: filled(recipe) for asset_id, recipe in job["items"].items()}


def build_kitbash(game, recipe):
    """One kitbash item's picture, as an Image (see kitbash)."""
    pictures = {}

    def source(name):
        if name not in pictures:
            pictures[name] = decode_pcx(game.read("bitmaps", name), name, sprite=True)
        return pictures[name]

    if "base" in recipe:
        base = source(recipe["base"])
        out = Image(*recipe.get("size", [base.width, base.height]))
        out.paste(base, 0, 0)
    else:
        out = Image(*recipe["size"])
    for step in recipe["steps"]:
        _KITBASH_STEPS[step["do"]](out, step, source)
    return out


def _kitbash_paste(out, step, source):
    """Kitbash step: a box of a picture, turned and flipped as asked, pasted at a point."""
    piece = source(step["source"]).crop(*step["box"])
    for _ in range(step.get("turn", 0) % 4):
        piece = piece.rotated()
    if step.get("flip"):
        piece = _flipped(piece)
    out.paste(piece, *step["at"])


def _flipped(image):
    """Mirrored left to right."""
    out = Image(image.width, image.height)
    for y in range(image.height):
        for x in range(image.width):
            at = (y * image.width + x) * 4
            to = (y * image.width + image.width - 1 - x) * 4
            out.pixels[to:to + 4] = image.pixels[at:at + 4]
    return out


def _kitbash_stack(out, step, source):
    """Kitbash step: boxes of a picture stacked down from a point, in turn, to the bottom."""
    x, y = step["at"]
    picture = source(step["source"])
    turn = 0
    while y < out.height:
        box = step["boxes"][turn % len(step["boxes"])]
        out.paste(picture.crop(*box), x, y)
        y += box[3]
        turn += 1


def _kitbash_shade_round(out, step, source):
    """Kitbash step: shades a band of columns as a lit cylinder (light from one side, dark
    to the other); outside it, clear."""
    left, right = step["columns"]
    top, bottom = step["rows"]
    light, dark = step["light"], step["dark"]
    middle, radius = (left + right + 1) / 2, (right - left + 1) / 2
    for x in range(out.width):
        across = (x + 0.5 - middle) / radius
        if abs(across) > 1:
            factor = 0.0
        else:
            facing = (1 - across * across) ** 0.5 * (1 - light * light) ** 0.5 + across * light
            factor = dark + (1 - dark) * max(0.0, facing)
        for y in range(max(0, top), min(out.height, bottom)):
            at = (y * out.width + x) * 4
            if factor == 0.0:
                out.pixels[at:at + 4] = bytes(4)
                continue
            for c in range(3):
                out.pixels[at + c] = int(out.pixels[at + c] * factor)


def _kitbash_round_foot(out, step, source):
    """Kitbash step: rounds the bottom edge of a band of columns, clearing below a curve
    that sags by `sag` at its sides."""
    left, right = step["columns"]
    middle, radius = (left + right + 1) / 2, (right - left + 1) / 2
    for x in range(out.width):
        across = min(1.0, abs(x + 0.5 - middle) / radius)
        edge = out.height - 1 - round(step["sag"] * (1 - (1 - across * across) ** 0.5))
        for y in range(edge + 1, out.height):
            at = (y * out.width + x) * 4
            out.pixels[at:at + 4] = bytes(4)


def _kitbash_erase(out, step, source):
    """Kitbash step: clears boxes of the picture."""
    for x0, y0, width, height in step["boxes"]:
        for y in range(max(0, y0), min(out.height, y0 + height)):
            for x in range(max(0, x0), min(out.width, x0 + width)):
                at = (y * out.width + x) * 4
                out.pixels[at:at + 4] = bytes(4)


def _kitbash_retexture(out, step, source):
    """Keeps the shape in area and refills its colors from boxes, laid side by
    side in turn (and again downwards), each fading into the next over blend
    pixels, so neither a repeat nor a seam shows."""
    picture = source(step["source"])
    patches = [picture.crop(*box) for box in step["boxes"]]
    blend = step.get("blend", 0)
    x0, y0, width, height = step["area"]
    starts = [x0]  # where each patch begins; each overlaps the one before by blend
    while starts[-1] < x0 + width:
        starts.append(starts[-1] + patches[(len(starts) - 1) % len(patches)].width - blend)

    def color(turn, x, y):
        patch = patches[turn % len(patches)]
        at = (((y - y0) % patch.height) * patch.width + min(patch.width - 1, x - starts[turn])) * 4
        return patch.pixels[at:at + 3]

    for x in range(max(0, x0), min(out.width, x0 + width)):
        turn = max(t for t in range(len(starts)) if starts[t] <= x)
        fade = 0.0
        if turn > 0 and blend and x < starts[turn] + blend:
            fade = 1 - (x - starts[turn] + 0.5) / blend  # share of the patch before
        for y in range(max(0, y0), min(out.height, y0 + height)):
            at = (y * out.width + x) * 4
            if not out.pixels[at + 3]:
                continue
            mine = color(turn, x, y)
            if fade:
                before = color(turn - 1, x, y)
                mine = bytes(round(a * (1 - fade) + b * fade) for a, b in zip(mine, before))
            out.pixels[at:at + 3] = mine


def _kitbash_settle(out, step, source):
    """Lowers each column in area until its lowest visible pixel is on one line,
    the area's deepest unless line is given: a wobbly edge made straight. Over
    the first ramp columns it lowers them only part of the way, more and more,
    so the straight edge grows out of the wobbly one."""
    x0, y0, width, height = step["area"]
    columns = range(max(0, x0), min(out.width, x0 + width))
    rows = range(max(0, y0), min(out.height, y0 + height))

    def lowest(x):
        return max((y for y in rows if out.pixels[(y * out.width + x) * 4 + 3]), default=None)

    bottoms = {x: lowest(x) for x in columns}
    line = step.get("line", max((b for b in bottoms.values() if b is not None), default=0))
    ramp = step.get("ramp", 0)
    drops = {x: max(0, line - bottom) if bottom is not None else 0 for x, bottom in bottoms.items()}
    smooth = step.get("smooth", 0)
    if smooth:  # neighbours drop alike, so a stone moves whole instead of tearing
        near = lambda x: [drops[n] for n in range(x - smooth, x + smooth + 1) if n in drops]
        drops = {x: round(sum(near(x)) / len(near(x))) for x in drops}
    for x, bottom in bottoms.items():
        drop = drops[x]
        if ramp and x - x0 < ramp:
            drop = round(drop * (x - x0 + 1) / (ramp + 1))
        if drop <= 0:
            continue
        for y in reversed(rows):
            to = (y * out.width + x) * 4
            above = y - drop
            if above >= rows.start:
                at = (above * out.width + x) * 4
                out.pixels[to:to + 4] = out.pixels[at:at + 4]
            else:
                out.pixels[to:to + 4] = bytes(4)


def _kitbash_fade_away(out, step, source):
    """Keeps the picture near the mask's pixels and fades it out further off.
    The mask is built like a kitbash item, on a canvas the size of this one."""
    mask = Image(out.width, out.height)
    recipe = step["mask"]
    if "base" in recipe:
        mask.paste(source(recipe["base"]), 0, 0)
    for inner in recipe.get("steps", []):
        _KITBASH_STEPS[inner["do"]](mask, inner, source)
    width, height = out.width, out.height
    # Chamfer distance to the mask (3 a straight step, 4 a diagonal one), in two sweeps.
    far = 3 * (width + height)
    distance = [0 if mask.pixels[i * 4 + 3] else far for i in range(width * height)]
    for y in range(height):
        row = y * width
        for x in range(width):
            i = row + x
            best = distance[i]
            if best:
                if x and distance[i - 1] + 3 < best:
                    best = distance[i - 1] + 3
                if y:
                    if distance[i - width] + 3 < best:
                        best = distance[i - width] + 3
                    if x and distance[i - width - 1] + 4 < best:
                        best = distance[i - width - 1] + 4
                    if x < width - 1 and distance[i - width + 1] + 4 < best:
                        best = distance[i - width + 1] + 4
                distance[i] = best
    for y in range(height - 1, -1, -1):
        row = y * width
        for x in range(width - 1, -1, -1):
            i = row + x
            best = distance[i]
            if best:
                if x < width - 1 and distance[i + 1] + 3 < best:
                    best = distance[i + 1] + 3
                if y < height - 1:
                    if distance[i + width] + 3 < best:
                        best = distance[i + width] + 3
                    if x < width - 1 and distance[i + width + 1] + 4 < best:
                        best = distance[i + width + 1] + 4
                    if x and distance[i + width - 1] + 4 < best:
                        best = distance[i + width - 1] + 4
                distance[i] = best
    full, fade = step["full"] * 3, max(1, step["fade"] * 3)
    for i, away in enumerate(distance):
        if away <= full or not out.pixels[i * 4 + 3]:
            continue
        kept = 1 - (away - full) / fade
        if kept <= 0:
            out.pixels[i * 4:i * 4 + 4] = bytes(4)
        else:
            out.pixels[i * 4 + 3] = int(out.pixels[i * 4 + 3] * kept)


def _kitbash_bend(out, step, source):
    """Kitbash step: a layer of a moat bent round the castle's corner."""
    moat_bend.bend(out, step, source, _kitbash_retexture)


_KITBASH_STEPS = {"paste": _kitbash_paste, "stack": _kitbash_stack, "shade_round": _kitbash_shade_round,
                  "round_foot": _kitbash_round_foot, "erase": _kitbash_erase,
                  "retexture": _kitbash_retexture, "settle": _kitbash_settle,
                  "fade_away": _kitbash_fade_away, "bend": _kitbash_bend}


@converter("texts")
def texts(game, output, job):
    """Descriptions from the game's tables as <id>.json: {key: text}. tables is
    {file: {key: row}}; the text is the row's second column, or job["column"]
    (0 for a one-column file such as GENRLTXT.TXT, whose quoted lines double
    their inner quotes)."""
    column = int(job.get("column", 1))

    def work():
        found = {}
        for name, items in job["tables"].items():
            rows = game.read("bitmaps", name).decode("cp1252").split("\r\n")
            for key, row in items.items():
                columns = rows[row].split("\t")
                if len(columns) <= column:
                    raise ImageError(f"{name}: row {row} has no description")
                text = columns[column].strip()
                if column == 0 and len(text) > 1 and text.startswith('"') and text.endswith('"'):
                    text = text[1:-1].replace('""', '"')
                found[key] = text if column == 0 else text.strip('"')
        output.write_json(f"{job['id']}.json", found)

    yield job["id"], work


@converter("level_texts")
def level_texts(game, output, job):
    """What a table says at each level, as <id>.json: {key: [Basic, Advanced,
    Expert]}. items is {key: name in the first column}. The three texts are the
    columns before the last, each under a {heading} that is left out."""
    def work():
        table = io.StringIO(game.read("bitmaps", job["source"]).decode("cp1252"), newline="")
        rows = {row[0].strip(): row for row in csv.reader(table, delimiter="	") if row}
        found = {}
        for key, name in job["items"].items():
            if name not in rows or len(rows[name]) < 5:
                raise ImageError(f"{job['source']}: no texts for '{name}'")
            found[key] = [" ".join(re.sub(r"^\s*\{[^}]*\}", "", text).split())
                          for text in rows[name][-4:-1]]
        output.write_json(f"{job['id']}.json", found)

    yield job["id"], work


@converter("document")
def document(game, output, job):
    """A whole text file, such as the credits, as <id>.json: {key: text}."""
    def work():
        text = game.read("bitmaps", job["source"]).decode("cp1252")
        lines = [line.strip().strip('"') for line in text.split("\r\n")]
        output.write_json(f"{job['id']}.json", {job["key"]: "\n".join(lines).strip()})

    yield job["id"], work


@converter("image")
def image(game, output, job):
    """A PCX picture. "player_color" recolors interface art from blue to that
    player's; "crop" cuts a rectangle; "clear_from" empties a black area;
    "paint_markers" paints over see-through and shadow marker colors."""
    def work():
        recolor = None
        if "player_color" in job:
            recolor = lambda palette: _player_palette(game, palette, job["player_color"])
        picture = decode_pcx(game.read("bitmaps", job["source"]), job["source"], recolor)
        if "crop" in job:
            picture = picture.crop(*job["crop"])
        if "clear_from" in job:
            picture = clear_from(picture, *job["clear_from"])
        if job.get("paint_markers"):
            picture = paint_markers(picture)
        if "clear_tile" in job:
            _clear_tile(game, picture, job["clear_tile"])
        output.write(f"{job['id']}.png", picture.to_png())

    yield job["id"], work


def _clear_tile(game, picture, job):
    """Empties the pixels of a box that show the bare texture the picture was painted from."""
    tile = decode_pcx(game.read("bitmaps", job["fill"]), job["fill"])
    left, top, width, height = job["box"]
    for y in range(top, top + height):
        for x in range(left, left + width):
            to, i = (y * picture.width + x) * 4, _tile_pixel(tile, job["at"], x, y)
            if all(abs(picture.pixels[to + n] - tile.pixels[i + n]) <= job["within"] for n in range(3)):
                picture.pixels[to + 3] = 0


def _tile(texture, width, height):
    """A picture of that size covered with the texture, repeated from the top left."""
    out = Image(width, height)
    for y in range(0, height, texture.height):
        for x in range(0, width, texture.width):
            out.copy_into(texture.crop(0, 0, min(texture.width, width - x),
                                       min(texture.height, height - y)), x, y)
    return out


def _tile_pixel(tile, at, x, y):
    """Where in the tile's pixels a picture painted from it takes its pixel (x, y);
    "at" is the tile's pixel in the picture's top left corner."""
    return ((y + at[1]) % tile.height * tile.width + (x + at[0]) % tile.width) * 4


def _recolored(tile, picture, box, at):
    """The tile in the colours a picture painted from it has in a bare box: for each
    channel the straight line from the tile's brightness that fits the box best."""
    light = lambda i: 0.299 * tile.pixels[i] + 0.587 * tile.pixels[i + 1] + 0.114 * tile.pixels[i + 2]
    left, top, width, height = box
    spots = [(light(_tile_pixel(tile, at, x, y)), (y * picture.width + x) * 4)
             for y in range(top, top + height) for x in range(left, left + width)]
    mean = sum(value for value, _ in spots) / len(spots)
    spread = sum((value - mean) ** 2 for value, _ in spots) or 1.0
    lines = []
    for channel in range(3):
        middle = sum(picture.pixels[i + channel] for _, i in spots) / len(spots)
        slope = sum((value - mean) * picture.pixels[i + channel] for value, i in spots) / spread
        lines.append((slope, middle - slope * mean))
    out = Image(tile.width, tile.height)
    for i in range(0, len(tile.pixels), 4):
        value = light(i)
        out.pixels[i:i + 4] = bytes([*(max(0, min(255, round(a * value + b))) for a, b in lines), 255])
    return out


@converter("recolored_tile")
def recolored_tile(game, output, job):
    """A repeating texture in the colours of a window HoMM3 painted from it."""
    def work():
        tile = decode_pcx(game.read("bitmaps", job["fill"]), job["fill"])
        picture = decode_pcx(game.read("bitmaps", job["source"]), job["source"])
        output.write(f"{job['id']}.png", _recolored(tile, picture, job["box"], job["at"]).to_png())

    yield job["id"], work


@converter("blank_buttons")
def blank_buttons(game, output, job):
    """Nine-slice buttons without a word or sign, from ones painted from a repeating
    texture: their edges round the whole texture in their own colours."""
    def work(asset_id, index, at):
        art = _load_def(game, job["def"])
        art = art.frame(0, index, sprite_colors(art.palette))
        tile = decode_pcx(game.read("bitmaps", job["fill"]), job["fill"])
        margin, (left, top, width, height) = job["margin"], job["box"]
        fill = _recolored(tile, art, job["box"], at)
        out = Image(tile.width + 2 * margin, tile.height + 2 * margin)
        far_x, far_y = out.width - margin, out.height - margin
        for y in range(out.height):
            for x in range(out.width):
                # An edge takes the bare box's columns or rows in turn, the corners stay.
                if margin <= x < far_x and margin <= y < far_y:
                    source, i = fill, _tile_pixel(tile, at, x, y)
                else:
                    from_x = x if x < margin else x - out.width + art.width if x >= far_x else left + (x - margin) % width
                    from_y = y if y < margin else y - out.height + art.height if y >= far_y else top + (y - margin) % height
                    source, i = art, (from_y * art.width + from_x) * 4
                to = (y * out.width + x) * 4
                out.pixels[to:to + 4] = source.pixels[i:i + 4]
        output.write(f"{asset_id}.png", out.to_png())

    for asset_id, (index, at) in job["items"].items():
        yield asset_id, lambda i=asset_id, n=index, a=at: work(i, n, a)


@converter("window_frame")
def window_frame(game, output, job):
    """A nine-slice window from the dialog border pieces around a tiled fill.
    "fill_like" gives the fill the colours of a window painted from it. Without a
    fill only the border is drawn, round a see-through middle "size" wide."""
    def work():
        sprite = _load_def(game, job["def"])
        palette = _player_palette(game, sprite.palette, job.get("player_color", 0))
        colors = sprite_colors(palette)
        margin = job["margin"]
        fill = decode_pcx(game.read("bitmaps", job["fill"]), job["fill"]) if "fill" in job else None
        if "fill_like" in job:
            like = job["fill_like"]
            picture = decode_pcx(game.read("bitmaps", like["source"]), like["source"])
            fill = _recolored(fill, picture, like["box"], like["at"])
        size = (fill.width if fill else job["size"]) + 2 * margin
        out = _tile(fill, size, size) if fill else Image(size, size)
        piece = lambda index: sprite.frame(0, index, colors)

        edges = job["edges"]
        for x in range(margin, size - margin, sprite.width):
            run = min(sprite.width, size - margin - x)
            out.paste(piece(edges["top"]).crop(0, 0, run, margin), x, 0)
            out.paste(piece(edges["bottom"]).crop(0, sprite.height - margin, run, margin),
                      x, size - margin)
        for y in range(margin, size - margin, sprite.height):
            run = min(sprite.height, size - margin - y)
            out.paste(piece(edges["left"]).crop(0, 0, margin, run), 0, y)
            out.paste(piece(edges["right"]).crop(sprite.width - margin, 0, margin, run),
                      size - margin, y)
        far_x, far_y = sprite.width - margin, sprite.height - margin
        corners = [(0, 0, 0, 0), (far_x, 0, size - margin, 0),
                   (0, far_y, 0, size - margin), (far_x, far_y, size - margin, size - margin)]
        for index, (cut_x, cut_y, x, y) in zip(job["corners"], corners):
            out.paste(piece(index).crop(cut_x, cut_y, margin, margin), x, y)
        output.write(f"{job['id']}.png", out.to_png())

    yield job["id"], work


@converter("bevel")
def bevel(game, output, job):
    """A button or panel made from a game texture: the game has no blank ones. Inside
    "margin" (the nine-slice's) lies the whole texture once: its edges meet only then."""
    def work():
        fill = decode_pcx(game.read("bitmaps", job["fill"]), job["fill"])
        width, height = fill.width + 2 * job["margin"], fill.height + 2 * job["margin"]
        out = _tile(fill, width, height)
        pixels = out.pixels
        light = {"raised": 1.7, "sunken": 0.5, "flat": 1.0}[job["edge"]]
        dark = {"raised": 0.5, "sunken": 1.5, "flat": 1.0}[job["edge"]]
        for y in range(height):
            for x in range(width):
                at = (y * width + x) * 4
                color = pixels[at:at + 3]
                if job.get("gray"):
                    color = [sum(color) // 3] * 3
                edge = min(x, y, width - 1 - x, height - 1 - y)
                factor = job["brightness"]
                if 1 <= edge <= 3:
                    factor *= light if min(x, y) <= min(width - 1 - x, height - 1 - y) else dark
                color = job["border"] if edge == 0 else [min(255, int(c * factor)) for c in color]
                pixels[at:at + 3] = bytes(color)
        output.write(f"{job['id']}.png", out.to_png())

    yield job["id"], work


def _sound(game, output, asset_id, name):
    """A game sound as <id>.wav."""
    output.write(f"{asset_id}.wav", to_pcm_wav(game.read("sounds", name)))


@converter("sounds")
def sounds(game, output, job):
    for asset_id, name in job["items"].items():
        yield asset_id, lambda i=asset_id, n=name: _sound(game, output, i, f"{n}.wav")


@converter("music")
def music(game, output, job):
    # Music is already MP3 and is copied unchanged.
    for asset_id, name in job["items"].items():
        yield asset_id, lambda i=asset_id, n=name: output.write(
            f"{i}.mp3", game.read_music(n + ".mp3"))


def find_puzzle_table(program, towns, pieces=48):
    """The puzzle pieces' spots and reveal order, from the game's program. The
    program keeps, Town by Town in the game's order, the pieces' x then y as
    16-bit numbers, and after all of them each Town's pieces in the order they
    are uncovered. Found by that shape, not by an address, so other builds of
    the program work too. Returns {town: [[x, y, rank], ...]}, piece k first,
    where rank 0 is the first piece uncovered."""
    count = len(towns)
    spots = count * pieces * 4
    order_size = pieces * 2
    wanted = list(range(pieces))

    def is_order(at):
        values = struct.unpack_from(f"<{pieces}h", program, at)
        return sorted(values) == wanted

    at = spots
    while at + count * order_size <= len(program):
        # Cheap test first: each number is below 256, so its high byte is 0.
        if program[at + 1] == 0 and program[at + 3] == 0 and is_order(at) \
                and all(is_order(at + i * order_size) for i in range(1, count)):
            start = at - spots
            table = {}
            for i, town in enumerate(towns):
                base = start + i * pieces * 4
                xs = struct.unpack_from(f"<{pieces}h", program, base)
                ys = struct.unpack_from(f"<{pieces}h", program, base + pieces * 2)
                order = struct.unpack_from(f"<{pieces}h", program, at + i * order_size)
                if not all(0 <= x < 800 and 0 <= y < 600 for x, y in zip(xs, ys)):
                    break
                rank = {piece: n for n, piece in enumerate(order)}
                table[town] = [[xs[k], ys[k], rank[k]] for k in range(pieces)]
            else:
                return table
        at += 2
    raise ValueError("the puzzle table is not in the game's program")


@converter("puzzle_table")
def puzzle_table(game, output, job):
    """<id>.json: each Town's puzzle pieces as [x, y, rank], read from the
    game's program (see find_puzzle_table)."""
    def work():
        from import_assets import child
        path = child(game.folder, job["source"])
        if not path.is_file():
            raise ValueError(f"'{job['source']}' is missing")
        output.write_json(f"{job['id']}.json", {"pieces": find_puzzle_table(path.read_bytes(), job["towns"])})

    yield job["id"], work


def _pe_resources(program, kind):
    """{resource id: bytes} of one resource type in a Windows program."""
    pe = struct.unpack_from("<I", program, 0x3C)[0]
    sections, optional_size = struct.unpack_from("<H", program, pe + 6)[0], struct.unpack_from("<H", program, pe + 20)[0]
    optional = pe + 24
    directories = optional + (96 if struct.unpack_from("<H", program, optional)[0] == 0x10B else 112)
    table_rva = struct.unpack_from("<I", program, directories + 2 * 8)[0]
    spans = []
    for i in range(sections):
        at = optional + optional_size + i * 40
        virtual_size, virtual, raw_size, raw = struct.unpack_from("<IIII", program, at + 8)
        spans.append((virtual, max(virtual_size, raw_size), raw))

    def offset(rva):
        for virtual, size, raw in spans:
            if virtual <= rva < virtual + size:
                return rva - virtual + raw
        raise ValueError("a resource lies outside the program's sections")

    base = offset(table_rva)

    def entries(at):
        count = sum(struct.unpack_from("<HH", program, at + 12))
        return [struct.unpack_from("<II", program, at + 16 + i * 8) for i in range(count)]

    found = {}
    for type_id, to in entries(base):
        if type_id != kind:
            continue
        for name, to_name in entries(base + (to & 0x7FFFFFFF)):
            for _, to_language in entries(base + (to_name & 0x7FFFFFFF))[:1]:
                rva, size = struct.unpack_from("<II", program, base + to_language)
                found[name] = program[offset(rva):offset(rva) + size]
    return found


def _icon_image(data):
    """One icon picture from a program's resources (a DIB with its mask) as an Image."""
    if data[:4] == b"\x89PNG":
        raise ValueError("PNG icons are not read")
    header, width, height, _, bits, compression, _, _, _, used = struct.unpack_from("<IiiHHIIiiI", data, 0)
    if compression or bits not in (4, 8, 24, 32):
        raise ValueError(f"unsupported icon: {bits} bits, compression {compression}")
    height //= 2
    colors = used or (1 << bits if bits <= 8 else 0)
    palette = [data[header + i * 4:header + i * 4 + 3] for i in range(colors)]
    pixels_at = header + colors * 4
    stride = (width * bits + 31) // 32 * 4
    mask_at = pixels_at + stride * height
    mask_stride = (width + 31) // 32 * 4
    image = Image(width, height)
    for y in range(height):
        row = pixels_at + (height - 1 - y) * stride
        mask = mask_at + (height - 1 - y) * mask_stride
        for x in range(width):
            if bits == 4:
                b, g, r = palette[(data[row + x // 2] >> (4 if x % 2 == 0 else 0)) & 15]
            elif bits == 8:
                b, g, r = palette[data[row + x]]
            else:
                b, g, r = data[row + x * bits // 8:row + x * bits // 8 + 3]
            if bits == 32:
                alpha = data[row + x * 4 + 3]
            else:
                alpha = 0 if data[mask + x // 8] >> (7 - x % 8) & 1 else 255
            image.pixels[(y * width + x) * 4:(y * width + x) * 4 + 4] = bytes((r, g, b, alpha))
    return image


@converter("program_icon")
def program_icon(game, output, job):
    """<id>.png: the largest, most colourful icon in a program of the install
    ("source"), such as the game's own, for the window."""
    def work():
        from import_assets import child
        path = child(game.folder, job["source"])
        if not path.is_file():
            raise ValueError(f"'{job['source']}' is missing")
        program = path.read_bytes()
        icons = _pe_resources(program, 3)
        best = None
        for group in _pe_resources(program, 14).values():
            for i in range(struct.unpack_from("<H", group, 4)[0]):
                width, _, _, _, _, bits, _, icon_id = struct.unpack_from("<BBBBHHIH", group, 6 + i * 14)
                rank = (width or 256, bits)
                if icon_id in icons and icons[icon_id][:4] != b"\x89PNG" and (best is None or rank > best[0]):
                    best = (rank, icon_id)
        if best is None:
            raise ValueError(f"'{job['source']}' has no icon")
        output.write(f"{job['id']}.png", _icon_image(icons[best[1]]).to_png())

    yield job["id"], work
