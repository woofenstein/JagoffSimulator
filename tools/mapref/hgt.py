"""Reads .hgt height tiles: big-endian 16-bit metres, one square degree each, north-west first."""
import math
import os
import re
import sys
from array import array

VOID = -32768


class Tiles:
    """Heights over one or more tiles, sampled as one continuous grid.

    Samples are addressed by whole rows north of the equator and columns east of Greenwich, so
    the edge two tiles share is one row or column that either tile can answer for.
    """

    def __init__(self, paths: list[str]):
        self._tiles = {}
        self._cells = 0  # cells per degree
        self._filled = {}
        for path in paths:
            corner, cells, samples = _load(path)
            if self._cells not in (0, cells):
                raise ValueError(f"{path} has a different sample spacing from the other tiles")
            if corner in self._tiles:
                raise ValueError(f"{path} covers the same place as another tile")
            self._cells = cells
            self._tiles[corner] = samples

    def height(self, lat: float, lon: float) -> float:
        """Metres above sea level, bilinear between the four samples around the point."""
        row, up = self._cell(lat)
        col, right = self._cell(lon)
        total = 0.0
        for r, c, weight in ((row, col, (1 - up) * (1 - right)), (row, col + 1, (1 - up) * right),
                             (row + 1, col, up * (1 - right)), (row + 1, col + 1, up * right)):
            if weight:  # on an edge, the sample beyond it is neither needed nor always there
                total += weight * self._sample(r, c)
        return total

    def grid(self, south: float, west: float, north: float, east: float,
             step_arcsec: int) -> tuple[int, int, list[int]]:
        """(columns, rows, heights) in whole metres, row by row from the north-west corner.

        All four edges are sampled, so columns = (east - west) * 3600 / step + 1. The box must
        be a whole number of steps each way.
        """
        columns = _steps(west, east, step_arcsec) + 1
        rows = _steps(south, north, step_arcsec) + 1
        step = step_arcsec / 3600
        heights = [round(self.height(north - r * step, west + c * step))
                   for r in range(rows) for c in range(columns)]
        return columns, rows, heights

    def _cell(self, degrees: float) -> tuple[int, float]:
        """The sample at or below a position, and how far past it the position is (0 to 1)."""
        position = degrees * self._cells
        nearest = round(position)
        if abs(position - nearest) < 1e-7:  # rounding error must not step off a tile's edge
            return nearest, 0.0
        whole = math.floor(position)
        return whole, position - whole

    def _raw(self, row: int, col: int) -> int | None:
        """The stored sample; VOID if every tile that holds it is void there, None if none does."""
        found = None
        for south in {row // self._cells, (row - 1) // self._cells}:
            for west in {col // self._cells, (col - 1) // self._cells}:
                samples = self._tiles.get((south, west))
                if samples is None:
                    continue
                from_north = (south + 1) * self._cells - row
                found = samples[from_north * (self._cells + 1) + col - west * self._cells]
                if found != VOID:
                    return found
        return found

    def _sample(self, row: int, col: int) -> float:
        value = self._raw(row, col)
        if value is None:
            raise ValueError(f"no height tile covers {row / self._cells}, {col / self._cells}")
        if value != VOID:
            return value
        if (row, col) not in self._filled:
            self._filled[row, col] = self._fill(row, col)
        return self._filled[row, col]

    def _fill(self, row: int, col: int) -> float:
        """The mean of the nearest square ring of samples that holds any that are not void."""
        for reach in range(1, self._cells + 1):
            ring = [(row + d, col + side) for d in range(-reach, reach + 1) for side in (-reach, reach)]
            ring += [(row + side, col + d) for d in range(1 - reach, reach) for side in (-reach, reach)]
            values = [v for v in (self._raw(r, c) for r, c in ring) if v not in (None, VOID)]
            if values:
                return sum(values) / len(values)
        raise ValueError(f"no height within a degree of {row / self._cells}, {col / self._cells}")


def _load(path: str) -> tuple[tuple[int, int], int, array]:
    """((south, west), cells per degree, samples) of one tile; its name gives the corner."""
    name = re.fullmatch(r"([NS])(\d{2})([EW])(\d{3})\.hgt", os.path.basename(path), re.IGNORECASE)
    if not name:
        raise ValueError(f"{path} is not named like a height tile, such as N40W081.hgt")
    south = int(name[2]) * (1 if name[1].upper() == "N" else -1)
    west = int(name[4]) * (1 if name[3].upper() == "E" else -1)
    with open(path, "rb") as f:
        data = f.read()
    side = math.isqrt(len(data) // 2)
    if side < 2 or 2 * side * side != len(data):
        raise ValueError(f"{path} is not a square tile of 16-bit samples: {len(data)} bytes")
    samples = array("h", data)
    if sys.byteorder == "little":
        samples.byteswap()
    return (south, west), side - 1, samples


def _steps(low: float, high: float, step_arcsec: int) -> int:
    exact = (high - low) * 3600 / step_arcsec
    steps = round(exact)
    if steps < 1 or abs(exact - steps) > 1e-4:
        raise ValueError(f"{low} to {high} is not a whole number of {step_arcsec} arc-second steps")
    return steps
