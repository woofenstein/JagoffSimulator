# Decisions made while building round 2 of the flat map

December 29, 2026. What the owner should look at is in [map/round-02/changes.md](map/round-02/changes.md). This is the
full record, copied from the build ledger: each decision taken on the owner's behalf, why, and what it costs if wrong.
T1 to T8 are the tasks of [the plan](superpowers/plans/2026-12-28-stage2a-round2-notes-and-gaps.md); 2b is the 3D stage.

## The ones you are most likely to have a view on

**Every decision can be reversed**: say which one, or describe what you want.

- **The trails follow the river bank and join no street.** They go under every bridge.
- **The Passage goes on past McKeesport to the edge of the map**, over the Riverton Bridge. The Youghiogheny, which it
  follows there, is not drawn.
- **The trail is drawn on top of the Parkway East along the Mon Wharf.** The shrunken bank has no room for both, so it is
  sorted out in 3D.
- **Lake Drive stops beside the zoo** until you say where it comes out.
- **Rialto Street stops at Lowrie Street.** The flat stretch beyond is left out.
- **Squirrel Hill's exit is one short ramp I drew by hand.** The street data has no line for it.
- **Bates Street runs on 65 m by hand** to reach Second Avenue.
- **Ohio River Boulevard stops about 650 feet short of the city's edge.** The ground drops too fast there for it.
- **Lawrenceville, Oakland and Shadyside have their names on Butler Street, Forbes Avenue and Walnut Street.** By the
  middle of its outline, Lawrenceville stood in the cemetery.
- **Parks, the cemetery, the zoo and landmarks show their names only when you zoom in.**

The rest of this page is in engineers' language.

## Decisions, in the order they were made

1. A: T3 also makes MapReference load lanes.json (ids `lane:`, like road lines) and take `more` without a fault; T4 puts `more` to use — each task leaves `check` at exit 0 — if wrong, a few lines move.
2. B: MapData reads parody names from res://data/names.json whatever the map folder; tests use real ids and one that does not exist — one names file for the game — if wrong, one parameter.
3. C: the near-end rule (an undeclared end within 15 m of a road is listed) treats trails as crossings do: due for parkway and ramp only — a riverside trail passes many street ends — if wrong, more declared passes.
4. D: notes 1, 2 and 3 are one step of T6 with their tests written together — if wrong, nothing.
5. (models): opus for Tasks 1 to 5 and their reviews; fable for Tasks 6 to 8, their reviews and the final review; opus if Fable's limit is hit — the owner's rule and "Feel free to use Fable again where needed" — if wrong, money or a weaker seat.
6. Task 1 matches GUT's "[Risky] ... did not assert" lines and not the Risky/Pending total — the message then says what is wrong, and rows of a parameterized test count too — if wrong, one pattern.
7. before review, the drive's two end labels get a choice of side inside the same fit — the plan's "no more than one step smaller" is not met without it, it gives Sharpsburg and Aspinwall their names back, it should let the allowance go, and Task 5 adds more names to the same page — if wrong, a drive's own label sits below or beside its dot instead of above it.
8. "never leave the map" for the end labels binds at the whole map and closer, and in the four windows at any zoom; a phone zoomed out past the whole map is excused — in 310 of the 348 failing pairs the label is wider than the map, so nothing can place it, and the reviewer grades it Minor — if wrong, a cut-off label in a view nobody needs.
9. the one-size rule binds the listed drives; hand-clicked pairs only have to show both ends — the plan's step names the listed drives — if wrong, a name to bring back near the Point.
10. review Minors 2 to 5 of Task 2 ride along with Task 5, which opens the same function — cheaper than a round of their own — if wrong, a larger Task 5.
11. Rialto Street ends where it crosses Lowrie Street; the flat 235 m beyond is left out — the climb is what the owner named — if wrong, one line to lengthen.
12. Task 3's `brings_no_places` for the trail and Baum's second Census name stand — old rows had to stay unchanged; without the bridge piece Baum joins nothing — if wrong, two entries of road_list.json.
13. Task 3 Minor 4 (`more_real` silent on an unknown id or before project()) rides along with Task 4, its first caller — if wrong, nothing.
14. the four source files outside Task 4's list stand (map_place_checks, map_page_checks, map_page_data, page_map.js) — without them a trail passes as a main street and the detached pieces move three names — if wrong, small hunks to take out.
15. `extent` leaves grounds and landmarks out — counting them could shift the height grid and with it every road's cut — if wrong, a ground far outside everything would be cut off the drawing; none is planned.
16. Task 4's review Minors ride along: 1 and 5 with Task 6 (before the zoo is drawn by hand), 3 with Task 7 (the refit), 2 and 4 with Task 8 (the trails) — each belongs to code that task touches — if wrong, small.
17. parks, cemetery, zoo, reservoir and landmarks may go unnamed at "Whole map" — the plan has them give way to every name shown today — if wrong, a rule for which old names yield. Say it to the owner with the drawing: zoom in to read them.
18. a road's repeated name within 700 px is left out ("Federal Street" on the real map) — follows the controller's note — if wrong, limit the rule to the new names.
19. "a name that is there twice shows once" wins over Step 4 for "Federal Street" — the brief says the controller's notes win — if wrong, one condition.
20. Task 5's review Minors 1 (700 px rule wider than a phone) and 2 (a note 31 m from the reservoir says only "near Highland Park") ride along with Task 6, in their own commit — both touch the owner's own notes 1 to 4 — if wrong, two small hunks. Minors 3, 4, 5: deferred to the final review. Minor 6: carried to Tasks 6 to 8 as a check.
21. `lawrenceville_centre` moves onto Butler Street, to the middle of the street's stretch inside nb:Central Lawrenceville, before the review — its centroid lies in the cemetery, and a local would see "Lawrenceville" on the graves — if wrong, one point.
22. the helper's commit trailer ("Claude Fable 5.2") stands — it is the model that wrote them, and history is not rewritten for it — if wrong, a cosmetic line.
23. the Commons' sides stay `main` — as `commons` was; the North Side's main-street drives cross there — if wrong, four words.
24. 36 m (game) from the cemetery gate is clear enough — the centre stands on Butler Street and attaches to it — if wrong, one point.
25. Task 6 Important 1 (plan-mandated: Lake Drive ends beside the zoo, not behind it) is parked for the owner — the data has no street at its north end and only the owner knows where it comes out; asked twice in the session, and it goes in the round 2 list as not done — if wrong, one road to lengthen.
26. "a named road within 60 m" in my ride-along meant the things a note can be near today (places, trails, grounds, landmarks); streets are not among them and stay out — if wrong, a feature for round 3.
27. Task 6 Minors 1, 3, 5, 6 ride along with Task 7 in a commit of their own; 7 is settled by Task 7 at the refit. Deferred to the final review: 2, 4, 8, 9, 10, 11.
28. the Squirrel Hill interchange is a short ramp drawn by hand, from Beechwood Boulevard where it runs beside the parkway west of the tunnel to the parkway — the plan asks for the interchange, and a local would miss the exit before the tunnel — if wrong, one road of 51 m to take out.
29. Bates Street's join with Second Avenue stands, with the two drives it shortens — the row points at Second Avenue 60 m off, and both drives stay in range — if wrong, one join.
30. Ohio River Boulevard may stop 200 m (real) short of the city's edge — editing a hill for 60 m of map is worse — if wrong, one hill edit.
31. Oakland's and Shadyside's centres move onto Forbes Avenue and Walnut Street, their main streets — a drive "to Oakland" that ends on Bates Street reads wrong to a local; Friendship stays — if wrong, two points.
32. (I1): the test from Penn Avenue stands for the brief's — it holds that Downtown reaches the bridge's street and that street reaches Troy Hill over the bridge, which together are the drive asked for; the owner's note says where the bridge leads, not that it is Downtown's quickest way — if wrong, one test.
33. (I3, replaces the earlier Bates ruling): Bates Street is carried on by hand all the way to Second Avenue (about 60 m from its row's end), crossing the parkway's line, where the interchange is — the row points straight at Second Avenue, and then no car crosses ground without a road — if wrong, 45 m of road to take out.
34. of Task 7's Minors, 1, 3 and 4 ride along with this round (two source texts, one test's order); deferred to the final review: 2, 5, 6, 7, 8, 9 (for 2b), 10, 11, 12.
35. (I3): `_near_ends` in map_roads.gd counts an end as covered when the two roads really cross or touch within twice JOIN_REACH_M (30 m) of that end along its road; ends against ends keep 15 m — a junction by reach is for a road that stops short, not for one that already crosses — it also settles Minor 2 (Hazelwood with Beechwood) — if wrong, one constant.
36. (I3, second test): the bound is not a distance but a length: no leg of a listed drive is 0 m long — a car does not pass over a road it does not drive; round 1's joins by reach of up to 10.6 m stand — if wrong, one test.
37. (I3): the five second junctions may go (Hazelwood/Beechwood, Parkway East/William Penn Highway, Parkway North/McKnight Road, Route 28/40th Street, Spring Garden/Chestnut) — each pair still meets where it crosses, and no listed drive changes; the plain search in test_map_roads.gd takes the same bound, written out on its own — if wrong, one constant.
38. (I3, second test): a 0 m leg is allowed where the roads meet in one place (the car does not move), and fails where the car steps over 1 m across it — Downtown's `second_ave 0.0-0.0` is three streets at one corner; if it steps more it is named in the test as known, for round 3 — if wrong, one test.
39. way A with those two places as rows — the Passage keeps to the south bank to the Riverton Bridge, crosses on a second span, then runs by hand over the Fifteenth Avenue Bridge's place to the Census line's start, and on to the cut at point 31 — it keeps the owner's "all the way south" to the map's edge, on real places — if wrong, one piece at the far edge. The Youghiogheny itself is not drawn: round 3 if the owner wants it.
40. `level_crossings()` keeps two trails that meet undeclared — the only place a forgotten join shows — if wrong, one line.
41. map.json, test_map_round1.gd's counts and the point list of the reference tool join Task 8's files.
42. the trail passes under every bridge, declared, and joins no street — a bank trail does pass under — if wrong, one join a place. Where a rider gets on is asked of the owner and goes to round 3.
43. the passes that are thin or the wrong way up (38 of 41 with the round 1 ones) are for 2b, where bridges get their real clearance — nothing in the flat drawing shows it — if wrong, heights to set in 2b.
44. the hand stretch along the Youghiogheny's shore stands though no test can hold it to that shore — the river is not in the table; if the owner wants the river drawn, round 3 takes it in and the test follows — if wrong, 56 points far outside the city.
45. Task 8 Important 1 (plan-mandated: along the Mon Wharf the Passage's line lies within 4 m of the Parkway East's centre line for 314 m and within 8 m for 864 m, game metres, so on its lanes) — parked for 2b, where the wharf and the parkway get their real widths and heights: the bank there is 11 to 18 m (real) from the parkway's line, so no line on the map has room for both — the entry's `source` and the design say so with the figures (final fix wave), and the owner is told — if wrong, a stretch of trail to move in 2b.
46. the one fix wave takes Important 1 and 2 (source and §11a) and Minors 1 to 8 and 15 — wrong in what the owner sees, or would mislead round 3 — if wrong, small hunks. Important 3 and Minors 9 to 13 are lines of changes.md (Task 9). Minor 14 (duplicated test set-up) is left for round 3.
47. every deferred minor the final review marks "leave" is left, for its reason in final-review.md's table — if wrong, polish.
48. all of "Declined to judge" stands as set aside: placements and names go to the owner; thin passes to 2b; overlaps, sharp curves, speed with hundreds of roads to round 3; the exercise list and name counts are Task 9's — if wrong, a line for round 3.
49. the measured 863 m stands in place of my 864 — it was measured on the built map — if wrong, a figure in a note.
50. 10 m as the upper bound of the known step Downtown stands — under the 15 m reach, over today's 6.07 — if wrong, one constant; round 3 looks at that corner.

## Small findings, and what became of each

As the last review settled them. Everything marked "Fix now" is fixed.

| Finding | Fix now / leave | Why |
|---|---|---|
| T1: `pending()` and skipped scripts exit 0 | Leave | None of ours uses either; needs a check of its own |
| T2: hand-clicked drives near the Point lose a name; phone zoomed out past the map | Leave | Ruled; rare views |
| T2 Minors 2-5 (rode with T5) | Leave | Done or upkeep |
| T3: lanes can double back unseen; bare KeyError | Leave | No lane of today; carry to whoever lists lanes next |
| T5 Minor 3: end-name check does not bite on the small map | Leave | It bites on the real page |
| T5 Minor 4: `labelsNow` 270 lines | Leave | Upkeep; round 3 opens it |
| T5 Minor 5: switch check misses a change that ignores the switch | Leave | Needs a second page to compare with |
| Carry r3: the label search goes through every label for each road | Leave | Round 3 must measure it with the side streets in; put it in that plan |
| T6 I1 (parked): Lake Drive | Fix now, in words | changes.md must say note 1 is half done and ask (Important 3) |
| T6 Minor 2: "the whole of its census line" pins ends and length | Leave | test_map_round1.gd:609 guards the points |
| T6 Minor 4: `south_commons` joins `sandusky_st` by reach | Leave | 0.42 s; goes with "room between roads" in round 3 |
| T6 Minor 8: note 8 test holds a far drive's first roads | Fix now | Drop one assertion; round 3 will trip on it (Minor 5) |
| T6 Minors 9, 10 | Leave | Speed of a test; a true source |
| T6 Minor 11: the zoo's square | Leave | The owner is asked |
| T7 Minor 2: Hazelwood's second junction | Leave | Settled by the 30 m ruling |
| T7 Minor 5: `spans[0]` taken for the tunnel | Leave | Right while the parkway has one span off its bridges; 2b |
| T7 Minor 6: 187.8 s | Fix now | One line (Minor 4) |
| T7 Minors 7, 8, 11, 12 | Leave | A doubled assert, a test's name, a commit message, a figure |
| T7 Minor 9: the jog at the foot of Rialto Street | Leave | For 2b, when the junction is built |
| T7 Minor 10: `nearestThing` rests on the order of grounds | Leave | map_page_data.gd:225-228 sorts them; it holds |
| T7: `KNOWN_STEP_M` 6.1 within 0.5 | Fix now | One line (Minor 4) |
| Carry r3: Downtown's 6.07 m step | Leave | Round 3, Downtown's cross streets |
| Carry r3: room between passing roads; dead ends | Leave | Round 3 |
| Carry r3: centres that attach to a highway | Leave | As in round 1 |
| T8 I1 (parked): the Passage on the parkway's lanes | Fix now, in words | The promised figures are missing (Important 1) |
| T8 passes thin or the wrong way up (38 of 41) | Leave | 2b; the report prints them |
| T8 Minor 1: no test that a trail joins no street | Fix now | One assertion; holds a ruling (Minor 2) |
| T8 Minor 2: bank rule at points only, any bank | Leave | Measured right by the task's reviewer |
| T8 Minor 3: :1146 asserts nothing | Fix now | One line (Minor 1) |
| T8 Minor 4: the inlet's 19 m by slack | Leave | Two points |
| T8 Minor 5: the mark follows the rounded step | Leave | The test compares the true figure |
| T8 Minor 6: two trails undeclared, untested | Leave | No such place today |
| T8 Minor 7: the ledge loop runs over nothing | Leave | Right while there are 0 level crossings |
| T8 Minor 8: `over` read only by a test | Leave | Harmless |
| T8 Minor 9: the hand stretch on its stated figure | Leave | Ruled; see Minor 6 for the rule itself |
| T8 Minor 10: riverton west/east lie north/south | Leave | Not shown; rename when the river is drawn |
| T8 Minor 11: `level_crossings()` called twice | Leave | Speed of a report |
| For Task 9: §11a and the second crossing | Fix now | Important 2 |
| New here: a note anywhere reads "near" a trail (Minor 8) | Fix now | The owner's round 2 notes are written with it |
| New here: the real-map shape test leaves the zoo out (Minor 3) | Fix now | A few lines; round 3 adds grounds |
| ⚠️ T8: bridge side, the seam at `riverton_bridge_east`, where the trail leaves the bank | Fix now, in words | They go in changes.md as questions |
| Questions: Lake Drive's north end; the buildings' sizes; the zoo's outline; where a rider gets on | Fix now, in words | changes.md |

## Small findings as each task left them

- Task 1: minor (deferred): pending() tests and skipped scripts still exit 0 (none of ours use either); a pending() row hides later empty rows.
- Task 2: minor (deferred): hand-clicked drives near the Point at 1280x720 open can still lose or shrink a name (5 of 150 random pairs, 66 before); a phone zoomed out past the whole map, 24 of 6162 pairs run off the edge.
- Task 3: minor (deferred): extract.py lanes, two stops on one piece can double back unseen (no lane of today); a mistyped `within` stops with a bare KeyError. Fix before anyone lists more lanes.
- Task 5: minor (deferred): 3 end-name check does not bite on the small map; 4 labelsNow 270 lines; 5 "take no name from the map" misses a change that ignores the switch.
- Task 7: minor (deferred): the comment of test_every_road_names_its_reference_line stands over HAND_ROADS (test_map_round1.gd:497-502): rides along with Task 8; KNOWN_STEP_M 6.1 can fail at a refit.
- Task 8: minor (for the final review): 1 no test that a trail joins no street; 2 bank rule only at points; 3 test_map_round2.gd:1146 asserts nothing; 4 inlet's 19 m by slack; 5 the 0.5 m mark is rounded (map_cli.gd:192); 6 no test of two trails undeclared; 7 ledge loop runs over nothing; 8 `over` read only by a test; 9 hand stretch on its stated figure; 10 riverton west/east lie north/south; 11 level_crossings() called twice.

## Carried to round 3

- the search for a name already shown goes through every label for each road; measure again with side streets.
- (room between passing roads): Ohio River Boulevard beside California Avenue; Beechwood Boulevard beside the Parkway East; dead ends of Negley (both), Bates and Beechwood.
- the centres of North Shore and Deutschtown attach to the Parkway North, Downtown to Fifth Avenue, East Liberty to North Highland Avenue; the first two end a drive on a highway. As in round 1; not touched now.
- Downtown, `grant_st` > `second_ave 0.0-0.0` > `blvd_of_the_allies` steps 6.07 m on three listed drives.
- the note 4 test of the way by the cemetery's lanes can fail at a refit with no entry wrong.
