import os
import re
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


def patched(data, at, form, *values):
    out = bytearray(data)
    struct.pack_into(form, out, at, *values)
    return bytes(out)


# Two shapes and their two rows, for damaging. The first record's content starts at byte 108.
GOOD_SHP = shp(POLYLINE, [shape(POLYLINE, TWO_PARTS)] * 2)
GOOD_DBF = dbf([("NAME", 10)], [[b"First"], [b"Second"]])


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

    def assert_damaged(self, message, shp_bytes=None, dbf_bytes=None):
        """The damaged file raises a ValueError that names it and says what is wrong."""
        name = "t.shp" if shp_bytes is not None else "t.dbf"
        with self.assertRaisesRegex(ValueError, re.escape(name) + ".*" + message):
            self.read(GOOD_SHP if shp_bytes is None else shp_bytes,
                      GOOD_DBF if dbf_bytes is None else dbf_bytes)

    def test_rejects_a_record_length_that_is_not_the_records_own(self):
        for words in (-4, -100, 0, 10 ** 6):
            with self.subTest(words=words):
                self.assert_damaged("record 1", patched(GOOD_SHP, 104, ">i", words))

    def test_rejects_a_bad_part_table(self):
        for starts in ((3, 1), (1, 2), (0, 0), (0, 5), (0, -1)):
            with self.subTest(starts=starts):
                self.assert_damaged("record 1.*part", patched(GOOD_SHP, 108 + 44, "<2i", *starts))
        for count in (0, -1):
            with self.subTest(part_count=count):
                self.assert_damaged("record 1.*part", patched(GOOD_SHP, 108 + 36, "<i", count))

    def test_rejects_a_point_count_that_does_not_fill_the_record(self):
        for count in (4, 6, -1, 2 ** 31 - 1):
            with self.subTest(count=count):
                self.assert_damaged("record 1", patched(GOOD_SHP, 108 + 40, "<i", count))

    def test_rejects_a_shp_cut_short(self):
        for size in (0, 50, 103, 110, 140, len(GOOD_SHP) - 1):
            with self.subTest(size=size):
                self.assert_damaged("", GOOD_SHP[:size])

    def test_rejects_a_dbf_cut_short(self):
        # 65 bytes of header, then two rows of 11.
        for size in (0, 20, 40, 64, 65, 65 + 11, 65 + 21):
            with self.subTest(size=size):
                self.assert_damaged("", dbf_bytes=GOOD_DBF[:size])

    def test_rejects_a_dbf_header_that_does_not_add_up(self):
        for what, at, form, value in (("rows", 4, "<I", 4 * 10 ** 9), ("header", 8, "<H", 0),
                                      ("row size", 10, "<H", 9), ("width", 32 + 16, "<B", 9),
                                      ("terminator", 64, "<B", 0)):
            with self.subTest(what):
                self.assert_damaged("", dbf_bytes=patched(GOOD_DBF, at, form, value))


if __name__ == "__main__":
    unittest.main()
