"""Reads the two files of an Esri shapefile that matter here: shapes (.shp) and attributes (.dbf)."""
import struct

SUPPORTED = (3, 5)  # polyline, polygon: the same layout


def read(shp_path: str, dbf_path: str) -> list[dict]:
    """One {"attrs": {name: text}, "parts": [[(lon, lat), ...], ...]} per shape, in file order."""
    with open(shp_path, "rb") as f:
        shapes = _shapes(f.read())
    with open(dbf_path, "rb") as f:
        rows = _rows(f.read())
    if len(shapes) != len(rows):
        raise ValueError(f"{shp_path} has {len(shapes)} shapes but {dbf_path} has {len(rows)} rows")
    return [{"attrs": attrs, "parts": parts} for attrs, parts in zip(rows, shapes)]


def _shapes(data: bytes) -> list[list]:
    _check_type(struct.unpack_from("<i", data, 32)[0])
    shapes = []
    at = 100
    while at < len(data):
        words = struct.unpack_from(">i", data, at + 4)[0]  # record headers are big-endian
        shapes.append(_parts(data, at + 8))
        at += 8 + 2 * words
    return shapes


def _parts(data: bytes, at: int) -> list[list[tuple[float, float]]]:
    _check_type(struct.unpack_from("<i", data, at)[0])
    part_count, point_count = struct.unpack_from("<2i", data, at + 36)
    starts = struct.unpack_from(f"<{part_count}i", data, at + 44)
    numbers = struct.unpack_from(f"<{2 * point_count}d", data, at + 44 + 4 * part_count)
    points = list(zip(numbers[::2], numbers[1::2]))
    return [points[a:b] for a, b in zip(starts, starts[1:] + (point_count,))]


def _check_type(shape_type: int) -> None:
    if shape_type not in SUPPORTED:
        raise ValueError(f"unsupported shape type {shape_type}: only 3 (polyline) and 5 (polygon)")


def _rows(data: bytes) -> list[dict[str, str]]:
    row_count, header_size, row_size = struct.unpack_from("<I2H", data, 4)
    fields = []
    offset = 1  # each row opens with a deletion flag
    at = 32
    while data[at] != 0x0D:
        name = data[at:at + 11].split(b"\0")[0].decode("ascii")
        fields.append((name, offset, offset + data[at + 16]))
        offset += data[at + 16]
        at += 32
    rows = []
    for index in range(row_count):
        start = header_size + index * row_size
        rows.append({name: _text(data[start + a:start + b]) for name, a, b in fields})
    return rows


def _text(raw: bytes) -> str:
    try:
        text = raw.decode("utf-8")
    except UnicodeDecodeError:
        text = raw.decode("latin-1")
    return text.strip(" \0")
