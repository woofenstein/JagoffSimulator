"""Reads the two files of an Esri shapefile that matter here: shapes (.shp) and attributes (.dbf)."""
import struct

SUPPORTED = (3, 5)  # polyline, polygon: the same layout


def read(shp_path: str, dbf_path: str) -> list[dict]:
    """One {"attrs": {name: text}, "parts": [[(lon, lat), ...], ...]} per shape, in file order.

    A damaged file raises ValueError naming it; nothing is skipped or guessed.
    """
    shapes = _load(shp_path, _shapes)
    rows = _load(dbf_path, _rows)
    if len(shapes) != len(rows):
        raise ValueError(f"{shp_path} has {len(shapes)} shapes but {dbf_path} has {len(rows)} rows")
    return [{"attrs": attrs, "parts": parts} for attrs, parts in zip(rows, shapes)]


def _load(path: str, parse) -> list:
    with open(path, "rb") as f:
        data = f.read()
    try:
        return parse(data)
    except ValueError as error:
        raise ValueError(f"{path}: {error}") from error


def _shapes(data: bytes) -> list[list]:
    if len(data) < 100:
        raise ValueError("cut short inside its header")
    _check_type(struct.unpack_from("<i", data, 32)[0])
    shapes = []
    at = 100
    while at < len(data):
        record = f"record {len(shapes) + 1}"
        if at + 8 > len(data):
            raise ValueError(f"{record} is cut short")
        size = 2 * struct.unpack_from(">i", data, at + 4)[0]  # record headers are big-endian
        at += 8
        if size <= 0 or at + size > len(data):
            raise ValueError(f"{record} claims {size} bytes; {len(data) - at} are left")
        try:
            shapes.append(_parts(data[at:at + size]))
        except ValueError as error:
            raise ValueError(f"{record}: {error}") from error
        at += size
    return shapes


def _parts(record: bytes) -> list[list[tuple[float, float]]]:
    if len(record) >= 4:
        _check_type(struct.unpack_from("<i", record)[0])
    if len(record) < 44:
        raise ValueError(f"{len(record)} bytes is too short for a shape")
    part_count, point_count = struct.unpack_from("<2i", record, 36)
    if part_count < 1 or 44 + 4 * part_count + 16 * point_count != len(record):
        raise ValueError(f"{part_count} parts and {point_count} points do not fill {len(record)} bytes")
    starts = struct.unpack_from(f"<{part_count}i", record, 44)
    bounds = starts + (point_count,)
    if starts[0] != 0 or any(a >= b for a, b in zip(bounds, bounds[1:])):
        raise ValueError(f"its parts do not divide its {point_count} points in order")
    numbers = struct.unpack_from(f"<{2 * point_count}d", record, 44 + 4 * part_count)
    points = list(zip(numbers[::2], numbers[1::2]))
    return [points[a:b] for a, b in zip(bounds, bounds[1:])]


def _check_type(shape_type: int) -> None:
    if shape_type not in SUPPORTED:
        raise ValueError(f"unsupported shape type {shape_type}: only 3 (polyline) and 5 (polygon)")


def _rows(data: bytes) -> list[dict[str, str]]:
    if len(data) < 32:
        raise ValueError("cut short inside its header")
    row_count, header_size, row_size = struct.unpack_from("<I2H", data, 4)
    fields = []
    offset = 1  # each row opens with a deletion flag
    at = 32
    while data[at:at + 1] != b"\r":
        if at + 32 > len(data):
            raise ValueError("its list of fields has no end")
        name = data[at:at + 11].split(b"\0")[0].decode("ascii")
        fields.append((name, offset, offset + data[at + 16]))
        offset += data[at + 16]
        at += 32
    if header_size <= at or offset != row_size:
        raise ValueError(f"its fields do not match its header size {header_size} and row size {row_size}")
    if header_size + row_count * row_size > len(data):
        raise ValueError(f"cut short: {row_count} rows of {row_size} bytes do not fit in it")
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
