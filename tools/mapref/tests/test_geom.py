import itertools
import math
import unittest

import geom

LAT, LON = 40.44, -80.0
# Worked out here rather than through geom, so a wrong conversion there shows.
LAT_M = 2 * math.pi * 6371008.8 / 360
LON_M = LAT_M * math.cos(math.radians(LAT))


def at(x, y):
    """The (lon, lat) of a point x metres east and y metres north of a fixed spot."""
    return (LON + x / LON_M, LAT + y / LAT_M)


def line(*metres):
    return [at(x, y) for x, y in metres]


def square(x, y, side=100):
    return line((x, y), (x, y + side), (x + side, y + side), (x + side, y), (x, y))


class SimplifyTest(unittest.TestCase):
    def test_simplify_keeps_ends_and_a_corner(self):
        points = line((0, 0), (50, 3), (100, 0), (100, 50), (97, 70), (100, 100))
        self.assertEqual(geom.simplify(points, 5), [points[0], points[2], points[5]])

    def test_tolerance_is_metres_in_both_directions(self):
        for points in (line((0, 0), (50, 10), (100, 0)), line((0, 0), (10, 50), (0, 100))):
            self.assertEqual(len(geom.simplify(points, 9.9)), 3)
            self.assertEqual(len(geom.simplify(points, 10.1)), 2)

    def test_simplify_keeps_a_closed_ring_a_ring(self):
        ring = line((0, 0), (0, 50), (0, 100), (100, 100), (100, 0), (50, 1), (0, 0))
        self.assertEqual(geom.simplify(ring, 5), [ring[0], ring[2], ring[3], ring[4], ring[6]])

    def test_simplify_takes_a_long_winding_line(self):
        points = line(*[(x, 20 * (x % 2)) for x in range(3000)])
        self.assertEqual(len(geom.simplify(points, 1)), 3000)


class JoinPiecesTest(unittest.TestCase):
    def test_join_pieces_orders_and_reverses_segments(self):
        whole = line((0, 0), (100, 0), (200, 10), (300, 0), (400, 0))
        pieces = [whole[1:3], [whole[4], whole[3]], whole[0:2], [whole[3], whole[2]]]
        self.assertEqual(geom.join_pieces(pieces, 1), [whole])

    def test_a_gap_is_bridged_only_within_the_allowance(self):
        first, second = line((0, 0), (100, 0)), line((120, 0), (300, 0))
        self.assertEqual(geom.join_pieces([first, second], 30), [first + second])
        self.assertEqual(geom.join_pieces([first, second], 10), [second, first])  # longest first

    def test_the_nearest_end_wins(self):
        first, near, far = line((0, 0), (100, 0)), line((102, 0), (150, 0)), line((100, 20), (300, 20))
        self.assertEqual(geom.join_pieces([first, far, near], 25), [far, first + near])

    def test_a_fork_goes_straight_on_instead_of_doubling_back(self):
        left, right = line((100, 0), (200, 12), (300, 12)), line((100, 0), (200, -12), (290, -12))
        stem = line((0, 0), (100, 0))
        chains = geom.join_pieces([left, right, stem], 5)
        self.assertEqual(sorted(len(chain) for chain in chains), [3, 4])
        self.assertIn(stem[0], (chains[0][0], chains[0][-1]))

    def test_two_carriageways_do_not_join_at_their_ends(self):
        east, west = line((0, 0), (500, 5), (1000, 0)), line((1000, 20), (500, 25), (0, 20))
        self.assertEqual(len(geom.join_pieces([east, west], 30)), 2)

    def test_a_tiny_hook_at_an_end_does_not_decide_a_join(self):
        # The road runs on, but its last 0.2 m were drawn turning back.
        first = line((0, 0), (500, 0), (499.8, 0.02))
        second = [first[-1], at(1000, 0)]
        self.assertEqual(len(geom.join_pieces([first, second], 30)), 1)

    def test_a_tiny_hook_does_not_lead_across_to_the_other_carriageway(self):
        east = line((0, 0), (1000, 0), (1000, 0.2))
        west = line((1000, 20), (0, 20))
        self.assertEqual(len(geom.join_pieces([east, west], 30)), 2)

    def test_a_road_runs_on_through_a_divided_stretch(self):
        before, after = line((-500, 0), (0, 0)), line((300, 0), (900, 0))
        # Each way leaves its first node straighter than the other, so the two ends of the
        # stretch disagree about which one carries the road on.
        out, back = line((0, 0), (200, 10), (300, 0)), line((300, 0), (100, -10), (0, 0))
        for pieces in itertools.permutations([before, out, back, after]):
            through, left_over = geom.join_pieces(pieces, 30)
            self.assertEqual({through[0], through[-1]}, {before[0], after[-1]})
            self.assertEqual((len(through), len(left_over)), (5, 3))

    def test_pieces_that_close_a_loop_come_back_closed(self):
        ring = square(0, 0)
        chains = geom.join_pieces([ring[:3], ring[2:]], 1)
        self.assertEqual(len(chains), 1)
        self.assertEqual(len(chains[0]), 5)
        self.assertEqual(chains[0][0], chains[0][-1])


class CentroidTest(unittest.TestCase):
    def test_centroid_is_the_middle_of_the_area_not_of_the_points(self):
        ring = line((0, 0), (10, 0), (20, 0), (30, 0), (100, 0), (100, 100), (0, 100), (0, 0))
        for polygon in (ring, ring[:-1], ring[::-1]):
            lon, lat = geom.centroid(polygon)
            want = at(50, 50)
            self.assertAlmostEqual((lon - want[0]) * LON_M, 0, delta=0.01)
            self.assertAlmostEqual((lat - want[1]) * LAT_M, 0, delta=0.01)


class SharedBorderTest(unittest.TestCase):
    def test_shared_border_of_two_touching_squares_is_their_side(self):
        for neighbour in (square(100, 0), square(0, 100)):
            for within in (0.5, 5, 20):
                self.assertAlmostEqual(geom.shared_border_m(square(0, 0), neighbour, within),
                                       100, delta=1)

    def test_borders_drawn_a_little_apart_still_count(self):
        apart = square(106, 0)
        self.assertAlmostEqual(geom.shared_border_m(square(0, 0), apart, 10), 100, delta=1)
        self.assertEqual(geom.shared_border_m(square(0, 0), apart, 5), 0)

    def test_it_is_the_same_both_ways_round(self):
        a, b = square(0, 0), square(103, 40, 250)
        self.assertEqual(geom.shared_border_m(a, b, 10), geom.shared_border_m(b, a, 10))
        self.assertAlmostEqual(geom.shared_border_m(a, b, 10), 60, delta=10)

    def test_squares_that_meet_at_a_corner_share_no_border(self):
        self.assertAlmostEqual(geom.shared_border_m(square(0, 0), square(100, 100), 20), 0, delta=1)


if __name__ == "__main__":
    unittest.main()
