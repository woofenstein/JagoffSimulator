# Stage 2a, Round 1: The Flat Map — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the map file, the tools that condense, check and draw it, and the round 1 skeleton of Pittsburgh, ending with a drawing in the owner's hands.

**Architecture:** Reference data (real coordinates and heights) is extracted once from public files into a small committed table. The map file holds every anchor and hand-drawn line in real coordinates plus the condensing settings. GDScript code pushes it all through one warp into game coordinates, builds a height field and a road graph, runs the checks and writes one self-contained HTML page. Stage 2b will read the map through the same code.

**Tech Stack:** Godot 4.7.2 (GDScript, statically typed, headless), GUT 9.7.1, Python 3.10 standard library for the one-off extraction, bash.

**Spec:** `docs/superpowers/specs/2026-12-26-stage2a-flat-map-design.md` (sections cited as §n). Parent: `docs/superpowers/specs/2026-12-24-jagoff-simulator-design.md` (cited as A-n). Stage 1 record: `docs/stage1-metrics.md`.

**Scope:** the tools and round 1 only (§10, §11a). Round 2 (local streets, landmarks, steps, the 2b record) is planned from the owner's mark-up.

## Global Constraints

- Godot 4.7.2 at `tools/godot/Godot_v4.7.2-stable_win64_console.exe`. GDScript is statically typed. No new add-on, no new download beyond Task 1's list.
- All GDScript tests run under `bash tools/test.sh`; one script: `bash tools/test.sh -gtest=res://test/unit/<file>.gd`. The 587 Stage 1 tests keep passing.
- Python runs as `python -I`. Its scripts live in `tools/mapref/`, never inside `downloads/`. Standard library only.
- Every downloaded file sits in its own new, empty directory under `downloads/mapref/` and is treated as untrusted data. `downloads/` stays out of version control and out of the game.
- Coordinates: origin is the Point; +x east, +z south, +y up; metres. A real position is `Vector2(x_east, z_south)` in metres from the origin on a flat projection; a game position is the same after the warp.
- Nothing is placed from memory (§5): every anchor and every hand-drawn line names the reference row it came from, or says `hand` with a reason.
- Every anchor and every hand-drawn line is stored in real coordinates and reaches game coordinates only through `MapWarp` (§11a).
- Numbers fixed by the spec, verbatim: height factor 0.5; river floor 150 m; reach 7000 m; block 100 m; lane 3.0 m; bearing limit 15 degrees for anchors more than 1500 m (real) from the Point; target tolerance 20 % on "about" targets; Highland Park target 180 s, never above 240 s.
- Road kinds, cruising speeds and slope caps, verbatim (§5.2, §5.3):

  | Kind | Speed m/s | Cap % |
  |---|---|---|
  | `parkway`, `ramp` | 26.8 | 8 |
  | `boulevard` | 17.9 | 10 |
  | `main` | 13.0 | 15 |
  | `local` | 11.2 | 25 |
  | `steep` | 11.2 | 35 |

- Least possible time for a route is its length divided by 58.34 m/s (the car's top speed).
- When rules pull against each other: position, then room, then drive times (§5.1).
- A check that cannot be met is never loosened quietly: it becomes a listed exception with a reason, shown to the owner (§8).
- Streets, bridges, tunnels, rivers, hills and neighborhoods keep their real names; no real brand, team or person appears (A7). **Call, for the owner to judge in round 1:** a bridge whose official name is a modern person or a team goes by its street or older name (Sixth, Seventh and Ninth Street Bridges; Homestead High Level Bridge; 16th, 40th and 62nd Street Bridges). The page shows only names from the map file, never a label from the reference table.
- One road is one line. A divided highway is drawn as a single centreline with its lanes each way; round 1 draws no ramps, and an interchange is a join marked as one.
- Building the real map takes no more than 120 s. A test script builds a map once and shares it between its tests.
- The page loads nothing from the internet and is generated, never edited by hand (§7).
- Commit by path; messages end with the session's `Co-Authored-By` trailer.
- Work happens on branch `stage2a-flat-map`, cut from `main`.

## Review Focus

Failure modes the spec implies that are most likely to bite, each pinned by a test in the task named.

1. A road name matches the wrong road. "Penn Avenue" exists in several boroughs of the county. Extraction selects by name and a bounding box, and fails naming the candidates when the pieces do not join into one line. (Task 3)
2. The two height tiles meet at 80 degrees west, which runs through Downtown. Heights must be continuous across the seam. (Task 2)
3. The warp folds the map where a river push meets a hand move or where two rivers meet at the Point, so places swap sides. A fold test runs over the whole built map. (Task 5, Task 8)
4. A target has no route at all. The check fails naming both places; it neither crashes nor passes. (Task 7, Task 8)
5. A note typed on the page contains quotes, angle brackets or line breaks. It is shown and copied as plain text, and the page still opens from a file with no network. (Task 9)

## File Structure

| Path | Responsibility |
|---|---|
| `tools/mapref/shapefile.py` | Read `.shp` and `.dbf` (polylines, polygons) |
| `tools/mapref/hgt.py` | Read `.hgt` height tiles; sample; crop a grid |
| `tools/mapref/geom.py` | Simplify, join line pieces, centroid, shared borders |
| `tools/mapref/extract.py` | Downloads in, reference table out |
| `tools/mapref/road_list.json` | Which roads to extract: name, kind hint, bounding box |
| `tools/mapref/run_tests.py`, `tools/mapref/tests/` | Python tests |
| `tools/mapref/SOURCES.md` | Each download: URL, size, SHA-256, date, terms |
| `game/data/map/reference/*.json`, `heights.bin` | The committed reference table (real coordinates) |
| `game/data/map/map.json` | Origin, condensing settings, anchors, targets, links, exceptions |
| `game/data/map/areas.json`, `roads.json`, `rivers.json`, `heights.json` | Neighborhoods and suburbs; roads; rivers; height corrections |
| `game/data/names.json` | Parody names (A7) |
| `game/src/map/map_geo.gd` | Projection and 2D geometry helpers |
| `game/src/map/map_reference.gd` | Loads the reference table |
| `game/src/map/map_data.gd` | Loads and validates the map file |
| `game/src/map/map_warp.gd` | Real to game coordinates |
| `game/src/map/map_heights.gd` | Game height field |
| `game/src/map/map_roads.gd` | Road graph, profiles, routing |
| `game/src/map/built_map.gd`, `map_build.gd` | The built map and the one function that builds it |
| `game/src/map/map_checks.gd` | The §8 checks |
| `game/src/tools/map_drawing.gd` | Writes the HTML page |
| `game/src/tools/map_cli.gd`, `tools/map.sh` | Command line: `check`, `draw`, `fit`, `report` |
| `game/test/unit/test_map_*.gd`, `game/test/fixtures/map_small/` | Tests and a small made-up city |
| `docs/map/round-01/` | The round 1 drawing and its change list |
| `docs/stage2a-markup.md` | The mark-up log (§10) |

---

### Task 1: Reference downloads (controller, needs the owner's yes)

Not delegated. The controller asks the owner once, with this list, then downloads.

| # | File | Source | Size |
|---|---|---|---|
| 1 | `tl_2026_42003_roads.zip` | US Census Bureau, `www2.census.gov/geo/tiger/TIGER2026/ROADS/` | 8.0 MB |
| 2 | `tl_2026_42003_areawater.zip` | same, `AREAWATER/` | 0.15 MB |
| 3 | `tl_2026_42_cousub.zip` | same, `COUSUB/` | 11.3 MB |
| 4 | `tl_2026_42_arealm.zip` | same, `AREALM/` | 1.8 MB |
| 5 | `N40W080.hgt.gz` | Amazon open data "Terrain Tiles", `s3.amazonaws.com/elevation-tiles-prod/skadi/N40/` (a copy of US Geological Survey data) | 10.5 MB |
| 6 | `N40W081.hgt.gz` | same | 9.7 MB |
| 7 | `neighborhoods.geojson` | City of Pittsburgh via `data.wprdc.org/dataset/neighborhoods2` (Creative Commons Attribution; the site's data use agreement asks users to keep to that licence) | 1.1 MB |
| 8 | `wikidata_crossings.json` | `query.wikidata.org/sparql`, the saved result of one query | under 1 MB, known once run |

**Files:**
- Create: `downloads/mapref/<name>/<file>` (not committed), `tools/mapref/SOURCES.md`
- Modify: `CREDITS.md`

- [ ] **Step 1:** Create the branch: `git switch -c stage2a-flat-map`.
- [ ] **Step 2:** Download files 1 to 7, each into its own new empty directory, with a generic user agent. Compare each size with the table; a mismatch stops the task.
- [ ] **Step 3:** Run the Wikidata query and save the JSON as file 8. The query asks for every item with coordinates within 40 km of the Point that is a bridge, a tunnel or a funicular, with its English label, kind, coordinates and length. Confirm the result holds "Fort Pitt Bridge", "Fort Pitt Tunnel", "Liberty Tunnel" or "Liberty Tunnels", "Duquesne Incline" and "Monongahela Incline". If any is missing, correct the kind identifiers and run it again; do not add the place by hand.
- [ ] **Step 4:** Unpack archives beside themselves (`unzip`, `gzip -dk`). List contents; expect `.shp`, `.shx`, `.dbf`, `.prj` for each Census file and a 25,934,402-byte `.hgt` for each tile.
- [ ] **Step 5:** Write `tools/mapref/SOURCES.md`: per file, URL, bytes, SHA-256, date fetched, terms as read (§9 table).
- [ ] **Step 6:** Add to `CREDITS.md`: US Census Bureau TIGER/Line Shapefiles 2026 (cited as the Bureau asks); elevation data courtesy of the U.S. Geological Survey, obtained from Terrain Tiles on the Registry of Open Data on AWS; Neighborhoods, City of Pittsburgh, Creative Commons Attribution, via the Western Pennsylvania Regional Data Center; Wikidata (CC0).
- [ ] **Step 7:** Commit `tools/mapref/SOURCES.md` and `CREDITS.md`.

---

### Task 2: Python readers

**Files:**
- Create: `tools/mapref/shapefile.py`, `tools/mapref/hgt.py`, `tools/mapref/geom.py`, `tools/mapref/run_tests.py`, `tools/mapref/tests/test_shapefile.py`, `tools/mapref/tests/test_hgt.py`, `tools/mapref/tests/test_geom.py`

**Interfaces:**
- Produces:
  - `shapefile.read(shp_path: str, dbf_path: str) -> list[dict]`; each `{"attrs": dict[str, str], "parts": list[list[tuple[float, float]]]}` with points as `(lon, lat)`. Supports shape types 3 (polyline) and 5 (polygon); any other type raises `ValueError` naming the type.
  - `hgt.Tiles(paths: list[str])`; `.height(lat: float, lon: float) -> float` (bilinear, metres); `.grid(south, west, north, east, step_arcsec: int) -> tuple[int, int, list[int]]` (columns, rows, row-major from the north-west corner, whole metres).
  - `geom.simplify(points, tolerance_m) -> list` (Douglas-Peucker in metres), `geom.join_pieces(pieces, gap_m) -> list[list]`, `geom.centroid(polygon) -> tuple`, `geom.shared_border_m(poly_a, poly_b, within_m) -> float`.
- `run_tests.py` puts `tools/mapref` on the path itself, so `python -I tools/mapref/run_tests.py` works.

- [ ] **Step 1: Write the failing tests.** Fixtures are built in the test with `struct.pack`, never read from `downloads/`.
  - `test_reads_a_two_part_polyline_and_its_attributes`: a `.shp` with one two-part polyline and a `.dbf` with `FULLNAME = "Butler St"` gives one record, two parts, the same points to 1e-9, and `attrs["FULLNAME"] == "Butler St"`.
  - `test_rejects_an_unsupported_shape_type`: shape type 1 raises `ValueError` whose message contains `1`.
  - `test_height_is_bilinear_inside_a_cell`: a 3601 x 3601 tile whose value is `row + 2 * col` gives `height()` at a point a quarter of a cell east and half a cell south of a sample within 1e-6 of the linear value.
  - `test_heights_are_continuous_across_the_tile_seam`: two neighbouring tiles that share their edge column; `height()` just west and just east of the seam differ by less than 0.01, and a point exactly on the seam does not raise.
  - `test_a_void_sample_is_filled_from_its_neighbours`: a sample of -32768 never appears in `height()` or `grid()`.
  - `test_simplify_keeps_ends_and_a_corner`, `test_join_pieces_orders_and_reverses_segments`, `test_shared_border_of_two_touching_squares_is_their_side` (100 m squares sharing a side give 100 within 1).
- [ ] **Step 2:** Run `python -I tools/mapref/run_tests.py`; expect failures for missing modules.
- [ ] **Step 3:** Implement the three modules. `.dbf` text is decoded as UTF-8 with Latin-1 as the fallback. Big-endian 16-bit samples, north-west origin, 1 arc-second.
- [ ] **Step 4:** Run the tests; expect all to pass.
- [ ] **Step 5:** Commit.

---

### Task 3: Extract the reference table

**Files:**
- Create: `tools/mapref/extract.py`, `tools/mapref/road_list.json`, `tools/mapref/tests/test_extract.py`, `game/data/map/reference/neighborhoods.json`, `municipalities.json`, `water.json`, `roads.json`, `points.json`, `landmarks.json`, `heights.json`, `heights.bin`

**Interfaces:**
- Consumes: Task 2's modules; Task 1's downloads.
- Produces, in `game/data/map/reference/` (all coordinates `[lat, lon]`, six decimals):
  - `neighborhoods.json`: `{"source": str, "items": [{"id": "nb:<name>", "name": str, "centroid": [lat, lon], "outline": [[lat, lon], ...], "touches": ["nb:<name>", ...]}]}`. Outlines simplified to 15 m. `touches` lists neighbors sharing at least 50 m of border.
  - `municipalities.json`: same shape, ids `mu:<name>`, for the boroughs and townships that contain the suburbs of A5 and any that a round 1 road passes through.
  - `water.json`: `{"items": [{"id": "river:allegheny" | "river:monongahela" | "river:ohio", "name": str, "polygons": [[[lat, lon], ...]]}]}`, simplified to 10 m.
  - `roads.json`: `{"items": [{"id": "road:<slug>", "name": str, "line": [[lat, lon], ...], "source_names": [str]}]}`, simplified to 10 m, one joined line per entry of `road_list.json`.
  - `points.json`: `{"items": [{"id": "wd:<Q-id>", "name": str, "kind": "bridge" | "tunnel" | "incline", "at": [lat, lon], "length_m": float | null}]}`.
  - `landmarks.json`: area landmarks by name (the airport, the large parks): id `lm:<slug>`, name, centroid, outline.
  - `heights.json`: `{"south": f, "west": f, "north": f, "east": f, "step_arcsec": 3, "cols": int, "rows": int, "source": str}` and `heights.bin`: `cols * rows` little-endian signed 16-bit metres, row-major from the north-west corner. The box covers every item above plus 2 km.
- `road_list.json` entries: `{"slug": str, "names": [str], "box": [south, west, north, east], "kind": str}`. It lists every road and crossing named in A5 "Links that must exist" and "Suburbs", and what round 1 needs to join them.
- **One line per road.** Where the Census file draws a divided road as two carriageways under one name, the extraction keeps one carriageway (the longer joined chain) and says so in `source_names`. Ramps are not extracted. Junctions are not the reference table's business: roads are joined in the map file (Task 7), so simplifying each line on its own is safe.

- [ ] **Step 0: Look before building.** From the real roads file, report in the task report, with counts and three examples each: how a parkway is drawn (one line or two, and under which names and road-class codes); whether ramps carry names; whether a parkway that passes over a street shares a point with it. If what is found makes "one line per road" unworkable as written, stop and report instead of improvising.
- [ ] **Step 1: Write the failing tests** (`test_extract.py`; these read the real downloads and the produced table, and are skipped with a printed reason when `downloads/mapref` is absent).
  - `test_every_listed_road_is_one_joined_line`: each `road_list.json` entry yields exactly one line at least 300 m long.
  - `test_a_divided_road_comes_out_as_one_carriageway`: for a parkway entry, no two points of the line more than 500 m apart along it are within 60 m of each other.
  - `test_a_name_that_matches_two_separate_roads_fails_with_both`: calling the road selector with `names = ["Penn Ave"]` and a box covering the whole county raises `ValueError` whose message lists more than one candidate.
  - `test_the_three_rivers_are_present`: ids `river:allegheny`, `river:monongahela`, `river:ohio`, each with a polygon over 1 km long.
  - `test_neighborhoods_are_complete`: between 85 and 95 items; every item has a centroid inside its own outline or within 200 m of it; `touches` is symmetric.
  - `test_the_named_crossings_are_present`: `points.json` holds a bridge named "Fort Pitt Bridge", a tunnel named "Fort Pitt Tunnel", and two inclines.
  - `test_heights_match_the_tiles`: ten fixed positions in the box differ from `hgt.Tiles.height()` by less than 3 m; the river surface at the Point is lower than a point 1 km south of it on Mount Washington by more than 100 m.
- [ ] **Step 2:** Run; expect failures.
- [ ] **Step 3:** Implement `extract.py` (`python -I tools/mapref/extract.py --downloads downloads/mapref --out game/data/map/reference`) and write `road_list.json`. River polygons are chosen by `FULLNAME`. A road is chosen by name and box, its pieces joined with a 30 m gap allowance; pieces that do not join into one line raise with the candidates.
- [ ] **Step 4:** Run the extraction and the tests; expect all to pass. Print each output's size; the table should total under 4 MB.
- [ ] **Step 5:** Commit the scripts and the reference table.

---

### Task 4: Geometry, the reference loader and the map-file loader

**Files:**
- Create: `game/src/map/map_geo.gd`, `game/src/map/map_reference.gd`, `game/src/map/map_data.gd`, `game/test/unit/test_map_geo.gd`, `game/test/unit/test_map_data.gd`, `game/test/fixtures/map_small/` (a made-up city: two rivers that meet at the origin, as Pittsburgh's do, four areas of which one is `downtown` and full, six roads, one bridge, one tunnel, anchors `downtown_centre` and `highland_park_entrance`, one target, with its own small `reference/`)

**Interfaces:**
- Produces:
  - `class_name MapGeo`, all static: `to_real(lat: float, lon: float, origin_lat: float, origin_lon: float) -> Vector2` (equirectangular, Earth radius 6371008.8 m, x east, y south); `bearing_deg(v: Vector2) -> float` (0 north, clockwise, 0 to 360); `polyline_length(p: PackedVector2Array) -> float`; `resample(p: PackedVector2Array, spacing: float) -> PackedVector2Array`; `point_in_polygon(pt: Vector2, poly: PackedVector2Array) -> bool`; `segment_crossing(a1: Vector2, a2: Vector2, b1: Vector2, b2: Vector2) -> Variant` (a `Vector2` or `null`; shared endpoints do not count); `distance_to_polyline(pt: Vector2, p: PackedVector2Array) -> float`.
  - `class_name MapReference`: `static func load_from(dir: String) -> MapReference`; `var errors: PackedStringArray`; `func has(id: StringName) -> bool`; `func latlon(id: StringName) -> Vector2` (lat in x, lon in y; centroid or point); `func line(id: StringName) -> PackedVector2Array` (lat, lon pairs: outline, river polygon ring or road line); `func touches(id: StringName) -> Array[StringName]`; `func height_real(lat: float, lon: float) -> float` (bilinear).
  - `class_name MapData`: `static func load_from(dir: String, ref: MapReference) -> MapData`; `var errors: PackedStringArray`; `var origin: Vector2` (lat, lon); `var river_level_real: float`; `var condense: Dictionary`; `var anchors: Dictionary` (id to Dictionary); `var areas: Array[Dictionary]`; `var roads: Array[Dictionary]`; `var rivers: Array[Dictionary]`; `var height_edits: Array[Dictionary]`; `var targets: Array[Dictionary]`; `var links: Array[Dictionary]`; `var exceptions: Array[Dictionary]`; `func real_of(id: StringName) -> Vector2` (an anchor's real position in metres).
- The map file's fields, which `MapData` validates:
  - `map.json`: `origin {lat, lon, source}`, `river_level_real_m`, `condense {centre_radius_real_m, centre_factor, city_factor, sectors [{bearing_deg, city_radius_real_m, outer_factor}]}` (at least one sector; every factor above 0), `anchors [{id, name, kind, ref, real [lat, lon], height_real_m, source, routable?, move? {dx, dz, reason}}]`, `targets [{from, to, kinds?, about_s?, min_s?, max_s?}]`, `links [{id, name, kind, road?, anchors?}]`, `exceptions [{check, entry, reason}]`.
  - `areas.json`: `[{id, name, level: "full"|"recognizable"|"suburb", members: [reference ids] | outline_real: [[lat, lon]], centre: anchor id, main_street: road id}]`.
  - `roads.json`: `[{id, name, kind, source, lanes_each_way, points_real: [[lat, lon]], joins?: [{with: road id, interchange?: bool}], passes?: [{with: road id, how: "over"|"under"}], spans?: [{kind: "bridge"|"tunnel", from, to, link}], y_overrides?: {index: metres}}]`. A join or a pass is declared on either road of the pair, not both.
  - A `move` longer than 300 m is an error: position comes before drive times, and a longer move tears the map.
  - `rivers.json`: `[{id, name, ref}]`. `heights.json`: `[{kind: "lower"|"raise"|"flatten", centre_real, radius_real_m, by_m | to_m, reason}]`.

- [ ] **Step 1: Write the failing tests.**
  - `test_one_hundredth_of_a_degree_north_is_1111_95_m`: `to_real(40.01, -80.0, 40.0, -80.0)` is `Vector2(0, -1111.95)` within 0.01.
  - `test_one_hundredth_of_a_degree_east_at_40_north_is_851_80_m`: x is 851.80 within 0.01.
  - `test_bearing_is_clockwise_from_north`: `(0,-1)` gives 0, `(1,0)` 90, `(0,1)` 180, `(-1,0)` 270.
  - `test_resample_keeps_both_ends_and_the_spacing`, `test_crossing_ignores_a_shared_endpoint`, `test_point_in_polygon_on_a_square_with_a_notch`.
  - `test_the_small_map_loads_with_no_errors`.
  - `test_a_misspelled_field_is_reported_with_its_entry`: a road with `kindd` gives one error containing the road's id and `kindd`.
  - `test_a_missing_field_is_reported_with_its_entry`, `test_an_unknown_road_kind_is_reported`, `test_an_anchor_whose_ref_is_not_in_the_reference_is_reported`, `test_an_anchor_with_ref_hand_needs_a_reason_in_source`, `test_a_span_index_past_the_end_of_its_road_is_reported`, `test_a_move_without_a_reason_is_reported`, `test_a_move_longer_than_300_m_is_reported`, `test_a_join_with_an_unknown_road_is_reported`, `test_a_sector_factor_of_zero_is_reported`.
  - `test_the_real_position_of_an_anchor_matches_the_projection`.
- [ ] **Step 2:** Run `bash tools/test.sh -gtest=res://test/unit/test_map_geo.gd` and the same for `test_map_data.gd`; expect failures.
- [ ] **Step 3:** Implement the three classes and write the fixture. Loading never stops at the first error; it collects them all.
- [ ] **Step 4:** Run both scripts; expect all to pass.
- [ ] **Step 5:** Commit.

---

### Task 5: The warp

**Files:**
- Create: `game/src/map/map_warp.gd`, `game/test/unit/test_map_warp.gd`

**Interfaces:**
- Consumes: `MapData`, `MapReference`, `MapGeo`.
- Produces: `class_name MapWarp`; `static func make(data: MapData, ref: MapReference) -> MapWarp`; `func radial(d_real: float, bearing_deg: float) -> float`; `func to_game(real: Vector2) -> Vector2`; `func folds(sample_step_real: float) -> Array[Vector2]` (real positions where the warp turns the map over; empty when sound).
- The warp is three steps in this order.
  1. **Bands.** Bearing kept; distance `g(d)`: `centre_factor * d` up to `centre_radius_real_m`; from there `city_factor` per metre up to the city's edge on that bearing; from there `outer_factor` per metre. The city's edge and the outer factor on a bearing are interpolated by angle, all the way round, between the `sectors`. Along any bearing `g` is continuous and strictly increasing. This is how a suburb is put at the distance its drive time needs (§5.1): by its sector's factor, not by a hand move.
  2. **River floor.** Where a river, after step 1, is narrower than 150 m, its banks are pushed apart about its centreline until it is 150 m, and the land beside each bank is pushed the same way by an amount that fades to nothing 400 m from the bank.
  3. **Hand moves.** An anchor with a `move` lands exactly `move` away from where steps 1 and 2 put it; anchors without one do not move; points between follow smoothly (inverse-distance weighting over all anchors, a moved anchor's pull reaching no farther than 600 m).

- [ ] **Step 1: Write the failing tests** (data built in code; centre factor 0.5 to 2000 m, city factor 0.25).
  - `test_radial_bands_have_the_stated_values`: with one sector `{0, 9000, 0.2}`: `radial(1000, 77) == 500`, `radial(2000, 77) == 1000`, `radial(9000, 77) == 2750`, `radial(19000, 77) == 4750`, each within 0.01.
  - `test_sectors_are_interpolated_by_angle`: with sectors `{0, 6000, 0.8}` and `{180, 9000, 0.2}`: `radial(9500, 0) == 4800`, `radial(7500, 90) == 2375`, `radial(9500, 90) == 3375`, `radial(9500, 270) == 3375`, each within 0.01.
  - `test_radial_is_strictly_increasing_to_40_km_on_every_tenth_degree`.
  - `test_two_rivers_meeting_at_the_origin_do_not_move_it_or_fold`: with both rivers narrower than the floor away from the origin, `to_game(Vector2.ZERO)` is `Vector2.ZERO` within 0.01 and `folds(50.0)` is empty.
  - `test_bands_keep_the_bearing`: with no river and no moves, twelve points keep their bearing within 0.001 degrees.
  - `test_a_narrow_river_is_widened_to_the_floor`: a straight real river 300 m wide in the city band, whose width after step 1 alone the test measures and finds under 150 m, ends with banks at least 150 m and at most 151 m apart along its length.
  - `test_a_wide_river_is_left_alone`: a real river 320 m wide in the centre band, 160 m after step 1 alone, is not moved.
  - `test_step_1_alone_is_not_the_same_across_and_along_a_bearing`: outside the centre band a 300 m real gap measured along a bearing and one measured across it come out different, and the test records both. This is expected of the bands and is here so nobody "fixes" it.
  - `test_the_push_fades_out_by_400_m`: a point 450 m (game) from the bank is where step 1 alone puts it, within 0.01.
  - `test_a_moved_anchor_lands_exactly_where_it_was_sent`, `test_an_unmoved_anchor_stays_put_beside_a_moved_one`, `test_a_point_far_from_any_move_does_not_move`.
  - `test_no_folds_with_a_river_and_three_moves`: `folds(100.0)` is empty.
  - `test_a_move_that_drags_a_place_across_its_neighbour_is_reported_as_a_fold`: `folds(100.0)` is not empty.
- [ ] **Step 2:** Run `bash tools/test.sh -gtest=res://test/unit/test_map_warp.gd`; expect failures.
- [ ] **Step 3:** Implement. `folds` tests the sign of the area of each warped grid cell.
- [ ] **Step 4:** Run; expect all to pass.
- [ ] **Step 5:** Commit.

---

### Task 6: The height field

**Files:**
- Create: `game/src/map/map_heights.gd`, `game/test/unit/test_map_heights.gd`

**Interfaces:**
- Consumes: `MapWarp`, `MapReference.height_real`, `MapData.height_edits`, `MapData.river_level_real`, warped river polygons.
- Produces: `class_name MapHeights`; `static func make(data: MapData, ref: MapReference, warp: MapWarp, rivers_game: Array[PackedVector2Array], extent: Rect2) -> MapHeights`; `func height_at(game: Vector2) -> float`; `var cell: float` (20.0); `var cols: int`; `var rows: int`; `func grid() -> PackedFloat32Array` (row-major from the north-west corner of `extent`).
- Rule: the height of a game position is `0.5 * (real height at the real position that warps to it - river level)`, never below 0, and exactly 0 inside a river. Height edits are applied after, in file order. `height_at` is bilinear.

- [ ] **Step 1: Write the failing tests** (a made-up reference whose real height is a known function).
  - `test_height_is_half_the_real_height_above_the_river`: real 316 m with river level 216 m gives 50 within 0.5.
  - `test_ground_below_river_level_is_zero`, `test_a_river_is_zero_from_bank_to_bank`.
  - `test_a_hill_lands_where_the_warp_puts_it`: a real cone at real (4000, 0) peaks within 20 m of `warp.to_game(Vector2(4000, 0))`.
  - `test_lower_takes_the_stated_metres_off_the_top_and_nothing_at_the_rim`, `test_flatten_sets_the_height_inside_its_radius`.
  - `test_height_at_is_continuous_across_cells`: stepping 1 m across forty cell edges never jumps more than the local slope allows (under 2 m on a 100 % test slope).
  - `test_the_small_map_field_builds_in_under_five_seconds`.
- [ ] **Step 2:** Run `bash tools/test.sh -gtest=res://test/unit/test_map_heights.gd`; expect failures.
- [ ] **Step 3:** Implement. How the real position behind a game cell is found is the implementer's choice, provided the tests hold.
- [ ] **Step 4:** Run; expect all to pass.
- [ ] **Step 5:** Commit.

---

### Task 7: Roads, routes and the built map

**Files:**
- Create: `game/src/map/map_roads.gd`, `game/src/map/built_map.gd`, `game/src/map/map_build.gd`, `game/test/unit/test_map_roads.gd`, `game/test/unit/test_map_build.gd`

**Interfaces:**
- Consumes: everything from Tasks 4 to 6.
- Produces:
  - `class_name MapRoads`; `static func make(data: MapData, warp: MapWarp, heights: MapHeights) -> MapRoads`; `const SPEED: Dictionary` and `const CAP_PCT: Dictionary` keyed by kind (Global Constraints); `const TOP_SPEED := 58.34`; `func line(road_id: StringName) -> PackedVector2Array` (game); `func profile(road_id: StringName) -> PackedFloat32Array` (height every 25 m along the line); `func steepest_pct(road_id: StringName) -> float`; `func tightest_radius(road_id: StringName) -> float`; `func length_by_kind() -> Dictionary`; `func unjoined_crossings() -> Array[Dictionary]` (`{a, b, at}`); `func drive_time(from: StringName, to: StringName, kinds: Array[StringName] = []) -> float` (seconds; `INF` when there is no route; empty `kinds` means all); `func route(from: StringName, to: StringName, kinds: Array[StringName] = []) -> PackedVector2Array`; `func route_length(from: StringName, to: StringName, kinds: Array[StringName] = []) -> float`.
  - A junction exists only where a road declares a `join` with another. Its place is where the two game lines cross, or, for a road that ends at another, where its end comes within 15 m of the other's line. A declared join whose roads neither cross nor come within 15 m is reported by `unjoined_crossings()` with `at` unset. A crossing with a declared `pass`, or inside a bridge or tunnel span of either road, is not a junction and is not listed. A profile follows the ground, except: a `y_overrides` point is fixed; a bridge or tunnel span runs straight between the heights at its two ends. A routable anchor joins the graph at the nearest point of any road within 150 m of it, and is unreachable otherwise.
  - `class_name BuiltMap` (fields only): `data: MapData`, `ref: MapReference`, `warp: MapWarp`, `heights: MapHeights`, `roads: MapRoads`, `anchors_game: Dictionary` (id to `Vector2`), `areas_game: Dictionary` (id to `PackedVector2Array`), `rivers_game: Dictionary` (id to `Array[PackedVector2Array]`), `extent: Rect2`.
  - `class_name MapBuild`; `static func build(dir: String, with_heights: bool = true) -> BuiltMap` (returns a map whose `data.errors` is non-empty when the file is bad, and builds nothing further; without heights every profile is flat, which is all `fit` needs).

- [ ] **Step 1: Write the failing tests.**
  - `test_a_390_m_main_street_takes_30_s`: `drive_time` is 30.0 within 0.1.
  - `test_the_quickest_route_takes_the_parkway_and_the_main_street_only_route_does_not`: on the small map the all-kinds time is shorter than the `[&"main"]` time, and the second route's points all lie on main streets.
  - `test_no_route_is_infinite_and_does_not_crash`: an anchor 500 m from any road gives `INF` and an empty route.
  - `test_two_roads_that_cross_with_nothing_declared_are_listed`, `test_a_declared_join_makes_a_junction_at_the_crossing`, `test_a_road_ending_12_m_from_another_joins_it_when_declared`, `test_a_declared_join_that_never_meets_is_listed`, `test_a_declared_pass_is_neither_a_junction_nor_listed`, `test_a_bridge_over_a_road_is_not_listed`.
  - `test_a_route_cannot_turn_at_a_pass`: two roads that cross with a `pass` and are joined nowhere else give `INF` between them.
  - `test_a_road_up_a_10_percent_slope_reports_10_percent` (within 0.5).
  - `test_a_bridge_span_is_straight_between_its_ends`: over a valley 30 m deep, the profile on the span never drops more than 0.1 m below the line between its ends.
  - `test_a_y_override_is_honoured_at_its_point`.
  - `test_tightest_radius_of_a_quarter_circle_of_radius_80_is_80` (within 4).
  - `test_length_by_kind_adds_up_to_the_total`.
  - `test_build_of_the_small_map_has_every_anchor_area_and_river`, `test_build_stops_at_a_bad_file_and_keeps_the_errors`.
- [ ] **Step 2:** Run both scripts; expect failures.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run; expect all to pass.
- [ ] **Step 5:** Commit.

---

### Task 8: The checks and the command line

**Files:**
- Create: `game/src/map/map_checks.gd`, `game/src/tools/map_cli.gd`, `tools/map.sh`, `game/test/unit/test_map_checks.gd`

**Interfaces:**
- Consumes: `BuiltMap`.
- Produces:
  - `class_name MapChecks`; `static func run(built: BuiltMap, round: int) -> Array[Dictionary]`; each result `{id: StringName, state: "pass" | "fail" | "excepted" | "later", entries: PackedStringArray, message: String}`.
  - Check ids and what they mean, each from §8. Live in round 1 unless marked:
    - `well_formed`: `data.errors` is empty.
    - `places_present`: every A5 full neighborhood, named recognizable neighborhood and suburb is an area at its level; every reference neighborhood is a member of exactly one area.
    - `links_present`: every `links` entry exists, and its road or anchors join roads on both sides.
    - `reachable`: `drive_time(&"downtown_centre", centre)` is finite for every area's centre.
    - `slopes`: every road's `steepest_pct` is within its kind's cap.
    - `targets`: every target is met: `about_s` within 20 %; `min_s` and `max_s` inclusive. The Highland Park target (about 180 s) passes up to 216 s; from there to 240 s it needs a listed exception whose reason is "room"; above 240 s it fails whatever is listed.
    - `reach`: no anchor, road point or outline point is more than 7000 m from the origin.
    - `river_floor`: no river is narrower than 150 m inside `city_radius_real_m`.
    - `bearings`: each anchor more than 1500 m (real) from the Point has a game bearing within 15 degrees of its real one.
    - `touching`: areas whose members touch in the reference touch on the map (outlines within 5 m).
    - `no_folds`: `warp.folds(100.0)` is empty. This is how the order along each river bank is kept.
    - `room`: each full area's `main_street` runs at least 400 m inside its outline; the Downtown outline's farthest point is at least 500 m from the origin.
    - `crossings`: `roads.unjoined_crossings()` is empty: every place two roads cross is a declared join, a declared pass, or a bridge or tunnel.
    - `build_time`: the build took no more than 120 s.
    - `dry`: no road point lies in a river outside a bridge span.
    - `local_streets`, `landmarks_dry`: state `later` in round 1.
  - An `exceptions` entry turns a failing entry of that check into `excepted`; an exception that matches nothing is itself a `fail` of `well_formed`.
  - `bash tools/map.sh check [--dir <map dir>] [--round N]` prints one line per check and each failing or excepted entry; exit 0 when nothing is `fail`.
  - `bash tools/map.sh fit` prints the `city_factor` at which the Downtown to Highland Park main-street route takes 180 s, and the one at which it takes 240 s (bisection between 0.10 and 0.60, to 0.001), the time at the current factor, and each suburb target's time. It builds without heights and changes no file.
  - `bash tools/map.sh report` prints the measurements of §11: reach, road length by kind, the steepest stretch and tightest curve of each kind, every target's cruising and least time.
  - `tools/map.sh` finds Godot the way `tools/test.sh` does and runs `map_cli.gd` headless as a script.

- [ ] **Step 1: Write the failing tests.** One passing and one failing case per live check, each on a copy of the small map changed in code, asserting the state and that `entries` names the offender. Plus:
  - `test_a_target_with_no_route_fails_and_names_both_places`.
  - `test_an_exception_turns_a_failure_into_excepted_and_is_listed`.
  - `test_an_exception_that_matches_nothing_fails`.
  - `test_highland_park_at_230_s_passes_only_with_a_room_exception`, `test_highland_park_at_250_s_fails_even_with_one`.
  - `test_an_anchor_800_m_from_the_point_is_not_held_to_the_bearing_limit`.
  - `test_round_1_reports_local_streets_as_later`.
  - `test_the_small_map_passes_every_live_check`.
- [ ] **Step 2:** Run `bash tools/test.sh -gtest=res://test/unit/test_map_checks.gd`; expect failures.
- [ ] **Step 3:** Implement the checks, the script and `tools/map.sh`.
- [ ] **Step 4:** Run the tests; then `bash tools/map.sh check --dir game/test/fixtures/map_small`; expect every line `pass` or `later` and exit 0. Break one road's kind in a scratch copy and expect exit 1.
- [ ] **Step 5:** Commit.

---

### Task 9: The drawing

**Files:**
- Create: `game/src/tools/map_drawing.gd`, `game/test/unit/test_map_drawing.gd`
- Modify: `game/src/tools/map_cli.gd` (add `draw`)

**Interfaces:**
- Consumes: `BuiltMap`, `MapChecks.run`.
- Produces: `class_name MapDrawing`; `static func write_html(built: BuiltMap, checks: Array[Dictionary], path: String, round: int, date: String) -> Error`. `bash tools/map.sh draw --round N [--dir <map dir>] [--out <file>]` writes `docs/map/round-NN/map.html` by default.
- The page (§7), one file, everything inline:
  - height as shading (an inline image made from `heights.grid()`) and contour lines every 10 m;
  - rivers; roads coloured by kind, bridges and tunnels marked; area outlines with names, the level shown; inclines; a 500 m grid lettered A, B, C across and numbered down; a scale bar; the date and the round; the check summary, with every failed or excepted entry in words;
  - pan (drag) and zoom (wheel, and buttons); a switch for each layer;
  - click two named places: the route is drawn, with its cruising time and its least possible time, both labelled; a click picks the nearest routable anchor;
  - shift-click drops a numbered note with a text box; a list of notes; a button that copies all notes as plain text, each with its number, grid square and the nearest named place;
  - a legend, and one line of instructions a first-time reader can follow.
- Times and routes for every pair of routable anchors come from `MapRoads`; the page holds them as data and works none out.

- [ ] **Step 1: Write the failing tests** (on the small map; the page is read back as text).
  - `test_the_page_loads_nothing_from_outside`: no `src=` or `href=` begins with `http` or `//`, and there is no `fetch(` or `XMLHttpRequest`.
  - `test_every_layer_has_a_switch`: ids `layer-heights`, `layer-contours`, `layer-rivers`, `layer-roads`, `layer-areas`, `layer-grid`, `layer-notes`.
  - `test_every_area_and_road_name_is_in_the_page`.
  - `test_the_embedded_time_between_two_places_equals_the_road_graph's`: for three pairs, the embedded seconds equal `drive_time` within 0.1, and the least time equals `route_length / 58.34` within 0.1.
  - `test_a_pair_with_no_route_is_embedded_as_no_route`.
  - `test_notes_are_written_as_text_not_markup`: the page's script sets note text through `textContent` or an escaping function, and never through `innerHTML` with note text.
  - `test_the_round_and_date_are_shown`, `test_failed_checks_are_listed_in_words`.
  - `test_writing_twice_gives_the_same_bytes`.
- [ ] **Step 2:** Run `bash tools/test.sh -gtest=res://test/unit/test_map_drawing.gd`; expect failures.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** Run the tests; then `bash tools/map.sh draw --round 0 --dir game/test/fixtures/map_small --out artifacts/map_small.html`; expect the file, under 2 MB.
- [ ] **Step 5:** Commit. The implementer's report says plainly that the page was not opened in a browser; the controller does that in Task 12.

---

### Task 10: Round 1 content, part one: the ground

**Files:**
- Create: `game/data/map/map.json`, `game/data/map/areas.json`, `game/data/map/rivers.json`, `game/data/map/heights.json`, `game/data/names.json`, `game/test/unit/test_map_round1.gd`
- Create (empty list for now): `game/data/map/roads.json`

**Interfaces:**
- Consumes: the reference table (Task 3) and the tools (Tasks 4 to 9).
- Produces: the map file's origin, river level, condensing settings, anchors, areas and rivers. Ids later tasks rely on: the Downtown area is `downtown`; every area has one routable centre anchor named `<area id>_centre`, so drives start at `downtown_centre`; `highland_park_entrance` is a routable anchor at the park's entrance.

**What to author**
- `origin`: the tip of the Point, read from the river polygons in the reference (the meeting of the Allegheny and Monongahela banks), with its source. `river_level_real_m`: the reference height on the river at the origin.
- Areas, from A5: the fourteen full neighborhoods; the recognizable ones A5 names; every remaining reference neighborhood, alone or grouped with neighbors that touch it (§6); the suburbs of A5 at level `suburb`. A full neighborhood made of several official ones (Lawrenceville, Oakland, Squirrel Hill) lists them all as members and shows the name A5 uses. Every area names its `main_street` by the id the road will have in Task 11.
- One centre anchor per area, at the reference centroid, `ref` set to the reference id.
- `condense`: a first setting with the centre band covering Downtown, the North Shore, the lower North Side, the Strip, Station Square and the South Side Flats (§5.1), and one sector for each direction a suburb lies in, its `city_radius_real_m` read from how far the city's neighborhoods reach on that bearing. Final values are fitted in Task 11.
- Before authoring, print the official neighborhood names from the reference and put in the task report how each name A5 uses maps onto them (the Mexican War Streets, Deutschtown, Station Square, Uptown and the Hill District are not all official names). Where an A5 place is only part of an official neighborhood, the area is that neighborhood and shows the name A5 uses.
- Rivers: the three, by reference id.
- `names.json`: the parody names of A7, each `{id, real_kind, name, status: "owner" | "candidate"}`. The University of Picksburg and Bony Melon are `owner`.
- `heights.json`: empty unless a check requires an edit; each edit carries its reason.

- [ ] **Step 1: Write the failing tests** (`test_map_round1.gd`, on `res://data/map`).
  - `test_the_map_file_loads_with_no_errors`.
  - `test_every_anchor_names_a_reference_row_or_a_reason`.
  - `test_the_fourteen_full_neighborhoods_are_full_areas`: by the names A5 uses.
  - `test_every_suburb_of_a5_is_an_area`.
  - `test_every_official_neighborhood_is_in_exactly_one_area`.
  - `test_a_grouped_area_holds_only_neighborhoods_that_touch`.
  - `test_the_origin_is_on_a_river_bank`: within 30 m (real) of a river polygon.
  - `test_names_file_holds_the_two_owner_names`.
- [ ] **Step 2:** Run; expect failures.
- [ ] **Step 3:** Author the files.
- [ ] **Step 4:** Run the tests; then `bash tools/map.sh check`. Expect `well_formed`, `places_present`, `touching`, `no_folds`, `reach`, `river_floor` and `bearings` to pass; the road checks will fail until Task 11 and that is expected here.
- [ ] **Step 5:** `bash tools/map.sh draw --round 1 --out artifacts/round1_ground.html`; report its size and the list of grouped areas.
- [ ] **Step 6:** Commit.

---

### Task 11: Round 1 content, part two: the roads

**Files:**
- Modify: `game/data/map/roads.json`, `game/data/map/map.json` (anchors for crossings, `links`, `targets`, fitted `condense`, any `exceptions`), `game/data/map/heights.json`, `tools/mapref/road_list.json` and the reference table if a needed road is missing, `game/test/unit/test_map_round1.gd`

**Interfaces:**
- Consumes: Task 10's file; `bash tools/map.sh fit`, `check`, `report`.
- Produces: every round 1 road, crossing and target; a map on which every live check is `pass` or a listed exception.

**What to author**
- Roads, each from its reference line with `source` set to the reference id: the parkways (Parkway East, Parkway West, the interstates that join them, Route 28); the boulevards (Bigelow, McKnight Road, Boulevard of the Allies, Saw Mill Run, and any other fast road a route needs); the main streets (Fifth, Forbes, Penn, Butler, Carson, West Liberty, and each area's `main_street`); ramps where a parkway meets a street. Roads that meet declare a `join`; a parkway meets a street only at a join marked `interchange`; everywhere else that two roads cross, one declares a `pass`. Bridges take the names in Global Constraints.
- Bridges and tunnels as spans with their `link` ids: the Fort Pitt and Liberty tunnels, the Squirrel Hill Tunnel, the Fort Pitt and Fort Duquesne bridges, the Three Sisters, Smithfield, Birmingham, Hot Metal, Highland Park, Liberty, and the bridge to Homestead. Each end is an anchor whose `ref` is the Wikidata row; an end's exact position is where the road line meets the river bank.
- Both inclines, each as two anchors and a `links` entry of kind `incline`.
- `links`: everything under A5 "Links that must exist", and the crossings the suburbs need.
- `targets`: `downtown_centre` to `highland_park_entrance`, kinds `main` only, `about_s` 180, `max_s` 240; each near suburb `min_s` 60, `max_s` 240; each far suburb `min_s` 240, `max_s` 360 (§5.3).
- Fit `city_factor` with `bash tools/map.sh fit`, then each sector's `outer_factor` so its suburbs meet their targets and nothing passes 7000 m. A suburb is never moved by hand to meet a drive time.
- **When the rules pull against each other, in this order (§5.1).**
  - A suburb whose target cannot be met without passing 7000 m or folding the map keeps its position; its target is reported as moved, with the time it has.
  - A full neighborhood whose main street is under 400 m: first raise `city_factor`, as far as keeps Highland Park at or under 240 s; then choose a longer real street as its `main_street`; only then list a `room` exception with its length.
- Where a road breaks its slope cap: re-route it, give it a `y_overrides` cut or fill, or lower the hill, and record which and why. Where that cannot be done, add an exception with its reason; do not change a cap.

- [ ] **Step 1: Write the failing tests** (added to `test_map_round1.gd`).
  - `test_every_link_of_a5_is_listed`: by name, against a list written out in the test from A5.
  - `test_every_road_names_its_reference_line`.
  - `test_every_live_check_passes_or_is_a_listed_exception`: `MapChecks.run(built, 1)` has no `fail`.
  - `test_highland_park_by_main_streets_is_within_its_target`.
  - `test_the_quicker_way_round_to_highland_park_exists`: the all-kinds time is finite and no longer than the main-street time.
  - `test_nothing_is_farther_than_7_km`.
- [ ] **Step 2:** Run; expect failures.
- [ ] **Step 3:** Author, running `bash tools/map.sh check` as you go.
- [ ] **Step 4:** Run `bash tools/test.sh` (the whole suite) and `bash tools/map.sh check`; expect no failure and exit 0.
- [ ] **Step 5:** `bash tools/map.sh report > artifacts/round1_report.txt`. In the task report list: the fitted factors; every hand move with its reason; every exception; every grouped area; every target with its two times; the steepest stretch and tightest curve of each road kind.
- [ ] **Step 6:** Commit.

---

### Task 12: Round 1 goes to the owner (controller)

**Files:**
- Create: `docs/map/round-01/map.html`, `docs/map/round-01/changes.md`, `docs/stage2a-markup.md`

- [ ] **Step 1:** `bash tools/map.sh draw --round 1`.
- [ ] **Step 2:** Open the page in the browser pane and exercise it: pan, zoom, each layer switch, two-place route with both times, a note containing `<b>"x"</b>` and a line break, the copy button. Read the console for errors. If the pane cannot reach a local file, serve the folder from a local static server; if it still cannot be exercised, say so to the owner.
- [ ] **Step 3:** Compare the drawing with a real map for the things a wrong reference join would break: each bridge lands on both banks it should; each tunnel comes out on the right side of its hill; the Parkways leave Downtown in the right directions; the inclines climb Mount Washington; no neighborhood is across a river from where it belongs. Fix through the map file and re-run Task 11's checks, or list what is doubtful for the owner.
- [ ] **Step 4:** Write `docs/map/round-01/changes.md`: what the drawing shows; the calls the owner is asked to judge (§10 round 1 questions; the river floor; the halved hills; the enlarged centre; which neighborhoods were grouped; how the names A5 uses map onto the official neighborhoods; the bridge names used); every exception and every target that moved, in plain words.
- [ ] **Step 5:** Start `docs/stage2a-markup.md` with a round 1 heading, ready for the owner's words and what changed.
- [ ] **Step 6:** Commit. Send the page and the change list to the owner with the short list of questions only a local can answer.

---

## Spec coverage

| Spec | Where |
|---|---|
| §2 steps 1 to 4 (open, pan and zoom, layers, two-place time, notes, copy) | Task 9; exercised in Task 12 |
| §2 steps 5 and 6 (corrected drawing with a change list; repeat) | Task 12 for round 1; later rounds are planned from the mark-up |
| §5.1 origin, bands, hand moves, order of priority, river floor, reach | Tasks 5, 8, 10, 11 |
| §5.1 limits: bearings, touching, order along banks | Task 8 (`bearings`, `touching`, `no_folds`) |
| §5.2 halved heights, caps, where a street cannot make its height | Tasks 6, 7, 8, 11 |
| §5.3 targets, cruising speeds, two figures, tolerance, scale-setting route | Tasks 7, 8, 9, 11 |
| §6 anchors with real figures and sources; rivers; heights; roads; inclines; areas; links | Tasks 3, 4, 10, 11 |
| §6 landmarks, notable steps, local-street patterns, pinned local streets | Round 2 |
| §6 names file | Task 10 |
| §7 the page | Task 9 |
| §8 checks | Task 8; `local_streets` and `landmarks_dry` report `later` until round 2 |
| §9 sources, the owner's yes, credits | Task 1 |
| §10 round 1 and the mark-up log | Task 12 |
| §10 round 2, "done when", §11 the record for 2b | Round 2 plan; `map.sh report` already prints §11's measurements |
| §11a | Global Constraints; Tasks 5, 6, 8, 9 |
| Stage 1's rule: read the spec's lists against the plan | This table |
