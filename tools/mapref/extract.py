"""Downloads in, reference table out.

    python -I tools/mapref/extract.py --downloads downloads/mapref --out game/data/map/reference

Reads the twelve downloads listed in SOURCES.md and road_list.json, and writes the small table of
real positions and heights that the map is placed from. Every name in the table is the source's
own, but for those of pins.json, which are written out in full words, of outlines.json, which are plain words, and of the
bridges of points.json that go by their street or an older name; places.json has none. Coordinates are written as
[lat, lon]; inside this file points are (lon, lat), as geom and shapefile have them.
"""
import argparse
import csv
import heapq
import json
import math
import os
import re
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:  # isolated mode (-I) leaves the script's own directory off the path
    sys.path.insert(0, HERE)
sys.dont_write_bytecode = True

import geom  # noqa: E402
import hgt  # noqa: E402
import shapefile  # noqa: E402

ROAD_LIST = os.path.join(HERE, "road_list.json")

GAP_M = 30  # ends this close are one road carrying on
TURN_APART_M, TURN_NEAR_M = 500, 60  # this far apart along a line yet this close: it has turned back
ALONGSIDE_SHARE = 0.75  # of a line's length within TURN_NEAR_M of another: its other carriageway
SHORTEST_ROAD_M = 300
HOOK_WITHIN_M, HOOK_APART_M = 400, 150  # of a line's end, and along it: nearer than TURN_NEAR_M is a hook
LOOSE_END_M = 100  # another line of the name ending this near the kept one has to be settled
SAME_PLACE_M = 1  # a point of the road list is this near the point of the data it names
CROSSING_ON_ROAD_M = 50  # a bridge or tunnel's point is no farther than this from its road
ROAD_TOLERANCE_M = WATER_TOLERANCE_M = 10
OUTLINE_TOLERANCE_M = 15
FURTHER_PIECE_KM2 = 0.05  # a place's outline beyond its largest ring is kept from this size up
LANE_REACH_M = 15  # an end or a via of a lane is no farther than this from a street
TOUCH_M, TOUCH_WITHIN_M = 50, 10  # places touch when they share this much border, this close
PIN_GAP_M = 60  # pieces of a side street no farther apart than this are one line
PIN_EDGE_M = 15  # beyond a place's outline a street is still in it: a border often runs down the middle of one
STEPS_M = 60  # city steps are kept from this length up
BEARING_STEP_DEG = 5
MARGIN_M = 2000  # of height grid beyond everything else
STEP_ARCSEC = 3
STEPS_PER_DEGREE = 3600 // STEP_ARCSEC
EARTH_RADIUS_M = 6371008.8
COUNTY = "003"  # Allegheny, in the Census files
CITY = "Pittsburgh city"  # its neighborhoods stand for it

STREET = "S1400"  # the Census class of a local street, which is how a cemetery's lanes are filed
THROUGH_STREET = "S1200"  # the class of a larger one, which a part of a side street may be filed under
STEPS = "S1720"  # the class of a stairway
POOL = "H2040"  # the Census class of a lake, pond or reservoir, which is how a dam's pool is filed
LAKE = "H2030"  # the Census class of a lake or pond that no dam holds
LAKE_TOLERANCE_M = 1  # a small lake keeps its shape
RIVERS = {"Allegheny Riv": "river:allegheny", "Monongahela Riv": "river:monongahela", "Ohio Riv": "river:ohio"}
KINDS = {"bridge": "bridge", "tunnel": "tunnel", "funicular": "incline"}

DIRECTIONS = {"N": "North", "S": "South", "E": "East", "W": "West"}
ORDINALS = {"1st": "First", "2nd": "Second", "3rd": "Third", "4th": "Fourth", "5th": "Fifth", "6th": "Sixth",
            "7th": "Seventh", "8th": "Eighth", "9th": "Ninth"}
ENDINGS = {"St": "Street", "Ave": "Avenue", "Blvd": "Boulevard", "Rd": "Road", "Dr": "Drive", "Ln": "Lane",
           "Sq": "Square", "Way": "Way"}

SOURCES = {
    "neighborhoods": "City of Pittsburgh neighborhoods, from the Western Pennsylvania Regional Data Center "
                     "(Creative Commons Attribution)",
    "census": "US Census Bureau TIGER/Line Shapefiles 2026",
    "wikidata": "Wikidata (Creative Commons Zero)",
    "heights": "3DEP elevation courtesy of the U.S. Geological Survey, from the Terrain Tiles set on AWS",
    "outlines": "US Census Bureau TIGER/Line Shapefiles 2026 (the rows whose ids begin with water:), and the pools, "
                "courts and facilities of the City of Pittsburgh, from the Western Pennsylvania Regional Data Center "
                "(Creative Commons Attribution; the rows whose ids begin with city:). Both were changed: each row has a "
                "plain word for what it is in place of the name in the file, and its outline is rounded.",
}


def select_road(pieces_by_name: dict, names: list, box: list, forks=(), left_out=(), hooked=False) -> tuple[list, float]:
    """The one line of these names that enters the box, and the metres dropped from beside it.

    Every piece under the names is joined, county-wide, and the box only picks among the lines
    that come out: it need not hold the road, just touch it and no other of its name. A line
    that turns back on itself (two carriageways in one record, or joined at their far end) is
    cut at the turn and the shorter part dropped. Of the lines in the box the longest is kept;
    another is dropped only if it runs alongside the kept one. Anything else in the box raises
    ValueError naming every candidate.

    So does any other line of the names, anywhere, that ends within LOOSE_END_M of the kept one
    without running alongside it, and any part cut off at a turn that does not end beside the
    kept line: it may be the road carrying on. Each has to be settled by a (lon, lat) point.
    One in forks is where a record runs through a fork of the road: the record is split there,
    so that the way on can join. One in left_out is an end of a line that is not the road. A
    point that settles nothing raises too.

    A kept line that comes back beside itself near an end raises, unless it is said to be `hooked`: then it is
    kept as it is.
    """
    label = " / ".join(names)
    south, west, north, east = box
    pieces = _counted_once([piece for name in names for piece in pieces_by_name.get(name, [])])
    for fork in forks:
        pieces = _split_at(pieces, fork, label)
    pieces, other_sides = _one_side_of_each_island(pieces)

    def enters_box(chain) -> bool:
        return any(south <= lat <= north and west <= lon <= east for lon, lat in chain)

    try:
        chains, cut_off = _without_turns(pieces, enters_box)
    except ValueError as error:
        raise ValueError(f"{label}: {error}") from error
    in_box = [chain for chain in chains if enters_box(chain)]
    if not in_box:
        raise ValueError(f"{label}: no line of that name enters the box {box}")
    kept = in_box[0]
    beside = _Beside(kept)
    strays = [chain for chain in in_box[1:] if not beside.runs_along(chain)]
    if strays:
        candidates = "; ".join(_described(chain) for chain in [kept] + strays)
        raise ValueError(f"{label}: {len(strays) + 1} lines in the box {box} that do not join: {candidates}")
    if _length_m(kept) < SHORTEST_ROAD_M:
        raise ValueError(f"{label}: the line in the box {box} is too short to be a road: {_described(kept)}")
    if not hooked and _ends_in_a_hook(kept):
        raise ValueError(f"{label}: the line comes back beside itself within {HOOK_WITHIN_M} m of an end: "
                         f"{_described(kept)}")

    others = [chain for chain in chains if chain is not kept]
    loose = [chain for chain in others if not beside.runs_along(chain)
             and min(_distance_m(chain[0], kept), _distance_m(chain[-1], kept)) <= LOOSE_END_M]
    # A part cut off at a turn ends beside the kept line, unless something joined to it runs on.
    loose += [part for part in cut_off if beside.runs_along(part)
              and max(_distance_m(part[0], kept), _distance_m(part[-1], kept)) > TURN_NEAR_M]
    _check_settled(label, kept, loose, left_out)
    return kept, sum(_length_m(chain) for chain in others + cut_off + other_sides if beside.runs_along(chain))


def _check_settled(label: str, kept: list, loose: list, left_out) -> None:
    """Raises ValueError unless every loose line ends at a point of left_out, and every such point is one's end."""
    unsettled = [chain for chain in loose
                 if not any(_same_place(end, point) for end in (chain[0], chain[-1]) for point in left_out)]
    if unsettled:
        candidates = "; ".join(_described(chain) for chain in unsettled)
        raise ValueError(f"{label}: kept {_described(kept)}, but {len(unsettled)} more of the name may be the road "
                         f"carrying on: {candidates}. Each ends within {LOOSE_END_M} m of the kept line without "
                         "running alongside it, or was cut off at a turn and runs on past it. Give the point "
                         "where a record runs through the fork in 'forks', or an end of a line that is not the "
                         "road in 'left_out'")
    for point in left_out:
        if not any(_same_place(end, point) for chain in loose for end in (chain[0], chain[-1])):
            raise ValueError(f"{label}: nothing to leave out ends at ({point[1]:.6f}, {point[0]:.6f})")


def select_closed(pieces_by_name: dict, names: list, box: list, left_out=()) -> list:
    """The one record of these names that enters the box and closes on itself, as it is filed.

    For a road round a reservoir or a square, which select_road refuses as a line that turns back.
    Every other line of the names that ends within LOOSE_END_M of it has to be settled by a point
    in left_out, as there.
    """
    label = " / ".join(names)
    south, west, north, east = box
    pieces = _counted_once([piece for name in names for piece in pieces_by_name.get(name, [])])
    loops = [piece for piece in pieces if piece[0] == piece[-1] and _length_m(piece) >= SHORTEST_ROAD_M
             and any(south <= lat <= north and west <= lon <= east for lon, lat in piece)]
    if len(loops) != 1:
        candidates = "; ".join(_described(loop) for loop in loops) or "none"
        raise ValueError(f"{label}: expected one line in the box {box} that closes on itself, found {candidates}")
    kept, = loops
    loose = [piece for piece in pieces if piece is not kept
             and min(_distance_m(piece[0], kept), _distance_m(piece[-1], kept)) <= LOOSE_END_M]
    _check_settled(label, kept, loose, left_out)
    return kept


def select_listed(pieces_by_name: dict, entry: dict) -> tuple[list, float, float]:
    """select_road, or select_closed, for an entry of road_list.json, whose points are [lat, lon], and then its
    'stretch': (line, metres dropped from beside the whole line, metres of the line left beyond the stretch)."""
    forks, left_out = ([(lon, lat) for lat, lon in (settled["at"] for settled in entry.get(key, []))]
                       for key in ("forks", "left_out"))
    if entry.get("closed"):
        return select_closed(pieces_by_name, entry["names"], entry["box"], left_out), 0, 0.0
    kept, dropped = select_road(pieces_by_name, entry["names"], entry["box"], forks, left_out, entry.get("hooked", False))
    if "stretch" not in entry:
        return kept, dropped, 0.0
    stretch = _stretch(kept, entry["stretch"], entry["slug"])
    return stretch, dropped, _length_m(kept) - _length_m(stretch)


def _stretch(line: list, stretch: dict, label: str) -> list:
    """The line between the two points of a 'stretch', each of which is a point of the line. The box
    picks the line and need not hold the stretch.

    For a road that runs on into places the map does not hold: the table takes every borough and
    township a listed road passes through, so the whole of such a road would bring them all in.
    """
    found = []
    for key in ("from", "to"):
        lat, lon = stretch[key]
        indices = [i for i, point in enumerate(line) if _same_place(point, (lon, lat))]
        if not indices:
            raise ValueError(f"{label}: stretch: ({lat:.6f}, {lon:.6f}) is not a point of the line "
                             f"{_described(line)}")
        found.append(indices[0])
    first, last = sorted(found)
    part = line[first:last + 1]
    if len(part) < 2 or _length_m(part) < SHORTEST_ROAD_M:
        raise ValueError(f"{label}: stretch: what is left is too short to be a road: "
                         + (_described(part) if len(part) > 1 else "one point"))
    return part


def _split_at(pieces: list, fork: tuple, label: str) -> list:
    """The pieces, with any that runs through the fork made two that end there."""
    result = []
    for piece in pieces:
        through = [i for i in range(1, len(piece) - 1) if _same_place(piece[i], fork)]
        result += [piece[:through[0] + 1], piece[through[0]:]] if through else [piece]
    if len(result) == len(pieces):
        raise ValueError(f"{label}: no record runs through a fork at ({fork[1]:.6f}, {fork[0]:.6f})")
    return result


def _same_place(a: tuple, b: tuple) -> bool:
    return _distance_m(a, [b, b]) <= SAME_PLACE_M


def _counted_once(pieces: list) -> list:
    """The pieces with any stretch that an earlier piece already covers taken out.

    One stretch of road is often filed under several names (a street and its route number).
    """
    seen = set()
    result = []
    for piece in pieces:
        run = [piece[0]]
        for a, b in zip(piece, piece[1:]):
            stretch = (a, b) if a < b else (b, a)
            if stretch in seen:
                if len(run) > 1:
                    result.append(run)
                run = [b]
            else:
                seen.add(stretch)
                run.append(b)
        if len(run) > 1:
            result.append(run)
    return result


def _one_side_of_each_island(pieces: list) -> tuple[list, list]:
    """(pieces, other sides): of two records that run side by side between the same two points, the longer.

    A street that parts round an island for a few dozen metres is filed as one record a side.
    The sides are too short for a turn to be seen in them (TURN_APART_M), and joined as they
    stand the line would go up one and back down the other.
    """
    kept, other_sides = [], []
    for piece in sorted(pieces, key=_length_m, reverse=True):
        twin = next((other for other in kept if {other[0], other[-1]} == {piece[0], piece[-1]}), None)
        if (twin is not None and piece[0] != piece[-1] and _length_m(twin) < TURN_APART_M
                and _Beside(twin).runs_along(piece)):
            other_sides.append(piece)
        else:
            kept.append(piece)
    return [piece for piece in pieces if not any(piece is other for other in other_sides)], other_sides


def _without_turns(pieces: list, matters) -> tuple[list, list]:
    """(chains, cut off): the pieces joined, with no chain that matters turning back on itself.

    A chain that does is cut at its turn; the shorter part, which must run alongside the longer,
    is set aside, and the rest joined again so that the road can carry on past the turn. A
    chain that turns back in some other way raises ValueError if it matters, and is otherwise
    left as it is: it is some other road of the same name.

    A record that is a closed loop starts wherever it happens to. It is first turned round to
    start and end at one of its turns, which leaves the other turn to be cut like any other.
    """
    ends = [end for piece in pieces for end in (piece[0], piece[-1])]
    pieces = [_opened(piece, ends) for piece in pieces]
    cut_off = []
    left_alone = set()
    while True:
        chains = geom.join_pieces(pieces, GAP_M)
        for n, chain in enumerate(chains):
            if (chain[0], chain[-1], len(chain)) in left_alone:
                continue
            turn = _turning_point(chain)
            if turn is None:
                continue
            turn = _carrying_on(chain, turn, [end for other in chains[:n] + chains[n + 1:]
                                              for end in (other[0], other[-1])])
            shorter, longer = sorted((chain[:turn + 1], chain[turn:]), key=_length_m)
            if _Beside(longer).runs_along(shorter):
                cut_off.append(shorter)
                pieces = chains[:n] + [longer] + chains[n + 1:]
                break
            if matters(chain):
                raise ValueError(f"a line turns back on itself, but not as two carriageways: "
                                 f"{_described(longer)}; {_described(shorter)}")
            left_alone.add((chain[0], chain[-1], len(chain)))
        else:
            return chains, cut_off


def _opened(piece: list, ends: list) -> list:
    """A closed loop turned round to start and end at its turn; any other piece as it is."""
    if piece[0] != piece[-1]:
        return piece
    turn = _turning_point(piece)
    if turn is None:
        return piece
    turn = _carrying_on(piece, turn, [end for end in ends if end != piece[0]])
    return piece[turn:-1] + piece[:turn + 1]


def _carrying_on(chain: list, turn: int, ends: list) -> int:
    """Where to cut a chain that turns at this index: at the turn, or where the road leaves it.

    Where another line of the road ends on a point of the chain within TURN_NEAR_M along it of
    the turn, the road carries on from there, and what lies between there and the turn is only
    the way round. Cutting there lets the line join what carries on.
    """
    flat = _flat(chain, _middle_latitude(chain))
    along = [0.0]
    for p, q in zip(flat, flat[1:]):
        along.append(along[-1] + math.dist(p, q))
    ends = set(ends)
    leaving = [i for i in range(1, len(chain) - 1)
               if chain[i] in ends and abs(along[i] - along[turn]) <= TURN_NEAR_M]
    return min(leaving, key=lambda i: abs(along[i] - along[turn]), default=turn)


def _turning_point(chain: list) -> int | None:
    """The index of the point where a line turns back on itself, or None if it never does.

    It has turned back when two places more than TURN_APART_M apart along it lie within
    TURN_NEAR_M. Of all such pairs the one with the least line between them brackets the turn,
    and the turn is the point between them farthest from where they are.
    """
    flat = _flat(chain, _middle_latitude(chain))
    spots = _spots(flat)
    fold = _fold(spots, TURN_APART_M)
    if fold is None:
        return None
    (start, a), (end, b) = spots[fold[0]], spots[fold[1]]
    middle = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
    along = 0.0
    turn, farthest = None, -1.0
    for i in range(1, len(flat) - 1):
        along += math.dist(flat[i - 1], flat[i])
        if start < along < end and math.dist(flat[i], middle) > farthest:
            turn, farthest = i, math.dist(flat[i], middle)
    return turn  # never None here: two places on one straight stretch are as far apart as the line between them


def _fold(spots: list, apart_m: float) -> tuple | None:
    """The two spots, by index, with the least line between them of those that have more than
    apart_m of line between them and lie within TURN_NEAR_M of each other. None if there are none."""
    cells = {}
    for i, (_, place) in enumerate(spots):
        cells.setdefault(_cell(place), []).append(i)
    closest = None
    for i, (along, place) in enumerate(spots):
        cx, cy = _cell(place)
        for near in ((cx + dx, cy + dy) for dx in (-1, 0, 1) for dy in (-1, 0, 1)):
            for j in cells.get(near, ()):
                between = spots[j][0] - along
                if (between > apart_m and math.dist(place, spots[j][1]) < TURN_NEAR_M
                        and (closest is None or between < closest[0])):
                    closest = (between, i, j)
    return None if closest is None else closest[1:]


def _ends_in_a_hook(line: list) -> bool:
    """Whether the line comes back within TURN_NEAR_M of itself inside HOOK_WITHIN_M of either end."""
    spots = _spots(_flat(line, _middle_latitude(line)))
    length = spots[-1][0]
    first = [spot for spot in spots if spot[0] <= HOOK_WITHIN_M]
    last = [spot for spot in spots if spot[0] >= length - HOOK_WITHIN_M]
    return _fold(first, HOOK_APART_M) is not None or _fold(last, HOOK_APART_M) is not None


class _Beside:
    """Answers whether other lines run alongside one line."""

    def __init__(self, line: list):
        self._latitude = _middle_latitude(line)
        self._cells = {}
        for _, place in _spots(_flat(line, self._latitude)):
            self._cells.setdefault(_cell(place), []).append(place)

    def runs_along(self, other: list) -> bool:
        """Whether ALONGSIDE_SHARE of the way along the other line lies within TURN_NEAR_M of this one."""
        spots = _spots(_flat(other, self._latitude))
        near = sum(1 for _, place in spots if self._is_near(place))
        return near >= ALONGSIDE_SHARE * len(spots)

    def _is_near(self, place: tuple) -> bool:
        cx, cy = _cell(place)
        return any(math.dist(place, mine) < TURN_NEAR_M
                   for dx in (-1, 0, 1) for dy in (-1, 0, 1) for mine in self._cells.get((cx + dx, cy + dy), ()))


def _spots(flat: list, spacing: float = 20) -> list:
    """(distance along, place) at every point of a line and at even steps between them."""
    spots = []
    along = 0.0
    for p, q in zip(flat, flat[1:]):
        span = math.dist(p, q)
        steps = max(1, math.ceil(span / spacing))
        spots += [(along + span * n / steps, (p[0] + (q[0] - p[0]) * n / steps, p[1] + (q[1] - p[1]) * n / steps))
                  for n in range(steps)]
        along += span
    spots.append((along, flat[-1]))
    return spots


def _cell(place: tuple) -> tuple:
    return (int(place[0] // TURN_NEAR_M), int(place[1] // TURN_NEAR_M))


def _described(chain: list) -> str:
    (lon1, lat1), (lon2, lat2) = chain[0], chain[-1]
    return f"{_length_m(chain):.0f} m from ({lat1:.6f}, {lon1:.6f}) to ({lat2:.6f}, {lon2:.6f})"


def _middle_latitude(points: list) -> float:
    latitudes = [lat for _, lat in points]
    return (min(latitudes) + max(latitudes)) / 2


def _flat(points: list, latitude: float) -> list:
    """(lon, lat) points as metres east and north, true at the given latitude."""
    north = math.radians(EARTH_RADIUS_M)
    east = north * math.cos(math.radians(latitude))
    return [(lon * east, lat * north) for lon, lat in points]


def _length_m(line: list) -> float:
    flat = _flat(line, _middle_latitude(line))
    return sum(math.dist(p, q) for p, q in zip(flat, flat[1:]))


def _area_km2(ring: list) -> float:
    return abs(_signed_area(_flat(ring, _middle_latitude(ring)))) / 1e6


def _distance_m(point: tuple, line: list) -> float:
    """From a point to the nearest place on a line."""
    latitude = _middle_latitude(line)
    (p,), flat = _flat([point], latitude), _flat(line, latitude)
    best = math.inf
    for a, b in zip(flat, flat[1:]):
        dx, dy = b[0] - a[0], b[1] - a[1]
        squared = dx * dx + dy * dy
        t = 0.0 if squared == 0 else min(1.0, max(0.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / squared))
        best = min(best, math.dist(p, (a[0] + t * dx, a[1] + t * dy)))
    return best


def _signed_area(ring: list) -> float:
    """In the square of the points' own unit. Above zero when the ring runs anticlockwise, which in a
    shapefile marks a hole."""
    return sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(ring, ring[1:] + ring[:1])) / 2


def _inside(point: tuple, ring: list) -> bool:
    lon, lat = point
    odd = False
    for (lon1, lat1), (lon2, lat2) in zip(ring, ring[1:] + ring[:1]):
        if (lat1 > lat) != (lat2 > lat) and lon < lon1 + (lat - lat1) / (lat2 - lat1) * (lon2 - lon1):
            odd = not odd
    return odd


def _latlon(points: list) -> list:
    return [[round(lat, 6), round(lon, 6)] for lon, lat in points]


def _slug(name: str) -> str:
    return re.sub(r"[^a-z0-9]+", "-", name.lower()).strip("-")


def _census(downloads: str, directory: str, stem: str) -> list:
    path = os.path.join(downloads, directory, stem)
    return shapefile.read(path + ".shp", path + ".dbf")


def road_pieces(downloads: str) -> dict:
    """Every named line of the county's roads file, by name. Ramps carry no name there."""
    pieces = {}
    for row in _census(downloads, "tiger_roads", "tl_2026_42003_roads"):
        if row["attrs"]["FULLNAME"]:
            pieces.setdefault(row["attrs"]["FULLNAME"], []).extend(row["parts"])
    return pieces


def unnamed_streets(downloads: str) -> list:
    """Every line of the county's roads file that is a street without a name."""
    return [part for row in _census(downloads, "tiger_roads", "tl_2026_42003_roads")
            if row["attrs"]["MTFCC"] == STREET and not row["attrs"]["FULLNAME"] for part in row["parts"]]


def shown_name(census_name: str) -> str:
    """A street's Census name in full words, as the map writes them: "S 18th St" is South 18th Street and
    "1st Ave" First Avenue. An ending that ENDINGS does not hold raises ValueError."""
    *words, ending = census_name.split()
    if ending not in ENDINGS or not words:
        raise ValueError(f"{census_name!r} does not end in one of {sorted(ENDINGS)}")
    if len(words) > 1:
        words[0] = DIRECTIONS.get(words[0], words[0])
    return " ".join([ORDINALS.get(word, word) for word in words] + [ENDINGS[ending]])


def pattern(streets: list, rings: list) -> dict:
    """{"bearing_deg", "share", "km"} of the streets inside the rings.

    The bearing, from 0 up to 90 degrees east of north, is the one that most of their length runs
    along or across: the mean by length, to a tenth, of the two neighbouring steps of BEARING_STEP_DEG
    that hold the most. The share is what the two hold of the whole.
    """
    west, south, east, north = _box(rings)
    steps = [0.0] * (90 // BEARING_STEP_DEG)  # metres
    turned = [0.0] * len(steps)  # metres times degrees
    stretches = dict.fromkeys((min(p, q), max(p, q)) for street in streets for p, q in zip(street, street[1:]))
    for a, b in stretches:  # each once, however many names it is filed under
        middle = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
        if (a == b or not (west <= middle[0] <= east and south <= middle[1] <= north)
                or not any(_inside(middle, ring) for ring in rings)):
            continue
        p, q = _flat([a, b], middle[1])
        bearing = math.degrees(math.atan2(q[0] - p[0], q[1] - p[1])) % 90
        step = min(int(bearing // BEARING_STEP_DEG), len(steps) - 1)
        steps[step] += math.dist(p, q)
        turned[step] += math.dist(p, q) * bearing
    whole = sum(steps)
    if not whole:
        raise ValueError("there is no street inside the outline")
    pairs = [steps[i] + steps[(i + 1) % len(steps)] for i in range(len(steps))]
    most = max(range(len(steps)), key=lambda i: round(pairs[i], 3))
    after = (most + 1) % len(steps)
    # The step after the last is the first, whose bearings are then 90 and more.
    mean = (turned[most] + turned[after] + (90 * steps[after] if after < most else 0)) / pairs[most]
    return {"bearing_deg": round(mean % 90, 1) % 90, "share": round(pairs[most] / whole, 2),
            "km": round(whole / 1000, 1)}


def patterns(street_rows: list, places: dict) -> list:
    """Items for patterns.json: one for each place, id -> its rings. Only streets with a name are measured:
    the others are the lanes of cemeteries, lots and yards."""
    streets = [(part, _box([part])) for row in street_rows
               if row["attrs"]["MTFCC"] == STREET and row["attrs"]["FULLNAME"] for part in row["parts"]]
    items = []
    for place, rings in places.items():
        west, south, east, north = _box(rings)
        near = [street for street, box in streets
                if box[0] <= east and box[2] >= west and box[1] <= north and box[3] >= south]
        items.append({"id": "pt:" + place.split(":", 1)[1], "of": place, **pattern(near, rings)})
    return items


def select_pin(pieces: list, rings: list, label: str, longest=False) -> list:
    """The one line of a name inside a place, cut where it leaves it. The pieces are every one filed
    under the name, county-wide, so another street of the name elsewhere is among them.

    A record that closes on itself, such as a loop to turn round in, is no part of the line. The others
    are joined over gaps of up to PIN_GAP_M, and each line that comes out is cut to the place.
    The longest cut is kept. Another carriageway of it is dropped, and so is a line that lies for the
    most part in some other place, if the kept one does not. Whatever else is left raises ValueError with
    every candidate, unless 'longest' says that the longest is wanted all the same, which in turn
    raises where nothing is left. So do a name without a line in the place and a line that comes back
    to itself.
    """
    pieces, _ = _one_side_of_each_island(_counted_once([piece for piece in pieces if piece[0] != piece[-1]]))
    found = []  # (the cut, whether most of its line is in the place)
    for chain in geom.join_pieces(pieces, PIN_GAP_M):
        cuts = [cut for cut in _cuts(chain, rings) if _length_m(cut) > PIN_GAP_M]
        inside = sum(map(_length_m, cuts)) >= _length_m(chain) / 2
        found += [(cut, inside) for cut in cuts]
    if not found:
        raise ValueError(f"{label}: no line of that name in the place")
    kept, mostly_inside = max(found, key=lambda cut: _length_m(cut[0]))
    beside = _Beside(kept)
    others = [cut for cut, inside in found
              if cut is not kept and (inside or not mostly_inside) and not beside.runs_along(cut)]
    if longest and not others:
        raise ValueError(f"{label}: one line in the place, so there is no longest to choose: {_described(kept)}")
    if others and not longest:
        raise ValueError(f"{label}: {len(others) + 1} lines in the place that do not join: "
                         + "; ".join(_described(cut) for cut in [kept] + others))
    if _turning_point(kept) is not None:
        raise ValueError(f"{label}: the line comes back to itself: {_described(kept)}")
    return kept


def _cuts(line: list, rings: list) -> list:
    """The stretches of a line inside the rings or within PIN_EDGE_M of them. One that leaves for no more
    than PIN_GAP_M before it comes back is not cut there."""
    margin = 0.001  # of a degree: more than PIN_EDGE_M either way
    west, south, east, north = _box(rings)

    def is_in(point) -> bool:
        return (west - margin <= point[0] <= east + margin and south - margin <= point[1] <= north + margin
                and any(_inside(point, ring) or _distance_m(point, ring) <= PIN_EDGE_M for ring in rings))

    places = [place for _, place in _spots(line, 0.00005)]  # degrees: about 5 m
    runs = []  # [first index, last index] of places
    for i, place in enumerate(places):
        if not is_in(place):
            continue
        if runs and (runs[-1][1] == i - 1 or _length_m(places[runs[-1][1]:i + 1]) <= PIN_GAP_M):
            runs[-1][1] = i
        else:
            runs.append([i, i])
    return [places[first:last + 1] for first, last in runs if last > first]


def pins(street_rows: list, places: dict, listed: list, kind: str) -> list:
    """Items for pins.json of the listed streets: each entry of the list has 'of', the places that
    its 'streets' lie in, and a pin is filed under the one of them that holds most of it. A street is its
    Census name, or {"names", "why"} with every spelling it is filed under, the one to show first,
    and "longest" where its pieces do not make one line and the longest of them is wanted."""
    pieces = {}
    for row in street_rows:
        if row["attrs"]["MTFCC"] in (STREET, THROUGH_STREET):
            pieces.setdefault(row["attrs"]["FULLNAME"], []).extend(row["parts"])
    items = []
    for entry in listed:
        rings = [ring for place in entry["of"] for ring in places[place]]
        for street in entry["streets"]:
            settled = {"names": [street]} if isinstance(street, str) else street
            names = settled["names"]
            line = select_pin([piece for name in names for piece in pieces.get(name, [])], rings,
                              f"{' / '.join(names)}, {entry['of'][0]}", settled.get("longest", False))
            spots = [spot for _, spot in _spots(line, 0.0002)]
            most = max(entry["of"], key=lambda place: sum(any(_inside(spot, ring) for ring in places[place])
                                                          for spot in spots))
            items.append(_pin(most, shown_name(names[0]), kind, line))
    return items


def steps(street_rows: list, hoods: dict) -> list:
    """Items for pins.json: every named stairway of STEPS_M or longer whose middle is in a neighborhood."""
    items = []
    times = {}
    for row in street_rows:
        if row["attrs"]["MTFCC"] != STEPS or not row["attrs"]["FULLNAME"]:
            continue
        for part in row["parts"]:
            middle = _middle(part)
            hood = next((hood for hood, rings in hoods.items() if any(_inside(middle, ring) for ring in rings)), None)
            if hood is None or _length_m(part) < STEPS_M:
                continue
            item = _pin(hood, shown_name(row["attrs"]["FULLNAME"]), "steps", part)
            item["id"] += "-steps"
            times[item["id"]] = times.get(item["id"], 0) + 1
            if times[item["id"]] > 1:
                item["id"] += f"-{times[item['id']]}"
            items.append(item)
    return items


def _pin(of: str, name: str, kind: str, line: list) -> dict:
    return {"id": f"pin:{_slug(of.split(':', 1)[1])}-{_slug(name)}", "of": of, "name": name, "kind": kind,
            "line": _latlon(geom.simplify(line, ROAD_TOLERANCE_M))}


def _middle(line: list) -> tuple:
    """The place half-way along a line, to within a few metres."""
    spots = _spots(line, 0.00005)
    return min(spots, key=lambda spot: abs(spot[0] - spots[-1][0] / 2))[1]


def _box(rings: list) -> tuple:
    """(west, south, east, north) of all the rings together."""
    lons, lats = zip(*(point for ring in rings for point in ring))
    return min(lons), min(lats), max(lons), max(lats)


def lanes(streets: list, outlines: dict, listed: list) -> list:
    """Items for lanes.json, simplified with every point kept where another lane of the list ends."""
    lines = [lane(streets, outlines[entry["within"]], entry) for entry in listed]
    ends = {end for line in lines for end in (line[0], line[-1])}
    items = []
    for entry, line in zip(listed, lines):
        stops = [i for i, point in enumerate(line) if point in ends]
        items.append({"id": "lane:" + entry["slug"],
                      "line": _latlon(_simplified_between(line, stops, ROAD_TOLERANCE_M))})
    return items


def lane(streets: list, outline: list, entry: dict) -> list:
    """The shortest way along the streets inside the outline from the entry's 'from' to its 'to', by
    way of each point of its 'via' in turn. Streets meet only where they share a point.

    Each of those points, [lat, lon], is put on the nearest street, which must be within
    LANE_REACH_M. Raises ValueError with the lane's slug for one that is not, where there is no
    way, and for a lane that passes one place twice.
    """
    label = entry["slug"]

    def in_ground(point) -> bool:  # a gate stands on the outline itself
        return _inside(point, outline) or _distance_m(point, outline) <= SAME_PLACE_M

    ways = {}  # point -> {the next point: metres}
    for street in streets:
        if not any(_inside(point, outline) for point in street):
            continue  # nearly all of the county's
        is_in = [in_ground(point) for point in street]
        for a, b, both in zip(street, street[1:], zip(is_in, is_in[1:])):
            if all(both) and a != b:
                _link(ways, a, b)
    stops = [_put_on_street(ways, (lon, lat), label)
             for lat, lon in [entry["from"], *entry.get("via", []), entry["to"]]]
    line = [stops[0]]
    for start, end in zip(stops, stops[1:]):
        line += _shortest_way(ways, start, end, label)[1:]
    if len(set(line)) < len(line):
        lon, lat = next(point for i, point in enumerate(line) if point in line[:i])
        raise ValueError(f"{label}: the lane passes ({lat:.6f}, {lon:.6f}) twice; split it, or move its 'via'")
    return line


def _link(ways: dict, a: tuple, b: tuple) -> None:
    ways.setdefault(a, {})[b] = ways.setdefault(b, {})[a] = _length_m([a, b])


def _put_on_street(ways: dict, point: tuple, label: str) -> tuple:
    """The place on the streets nearest to the point. One part-way between two points of a street is
    linked to both, so that a lane can begin there."""
    away, a, b = min(((_distance_m(point, [a, b]), a, b) for a in ways for b in ways[a]),
                     default=(math.inf, None, None))
    if away > LANE_REACH_M:
        raise ValueError(f"{label}: ({point[1]:.6f}, {point[0]:.6f}) is {away:.0f} m from the nearest unnamed street "
                         f"of the ground, and may be {LANE_REACH_M} m")
    for end in (a, b):
        if _distance_m(point, [end, end]) <= away + SAME_PLACE_M:
            return end
    (p, q, r) = _flat([point, a, b], point[1])
    along = ((p[0] - q[0]) * (r[0] - q[0]) + (p[1] - q[1]) * (r[1] - q[1])) / math.dist(q, r) ** 2
    place = (a[0] + along * (b[0] - a[0]), a[1] + along * (b[1] - a[1]))
    _link(ways, a, place)
    _link(ways, place, b)
    return place


def _shortest_way(ways: dict, start: tuple, end: tuple, label: str) -> list:
    """The points from start to end along the streets (Dijkstra)."""
    came_from = {}
    waiting = [(0.0, start, start)]
    while waiting:
        metres, point, before = heapq.heappop(waiting)
        if point in came_from:
            continue
        came_from[point] = before
        if point == end:
            way = [end]
            while way[-1] != start:
                way.append(came_from[way[-1]])
            return way[::-1]
        for further, step in ways[point].items():
            if further not in came_from:
                heapq.heappush(waiting, (metres + step, further, point))
    raise ValueError(f"{label}: there is no way along unnamed streets of the ground from "
                     f"({start[1]:.6f}, {start[0]:.6f}) to ({end[1]:.6f}, {end[0]:.6f})")


def roads(pieces: dict, listed: list) -> tuple[list, dict]:
    """(items for roads.json, each kept line unsimplified by id)."""
    items, lines = [], {}
    for entry in listed:
        line, dropped, beyond = select_listed(pieces, entry)
        source_names = list(entry["names"])
        if dropped:
            # Measured before the stretch is taken, so it may be more than lay beside the stretch itself.
            beside = "the whole of it, before the stretch was taken," if "stretch" in entry else "it"
            source_names.append(f"one line kept; {dropped:.0f} m running alongside {beside} left out "
                                "(the other carriageway, where the road is divided)")
        if "stretch" in entry:
            source_names.append(f"one stretch kept; {beyond:.0f} m of the line beyond it left out")
        road_id = "road:" + entry["slug"]
        lines[road_id] = line
        items.append({"id": road_id, "name": entry["names"][0],
                      "line": _latlon(geom.simplify(line, ROAD_TOLERANCE_M)), "source_names": source_names})
    return items, lines


def _places(named_rings: list, prefix: str, wanted=None) -> list:
    """Outline items from (id name, shown name, rings without holes): the largest ring of each, who
    touches whom by those, and under "more" the further rings above FURTHER_PIECE_KM2, largest first."""
    chosen = []
    for key, name, rings in named_rings:
        largest = max(rings, key=lambda ring: abs(_signed_area(ring)))
        if wanted is None or wanted(name, largest):
            further = sorted((ring for ring in rings if ring is not largest and _area_km2(ring) > FURTHER_PIECE_KM2),
                             key=_area_km2, reverse=True)
            chosen.append((prefix + key, name, largest, further))
    items = []
    for place_id, name, ring, further in chosen:
        lon, lat = geom.centroid(ring)
        touches = [other_id for other_id, _, other, _ in chosen
                   if other_id != place_id and _boxes_meet(ring, other)
                   and geom.shared_border_m(ring, other, TOUCH_WITHIN_M) >= TOUCH_M]
        items.append({"id": place_id, "name": name, "centroid": [round(lat, 6), round(lon, 6)],
                      "outline": _latlon(geom.simplify(ring, OUTLINE_TOLERANCE_M)), "touches": touches})
        if further:
            items[-1]["more"] = [_latlon(geom.simplify(piece, OUTLINE_TOLERANCE_M)) for piece in further]
    return items


def _boxes_meet(ring: list, other: list) -> bool:
    margin = 0.001  # of a degree: more than TOUCH_WITHIN_M either way
    return (min(p[0] for p in ring) - margin <= max(p[0] for p in other)
            and min(p[0] for p in other) - margin <= max(p[0] for p in ring)
            and min(p[1] for p in ring) - margin <= max(p[1] for p in other)
            and min(p[1] for p in other) - margin <= max(p[1] for p in ring))


def neighborhood_rings(downloads: str) -> dict:
    """Name -> rings of each neighborhood, unsimplified and in the file's order."""
    with open(os.path.join(downloads, "neighborhoods", "neighborhoods.geojson"), encoding="utf-8") as f:
        features = json.load(f)["features"]
    rings = {}
    for feature in features:
        shape = feature["geometry"]
        polygons = shape["coordinates"] if shape["type"] == "MultiPolygon" else [shape["coordinates"]]
        # A polygon's first ring is its outside; none of these has a hole.
        rings[feature["properties"]["hood"]] = [[(lon, lat) for lon, lat, *_ in polygon[0]] for polygon in polygons]
    return rings


def neighborhoods(rings: dict) -> list:
    return _places([(name, name, some) for name, some in rings.items()], "nb:")


def municipality_rings(downloads: str) -> list:
    """(id name, name in full, rings without holes) of each borough and township of the county."""
    rows = [row for row in _census(downloads, "tiger_cousub", "tl_2026_42_cousub")
            if row["attrs"]["COUNTYFP"] == COUNTY and row["attrs"]["NAMELSAD"] != CITY]
    short = [row["attrs"]["NAME"] for row in rows]
    # Two places of the county can share a short name (Baldwin borough and Baldwin township).
    return [(row["attrs"]["NAME"] if short.count(row["attrs"]["NAME"]) == 1 else row["attrs"]["NAMELSAD"],
             row["attrs"]["NAMELSAD"], [ring for ring in row["parts"] if _signed_area(ring) < 0]) for row in rows]


def municipalities(named: list, wanted_names: list, lines: list, spots: list) -> list:
    """The county's boroughs and townships that are asked for by name, that a line passes through,
    or that hold one of the spots."""
    missing = sorted(set(wanted_names) - {name for _, name, _ in named})
    if missing:
        raise ValueError(f"no municipality of the county is called {missing}")
    probes = [place for line in lines for _, place in _spots(line, 0.0005)] + list(spots)  # degrees: about 50 m

    def wanted(name, ring) -> bool:
        west, east = min(p[0] for p in ring), max(p[0] for p in ring)
        south, north = min(p[1] for p in ring), max(p[1] for p in ring)
        return name in wanted_names or any(west <= lon <= east and south <= lat <= north
                                           and _inside((lon, lat), ring) for lon, lat in probes)

    return _places(named, "mu:", wanted)


def water(downloads: str) -> list:
    """Each river's water as rings, largest first, and the islands that stand in it.

    A river is the polygons filed under its name, and the pool of any dam on it: the file cuts
    that out of the river as a polygon of its own, of class POOL, sharing a stretch of edge
    with it. Where two rings of water meet, both keep every point they share, so they still fit
    together after simplifying and a line across them sees no land between.
    """
    rows = _census(downloads, "tiger_areawater", "tl_2026_42003_areawater")
    rings = {name: [ring for row in rows if row["attrs"]["FULLNAME"] == name for ring in row["parts"]]
             for name in RIVERS}
    for row in rows:
        if row["attrs"]["MTFCC"] != POOL:
            continue
        for name in RIVERS:
            if len({p for ring in rings[name] for p in ring} & {p for ring in row["parts"] for p in ring}) > 1:
                rings[name] += row["parts"]
                break
    times_used = {}
    for ring in (ring for name in RIVERS for ring in rings[name]):
        for point in set(ring):
            times_used[point] = times_used.get(point, 0) + 1
    shared = {point for point, times in times_used.items() if times > 1}

    items = []
    for name, river_id in RIVERS.items():
        polygons = _largest_first([ring for ring in rings[name] if _signed_area(ring) < 0], shared)
        if not polygons:
            raise ValueError(f"the water file has no polygon named {name}")
        islands = _largest_first([ring for ring in rings[name] if _signed_area(ring) > 0], shared)
        items.append({"id": river_id, "name": name, "polygons": polygons, "islands": islands})
    return items


def _largest_first(rings: list, keep: set) -> list:
    """The rings simplified, as [lat, lon], leaving out any too small to survive that."""
    simple = [_simplified_keeping(ring, keep, WATER_TOLERANCE_M)
              for ring in sorted(rings, key=lambda ring: -abs(_signed_area(ring)))]
    return [_latlon(ring) for ring in simple if len(ring) > 3]


def _simplified_keeping(ring: list, keep: set, tolerance_m: float) -> list:
    """A closed ring simplified, with every point of it that is in keep left in place."""
    kept = [i for i, point in enumerate(ring[:-1]) if point in keep]
    if not kept:
        return geom.simplify(ring, tolerance_m)
    turned = ring[kept[0]:-1] + ring[:kept[0] + 1]  # the same ring, starting and ending on a kept point
    return _simplified_between(turned, [i - kept[0] for i in kept] + [len(turned) - 1], tolerance_m)


def _simplified_between(line: list, stops: list, tolerance_m: float) -> list:
    """A line simplified from each stop to the next. The stops are indices, its first and last among them."""
    result = [line[0]]
    for first, last in zip(stops, stops[1:]):
        result += geom.simplify(line[first:last + 1], tolerance_m)[1:]
    return result


def points(downloads: str, crossings: list, lines: dict) -> list:
    """The listed bridges, tunnels and inclines, each checked against the road said to carry it. One whose entry has
    "goes_by" has the name of the list, and its official one is not compared: it is known by its id."""
    with open(os.path.join(downloads, "wikidata", "wikidata_crossings.json"), encoding="utf-8") as f:
        rows = json.load(f)["results"]["bindings"]
    found = {}
    for row in rows:
        place = re.fullmatch(r"Point\((\S+) (\S+)\)", row["coord"]["value"])
        lon, lat = float(place[1]), float(place[2])
        found.setdefault(row["item"]["value"].rsplit("/", 1)[1], set()).add(
            (row["itemLabel"]["value"], KINDS[row["kindLabel"]["value"]], lon, lat))
    items = []
    for crossing in crossings:
        rows = found.get(crossing["wd"], set())
        if len(rows) != 1:
            raise ValueError(f"{crossing['wd']} ({crossing['name']}): expected one place and kind, "
                             f"found {sorted(rows)}")
        (official, kind, lon, lat), = rows
        name = crossing["name"]
        if name != official and "goes_by" not in crossing:
            raise ValueError(f"{crossing['wd']} is {official!r} in Wikidata, not {name!r}")
        if crossing["road"]:
            away = _distance_m((lon, lat), lines["road:" + crossing["road"]])
            if away > CROSSING_ON_ROAD_M:
                raise ValueError(f"{name} is {away:.0f} m from road:{crossing['road']}, which should carry it")
        # Wikidata's lengths came without units and mix feet, metres and kilometres: none is kept.
        items.append({"id": "wd:" + crossing["wd"], "name": name, "kind": kind,
                      "at": [round(lat, 6), round(lon, 6)], "length_m": None})
    return items


def places(downloads: str, listed: list, rings: dict) -> list:
    """The listed things of the file of places: for each its id and where it is, and nothing else, as many a name
    there is one that the game does not use. A row that is not of the kind listed for it, or not in the
    neighborhood or municipality listed, whose outlines are in `rings` by id, is some other thing and raises. So does
    one that the file puts in several places, unless the entry says which of them is `at`."""
    found = {}
    with open(os.path.join(downloads, "wikidata_places", "wikidata_places.csv"), encoding="utf-8", newline="") as f:
        for row in csv.DictReader(f):
            place = re.fullmatch(r"Point\((\S+) (\S+)\)", row["c"])
            found.setdefault(row["item"].rsplit("/", 1)[1], []).append(
                (row["kindLabel"], (float(place[1]), float(place[2]))))
    items = []
    for entry in listed:
        label = f"{entry['wd']} ({entry['for']})"
        rows = found.get(entry["wd"], [])
        spots = {spot for _, spot in rows}
        if "at" in entry:
            spots &= {(entry["at"][1], entry["at"][0])}
        if len(spots) != 1:
            raise ValueError(f"{label}: expected one place, found {sorted({spot for _, spot in rows})}")
        if entry["kind"] not in [kind for kind, _ in rows]:
            raise ValueError(f"{label}: it is no {entry['kind']}, but {sorted(kind for kind, _ in rows)}")
        (lon, lat), = spots
        if not any(_inside((lon, lat), ring) for ring in rings[entry["in"]]):
            raise ValueError(f"{label}: [{lat}, {lon}] is not in {entry['in']}")
        items.append({"id": "wd:" + entry["wd"], "at": [round(lat, 6), round(lon, 6)]})
    return items


def landmarks(downloads: str, listed: list) -> tuple[list, dict]:
    """(items, each outline unsimplified by id) of the named area landmarks of the county: the
    largest ring filed under each name. One listed as {"name", "slug"} has its id from the slug.

    The file covers the whole state, and files a sliver beside the airport under the airport's name.
    """
    county = [ring for row in _census(downloads, "tiger_cousub", "tl_2026_42_cousub")
              if row["attrs"]["COUNTYFP"] == COUNTY for ring in row["parts"] if _signed_area(ring) < 0]
    rows = _census(downloads, "tiger_arealm", "tl_2026_42_arealm")
    items, outlines = [], {}
    for entry in listed:
        name, slug = (entry, _slug(entry)) if isinstance(entry, str) else (entry["name"], entry["slug"])
        rings = [ring for row in rows if row["attrs"]["FULLNAME"] == name
                 and any(_inside((float(row["attrs"]["INTPTLON"]), float(row["attrs"]["INTPTLAT"])), outline)
                         for outline in county)
                 for ring in row["parts"]]
        if not rings:
            raise ValueError(f"no area landmark in the county is called {name!r}")
        ring = max(rings, key=lambda part: abs(_signed_area(part)))
        items.append(_landmark(slug, name, ring, OUTLINE_TOLERANCE_M))
        outlines["lm:" + slug] = ring
    return items, outlines


def basins(downloads: str, names: list) -> list:
    """Items for landmarks.json of the named reservoirs in the county's water file."""
    rows = _census(downloads, "tiger_areawater", "tl_2026_42003_areawater")
    items = []
    for name in names:
        rings = [ring for row in rows if row["attrs"]["FULLNAME"] == name and row["attrs"]["MTFCC"] == POOL
                 for ring in row["parts"] if _signed_area(ring) < 0]
        if len(rings) != 1:
            raise ValueError(f"expected one reservoir called {name!r} in the water file, found {len(rings)}")
        items.append(_landmark(_slug(name), name, rings[0], WATER_TOLERANCE_M))
    return items


def lakes(downloads: str, listed: list) -> list:
    """Items for outlines.json of the listed lakes of the county's water file, each under the name it is `shown` by."""
    rows = _census(downloads, "tiger_areawater", "tl_2026_42003_areawater")
    items = []
    for entry in listed:
        rings = [ring for row in rows if row["attrs"]["FULLNAME"] == entry["name"] and row["attrs"]["MTFCC"] == LAKE
                 for ring in row["parts"] if _signed_area(ring) < 0]
        if len(rings) != 1:
            raise ValueError(f"expected one lake called {entry['name']!r} in the water file, found {len(rings)}")
        items.append(_outlined("water:" + entry["slug"], entry["shown"], rings[0], LAKE_TOLERANCE_M))
    return items


def city_things(downloads: str, listed: list) -> list:
    """Items for outlines.json of the listed courts, pools and buildings of the city's files. An entry names its
    `file`, the `id` and the `type` that the file gives the thing, and a plain `name` for what it is: the city's own
    name of a thing is often a person's or a sponsor's, and does not come into the table. A thing that is not in its
    file once, or is of another type there, raises."""
    features = {}
    items = []
    for entry in listed:
        label = f"{entry['slug']} ({entry['for']})"
        if entry["file"] not in features:
            with open(os.path.join(downloads, entry["file"], entry["file"] + ".geojson"), encoding="utf-8") as f:
                features[entry["file"]] = json.load(f)["features"]
        found = [feature for feature in features[entry["file"]] if feature["properties"]["id"] == entry["id"]]
        if len(found) != 1 or found[0]["geometry"]["type"] != "Polygon":
            raise ValueError(f"{label}: expected one outline with the id {entry['id']} in {entry['file']}, found {len(found)}")
        if found[0]["properties"]["type"] != entry["type"]:
            raise ValueError(f"{label}: it is listed as {entry['type']}, and the file has it as {found[0]['properties']['type']}")
        if not re.fullmatch(r"[a-z' ]+", entry["name"]):
            raise ValueError(f"{label}: {entry['name']!r} is no plain word for what it is")
        ring = [(float(lon), float(lat)) for lon, lat, *_ in found[0]["geometry"]["coordinates"][0]]
        items.append(_outlined("city:" + entry["slug"], entry["name"], ring, 0))
    return items


def _outlined(id: str, name: str, ring: list, tolerance_m: float) -> dict:
    lon, lat = geom.centroid(ring)
    return {"id": id, "name": name, "centroid": [round(lat, 6), round(lon, 6)],
            "outline": _latlon(geom.simplify(ring, tolerance_m) if tolerance_m > 0 else ring)}


def _landmark(slug: str, name: str, ring: list, tolerance_m: float) -> dict:
    lon, lat = geom.centroid(ring)
    return {"id": "lm:" + slug, "name": name, "centroid": [round(lat, 6), round(lon, 6)],
            "outline": _latlon(geom.simplify(ring, tolerance_m))}


def heights(downloads: str, covered: list) -> tuple[dict, bytes]:
    """The grid's description and its samples, over every [lat, lon] given and MARGIN_M more."""
    lat_margin = math.degrees(MARGIN_M / EARTH_RADIUS_M)
    north = max(lat for lat, _ in covered) + lat_margin
    south = min(lat for lat, _ in covered) - lat_margin
    lon_margin = lat_margin / math.cos(math.radians(north))
    west = min(lon for _, lon in covered) - lon_margin
    east = max(lon for _, lon in covered) + lon_margin
    # Outward to whole steps, so every sample sits on one of the tiles' own.
    south, west = (math.floor(edge * STEPS_PER_DEGREE) / STEPS_PER_DEGREE for edge in (south, west))
    north, east = (math.ceil(edge * STEPS_PER_DEGREE) / STEPS_PER_DEGREE for edge in (north, east))
    tiles = hgt.Tiles([os.path.join(downloads, f"hgt_{name.lower()}", f"{name}.hgt")
                       for name in ("N40W080", "N40W081")])
    cols, rows, samples = tiles.grid(south, west, north, east, STEP_ARCSEC)
    about = {"south": south, "west": west, "north": north, "east": east,
             "step_arcsec": STEP_ARCSEC, "cols": cols, "rows": rows, "source": SOURCES["heights"]}
    return about, struct.pack(f"<{len(samples)}h", *samples)


def _write(out: str, name: str, items: list, source: str) -> None:
    """One item to a line, so that a change to one shows as one line."""
    lines = ",\n".join(json.dumps(item, separators=(",", ":"), ensure_ascii=False) for item in items)
    with open(os.path.join(out, name), "w", encoding="utf-8", newline="\n") as f:
        f.write('{"source":' + json.dumps(source, ensure_ascii=False) + ',"items":[\n' + lines + "\n]}\n")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--downloads", required=True)
    parser.add_argument("--out", required=True)
    args = parser.parse_args()
    with open(ROAD_LIST, encoding="utf-8") as f:
        listed = json.load(f)

    road_items, lines = roads(road_pieces(args.downloads), listed["roads"])
    point_items = points(args.downloads, listed["crossings"], lines)
    landmark_items, grounds = landmarks(args.downloads, listed["landmarks"])
    landmark_items += basins(args.downloads, listed["basins"])
    landmark_items += landmarks(args.downloads, listed["grounds"])[0]
    lane_items = lanes(unnamed_streets(args.downloads), grounds, listed["lanes"])
    hoods = neighborhood_rings(args.downloads)
    hood_items = neighborhoods(hoods)
    town_lines = [lines["road:" + entry["slug"]] for entry in listed["roads"] if "brings_no_places" not in entry]
    towns = municipality_rings(args.downloads)
    town_items = municipalities(towns, listed["municipalities"], town_lines,
                                [(item["centroid"][1], item["centroid"][0]) for item in landmark_items])
    river_items = water(args.downloads)
    street_rows = _census(args.downloads, "tiger_roads", "tl_2026_42003_roads")
    city = {"nb:" + name: rings for name, rings in hoods.items()}
    town_rings = {"mu:" + name: rings for name, _, rings in towns}
    pattern_items = patterns(street_rows, {**city, **{town: town_rings[town] for town in listed["suburbs"]}})
    pin_items = pins(street_rows, city, listed["pins"], "street")
    pin_items += pins(street_rows, {ground: [ring] for ground, ring in grounds.items()}, listed["drives"], "drive")
    pin_items += steps(street_rows, city)
    place_items = places(args.downloads, listed["places"], {**city, **town_rings})
    outline_items = lakes(args.downloads, listed["lakes"]) + city_things(args.downloads, listed["city"])

    covered = [p for item in hood_items + town_items + landmark_items for p in item["outline"]]
    covered += [p for item in hood_items + town_items for ring in item.get("more", []) for p in ring]
    covered += [p for item in road_items + lane_items for p in item["line"]]
    covered += [p for item in river_items for ring in item["polygons"] + item["islands"] for p in ring]
    covered += [item["at"] for item in point_items]
    about, samples = heights(args.downloads, covered)

    os.makedirs(args.out, exist_ok=True)
    _write(args.out, "neighborhoods.json", hood_items, SOURCES["neighborhoods"])
    _write(args.out, "municipalities.json", town_items, SOURCES["census"])
    _write(args.out, "water.json", river_items, SOURCES["census"])
    _write(args.out, "roads.json", road_items, SOURCES["census"])
    _write(args.out, "lanes.json", lane_items, SOURCES["census"])
    _write(args.out, "points.json", point_items, SOURCES["wikidata"])
    _write(args.out, "landmarks.json", landmark_items, SOURCES["census"])
    _write(args.out, "places.json", place_items, SOURCES["wikidata"])
    _write(args.out, "outlines.json", outline_items, SOURCES["outlines"])
    _write(args.out, "patterns.json", pattern_items, SOURCES["census"])
    _write(args.out, "pins.json", pin_items, SOURCES["census"])
    with open(os.path.join(args.out, "heights.json"), "w", encoding="utf-8", newline="\n") as f:
        f.write(json.dumps(about) + "\n")
    with open(os.path.join(args.out, "heights.bin"), "wb") as f:
        f.write(samples)

    for item in road_items:
        print(f"{item['id']}: {len(item['line'])} points; {'; '.join(item['source_names'])}")
    total = 0
    for name, count in (("neighborhoods.json", len(hood_items)), ("municipalities.json", len(town_items)),
                        ("water.json", len(river_items)), ("roads.json", len(road_items)),
                        ("lanes.json", len(lane_items)), ("points.json", len(point_items)),
                        ("landmarks.json", len(landmark_items)), ("places.json", len(place_items)),
                        ("outlines.json", len(outline_items)),
                        ("patterns.json", len(pattern_items)), ("pins.json", len(pin_items)),
                        ("heights.json", 1), ("heights.bin", about["cols"] * about["rows"])):
        size = os.path.getsize(os.path.join(args.out, name))
        total += size
        print(f"{name}: {size} bytes, {count} items")
    print(f"total: {total} bytes")
    return 0


if __name__ == "__main__":
    sys.exit(main())
