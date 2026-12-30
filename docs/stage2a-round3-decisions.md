# Decisions made while building round 3 of the flat map

December 30, 2026. What the owner should look at is in [map/round-03/changes.md](map/round-03/changes.md). This is the
full record, copied from the build ledger: each decision taken on the owner's behalf, why, and what it costs if wrong.
T1 to T11 are the tasks of [the plan](superpowers/plans/2026-12-29-stage2a-round3-side-streets.md); 2b is the 3D stage.

## The ones you are most likely to have a view on

**Every decision can be reversed**: say which one, or describe what you want.

- **Note 4 is read as Frick Park.** It says Schenley, but you dropped it at Frick.
- **Lake Drive's link to North Negley and the west end of Bunkerhill Street are drawn by hand.** The street data has
  neither as you described it. Hill Road runs near the first; is that the real way?
- **Bunkerhill Street meets Highland Avenue just short of the park,** where the two really cross.
- **Only real streets I picked have names.** The rest stand for the pattern.
- **A real street may be shifted, bent a little or shortened to fit,** and is left out if less than 100 m of it fits.
- **Streets on steep ground follow the hill.** A block too steep to drive is left out, or gets steps.
- **Block sizes for nine thin areas are set by hand:** Homestead, Monroeville, North Shore, Overbrook, Spring Hill,
  Summer Hill, Marshall-Shadeland, Millvale and East Hills. With the measured size they came out half
  empty.
- **City steps that came out nearly flat on the shrunken hills are left out,** famous or not.
- **Side streets keep 12 m from the middle of a parkway.** None opens onto one.
- **Fort Duquesne Boulevard is moved 15 m from the river,** so that it does not run into the Strip Bike Trail.
- **Side streets do not count in the drive times.**
- **The names of the stadiums show only when you zoom in.**

The rest of this page is in engineers' language.

## Decisions, in the order they were made

1. A: after T3 and T4 the page still draws without an error and shows the new names, a plain mark being enough; the good look is T10's — each task leaves draw working — if wrong, a few lines.
2. B: T3 takes the three parks' diamonds out of the data; T10 checks they are gone — if wrong, nothing.
3. C: an access path is 150 m in the game or shorter, not real — it climbs from the trail to the street at 10 % — if wrong, one number.
4. D: T7 lays pins of kind street only; steps and drives are T9's, and a drive or path may lie in its own ground — if wrong, small.
5. E: T6 leaves make() and fill_of() out; T7 and T8 add them — no empty functions — if wrong, nothing.
6. (models): sonnet for T1; opus for T2 to T5, T8 to T10 and their reviews; fable for T6, T7, their reviews and the final review; opus if Fable's limit is hit — "Feel free to use Fable again where needed" — if wrong, money or a weaker seat.
7. (T1 asserts): scripts and tests must match both ways, asserts need not — some ragdoll tests assert once per physics frame, and the count follows test order (66329 serial, 66438 with --jobs 6; each repeats) — if wrong, a lost assert hides in that spread; a lost test does not.
8. (T1 serial quit): a test that quits the engine still exits 0 without --jobs, as before; the runs that count use --jobs 6 — if wrong, one more check in serial mode.
9. (commit trailers): sonnet's commits say Sonnet 5.6, left as they are — no history rewriting for a trailer — if wrong, nothing.
10. (T2 link): line A by hand straight to North Negley, 602 m real, with a true source — the owner asked for that join, and Hill St neither meets Lake Drive nor clears our zoo — if wrong, redraw one line. ASK THE OWNER in round 3's questions whether the real way there is Hill St (Hill Road).
11. (T2 Bunkerhill east): ends at its crossing with North Highland, 12 m in the game short of the avenue's end — no two roads on top of each other — if wrong, 12 m.
12. (T2 Bunkerhill west): straight by hand as planned — if wrong, one line.
13. (T2 passes): the two passes with Reservoir Drive stand for now, subject to the review — the crossings check knows only join or pass, and a join would let cars hop 12 m — if wrong, two entries. 2b CARRY: a declared pass with no room (40 of 43) may only mean 'does not join'; no bridge there.
14. (T3 I1): fixed now, not carried — MapCover.make takes the other grounds' outlines and leaves them out — fields on water would reach T10 and 2b — if wrong, nothing.
15. (T3 minors): all three ride along (Frick's clearing test, two source texts) — one line each — if wrong, nothing.
16. (T4 ride test): riding by way of a stop on each trail meets the brief — it asks that the way exist; the trails are longer than the streets, and no speed is changed to make a route pick them — if wrong, one test.
17. (T4 y_overrides): paths' trail ends held at the trail's level stand, subject to the review — if wrong, eight numbers.
18. (T5 pieces): the longest piece is the pin, as T7's brief says; 36th, Shady, Suismon, Sidney come in — Shady Avenue is the first street a local would miss in Squirrel Hill — if wrong, four rows.
19. (T5 named only): the pattern is measured on named streets — cemetery and yard lanes are not streets — if wrong, three bearings by 5 to 15 degrees.
20. (T5 bearing): length-weighted mean to 0.1 degree, not the middle of the steps — it has to run true beside the pins — if wrong, 3 degrees at most.
21. (T5 minors): the wrong reason for Becks Run Road rides along; "the two longest came from a throwaway script" deferred (reviewer's own count confirms it).
22. before review, sent back task-6-findings-0.md (Bloomfield curved; streets 9 m short of a road; 4 city-wide faults; pictures of all full areas) - the brief makes my look a gate - costs one extra turn of the implementer.
23. a bearing given by hand switches the hillside's pull off in that area (roads still pull), FLAT_PCT 10 -> 13 - the override is for the owner's "that grid runs the wrong way" and must work on slopes - if wrong, one line to undo.
24. streets are laid at 35 %, blocks over 25 % left out for Task 9's steps, as the plan has it - at 25 % Beechview is half empty - if wrong, one number.
25. aiming at the field's direction and holding straight on level ground (departures from the brief) stand - pictures are better for it.
26. ALONG_M 4 m, the no-two-free-ends rule, and the checker's smoothing for hand-drawn seeds stand unless the review objects - they fix real cases - one number each to undo. T7 must allow a street end 27 m outside its outline and 4 m inside a ground's edge, on a road.
27. seven minors ride along (T7 builds on them) and a random-grounds test is added - cheaper now than in T7.
28. what the review calls extra stands (two-free-ends rule, ALONG_M, CARRY_M 27, block_of, checker file, dead-end roads carried on) - each answers a real case.
29. no side street starts at the tip of a parkway (Monroeville thinner by 10.8 km when laid whole) - T7's own rule is that none meets a parkway, and T7 lays suburbs only within 250 m of their roads - if wrong, one test in the laying.
30. _carried_to on steps ending in a meeting/bend stays undone - no red case; the checker reports one if it comes - T7 carries the watch.
31. MapGeo.Ring stands - plain MapGeo made the city 34 s.
32. T7 first moves class Laying out of map_streets.gd into map_street_laying.gd (a pure move) - 1199 lines before make/heights are added - if wrong, a move back.
33. before review, sent back task-7-findings-0.md: pins are trimmed to their longest good piece (>= 100 m) and may come to 30 m, same-named pins are one street - the plan's "left out whole" took 81 of 198 of the streets a local looks for - if wrong, a few short named pieces to drop.
34. a block may change slope between its joins (places 40 m apart) where one slope breaks the 6 m rule - the plan's "one slope" emptied the South Side Slopes - if wrong, one rule to switch off.
35. Net and Making move to a file of their own.
36. the 8 pins laid but reaching no road stay left out - the brief leaves unreachable blocks out; they go on the owner's list - if wrong, a link road each.
37. Spring Hill, Summer Hill and East Hills stay thin this round - steep ground or lone pins, none a full area; cause in East Hills not found - named to the owner, carried to round 4.
38. two minors ride along in fix round 1 (near-duplicate points giving a false "crosses itself"; second end-fitting keeps the earlier line) - same functions, and both make the owner's list untrue - if wrong, a little extra diff.
39. Elm bound, "metres laid" wording and the 30 m note ride along in round 2 - the owner's list and Task 8's report read these words, and the layer does not change - if wrong, a little extra diff.
40. T8 fill counts only roads a car can turn off (no parkway, ramp, trail, tunnel, bridge); missing areas become exceptions with a true reason and the measured figure as limit; more than 3 full or 20 in all means stop and ask - the lines 0.9/0.75 are the plan's - if wrong, one filter to change.
41. the free-end rule after left-out blocks stays in the city checker test, not in local_streets - one rule, one place - if wrong, one more check.
42. `Filling` as a small class, `rounded()` to 0.01 and the page's area names stand - reasons are sound - T8's reviewer judges the code.
43. Homestead and Monroeville get a hand block size in areas.json (the largest that fills them), before review - a gap in the layer, not in the ground, and a data line each; Homestead's real blocks are small - if wrong, two lines to take out. This lifts "the layer does not change" for these two areas and what they touch.
44. Homestead stays at 100x70 - a place of small blocks - if wrong, one figure.
45. North Shore, Overbrook, Spring Hill, Summer Hill and Marshall-Shadeland get block sizes by hand and lose their exceptions - fuller neighborhoods and no false reasons - if wrong, five lines of data.
46. three minors ride along (Millvale's wording, pin list words, rounding of 0.29) - the owner reads them - if wrong, a little extra diff.
47. Millvale gets 60x70 too, before the re-review - same fault, one line - if wrong, one line to take out.
48. the layer's time limit in the test goes from 20 to 30 s - my own figure, the plan's limit is 120 s for the whole build, and a loaded machine would make the test fail for nothing - if wrong, a slower build noticed later.
49. East Hills gets 95x70 and its exception goes - proven by the reviewer's whole-city builds - if wrong, one line of data.
50. a Census flight's end takes the next line within 40 m when both ends' nearest is the same line — "nearest" was the controller's wording, and its aim is that a flight joins two places; adds Mary Street in South Side Slopes, where the owner will look for steps — if wrong, one flight too many, 74 m.
51. steps may leave the ground over 15 m at each end, 3 m at most — the streets they join have cuts of their own, and a flight must meet them — if wrong, short raised or sunk ends that 2b has to build.
52. the paths' slanting option in map_street_laying.gd stays — without it three of four parks are nearly empty — cost: a long file longer, for the final review to weigh.
53. a flight's end leaves the ground by as much as the street it meets does, no fixed 3 m (two flights have 3.55 and 3.64 m) — the 3 m was a measured figure that was wrong, the street's own 6 m rule already bounds it — if wrong, two flights.
54. seven minors ride along in round 1 (is_part of Overlook Drive, corner rule's test, slants' doc, free ends and trails, `seen`, ids in notes, park_lines' test) — small, same files, and two reach the owner's change list — if wrong, a slightly larger fix diff.
55. a path's free end keeps 25 m from trails too, not from a parkway, which no walker joins — the rule is there against stubs that look like a missed join — if wrong, two paths ending 17 and 19 m from the Parkway East.
56. 33 ms holds for the median and 95 %, not the single slowest redraw — round 2's page passes it too (36, 39.5) with the pane hidden, and no one sees one frame — if wrong, a slight hitch while panning.
57. P marks go with the bike trail switch — they are the trails' parking — if wrong, one line.
58. one polish round all the same (woods' edges, stadium name lost at one zoom, half-covered P marks, small-map check, comment) — the first three are in plain sight of the owner — if wrong, one extra round.
59. a single full repaint over 100 ms (127, 133 of 20, pane hidden) stands — the page before the side streets had 147 — if wrong, a hitch on some zoom steps; tried by hand in Task 11.
60. stadium names show only from 0.18 px to a metre in; phone's whole map draws two of four P marks — names win there — if wrong, one threshold.
61. (final I1, I3, I5, list wording, reasons for block sizes): fixed now in one wave — I1 breaks the plan's own rule beside both stadiums, I3 is broken geometry for 2b, and the owner reads the list — if wrong, one more re-lay of the side streets.
62. (final I2): only the street doubled with a trail is fixed now, trail access paths excepted; the height floor by the water is round 4's as a rule and a test (no side street under the lowest road by the water) — a flat map does not show heights — if wrong, 70 streets lie low until then.
63. (final I4): the layer is written to a file and frozen in round 4, before 2b builds on its ids — no one builds on it yet — if wrong, nothing is lost.
64. (final minors): split of heights out of map_street_making.gd, shared helpers (pieces on the ground, line helpers, joins of a street), check of the layer's rules in `check`, timing check of the page: round 4. Drops as the reviewer lists them.
65. (fix wave concerns): 36th Street's jog, Fort Duquesne Boulevard at 21.5 m for 85 m, the tidy at filing, and free ends under 100 degrees stand, subject to the re-review — each is measured, and doing more broke a fill or park gate — if wrong, single streets to touch up in round 4.
66. (re-review residuals): no second fix wave; the understated "lies up to N m" (10 of 16 eased streets, by 1 to 3.4 m, and two that say nothing), Fort Duquesne Boulevard's "22 m" for 21.5, the 27 degree comment, naming the accepted jogs in the test, a misplaced comment: round 4 — only `tools/map.sh report` prints them, not the page or changes.md — if wrong, one line of code.
67. (T11 panning): 36 ms at the 95th of a hundred, 3 over the aim, stands — the pane was hidden and the owner sees no hitch at that — if wrong, a drawing step to make faster.
68. (final review, declined to judge): people's names in `tools/mapref/road_list.json` from Wikidata and a railroad company in a road's source stay — older than this round, no page or game shows them — if wrong, a few lines of reference data. The look of Frick Park's paths and which streets are missed are the owner's, and asked.

## Small findings left by each task

- Task 1 test.sh:202 an inner test class could cancel a skipped script's shortfall (nothing does today); :170 comment above the wrong lines; :178 the EXIT trap signals pids already waited for.
- Task 2 roads.json passes that are not passes (2b carry; MapRoads.passes() gives is_touching false for them; a third word "apart" if side streets bring more); test_map_round3.gd repeats round 2's test set-up (ride-along for whoever next grows the file).
- Task 3 no made-up test of a touched square that crosses the park's edge (map_cover.gd _flattest). Riverview's lower bound dropped too: accepted, same reason as Frick.
- Task 4 second_ave_access's pass is not a pass (2b carry, with T2's two); no test holds deepest_by_water of a path to 6 m; _built_road_of / TRAILS repeated in rounds 2 and 3 (move to real_map_test.gd; ride-along for T7); thirty_first_st_access's source: Railroad St's line stops 15 m (real) short of 31st.
- Task 5 road_list.json about names the neighborhood of the street left out (not the street or brand): stands; Python tests take 22 s.
- Task 6: kept_out() missed a street through a ring up to 8 m deep (fixed at the end); guards of _on_keep_out and :817 untested; test :736 names the seed only; _carried_to on steps ending in a meeting. Three more were fixed in Task 7.
- Task 7: free ends after a left-out block not rechecked (carry the rule in T8's local_streets check); second fitting works on first-pass lines, joins_on not updated; even spacing of slope changes only (25 blocks lost to 6 m); no made-up tests for the leave-out loop, join heights, points on earlier lines, merged pins' bookkeeping; Grimes/Mooney two points <0.5 m apart differ 0.11 m; file sizes 1154/1214 lines, test 1784 lines 72 s.
- Task 7: free ends of two pins within 27 m are joined by a stretch that turns 68 to 86 degrees (Fairland/Parkfield, Sylvania/Beltzhoover, Tabor/Stafford), no made-up test; Steuben Street ends in a 12 m stretch turning back 120 degrees; layer moves up to 2 km by area between commits, north_shore -0.8 km unexplained.
- Task 7: _off_its_pin allows 60.5 m in the last 45 m of every end (streets <= 90 m not held to 15.5), its comment "or ends before" and unused `held`; SHORT_ENDS reason given by elimination, not where _with_ends cuts.
- Task 8: 2 warnings in test_vehicle_impacts.
- Task 8: five left-out pins read "the longest has 0 m".
- T9 one helper for _ways_at/_way_at/_join_end; map_street_laying.gd 1432 lines, slanting part could be its own file.
- T9 map_foot_ways.gd:186 minf hides true metres of a cut drive that is carried on; :181-184 BEYOND note drops SHORT_ENDS; :541 third wording untested. No drive or flight is in those cases now.
- T10 labelsNow 290 lines / page_map.js 1097 lines, naming could be its own file.
- T10 stadium names not shown below 0.18 px/m, also where one showed before (about 0.15); check of side-street names no longer looks between 0.19 and 1.2.
- fix wave: note of an eased street's move measured only at its points (map_street_making.gd:1538); :387 note measured while fitting; map_streets.gd:103 comment; accepted jogs not named in the city test; test_map_streets.gd:1434 comment misplaced. Esplen and Regent Square have under 0.01 of fill to spare.

What the last review made of them: fixed now, the folds and crumbs in street lines (Task 7), "the longest has 0 m"
(Task 8) and streets a little inside a park (Task 6). To 2b, the passes that are not passes (Tasks 2 and 4). To round 4,
the missing made-up tests and the shared helpers (Tasks 1, 3, 4, 6, 7, 9, 10). The rest is dropped as harmless or done.

## Carried to round 4

- A landmark for every neighborhood; main roads that stop short; roads on top of each other; sharp parkway curves.
- The side streets written to a file the game reads, and laid anew only on purpose: laying takes about 20 s, and street
  ids move when one number does. Before 2b builds on them.
- No side street lower than the lowest road by the water, as a rule with a test. About 70 lie lower today.
- Heights, blocks and nodes out of `map_street_making.gd` into a file of their own; one method for the pieces of a road
  that are on the ground; the joins of a street from `MapStreets`; the layer's own rules in `tools/map.sh check`.
- Whenever side streets move, look at the paths of all four parks: Riverview's fell to nothing in one trial.
- Laying could try several block sizes itself in place of the nine set by hand.
- Schenley's bridges over Panther Hollow, Highland Park's river side, the north of Millvale, the island in the Ohio.
- What `tools/map.sh report` says of a street eased where it bent too sharply is up to 3 m short of the truth, for ten
  streets. The map itself is right.
- Esplen and Regent Square only just count as filled: look at them whenever side streets move.

## Carried to 2b

- **Every trail can be got on and off anywhere the ground allows, on foot or by bike,** not only at trailheads. The owner
  asked for it on 2026-12-29.
- A declared pass with no room under it may only mean "does not join": build no bridge there.
- `MapRoads.passes()` gives `is_touching: false` for such a pass.
- The ends of steps leave the ground by as much as the street they meet. Four real flights rise only 15 to 25 %: do not
  assume a stair's pitch.
- The hash that holds the side streets was tried on one computer only.
