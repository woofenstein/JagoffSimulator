# Stage 2a, Round 3: The Owner's Notes and the Side Streets — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Put the owner's round 2 notes on the map, fill every neighborhood with side streets, and end with the round 3 drawing in the owner's hands.

**Architecture:** The notes are entries of the map file, as before. The side streets are a layer of their own, `MapStreets`: a few dozen real streets by name, and round them a pattern grown outward from the hand-drawn roads. The layer makes its own junctions, is never written into the map file, and takes no part in drive times.

**Tech Stack:** Godot 4.7.2 (GDScript, statically typed, headless), GUT 9.7.1, Python 3.10 standard library, bash, node for `try_page.mjs`. No new download.

**Spec:** `docs/superpowers/specs/2026-12-26-stage2a-flat-map-design.md` (§n; its §11a "Calls made for round 3" binds here). Parent: `docs/superpowers/specs/2026-12-24-jagoff-simulator-design.md` (A-n). The owner's words: `docs/stage2a-markup.md`, Round 2.

**Scope:** Round 4 takes a landmark for every neighborhood, the main roads that stop short, room between roads that pass over each other, sharp parkway curves, and the record for stage 2b.

## Global Constraints

- The Global Constraints of `docs/superpowers/plans/2026-12-28-stage2a-round2-notes-and-gaps.md` all bind, with the changes below. **No download at all in this plan.**
- Standing facts about the code: `.superpowers/sdd/2026-12-26-stage2a-round1-flat-map/project-notes.md`, and the rulings in `docs/stage2a-round2-decisions.md`. Where they and this plan disagree, this plan wins.
- Nothing is placed from memory. A hand placement's `source` begins `hand: the owner's round 2 note N`, and says what it was placed by.
- The 12 listed drives keep their times to 0.001 s, unless a task says otherwise. Highland Park by main streets has 0.06 s to spare under its listed limit.
- Cars never use a trail, a path or steps.
- No real brand, team, institution or modern person appears in a name, an id, a `source` or the page. The Census has streets by the river named for ballplayers and a team owner: none of those is used, also not to say where something stands.
- Tests: run parts that do not depend on each other at the same time (Task 1). Never run fewer.
- Branch `stage2a-flat-map`. No push, no merge. The pages of rounds 1 and 2 are not touched.

**What the owner's notes overturn from round 2**

| Was | Now |
|---|---|
| Ruling and test: a trail joins no street | A trail joins a street only at a trailhead or an access path (Task 4) |
| The trail's name, "Great Allegheny Passage" | The names file's `passage`: "GASP Trail" (Task 3) |
| Lake Drive's north end is a dead end, and its `source` says so | It goes on to North Negley Avenue (Task 2) |
| No road drawn by hand for a note is over 60 m; none off its row over 100 m but those listed | Two more listed by id, with their metres: Lake Drive's link (about 600 m real) and Bunkerhill Street's west end (about 220 m) (Task 2) |

## Review Focus

1. A side street becomes a shortcut, or a neighborhood's centre attaches to one, and approved drive times move. (Task 7)
2. Slivers: side streets a few metres apart, stubs, or junctions every few metres where a pattern meets a bent main street or two neighborhoods meet. (Tasks 6 and 7)
3. Side streets running through a park, the zoo, a stadium, a river, a cemetery, or over a parkway. (Task 7)
4. The page is slow to pan, or its names drown, with thousands of lines on it. (Task 10)
5. A trailhead's join pulls a street down to the trail's level and cuts it into the bank. (Task 4)

## File Structure

| Path | Change |
|---|---|
| `tools/test.sh` | `--jobs N` |
| `tools/mapref/extract.py`, `road_list.json`, `tests/` | `pins`, `steps`, `patterns`; `road:bunkerhill-st` |
| `game/data/map/reference/pins.json`, `patterns.json` | New. Old rows byte-identical |
| `game/data/map/roads.json`, `map.json`, `grounds.json`, `landmarks.json`, `game/data/names.json` | The notes |
| `game/src/map/map_data.gd`, `map_ground_checks.gd` | `parody` on a road; `streets` on an area; ground `cover` and `paths_m`; landmark kinds `stadium`, `trailhead`, with a `footprint_m` |
| `game/src/map/map_roads.gd` | `BIKE_KINDS` |
| `game/src/map/map_street_field.gd` | New: which way streets run at a place |
| `game/src/map/map_streets.gd` | New: the layer |
| `game/src/map/map_street_checks.gd` | New: `local_streets` |
| `game/src/map/map_cover.gd` | New: woods and open ground of a park |
| `game/src/map/map_build.gd`, `built_map.gd`, `map_checks.gd`, `game/src/tools/map_cli.gd` | Build, check and report them |
| `game/src/tools/map_page_data.gd`, `game/src/tools/map_page/*`, `tools/mappage/*` | Draw them |
| `game/test/unit/test_map_streets.gd`, `test_map_round3.gd` | New |
| `docs/map/round-03/` | The drawing and its change list |

---

### Task 1: The test suite runs in parts at the same time

**Files:** Modify `tools/test.sh`.

- [ ] **Step 1:** `bash tools/test.sh --jobs N` imports once, checks the hook once, then runs the test scripts in N headless Godots at the same time, one script at a time each, longest first. It prints each part's totals, then the sum of scripts, tests and asserts. Exit 1 when any part fails, hangs, skips a script or holds a test that asserts nothing. Without `--jobs` it does what it does today.
- [ ] **Step 2:** Find the tests that write to one place (`user://`, a fixed file, `game/data/`) and run those scripts one after another in one part. List them in the script.
- [ ] **Step 3:** Run both ways once. Expected: the same scripts, tests and asserts (1180 tests on today's tree). Then break one test on a scratch copy: exit 1. Give both times in the report; the default for later tasks is the N that was quickest, at most 6.
- [ ] **Step 4:** Commit.

### Task 2: Notes 1 and 2, Lake Drive and Bunkerhill Street

**Files:** Modify `road_list.json`, the reference, `roads.json`; create `test_map_round3.gd`; modify `test_map_round1.gd` (lists of hand-drawn roads), `test_map_round2.gd` (Lake Drive's end).

- [ ] **Step 1, reference:** row `road:bunkerhill-st` (Census "Bunkerhill St", 528 m, from [40.4798, -79.919679] to [40.477967, -79.913987]).
- [ ] **Step 2, tests first:**
  - a car can drive Stanton Avenue > Lake Drive > North Negley Avenue without turning back;
  - Lake Drive's link stays 8 m or more (game) from the zoo's outline, and inside Highland Park or within 30 m (real) of it;
  - a car can drive from the north end of North Negley Avenue to the north end of North Highland Avenue by Bunkerhill Street alone;
  - both are `local`. The Highland Park drive is listed for `main` streets only, so it stays 231.541 s though Bunkerhill Street ends at its anchor. The other 11 have no such limit and none goes near: the same to 0.001 s. Drives the page works out between other places may get shorter: list those that change by more than 5 s.
- [ ] **Step 3, entries:** `lake_dr_west`, named "Lake Drive", kind `local`, by hand from the north end of `lake_dr` round the east and south of the zoo to the north end of `north_negley_ave`. No Census street runs there: the source says so. `bunkerhill_st`, named "Bunkerhill Street", kind `local`: by hand about 220 m from the north end of `north_negley_ave` to the row's west end, then the row to the place nearest the north end of `north_highland_ave` (44 m real from it), and by hand to that end. The three streets that meet at Negley's end share one place.
- [ ] **Step 4:** `lake_dr`'s source loses its dead end. `check --round 2` exit 0; the 12 drives compared. Commit.

### Task 3: Notes 3 to 6 and the trail's name

**Files:** Modify `map_data.gd`, `map_ground_checks.gd`, `map_build.gd`, `built_map.gd`, `grounds.json`, `landmarks.json`, `map.json`, `roads.json`, `names.json`; create `map_cover.gd`; tests in `test_map_data.gd`, `test_map_checks.gd`, `test_map_build.gd`, `test_map_round3.gd`.

**Produces:**
- A road, like a ground, has exactly one of `name` and `parody`.
- A ground of kind `park` has `cover`: `woods`, `mixed` or `open`, default `open`. `MapCover.make(ground, outline, heights) -> Array[PackedVector2Array]`: the open patches of a park, on a 20 m grid. `mixed` opens the flattest 40 % of its ground, `woods` the flattest 8 %, `open` all of it. A patch under 0.15 ha is left as woods. `BuiltMap.open_ground: Dictionary` (ground id -> rings).
- Landmark kinds `stadium` and `trailhead`, each with `footprint_m: [long, wide]` and `bearing_deg` in metres of the game. A stadium keeps 6 m clear of every road's line; that joins `landmarks_dry`'s findings.

- [ ] **Note 3:** ground `schenley_park` from `lm:schenley-park`, cover `mixed`.
- [ ] **Note 4:** ground `frick_park` from `lm:frick-park`, cover `woods`. The note's words say Schenley, but it was dropped at Frick Park. Its paths are Task 9.
- [ ] **Also:** ground `riverview_park` from `lm:riverview-park`, cover `woods`; `highland_park` cover `mixed`. A park that is a ground now is no longer also a diamond.
- [ ] **Note 5:** landmark `ballpark`, kind `stadium`, parody id `ballpark`: on the North Shore, west of Federal Street, south of West General Robinson Street, north of the river, in square Q16 or within 60 m of it. Footprint 90 by 85 m, height 30.
- [ ] **Note 6:** landmark `football_stadium`, kind `stadium`, parody id `football_stadium`: between Allegheny Avenue's south end, Reedsdale Street and North Shore Drive, near real [40.4467, -80.0158], in square P16 or within 60 m of it. Footprint 110 by 85 m, height 40.
- [ ] Both footprints are placeholders at about half the real size, as the centre is drawn. If one does not fit clear of the roads, shrink it and report the figure.
- [ ] **Names:** `football_stadium`: "Catsup Field", status `candidate`, second candidate "Accursed Stadium". `passage`: "GASP Trail", `full_name` "Great Allegheny Scenic Passage", status `owner`. Both Passage entries take `parody: "passage"`. "Hot Metal Bridge (trail)" and "Riverton Bridge" stay. The trail ends where it did: a test holds its last point.
- [ ] **Tests:** each park is on land and of its cover; the open share of Schenley is 30 to 45 % of its ground in two patches or more; no shown name of the map holds "Great Allegheny Passage"; each stadium is in its square's reach, dry and clear of roads.
- [ ] `check --round 2` exit 0. Commit after each note.

### Task 4: Getting on the trails

**Files:** Modify `roads.json`, `landmarks.json`, `map_roads.gd` (`BIKE_KINDS`), `test_map_round1.gd`, `test_map_round2.gd`, `test_map_round3.gd`.

**Produces:** `const MapRoads.BIKE_KINDS`: every kind but `parkway` and `ramp`. Roads of kind `trail` whose id ends `_access`: a path from a trail to a street.

- [ ] **Step 1:** Print, for each trail, every place where a `main`, `local` or `steep` street comes within 80 m of it, with both heights. The trail lies at about 3.5 m and most riverside streets at 7 to 15 m, so a direct join would drag the street down. An access path is as long as it needs to keep within 10 %.
- [ ] **Step 2:** Four trailheads, two a trail: 31st Street (level with the trail) and one nearer Downtown on the Strip Bike Trail; one on the South Side by the Hot Metal Bridge and one at Homestead on the GASP Trail. If one cannot be reached within 10 % and a 6 m cut, take the nearest place that can, and say so. Each is a landmark `trailhead`, named "<place> trailhead", with a parking lot of 20 by 30 m beside the street, clear of it, dry, and an access path.
- [ ] **Step 3:** At most four more access paths, with no lot, two a trail: where the longest stretches without a way in come nearest a street. In `test_map_round1.gd` the `_access` roads get a rule of their own: drawn by hand, a source that begins `hand: the owner's round 2 message, a way onto`, 150 m (real) or shorter, one end on a trail and one on a street. The rules for the trails along the bank stay as they are.
- [ ] **Step 4, tests:**
  - every junction of a trail is with a trail, and every junction of an access path with a street is level within 0.5 m (this replaces "a trail joins no street");
  - no street's steepest slope or deepest cut changes by more than 0.1 because of an access path;
  - no car route holds a trail; the 12 drives are the same;
  - with `BIKE_KINDS` a rider goes from the middle of Lawrenceville to Homestead and uses both trails;
  - every trailhead's lot is within 40 m of a street a car can use.
- [ ] Commit.

### Task 5: The reference table gains the side streets' facts

**Files:** Modify `extract.py`, `road_list.json`, `tests/`; new `pins.json`, `patterns.json`; `map_reference.gd`, `test_map_reference.gd`.

**Produces:**
- `patterns.json`: for each of the 90 neighborhoods and the 12 suburbs' municipalities, by member id as `areas.json` lists them (every area has members), `{"id": "pt:<name>", "of": "nb:..." or "mu:...", "bearing_deg", "share", "km"}`. The bearing is the one, from 0 to 90 degrees, that most street length runs along or across, measured from Census streets of class `S1400` by length in 5-degree steps, two neighbouring steps taken together; `share` is that length over the whole.
- `pins.json`: `{"id": "pin:<slug>", "of", "name", "kind": "street"|"steps"|"drive", "line"}`.
- `MapReference.pattern(id) -> Dictionary` and `pins() -> Array[Dictionary]`.

- [ ] **Step 1, tests first:** Manchester 75 to 80 degrees, share 0.9 or more; the Strip District 50 to 55, 0.8 or more; Mount Washington's share under 0.4; every old row byte-identical; two runs byte-identical.
- [ ] **Step 2, pins of the full neighborhoods**, in order of preference. The names are Census names, shown in full words. Chosen so that they lie about a block apart in the game: 44th, 45th and 46th Street come out 22 m apart there, so only some of a run of streets can be drawn. A pin is skipped as already drawn only where its line lies on a road of the map, never for its name: the map has another "Main Street".

| Neighborhood | Streets |
|---|---|
| Downtown | Fort Duquesne Blvd, Wood St, Stanwix St, 3rd Ave, 1st Ave |
| Strip District | Smallman St, Railroad St |
| Lawrenceville | 44th St, 38th St, Main St, 46th St, 36th St, McCandless Ave |
| Oakland | Atwood St, N Craig St, S Bouquet St, Semple St, Dawson St |
| Shadyside | Ellsworth Ave, Howe St, Morewood Ave, Bayard St |
| Squirrel Hill | Shady Ave, Wightman St, Beacon St, Northumberland St, Wilkins Ave, Darlington Rd, Aylesboro Ave |
| Bloomfield | S Millvale Ave, Friendship Ave, S Pacific Ave, S Winebiddle St |
| East Liberty | Broad St, N Beatty St, Collins Ave |
| North Shore | W General Robinson St, Reedsdale St, Isabella St |
| Mexican War Streets | Buena Vista St, Monterey St, Arch St, Jacksonia St |
| Deutschtown | Tripoli St, Suismon St, Middle St |
| Mount Washington | Virginia Ave, Boggs Ave, Southern Ave, Woodruff St |
| South Side Flats | Sarah St, Sidney St, S 18th St, Mary St |
| Highland Park | N Euclid Ave, Jackson St, Sheridan Ave, Hampton St |

- [ ] **Step 3, the rest:** for every other city neighborhood, its two longest named streets the map does not draw. Not an alley ("Way"), a busway, a tunnel, a bridge or a ramp. A name that may be a modern person's is left out, and listed in the report.
- [ ] **Step 4, drives and steps:** park drives of Schenley Park (Overlook Dr, Panther Hollow Rd, E and W Circuit Rd, Schenley Dr, Greenfield Rd). City steps: every named row of class `S1720` inside the city 60 m or longer.
- [ ] Commit.

### Task 6: Laying side streets, on made-up ground

**Files:** Create `map_street_field.gd`, `map_streets.gd`, `test_map_streets.gd`; modify `map_data.gd`, `test_map_data.gd`.

**Produces:**

```gdscript
class_name MapStreets
class Street:
	var id: StringName          # "st:<area>:<n>", or the pin's id
	var kind: StringName        # &"local", &"steps", &"path"
	var name: String            # "" for all but a pin
	var area: StringName        # an area, or a ground for a path
	var line: PackedVector2Array
	var heights: PackedFloat32Array   # one for each point of line
class Join:
	var street: int             # index in streets
	var street_m: float
	var with_road: StringName   # a hand-drawn road, or &""
	var with_street: int        # or -1
	var with_m: float
class Ground:                   # what one laying needs to know; Task 9 lays park paths with it
	var outlines: Array[PackedVector2Array]
	var keep_out: Array[PackedVector2Array]
	var seeds: Array[PackedVector2Array]
	var block: Vector2          # length, depth
	var field: MapStreetField
	var most_pct: float
var streets: Array[Street]
var joins: Array[Join]
static func lay(ground: Ground) -> Array[PackedVector2Array]
static func make(map: BuiltMap) -> MapStreets    # Task 7
func fill_of(area: StringName) -> float          # Task 8, 0 to 1
```

An area of the map file may have `streets: {"bearing_deg": <0 to 90>, "block_m": [long, deep]}`, either or both. What it gives wins over the measured figures: this is where an owner's "that grid runs the wrong way" goes.

**Which way streets run** (`MapStreetField.direction(p: Vector2) -> Vector2`; along or across, so a quarter turn is the same direction). Three pulls, blended by weight on four times the angle:
- the bearing of the neighborhood (the member, inside a grouped area) that `p` is in, from the map file or `patterns.json`, turned as the warp turns it there, weight `share` (1 when it is given by hand);
- the nearest hand-drawn road that is no parkway, ramp or trail, weight 2 at its line falling to 0 at 80 m;
- the line along the hillside, weight 0 where the ground slopes 10 % or less, rising to 2 at 25 %.

**How they are laid.** The pattern grows outward from hand-drawn roads and pins, never from a grid laid over the outline: cross streets set out at right angles from them at the block's length, then streets along at the block's depth, each following the field until it meets something.

| Level | Block, length by depth |
|---|---|
| Full | 100 by 70 m |
| Recognizable | 120 by 80 m |
| Suburb | 140 by 100 m, and only within 250 m of the suburb's hand-drawn roads |

- [ ] **Step 1, tests on made-up ground** (tables in code):
  - flat ground, share 1.0, one straight main street: streets run within 2 degrees of the bearing, blocks are within 15 % of their size;
  - the same with a bearing and a block size given by hand: those win;
  - a hillside of 20 %: the long streets keep within 20 degrees of the hillside's line;
  - a main street that bends 30 degrees, and two outlines with bearings 40 degrees apart that share an edge: no two streets run within 30 m of each other for more than 40 m, no two junctions on one road or street are nearer than 25 m, and no street with a free end is under 40 m;
  - the same ground laid twice gives the same streets.
- [ ] **Step 2:** `MapStreetField`, then `lay`. Commit each.
- [ ] **Step 3, pictures:** a script in the scratchpad lays the South Side Flats, Bloomfield, the Mexican War Streets, Squirrel Hill, Beechview and Mount Washington on the real map and draws each as a PNG in `artifacts/round3_look/`. The controller looks at them before Task 7 starts. Wanted: straight even blocks in the first three, bent streets along the hills in the last two. The block sizes and weights may be changed by up to a third; report each change.

### Task 7: Side streets on the real map

**Files:** Modify `map_streets.gd`, `map_build.gd`, `built_map.gd`; extend `test_map_streets.gd`.

**Produces:** `MapBuild.build(dir, with_heights = true, with_streets = false)`, and the same last argument on `build_from`; `BuiltMap.streets: MapStreets`, null without it, so that no test pays for the layer unless it asks. `MapRoads` and `MapGraph` do not know of it. `MapStreets.left_out: Array[Dictionary]` (`id, name, area, why`).

- [ ] **Step 1, pins first, in their order.** A pin keeps 40 m from any road or pin it runs beside for more than 40 m. It may be moved sideways up to 15 m to do so. One that still does not fit is left out and listed. Where one name is in several pieces, the pieces in the area are one line if the gaps are under 60 m (real), else the longest.
- [ ] **Step 2, then the pattern,** area by area in the order of `areas.json`.
- [ ] **Step 3, rules held on the real map,** each its own test:
  - each street is inside its area, dry, and out of every ground, landmark footprint and trailhead lot;
  - none meets or crosses a parkway or ramp, but where the parkway is in a tunnel;
  - every street can be reached from a hand-drawn road, counting joins only;
  - the spacing, junction and free-end rules of Task 6 hold on every area, across the edges of areas too;
  - between two joins a street runs at one slope, no more than 25 %, and no more than 6 m above or below the ground. A block that breaks this is left out and kept in `left_out` for Task 9. A pin may have 35 %;
  - at a join, both have the same height within 0.1 m;
  - no street crosses another, or a road, without a join.
- [ ] **Step 4, the drives:** the 12 listed drives, and all of the page's drives between places, are the same to 0.001 s with and without the layer. No anchor stands on a side street.
- [ ] **Step 5:** Report streets, metres and pins left out for each area, and the seconds the layer adds. Commit in steps.

### Task 8: The check and the report

**Files:** Create `map_street_checks.gd`; modify `map_streets.gd` (`fill_of`), `map_checks.gd`, `map_cli.gd`, `test_map_checks.gd`.

- [ ] **Step 1:** `fill_of(area)` is the share of an area's usable ground (dry, outside grounds, slope 25 % or less; in a suburb within 250 m of its hand-drawn roads) that lies within 60 m of a road or street.
- [ ] **Step 2:** The check `local_streets`, live from round 3: a full neighborhood needs 0.9, any other 0.75. An entry names the area and its figure; exceptions as for every check. A map built without the layer fails it in plain words. Tests: an area with no streets fails, one over the line passes, an exception holds at its limit and stops holding past it.
- [ ] **Step 3:** `tools/map.sh` builds with the layer. The report gives streets, metres and fill for each area, and each pin left out with why.
- [ ] **Step 4:** `check --round 3` exit 0, `build_time` with the layer included. Commit.

### Task 9: City steps and park paths

**Files:** Modify `map_streets.gd`, `map_data.gd`, `grounds.json`; extend `test_map_streets.gd`, `test_map_round3.gd`.

- [ ] **Steps from the Census:** each `steps` pin, joined to the nearest street or road at both ends, 40 m away at the most. One that cannot be is left out and reported.
- [ ] **Steps made by the rule:** a block Task 7 left out for slope between 25 % and 100 %, 30 to 100 m long, with a join at both ends, becomes steps. No more than three in an area, the steepest first.
- [ ] **Paths:** a ground may have `paths_m`, the space between paths: Frick Park 60, Schenley Park 90, Riverview Park 80, Highland Park 90. Laid by `MapStreets.lay` with the hillside's pull at 3 and no bearing, slope cap 15 %, inside the ground, joined to the streets at its edge. Kind `path`: for feet and bikes. Schenley's `drive` pins are laid first, as streets.
- [ ] **Tests:** Frick Park has 1.5 km of paths or more, in one piece, with three ways in or more; no path or steps carries a car; steps rise 25 % or more; a path crosses a road only at a join.
- [ ] Commit.

### Task 10: The page draws them

**Files:** Modify `map_page_data.gd`, `map_page_words.gd`, `game/src/tools/map_page/*`, `stand_in.mjs`, `try_page.mjs`, `test_map_drawing.gd`.

- [ ] **Step 1:** Side streets as thin pale lines under every hand-drawn road: faint at "Whole map", full once zoomed in twice. Steps as a row of short ticks. Paths as fine dots. Woods a deeper green with open ground lighter inside it. A stadium as its footprint with its name, named before any other landmark. A trailhead as a "P" mark. Each in the legend in plain words. Schenley, Frick and Riverview Parks lose their diamonds.
- [ ] **Step 2:** Two switches: "Side streets" and "City steps and park paths", both on.
- [ ] **Step 3:** Names of pins show only when zoomed in, and give way to every name shown today. All round 2 checks of names hold in the four windows.
- [ ] **Step 4:** A drive's click never picks a side street. A note names a side street that has a name within 25 m of it ("near Sarah Street").
- [ ] **Step 5, speed and size:** the page is 6 MB at the most. In the built-in browser at 1366x768, in a fresh tab (the owner's two map tabs are left alone, and the notes store is left empty), a redraw while panning takes 33 ms at the most at "Whole map" and zoomed in, measured over 60 redraws; lines outside the window are not drawn. The search for a name already shown is measured again, as round 2 asked.
- [ ] **Step 6:** `try_page.mjs` holds on both maps, with a new check for each step above. Look at it at 1366x768 and 375x812. Commit.

### Task 11: The round 3 drawing (controller)

After the whole-branch review and its fixes.

- [ ] **Step 1:** `bash tools/map.sh draw --round 3`; `try_page.mjs` on it.
- [ ] **Step 2:** In the built-in browser, in a fresh tab: each note found by eye; a drive, a note, each switch. Leave the notes store empty.
- [ ] **Step 3:** `docs/map/round-03/changes.md`: the owner's words with what was done for each; the side streets by name for each full neighborhood, and those that did not fit; how steps and paths were made; drive times; what is still wrong; the questions. Fill in the last column of `docs/stage2a-markup.md`. Write `docs/stage2a-round3-decisions.md`.
- [ ] **Step 4:** Note for 2b: every trail can be got on and off anywhere on foot or by bike, as the owner asked; the paths and trailheads are only the marked ways.
- [ ] **Step 5:** Commit. Send the page and the list.

---

## Spec coverage

| Source | Where |
|---|---|
| Owner's note 1, 2 | Task 2 |
| Owner's note 3, 4, 5, 6; the trail's end and name | Tasks 3, 9 |
| Owner: trails reached on foot or by bike; trailheads with parking | Task 4; "anywhere" is 2b's, Task 11 |
| Owner, round 1: more side streets | Tasks 5 to 8, 10 |
| §6 local-street patterns, pinned streets; §8 `local_streets` | Tasks 5 to 8 |
| §6 notable steps | Task 9 |
| `docs/map/round-02/changes.md`: Downtown's cross streets, parks as diamonds | Tasks 5, 3 |
| The same list: roads that stop short (Negley's south end, Bates Street, Beechwood Boulevard), roads on top of each other, sharp curves; one landmark a neighborhood; §11 the record for 2b | Round 4 |
| The same list: a drive through the cemetery; the Riverton Bridge drawn short | Left: the owner did not object |
