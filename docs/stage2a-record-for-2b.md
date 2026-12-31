# What stage 2a hands to stage 2b

December 31, 2026. **This waits for the owner's approval of the round 5 map.** Until then the figures may still change.
Section 11 of [the design](superpowers/specs/2026-12-26-stage2a-flat-map-design.md) asks for this page and lists the
questions that the 2b design must settle. They are not repeated here.

## What there is

- **The map file:** `game/data/map/*.json`. Its last drawing: [map/round-05/map.html](map/round-05/map.html).
- **The mark-up log:** [stage2a-markup.md](stage2a-markup.md), the owner's own words for every round.
- **The interface:** `MapBuild.build(dir, true, true)` gives a `BuiltMap`: roads with their heights, bridges and tunnels,
  the ground's heights, rivers, grounds, landmarks, and `streets` (side streets, park paths, steps, and their joins).

## Measured from the file

`bash tools/map.sh report` prints all of it anew.

| | |
|---|---|
| How far the map reaches | 7,526 m from the Point (East Street, at Route 28's end); everything but that end lies within 7,000 m |
| Parkways and ramp | 26.1 km, 8.0 % at the steepest, tightest curve 77 m of radius |
| Boulevards | 19.9 km, 10.0 %, 21 m |
| Main streets | 79.3 km, 15.0 %, 13 m |
| Local and steep streets of the map file | 5.5 km, 28.0 % (Rialto Street), 10 m |
| Bike trails | 13.6 km, 10.0 %, 13 m |
| Side streets | 1,351, 268.3 km together, with 3,160 joins between them, the paths and the steps |
| Blocks | Not counted. The report gives each area's fill instead: the share of its usable ground within 60 m of a street, 0.75 to 1.00 in the city |
| Park paths | 10.7 km: Frick 4.6, Riverview 2.8, Schenley 2.0, Highland Park 1.4 |
| City steps | 85 flights, 8 of them real ones |
| Landmarks | 92, of which 10 are plain stand-ins |
| Building the map | 6 to 7 s; laying the side streets about 30 s |

**Drive times from Downtown, in seconds:** Highland Park by main streets 231.5, Dormont 179.5, Mt. Lebanon 226.0, Green Tree
121.7, Homestead 188.1, Millvale 130.0, Sharpsburg 210.1, Aspinwall 183.1, Monroeville 253.4, McKnight Road's north end
263.1, West Mifflin 329.4, the airport 338.1, Route 28's end 350.3.

## What 2b should do first

1. **Split `map_streets.gd`.** It holds the layer that 2b reads (`Street`, `Join`, the lists) and some 60 constants and
   helpers of the laying. 2b will add to the first. Do it before 2b's first own code.
2. **Know what the side streets are made from.** `streets.json` carries a mark of the map's files, the reference rows and
   21 scripts of `game/src/map` (`MapStreetFile.SCRIPTS`). A change of code in one of them puts the file out of date, and
   everything that needs the streets fails until `bash tools/map.sh lay` (about 30 s) has run and the file is committed.
   Comments do not count. So 2b's own code goes in new scripts.
3. **If a fresh laying is flagged by the check `side_streets`,** the cause may not be in the edit: the check is stricter than
   the laying in places (a flight or a bend up to 4 m inside a landmark's margin, and it knows a named street by its kind
   and name where the laying goes by order).
4. **Decide what an exported game does.** It has no scripts as text, so the mark cannot be worked out, and the map comes
   without side streets and with `streets_fault` set. Proposal: there, trust the file's own `sum` and skip the mark. Name
   `*.json` and `*.bin` of `data/map` in the export filter.

## What the owner has asked for in 3D

- Every trail can be got on and off anywhere the ground allows, on foot or by bike, not only at trailheads.
- Canton Avenue is called the steepest street, so it must be: about 37 in 100. On the map it is laid nearly level (0.8 in
  100) and its ground is 13 in 100. Its heights in the file are to be replaced.
- Heberton Street has a large steep grade: 14.5 % at its steepest here, about 11 % in reality.
- Highland Park keeps its order and sides as laid.
- Its statues stand in pairs, one on each side of the road. The welcome statues: a pale stone pier with a base and paired
  Ionic columns, a dark bronze draped woman with a raised arm and children on top, 56 feet in all; bronze torch-bearers at the
  foot. The horse tamers: a youth with a rearing horse, green bronze of about 15 feet on a granite base of about 11.
- The five landmarks the owner placed by street corner (the priory, the cannon, the clock tower, the long mill, Friendship
  Park) stay there. The mill's spot may be 60 m off.

## Ground to shape

- **Half of the side streets are more than 3 m off the ground somewhere** (in round 4, 700 of 1,348 with the park drives; 34 of 71
  paths). None is over 6 m, and the mean is 1.3 m.
- **Lake Carnegie lies on a slope:** the ground along its shore runs from 30.4 to 38.3 m. It needs its hollow.
- **The pool's parking** has no drive-in.
- **Panther Hollow Road is cut 4.4 m deep** by the Boulevard of the Allies' end.
- **Banks by the rivers:** some roads stand high on fill there; the report lists each.
- **The ends of steps** leave the ground by as much as the street they meet.

## Known, and not mended

- **Room under bridges:** 41 of 44 passes have less than 5 m of room or are the wrong way up. Two of them are no passes at
  all but only mean "does not join" (Reservoir Drive and Bunkerhill Street): build no bridge there.
- **The GASP Trail lies on the Parkway East's lanes** along the Mon Wharf, for 314 m.
- **Bends of boulevards and main streets** are not checked. A car cannot take some at the speed that the drive times
  assume: Route 885 has 21 m of radius, Mount Pleasant Road 13 m. 40 mph needs 33 m, 30 mph 17 m.
- **The tire grip is written twice,** in `map_road_checks.gd` and `tunables.json`. The bend check does not follow a tuned
  car.
- **`MapHeights.GRID_CORNER`:** if the map grows to the east, every height may shift. Its comment says how.
- **Widths:** 2.0 m for paths and steps is a stand-in until 2b sets it.
- **Landmarks:** `footprint_m` and `height_m` are placeholders. That each stands clear of roads and of the others is held by
  `test_map_round4.gd`, not by `map.sh check`: still to do (round 5 moved nine and left it): move the rule there, with a case off a
  corner.
- **One way in the laying has no test:** a park path that reaches a junction by a 10 m step along a road (`_join_beside` in
  `map_street_laying.gd`). It passes the same check as the ends of roads, which are tested.
- **Left empty:** the north of Millvale, the island in the Ohio, Highland Park's river side. Two streets of Monroeville stop
  short of the William Penn Highway.
- **The page is not tested by `tools/test.sh`.** After a change to `game/src/tools/map_page/`, run
  `node tools/mappage/try_page.mjs <page>` (about 10 minutes). `labelsNow()` in `page_map.js` is long: split it when names are
  next worked on.
- **Tests that could be quicker:** twelve tests of `test_map_streets.gd` run the whole check to find one changed street, and
  three checks of `try_page.mjs` sweep every zoom on their own.
- **Two wordings to put right in passing:** the header of the stand-ins in `map_cli.gd` (`landmark_lines()`), and the comment
  on a # in quotes in `test_map_street_file.gd`.
- **`linesCross()` in `page_logic.js`** misses a crossing that falls exactly on the point where two parts of a road meet.
- **`test_map_grades.gd`** pins three depths that come from its own output.
- **Node 26.13 stopped with exit 139** in some runs of `try_page.mjs` on the owner's computer, with no check failed. Nothing
  in our scripts explains it.
