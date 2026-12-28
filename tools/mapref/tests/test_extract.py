"""The road selector on made-up roads, then the real downloads and the committed table."""
import json
import math
import os
import struct
import unittest

import extract
import hgt

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(HERE)))
DOWNLOADS = os.path.join(ROOT, "downloads", "mapref")
TABLE = os.path.join(ROOT, "game", "data", "map", "reference")
ROAD_LIST = os.path.join(os.path.dirname(HERE), "road_list.json")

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

    def test_a_divided_road_comes_out_as_one_carriageway(self):
        self.assertTrue(any(entry["kind"] == "parkway" for entry in self.listed["roads"]))
        for road in self.roads.values():
            self.assertFalse(doubles_back(road["line"]), road["id"])

    def test_no_road_ends_in_a_hook(self):
        for road in self.roads.values():
            self.assertFalse(ends_in_a_hook(road["line"]), road["id"])

    def test_every_road_runs_through_the_places_listed_for_it(self):
        outlines = {**by_id("neighborhoods.json"), **by_id("municipalities.json")}
        for entry in self.listed["roads"]:
            road = self.roads["road:" + entry["slug"]]["line"]
            places = []  # every 25 m along the line
            for (lat1, lon1), (lat2, lon2) in zip(road, road[1:]):
                steps = max(1, math.ceil(length_m([(lat1, lon1), (lat2, lon2)]) / 25))
                places += [(lat1 + (lat2 - lat1) * n / steps, lon1 + (lon2 - lon1) * n / steps) for n in range(steps)]
            places.append(tuple(road[-1]))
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
        self.assertEqual(sum(1 for point in points if point["kind"] == "incline"), 2)
        self.assertEqual(len({point["id"] for point in points}), len(points))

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
        # the middle of it. A bridge over a ravine says so in the list ("over": "valley").
        rivers = load("water.json")["items"]
        points = by_id("points.json")

        def wet(place) -> bool:
            return (any(inside(place, ring) for river in rivers for ring in river["polygons"])
                    and not any(inside(place, ring) for river in rivers for ring in river["islands"]))

        for crossing in self.listed["crossings"]:
            point = points["wd:" + crossing["wd"]]
            if point["kind"] != "bridge":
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
            self.assertEqual(len(over), over[-1] - over[0] + 1, f"{point['name']}: land in mid-river")
            middle = near[(over[0] + over[-1]) // 2][0]
            self.assertLess(math.dist(middle, centre), 60, point["name"])

    def test_the_airport_and_the_large_parks_are_present(self):
        landmarks = by_id("landmarks.json")
        for name in self.listed["landmarks"]:
            self.assertIn(name, [landmark["name"] for landmark in landmarks.values()])
        for landmark in landmarks.values():
            self.assertTrue(inside(landmark["centroid"], landmark["outline"]), landmark["id"])

    def test_the_height_grid_covers_everything_and_2_km_more(self):
        box = load("heights.json")
        lat_margin = 2000 / LAT_M
        lon_margin = 2000 / (LAT_M * math.cos(math.radians(box["north"])))
        places = []
        for name, key in (("neighborhoods.json", "outline"), ("municipalities.json", "outline"),
                          ("landmarks.json", "outline"), ("roads.json", "line")):
            places += [p for item in load(name)["items"] for p in item[key]]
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
