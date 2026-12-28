# Stage 2a, Round 2: The Owner's Notes and the Known Gaps — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Put the owner's eight notes and the gaps promised for round 2 on the map, and end with the round 2 drawing in the owner's hands.

**Architecture:** The reference table gains the new road lines, the cemetery's lanes, the reservoir and the missing outline pieces, all from files already downloaded. The map file gains two kinds of entry (grounds and landmarks) and one kind of road (trail) that cars never use. The page draws them; the checks hold them.

**Tech Stack:** Godot 4.7.2 (GDScript, statically typed, headless), GUT 9.7.1, Python 3.10 standard library, bash. No new download.

**Spec:** `docs/superpowers/specs/2026-12-26-stage2a-flat-map-design.md` (§n; its §11a "Calls made for round 2" binds here). Parent: `docs/superpowers/specs/2026-12-24-jagoff-simulator-design.md` (A-n). The owner's words: `docs/stage2a-markup.md`, Round 1, notes 1 to 8.

**Scope:** the notes, the gaps, and the landmarks the notes name. Round 3 takes the side-street patterns, the city steps, one landmark or more for every neighborhood, room between roads that pass over each other, and the record for stage 2b.

## Global Constraints

- The Global Constraints of `docs/superpowers/plans/2026-12-26-stage2a-round1-flat-map.md` (lines 15-41) all bind, but for its download list. **No download at all in this plan.**
- Standing facts about the code: `.superpowers/sdd/2026-12-26-stage2a-round1-flat-map/project-notes.md`. Where it and this plan disagree, this plan wins.
- Nothing is placed from memory. A line or place comes from a row of the reference table, or its `source` begins `hand:` and says what it was placed by; where that is the owner's note, it names the note (`hand: the owner's round 1 note 6: ...`).
- A road never closes on itself. A loop is two entries that share both ends and carry the same `name`.
- Cars never use a trail: no drive time, route, target or `reachable` result may change because a trail exists.
- Highland Park by main streets never takes more than 240 s; every other target keeps its range. A listed exception's `limit` may be reset only with the new figure in `changes.md`.
- No real brand, team, institution or person appears. The zoo and the children's museum show their entry of `game/data/names.json`. Allegheny Cemetery, the parks, the reservoir, Lake Drive and the like are geography and keep their names.
- Round 1's page and notes (`docs/map/round-01/`) are not touched: rounds are kept to be compared.
- Work happens on branch `stage2a-flat-map`. No push, no merge.

## Review Focus

1. A trail becomes a shortcut for cars, and drive times fall without a word. (Task 4)
2. A loop road (Reservoir Drive, the Commons) is routed the long way round, or fails as a road that touches itself. (Tasks 4, 6)
3. A ground's outline is torn or turned inside out by the warp where a river is pushed wide, or the reservoir is taken for river and flattened to 0 m. (Task 4)
4. The new streets open a quicker way that doubles back or leaves the main streets. (Task 7)
5. A new name pushes one of the fourteen neighborhoods off the opening view. (Tasks 2, 5, 9)

## File Structure

| Path | Change |
|---|---|
| `tools/test.sh` | Fails when a test asserts nothing |
| `tools/mapref/extract.py`, `road_list.json`, `tests/` | New roads; `lanes`; `basins`; further outline pieces |
| `game/data/map/reference/*` | New rows; old rows byte-identical but for the new `more` field |
| `game/data/map/grounds.json`, `landmarks.json` | New: parks, cemetery, zoo, reservoir; buildings and monuments |
| `game/data/map/roads.json`, `map.json`, `areas.json`, `game/data/names.json` | New roads, links, anchors, names |
| `game/src/map/map_data.gd`, `map_reference.gd`, `map_roads.gd`, `map_build.gd`, `built_map.gd` | Load and build the new entries |
| `game/src/map/map_ground_checks.gd` | New: checks on grounds and landmarks |
| `game/src/tools/map_page_data.gd`, `game/src/tools/map_page/*` | Draw them; two new layers |
| `game/test/unit/test_map_round2.gd` | New: the owner's notes, one test or more each |
| `docs/map/round-02/` | The drawing and its change list |

---

### Task 1: `tools/test.sh` fails on a test that asserts nothing

**Files:** Modify `tools/test.sh`.

- [ ] **Step 1:** Make a scratch test script with one test that asserts nothing and run it with `-gtest`. Expected today: exit 0. Note the words GUT prints for it ("Risky" or "did not assert").
- [ ] **Step 2:** After GUT exits 0, exit 1 with `error: a test asserts nothing (see output above)` when the log holds that count above 0. Same place and form as the "GUT skipped a test script" check.
- [ ] **Step 3:** Run it on the scratch script (exit 1), on `test_map_geo.gd` (exit 0), then the full suite. A test of ours that asserts nothing gets a real assertion; do not exempt it.
- [ ] **Step 4:** Delete the scratch script. Commit.

### Task 2: Names keep their size when a drive is shown

**Files:** Modify `game/src/tools/map_page/page_map.js` (`labelsNow`, about lines 595-629), `tools/mappage/try_page.mjs`.

- [ ] **Step 1:** Add to `try_page.mjs`, for 1280x720, 1366x768, 1500x1000 and 1920x1080 with the panel open and folded, for each listed drive shown from "Whole map":
  - every full neighborhood is named, but one whose own spot the drive's end label covers;
  - no name is more than one step of `LAYOUTS` smaller than on the same view with no drive.
- [ ] **Step 2:** Run it on `docs/map/round-01/map.html`. Expected: fails for the Highland Park drive.
- [ ] **Step 3:** Leave a name that has no spot at any size out of `fitTogether`, so the rest keep the largest layout that suits them; try the left-out names last, as the other names are.
- [ ] **Step 4:** Draw to `artifacts/`, run `try_page.mjs`: all hold. Look at the Highland Park drive in the built-in browser at 1366x768 and 1280x720.
- [ ] **Step 5:** Commit.

### Task 3: The reference table gains what the notes need

**Files:** Modify `tools/mapref/extract.py`, `road_list.json`, `tests/`; regenerate `game/data/map/reference/`; modify `game/test/unit/test_map_reference.gd` and the tests that end on counts (`test_map_grades.gd`, `test_map_roads.gd`).

**Produces:**
- `roads.json` rows: `road:lake-dr`, `road:reservoir-dr`, `road:thirty-first-street-bridge`, `road:thirty-first-st`, `road:rialto-st`, `road:west-commons`, `road:west-end-bridge`, `road:tenth-street-bridge`, `road:south-tenth-st`, `road:ohio-river-blvd`, `road:baum-blvd`, `road:north-negley-ave`, `road:south-negley-ave`, `road:bates-st`, `road:beechwood-blvd`, `road:great-allegheny-passage`. Census names: "Lake Dr", "Reservoir Dr", "31st Street Brg", "31st St", "Rialto St", "W Cmns", "10th Street Brg", "S 10th St", "Ohio River Blvd" with "State Rte 65", "Baum Blvd", "N Negley Ave", "S Negley Ave", "Bates St", "Beechwood Blvd", "Great Allegheny Psge (North)". `road:west-end-bridge` is the piece of "US Hwy 19" that runs from [40.4442, -80.0282] to [40.4495, -80.0252], 3 m from the bridge's Wikidata point ("Westend Brg" is only its southern part).
- `lanes.json`: `{"source", "items": [{"id": "lane:<slug>", "line": [[lat, lon], ...]}]}`.
- `landmarks.json` rows `lm:allegheny-cemetery`, `lm:west-park`, `lm:east-park`, and `lm:highland-park-reservoir` (from the area-water file, "Highland Park Reservoir").
- `neighborhoods.json` and `municipalities.json` items gain `"more": [[[lat, lon], ...], ...]`: outline pieces beyond the largest, above 0.05 km². Left out when empty.
- `points.json` rows for the bridges Wikidata labels "West End Bridge", "31st Street Bridge" and "South Tenth Street Bridge".

- [ ] **Step 1:** Python tests first:
  - `road:reservoir-dr` begins and ends on one point and is 1700 to 1900 m long;
  - `road:lake-dr` ends within 5 m of the last point of `road:stanton-ave`;
  - `road:rialto-st` begins within 5 m of an end of `road:thirty-first-street-bridge`;
  - Lincoln-Lemington-Belmar, Marshall-Shadeland and Troy Hill each have one `more` piece, of 0.74, 0.60 and 0.20 km² (within 0.02);
  - every row that was in the table before is unchanged but for `more`.
- [ ] **Step 2:** `lanes` in `road_list.json`: `{"slug", "within": "lm:...", "from": [lat, lon], "to": [lat, lon], "via": [[lat, lon], ...]}`. The extractor takes the shortest way along unnamed Census streets (`S1400`, no `FULLNAME`) inside that outline. It stops, naming the lane, when there is no way or an end is more than 15 m from a street. Test with a made-up grid: shortest way, a `via`, no way.
- [ ] **Step 3:** Pick the cemetery's lanes: one way through from the Butler Street gate to the Penn Avenue gate, and two loops off it that together reach the east and north of the grounds. Four to six entries. A gate is where an unnamed street of the grounds meets Butler Street or Penn Avenue; if the data shows no such meeting at one of them, say so in the report and use the nearest street it does meet.
- [ ] **Step 4:** Run the extraction twice (byte-identical), the Python tests and the two GDScript scripts with counts. Commit.

### Task 4: Trails, grounds and landmarks in the map file

**Files:** Modify `map_data.gd`, `map_reference.gd`, `map_roads.gd`, `map_graph.gd`, `map_build.gd`, `built_map.gd`, `map_checks.gd`, `map_road_checks.gd`; create `map_ground_checks.gd`; extend `game/test/fixtures/map_small/`; tests in `test_map_data.gd`, `test_map_roads.gd`, `test_map_checks.gd`.

**Produces:**
- `MapData.ROAD_KINDS` gains `&"trail"`; `MapRoads.SPEED[&"trail"] = 9.0` (the bike's top speed on the flat, `docs/stage1-metrics.md`), `CAP_PCT` 10.0, `CUT_LIMIT_M` 6.0.
- `const MapRoads.CAR_KINDS: Array[StringName]`: every kind but `trail`. Empty `kinds` in `drive_time`, `route`, `route_length` and `legs` means `CAR_KINDS`. An anchor is put on the nearest road of `CAR_KINDS`.
- `grounds.json`: a list of `{"id", "name" or "parody", "kind", "ref" or "outline_real", "source"}`, kinds `park`, `cemetery`, `zoo`, `basin`. `landmarks.json`: a list of `{"id", "name" or "parody", "kind", "real", "footprint_m": [w, d], "height_m", "source"}`, kinds `building`, `monument`. `parody` is an id of `game/data/names.json`. Footprint and height are game metres. Both files may be missing or empty.
- `MapData.grounds`, `MapData.landmarks: Array[Dictionary]`, each with its shown `name` filled in; `BuiltMap.grounds_game: Dictionary` (id -> `PackedVector2Array`), `BuiltMap.landmarks_game: Dictionary` (id -> `Vector2`). `BuiltMap.areas_game` holds the `more` rings of its members as well.
- Checks: `landmarks_dry` is live (a landmark's footprint, and a ground's outline, off the river; a ground may touch the bank within `DRY_SLACK_M`). `local_streets` waits for round 3: `FROM_ROUND_2` becomes `FROM_ROUND_3`.

- [ ] **Step 1: Loader tests**, one each, the message naming file and entry: unknown kind; both or neither of `name` and `parody`; a `parody` id not in the names file; both or neither of `ref` and `outline_real`; a swapped coordinate (held by `FARTHEST_M` like every other).
- [ ] **Step 2: Trail tests** on the small map, with a trail that would halve a drive:

```gdscript
assert_almost_eq(with_trail.roads.drive_time(&"west", &"east"), without.roads.drive_time(&"west", &"east"), 0.001)
assert_eq(with_trail.roads.drive_time(&"west", &"east", [&"trail"] as Array[StringName]), trail_length / 9.0)
```

  Replace the names with two anchors of the fixture. Also: `reachable` fails an area that only a trail reaches.
- [ ] **Step 3: Loop test:** two entries sharing both ends, joined to each other and to a street at one end, load with no fault, and the way across takes the shorter half.
- [ ] **Step 4: Crossings.** A trail that crosses a `parkway` or `ramp` needs a declared pass like any road. Where it crosses any other kind, an undeclared crossing is a level crossing and no fault. Test both. A trail joins only where it says so.
- [ ] **Step 5: Basin test:** a basin's outline leaves `height_at` and `is_by_water` as they were with no basin.
- [ ] **Step 6:** Implement; focused tests; `bash tools/map.sh check` on the real map, still exit 0. Commit.

### Task 5: The page draws them

**Files:** Modify `map_page_data.gd`, `map_page_words.gd`, `game/src/tools/map_page/*`, `tools/mappage/stand_in.mjs`, `try_page.mjs`, `test_map_drawing.gd`.

- [ ] **Step 1:** Tests: the page's data holds each ground (kind, name, rings), landmark (name, place, footprint) and trail; no `source`, `ref` or parody id reaches the page; a name with `<b>` shows as typed.
- [ ] **Step 2:** Draw grounds under the roads: parks and the zoo green, the cemetery a second, greyer green, the reservoir as water. Landmarks as small dark footprints, never under 6 px, with a name. Trails as a dashed green line, told apart from a tunnel's dashes and from borders. All in the legend in plain words.
- [ ] **Step 3:** Two layer switches, "Parks and landmarks" and "Bike trails", both on.
- [ ] **Step 4:** Names of grounds, landmarks and trails give way to every name the page shows today; at "Whole map" none of the fourteen neighborhoods or the drive ends loses its name (Task 2's checks).
- [ ] **Step 5:** A click for a drive never picks a ground, a landmark or a trail. A note near one says so (`near the Highland Park Reservoir`).
- [ ] **Step 6:** `try_page.mjs` all hold on both maps; look at it in the built-in browser at 1366x768 and 375x812. Commit.

### Task 6: Notes 1, 2, 3, 4 and 8

**Files:** Modify `roads.json`, `map.json`, `grounds.json`, `landmarks.json`, `names.json`; create `game/test/unit/test_map_round2.gd`.

One test or more for each note, named for it, before the entry.

- [ ] **Note 1:** `lake_dr`, kind `local`, from `road:lake-dr`, joined to `stanton_ave` where that ends. Test: a car can drive from Stanton Avenue onto Lake Drive to its far end; Lake Drive's far end comes within 150 m (real) of the zoo's outline.
- [ ] **Note 2:** `reservoir_dr_west` and `reservoir_dr_east`, both named "Reservoir Drive", kind `local`, split at `north_highland_ave` and at the point opposite; `north_highland_ave` runs on to meet them. Ground `highland_park_reservoir`, kind `basin`, wholly inside the loop. Ground `highland_park` from `lm:highland-park`.
- [ ] **Note 3:** Ground `zoo`, parody id `zoo`, `outline_real` by hand in the north-west of the park's outline, between Lake Drive and Butler Street. `source`: the owner's notes 1 and 3. Test: inside `lm:highland-park`, on land, clear of both roads. `highland_park_entrance` stays the drive's end.
- [ ] **Note 4:** Ground `allegheny_cemetery`, and its lanes as `local` roads named "Cemetery lanes", joined to Butler Street and Penn Avenue at the gates of Task 3. Tests: a car can go in at one gate and out at the other; every lane stays inside the outline but for its last 20 m at a gate; the quickest listed drives do not cut through.
- [ ] **Note 8:** The Commons as four named sides: `commons` becomes `north_commons`, `east_commons`, `south_commons`, and `west_commons` closes the square. Every join `commons` had is kept on the side it belongs to. Grounds from `lm:west-park` and `lm:east-park`, both named "Allegheny Commons". Landmarks inside the square: `allegheny_center_apartments` (named "Allegheny Center apartments") and `childrens_museum` (parody id `childrens_museum`), the museum by Children's Way. Test: the four sides close; both landmarks are inside.
- [ ] **Names:** add `zoo` and `childrens_museum` to `names.json` with the owner's choice and status `owner`, or the first candidate of §11a and status `candidate` if the owner has not chosen.
- [ ] **Last step:** `check` exit 0; any new exception is written with its reason. Commit after each note.

### Task 7: Note 5 and the known gaps

**Files:** Modify `roads.json`, `map.json`, `areas.json`, `heights.json` if a cut needs it; extend `test_map_round2.gd`, `test_map_round1.gd`.

- [ ] **Note 5:** `thirty_first_st`, kind `main`, from Penn Avenue over the 31st Street Bridge (a link and a bridge span) to Route 28, an interchange there; then `rialto_st`, kind `steep`, straight on up to `lowrie_st`. Tests: the bridge lands on both banks; Downtown reaches Troy Hill over it; Rialto Street is steeper than 15 % and at most 35 %, the steepest road on the map or within 5 points of it. Its cut limit is 6 m: if it goes over, report the figure before editing a hill.
- [ ] **Bridges:** `west_end_bridge` and `tenth_street_bridge`, links with spans and their joins on both banks. Names shown: "West End Bridge", "31st Street Bridge", "10th Street Bridge".
- [ ] **Streets:** `ohio_river_blvd` (`boulevard`), from the West End Bridge to the edge of the city; `baum_blvd`, `north_negley_ave`, `south_negley_ave` (`main`); `bates_st` and `beechwood_blvd` (`main`), with interchanges to the Parkway East at Oakland and at Squirrel Hill.
- [ ] **Outlines:** the three detached pieces show as part of their neighborhoods, and nothing else does that did not.
- [ ] **Refit:** run `fit` and `report`. All 12 drives in range, none doubling back (`test_no_listed_drive_doubles_back`), Highland Park by main streets 240 s at most. If a new street makes a drive shorter, the range decides, not the old figure. If one falls out of range, change an outer factor within its present bounds first and the city factor last, and say which.
- [ ] **Links list:** the three bridges join the required links and the test that lists them.
- [ ] **Last step:** `check` exit 0, `report` read through. Commit in steps.

### Task 8: Notes 6 and 7, the trails

**Files:** Modify `roads.json`; extend `test_map_round2.gd`.

- [ ] **Note 6:** `strip_trail`, named "Strip Bike Trail", kind `trail`: from the Strip District at the 31st Street Bridge down the Allegheny's south bank to the Point. The line follows the bank in the reference table, set 15 m (real) back from it, thinned to 25 m or more between points. `source`: `hand: the owner's round 1 note 6, along the bank of river:allegheny`.
- [ ] **Note 7:** `great_allegheny_passage`, named "Great Allegheny Passage", kind `trail`, in as many entries as its bridge needs: from the Point along the Monongahela's north bank to the Hot Metal Bridge, over it, then up the south bank past Homestead, joining `road:great-allegheny-passage` where that begins, and on to where it leaves the map: the last point within 7000 m of the Point. The part before the Census line follows the bank as in note 6.
- [ ] **Over the bridge** the trail is its own line on its own span, `hot_metal_trail_bridge`, no link of the required list, 6 m or more beside the road's line in game metres.
- [ ] **Tests:** each trail stays on land but for its span; the two meet at the Point; the Passage runs unbroken from the Point to its last point; a bike can ride from the Strip to Homestead (`drive_time` over `[&"trail"]`); all 12 drive times are the same to 0.001 s with the trails taken out; every crossing of a parkway is a declared pass.
- [ ] **Last step:** `check` exit 0. Commit.

### Task 9: The round 2 drawing (controller)

After the whole-branch review and its fixes.

- [ ] **Step 1:** `bash tools/map.sh draw --round 2`; `try_page.mjs` on it.
- [ ] **Step 2:** In the built-in browser, in a fresh tab: each of the eight notes found by eye; the round 1 exercise list; each window size with its name count. Leave the notes store empty.
- [ ] **Step 3:** `docs/map/round-02/changes.md`: the owner's eight notes in their own words with what was done for each; what else was added; the drive times beside round 1's; what is still missing; the questions for round 3. Fill in the last column of `docs/stage2a-markup.md`.
- [ ] **Step 4:** Commit. Send the page and the list.

---

## Spec coverage

| Source | Where |
|---|---|
| Owner's note 1, 2, 3, 4, 8 | Task 6 |
| Owner's note 5 | Task 7 |
| Owner's notes 6, 7 | Task 8 |
| Known gaps of `docs/map/round-01/changes.md`: bridges, Ohio River Boulevard, Parkway exits, Baum, Negley, detached pieces | Tasks 3, 7 |
| The same list: Downtown's cross streets, roads lying on top of each other, sharp curves | Round 3, with the side streets |
| The same list: I-79 and the Turnpike | Not asked for; asked again in round 2's list |
| Name fault with a drive shown; `test.sh` | Tasks 2, 1 |
| §6 landmarks | The ones the notes name: Tasks 4, 6. One for every neighborhood: round 3 |
| §6 local-street patterns, notable steps; §8 `local_streets`; §11 the record for 2b | Round 3 |
| Room between roads that pass over each other | Round 3, before the record for 2b |
| §8 no landmark in a river | Task 4 |
| §10 the round's drawing, change list and mark-up log | Task 9 |
