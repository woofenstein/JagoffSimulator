import os
import struct
import tempfile
import unittest

import hgt

VOID = -32768


def write_tile(folder, name, side, value):
    """A tile of side x side samples; value(row, col), row 0 being the north edge."""
    path = os.path.join(folder, name)
    with open(path, "wb") as f:
        for row in range(side):
            f.write(struct.pack(">%dh" % side, *[value(row, col) for col in range(side)]))
    return path


class FullSizeTileTest(unittest.TestCase):
    def test_height_is_bilinear_inside_a_cell(self):
        with tempfile.TemporaryDirectory() as folder:
            tiles = hgt.Tiles([write_tile(folder, "N40W081.hgt", 3601,
                                          lambda row, col: row + 2 * col)])
        for row, col in ((0, 0), (1200, 700), (3599, 3599)):
            lat = 41 - (row + 0.5) / 3600
            lon = -81 + (col + 0.25) / 3600
            self.assertAlmostEqual(tiles.height(lat, lon), row + 0.5 + 2 * (col + 0.25), delta=1e-6)


class SmallTileTest(unittest.TestCase):
    """Tiles of 61 samples a side: one sample a minute."""

    SIDE = 61

    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = folder.name

    def tile(self, name, value):
        return write_tile(self.folder, name, self.SIDE, value)

    def test_heights_are_continuous_across_the_tile_seam(self):
        # One slope runs on through both tiles, so a wrong column on either side shows.
        tiles = hgt.Tiles([self.tile("N40W081.hgt", lambda row, col: 10 * col + row),
                           self.tile("N40W080.hgt", lambda row, col: 10 * (col + 60) + row)])
        for lat in (40.0, 40.503, 41.0):
            on_seam = 600 + (41 - lat) * 60
            west, east = tiles.height(lat, -80 - 1e-6), tiles.height(lat, -80 + 1e-6)
            self.assertLess(abs(west - east), 0.01)
            self.assertAlmostEqual(west, on_seam, delta=0.01)
            self.assertAlmostEqual(tiles.height(lat, -80.0), on_seam, delta=1e-6)

    def test_a_tile_covers_its_own_edges_and_nothing_beyond(self):
        tiles = hgt.Tiles([self.tile("N40W081.hgt", lambda row, col: 100 * row + col)])
        self.assertAlmostEqual(tiles.height(41.0, -81.0), 0)
        self.assertAlmostEqual(tiles.height(41.0, -80.0), 60)
        self.assertAlmostEqual(tiles.height(40.0, -80.0), 6060)
        for lat, lon in ((40.5, -79.99), (41.01, -80.5), (39.99, -80.5)):
            with self.assertRaisesRegex(ValueError, "no height tile"):
                tiles.height(lat, lon)

    def test_a_void_sample_is_filled_from_its_neighbours(self):
        def value(row, col):
            if (row, col) == (30, 30) or (row <= 2 and col <= 2):
                return VOID
            return 200 + row
        tiles = hgt.Tiles([self.tile("N40W081.hgt", value)])
        self.assertAlmostEqual(tiles.height(40.5, -80.5), 230)  # neighbours average 230
        self.assertAlmostEqual(tiles.height(40.5, -80.5 + 0.5 / 60), 230)
        _, _, samples = tiles.grid(40.0, -81.0, 41.0, -80.0, 60)
        self.assertGreaterEqual(min(samples), 200)
        self.assertLessEqual(max(samples), 260)

    def test_a_void_on_the_seam_uses_the_other_tile(self):
        tiles = hgt.Tiles([self.tile("N40W081.hgt", lambda row, col: VOID if col == 60 else 100),
                           self.tile("N40W080.hgt", lambda row, col: 300)])
        self.assertAlmostEqual(tiles.height(40.5, -80.0), 300)
        self.assertAlmostEqual(tiles.height(40.5, -80.0 - 0.5 / 60), 200)

    def test_grid_is_row_major_from_the_north_west_and_crosses_the_seam(self):
        tiles = hgt.Tiles([self.tile("N40W081.hgt", lambda row, col: 100 * row + col),
                           self.tile("N40W080.hgt", lambda row, col: 100 * row + col + 60)])
        south, north = 41 - 12 / 60, 41 - 10 / 60
        columns, rows, samples = tiles.grid(south, -80 - 2 / 60, north, -80 + 1 / 60, 60)
        self.assertEqual((columns, rows), (4, 3))
        self.assertEqual(samples, [1058, 1059, 1060, 1061,
                                   1158, 1159, 1160, 1161,
                                   1258, 1259, 1260, 1261])
        self.assertTrue(all(type(s) is int for s in samples))

    def test_grid_rejects_a_box_that_is_not_whole_steps(self):
        tiles = hgt.Tiles([self.tile("N40W081.hgt", lambda row, col: 0)])
        with self.assertRaisesRegex(ValueError, "whole number"):
            tiles.grid(40.0, -81.0, 40.5, -80.503, 60)

    def test_rejects_two_tiles_for_the_same_place(self):
        path = self.tile("N40W081.hgt", lambda row, col: 0)
        with self.assertRaisesRegex(ValueError, "same"):
            hgt.Tiles([path, path])

    def test_rejects_a_file_that_is_not_a_square_tile(self):
        path = os.path.join(self.folder, "N40W081.hgt")
        with open(path, "wb") as f:
            f.write(bytes(100))
        with self.assertRaisesRegex(ValueError, "square"):
            hgt.Tiles([path])


if __name__ == "__main__":
    unittest.main()
