"""Geometry on (lon, lat) points. Tolerances and lengths are metres.

Metres come from a flat projection at the middle latitude of the points given, which is good to
well under 1 % across a county. A ring may repeat its first point at the end or not.
"""
import math

EARTH_RADIUS_M = 6371008.8
HEADING_M = 10  # how far back along a line its direction at an end is taken from
DOUBLES_BACK = math.cos(math.radians(30))  # a join that turns by more than 150 degrees


def simplify(points, tolerance_m) -> list:
    """Douglas-Peucker: drops points that lie within the tolerance of the line left behind.

    The ends always stay, so a closed ring stays closed.
    """
    points = list(points)
    if len(points) < 3:
        return points
    flat = _to_metres(points, _middle_latitude(points))
    keep = {0, len(points) - 1}
    spans = [(0, len(points) - 1)]
    while spans:
        first, last = spans.pop()
        worst, worst_distance = None, tolerance_m
        for i in range(first + 1, last):
            distance = math.dist(flat[i], _nearest_on(flat[i], flat[first], flat[last]))
            if distance > worst_distance:
                worst, worst_distance = i, distance
        if worst is not None:
            keep.add(worst)
            spans += [(first, worst), (worst, last)]
    return [points[i] for i in sorted(keep)]


def join_pieces(pieces, gap_m) -> list[list]:
    """Joins pieces end to end, turning them round as needed, into as few chains as it can.

    The nearest ends join first. Where several are equally near (a fork, or the end of a divided
    stretch), the straightest pair joins unless another has more road behind it. A join never
    doubles back on itself, so the two carriageways of a divided road stay apart even where their
    ends are close. That holds even where two pieces share an exact point: a switchback split at
    its tip comes back as two chains. Every chain comes back, longest first, pointing the way its
    earliest piece did. A point that two joined pieces share is kept once. Pieces of fewer than
    two points are ignored.
    """
    pieces = [list(piece) for piece in pieces if len(piece) > 1]
    if not pieces:
        return []
    latitude = _middle_latitude([point for piece in pieces for point in piece])
    flat = [_to_metres(piece, latitude) for piece in pieces]
    # An end is (piece index, 0 for its start or 1 for its finish).
    ends = [(i, side) for i in range(len(pieces)) for side in (0, 1)]
    spots = {(i, side): flat[i][-side] for i, side in ends}
    headings = {(i, side): _heading_out(flat[i], side) for i, side in ends}

    candidates = []
    for n, a in enumerate(ends):
        for b in ends[n + 1:]:
            distance = math.dist(spots[a], spots[b])
            if a[0] != b[0] and distance <= gap_m:
                # -1 where the headings meet head on and the line carries straight on; 1 where
                # they run side by side and it would turn back.
                facing = headings[a][0] * headings[b][0] + headings[a][1] * headings[b][1]
                if facing > DOUBLES_BACK:
                    continue
                candidates.append((round(distance, 1), facing, a, b))
    candidates.sort()

    lengths = [_length(line) for line in flat]
    joined = {}

    def walk(end) -> list:
        """The ends at which each piece is entered, going in at this end and on to the last."""
        way = []
        while end is not None:
            way.append(end)
            end = joined.get((end[0], 1 - end[1]))
        return way

    def try_join(distance, a, b) -> bool:
        """Joins free end a to b, taking b from an equally near partner with less road behind it."""
        partner = joined.get(b)
        behind = walk(a)
        if a in joined or b[0] in (piece for piece, _ in behind):
            return False
        if partner is not None:
            rival = walk(partner)
            if (distance > round(math.dist(spots[b], spots[partner]), 1)
                    or partner[0] in (piece for piece, _ in behind)
                    or sum(lengths[i] for i, _ in behind) <= sum(lengths[i] for i, _ in rival) + 1):
                return False
            del joined[partner]
        joined[a], joined[b] = b, a
        return True

    # A swap can free an end that something else fits, so go round until nothing changes. It ends:
    # each join or swap moves road from a shorter chain to a longer one.
    changed = True
    while changed:
        changed = False
        for distance, _, a, b in candidates:
            if try_join(distance, a, b) or try_join(distance, b, a):
                changed = True

    chains = []
    used = set()
    for i in range(len(pieces)):
        if i in used:
            continue
        last, side = walk((i, 1))[-1]  # back to where this chain starts
        chain = []
        for piece, side in walk((last, 1 - side)):
            used.add(piece)
            run = pieces[piece][::-1] if side else pieces[piece]
            chain += run[1:] if chain and chain[-1] == run[0] else run
        chains.append(chain)
    return sorted(chains, key=lambda chain: -_length(_to_metres(chain, latitude)))


def centroid(polygon) -> tuple:
    """The (lon, lat) of the middle of one ring's area."""
    # Degrees serve as they are: scaling an axis scales the answer with it. Working from the
    # first point keeps small areas exact.
    lon0, lat0 = polygon[0]
    ring = [(lon - lon0, lat - lat0) for lon, lat in polygon]
    area = x = y = 0.0
    for (ax, ay), (bx, by) in zip(ring, ring[1:] + ring[:1]):
        cross = ax * by - bx * ay
        area += cross
        x += (ax + bx) * cross
        y += (ay + by) * cross
    if area == 0:
        raise ValueError("a polygon with no area has no centroid")
    return (lon0 + x / (3 * area), lat0 + y / (3 * area))


def shared_border_m(poly_a, poly_b, within_m) -> float:
    """The length of border two rings share, counting border up to within_m apart.

    Each outline is walked in steps of at most a metre. A step counts when the other outline is
    near and lies to its side; one whose nearest point is straight ahead or behind is a border
    leaving the corner where the two meet. The result is the mean of walking each outline, so
    the order of the two does not matter.
    """
    latitude = _middle_latitude([*poly_a, *poly_b])
    a, b = (_edges(_to_metres(ring, latitude)) for ring in (poly_a, poly_b))
    return (_length_beside(a, b, within_m) + _length_beside(b, a, within_m)) / 2


def _length_beside(edges, others, within_m) -> float:
    edges = _edges_near(edges, _box([p for edge in others for p in edge]), within_m)
    others = _edges_near(others, _box([p for edge in edges for p in edge]), within_m) if edges else []
    total = 0.0
    for start, end in edges:
        near = _edges_near(others, _box([start, end]), within_m)
        length = math.dist(start, end)
        if not near or length == 0:
            continue
        along = ((end[0] - start[0]) / length, (end[1] - start[1]) / length)
        steps = math.ceil(length)
        for n in range(steps):
            t = (n + 0.5) / steps * length
            spot = (start[0] + along[0] * t, start[1] + along[1] * t)
            beside = min((_nearest_on(spot, *edge) for edge in near), key=lambda p: math.dist(spot, p))
            distance = math.dist(spot, beside)
            if distance > within_m:
                continue
            ahead = abs((beside[0] - spot[0]) * along[0] + (beside[1] - spot[1]) * along[1])
            if distance < 0.01 or ahead <= distance * math.sqrt(0.5):  # 45 degrees or more aside
                total += length / steps
    return total


def _edges(ring) -> list:
    return [(p, q) for p, q in zip(ring, ring[1:] + ring[:1]) if p != q]


def _edges_near(edges, box, margin) -> list:
    west, south, east, north = box[0] - margin, box[1] - margin, box[2] + margin, box[3] + margin
    return [(p, q) for p, q in edges
            if max(p[0], q[0]) >= west and min(p[0], q[0]) <= east
            and max(p[1], q[1]) >= south and min(p[1], q[1]) <= north]


def _box(points) -> tuple:
    xs, ys = [p[0] for p in points], [p[1] for p in points]
    return min(xs), min(ys), max(xs), max(ys)


def _middle_latitude(points) -> float:
    latitudes = [lat for _, lat in points]
    return (min(latitudes) + max(latitudes)) / 2


def _to_metres(points, latitude) -> list:
    north = math.radians(EARTH_RADIUS_M)
    east = north * math.cos(math.radians(latitude))
    return [(lon * east, lat * north) for lon, lat in points]


def _nearest_on(p, a, b) -> tuple:
    """The point of segment a-b nearest to p."""
    dx, dy = b[0] - a[0], b[1] - a[1]
    squared = dx * dx + dy * dy
    if squared == 0:
        return a
    t = min(1.0, max(0.0, ((p[0] - a[0]) * dx + (p[1] - a[1]) * dy) / squared))
    return (a[0] + t * dx, a[1] + t * dy)


def _heading_out(line, side) -> tuple:
    """The unit direction in which a line leaves its start (side 0) or finish (side 1).

    Taken from HEADING_M back along the line, or its far end if it is shorter, so that a tiny
    hook at the tip does not decide it.
    """
    inward = line[::-1] if side else line
    tip = back = inward[0]
    left = HEADING_M
    for p, q in zip(inward, inward[1:]):
        length = math.dist(p, q)
        if length >= left:
            back = (p[0] + (q[0] - p[0]) * left / length, p[1] + (q[1] - p[1]) * left / length)
            break
        left -= length
        back = q
    reach = math.dist(tip, back)
    if reach == 0:
        return (0.0, 0.0)
    return ((tip[0] - back[0]) / reach, (tip[1] - back[1]) / reach)


def _length(line) -> float:
    return sum(math.dist(p, q) for p, q in zip(line, line[1:]))
