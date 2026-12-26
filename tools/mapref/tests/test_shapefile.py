import os
import struct
import tempfile
import unittest

import shapefile

POLYLINE = 3
POLYGON = 5
TWO_PARTS = [
    [(-80.0101234567, 40.4401234567), (-80.0, 40.45)],
    [(-79.99, 40.46), (-79.98, 40.47), (-79.97, 40.465)],
]
SQUARE = [[(-80.0, 40.0), (-80.0, 40.1), (-79.9, 40.1), (-79.9, 40.0), (-80.0, 40.0)]]


def shape(shape_type, parts):
    points = [p for part in parts for p in part]
    starts, count = [], 0
    for part in parts:
        starts.append(count)
        count += len(part)
    lons, lats = [p[0] for p in points], [p[1] for p in points]
    body = struct.pack("<i4d2i", shape_type, min(lons), min(lats), max(lons), max(lats),
                       len(parts), len(points))
    body += struct.pack("<%di" % len(starts), *starts)
    return body + b"".join(struct.pack("<2d", *p) for p in points)


def shp(shape_type, bodies):
    records = b"".join(struct.pack(">2i", number, len(body) // 2) + body
                       for number, body in enumerate(bodies, 1))
    header = struct.pack(">7i", 9994, 0, 0, 0, 0, 0, (100 + len(records)) // 2)
    return header + struct.pack("<2i8d", 1000, shape_type, *[0.0] * 8) + records


def dbf(fields, rows):
    """fields: [(name, width)]; rows: lists of already encoded values."""
    header_size = 32 + 32 * len(fields) + 1
    out = struct.pack("<4B I 2H 20x", 3, 126, 1, 1, len(rows), header_size,
                      1 + sum(width for _, width in fields))
    for name, width in fields:
        out += struct.pack("<11s c 4x 2B 14x", name.encode(), b"C", width, 0)
    out += b"\r"
    for row in rows:
        out += b" " + b"".join(v.ljust(width) for v, (_, width) in zip(row, fields))
    return out + b"\x1a"


class ShapefileTest(unittest.TestCase):
    def read(self, shp_bytes, dbf_bytes):
        with tempfile.TemporaryDirectory() as folder:
            paths = [os.path.join(folder, name) for name in ("t.shp", "t.dbf")]
            for path, data in zip(paths, (shp_bytes, dbf_bytes)):
                with open(path, "wb") as f:
                    f.write(data)
            return shapefile.read(*paths)

    def assert_parts(self, got, want):
        self.assertEqual([len(part) for part in got], [len(part) for part in want])
        for got_part, want_part in zip(got, want):
            for got_point, want_point in zip(got_part, want_part):
                self.assertAlmostEqual(got_point[0], want_point[0], delta=1e-9)
                self.assertAlmostEqual(got_point[1], want_point[1], delta=1e-9)

    def test_reads_a_two_part_polyline_and_its_attributes(self):
        records = self.read(
            shp(POLYLINE, [shape(POLYLINE, TWO_PARTS)]),
            dbf([("LINEARID", 12), ("FULLNAME", 30)], [[b"110", b"Butler St"]]))
        self.assertEqual(len(records), 1)
        self.assert_parts(records[0]["parts"], TWO_PARTS)
        self.assertEqual(records[0]["attrs"], {"LINEARID": "110", "FULLNAME": "Butler St"})

    def test_reads_polygons_each_with_its_own_row(self):
        moved = [[(lon + 1, lat) for lon, lat in SQUARE[0]]]
        records = self.read(
            shp(POLYGON, [shape(POLYGON, SQUARE), shape(POLYGON, moved)]),
            dbf([("NAME", 10)], [[b"First"], [b"Second"]]))
        self.assertEqual([r["attrs"]["NAME"] for r in records], ["First", "Second"])
        self.assert_parts(records[0]["parts"], SQUARE)
        self.assert_parts(records[1]["parts"], moved)

    def test_text_is_utf8_or_else_latin1(self):
        records = self.read(
            shp(POLYLINE, [shape(POLYLINE, TWO_PARTS)] * 2),
            dbf([("NAME", 10)], [["Caf\u00e9".encode("utf-8")], ["Caf\u00e9".encode("latin-1")]]))
        self.assertEqual([r["attrs"]["NAME"] for r in records], ["Caf\u00e9", "Caf\u00e9"])

    def test_rejects_an_unsupported_shape_type(self):
        point = struct.pack("<i2d", 1, -80.0, 40.0)
        table = dbf([("NAME", 10)], [[b"A"]])
        with self.assertRaisesRegex(ValueError, r"shape type 1\b"):
            self.read(shp(1, [point]), table)
        with self.assertRaisesRegex(ValueError, r"shape type 1\b"):
            self.read(shp(POLYLINE, [point]), table)

    def test_rejects_shapes_and_rows_that_do_not_pair_up(self):
        with self.assertRaisesRegex(ValueError, "1 shapes.*2 rows"):
            self.read(shp(POLYLINE, [shape(POLYLINE, TWO_PARTS)]),
                      dbf([("NAME", 10)], [[b"A"], [b"B"]]))


if __name__ == "__main__":
    unittest.main()
