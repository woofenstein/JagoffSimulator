"""The road selector on made-up roads, then the real downloads and the committed table."""
import hashlib
import json
import math
import os
import re
import struct
import tempfile
import unittest

import extract
import hgt

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
DOWNLOADS = os.path.join(ROOT, "downloads", "mapref")
TABLE = os.path.join(ROOT, "game", "data", "map", "reference")
ROAD_LIST = os.path.join(os.path.dirname(HERE), "road_list.json")
AREAS = os.path.join(ROOT, "game", "data", "map", "areas.json")
LANDMARKS = os.path.join(ROOT, "game", "data", "map", "landmarks.json")
GROUNDS = os.path.join(ROOT, "game", "data", "map", "grounds.json")
MAP_ROADS = os.path.join(ROOT, "game", "data", "map", "roads.json")

LAT, LON = 40.44, -80.0
LAT_M = 2 * math.pi * 6371008.8 / 360
LON_M = LAT_M * math.cos(math.radians(LAT))
BOX = [LAT - 0.01, LON - 0.01, LAT + 0.01, LON + 0.01]  # about a kilometre each way


def at(x, y):
    """The (lon, lat) of a point x metres east and y metres north of a fixed spot."""
    return (LON + x / LON_M, LAT + y / LAT_M)


def line(*metres):
    return [at(x, y) for x, y in metres]


def metres(points):
    """(lat, lon) pairs as flat metres."""
    return [((lon - LON) * LON_M, (lat - LAT) * LAT_M) for lat, lon in points]


def length_m(points) -> float:
    flat = metres(points)
    return sum(math.dist(p, q) for p, q in zip(flat, flat[1:]))


def doubles_back(points, apart_m=500, near_m=60) -> bool:
    """Whether two places more than apart_m apart along (lat, lon) points lie within near_m."""
    flat = metres(points)
    spots = []  # (metres along, place), every 20 m
    along = 0.0
    for p, q in zip(flat, flat[1:]):
        span = math.dist(p, q)
        for n in range(max(1, math.ceil(span / 20))):
            t = n / max(1, math.ceil(span / 20))
            spots.append((along + t * span, (p[0] + t * (q[0] - p[0]), p[1] + t * (q[1] - p[1]))))
        along += span
    cells = {}
    for i, (_, place) in enumerate(spots):
        cells.setdefault((place[0] // near_m, place[1] // near_m), []).append(i)
    for i, (far, place) in enumerate(spots):
        for dx in (-1, 0, 1):
            for dy in (-1, 0, 1):
                for j in cells.get((place[0] // near_m + dx, place[1] // near_m + dy), ()):
                    if spots[j][0] - far > apart_m and math.dist(place, spots[j][1]) < near_m:
                        return True
    return False


def ends_in_a_hook(points, within_m=400, apart_m=150, near_m=60) -> bool:
    """Whether either end of (lat, lon) points comes back near itself inside its last within_m."""
    def start(some):
        part, along = [some[0]], 0.0
        for a, b in zip(some, some[1:]):
            span = length_m([a, b])
            if along + span >= within_m:
                t = (within_m - along) / span
                return part + [(a[0] + t * (b[0] - a[0]), a[1] + t * (b[1] - a[1]))]
            part.append(b)
            along += span
        return part

    return doubles_back(start(points), apart_m, near_m) or doubles_back(start(points[::-1]), apart_m, near_m)


def distance_to_line_m(point, points) -> float:
    """From a (lat, lon) point to the nearest place on (lat, lon) points."""
    (p,), flat = metres([point]), metres(points)
    best = math.inf
    for a, b in zip(flat, flat[1:]):
        dx, dy = b[0] - a[0], b[1] - a[1]
        t = min(1.0, max(0.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / (dx * dx + dy * dy)))
        best = min(best, math.dist(p, (a[0] + t * dx, a[1] + t * dy)))
    return best


def share_on(points, lines, within_m=15, step_m=10) -> float:
    """The share of the way along (lat, lon) points that lies this near one of the lines."""
    def near_box(place, some) -> bool:
        return (min(p[0] for p in some) - 0.001 <= place[0] <= max(p[0] for p in some) + 0.001
                and min(p[1] for p in some) - 0.001 <= place[1] <= max(p[1] for p in some) + 0.001)

    lines = [some for some in lines if any(near_box(place, some) for place in along(points, 50))]
    places = along(points, step_m)
    return sum(any(distance_to_line_m(place, some) <= within_m for some in lines) for place in places) / len(places)


def inside(point, ring) -> bool:
    lat, lon = point
    odd = False
    for (lat1, lon1), (lat2, lon2) in zip(ring, ring[1:] + ring[:1]):
        if (lat1 > lat) != (lat2 > lat) and lon < lon1 + (lat - lat1) / (lat2 - lat1) * (lon2 - lon1):
            odd = not odd
    return odd


class SelectRoadTest(unittest.TestCase):
    def test_a_single_line_comes_back_as_it_is(self):
        road = line((0, 0), (400, 0), (800, 50))
        chosen, dropped = extract.select_road({"Main St": [road]}, ["Main St"], BOX)
        self.assertEqual(chosen, road)
        self.assertEqual(dropped, 0)

    def test_two_carriageways_come_out_as_the_longer_one(self):
        north = line((0, 20), (500, 20), (1010, 20))
        south = line((1000, 0), (500, 0), (0, 0))
        chosen, dropped = extract.select_road({"Pkwy": [south, north]}, ["Pkwy"], BOX)
        self.assertEqual(chosen, north)
        self.assertAlmostEqual(dropped, 1000, delta=1)

    def test_a_record_that_goes_out_and_comes_back_is_cut_at_the_turn(self):
        # One record: out along one side, round a wide bend, and back along the other.
        there_and_back = line((0, 0), (500, 0), (1000, 0), (1030, 15), (1000, 30), (500, 30), (20, 30))
        chosen, dropped = extract.select_road({"Tunl": [there_and_back]}, ["Tunl"], BOX)
        self.assertEqual(chosen, there_and_back[:4])
        self.assertAlmostEqual(dropped, 1014, delta=1)

    def test_carriageways_that_meet_at_a_point_let_the_road_run_on(self):
        # Two carriageways close at a point, turning back by less than join_pieces refuses, and
        # the road runs on from there as one line.
        lead_in = line((-600, 0), (0, 0))
        one_way = line((0, 0), (40, -12), (1000, -12), (1040, 0))
        other_way = line((1040, 0), (1000, 12), (40, 12), (0, 0))
        onward = line((1040, 0), (1900, 0))
        pieces = {"Blvd": [lead_in, one_way, other_way, onward]}
        chosen, dropped = extract.select_road(pieces, ["Blvd"], BOX)
        self.assertEqual((chosen[0], chosen[-1]), (lead_in[0], onward[-1]))
        self.assertAlmostEqual(dropped, 1044, delta=2)
        self.assertFalse(doubles_back([(lat, lon) for lon, lat in chosen]))

    def test_a_second_road_in_the_box_fails_with_both(self):
        pieces = {"Penn Ave": [line((0, 0), (800, 0)), line((0, 600), (700, 600))]}
        with self.assertRaises(ValueError) as caught:
            extract.select_road(pieces, ["Penn Ave"], BOX)
        self.assertIn("Penn Ave", str(caught.exception))
        self.assertEqual(str(caught.exception).count(" m from "), 2)

    def test_a_road_of_the_same_name_outside_the_box_is_left_alone(self):
        here = line((0, 0), (800, 0))
        elsewhere = line((0, 5000), (2000, 5000))
        chosen, _ = extract.select_road({"Penn Ave": [elsewhere, here]}, ["Penn Ave"], BOX)
        self.assertEqual(chosen, here)

    def test_a_circuit_of_the_same_name_elsewhere_is_left_alone(self):
        here = line((0, 0), (800, 0))
        circuit = line((0, 5000), (300, 5000), (300, 5300), (0, 5300), (0, 5010))
        chosen, _ = extract.select_road({"Park Dr": [circuit, here]}, ["Park Dr"], BOX)
        self.assertEqual(chosen, here)

    def test_a_circuit_in_the_box_fails(self):
        circuit = line((0, 0), (300, 0), (300, 300), (0, 300), (0, 10))
        with self.assertRaises(ValueError) as caught:
            extract.select_road({"Park Dr": [circuit]}, ["Park Dr"], BOX)
        self.assertIn("Park Dr", str(caught.exception))
        self.assertIn("turns back", str(caught.exception))

    def test_a_loop_record_gives_one_carriageway_and_the_road_runs_on_at_both_ends(self):
        # One closed record holds both carriageways. It starts part-way along one of them, the
        # road runs on from the fork at its east end, and a last block leaves it just before
        # the turn at its west end.
        fork, block = (3000, 0), (50, 30)
        loop = line((2800, 30), (1500, 30), block, (15, 25), (0, 15), (15, 5), (60, 0), (1500, 0), (2800, 0),
                    fork, (2900, 25), (2800, 30))
        onward = line(fork, (3400, -100), (3800, -300))
        last_block = line(block, (-100, -60))
        chosen, dropped = extract.select_road({"Blvd": [loop, onward, last_block]}, ["Blvd"], BOX)
        self.assertEqual({chosen[0], chosen[-1]}, {onward[-1], last_block[-1]})
        self.assertIn(at(*fork), chosen)
        self.assertIn(at(*block), chosen)
        there = [(lat, lon) for lon, lat in chosen]
        self.assertFalse(doubles_back(there))
        self.assertFalse(ends_in_a_hook(there))
        self.assertGreater(dropped, 2500)

    def test_a_loop_at_the_end_of_a_road_leaves_no_hook(self):
        # Two carriageways meet, the road runs on as one piece, and it ends in a closed record
        # of both carriageways that starts beside its far turn.
        turn = (-10, 0)
        west = line((-20, 3200), (-20, 1900), (0, 1700))
        east = line((20, 3190), (20, 1900), (0, 1700))
        single = line((0, 1700), (0, 1100))
        loop = line((25, 90), (20, 600), (0, 1100), (-20, 600), (-20, 100), turn, (25, 90))
        chosen, _ = extract.select_road({"I- 1": [loop, single, west, east]}, ["I- 1"], BOX)
        self.assertIn(chosen[0], (west[0], east[0]))
        self.assertEqual(chosen[-1], at(*turn))
        self.assertFalse(ends_in_a_hook([(lat, lon) for lon, lat in chosen]))

    def test_a_short_divided_stretch_filed_as_two_records_comes_out_as_one_of_them(self):
        # Near its north end the street parts round an island for 70 m, each side a record of its
        # own, and the sides close at a wide angle before a last short record. Joined as they
        # stand, the line goes up one side and back down the other, and the last record is left over.
        south = line((-360, -710), (-57, -112), (-28, -55), (0, 0))
        one_side = line((0, 0), (7, 3), (30, 49), (32, 63))
        other_side = line((0, 0), (0, 12), (9, 30), (22, 54), (26, 58), (32, 63))
        north = line((32, 63), (44, 81), (50, 89), (53, 93))
        pieces = {"Grant St": [north, one_side, other_side, south]}
        chosen, dropped = extract.select_road(pieces, ["Grant St"], BOX)
        self.assertEqual((chosen[0], chosen[-1]), (south[0], north[-1]))
        self.assertEqual(len(set(chosen)), len(chosen))
        self.assertIn(chosen, (south + one_side[1:] + north[1:], south + other_side[1:] + north[1:]))
        self.assertAlmostEqual(dropped, 72, delta=3)

    def test_two_records_between_the_same_ends_that_run_apart_are_both_kept(self):
        # A crescent leaves the street and comes back to it 400 m on: not its other carriageway.
        street = line((0, 0), (0, 400))
        crescent = line((0, 0), (150, 100), (150, 300), (0, 400))
        with self.assertRaises(ValueError) as caught:
            extract.select_road({"Main St": [line((0, -400), (0, 0)), street, crescent, line((0, 400), (0, 800))]},
                                ["Main St"], BOX)
        self.assertNotIn("comes back beside itself", str(caught.exception))

    def test_a_line_that_ends_in_a_hook_fails(self):
        # Too short a way back to count as a second carriageway, and no way to tell which
        # part is the road.
        hooked = line((0, 0), (1000, 0), (1000, 100), (950, 100), (950, 10))
        with self.assertRaises(ValueError) as caught:
            extract.select_road({"Main St": [hooked]}, ["Main St"], BOX)
        self.assertIn("comes back beside itself", str(caught.exception))

    def test_a_line_that_ends_in_a_hook_is_kept_whole_when_it_is_listed_as_hooked(self):
        hooked = line((0, 0), (1000, 0), (1000, 100), (950, 100), (950, 10))
        entry = {"slug": "main-st", "names": ["Main St"], "box": BOX}
        with self.assertRaises(ValueError):
            extract.select_listed({"Main St": [hooked]}, entry)
        chosen, dropped, beyond = extract.select_listed({"Main St": [hooked]}, {**entry, "hooked": True})
        self.assertEqual((chosen, dropped, beyond), (hooked, 0, 0.0))

    def test_a_continuation_that_does_not_join_fails_with_it(self):
        # The record runs 40 m past the fork, so the road's way on cannot join end to end. It
        # lies outside the box.
        road = line((-500, 0), (1500, 0), (1515, -37))
        onward = line((1500, 0), (3000, 0))
        with self.assertRaises(ValueError) as caught:
            extract.select_road({"Penn Ave": [road, onward]}, ["Penn Ave"], BOX)
        self.assertIn("Penn Ave", str(caught.exception))
        self.assertIn("1500 m from", str(caught.exception))
        self.assertIn("forks", str(caught.exception))

    def test_a_part_cut_off_at_a_turn_that_runs_on_past_the_kept_line_fails(self):
        # The longer part at the turn is the second carriageway with a side road joined to its
        # end, so the part set aside is the road itself, and its first 300 m have no line beside
        # them. Leaving that part out has to be said.
        road = line((0, 0), (2000, 0))
        back = line((2000, 0), (2030, 15), (2000, 30), (300, 30))
        side = line((300, 30), (300, 400))
        pieces = {"Blvd": [road, back, side]}
        with self.assertRaises(ValueError) as caught:
            extract.select_road(pieces, ["Blvd"], BOX)
        self.assertIn("2034 m from", str(caught.exception))
        chosen, dropped = extract.select_road(pieces, ["Blvd"], BOX, left_out=[at(0, 0)])
        self.assertEqual({chosen[0], chosen[-1]}, {at(2030, 15), at(300, 400)})
        self.assertAlmostEqual(dropped, 2034, delta=1)

    def test_a_fork_given_for_the_road_lets_it_carry_on(self):
        road = line((-500, 0), (1500, 0), (1515, -37))
        onward = line((1500, 0), (3000, 0))
        chosen, _ = extract.select_road({"Penn Ave": [road, onward]}, ["Penn Ave"], BOX, forks=[at(1500, 0)])
        self.assertEqual(chosen, line((-500, 0), (1500, 0), (3000, 0)))

    def test_a_line_left_out_for_the_road_is_accepted(self):
        road = line((-500, 0), (1500, 0))
        leg = line((1400, 20), (1400, 400))
        with self.assertRaises(ValueError):
            extract.select_road({"Carson St": [road, leg]}, ["Carson St"], BOX)
        chosen, _ = extract.select_road({"Carson St": [road, leg]}, ["Carson St"], BOX, left_out=[at(1400, 20)])
        self.assertEqual(chosen, road)

    def test_a_fork_or_a_leaving_out_that_fits_nothing_fails(self):
        road = line((-500, 0), (1500, 0))
        for settled in ({"forks": [at(700, 0)]}, {"left_out": [at(1400, 20)]}):
            with self.assertRaises(ValueError) as caught:
                extract.select_road({"Main St": [road]}, ["Main St"], BOX, **settled)
            self.assertIn("Main St", str(caught.exception))

    def test_a_stretch_listed_under_two_names_counts_once(self):
        route = line((0, 0), (400, 0), (800, 0))
        street = line((400, 0), (800, 0), (1200, 0))
        chosen, dropped = extract.select_road({"Rte 1": [route], "Main St": [street]}, ["Rte 1", "Main St"], BOX)
        self.assertEqual(chosen, route + street[2:])
        self.assertEqual(dropped, 0)

    def test_no_road_of_that_name_in_the_box_fails(self):
        with self.assertRaises(ValueError) as caught:
            extract.select_road({"Main St": [line((0, 5000), (800, 5000))]}, ["Main St"], BOX)
        self.assertIn("Main St", str(caught.exception))

    def test_a_road_shorter_than_300_m_fails(self):
        with self.assertRaises(ValueError):
            extract.select_road({"Main St": [line((0, 0), (250, 0))]}, ["Main St"], BOX)


def load(name):
    with open(os.path.join(TABLE, name), encoding="utf-8") as f:
        return json.load(f)


def by_id(name) -> dict:
    return {item["id"]: item for item in load(name)["items"]}


class StretchTest(unittest.TestCase):
    """An entry of the road list that keeps only a stretch of its line."""

    ROAD = line((-500, 0), (0, 0), (400, 0), (800, 50), (3000, 50))

    def entry(self, **more):
        return {"slug": "main-st", "names": ["Main St"], "box": BOX, **more}

    def stretch(self, start, end):
        (lon1, lat1), (lon2, lat2) = start, end
        return {"from": [lat1, lon1], "to": [lat2, lon2], "why": "the road runs on into places the map does not hold"}

    def test_an_entry_without_a_stretch_keeps_the_whole_line(self):
        chosen, left, beyond = extract.select_listed({"Main St": [self.ROAD]}, self.entry())
        self.assertEqual(chosen, self.ROAD)
        self.assertEqual((left, beyond), (0, 0))

    def test_a_stretch_keeps_the_line_between_its_two_points(self):
        entry = self.entry(stretch=self.stretch(at(0, 0), at(800, 50)))
        chosen, _, beyond = extract.select_listed({"Main St": [self.ROAD]}, entry)
        self.assertEqual(chosen, self.ROAD[1:4])
        self.assertAlmostEqual(beyond, 500 + 2200, delta=1)

    def test_a_stretch_may_be_given_either_way_round_and_may_end_where_the_line_ends(self):
        entry = self.entry(stretch=self.stretch(at(800, 50), at(-500, 0)))
        chosen, _, beyond = extract.select_listed({"Main St": [self.ROAD]}, entry)
        self.assertEqual(chosen, self.ROAD[:4])
        self.assertAlmostEqual(beyond, 2200, delta=1)

    def test_a_stretch_end_that_is_not_a_point_of_the_line_fails(self):
        entry = self.entry(stretch=self.stretch(at(0, 0), at(600, 25)))
        with self.assertRaises(ValueError) as caught:
            extract.select_listed({"Main St": [self.ROAD]}, entry)
        self.assertIn("main-st", str(caught.exception))
        self.assertIn("is not a point of the line", str(caught.exception))

    def test_the_box_picks_the_line_and_need_not_hold_the_stretch(self):
        entry = self.entry(stretch=self.stretch(at(800, 50), at(3000, 50)))
        entry["box"] = [LAT - 0.01, LON - 0.01, LAT + 0.01, LON + 0.005]  # ends about 420 m east
        chosen, _, _ = extract.select_listed({"Main St": [self.ROAD]}, entry)
        self.assertEqual(chosen, self.ROAD[3:])

    def test_a_stretch_shorter_than_300_m_fails(self):
        road = line((-500, 0), (0, 0), (250, 0), (3000, 0))
        entry = self.entry(stretch=self.stretch(at(0, 0), at(250, 0)))
        with self.assertRaises(ValueError) as caught:
            extract.select_listed({"Main St": [road]}, entry)
        self.assertIn("too short", str(caught.exception))

    def test_a_stretch_with_both_ends_on_one_point_fails(self):
        entry = self.entry(stretch=self.stretch(at(400, 0), at(400, 0)))
        with self.assertRaises(ValueError):
            extract.select_listed({"Main St": [self.ROAD]}, entry)

    def test_the_table_says_how_much_of_the_line_was_left_beyond_a_stretch(self):
        entry = self.entry(stretch=self.stretch(at(0, 0), at(800, 50)))
        items, lines = extract.roads({"Main St": [self.ROAD]}, [entry])
        self.assertEqual(lines["road:main-st"], self.ROAD[1:4])
        self.assertEqual(items[0]["source_names"], ["Main St", "one stretch kept; 2700 m of the line beyond it left out"])

    def test_what_ran_alongside_is_said_to_be_of_the_whole_line_when_a_stretch_is_kept(self):
        north = line((0, 20), (500, 20), (1010, 20), (3000, 20))
        south = line((1000, 0), (500, 0), (0, 0))
        whole = {"slug": "pkwy", "names": ["Pkwy"], "box": BOX}
        items, _ = extract.roads({"Pkwy": [south, north]}, [whole])
        self.assertEqual(items[0]["source_names"][1], "one line kept; 1000 m running alongside it left out "
                         "(the other carriageway, where the road is divided)")
        # The stretch lies wholly past the other carriageway: none of those 1000 m ran beside it.
        part = dict(whole, stretch=self.stretch(at(1010, 20), at(3000, 20)))
        items, lines = extract.roads({"Pkwy": [south, north]}, [part])
        self.assertEqual(lines["road:pkwy"], north[2:])
        self.assertEqual(items[0]["source_names"][1:], [
            "one line kept; 1000 m running alongside the whole of it, before the stretch was taken, left out "
            "(the other carriageway, where the road is divided)",
            "one stretch kept; 1010 m of the line beyond it left out"])


class ClosedRoadTest(unittest.TestCase):
    """An entry of the road list for a road that is one closed record."""

    LOOP = line((0, 0), (500, 0), (500, 400), (0, 400), (0, 0))

    def entry(self, **more):
        return {"slug": "park-dr", "names": ["Park Dr"], "box": BOX, "closed": True, **more}

    def test_a_closed_record_comes_back_as_it_is(self):
        elsewhere = line((0, 5000), (900, 5000), (900, 6000), (0, 6000), (0, 5000))
        chosen, dropped, beyond = extract.select_listed({"Park Dr": [elsewhere, self.LOOP]}, self.entry())
        self.assertEqual(chosen, self.LOOP)
        self.assertEqual((dropped, beyond), (0, 0))

    def test_a_loop_that_the_list_does_not_call_closed_fails(self):
        entry = self.entry()
        del entry["closed"]
        with self.assertRaises(ValueError) as caught:
            extract.select_listed({"Park Dr": [self.LOOP]}, entry)
        self.assertIn("turns back", str(caught.exception))

    def test_a_road_that_does_not_close_fails_when_the_list_calls_it_closed(self):
        with self.assertRaises(ValueError) as caught:
            extract.select_listed({"Park Dr": [self.LOOP[:-1]]}, self.entry())
        self.assertIn("Park Dr", str(caught.exception))
        self.assertIn("closes on itself", str(caught.exception))

    def test_two_loops_in_the_box_fail_with_both(self):
        other = line((0, 600), (400, 600), (400, 900), (0, 900), (0, 600))
        with self.assertRaises(ValueError) as caught:
            extract.select_listed({"Park Dr": [self.LOOP, other]}, self.entry())
        self.assertEqual(str(caught.exception).count(" m from "), 2)

    def test_a_spur_of_the_loop_has_to_be_left_out_by_name(self):
        pieces = {"Park Dr": [self.LOOP, line((500, 400), (700, 600))]}
        with self.assertRaises(ValueError) as caught:
            extract.select_listed(pieces, self.entry())
        self.assertIn("left_out", str(caught.exception))
        (lon, lat) = at(700, 600)
        chosen, _, _ = extract.select_listed(pieces, self.entry(left_out=[{"at": [lat, lon], "why": "a spur"}]))
        self.assertEqual(chosen, self.LOOP)


class LaneTest(unittest.TestCase):
    """Ways along unnamed streets inside a ground, on a made-up grid."""

    GROUND = line((-50, -50), (450, -50), (450, 450), (-50, 450), (-50, -50))
    # A square of streets with a slanting one across it, and one that touches none of them.
    STREETS = [line((0, 0), (200, 0), (400, 0)), line((400, 0), (400, 400)), line((0, 0), (0, 400), (400, 400)),
               line((0, 0), (200, 200), (400, 400)), line((100, 300), (150, 350))]

    def lane(self, start, end, *via, streets=None):
        def latlon(point):
            lon, lat = at(*point)
            return [lat, lon]

        entry = {"slug": "far-lane", "within": "lm:ground", "from": latlon(start), "to": latlon(end),
                 "via": [latlon(point) for point in via]}
        return extract.lane(self.STREETS if streets is None else streets, self.GROUND, entry)

    def test_the_shortest_way_is_taken(self):
        self.assertEqual(self.lane((0, 0), (400, 400)), line((0, 0), (200, 200), (400, 400)))

    def test_a_via_leads_the_lane_another_way(self):
        self.assertEqual(self.lane((0, 0), (400, 400), (400, 0)), line((0, 0), (200, 0), (400, 0), (400, 400)))

    def test_vias_are_taken_in_their_order(self):
        self.assertEqual(self.lane((200, 0), (0, 400), (400, 0), (400, 400)),
                         line((200, 0), (400, 0), (400, 400), (0, 400)))

    def test_a_shorter_way_outside_the_ground_is_not_taken(self):
        streets = [line((400, 0), (500, 200), (400, 400)), line((400, 0), (0, 0), (0, 400), (400, 400))]
        self.assertEqual(self.lane((400, 0), (400, 400), streets=streets), streets[1])

    def test_no_way_fails_with_the_lane_s_name(self):
        with self.assertRaises(ValueError) as caught:
            self.lane((0, 0), (150, 350))
        self.assertIn("far-lane", str(caught.exception))
        self.assertIn("no way", str(caught.exception))

    def test_an_end_is_put_on_the_nearest_street_within_15_m(self):
        lane = self.lane((100, 10), (400, 400), (400, 0))
        self.assertLess(math.dist(*metres([lane[0][::-1], at(100, 0)[::-1]])), 0.01)
        self.assertEqual(lane[1:], line((200, 0), (400, 0), (400, 400)))

    def test_an_end_farther_than_15_m_from_a_street_fails_with_the_lane_s_name(self):
        for ends in (((200, -16), (400, 400)), ((400, 400), (200, -16))):
            with self.assertRaises(ValueError) as caught:
                self.lane(*ends)
            self.assertIn("far-lane", str(caught.exception))
            self.assertIn("16 m", str(caught.exception))

    def test_a_via_that_makes_the_lane_double_back_fails(self):
        with self.assertRaises(ValueError) as caught:
            self.lane((200, 0), (400, 0), (0, 0))
        self.assertIn("far-lane", str(caught.exception))
        self.assertIn("twice", str(caught.exception))

    def test_a_lane_keeps_the_point_where_another_one_ends(self):
        # (200, 0) lies on a straight stretch, so simplifying alone would drop it.
        entries = [{"slug": slug, "within": "lm:ground", "from": list(at(*a)[::-1]), "to": list(at(*b)[::-1])}
                   for slug, a, b in (("long", (0, 0), (400, 0)), ("side", (200, 0), (200, 300)))]
        streets = [line((0, 0), (100, 0), (200, 0), (300, 0), (400, 0)), line((200, 0), (200, 300))]
        long_lane, side_lane = extract.lanes(streets, {"lm:ground": self.GROUND}, entries)
        self.assertEqual([long_lane["id"], side_lane["id"]], ["lane:long", "lane:side"])
        self.assertEqual(len(long_lane["line"]), 3)
        self.assertEqual(long_lane["line"][1], side_lane["line"][0])


class PatternTest(unittest.TestCase):
    """Which way a place's streets run, on made-up streets in a square of a kilometre."""

    SQUARE = [line((0, 0), (1000, 0), (1000, 1000), (0, 1000), (0, 0))]

    def test_streets_along_and_across_count_as_one_bearing(self):
        # 600 m to 12 degrees east of north, 200 m square to 16 degrees, 200 m to 50 degrees.
        def run(x, y, bearing, length):
            turn = math.radians(bearing)
            return line((x, y), (x + length * math.sin(turn), y + length * math.cos(turn)))

        streets = [run(200, 200, 12, 600), run(400, 500, 106, 200), run(700, 200, 50, 200)]
        found = extract.pattern(streets, self.SQUARE)
        self.assertEqual(found["bearing_deg"], 13)  # by length: three parts of 12 to one of 16
        self.assertEqual(found["share"], 0.8)
        self.assertEqual(found["km"], 1.0)

    def test_the_steps_on_either_side_of_north_are_neighbours(self):
        # 17 m aside in 500 is 1.95 degrees, to the east of north and to the west of it.
        east, west = line((100, 0), (117, 500)), line((300, 0), (283, 500))
        other = line((500, 100), (800, 400))
        for streets, bearing in (([east, west, other], 0), ([east, line((400, 0), (417, 500)), west, other], 0.6),
                                 ([east, west, line((400, 0), (383, 500)), other], 89.4)):
            self.assertAlmostEqual(extract.pattern(streets, self.SQUARE)["bearing_deg"], bearing, delta=0.11)
        self.assertAlmostEqual(extract.pattern([east, west, other], self.SQUARE)["share"], 0.7, delta=0.01)

    def test_a_bearing_that_rounds_to_90_is_0(self):
        # 0.2 m aside in 500 is 0.02 degrees west of north.
        self.assertEqual(extract.pattern([line((100, 0), (99.8, 500))], self.SQUARE)["bearing_deg"], 0)

    def test_only_streets_with_a_name_are_measured(self):
        def row(name, kind, *points):
            return {"attrs": {"FULLNAME": name, "MTFCC": kind}, "parts": [line(*points)]}

        rows = [row("Main St", "S1400", (100, 100), (100, 500)), row("", "S1400", (200, 100), (800, 700)),
                row("Hill St", "S1720", (300, 100), (900, 700))]
        self.assertEqual(extract.patterns(rows, {"nb:A": self.SQUARE}),
                         [{"id": "pt:A", "of": "nb:A", "bearing_deg": 0, "share": 1.0, "km": 0.4}])

    def test_only_what_lies_inside_counts_and_a_stretch_filed_twice_counts_once(self):
        street = line((500, 100), (500, 500), (500, 900), (500, 1300), (900, 1300))
        found = extract.pattern([street, street[1::-1]], self.SQUARE)
        self.assertEqual((found["share"], found["km"]), (1.0, 0.8))

    def test_a_place_without_a_street_fails(self):
        with self.assertRaises(ValueError):
            extract.pattern([line((2000, 0), (2000, 500))], self.SQUARE)


class SelectPinTest(unittest.TestCase):
    """The one line of a name inside a place: a square of a kilometre with made-up streets."""

    SQUARE = [line((0, 0), (1000, 0), (1000, 1000), (0, 1000), (0, 0))]

    def ends(self, *pieces):
        chosen = extract.select_pin(list(pieces), self.SQUARE, "Main St")
        return [tuple(round(v) for v in place) for place in metres([(lat, lon) for lon, lat in (chosen[0], chosen[-1])])]

    def test_pieces_no_more_than_60_m_apart_are_one_line(self):
        self.assertEqual(self.ends(line((100, 500), (400, 500)), line((455, 500), (800, 500))), [(100, 500), (800, 500)])

    def test_pieces_farther_apart_fail_with_both(self):
        with self.assertRaises(ValueError) as caught:
            self.ends(line((100, 500), (400, 500)), line((465, 500), (800, 500)))
        self.assertIn("Main St", str(caught.exception))
        self.assertEqual(str(caught.exception).count(" m from "), 2)

    def test_the_longest_of_several_lines_is_kept_only_where_the_list_asks_for_it(self):
        pieces = [line((100, 500), (400, 500)), line((465, 500), (900, 500))]
        chosen = extract.select_pin(pieces, self.SQUARE, "Main St", longest=True)
        self.assertEqual(chosen[-1], pieces[1][-1])
        self.assertAlmostEqual(extract._length_m(chosen), 435, delta=1)
        with self.assertRaises(ValueError):
            extract.select_pin(pieces[:1], self.SQUARE, "Main St", longest=True)

    def test_a_street_of_the_same_name_elsewhere_is_left_alone(self):
        self.assertEqual(self.ends(line((3000, 500), (5000, 500)), line((100, 200), (400, 200))), [(100, 200), (400, 200)])

    def test_another_place_s_street_of_the_name_that_reaches_in_is_left_alone(self):
        self.assertEqual(self.ends(line((-900, 500), (150, 500)), line((300, 500), (900, 500))), [(300, 500), (900, 500)])

    def test_a_street_that_runs_on_is_cut_at_the_edge(self):
        (_, start), (_, end) = self.ends(line((500, -700), (500, 300), (500, 600)))
        self.assertTrue(-extract.PIN_EDGE_M - 1 <= start <= 0, start)
        self.assertEqual(end, 600)

    def test_a_street_along_the_edge_is_whole_though_it_wavers_over_it(self):
        self.assertEqual(self.ends(line((100, 5), (300, -10), (500, 5), (700, -10), (900, 5))), [(100, 5), (900, 5)])

    def test_of_two_carriageways_one_is_kept(self):
        self.assertEqual(self.ends(line((100, 500), (900, 500)), line((890, 520), (120, 520))), [(100, 500), (900, 500)])

    def test_a_name_with_no_line_in_the_place_fails(self):
        with self.assertRaises(ValueError):
            self.ends(line((3000, 500), (5000, 500)))

    def test_a_line_that_comes_back_to_itself_fails(self):
        with self.assertRaises(ValueError):
            self.ends(line((100, 100), (900, 100), (900, 900), (100, 900), (100, 100)))


class PinRowsTest(unittest.TestCase):
    """The rows of pins.json from made-up records, in two places side by side, each a square of a kilometre."""

    PLACES = {"nb:West End": [line((0, 0), (1000, 0), (1000, 1000), (0, 1000), (0, 0))],
              "nb:East End": [line((1000, 0), (2000, 0), (2000, 1000), (1000, 1000), (1000, 0))]}

    def row(self, name, kind, *points):
        return {"attrs": {"FULLNAME": name, "MTFCC": kind}, "parts": [line(*points)]}

    def test_steps_are_kept_from_60_m_up_with_a_name_and_in_the_city(self):
        rows = [self.row("Short St", "S1720", (100, 100), (100, 159)), self.row("Long St", "S1720", (200, 100), (200, 161)),
                self.row("", "S1720", (300, 100), (300, 200)), self.row("Far St", "S1720", (5000, 100), (5000, 200)),
                self.row("Street St", "S1400", (400, 100), (400, 200))]
        found = extract.steps(rows, self.PLACES)
        self.assertEqual([(pin["id"], pin["of"], pin["name"], pin["kind"]) for pin in found],
                         [("pin:west-end-long-street-steps", "nb:West End", "Long Street", "steps")])
        self.assertAlmostEqual(length_m(found[0]["line"]), 61, delta=0.5)

    def test_steps_of_one_name_in_one_place_are_told_apart_by_a_number(self):
        rows = [self.row("Hill St", "S1720", (x, 100), (x, 200)) for x in (100, 1100, 300)]
        self.assertEqual([pin["id"] for pin in extract.steps(rows, self.PLACES)],
                         ["pin:west-end-hill-street-steps", "pin:east-end-hill-street-steps", "pin:west-end-hill-street-steps-2"])

    def test_a_pin_is_filed_under_the_place_that_holds_most_of_it(self):
        rows = [self.row("Main St", "S1400", (700, 500), (1900, 500)), self.row("Oak St", "S1200", (200, 300), (1100, 300))]
        found = extract.pins(rows, self.PLACES, [{"of": list(self.PLACES), "streets": ["Main St", "Oak St"]}], "street")
        self.assertEqual([(pin["id"], pin["of"], pin["kind"]) for pin in found],
                         [("pin:east-end-main-street", "nb:East End", "street"), ("pin:west-end-oak-street", "nb:West End", "street")])

    def test_steps_of_a_street_s_name_are_no_part_of_its_pin(self):
        rows = [self.row("Main St", "S1400", (100, 500), (500, 500)), self.row("Main St", "S1720", (500, 500), (700, 500))]
        found, = extract.pins(rows, self.PLACES, [{"of": ["nb:West End"], "streets": ["Main St"]}], "street")
        self.assertAlmostEqual(length_m(found["line"]), 400, delta=1)


class PlacesTest(unittest.TestCase):
    """The rows of places.json from a made-up file of places."""

    RINGS = {"nb:West End": [line((0, 0), (1000, 0), (1000, 1000), (0, 1000), (0, 0))]}
    TOWER = {"wd": "Q1", "kind": "skyscraper", "in": "nb:West End", "for": "a tower"}

    def places(self, rows, *listed):
        with tempfile.TemporaryDirectory() as downloads:
            os.mkdir(os.path.join(downloads, "wikidata_places"))
            with open(os.path.join(downloads, "wikidata_places", "wikidata_places.csv"), "w", encoding="utf-8") as f:
                f.write("item,itemLabel,kindLabel,c\n")
                for item, kind, (lon, lat) in rows:
                    f.write(f'http://www.wikidata.org/entity/{item},"A Name, Inc.",{kind},Point({lon} {lat})\n')
            return extract.places(downloads, list(listed), self.RINGS)

    def test_a_place_is_its_id_and_where_it_is_and_no_name(self):
        spot = at(500, 500)
        found = self.places([("Q1", "skyscraper", spot), ("Q2", "park", at(100, 100))], self.TOWER)
        self.assertEqual(found, [{"id": "wd:Q1", "at": [round(spot[1], 6), round(spot[0], 6)]}])

    def test_a_thing_filed_under_several_kinds_is_one_place(self):
        self.assertEqual(len(self.places([("Q1", "tower block", at(500, 500)), ("Q1", "skyscraper", at(500, 500))], self.TOWER)), 1)

    def test_a_thing_with_two_places_or_none_fails(self):
        for rows in ([("Q1", "skyscraper", at(500, 500)), ("Q1", "skyscraper", at(600, 500))], [("Q2", "skyscraper", at(500, 500))]):
            with self.assertRaisesRegex(ValueError, "Q1 .*expected one place"):
                self.places(rows, self.TOWER)

    def test_of_two_places_the_list_may_say_which(self):
        spots = [at(500, 500), at(600, 500)]
        rows = [("Q1", "skyscraper", spot) for spot in spots]
        for lon, lat in spots:
            found = self.places(rows, {**self.TOWER, "at": [lat, lon], "why": "It stands there."})
            self.assertEqual(found[0]["at"], [round(lat, 6), round(lon, 6)])
        with self.assertRaisesRegex(ValueError, "Q1 .*expected one place"):
            self.places(rows, {**self.TOWER, "at": [LAT, LON], "why": "It stands there."})

    def test_a_thing_of_another_kind_or_outside_its_neighborhood_fails(self):
        with self.assertRaisesRegex(ValueError, "Q1 .*skyscraper"):
            self.places([("Q1", "park", at(500, 500))], self.TOWER)
        with self.assertRaisesRegex(ValueError, "Q1 .*nb:West End"):
            self.places([("Q1", "skyscraper", at(1500, 500))], self.TOWER)


class PointsTest(unittest.TestCase):
    """The rows of points.json from a made-up file of crossings."""

    LINES = {"road:first-st": line((0, 0), (1000, 0))}
    BRIDGE = {"wd": "Q1", "name": "Some Person Bridge", "road": "first-st"}
    RENAMED = {**BRIDGE, "name": "First Street Bridge", "goes_by": "It goes by its street."}

    def points(self, spot, *listed):
        with tempfile.TemporaryDirectory() as downloads:
            os.mkdir(os.path.join(downloads, "wikidata"))
            row = {"item": "http://www.wikidata.org/entity/Q1", "itemLabel": "Some Person Bridge", "kindLabel": "bridge",
                   "coord": f"Point({spot[0]} {spot[1]})"}
            with open(os.path.join(downloads, "wikidata", "wikidata_crossings.json"), "w", encoding="utf-8") as f:
                json.dump({"results": {"bindings": [{key: {"value": value} for key, value in row.items()}]}}, f)
            return extract.points(downloads, list(listed), self.LINES)

    def test_a_crossing_goes_by_its_official_name_and_another_name_fails(self):
        self.assertEqual(self.points(at(500, 0), self.BRIDGE)[0]["name"], "Some Person Bridge")
        with self.assertRaisesRegex(ValueError, "Q1 is .* in Wikidata, not 'First Street Bridge'"):
            self.points(at(500, 0), {**self.BRIDGE, "name": "First Street Bridge"})

    def test_one_that_goes_by_another_name_is_found_by_its_id_and_stands_where_it_did(self):
        named, renamed = (self.points(at(500, 0), entry)[0] for entry in (self.BRIDGE, self.RENAMED))
        self.assertEqual(renamed, {**named, "name": "First Street Bridge"})
        with self.assertRaisesRegex(ValueError, "First Street Bridge is .* m from road:first-st"):
            self.points(at(500, 900), self.RENAMED)


class CityThingsTest(unittest.TestCase):
    """The rows of outlines.json that come from a made-up file of the city's."""

    COURT = {"file": "city_courts", "id": 7, "type": "Tennis", "slug": "hill-park-tennis-court-1", "name": "tennis court",
             "for": "the courts by the gate"}

    def things(self, features, *listed):
        with tempfile.TemporaryDirectory() as downloads:
            os.mkdir(os.path.join(downloads, "city_courts"))
            with open(os.path.join(downloads, "city_courts", "city_courts.geojson"), "w", encoding="utf-8") as f:
                json.dump({"type": "FeatureCollection", "features": [
                    {"type": "Feature", "properties": {"id": number, "name": name, "type": kind},
                     "geometry": {"type": "Polygon", "coordinates": [[list(p) for p in ring]]}}
                    for number, name, kind, ring in features]}, f)
            return extract.city_things(downloads, list(listed))

    def test_a_thing_is_its_id_a_plain_word_for_it_and_its_outline(self):
        ring = line((0, 0), (11, 0), (11, 24), (0, 24), (0, 0))
        found, = self.things([(7, "A. Person Memorial Court 1", "Tennis", ring), (8, "Another Court", "Tennis", ring)], self.COURT)
        self.assertEqual(list(found), ["id", "name", "centroid", "outline"])
        self.assertEqual((found["id"], found["name"]), ("city:hill-park-tennis-court-1", "tennis court"))
        self.assertEqual(found["outline"], [[round(lat, 6), round(lon, 6)] for lon, lat in ring])
        middle = at(5.5, 12)
        self.assertEqual(found["centroid"], [round(middle[1], 6), round(middle[0], 6)])

    def test_a_thing_that_is_not_in_the_file_once_fails(self):
        ring = line((0, 0), (11, 0), (11, 24), (0, 24), (0, 0))
        for features in ([(8, "Another Court", "Tennis", ring)], [(7, "A Court", "Tennis", ring)] * 2):
            with self.assertRaisesRegex(ValueError, "hill-park-tennis-court-1 .*expected one"):
                self.things(features, self.COURT)

    def test_a_thing_of_another_type_fails(self):
        ring = line((0, 0), (11, 0), (11, 24), (0, 24), (0, 0))
        with self.assertRaisesRegex(ValueError, "hill-park-tennis-court-1 .*Tennis.*Hockey"):
            self.things([(7, "A Court", "Hockey", ring)], self.COURT)

    def test_a_name_that_is_not_a_plain_word_fails(self):
        ring = line((0, 0), (11, 0), (11, 24), (0, 24), (0, 0))
        with self.assertRaisesRegex(ValueError, "hill-park-tennis-court-1 .*plain"):
            self.things([(7, "A Court", "Tennis", ring)], {**self.COURT, "name": "A. Person Court"})


class ShownNameTest(unittest.TestCase):
    def test_a_census_name_comes_out_in_full_words(self):
        for census, shown in (("N Euclid Ave", "North Euclid Avenue"), ("S 18th St", "South 18th Street"),
                              ("1st Ave", "First Avenue"), ("44th St", "44th Street"), ("Main St", "Main Street"),
                              ("Fort Duquesne Blvd", "Fort Duquesne Boulevard"), ("E End Ave", "East End Avenue"),
                              ("Darlington Rd", "Darlington Road"), ("W Circuit Rd", "West Circuit Road"),
                              ("Overlook Dr", "Overlook Drive"), ("Lappe Ln", "Lappe Lane"), ("Lauer Way", "Lauer Way")):
            self.assertEqual(extract.shown_name(census), shown)

    def test_an_ending_it_does_not_know_fails(self):
        with self.assertRaises(ValueError):
            extract.shown_name("Forsythia Xing")


class FurtherPiecesTest(unittest.TestCase):
    def test_every_piece_above_a_twentieth_of_a_square_kilometre_is_kept_largest_first(self):
        def square(x, size):
            return line((x, 0), (x + size, 0), (x + size, size), (x, size), (x, 0))

        largest, middle, small, sliver = square(0, 1000), square(2000, 500), square(3000, 230), square(4000, 220)
        item, = extract._places([("A", "A", [small, sliver, largest, middle])], "nb:")
        self.assertEqual(item["outline"], extract._latlon(largest))
        self.assertEqual(item["more"], [extract._latlon(middle), extract._latlon(small)])

    def test_a_place_in_one_piece_has_no_field_for_more(self):
        item, = extract._places([("A", "A", [line((0, 0), (900, 0), (900, 900), (0, 0))])], "nb:")
        self.assertNotIn("more", item)


# What the table held before round 2's rows were added: how many rows, and the SHA-256 of them without "more". Six bridges of
# points.json go by their street or an older name since rounds 4 and 5, here and below.
ROUND_1_ROWS = {
    "neighborhoods.json": (90, "a240fd0e4439c0d10e3710d4903f1c83bd28c9bea138722a6de13adc706c1b73"),
    "municipalities.json": (53, "a3958e5f5996b72d2a3457e04b8620e65f680a0e9b33138d7933e2b350492d87"),
    "landmarks.json": (5, "1bfa0f5ab4996ca83b3b92c9f8d992c90228fa42820c37bb3c4ab93340274a6e"),
    "points.json": (22, "46f63fb5df3d3e764ff9ba3d3569667b412aefd7ad42ae08c85b201e1391b2ca"),
    "roads.json": (91, "305869c7edf8c242088071368fae87a479a682917befbed11605f45c1ce917f1"),
    "water.json": (3, "3c01326cecc4c517d09542c379cc33c1038f87d9fa5b499b810d34ab8d33ab6b"),
}

# What the table held before round 3's side streets: how many rows, and the SHA-256 of them.
ROWS_BEFORE_THE_SIDE_STREETS = {
    "neighborhoods.json": (90, "39d815feb63e6019267498ca84b7fc2d3e2dcb343ff7015ac2d83b496eeff179"),
    "municipalities.json": (53, "590520cd69c8f63a393fd9da62078441a1fc5de96776e0f273ae493820b3b4e8"),
    "landmarks.json": (9, "d15409d8975cc3a71c71d4c26be0df0d81eee586f212e5d378dc5b5d08cb6858"),
    "points.json": (27, "53e7edd4fb7cd8288ee423adbe77ee3298ac7ad944e8ffb34c26a25ab947a3bc"),
    "roads.json": (108, "2d3dd3681d3c621a2fb5c738a3bf4ebf03b3ca7066590a5112ceb43053be0ce5"),
    "water.json": (3, "3c01326cecc4c517d09542c379cc33c1038f87d9fa5b499b810d34ab8d33ab6b"),
    "lanes.json": (5, "f8f65b323ff73ccb1aca789dec20f6144e4d06947516ff6dcfd7900b4301f246"),
}
HEIGHTS_BEFORE_THE_SIDE_STREETS = {
    "heights.json": "5b43e1577a4e9613b9173aacc8c7a4665addcbe9a75fdcc3a0fd323e8b32dcdb",
    "heights.bin": "442b510f92b4ad760308ca6da180671dcfe3e8dec89c9257b402b1e16790b889",
}


def area_km2(ring) -> float:
    flat = metres(ring)
    return abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(flat, flat[1:] + flat[:1]))) / 2e6


def apart_m(a, b) -> float:
    """Between two (lat, lon) points."""
    return math.dist(*metres([a, b]))


def along(points, step_m=2) -> list:
    """Places along (lat, lon) points, no farther apart than step_m."""
    places = [tuple(points[0])]
    for a, b in zip(points, points[1:]):
        steps = max(1, math.ceil(apart_m(a, b) / step_m))
        places += [(a[0] + (b[0] - a[0]) * n / steps, a[1] + (b[1] - a[1]) * n / steps) for n in range(1, steps + 1)]
    return places


class Round2Test(unittest.TestCase):
    """What the owner's notes on the first drawing brought into the committed table."""

    @classmethod
    def setUpClass(cls):
        cls.roads = {road: item["line"] for road, item in by_id("roads.json").items()}

    def assert_runs(self, road, start, end, length, within=5):
        """The road runs between the two places, whichever way, and is this long. The figures are of the
        Census line; the table's is simplified to 10 m, which takes up to 2 % off it."""
        ends = sorted([self.roads[road][0], self.roads[road][-1]])
        for real, expected in zip(ends, sorted([start, end])):
            self.assertLess(apart_m(real, expected), within, f"{road}: {real} for {expected}")
        self.assertTrue(0.98 * length <= length_m(self.roads[road]) <= 1.005 * length, f"{road}: {length_m(self.roads[road])}")

    def test_the_rows_of_round_1_are_as_they_were(self):
        for name, (count, digest) in ROUND_1_ROWS.items():
            rows = [{key: value for key, value in item.items() if key != "more"} for item in load(name)["items"][:count]]
            self.assertEqual(hashlib.sha256(json.dumps(rows, ensure_ascii=False).encode()).hexdigest(), digest, name)

    def test_no_neighborhood_or_municipality_came_in(self):
        # The trail runs through two townships that the table does not hold.
        for name in ("neighborhoods.json", "municipalities.json", "water.json"):
            self.assertEqual(len(load(name)["items"]), ROUND_1_ROWS[name][0], name)

    def test_reservoir_drive_is_one_closed_line(self):
        loop = self.roads["road:reservoir-dr"]
        self.assertEqual(loop[0], loop[-1])
        self.assertTrue(1700 <= length_m(loop) <= 1900, length_m(loop))
        self.assertLess(distance_to_line_m((40.4787, -79.916), loop), 20)
        self.assertLess(distance_to_line_m(self.roads["road:north-highland-ave"][-1], loop), 10)

    def test_the_reservoir_lies_inside_its_drive(self):
        reservoir = by_id("landmarks.json")["lm:highland-park-reservoir"]
        self.assertEqual(reservoir["name"], "Highland Park Reservoir")
        self.assertAlmostEqual(area_km2(reservoir["outline"]), 0.073047, delta=0.002)
        self.assertLess(apart_m(reservoir["centroid"], (40.4811, -79.9145)), 30)
        for place in reservoir["outline"]:
            self.assertTrue(inside(place, self.roads["road:reservoir-dr"]), place)

    def test_lake_drive_carries_on_from_stanton_avenue(self):
        self.assert_runs("road:lake-dr", (40.48463, -79.92007), (40.47522, -79.91081), 1886)
        self.assertLess(apart_m(self.roads["road:lake-dr"][-1], self.roads["road:stanton-ave"][-1]), 5)

    def test_the_31st_street_bridge_leads_from_31st_street_to_rialto_street(self):
        bridge = self.roads["road:thirty-first-street-bridge"]
        self.assert_runs("road:thirty-first-street-bridge", (40.46499, -79.9798), (40.46256, -79.97483), 520)
        self.assert_runs("road:thirty-first-st", (40.46256, -79.97483), (40.45922, -79.97069), 512)
        self.assertLess(min(apart_m(self.roads["road:rialto-st"][0], end) for end in (bridge[0], bridge[-1])), 5)

    def test_rialto_street_climbs_from_route_28_to_lowrie_street(self):
        rialto, lowrie = self.roads["road:rialto-st"], self.roads["road:lowrie-st"]
        self.assertAlmostEqual(length_m(rialto), 378, delta=5)
        self.assertLess(distance_to_line_m(rialto[0], self.roads["road:route-28"]), 30)
        # It crosses Lowrie Street at the top of the climb and goes on across the hilltop.
        self.assertLess(distance_to_line_m((40.46573, -79.98125), rialto), 10)
        self.assertLess(distance_to_line_m((40.46573, -79.98125), lowrie), 10)

    def test_the_west_end_bridge_is_the_piece_over_the_ohio(self):
        self.assert_runs("road:west-end-bridge", (40.4442, -80.0282), (40.4495, -80.0252), 640)

    def test_the_tenth_street_bridge_carries_south_tenth_street_to_second_avenue(self):
        bridge, street = self.roads["road:tenth-street-bridge"], self.roads["road:south-tenth-st"]
        self.assert_runs("road:tenth-street-bridge", (40.4313, -79.9888), (40.4345, -79.9898), 360, within=12)
        self.assertLess(min(apart_m(street[0], end) for end in (bridge[0], bridge[-1])), 5)
        self.assertLess(distance_to_line_m(bridge[-1], self.roads["road:second-ave"]), 10)

    def test_the_way_over_panther_hollow_runs_from_panther_hollow_road_past_the_boulevard_to_schenley_drive(self):
        road, boulevard = self.roads["road:wilmot-rd"], self.roads["road:blvd-of-the-allies"]
        self.assert_runs("road:wilmot-rd", (40.435067, -79.945057), (40.438748, -79.946353), 656)
        self.assertLess(min(apart_m(place, end) for place in road for end in (boulevard[0], boulevard[-1])), 5)

    def test_ohio_river_boulevard_runs_from_the_west_end_bridge_to_the_edge_of_the_city(self):
        road, bridge = self.roads["road:ohio-river-blvd"], self.roads["road:west-end-bridge"]
        by_the_bridge, far = sorted((road[0], road[-1]))
        self.assertLess(min(apart_m(by_the_bridge, end) for end in (bridge[0], bridge[-1])), 5)
        last = by_id("neighborhoods.json")["nb:Brighton Heights"]["outline"]
        self.assertLess(distance_to_line_m(far, last), 30)
        self.assertEqual(far[1], min(place[1] for place in road))

    def test_the_commons_close_their_square_on_the_west(self):
        west, commons = self.roads["road:west-commons"], self.roads["road:commons"]
        self.assertAlmostEqual(length_m(west), 387, delta=5)
        gaps = sorted(apart_m(a, b) for a in (west[0], west[-1]) for b in (commons[0], commons[-1]))
        self.assertLess(gaps[1], 5)

    def test_baum_boulevard_and_negley_avenue_reach_the_streets_they_end_on(self):
        baum, north, south = (self.roads["road:" + slug] for slug in ("baum-blvd", "north-negley-ave", "south-negley-ave"))
        self.assertLess(min(distance_to_line_m(end, self.roads["road:south-highland-ave"]) for end in (baum[0], baum[-1])), 20)
        self.assertLess(min(distance_to_line_m(end, self.roads["road:bigelow-blvd"]) for end in (baum[0], baum[-1])), 100)
        self.assertLess(apart_m(north[0], south[0]), 5)
        self.assertLess(distance_to_line_m(north[0], self.roads["road:penn-ave"]), 20)

    def test_bates_street_and_beechwood_boulevard_reach_the_parkway_east(self):
        parkway = self.roads["road:i-376"]
        bates, beechwood = self.roads["road:bates-st"], self.roads["road:beechwood-blvd"]
        self.assertLess(min(distance_to_line_m(end, parkway) for end in (bates[0], bates[-1])), 30)
        closest = min(distance_to_line_m(place, parkway) for place in along(beechwood))
        self.assertLess(closest, 1, "it crosses the parkway")

    def test_the_great_allegheny_passage_runs_south_from_where_the_census_begins_it(self):
        trail = self.roads["road:great-allegheny-passage"]
        self.assertLess(apart_m(trail[0], (40.3188, -79.8412)), 10)
        self.assertEqual(trail[0][0], max(place[0] for place in trail))
        self.assertAlmostEqual(length_m(trail), 14265, delta=300)

    def test_the_grounds_are_present(self):
        landmarks = by_id("landmarks.json")
        for place, km2, centre in (("lm:allegheny-cemetery", 1.232, (40.4727, -79.948)),
                                   ("lm:west-park", 0.128, (40.4534, -80.0108)),
                                   ("lm:east-park", 0.088, (40.4548, -80.0028))):
            self.assertAlmostEqual(area_km2(landmarks[place]["outline"]), km2, delta=0.02 * km2 + 0.003, msg=place)
            self.assertLess(apart_m(landmarks[place]["centroid"], centre), 150, place)

    def test_the_detached_pieces_of_three_neighborhoods_are_present(self):
        more = {hood["id"]: [area_km2(ring) for ring in hood["more"]]
                for hood in load("neighborhoods.json")["items"] if "more" in hood}
        expected = {"nb:Lincoln-Lemington-Belmar": 0.74, "nb:Marshall-Shadeland": 0.60, "nb:Troy Hill": 0.20}
        self.assertEqual(sorted(more), sorted(expected))
        for hood, km2 in expected.items():
            self.assertEqual(len(more[hood]), 1, hood)
            self.assertAlmostEqual(more[hood][0], km2, delta=0.02, msg=hood)

    def test_a_hole_in_a_municipality_is_no_piece_of_it(self):
        # Another borough stands in a hole of Monroeville, of Robinson and of Ross. O'Hara lies in four pieces.
        towns = by_id("municipalities.json")
        self.assertEqual([town for town in towns if "more" in towns[town]], ["mu:O'Hara"])
        self.assertEqual([round(area_km2(ring), 1) for ring in towns["mu:O'Hara"]["more"]], [9.1, 0.3, 0.2])

    def test_every_further_piece_is_a_closed_ring_apart_from_the_outline(self):
        for item in load("neighborhoods.json")["items"] + load("municipalities.json")["items"]:
            for ring in item.get("more", []):
                self.assertEqual(ring[0], ring[-1], item["id"])
                self.assertFalse(any(inside(place, item["outline"]) for place in ring), item["id"])


class Round3Test(unittest.TestCase):
    """What the owner's notes on the second drawing brought into the committed table."""

    def test_bunkerhill_street_starts_east_of_negley_avenue_and_crosses_highland_avenue_by_its_north_end(self):
        roads = {road: item["line"] for road, item in by_id("roads.json").items()}
        street, highland = roads["road:bunkerhill-st"], roads["road:north-highland-ave"]
        self.assertLess(apart_m(street[0], (40.4798, -79.919679)), 5)
        self.assertLess(apart_m(street[-1], (40.477967, -79.913987)), 5)
        self.assertTrue(0.98 * 528 <= length_m(street) <= 1.005 * 528, length_m(street))
        self.assertAlmostEqual(apart_m(street[0], roads["road:north-negley-ave"][-1]), 219, delta=3)
        crossing = min(along(street), key=lambda place: distance_to_line_m(place, highland))
        self.assertLess(distance_to_line_m(crossing, highland), 2)
        self.assertAlmostEqual(apart_m(crossing, highland[-1]), 43, delta=3)


class SideStreetsTest(unittest.TestCase):
    """The committed patterns and pins: what the side streets are laid from."""

    @classmethod
    def setUpClass(cls):
        with open(ROAD_LIST, encoding="utf-8") as f:
            cls.listed = json.load(f)
        with open(AREAS, encoding="utf-8") as f:
            cls.areas = json.load(f)
        cls.patterns = {item["of"]: item for item in load("patterns.json")["items"]}
        cls.pins = load("pins.json")["items"]
        cls.places = {**by_id("neighborhoods.json"), **by_id("municipalities.json"), **by_id("landmarks.json")}

    def test_the_older_rows_are_as_they_were(self):
        for name, (count, digest) in ROWS_BEFORE_THE_SIDE_STREETS.items():
            rows = load(name)["items"][:count]
            self.assertEqual(hashlib.sha256(json.dumps(rows, ensure_ascii=False).encode()).hexdigest(), digest, name)
        for name, digest in HEIGHTS_BEFORE_THE_SIDE_STREETS.items():
            with open(os.path.join(TABLE, name), "rb") as f:
                self.assertEqual(hashlib.sha256(f.read()).hexdigest(), digest, name)

    def test_every_member_of_every_area_has_a_pattern(self):
        members = [member for area in self.areas for member in area["members"]]
        self.assertEqual(sorted(self.patterns), sorted(members))
        self.assertEqual(len(members), 102)
        for of, item in self.patterns.items():
            self.assertEqual(list(item), ["id", "of", "bearing_deg", "share", "km"], of)
            self.assertEqual(item["id"], "pt:" + of.split(":", 1)[1])
            self.assertTrue(0 <= item["bearing_deg"] < 90, of)
            self.assertTrue(0.1 < item["share"] <= 1, of)
            self.assertGreater(item["km"], 1, of)

    def test_the_measured_bearings_are_those_of_the_real_streets(self):
        for of, least, most, least_share, most_share in (("nb:Manchester", 72, 80, 0.9, 1), ("nb:Strip District", 45, 55, 0.8, 1),
                                                         ("nb:Mount Washington", 0, 90, 0, 0.4)):
            item = self.patterns[of]
            self.assertTrue(least <= item["bearing_deg"] <= most, item)
            self.assertTrue(least_share <= item["share"] < most_share, item)

    def test_the_plan_s_streets_in_pieces_are_pins_in_their_place(self):
        listed = {entry["of"][0]: entry["streets"] for entry in self.listed["pins"]}
        for of, n, name in (("nb:Central Lawrenceville", 4, "36th St"), ("nb:Squirrel Hill South", 0, "Shady Ave"),
                            ("nb:East Allegheny", 1, "Suismon St"), ("nb:South Side Flats", 1, "Sidney St")):
            self.assertEqual((listed[of][n]["names"], listed[of][n]["longest"]), ([name], True))

    def test_a_pin_has_a_name_in_full_words_a_kind_and_a_place(self):
        self.assertEqual(len({pin["id"] for pin in self.pins}), len(self.pins))
        abbreviated = {"St", "Ave", "Blvd", "Rd", "Dr", "Ln", "Ct", "Pl", "Ter", "N", "S", "E", "W"}
        for pin in self.pins:
            self.assertEqual(list(pin), ["id", "of", "name", "kind", "line"], pin["id"])
            self.assertTrue(pin["id"].startswith("pin:"), pin["id"])
            self.assertIn(pin["kind"], ("street", "steps", "drive"), pin["id"])
            self.assertIn(pin["of"], self.places, pin["id"])
            self.assertFalse(abbreviated & set(pin["name"].split()), pin["id"])

    def test_a_pin_lies_in_its_area(self):
        # A street along the border counts, and the outlines of the table are simplified to 15 m.
        members = {member: area["members"] for area in self.areas for member in area["members"]}
        for pin in self.pins:
            outlines = [ring for place in members.get(pin["of"], [pin["of"]])
                        for ring in [self.places[place]["outline"], *self.places[place].get("more", [])]]
            for place in along(pin["line"], 20):
                self.assertTrue(any(inside(place, ring) or distance_to_line_m(place, ring) < 45 for ring in outlines),
                                f"{pin['id']} at {place}")

    def test_no_pin_lies_on_a_road_of_the_map_or_on_another_pin(self):
        with open(MAP_ROADS, encoding="utf-8") as f:
            roads = [road for road in json.load(f) if road["kind"] != "trail"]
        streets = [pin for pin in self.pins if pin["kind"] == "street"]
        carried_on = 0
        for n, pin in enumerate(streets):
            # A road drawn by hand along the end of the pin says so in its source, and has the pin's name: Heberton
            # Street's last part, which goes into the park for the owner's round 3 note 2. The game lays the pin up to it.
            # A road that has no row of its own names the pin as its source and lies on the pin's line: Aylesboro Avenue
            # from South Negley to Shady Avenue, round 4. The game lays the pin as the rest of the street.
            own = [road for road in roads if road["name"] == pin["name"]
                   and (f"along the last of {pin['id']}," in road["source"] or road["source"].startswith(pin["id"] + ","))]
            carried_on += len(own)
            drawn = [road["points_real"] for road in roads if road not in own]
            for others, what in ((drawn, "a road of the map"), ([other["line"] for other in streets[:n]], "another pin")):
                # A crossing puts 30 m of a pin on the other line.
                self.assertLess(share_on(pin["line"], others), 0.3, f"{pin['id']} lies on {what}")
        self.assertEqual(carried_on, 2)

    def test_every_listed_street_is_a_pin_in_the_order_of_the_list(self):
        listed = [(entry["of"], street) for entry in self.listed["pins"] for street in entry["streets"]]
        streets = [pin for pin in self.pins if pin["kind"] == "street"]
        self.assertEqual(len(streets), len(listed))
        for pin, (of, street) in zip(streets, listed):
            self.assertIn(pin["of"], of)
            if not isinstance(street, str):
                self.assertGreater(len(street["why"]), 40, street["names"])
                self.assertTrue(len(street["names"]) > 1 or street["longest"], street["names"])
                street = street["names"][0]
            self.assertEqual(pin["name"], extract.shown_name(street))
        self.assertEqual([pin["kind"] for pin in self.pins], sorted((pin["kind"] for pin in self.pins),
                                                                    key=("street", "drive", "steps").index))

    def test_every_area_has_pins_but_not_the_suburbs(self):
        pinned = {pin["of"] for pin in self.pins if pin["kind"] == "street"}
        for area in self.areas:
            self.assertEqual(bool(pinned & set(area["members"])), area["level"] != "suburb", area["id"])
        self.assertEqual(self.listed["suburbs"],
                         [member for area in self.areas if area["level"] == "suburb" for member in area["members"]])

    def test_every_street_left_out_has_a_reason_and_is_no_pin(self):
        for entry in self.listed["pins_left_out"]:
            self.assertGreater(len(entry["why"]), 40, entry["street"])
            self.assertNotIn((entry["of"], extract.shown_name(entry["street"])), [(pin["of"], pin["name"]) for pin in self.pins])

    def test_the_drives_are_schenley_park_s(self):
        drives = [pin for pin in self.pins if pin["kind"] == "drive"]
        self.assertEqual({pin["of"] for pin in drives}, {"lm:schenley-park"})
        self.assertEqual([pin["name"] for pin in drives], ["Overlook Drive", "Panther Hollow Road", "East Circuit Road",
                                                           "West Circuit Road", "Schenley Drive", "Greenfield Road"])

    def test_the_steps_are_60_m_or_longer_and_in_the_city(self):
        steps = [pin for pin in self.pins if pin["kind"] == "steps"]
        self.assertEqual(len(steps), 24)
        for pin in steps:
            self.assertTrue(pin["of"].startswith("nb:"), pin["id"])
            self.assertGreaterEqual(length_m(pin["line"]), 59, pin["id"])


class Round4PlacesTest(unittest.TestCase):
    """What the landmarks of round 4 are placed by, in the committed table."""

    @classmethod
    def setUpClass(cls):
        with open(ROAD_LIST, encoding="utf-8") as f:
            cls.listed = json.load(f)
        with open(LANDMARKS, encoding="utf-8") as f:
            cls.sources = [landmark["source"] for landmark in json.load(f)]
        with open(GROUNDS, encoding="utf-8") as f:
            cls.sources += [ground["source"] for ground in json.load(f)]
        cls.places = load("places.json")["items"]

    def test_the_table_holds_the_places_that_the_map_uses_and_no_other(self):
        self.assertEqual([place["id"] for place in self.places], ["wd:" + entry["wd"] for entry in self.listed["places"]])
        for place in self.places:
            self.assertTrue(any(re.search(re.escape(place["id"]) + r"\b", source) for source in self.sources), place["id"])

    def test_a_place_has_no_name(self):
        for place in self.places:
            self.assertEqual(list(place), ["id", "at"], place["id"])

    def test_each_place_lies_in_the_neighborhood_listed_for_it(self):
        outlines = {**by_id("neighborhoods.json"), **by_id("municipalities.json")}
        for entry, place in zip(self.listed["places"], self.places):
            self.assertTrue(inside(place["at"], outlines[entry["in"]]["outline"]), entry["wd"])
            self.assertGreater(len(entry["for"]), 5, entry["wd"])
            self.assertEqual("at" in entry, len(entry.get("why", "")) > 40, entry["wd"])

    def test_the_parks_and_cemeteries_have_their_outlines(self):
        rows = by_id("landmarks.json")
        for ground, area in (("grandview-park", 0.143), ("mckinley-park", 0.616), ("sheraden-park", 0.298),
                             ("uniondale-cemetery", 0.421), ("highwood-cemetery", 0.349), ("saint-peters-cemetery", 0.0265),
                             ("saint-peter-cemetery", 0.128), ("south-side-cemetery", 0.253)):
            self.assertAlmostEqual(area_km2(rows["lm:" + ground]["outline"]), area, delta=0.05 * area, msg=ground)

    def test_canton_avenue_is_a_pin_of_beechview(self):
        pin, = [pin for pin in load("pins.json")["items"] if pin["id"] == "pin:beechview-canton-avenue"]
        self.assertEqual((pin["of"], pin["name"], pin["kind"]), ("nb:Beechview", "Canton Avenue", "street"))
        self.assertAlmostEqual(length_m(pin["line"]), 223, delta=4)


class HighlandParkTest(unittest.TestCase):
    """What Highland Park is laid out by, in the committed table."""

    @classmethod
    def setUpClass(cls):
        with open(ROAD_LIST, encoding="utf-8") as f:
            cls.listed = json.load(f)
        with open(LANDMARKS, encoding="utf-8") as f:
            cls.sources = [landmark["source"] for landmark in json.load(f)]
        with open(GROUNDS, encoding="utf-8") as f:
            cls.sources += [ground["source"] for ground in json.load(f)]
        cls.table = load("outlines.json")
        cls.rows = cls.table["items"]

    def test_the_table_holds_the_outlines_that_the_map_uses_and_no_other(self):
        self.assertEqual([row["id"] for row in self.rows],
                         ["water:" + entry["slug"] for entry in self.listed["lakes"]] + ["city:" + entry["slug"] for entry in self.listed["city"]])
        for row in self.rows:
            self.assertTrue(any(re.search(re.escape(row["id"]) + r"\b", source) for source in self.sources), row["id"])

    def test_each_row_is_a_plain_word_a_place_and_an_outline_inside_highland_park(self):
        park = by_id("landmarks.json")["lm:highland-park"]["outline"]
        words = {"Lake Carnegie", "tennis court", "volleyball court", "swimming pool", "children's pool", "pool building", "shelter"}
        for row in self.rows:
            self.assertEqual(list(row), ["id", "name", "centroid", "outline"], row["id"])
            self.assertIn(row["name"], words, row["id"])
            self.assertEqual(row["outline"][0], row["outline"][-1], row["id"])
            self.assertTrue(inside(row["centroid"], row["outline"]), row["id"])
            self.assertTrue(inside(row["centroid"], park), row["id"])
        self.assertEqual({row["name"] for row in self.rows}, words)

    def test_the_lake_and_the_courts_and_pools_are_as_large_as_they_are(self):
        rows = {row["id"]: row for row in self.rows}
        lake = rows["water:carnegie-lake"]["outline"]
        self.assertAlmostEqual(area_km2(lake) * 1e6, 6000, delta=1500)
        self.assertAlmostEqual(max(p[0] for p in lake) - min(p[0] for p in lake), 196 / LAT_M, delta=5 / LAT_M)
        self.assertEqual(sum(row["name"] == "tennis court" for row in self.rows), 9)
        self.assertEqual(sum(row["name"] == "volleyball court" for row in self.rows), 4)
        for row in self.rows:
            if row["name"] == "tennis court":
                self.assertAlmostEqual(area_km2(row["outline"]) * 1e6, 17.5 * 36.5, delta=100, msg=row["id"])
        self.assertAlmostEqual(area_km2(rows["city:highland-park-pool"]["outline"]) * 1e6, 48 * 25, delta=120)

    def test_the_file_names_those_it_is_from_and_says_it_was_changed(self):
        for word in ("Census", "City of Pittsburgh", "Western Pennsylvania Regional Data Center", "Creative Commons Attribution", "changed"):
            self.assertIn(word, self.table["source"])

    @unittest.skipUnless(os.path.isdir(DOWNLOADS), f"the downloads are not at {DOWNLOADS}")
    def test_no_modern_person_s_name_is_in_what_the_park_is_laid_out_by(self):
        with open(os.path.join(DOWNLOADS, "city_facilities", "city_facilities.geojson"), encoding="utf-8") as f:
            city = [feature["properties"] for feature in json.load(f)["features"]]
        # The city's own names of the buildings of the park, some of which are a person's or a sponsor's: none of them is in the table.
        names = {str(row["name"]) for row in city if "Highland Park" in str(row["name"])}
        self.assertGreater(len(names), 5)
        text = json.dumps(self.table)
        for name in names:
            self.assertNotIn(name, text)

    def test_the_statues_the_park_s_own_row_and_dormont_s_park_are_places(self):
        places = {entry["wd"]: entry for entry in self.listed["places"]}
        self.assertEqual([(places[wd]["kind"], places[wd]["in"]) for wd in ("Q5905558", "Q57382574", "Q49483841")],
                         [("statue", "nb:Highland Park"), ("urban park", "nb:Highland Park"), ("park", "mu:Dormont")])


class CemeteryLanesTest(unittest.TestCase):
    """The lanes of Allegheny Cemetery in the committed table."""

    @classmethod
    def setUpClass(cls):
        cls.lanes = {item["id"]: item["line"] for item in load("lanes.json")["items"]}
        cls.outline = by_id("landmarks.json")["lm:allegheny-cemetery"]["outline"]
        cls.roads = {road: item["line"] for road, item in by_id("roads.json").items()}

    def test_one_lane_leads_from_butler_street_to_penn_avenue(self):
        through = self.lanes["lane:cemetery-through"]
        self.assertLess(distance_to_line_m(through[0], self.roads["road:butler-st"]), 15)
        self.assertLess(distance_to_line_m(through[-1], self.roads["road:penn-ave"]), 15)

    def test_the_other_lanes_make_loops_that_begin_and_end_on_another_lane(self):
        self.assertTrue(4 <= len(self.lanes) <= 6, len(self.lanes))
        for lane, places in self.lanes.items():
            if lane == "lane:cemetery-through":
                continue
            others = [other for name, other in self.lanes.items() if name != lane]
            for end in (places[0], places[-1]):
                self.assertTrue(any(end in other for other in others), f"{lane} ends on no other lane at {end}")

    def test_the_lanes_reach_the_north_and_the_east_of_the_grounds(self):
        places = [place for lane in self.lanes.values() for place in lane]
        self.assertGreater(max(place[0] for place in places), 40.476)
        self.assertGreater(max(place[1] for place in places), -79.942)

    def test_the_lanes_stay_inside_the_outline_but_for_the_last_20_m_at_a_gate(self):
        gates = [self.lanes["lane:cemetery-through"][0], self.lanes["lane:cemetery-through"][-1]]
        for lane, line_of_it in self.lanes.items():
            for place in along(line_of_it):
                if min(apart_m(place, gate) for gate in gates) > 20:
                    self.assertTrue(inside(place, self.outline), f"{lane} at {place}")

    def test_no_lane_crosses_another_or_itself_or_runs_along_it(self):
        def side(a, b, p):
            return (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0])

        pieces = [(lane, n, tuple(a), tuple(b)) for lane, places in self.lanes.items()
                  for n, (a, b) in enumerate(zip(places, places[1:]))]
        for i, (lane, n, a, b) in enumerate(pieces):
            for other, m, c, d in pieces[i + 1:]:
                self.assertNotEqual({a, b}, {c, d}, f"{lane} and {other} share a stretch")
                if not {a, b} & {c, d}:
                    self.assertFalse(side(a, b, c) * side(a, b, d) < 0 and side(c, d, a) * side(c, d, b) < 0,
                                     f"{lane} and {other} cross near {a}")
        for lane, places in self.lanes.items():
            self.assertEqual(len({tuple(place) for place in places}), len(places), lane)


class TableTest(unittest.TestCase):
    """The committed table, checked against itself and against road_list.json."""

    @classmethod
    def setUpClass(cls):
        with open(ROAD_LIST, encoding="utf-8") as f:
            cls.listed = json.load(f)
        cls.roads = by_id("roads.json")

    def test_every_listed_road_is_in_the_table_once(self):
        self.assertEqual(sorted(self.roads), sorted("road:" + entry["slug"] for entry in self.listed["roads"]))
        for road in self.roads.values():
            self.assertGreaterEqual(length_m(road["line"]), 300, road["id"])

    def test_only_the_roads_listed_as_closed_close_on_themselves(self):
        closed = ["road:" + entry["slug"] for entry in self.listed["roads"] if entry.get("closed")]
        self.assertEqual(closed, ["road:reservoir-dr"])
        self.assertEqual([road["id"] for road in self.roads.values() if road["line"][0] == road["line"][-1]], closed)

    def test_a_divided_road_comes_out_as_one_carriageway(self):
        self.assertTrue(any(entry["kind"] == "parkway" for entry in self.listed["roads"]))
        for entry in self.listed["roads"]:
            if not entry.get("closed"):  # a loop comes back to where it began, and is no carriageway
                self.assertFalse(doubles_back(self.roads["road:" + entry["slug"]]["line"]), entry["slug"])

    def test_no_road_ends_in_a_hook_but_the_one_listed_as_hooked(self):
        self.assertEqual([entry["slug"] for entry in self.listed["roads"] if entry.get("hooked")], ["wilmot-rd"])
        for entry in self.listed["roads"]:
            if not entry.get("closed"):
                self.assertEqual(ends_in_a_hook(self.roads["road:" + entry["slug"]]["line"]), entry.get("hooked", False),
                                 entry["slug"])

    def test_every_road_runs_through_the_places_listed_for_it(self):
        outlines = {**by_id("neighborhoods.json"), **by_id("municipalities.json")}
        for entry in self.listed["roads"]:
            road = self.roads["road:" + entry["slug"]]["line"]
            places = []  # every 25 m along the line
            for (lat1, lon1), (lat2, lon2) in zip(road, road[1:]):
                steps = max(1, math.ceil(length_m([(lat1, lon1), (lat2, lon2)]) / 25))
                places += [(lat1 + (lat2 - lat1) * n / steps, lon1 + (lon2 - lon1) * n / steps) for n in range(steps)]
            places.append(tuple(road[-1]))
            if "brings_no_places" in entry:
                # What it runs through is not in the table, but for the places listed, which another road brings:
                # Springdale township and Harmar, for the streets by Route 28 of the owner's round 3 note 3.
                self.assertGreater(len(entry["brings_no_places"]), 40, entry["slug"])
                for name, place in outlines.items():
                    runs_through = any(inside(spot, place["outline"]) for spot in places)
                    self.assertEqual(runs_through, name in entry["through"], f"{entry['slug']}, {name}")
                continue
            self.assertTrue(entry["through"], entry["slug"])
            reached = []
            for name in entry["through"]:
                inside_it = [n for n, place in enumerate(places) if inside(place, outlines[name]["outline"])]
                self.assertTrue(inside_it, f"{entry['slug']} does not run through {name}")
                reached.append(inside_it[0])
            # In the order listed, whichever way the line happens to point.
            self.assertIn(reached, (sorted(reached), sorted(reached, reverse=True)), entry["slug"])

    def test_every_fork_and_every_line_left_out_has_a_reason(self):
        for entry in self.listed["roads"]:
            for settled in entry.get("forks", []) + entry.get("left_out", []) + [entry[key] for key in ("stretch",) if key in entry]:
                self.assertGreater(len(settled["why"]), 40, entry["slug"])
            if "closed" in entry:
                self.assertGreater(len(entry["why_closed"]), 40, entry["slug"])
            if "hooked" in entry:
                self.assertGreater(len(entry["why_hooked"]), 40, entry["slug"])

    def test_bigelow_boulevard_reaches_oakland_and_forbes_avenue(self):
        bigelow, forbes = self.roads["road:bigelow-blvd"]["line"], self.roads["road:forbes-ave"]["line"]
        oakland = by_id("neighborhoods.json")["nb:North Oakland"]["outline"]
        self.assertTrue(any(inside(place, oakland) for place in bigelow))
        self.assertLess(min(distance_to_line_m(end, forbes) for end in (bigelow[0], bigelow[-1])), 30)

    def test_every_box_is_the_box_of_the_outlines_it_names(self):
        outlines = {**by_id("neighborhoods.json"), **by_id("municipalities.json")}
        for entry in self.listed["roads"]:
            points = [p for name in entry["box_from"] for p in outlines[name]["outline"]]
            real = [min(p[0] for p in points), min(p[1] for p in points),
                    max(p[0] for p in points), max(p[1] for p in points)]
            for listed, measured in zip(entry["box"], real):
                self.assertAlmostEqual(listed, measured, delta=0.0004, msg=entry["slug"])

    def test_the_three_rivers_are_present(self):
        rivers = by_id("water.json")
        self.assertEqual(sorted(rivers), ["river:allegheny", "river:monongahela", "river:ohio"])
        for river in rivers.values():
            self.assertGreater(length_m(river["polygons"][0]), 1000, river["id"])

    def test_neighborhoods_are_complete(self):
        hoods = by_id("neighborhoods.json")
        self.assertTrue(85 <= len(hoods) <= 95, len(hoods))
        for hood in hoods.values():
            centroid, outline = hood["centroid"], hood["outline"]
            self.assertTrue(inside(centroid, outline) or distance_to_line_m(centroid, outline) < 200, hood["id"])
            self.assertTrue(hood["touches"], hood["id"])
            for other in hood["touches"]:
                self.assertIn(hood["id"], hoods[other]["touches"], f"{hood['id']} and {other}")

    def test_the_suburbs_of_the_design_have_outlines(self):
        towns = by_id("municipalities.json")
        for name in ("Dormont", "Mount Lebanon", "Green Tree", "Robinson", "Findlay", "Monroeville", "Homestead",
                     "West Mifflin", "Ross", "Millvale", "Sharpsburg", "Aspinwall"):
            self.assertIn("mu:" + name, towns)
        for town in towns.values():
            for other in town["touches"]:
                self.assertIn(town["id"], towns[other]["touches"], f"{town['id']} and {other}")

    def test_the_named_crossings_are_present(self):
        points = load("points.json")["items"]
        kinds = {(point["kind"], point["name"]) for point in points}
        self.assertIn(("bridge", "Fort Pitt Bridge"), kinds)
        self.assertIn(("tunnel", "Fort Pitt Tunnel"), kinds)
        for name in ("West End Bridge", "31st Street Bridge", "South Tenth Street Bridge", "Panther Hollow Bridge"):
            self.assertIn(("bridge", name), kinds)
        # The two bridges that carry the Great Allegheny Passage on from the Monongahela's south bank.
        for name in ("McKeesport Connecting Railroad Bridge", "Fifteenth Avenue Bridge"):
            self.assertIn(("bridge", name), kinds)
        self.assertEqual(sum(1 for point in points if point["kind"] == "incline"), 2)
        self.assertEqual(len({point["id"] for point in points}), len(points))

    def test_the_bridges_that_go_by_their_street_or_an_older_name_have_it(self):
        names = {"wd:Q7351643": "Sixth Street Bridge", "wd:Q4761451": "Seventh Street Bridge",
                 "wd:Q7279183": "Ninth Street Bridge", "wd:Q4552241": "16th Street Bridge",
                 "wd:Q7450061": "62nd Street Bridge", "wd:Q5890508": "Homestead High Level Bridge"}
        self.assertEqual({"wd:" + entry["wd"]: entry["name"] for entry in self.listed["crossings"] if "goes_by" in entry}, names)
        points = by_id("points.json")
        self.assertEqual({id: points[id]["name"] for id in names}, names)

    def test_every_crossing_is_on_the_road_listed_for_it(self):
        points = by_id("points.json")
        for crossing in self.listed["crossings"]:
            point = points["wd:" + crossing["wd"]]
            self.assertEqual(point["name"], crossing["name"])
            if crossing["road"]:
                away = distance_to_line_m(point["at"], self.roads["road:" + crossing["road"]]["line"])
                self.assertLess(away, extract.CROSSING_ON_ROAD_M, crossing["name"])

    def test_every_bridge_is_over_water_from_bank_to_bank(self):
        # A dam's pool is filed apart from its river, and three rivers meet at the Point: a
        # bridge must still see one unbroken stretch of water, with its Wikidata point over
        # the middle of it. A bridge over a ravine says so in the list ("over": "valley"), and so
        # does one that crosses an island and the channel behind it ("over": "island").
        rivers = load("water.json")["items"]
        points = by_id("points.json")

        def wet(place) -> bool:
            return (any(inside(place, ring) for river in rivers for ring in river["polygons"])
                    and not any(inside(place, ring) for river in rivers for ring in river["islands"]))

        for crossing in self.listed["crossings"]:
            point = points["wd:" + crossing["wd"]]
            if point["kind"] != "bridge":
                continue
            if crossing["road"] is None:
                # A bridge that no road of the table goes over: its own point is over the water, or the list
                # says that it crosses a river the table does not hold ("over": "another river").
                self.assertEqual(wet(point["at"]), crossing.get("over") != "another river", point["name"])
                continue
            (centre,), road = metres([point["at"]]), self.roads["road:" + crossing["road"]]["line"]
            near = []  # (metres from the bridge's point, whether over water), every 2 m along the road
            for (lat1, lon1), (lat2, lon2) in zip(road, road[1:]):
                steps = max(1, math.ceil(length_m([(lat1, lon1), (lat2, lon2)]) / 2))
                for n in range(steps):
                    place = (lat1 + (lat2 - lat1) * n / steps, lon1 + (lon2 - lon1) * n / steps)
                    (flat,) = metres([place])
                    if math.dist(flat, centre) < 400:
                        near.append((flat, wet(place)))
            over = [i for i, (_, is_wet) in enumerate(near) if is_wet]
            if crossing.get("over") == "valley":
                # Listed as a bridge over a ravine: its road is dry all the way past it.
                self.assertTrue(near, point["name"])
                self.assertFalse(over, point["name"])
                continue
            self.assertTrue(over, point["name"])
            if crossing.get("over") == "island":
                # Two stretches of water and no more; its point is over the middle of the wider one.
                breaks = [n for n, (i, j) in enumerate(zip(over, over[1:]), 1) if j != i + 1]
                self.assertEqual(len(breaks), 1, point["name"])
                over = max(over[:breaks[0]], over[breaks[0]:], key=len)
            self.assertEqual(len(over), over[-1] - over[0] + 1, f"{point['name']}: land in mid-river")
            middle = near[(over[0] + over[-1]) // 2][0]
            self.assertLess(math.dist(middle, centre), 60, point["name"])

    def test_the_airport_and_the_large_parks_are_present(self):
        landmarks = by_id("landmarks.json")
        names = [listed if isinstance(listed, str) else listed["name"] for listed in self.listed["landmarks"]]
        self.assertEqual([landmark["name"] for landmark in landmarks.values()], names + self.listed["basins"] + [ground["name"] for ground in self.listed["grounds"]])
        for landmark in landmarks.values():
            # East Park bends round two sides of a square, and McKinley Park is bent as well, so that the middle of each lies outside it.
            self.assertEqual(inside(landmark["centroid"], landmark["outline"]), landmark["id"] not in ("lm:east-park", "lm:mckinley-park"), landmark["id"])

    def test_the_height_grid_covers_everything_and_2_km_more(self):
        box = load("heights.json")
        lat_margin = 2000 / LAT_M
        lon_margin = 2000 / (LAT_M * math.cos(math.radians(box["north"])))
        places = []
        for name, key in (("neighborhoods.json", "outline"), ("municipalities.json", "outline"),
                          ("landmarks.json", "outline"), ("roads.json", "line")):
            places += [p for item in load(name)["items"] for p in item[key]]
            places += [p for item in load(name)["items"] for ring in item.get("more", []) for p in ring]
        places += [p for river in load("water.json")["items"] for ring in river["polygons"] for p in ring]
        places += [item["at"] for item in load("points.json")["items"]]
        self.assertLessEqual(box["south"], min(p[0] for p in places) - lat_margin)
        self.assertGreaterEqual(box["north"], max(p[0] for p in places) + lat_margin)
        self.assertLessEqual(box["west"], min(p[1] for p in places) - lon_margin)
        self.assertGreaterEqual(box["east"], max(p[1] for p in places) + lon_margin)
        self.assertEqual(os.path.getsize(os.path.join(TABLE, "heights.bin")), 2 * box["cols"] * box["rows"])

    def test_the_point_lies_far_below_mount_washington(self):
        box = load("heights.json")
        with open(os.path.join(TABLE, "heights.bin"), "rb") as f:
            heights = struct.unpack(f"<{box['cols'] * box['rows']}h", f.read())

        def height(lat, lon):
            row = round((box["north"] - lat) * 3600 / box["step_arcsec"])
            col = round((lon - box["west"]) * 3600 / box["step_arcsec"])
            return heights[row * box["cols"] + col]

        # The Fort Pitt Bridge stands over the water beside the Point.
        lat, lon = by_id("points.json")["wd:Q5471837"]["at"]
        self.assertGreater(height(lat - 1000 / LAT_M, lon) - height(lat, lon), 100)

    def test_the_table_is_under_4_mb(self):
        total = sum(os.path.getsize(os.path.join(TABLE, name)) for name in os.listdir(TABLE))
        self.assertLess(total, 4_000_000)


@unittest.skipUnless(os.path.isdir(DOWNLOADS), f"the downloads are not at {DOWNLOADS}")
class DownloadsTest(unittest.TestCase):
    """The table against the files it was made from."""

    @classmethod
    def setUpClass(cls):
        with open(ROAD_LIST, encoding="utf-8") as f:
            cls.listed = json.load(f)
        cls.pieces = extract.road_pieces(DOWNLOADS)

    def test_every_listed_road_is_one_joined_line(self):
        table = by_id("roads.json")
        for entry in self.listed["roads"]:
            chosen, _, _ = extract.select_listed(self.pieces, entry)
            self.assertGreaterEqual(length_m([(lat, lon) for lon, lat in chosen]), 300, entry["slug"])
            # The committed line is this one, simplified: the table and the list are in step.
            stored = table["road:" + entry["slug"]]["line"]
            self.assertEqual(stored[0], [round(chosen[0][1], 6), round(chosen[0][0], 6)], entry["slug"])
            self.assertEqual(stored[-1], [round(chosen[-1][1], 6), round(chosen[-1][0], 6)], entry["slug"])

    def test_round_2_s_roads_and_the_way_over_panther_hollow_are_as_long_as_the_census_has_them(self):
        lengths = {"lake-dr": 1886, "reservoir-dr": 1798, "thirty-first-street-bridge": 520, "thirty-first-st": 512,
                   "rialto-st": 378, "west-commons": 387, "wilmot-rd": 656}
        listed = {entry["slug"]: entry for entry in self.listed["roads"]}
        for slug, length in lengths.items():
            line, _, _ = extract.select_listed(self.pieces, listed[slug])
            self.assertAlmostEqual(extract._length_m(line), length, delta=1, msg=slug)

    def test_every_listed_lane_is_in_the_table_and_found_again(self):
        table = by_id("lanes.json")
        self.assertEqual(list(table), ["lane:" + entry["slug"] for entry in self.listed["lanes"]])
        _, outlines = extract.landmarks(DOWNLOADS, self.listed["landmarks"])
        again = extract.lanes(extract.unnamed_streets(DOWNLOADS), outlines, self.listed["lanes"])
        self.assertEqual(again, list(table.values()))

    def test_the_patterns_and_pins_come_out_again_to_the_byte(self):
        rows = extract._census(DOWNLOADS, "tiger_roads", "tl_2026_42003_roads")
        city = {"nb:" + name: rings for name, rings in extract.neighborhood_rings(DOWNLOADS).items()}
        towns = {"mu:" + name: rings for name, _, rings in extract.municipality_rings(DOWNLOADS)}
        _, outlines = extract.landmarks(DOWNLOADS, self.listed["landmarks"])
        patterns = extract.patterns(rows, {**city, **{town: towns[town] for town in self.listed["suburbs"]}})
        pins = extract.pins(rows, city, self.listed["pins"], "street")
        pins += extract.pins(rows, {ground: [ring] for ground, ring in outlines.items()}, self.listed["drives"], "drive")
        pins += extract.steps(rows, city)
        with tempfile.TemporaryDirectory() as out:
            for name, items in (("patterns.json", patterns), ("pins.json", pins)):
                self.assertEqual(items, load(name)["items"], name)
                extract._write(out, name, items, extract.SOURCES["census"])
                with open(os.path.join(out, name), "rb") as again, open(os.path.join(TABLE, name), "rb") as committed:
                    self.assertEqual(again.read(), committed.read(), name)

    def test_the_outlines_come_out_again_to_the_byte(self):
        items = extract.lakes(DOWNLOADS, self.listed["lakes"]) + extract.city_things(DOWNLOADS, self.listed["city"])
        with tempfile.TemporaryDirectory() as out:
            extract._write(out, "outlines.json", items, extract.SOURCES["outlines"])
            with open(os.path.join(out, "outlines.json"), "rb") as again, open(os.path.join(TABLE, "outlines.json"), "rb") as committed:
                self.assertEqual(again.read(), committed.read())

    def test_a_lake_that_is_not_in_the_water_file_once_fails(self):
        with self.assertRaisesRegex(ValueError, "expected one lake called 'No Such Lk'"):
            extract.lakes(DOWNLOADS, [{"name": "No Such Lk", "slug": "no-such-lake", "shown": "No Such Lake", "for": "a test"}])

    def test_a_name_that_matches_two_separate_roads_fails_with_both(self):
        everywhere = [p for pieces in self.pieces.values() for piece in pieces for p in piece]
        county = [min(p[1] for p in everywhere), min(p[0] for p in everywhere),
                  max(p[1] for p in everywhere), max(p[0] for p in everywhere)]
        with self.assertRaises(ValueError) as caught:
            extract.select_road(self.pieces, ["Penn Ave"], county)
        self.assertGreater(str(caught.exception).count(" m from "), 1)

    def test_heights_match_the_tiles(self):
        box = load("heights.json")
        tiles = hgt.Tiles([os.path.join(DOWNLOADS, f"hgt_{name.lower()}", f"{name}.hgt")
                           for name in ("N40W080", "N40W081")])
        with open(os.path.join(TABLE, "heights.bin"), "rb") as f:
            heights = struct.unpack(f"<{box['cols'] * box['rows']}h", f.read())
        step = box["step_arcsec"] / 3600
        last_row, last_col = box["rows"] - 1, box["cols"] - 1
        for part_down, part_across in ((0, 0), (0, 1), (1, 0), (1, 1), (0.5, 0.5), (0.25, 0.75), (0.75, 0.25),
                                       (0.1, 0.4), (0.6, 0.9), (0.9, 0.6)):
            row, col = round(part_down * last_row), round(part_across * last_col)
            real = tiles.height(box["north"] - row * step, box["west"] + col * step)
            self.assertLess(abs(heights[row * box["cols"] + col] - real), 3, (row, col))


if __name__ == "__main__":
    unittest.main()
