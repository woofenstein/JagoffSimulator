# Stage 2a, Round 4: The Owner's Notes, Landmarks and the Last Road Repairs — Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Put the owner's round 3 notes on the map, give every neighborhood something to know it by, repair the roads that stop short or lie on each other, and end with the round 4 drawing.

**Architecture:** Notes, bridges and landmarks are entries of the map file. The side-street layer stays as it is, apart from a way to keep one street the owner asked for, more city steps, and a file the game reads in place of laying the layer anew.

**Tech Stack:** Godot 4.7.2 (GDScript, statically typed, headless), GUT 9.7.1, Python 3.10 standard library, bash, node for `try_page.mjs`.

**Spec:** `docs/superpowers/specs/2026-12-26-stage2a-flat-map-design.md` (its "Calls made for round 4" bind here). The owner's words: `docs/stage2a-markup.md`, Round 3.

## Global Constraints

- The Global Constraints of `docs/superpowers/plans/2026-12-29-stage2a-round3-side-streets.md` bind, with the changes below. Rulings: `docs/stage2a-round3-decisions.md`. Where they and this plan disagree, this plan wins.
- **Light load, until the owner says the PC is fixed:** `bash tools/test.sh --jobs 2`; one Godot, map build or browser at a time; one helper at a time.
- **Downloads:** the owner said yes on 2026-12-30 ("Build it all", and for Highland Park "pull more detailed maps, street views, and photos from the web"). All are made and lie in `downloads/mapref/`: `wikidata_places`, `city_pools`, `city_courts`, `city_facilities`, `aerial_highland_park`. A helper downloads nothing.
- **Pushing** `stage2a-flat-map` is allowed after the history scan is clean. The repository is public. Nothing is merged into `main`.
- Nothing is placed from memory. A `source` says what a thing was placed by; a hand placement for a note begins `hand: the owner's round 3 note N`.
- The 12 listed drives keep their times to 0.001 s in Tasks 1, 2, 3 and 5. In Task 4 each may move by 3 s at most and stays inside its limits; Highland Park by main streets (231.541 s, limit 231.6 s) does not rise.
- No real brand, team, institution or modern person appears in a name, an id, a `source` or the page.
- Tasks 1 to 7 all move streets. After each: the paths of all four parks keep 90 % of their metres (Riverview 2,746, Frick 4,523, Schenley 1,895, Highland Park 1,438), and Esplen and Regent Square stay filled (0.75 or more; today 0.758 and 0.754).
- The pages of rounds 1 to 3 are not touched.

- "A car drives …" in a test that uses side streets means a way through the joins of roads and streets together. Task 1 makes one test helper for it, `street_way(built, from: Vector2, to: Vector2) -> PackedStringArray` (ids in order, empty when there is none), and the later tasks use it. `MapRoads.drive_time` knows only the roads of the map file.
- **Left for 2b:** the two Monroeville streets just short of William Penn Highway, the empty ground north of Millvale, the island in the Ohio, Highland Park's river side, the trail over the parkway on the Mon Wharf. **Dropped:** laying that tries block sizes itself (the nine set by hand work).

## Review Focus

1. A bridge or joined-up road becomes a shortcut and an approved drive time moves. (Tasks 3 and 4)
2. A car at the far end of Route 28 has no way to turn round. (Task 2)
3. The bridge deck follows the ground down into the hollow, or the paths below are cut by it. (Task 3)
4. A landmark stands in a road, a river or another landmark, or its name hides a street's. (Tasks 6, 7 and 9)
5. The layer's file is out of date after an edit to the map file, and nobody notices. (Task 8)

## Files

| Path | Change |
|---|---|
| `tools/mapref/road_list.json`, `extract.py`, `tests/`, `game/data/map/reference/` | Heberton for Sheridan; rows for the bridges and Route 28's exits; `places.json` (Task 6) |
| `game/data/map/{map,roads,areas,heights,landmarks}.json`, `game/data/names.json` | The entries |
| `game/src/map/map_data.gd`, `map_street_making.gd`, `map_foot_ways.gd` | `keep_beside`; more steps |
| `game/src/map/map_street_heights.gd`, `map_street_file.gd` | New (Task 8) |
| `game/src/map/map_road_checks.gd`, `map_place_checks.gd`, `map_street_checks.gd` | New checks |
| `game/src/tools/map_page_data.gd`, `map_page/*` | Draw landmarks |
| `game/test/unit/test_map_round4.gd` | New |
| `docs/map/round-04/` | The drawing and its change list |

---

### Task 1: Notes 1 and 2, Jackson Street and Heberton Street

**Facts.** Jackson's Census line turns north at [40.470013, -79.913186] and ends at [40.475145, -79.911947], 25 m (game) from Lake Drive. It is cut today because it lies 24 to 29 m from Stanton Avenue. Heberton runs 1,054 m real from Stanton Avenue [40.468581, -79.916948] to [40.477648, -79.913638] in the park, 46 m real from the east end of Bunkerhill Street's row [40.477967, -79.913987].

**Produces:** an area's `streets` may hold `keep_beside: {pin id: reason}`: that pin is not cut for running beside another street or road. It still may not lie within 15 m of one.

- [ ] **Step 1, tests first** (`test_map_round4.gd`): Jackson Street is one street from its west end into the park, with a way on to Lake Drive, with at least 95 % of its line laid; a car drives Jackson from Negley's side to the park. There is a Heberton Street and no Sheridan Avenue. Heberton climbs 20 m or more from Stanton Avenue to its top, and its steepest 40 m is 14 % or more and under 25 %. A car drives Stanton > Heberton > Bunkerhill Street > North Highland Avenue. An unknown pin or empty reason in `keep_beside` is an error.
- [ ] **Step 2:** swap Heberton for Sheridan in `road_list.json`; run the extractor; every other row byte-identical.
- [ ] **Step 3:** `keep_beside`; Jackson's entry. Its end is carried on as the real way goes: by hand through the park (seen on the aerial photo) from [40.475145, -79.911947] to [40.4771, -79.9136], then by the Census row of Connecting Rd to Lake Drive at [40.47863, -79.91165]. Heberton's end meets it there by Farmhouse Dr's row. `bunkerhill_st` carried on east by its row, then by hand (46 m real) to Heberton's end.
- [ ] **Step 4:** checks, commit.

### Task 2: Note 3, Route 28 up the Allegheny

**Facts, from a trial on a copy in memory.** The row reaches the county line. Carried on past Tarentum to [40.602449, -79.766874] it is 4.5 km longer in the game. Measured drives from Downtown: Hulton Bridge 253 s, Springdale 285 s, Frazer (the exit at [40.5663, -79.7980]) 310 s, Tarentum 358 s. Steepest 8.0 %, its cap. No part is in water. Tightest bend 67.6 m at (3562, -1691). Two findings: a cut of 11.0 m at (5211, -4034), where 10 m is allowed, and 7,467 m from the Point, where 7,000 is allowed.

**The trap.** `MapHeights` hangs its 20 m grid on the north-west corner of the map's box. The longer road moves that corner 353 m north, which is not a whole number of cells, and every height on the map shifts with it: 0.21 m on average, 10 m at most. Side streets and park paths would move all over the city.

- [ ] **Step 1, the grid stays put:** the grid's corner is today's (-6359.755, -4722.686) less a whole number of cells. Test: a map whose box is made larger to the north and west has the same height at every old node. This lands before the road is touched, with the layer unchanged to the last digit.
- [ ] **Step 2, tests first:** the road runs unbroken from Downtown to anchor `route_28_north_end`; a listed drive `downtown_centre > route_28_north_end`, 240 to 360 s; the road's end is a join with a street that leads round and back to it, and so is the exit at Springdale.
- [ ] **Step 3:** carry `route_28` on to Tarentum, the owner's choice (2026-12-30). It ends where West 9th Avenue comes nearest it, about [40.5971, -79.7695], a little short of the trial's end. Its distance from the Point is an entry in `exceptions` (`reach`, limit its own figure); `FARTHEST_M` stays. A height edit for the cut, with its reason.
- [ ] **Step 4, exits:** at Springdale, Pillow Ave (Census, 1,750 m, from [40.556309, -79.807464], 57 m off the highway, to [40.541055, -79.804178]); at the end, W 9th Ave (Census, 945 m), closed into a loop by hand. Each is an `interchange` join. No new suburb: the land between is wooded hills.
- [ ] **Step 5:** no bend of the new part under 80 m (Task 4's rule). Checks, commit.

(The first exit was called Harmar here until the build showed that it lies in Springdale Township.)

### Task 3: The Panther Hollow Bridge

**Facts.** The Census files the bridge as Wilmot Rd, 656 m: from Panther Hollow Road [40.435067, -79.945057], past the Boulevard of the Allies [40.435104, -79.947264], to Schenley Drive [40.438748, -79.946353]. The whole row is used. In the game the ground is at 33 m at both ends and 19 m in the hollow.

- [ ] **Step 1, tests first:** a car drives from Forbes Avenue by Schenley Drive over the bridge to the Boulevard of the Allies, and from there to Panther Hollow Road. The deck is 10 m or more over the lowest ground beneath it and no steeper than 8 %. A path in the hollow passes under and does not join it.
- [ ] **Step 2:** row `road:wilmot-rd`; road `panther_hollow_bridge`, "Panther Hollow Bridge", kind `local`, with a `bridge` span between the hollow's edges and joins to `blvd_of_the_allies`. Schenley's drives join it as they join any road.
- [ ] **Step 3:** the same for the Schenley Bridge, by Schenley Drive's western row, only if its deck clears the hollow by 8 m; if not, leave it and say so.
- [ ] **Step 4:** the 12 drives compared, checks, commit.

### Task 4: Roads that stop short, lie on each other or turn too sharply

**Facts.** Real ends: South Negley Avenue at Aylesboro Avenue; Bates Street runs on as South Bouquet Street to Forbes Avenue; Beechwood Boulevard at the Greenfield Bridge. Pairs of car roads less than 12 m apart for over 60 m: Parkway East and Second Avenue 540 m, Boulevard of the Allies and Second Avenue 240 m, Boulevard of the Allies and Forbes Avenue 160 m, Parkway East and William Penn Highway 120 m, California Avenue and Ohio River Boulevard 120 m, Route 28 and East Ohio Street 80 m, Forbes Avenue and Beechwood Boulevard 70 m. Tightest bends: Parkway East 25.5 m, Crosstown 37.8 m, Parkway West 43.0 m, Parkway North 64.0 m.

- [ ] **Step 1, dead ends:** each of the three goes on by Census rows to the next road of the map: South Negley by Aylesboro Avenue to Murray Avenue, or to Forbes if that is nearer; Bates by South Bouquet to Forbes (it stops being a pin); Beechwood by a short way by hand to Greenfield Avenue, the next road of the map. The Greenfield Bridge over the parkway is left for 2b. Test: neither end of any road of kind `main` or `boulevard` is a dead end, but those listed by id with a reason.
- [ ] **A way onto the GASP Trail (approved 2026-12-30):** one more plain access path along the 2 km of Carson Street that have none, near the middle, by the rules of round 3's Task 4.
- [ ] **Step 2, room:** new check `roads_apart`: no two car roads within 12 m of each other's line for more than 60 m, away from a shared junction. Move the lesser road by hand, 40 m (game) at most, keeping it on its own side. A pair with no room goes in `exceptions` with its metres and reason. The GASP Trail beside the parkway on the Mon Wharf stays: it is settled in 3D.
- [ ] **Step 3, bends:** new check `bends`: a parkway's tightest bend is 80 m or more. The Stage 1 car's tire grip of 1.0 (`tunables.json`) holds 26.8² / 9.81 = 73 m at the parkway's speed; 80 m leaves a tenth to spare. Ease by moving points 30 m at most. A bend that cannot be eased is listed with the speed it can be taken at.
- [ ] **Step 4:** the 12 drives compared, checks, commit after each step.

### Task 5: More city steps

The owner: "City steps use your judgment to create an engaging environment." Seventeen flights today, three in the South Side Slopes.

- [ ] **Step 1, tests first:** 40 flights or more on the map. South Side Slopes 8 or more; Troy Hill, Fineview, Polish Hill, Beechview, Mount Washington and Spring Hill 3 or more each where the ground allows. Each flight joins two streets or a street and a path, at its foot and its head. Half or more are worth taking: the way round by street is at least three times as long.
- [ ] **Step 2:** real flights first, by name. Then made ones, picked by how much way they save, not by where they fit first. `MADE_IN_AREA` gives way to a number for each area in `areas.json` (`streets.steps`).
- [ ] **Step 3:** the count for each area in the report; checks, commit.

### Task 6: A landmark for every neighborhood

**Input:** `downloads/mapref/wikidata_places/wikidata_places.csv`, one Wikidata query: id, name, kind and place of everything it lists between 40.31, -80.25 and 40.62, -79.70. 3,620 rows, 384 KB, public domain. Where it has no row, a landmark is placed by the crossing of two Census streets.

- [ ] **Step 1, reference:** `places.json` holds only the rows used, as `{"id": "wd:Q…", "at": [lat, lon]}`. The real name is not stored.
- [ ] **Step 2, tests first:** every area has a landmark, a ground or a station inside it or within 60 m of it, and each of the 14 full neighborhoods has a landmark of its own. New check `landmarks_each` says which has none. Each is dry, 6 m clear of every road and side street, and clear of every other. Each label is a real place name, a plain description, or an entry of `names.json`.
- [ ] **Step 3:** the entries of the table below. Kinds `tower`, `church`, `hall`, `works`, `overlook`, `monument`, `mall` join those there are; each has a footprint of about half the real size, a rough height and a bearing. Side streets are kept out of a footprint.
- [ ] **Step 4:** each place is checked to lie inside the neighborhood it stands for. A row whose place cannot be found gets a plain stand-in as in the last row, and is listed for the owner.

**The landmarks, approved by the owner on 2026-12-30.** Existing ones stay. The new parody names, and the older ones listed in `docs/stage2a-markup.md` under Round 3, get status `owner` in `names.json`. The children's museum becomes "The Li'l Jagoffs' Museum".

| Neighborhood | Landmark |
|---|---|
| Downtown | Bony Melon tower; UPayMC tower; the Glass Castle; the old courthouse; the fountain at the Point |
| Strip District | The produce terminal |
| North Shore | The two stadiums (there) |
| South Side Flats | The old brewery clock |
| Oakland | University of Picksburg tower; "Dinosaurs N'at Museum" |
| Lawrenceville | Allegheny Cemetery (there); the soldier statue where Butler meets Penn |
| Squirrel Hill | The clock at Forbes and Murray; Carnegie Melon |
| Shadyside | The stone church with the square tower |
| Bloomfield | The hospital |
| East Liberty | The great stone church |
| Mount Washington, Duquesne Heights | The Grandview overlook; the incline stations (there) |
| Mexican War Streets | "The Box Spring Factory", the museum of odd rooms |
| Deutschtown | The old priory |
| Highland Park | The Yinzoo and the reservoir (there); the park's entry garden |
| Hill District, Uptown | The old jazz theater; "Wet Paint Arena", the hockey arena |
| Station Square | The old railroad station |
| Polish Hill, Troy Hill | The green-domed church; the chapel of relics |
| Garfield, Friendship | The glassblowers' studio; Friendship Park |
| Greenfield, Hazelwood | The church in the Run; the long mill shell |
| Beechview | Canton Avenue, the steepest street in the city: a pinned street with a sign at its foot |
| Point Breeze, Homewood | The industrialist's mansion; the big library |
| Allegheny West, Allegheny Center | The Ridge Avenue mansions; the apartments and museum (there) |
| Manchester and Chateau | "Lose Rivers Casino" |
| South Side Slopes, Elliott | The church on the slope; the West End overlook |
| Brookline, Carrick | The cannon on the Boulevard; the hilltop cemetery |
| Perry North, Perry South | Riverview Park (there) and its observatory; Uniondale Cemetery |
| Allentown, Beltzhoover | Grandview Park; McKinley Park |
| Sheraden, Marshall-Shadeland | Sheraden Park; Highwood Cemetery |
| Regent Square, Squirrel Hill's edge | Frick Park (there) |
| Dormont, Mt. Lebanon | The big swimming pool; the stone church on Washington Road |
| Homestead, West Mifflin | The row of mill smokestacks; "Kennywouldn't" |
| Millvale, Sharpsburg, Aspinwall | The church with the murals; the riverside church; the waterworks |
| Monroeville, McKnight Road, Robinson | "The Monroeville Maul"; a mall each |
| Mt. Oliver (borough) | The clock tower on Brownsville Road |
| West End, Larimer | The old stone tavern; the Meadow Street Bridge |
| Fineview, Spring Hill | The Fineview overlook; the yellow church on East Street |
| California-Kirkbride, Morningside | The old Allegheny rowhouses; the ball field |
| Knoxville, Arlington | The Georgia Avenue Bridge; Saint Peter's Cemetery |
| Overbrook, Westwood | The old borough hall; the seminary on the hill |
| Lincoln-Lemington-Belmar, Hays | Saint Peter's Cemetery; the old ammunition plant |
| Summer Hill, Green Tree | The TV station's tower; the parkway hotel |
| Brighton Heights, Stanton Heights, Crafton Heights, Banksville, Bon Air, East Hills, Northview Heights, Esplen, Windgap, Glen Hazel | A plain stand-in on the main street: a fire hall, a school, a water tank or a corner church |

### Task 7: Highland Park, laid out as it is

The owner, 2026-12-30: "pay special attention to the layout of Highland Park. On Stanton just before Lake Drive, note the tennis courts. On Lake drive, note the position of Lake Carnegie, the swimming pool, and the dog park."

**Facts.** From the city's own files, the Census and the public-domain aerial photo `downloads/mapref/aerial_highland_park/lake_drive.jpg` (north up; west -79.9150, east -79.9080, south 40.4730, north 40.4850). Driving north:

| Order | What | Where in reality | Side |
|---|---|---|---|
| 1 | Nine tennis courts in a row, with a shelter | 40.47338 to 40.47511, -79.9110 to -79.9103 | East of Stanton Avenue, right before Lake Drive |
| 2 | The horse tamer statues | 40.4752, -79.9107 | Where Stanton ends and Lake Drive begins |
| 3 | The bike oval | 40.47512 to 40.47856, -79.9091 to -79.9081 | Below, along Washington Boulevard |
| 4 | Lake Carnegie, with its cabin and fishing pier at the south end | Census outline, 40.4798 to 40.4817 | West of Lake Drive, right beside it |
| 5 | The swimming pool, the children's pool and the bath house | 40.482176, -79.910994; 40.482032, -79.91131; 40.48224, -79.91176 | West of Lake Drive, just north of the lake |
| 6 | Four sand volleyball courts, then parking | 40.4825, -79.9114; 40.4829, -79.9117 | Between the pool and the bend |
| 7 | The dog park, in two pens | about 40.4836, -79.9110, seen on the photo | North of Lake Drive, across the road at the bend |
| By the reservoir | Entry garden with its fountain; the big playground | 40.47933, -79.91555; 40.48042, -79.91829 | End of North Highland Avenue; west side of Reservoir Drive |

- [ ] **Step 1, reference:** the extractor adds `city:` rows for the courts, pools and buildings used (name of what it is, place, outline) and `water:carnegie-lake` from the Census. `CREDITS.md` gains the city's three files (Creative Commons Attribution, Western Pennsylvania Regional Data Center), Wikidata's places and the U.S. Geological Survey's imagery.
- [ ] **Step 2, tests first:** driving Stanton Avenue then Lake Drive from the south, the nearest point of the road to each thing comes in the table's order. Each is on the table's side of the road and within 25 m (game) of it, the bike oval within 25 m of Washington Boulevard. All are inside the park or within 10 m of it, touch no road, street, path or each other, and are not in the reservoir or the zoo.
- [ ] **Step 3, entries:** Lake Carnegie is a ground of kind `basin` with its Census outline, no narrower than 14 m. Landmark kinds `court`, `pool`, `dog_park`, `track`, `playground`, `garden`, `statue`. The map is condensed about 3 to 1 here, so nine courts do not fit: three courts at full size, 11 by 24 m each, end to end. Pool 25 by 12 m, children's pool 8 by 8 m, two sand courts 8 by 16 m, dog park 30 by 18 m with a fence between the pens, bike oval 100 by 20 m. If one does not fit, shrink it by a fifth at most, or move Lake Drive's line by 10 m at most; report which.
- [ ] **Step 4:** a car park at the pool. A foot path round Lake Carnegie and one from the pool up to Reservoir Drive.
- [ ] **Step 5:** the bike oval is called "the bike oval": its real name is a modern person's. Checks, a picture of the park beside the aerial photo in the report, commit.

### Task 8: The side streets in a file, and the layer tidied

- [ ] **Step 1:** heights, blocks and nodes move from `map_street_making.gd` to `map_street_heights.gd`; one method for the pieces of a road that are on the ground. No street moves: the layer is the same to the last digit.
- [ ] **Step 2:** rule and test: no side street lies lower than the lowest road by the water (about 70 do today).
- [ ] **Step 3:** `MapStreetFile.save(streets, path)` and `load(path) -> MapStreets`; `bash tools/map.sh lay` writes `game/data/map/streets.json`. It holds a hash of the map file, the reference and the layer's code. `MapBuild` reads the file; when the hash does not match, `check` fails with "the side streets are out of date: run tools/map.sh lay".
- [ ] **Step 4, tests:** save and load give back the same layer; one changed point in `roads.json` makes the check fail; reading takes under 2 s. Street ids do not depend on a count: laying after a change to one area leaves the ids of areas that it does not touch.
- [ ] **Step 5:** the layer's own rules in `tools/map.sh check`. Checks, commit.

### Task 9: The page draws them

- [ ] **Step 1:** courts, pools, the dog park, the bike oval and Lake Carnegie are drawn to their outlines. Landmarks have a sign for each kind and a name, shown from the zoom at which side streets are named; full neighborhoods' landmarks from one zoom earlier. No name covers a main road's name. The drives list gains Route 28's end.
- [ ] **Step 2:** `try_page.mjs` holds all it held, and finds each kind of landmark. Panning is no slower than round 3's by more than 10 %. Commit.

### Task 10: The round 4 drawing (controller)

- [ ] Full suite, `check --round 1` to `4`, the page tried by hand in a browser, at note places first.
- [ ] `docs/map/round-04/map.html` and `changes.md`; the log of notes; `docs/stage2a-round4-decisions.md`; the record 2b needs (§11), marked as waiting for the owner's approval of the map.
- [ ] Whole-branch review, one fix wave, one re-review. Scan, push, hand over.

### Task 11: The owner's notes on round 4 (2026-12-31), drawn as round 5

**Files:** `game/data/map/landmarks.json`, `grounds.json`, `streets.json` (by `lay`), `tools/mapref/road_list.json` and
`reference/points.json`, `tools/mapref/SOURCES.md` if a new kind of source is used; tests in `test_map_round4.gd` (or a new
`test_map_round5.gd` if that reads better) and `tools/mapref/tests/test_extract.py`.

- [ ] **Out:** `lake_cabin`, and what only it needs in the tests.
- [ ] **The welcome statues:** `welcome_statue_west` and `welcome_statue_east`, both named "The welcome statues", kind `statue`, one
  on each side of North Highland Avenue where it enters the park (row `wd:Q7980652`, [40.478528, -79.916028]), the two level
  with each other across the road. Footprint 3 x 3 m, height 17 m: a stone pier with paired columns and a bronze woman with
  children on top, 56 feet in all.
- [ ] **The horse tamers:** `horse_tamer_west` and `horse_tamer_east` in place of `horse_tamers`, both named "The horse tamers", one on
  each side of the road where Lake Drive begins (row `wd:Q5905558`), level with each other. Footprint 3 x 3 m, height 8 m: a
  bronze youth and a rearing horse on a granite base.
- [ ] **The five real spots,** each in place of its stand-in; the stand-in's entry goes:
  - "The old priory", kind `church`: Pressley St x Nash St, [40.452264, -79.997730].
  - "The cannon on the Boulevard", kind `monument`: the middle of the triangle of Brookline Blvd x Queensboro Ave [40.391809,
    -80.016710], Brookline Blvd x Chelton Ave [40.392116, -80.017738] and Queensboro Ave x Chelton Ave [40.391560, -80.017052].
  - "The clock tower", kind `tower`: Brownsville Rd x Hays Ave, [40.414440, -79.987840].
  - "The long mill building", kind `works`: middle at [40.4154, -79.9486], long side 17 degrees west of north; 1,500 x 110 feet in
    reality, so the longest thing in Hazelwood on the map too. The spot was read off a public location map by hand, to some 60 m.
  - "Friendship Park", a ground of kind `park`, cover `open`: the strip between the two sides of Friendship Avenue, corners
    [40.462687, -79.945581], [40.462354, -79.945629], [40.462456, -79.946846], [40.462787, -79.946827]. It counts for
    Friendship though it lies just over the line in Bloomfield.
- [ ] **Two official names:** the reference rows `wd:Q7450061` and `wd:Q5890508` get `goes_by` "62nd Street Bridge" and "Homestead High
  Level Bridge", as four rows have it.
- [ ] Every rule of the round 4 landmarks holds for the new ones: clear of roads, streets, water and each other; every area has
  a landmark, a park or a station. The 13 drives do not change. Named streets keep their lines.
- [ ] `check --round 5` passes; `draw --round 5`; the page's own checks pass on it.
