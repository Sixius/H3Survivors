"""Siege castle previews without the game, for kitbashing a new town's castle
(docs/SIEGE-PLAN.md, "Kitbashing missing art").

compose() draws a town's castle as data/siege.json lays it: every piece at its
spot on HoMM3's 800x556 battlefield and again mirrored across mirror_x, flat
pieces first, then the rest in their listed order, then the tower shooters with
the battlements that cover them. Pictures come from the install by the asset
map's own recipes (sprites, kitbash, image), so an edited recipe shows at once.

find_repeats() compares a picture with itself shifted, to find where a slanted
wall's stones repeat (the shift to paste its last rows at).

Standard library only. Pure functions; the command line is in import_assets.py.
"""
from converters import build_kitbash, kitbash_recipes
from images import Def, Image, ImageError, decode_pcx, sprite_colors

STATES = ("intact", "damaged", "destroyed")


class PreviewError(Exception):
    """A problem to show the user as is."""


def town_rules(siege, town=""):
    """siege.json for town (the file's own town if empty), its entry under
    "towns" laid over the rest as SiegeRules.read does in the game: dictionaries
    merged key by key, everything else replaced."""
    rules = {key: value for key, value in siege.items() if key != "towns"}
    town = town or siege["town"]
    if town == siege["town"]:
        return rules
    towns = siege.get("towns", {})
    if town not in towns:
        names = [siege["town"]] + list(towns)
        raise PreviewError(f"siege.json has no castle for {town} (choose from {', '.join(names)})")
    rules = _lay_over(rules, towns[town])
    rules["town"] = town
    return rules


def _lay_over(base, over):
    """base with over's keys laid over it, dictionaries merged all the way down."""
    out = dict(base)
    for key, value in over.items():
        if isinstance(out.get(key), dict) and isinstance(value, dict):
            out[key] = _lay_over(out[key], value)
        else:
            out[key] = value
    return out


def art_recipes(asset_map):
    """{art id: (kind, recipe)} for the jobs a castle is made of: ("sprite",
    PCX name), ("kitbash", recipe) and ("image", PCX name)."""
    found = {}
    for job in asset_map["jobs"]:
        kind = job.get("type")
        if kind == "sprites":
            for art, name in job["items"].items():
                found[art] = ("sprite", name)
        elif kind == "kitbash":
            for art, recipe in kitbash_recipes(job).items():
                found[art] = ("kitbash", recipe)
        elif kind == "image" and "crop" not in job and "player_color" not in job:
            found[job["id"]] = ("image", job["source"])
    return found


class Pictures:
    """Castle pictures by art id, made from the install and kept."""

    def __init__(self, game, asset_map):
        self.game = game
        self.recipes = art_recipes(asset_map)
        self.asset_map = asset_map
        self._made = {}

    def get(self, art):
        """A piece of art as its job makes it, made once."""
        if art not in self._made:
            if art not in self.recipes:
                raise PreviewError(f"'{art}' is not made by a sprites, kitbash or image job in asset_map.json")
            kind, recipe = self.recipes[art]
            if kind == "kitbash":
                self._made[art] = build_kitbash(self.game, recipe)
            else:
                self._made[art] = decode_pcx(self.game.read("bitmaps", recipe), recipe, sprite=kind == "sprite")
        return self._made[art]

    def creature(self, creature_id):
        """(idle frame on the DEF's whole canvas, feet (x, y)) for a creature of
        the creature animations job, its feet found as the importer does."""
        for job in self.asset_map["jobs"]:
            if job.get("type") == "animations" and creature_id in job.get("items", {}):
                item = job["items"][creature_id]
                sprite = Def(self.game.read("sprites", item["def"]), item["def"])
                candidates = item.get("groups", {}).get("idle", job["groups"]["idle"])
                group = next((g for g in candidates if sprite.groups.get(g)), None)
                if group is None:
                    raise PreviewError(f"{item['def']}: no idle animation")
                body = sprite.frame(group, 0, sprite_colors(sprite.palette, shadows=False)).bounds()
                if body is None:
                    raise ImageError(f"{item['def']}: the idle frame is empty")
                frame = sprite.frame(group, 0, sprite_colors(sprite.palette))
                return frame, ((body[0] + body[2]) // 2, body[3])
        raise PreviewError(f"no creature '{creature_id}' in the animations jobs")


def flipped(image):
    """Mirrored left to right."""
    out = Image(image.width, image.height)
    row = image.width * 4
    for y in range(image.height):
        line = image.pixels[y * row:(y + 1) * row]
        pixels = [line[x:x + 4] for x in range(0, row, 4)]
        out.pixels[y * row:(y + 1) * row] = b"".join(reversed(pixels))
    return out


def enlarged(image, factor):
    """Each pixel made factor x factor, for looking at seams."""
    if factor == 1:
        return image
    out = Image(image.width * factor, image.height * factor)
    row = image.width * 4
    for y in range(image.height):
        line = image.pixels[y * row:(y + 1) * row]
        wide = b"".join(bytes(line[x:x + 4]) * factor for x in range(0, row, 4))
        for k in range(factor):
            start = (y * factor + k) * len(wide)
            out.pixels[start:start + len(wide)] = wide
    return out


def placed(rules, state="intact", sections=None, gate_open=False):
    """The pieces to draw, in order, as (art id, x, y, mirrored): flat pieces
    first (moat, bank, and the bridge while a gate is open or broken), then the
    rest as listed, each followed by its mirror image across mirror_x unless it is
    whole. state is
    the look of the breakable sections named in sections (all if None)."""
    if state not in STATES:
        raise PreviewError(f"state must be one of {', '.join(STATES)}")
    flat, upright = [], []
    for piece in rules["pieces"]:
        art = piece["art"]
        section = piece.get("section")
        if piece.get("bridge"):
            if state == "destroyed" and (sections is None or piece["bridge"] in sections) and "destroyed" in piece:
                art = piece["destroyed"]
            elif not gate_open:
                continue
        elif section and state != "intact" and (sections is None or section in sections):
            art = piece.get(state, art)
        (flat if piece.get("flat") else upright).append((art, piece["at"], piece.get("whole", False)))
    return [(art, at[0], at[1], mirrored) for art, at, whole in flat + upright
            for mirrored in ((False,) if whole else (False, True))]


def compose(rules, pictures, state="intact", sections=None, gate_open=False, shooters=False,
            courtyard=False, box=None, background=(96, 96, 96)):
    """The castle as one Image over box [x, y, w, h] on the battlefield (all of
    it with a margin if None)."""
    mirror_x = rules["mirror_x"]
    pieces = []
    for art, x, y, mirrored in placed(rules, state, sections, gate_open):
        picture = pictures.get(art)
        if mirrored:
            pieces.append((flipped(picture), mirror_x * 2 - x - picture.width, y))
        else:
            pieces.append((picture, x, y))
    if box is None:
        left = min(x for _, x, _ in pieces) - 20
        top = min(y for _, _, y in pieces) - 20
        right = max(x + p.width for p, x, _ in pieces) + 20
        bottom = max(y + p.height for p, _, y in pieces) + 20
        box = [left, top, right - left, bottom - top]
    x0, y0, width, height = [int(v) for v in box]
    out = Image(width, height, bytearray(bytes((*background, 255)) * (width * height)))
    if courtyard and rules.get("courtyard", {}).get("art"):
        ground = pictures.get(rules["courtyard"]["art"])
        out.paste(ground, -x0, -y0)
        out.paste(flipped(ground), mirror_x * 2 - ground.width - x0, -y0)
    for picture, x, y in pieces:
        out.lay_over(picture, int(x) - x0, int(y) - y0)
    if shooters:
        for picture, x, y in tower_shooters(rules, pictures):
            out.lay_over(picture, int(x) - x0, int(y) - y0)
    return out


def tower_shooters(rules, pictures):
    """(picture, x, y) for each tower's shooter and the battlements over it, as
    SiegeGarrison stands them: feet at stand (mirrored for the east side unless
    middle), facing out of the castle, nothing below cut drawn; each cover's rows
    crop its picture, both lays it either way round."""
    towers = rules["garrison"]["towers"]
    frame, feet = pictures.creature(towers["shooter"])
    facing_left = flipped(frame)
    mirror_x = rules["mirror_x"]
    out = []
    for post in towers["posts"]:
        for mirrored in ([False] if post.get("middle") else [False, True]):
            stand_x, stand_y = post["stand"]
            if mirrored:
                stand_x = mirror_x * 2 - stand_x
            # Defenders face out: the west one left (the art faces right).
            picture = frame if mirrored else facing_left
            foot_x = feet[0] if mirrored else frame.width - feet[0]
            top = stand_y - feet[1]
            cut = post.get("cut", stand_y)
            rows = max(0, min(picture.height, int(cut - top)))
            if rows:
                out.append((picture.crop(0, 0, picture.width, rows), stand_x - foot_x, top))
            for cover in post["covers"]:
                art = pictures.get(cover["art"])
                first, last = cover.get("rows", [0, art.height])
                part = art.crop(0, first, art.width, last - first)
                for flip in ([mirrored, not mirrored] if cover.get("both") else [mirrored]):
                    x = cover["at"][0]
                    if flip:
                        x = mirror_x * 2 - x - art.width
                    out.append((flipped(part) if flip else part, x, cover["at"][1] + first))
    return out


def find_repeats(image, box=None, dx_range=(0, 45), dy_range=(10, 70), best=6, least_overlap=800):
    """Shifts (dx, dy) at which the picture matches itself best, as
    [(mean color difference, dx, dy, pixels compared)], best first: where a
    slanted wall's stones repeat along its slope. box [x, y, w, h] limits the
    rows and columns compared."""
    x0, y0, width, height = box or [0, 0, image.width, image.height]
    pixels, stride = image.pixels, image.width
    found = []
    for dy in range(dy_range[0], dy_range[1] + 1):
        for dx in range(dx_range[0], dx_range[1] + 1):
            total = count = 0
            for y in range(y0, min(y0 + height, image.height) - dy):
                row, below = y * stride, (y + dy) * stride
                for x in range(x0, min(x0 + width, image.width) - dx):
                    a, b = (row + x) * 4, (below + x + dx) * 4
                    if pixels[a + 3] == 255 and pixels[b + 3] == 255:
                        total += (abs(pixels[a] - pixels[b]) + abs(pixels[a + 1] - pixels[b + 1])
                                  + abs(pixels[a + 2] - pixels[b + 2]))
                        count += 1
            if count >= least_overlap:
                found.append((total / count / 3, dx, dy, count))
    found.sort()
    return found[:best]



def run_on(image, dx, dy, times=3):
    """The picture with its last dy rows pasted on below it times times, each
    dx further right: what a kitbash recipe makes of that repeat."""
    out = Image(image.width + dx * times, image.height + dy * times)
    out.paste(image, 0, 0)
    rows = image.crop(0, image.height - dy, image.width, dy)
    for turn in range(1, times + 1):
        out.paste(rows, dx * turn, image.height - dy + dy * turn)
    return out


def side_by_side(images, gap=8, background=(96, 96, 96)):
    """The images in a row, tops lined up, on a plain background."""
    width = sum(image.width for image in images) + gap * (len(images) + 1)
    height = max(image.height for image in images) + gap * 2
    out = Image(width, height, bytearray(bytes((*background, 255)) * (width * height)))
    x = gap
    for image in images:
        out.lay_over(image, x, gap)
        x += image.width + gap
    return out
