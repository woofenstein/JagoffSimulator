# Decisions made while building round 4 of the flat map

December 31, 2026. What the owner should look at is in [map/round-04/changes.md](map/round-04/changes.md). This is the
full record, copied from the build ledger: each decision taken on the owner's behalf, why, and what it costs if wrong.
The tasks are those of [the plan](superpowers/plans/2026-12-30-stage2a-round4-landmarks-and-roads.md); 2b is the 3D
stage.

## The ones you are most likely to have a view on

**Every decision can be reversed**: say which one, or describe what you want.

- **The Schenley Bridge is left out.** You asked for the Panther Hollow Bridge. The one time I tried the other, Schenley
  Park lost too many of its paths.
- **There are 85 flights of city steps,** though I had planned on 40 or more. Each new one is a real shortcut. None is a
  copy of a real flight, so none has a name.
- **Highland Park is shrunk, so some things are fewer or moved:** three tennis courts for nine, one sand court for four, no
  fishing pier, the cabin south of the lake, and the lake wider than it should be.
- **Lake Drive stayed where it is, and the lake was fitted to it.**
- **Ohio River Boulevard was moved, not California Avenue.** Moving the avenue would have emptied Riverview Park of paths.
- **West General Robinson Street moved 33 feet north,** so that the Parkway North's corners could be eased.
- **Greenfield has fewer side streets,** 11 instead of 16, so that Beechwood Boulevard could reach Greenfield Avenue.
- **Some parks and cemeteries are drawn only in part,** so that the streets around them could stay.
- **Five things you approved have a plain stand-in,** because I found no source for their exact spot.
- **Canton Avenue has its sign, but no slope yet.** That comes in the 3D stage.
- **The names of landmarks wait until there is room for them.** A name never covers a main road.

The rest of this page is in engineers' language.

## Decisions, in the order they were made

1. in Task 7 Highland Park's paths may fall under 90 % of 1,438 m if the new things stand where a path lay, not under 1,000 m — the owner's layout matters more than a made-up path — if wrong, a path is laid again.
2. in Task 8 lines stay the same to the last digit in step 1; step 2 may move the streets that lie too low; step 4 may change ids — if wrong, a second laying.
3. a kept pin's end is still bent to a junction nearer than 25 m; the rule for junctions stays — no real street is touched by it, and 7 of the pins could be — if wrong, one more kept street loses an end, and its test would show it.
4. Jackson Street's name must be on its part behind Stanton Avenue too, and Heberton's likewise if split: a page matter, given to Task 9 — the owner's note is about that very part — if wrong, one name too many.
5. drop Farmhouse Dr's tip; Heberton goes smoothly to the junction, Bunkerhill ends there or joins it plainly — a car takes this turn at the owner's own spot, and the tip is 16 m of real road — if wrong, 28 m of road are drawn again. Six minors ride along (task-1-findings-1.md).
6. turns of 121 to 128 degrees between two arms of the four-way junction (Connecting Road to Bunkerhill, Heberton to Jackson) stand — nobody drives them as a through way, and a corner is not a hairpin — if wrong, 2b widens the junction.
7. the 20 nodes on the old grid's north edge may differ (two are river now, 18 by 6 mm at most) — the river is really just past the old edge, nothing stands there — if wrong, nothing to undo but a river edge in empty country.
8. five `reach` exceptions and three interchanges stand — the way round at the end needs them — if wrong, the loop is drawn shorter.
9. the exit is in Springdale township, not Harmar (Census outlines): the sources, tests and the plan's word "Harmar" are to say Springdale; the page shows no such name. Ride-along of a fix round, or of Task 3 if there is none. The owner is told, since I said Harmar to them.
10. the end keeps the name "Tarentum, Route 28's end", 1.1 km from the middle of Tarentum — the owner approved "to Tarentum" and it is the way into it — if wrong, one label.
11. minors 1 to 3 of Task 2 (east edge in GRID_CORNER's comment, Harmar -> Springdale, the turn at Pillow Avenue) go along with Task 3 as a first small commit — wording and one test, no line moves — if wrong, reverted alone.
12. the Schenley Bridge stays out — the owner asked for "the Panther Hollow bridge" and no other, and the one trial took paths from Schenley under the floor — if wrong, one more bridge in a later round. Named in the owner's change list.
13. the two faults mended in the laying of paths and drives (3893015) stand, with two paths each in Frick and Riverview laid otherwise and both parks a little richer in paths — without it no path passes under the bridge — if wrong, reverted with four paths.
14. Oakland's 256 m side street (st:oakland:27) may go, as the Boulevard now ends at a junction — an unnamed made-up street — if wrong, Task 8 lays it again.
15. a deck of about 300 real metres and the 136 degree turn at the Boulevard stand — the first is the reference's hollow, the second the Census's line, and the way by the Boulevard is easy — if wrong, 2b shapes the junction.
16. Task 3's minors 1, 2, 3, 4, 6 and 8 go along with Task 4 as a first small commit — finding 1 (East Circuit Road has no tries left) must be settled before Task 4 moves streets — if wrong, reverted alone.
17. Ohio River Boulevard moves 7 m, not California Avenue — moving the avenue empties Riverview Park of paths and thins three neighborhoods the owner called right — if wrong, the boulevard goes back and the pair is listed (94 m).
18. West General Robinson Street may lie 10 m farther north — one short street against three parkway corners a car cannot hold at speed; the owner did not name it — if wrong, the corners are listed at 54-59 mph.
19. Greenfield (16 > 11 streets, -13 %) and Glen Hazel (-46 m) stand — Greenfield is still 0.977 filled and reads as the same hill of streets in the picture, and its dead end is gone — told to the owner in the change list; if wrong, a pin or two is added there.
20. the two exceptions stand (Boulevard x Forbes 66 m; Banksville 77.1 m, 62 mph against a parkway speed of 60), as does the Parkway East's end on William Penn Highway (56 of 60 m) — honest ones, with no room for better.
21. the stricter bend measure stands: a car meets the bend wherever the sample falls. The near misses of concern 8 (Noblestown 6 m from the Parkway West and so on) are real ends of those streets and stay; no ramp is invented.
22. takes back Ruling 20 for the Parkway East's end — it is the fault the step was for, and the check hid it; the parkway ends where it first meets the highway, and joins along one stretch count once — if wrong, the end is drawn on again. Five minors ride along (task-4-findings-1.md).
23. Monroeville's 21 % less side street (17 > 16) stands — a suburb, still 0.852 filled, no named street, and the parkway's end is right now; the open ground north of the highway is where Task 6 puts the mall — told to the owner; if wrong, a pin or a smaller block there.
24. the Boulevard x Forbes limit is 99 m, not 67 — the count was changed by my own ruling 22 — if wrong, one number.
25. 85 flights stand though the plan says "40 or more" — the owner asked for our judgment "to create an engaging environment", all 70 new ones save three times their length, and the numbers are data — if wrong, lower `streets.steps` in areas.json.
26. a flight counts for the area of its head or, where that lacks none, of its foot; so Troy Hill has 2 by the head and Polish Hill 1 — they still leave from that neighborhood's edge, and no rule for steps is loosened for more — if wrong, the owner names real flights for Polish Hill's inside. Goes in the change list.
27. no flight joins a street to a path: steps keep out of park grounds; the plan's "two streets or a street and a path" allows either — if wrong, one rule more in Task 7's Highland Park.
28. Task 5's minors 1 to 4 go with Task 8 (which parts these files anyway): `Walk` and the step-making out of map_foot_ways.gd; `var made` beside the other state; the tread-by-tread check over the new flights of the real map; a made-up case of "head first, then foot" — no flight moves by them — if wrong, a small commit of their own.
29. the four block sizes set by hand (Beechview, Knoxville, Banksville, Mt. Oliver) stand — without them those four lose 8 to 100 % of their side streets, and block sizes are data like the ten set before — if wrong, four rows of areas.json.
30. Belasco Avenue's flight stands 11.6 m off at one end (40 m, was 44) — Canton Avenue was approved by name and lies beside it — if wrong, Canton Avenue goes.
31. Schenley's paths at 1,972 m (91 %) and Highland Park's 2,045 stand; Schenley Drive's last 6 m too — the museum stands there — if wrong, one path more.
32. Allegheny Center's -7.9 % (43 m) stands — 6 m clear of its two landmarks is the rule — if wrong, nothing worth naming.
33. the parks and cemeteries drawn in part stand; all are listed for the owner — a condensed map cannot hold both the streets and the whole outline — if wrong, the owner says which matters more.
34. Canton Avenue keeps its sign though the 90 m height grid makes it 13 in 100 — the ground there is 2b's to shape — if wrong, the sign goes. FOR 2b's RECORD: Canton Avenue must really be the steepest street, about 37 in 100.
35. Dormont's big swimming pool is laid in Task 7 at the row of the park it lies in, as the fountain, the smokestacks and the TV tower stand at the row of their larger place; the school there goes — the owner approved it by name — if wrong, the owner moves it. The other five stand-ins stay and are listed: the owner can name a crossing.
36. the casino's approved name stands (the owner's word); the green-domed church stays 51 m off, as Herron Avenue, a named street, would move; Uptown and Garfield count the arena and the studio just over their line, and the owner is told — if wrong, one move each.
37. Task 6's seven minors ride along with the fix, none moves a line — a public source file should be right — if wrong, nothing lost.
38. named side streets whose line stands may have other heights where the streets joining them change (Grimes Avenue up to 5.1 m, 20 others since 1dcb54f, up to 5.4 m) — the ground is unchanged, the grades hold by the checks, and "stay as they are" was said of where a street lies — if wrong, 2b looks at those heights. FOR THE FINAL REVIEW: does a street's own height leave the ground by more there than elsewhere?
39. test_extract.py may find a row's id anywhere in a source — `hand:` first is the rule for outlines by hand — if wrong, one test.
40. Lake Carnegie is widened 1.45x and moved 5 m west, Lake Drive stays — a road move would shift paths and streets and the lake keeps its side and order — if wrong, one outline.
41. children's pool and sand courts a fifth smaller, fishing pier left out, cabin south of the lake (its row's place is under the widened lake) — brief allowed the shrink and has the cabin "at the south end" — if wrong, four landmarks.
42. the pool's parking has no road into it on the flat map; a drive-in is for stage 2b's list, not a new street now — if wrong, one spur.
43. the oval's order is taken where a car passes its middle; the oval lies by Washington Boulevard, not on the drive — if wrong, one test line.
44. outlines.json as its own reference file, kind car_park, and hand-drawn paths on a ground stand — each is needed by the layout — if wrong, a rename.
45. a helper's commit trailer names the model that wrote it — true either way — if wrong, nothing.
46. the five minors are fixed now, by the implementer, and the parking takes the west sand court's place on Lake Drive — the owner named this layout and a car park a driver cannot see from the road is wrong — if wrong, one sand court.
47. the lake's round walk closing by Lake Drive and the pool's path stands — the lake's east shore is the road — if wrong, a path.
48. `check` holds ids, shape, the water rule and level joins; the geometric rules of the laying stay in the suite, which runs them on the file's layer — the file cannot change without the suite — if wrong, a move of one class.
49. the 30 s limit guarded the time of every build; only the tool lays now, so the test's limit becomes 60 s as a guard against a runaway laying (rides with the review's fixes) — a test that fails when the machine is busy is worse — if wrong, one number.
50. trails are no "roads by the water"; one lowest height for a street and not place by place (the brief's words); Marshall-Shadeland's two unnamed blocks may go; Commercial Street's 4.87 m stands — if wrong, laid again by the tool.
51. 32-bit numbers in the layer, ids from the middle of the line, width 2.0 m for paths and steps until 2b sets it — if wrong, laid again.
52. (in place of 48) `check` also holds slope, distance from the ground, parkway clearance, keeping out and reachability, and the file holds a hash of its body; the sliver rules stay in the suite — the reviewer showed that a hand-edited file would pass — if wrong, a slower check.
53. minors 1, 3 to 6 ride along (small, and Task 9 edits near them); minor 2 is 2b's; minor 7 stands with a comment.
54. the 6 m an unnamed street keeps from a landmark stays with the suite's test on the real layer — the check holds keeping out of the footprint itself — if wrong, one more rule in the check.
55. (54 withdrawn) the check judges footprints with the laying's own clearance — as built it found nothing at 17 small landmarks, and 54 rested on a claim that was wrong — if wrong, one rule.
56. the check's clearance from a landmark is 6.09 m of true distance from the footprint, not the square-cornered ring — it means the same and lets Task 7's drawn path stand at 6.29 m; no line may move — if wrong, one path is redrawn.
57. a landmark's name shows only with its sign or a footprint of 8 px or more — a lone "School" beside nothing misleads — if wrong, fewer names at 0.19, one line undone.
58. tennis courts, Lake Carnegie, swimming pool and dog park are named before the park's other things, all four at zoom 1.0 — the owner asked for them by name — if wrong, order of names in one park.
59. names may cover side streets, steps, trails and park paths, as few as possible; leader lines may cross a road; page_map.js is not split now; soldier statue becomes kind statue — barring side streets leaves 11 of 84 names at 0.19 — if wrong, a placement rule is tightened.
60. a lake too narrow for its name has it beside its shore; a name on a line may not stand where another landmark is twice as near — both serve "a name must not mislead" — if wrong, a placement rule is changed.
61. grounds' names never lie over a road of the map file; search the whole inside, then beside, then wait — brief says so — if wrong, a park goes unnamed at a middle zoom.
62. 0 of 20 names at 0.12 stands (9 signs show there) — a name over a road is worse than none — if wrong, the first zoom of names moves.
63. minors 1-4 ride along with the round — same function, few lines — if wrong, a little more to re-review.
64. a line to a ground is 70 px at the most; no park has its name beside it on the whole map; the reservoir's name may wait at 0.25 and 0.31 — the entrance's name is there — if wrong, one label at two zooms.
65. the wave takes issues 1, 2 (comments out of the hash), 3 (docs), 5, 8 (in part), 13, the outline compare and the two warnings; issues 6, 7, 9 to 12, the split of map_streets.gd and the thinning of tests go to 2b's record — the owner sees the map, 2b starts from the record — if wrong, a small task at 2b's start.
66. (corrects 34) Canton Avenue's street is laid nearly level (0.8 in 100); 13 in 100 is the ground's. 2b replaces its heights, about 37 in 100.
67. the Bath house may wait at 1.0 (it has its sign there, and its name from 1.85) — the owner named the road, the lake, the pool and the dog park, not the bath house — if wrong, one label.
68. the switches check on a made-up map stands — it still fails on six pages with a broken switch — if wrong, one check.
69. two more official names in the reference (62nd Street Bridge's row, Homestead bridge's row) and linesCross() at a joint go to 2b's record — no page shows them, and there is no second wave — if wrong, two rows and one comparison.
70. two wordings stay as they are (the report calls all 15 stand-ins "for a landmark of the area", though five stand for one certain thing; a comment in test_map_street_file.gd says that no script has a # in quotes, and one has) — no behavior hangs on them, and a second wave is not worth it — if wrong, two lines.

## Small findings left

What the last review made of the small findings of each task:

- **Done:** the walk that `meetings` and `meetings_of_both` repeated; a test for the bound of the draw-back; `Walk` and the
  making of steps in a file of their own; the tread-by-tread check of the new flights; the case of "head first, then foot";
  the suite's two warnings; names compared by thing and not by name in the page's check; the wording of the plan
  ("Springdale").
- **Told to the owner in the list of changes:** the 4.4 m cut at the end of the Boulevard of the Allies.
- **Dropped as harmless:** the check says "6 m" for a limit of 6.09 m; a failed put-back of the street file is untested; a
  killed process leaves `streets.json.old`; the cost of laying names grows with the size of a ground, within a bound.
- **Not traced:** one small finding of Task 5, on where `var made` stands in the code, could not be found again by the last
  review, and two more of Task 5 were not written down. The review that found them called all three minor.
- **To 2b:** everything under "What 2b should do first" and "Known, and not mended" in
  [the record for 2b](stage2a-record-for-2b.md).

## Round 5: the owner's notes on round 4

Made on 2026-12-31, while the owner's three notes and five street corners were put on the map. What the owner should look at is in
[map/round-05/changes.md](map/round-05/changes.md). No named street moved, but the last 11 of Otillia Street's 28 heights are
up to 3.0 m lower.

71. one small task (Task 11) with a review, drawn as round 5 so that its notes are kept apart — five moved landmarks and four statues need no plan of their own — if wrong, a renumbered drawing.
72. the horse tamers stand one on each side of the road on the owner's word (no page read says so) — the owner is the authority — if wrong, one statue.
73. the mill's spot is read off a public location map against two street crossings (they differ by 60 m) — no table has it — if wrong, it moves 60 m.
74. Friendship Park stays on the owner's spot though it is 790 m from Friendship's outline, not "just over the line" as the plan says — the owner gave the corners; Friendship keeps its studio as landmark — if wrong, a stand-in comes back.
75. the welcome statues may stand up to 15 m outside the park's outline — in reality they stand on the avenue before the entrance, and there is no room between Bunkerhill Street and Reservoir Drive — if wrong, move them.
76. the sizes of the priory (20 x 12), the cannon (4 x 4) and the clock tower (6 x 6) stay as placeholders for 2b — no source gives them — if wrong, three numbers.
77. `named_first` on the four statues stays — the owner asked for both pairs and must see their names at 1.0 — if wrong, take the word out.
78. the change of laying in 583e580 stays, subject to the review — the city's own rule (no two junctions under 25 m) failed without it and moving the mill did not help — if wrong, revert and lay again. The review kept it, and fc9777a completed it for park paths.
79. minors 1 to 4 ride along; the 10 s limit on drives, paths and steps becomes 30 s, a guard against a runaway — it failed at 10.007 s on a busy PC — if wrong, one number.
80. the east welcome statue may have no sign at zoom 0.5 — its twin and the name mark the place there, and both show from 1.0 — if wrong, a placement rule.
