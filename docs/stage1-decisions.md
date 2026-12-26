# Stage 1 decisions

While Stage 1 was being built, questions came up that the plan did not answer, or answered badly.
Claude settled them so the work could go on, and wrote each one down. This is that list, for you to
read and overrule.

**Every decision here can be reversed.** To change one, say so in a Claude session on this project:
"change decision 12", or just describe what you want instead. Many are one slider in the tuning
panel, so you can try the other way yourself first.

- **Part 1** is the readable version of the decisions worth your attention.
- **Part 2** lists small flaws that were found and left alone on purpose.
- The **appendixes** are extracts from the build ledger, the running record of the work, word for
  word and in engineers' language. A note such as "(record 110)", or just "(110)", means the line that
  starts with that number, nearly always in Appendix B.
- **The complete ledger is `docs/stage1-build-ledger.md`.** Its lines are not numbered: record N is on
  line N + 5 there, so record 110 is on line 115.

You played on 2026-12-26 and said "Feels good" to walking, to fighting and to driving, and "Keyboard
only so far" about gamepads. No slider changes were saved. Three things are still open: trying a real
gamepad, decision 21 (jumping down the steps) and the missing animations (Part 1, last heading).

**Update, later on 2026-12-26.** Asked to try both gamepads and to decide the steps jump, you replied
"All good. Proceed". That is read as: the pads worked (you gave no detail), and Stage 1 was merged
into `main` on that word. The steps jump stays at 3.0 m and the animations are still undecided. If
"All good" meant something else, say so and the gamepad line reopens.

---

# Part 1: Decisions worth your attention

## How people and cars meet

**1. A blow pushes the whole body, not one limb.** The plan's rule would have flung a forearm off at
261 m/s. *If wrong:* tumbles spin less than you would like; it can be made adjustable. (record 156)

**2. You can hit someone while he is getting up.** Kicking a man as he rises is a core slapstick
moment, and as first built nothing could find him then. *If wrong:* a little unused code. (161)

**3. Two people who end up in the same spot slide apart gently.** The first version let them overlap
and one was thrown half a meter, so this changed. *If wrong:* two people overlap for a fraction of a
second. Slider: `ragdoll`, stand part speed. (181, replaces 175)

**4. A man hit by a car slides off it.** Otherwise he was carried along on the hood and knocked down
twice. A pedestrian hit by a can blames whoever sent the can. *If wrong:* remove two small rules. (323)

**5. Blows do not pass through walls.** *If wrong:* now and then a miss beside a wall corner. (197)

**6. Kicks and punches reach less far downhill.** On the hill road the loss is 0.1 to 0.2 m; on very
steep ground it is more. Fixing it is a design change for later. *If wrong:* kicks feel short on the
steepest streets. (210)

**7. Pedestrians walk around things in their way.** The plan did not ask for it, but a pedestrian who
stands still for good is broken. *Cost:* about 100 lines the plan did not describe. (219)

**8. Running over someone lying down sometimes drags him.** At 45 mph the car usually passes over
him, but now and then drags him several meters. The automatic check now looks at the middle of 15
tries, not one. *If wrong:* a rare long drag is not caught by the check. It is written down for
Stage 2 instead. (430)

## Cans, cones and chairs

**9. Walking into something light pushes it and barely slows you.** The plan's rule stopped you dead.
*If wrong:* things feel too light; raise the push slider (`player`, push impulse). (110)

**10. How far things fly when kicked.** The plan's numbers sent a cone off at 306 m/s. Now a kick
sends light things off at about 14 m/s, a shove 12, a punch 8. *If wrong:* one slider (`combat`, prop
speed scale). (196, 203)

**11. Things a car hits get knocked aside.** At first they made the car hop. The cure made them stick
to its nose, which was not acceptable either, so they are now sent off to the side. It took several
rounds. What remains: a can trapped against a wall or curb can still end up under the car, and a row
of twelve at about 60 mph rocks it for a moment. *If wrong:* those rough moments look worse than
expected. (315, 322, 332, 343)

**12. A chair or can that a car pushes passes through someone lying down.** You may see it clip
through him, or a chair left standing in him under a stopped car. *If wrong:* the car goes back to
riding up over them, or Stage 2 finds another cure. (346)

**13. With no room at either side, a thing is pushed along in front.** There is nowhere to send it.
*If wrong:* nothing in this test area, which has no passage that narrow. (353)

**14. Two trash cans were added on the hill.** The design says you watch things roll downhill, and
nothing stood there. How fast they roll was not changed. *If wrong:* cans in your way; remove two
lines. (408. That record says cones do not roll. That was a measuring mistake: they do.)

## The car

**15. The car's brakes and steering were changed from the plan's numbers.** As planned, it spun when
braked in a turn and plowed straight on at full steering. Three numbers changed: more braking at the
front (0.65 to 0.72), steering that calms down at a lower speed (30 to 20 m/s), and less steering at
high speed (7 to 3 degrees; 12 was tried and rejected). Holding the steering hard over at speed still
spins it. *If wrong:* less steering at speed; move the sliders. (237, 248, 254; 245 was withdrawn)

**16. The car waits for you after you get in.** It stays put until you press a pedal afresh. Before
this, the car on the hill rolled away at once. *If wrong:* one rule and its tests. A W held while
getting in does nothing until pressed again. (280, 290)

**17. Reverse needs a second press of the brake.** Stop, let go, press again. The plan said two
different things; this is the one its own test asked for. (255)

**18. A car with one driven wheel in the air can be stuck.** Left as built: R puts it back. (257)

## The bike

**19. What counts as a crash.** The bike's speed changing by 4 m/s in a tenth of a second, or being knocked sideways that hard
when the frame hits something. This changed twice, because curbs and glancing walls got it wrong. A
crash always throws you off; you never just stagger. Riding close along the houses can throw you at
the gaps between them. *If wrong:* the frame scraping a curb at speed throws you; raise crash speed
change in the `bike` group. (366, 372, 362, 374)

**20. Smaller bike decisions.**
- It tips forward and back with the slope but never sideways. *If wrong:* it could stand on its nose
  or tail, and would need a limit. (51)
- You can haul it around on the spot, because it has no reverse and every wall crash leaves it facing
  a wall. *If wrong:* set pivot rate to 0. (367)
- A car pushes a parked bike along upright. Stage 2 can look again when a bike can fall over.
  *If wrong:* one odd-looking collision. (368)
- It has its own slider for steering at speed. First decided the other way. *If wrong:* one spare
  slider. (361, replaces 46)

## Falling

**21. A drop of 3 m or more knocks him down. This one waits for your answer.** The design asked for
it, but it was missing from both the plan and the game until the last review, when he still landed on
his feet from 26 m. One result to know about: at a full run, which the keyboard always is, a jump
taken from the middle of the steps floors him every time, by 3 to 4 cm. A jump from the first steps or
the last 2 m does not. (It was first written down as chance; that was wrong.) At 3.5 m it does not
happen. *If wrong:* one notch on a slider (`ragdoll`, hard fall height). (423, 432, 440)

**22. Sliding down a steep slope can count as a fall.** Only if you set the steepest slope he can walk
much lower (below about 30 degrees; it is 46 now). *If wrong:* one extra condition. (432)

**23. Getting up near a curb can look rough.** Hands and feet have no weight of their own when he is
limp, and toes can sink into the road. Accepted for Stage 1. (162, 182)

## The camera and controls

**24. The view stays behind the car when you reverse.** Otherwise it would swing to the front.
*If wrong:* a one-line change. (143)

**25. The delay before the view swings back behind you, and the speed at which it starts to, are
sliders.** *Cost:* two more sliders. (45, 142)

## The tuning panel

**26. Save writes your numbers into the game's own file.** The automatic checks accept any value within
a slider's range, so your tuning does not count as an error. *If wrong:* a typing mistake in a shipped
number could go unnoticed. (80)

**27. Reset takes effect everywhere at once,** on things lying still too. First decided the other way.
*Cost:* a short burst of work when you press it. (380, replaces 79)

**28. More sliders than planned.** Seven came with the car's tires and suspension alone. It was cheaper
than arguing over which of them you would feel. The panel has 155 numbers; the plan had 115. (252, 307)

**29. One slider can be set to a value that bites.** Above about 2.4 m/s, "exit max speed" lets your own
reversing car knock you down as you get out. The normal value, 2.0, is safe. (383)

## The test area and its pedestrians

**30. Leaving the area puts you, or the car, back at the start.** The walls are only 3 m high and a car
can fly over them. *If wrong:* a lost car until you press R. (86)

**31. Pedestrians knocked off the hill find their way back.** They used to stand against its side for
good. An early decision blamed the test ramps; that was wrong, and the real cause was the map the
pedestrians walk by. Railings were rejected, because they would stop people being knocked off. It can
take a man over three minutes to walk back. *If wrong:* a pedestrian's path is cut somewhere in this
throwaway area. (424, 426, 431; 221 and 225 were the early tries)

## What was left for Stage 2

**32. More grip at the back of the car,** the lasting cure for spins at full steering. Not built; it was
left to your judgment. (246, 254)

**33. Two rules for the city.** Pedestrians' walking map must never join two places a person cannot
climb between, and every pedestrian needs a way out of standing still. The design's lists will also be
checked line by line against the Stage 2 plan, because the missing hard fall got past everyone. (426)
The full Stage 2 list is in `docs/stage1-metrics.md`, under "For Stage 2".

## How the work was run

**34. The last task was split so you played reviewed code.** The final review and its fixes came before
your session, and this record after it. *If wrong:* the small second half needs its own review. (404)

**35. Pedestrians went in early,** so fighting could be tried on real targets sooner. (217, replaces
part of 216)

**36. One test plays the game with a pretend gamepad.** Real pads are still untested. (409)

**37. No freeze was needed after you played.** You saved no slider changes, so the numbers stay as they
were. The gamepad line stays open and is not claimed as done. (445)

## Engineering-only decisions, in one line each

- How the work, tools and saved versions are set up: 7, 59, 60, 61, 405, 415, 425.
- Gaps in the plan filled before building: 47, 48, 49, 50, 52.
- Faulty or fragile tests repaired, two with a looser limit (220, 333): 159, 160, 220, 253, 333. The
  cost of 220: a slowdown of up to 25 % when walking past two touching cones goes unnoticed.
- A limit that must not be loosened: 343.
- Small randomness, rounding and contact details nobody should notice: 111, 121, 157, 158, 183, 188.
- Limits and departures from the plan accepted, or numbers fixed: 228, 256, 306, 331, 344, 345, 352.
- Handed to the reviewer, tried and withdrawn, or to be watched for: 133, 238, 244.

## Not a decision yet: the missing animations

The free animation packs have no kick, no pedaling and no getting up from face down. Stand-ins are used:
the kick looks like a slow punch. You have been told; you have not said what you want. The choices are
in `docs/stage1-metrics.md` under "Animation gaps".

---

# Part 2: Small findings set aside

Reviews found these and they were left alone on purpose. The final review judged the list as
it stood then. The last six rows came out of that review and the check after it, so their verdicts are
a reading of what the reviewer wrote. "Fine as is" means no work is planned. "For Stage 2" means it is on the Stage 2 list.
"Closed" means it has been dealt with since. The numbers are record numbers, as in Part 1; "M" numbers are the
separate points inside a line.

| Area | What it is, in plain words | Judged |
|---|---|---|
| Fighting | Rare oddities when a slider moves in the middle of an attack; blows over the crest of a hill (205, 213) | Fine as is |
| Fighting | Some cases have no automatic test, such as a third person standing in between (207) | For Stage 2 (tests) |
| Falling and getting up | Small jumps, overlaps and glides in rare positions, or while a slider is moving (166, 167, 171, 176, 184, 189) | Fine as is |
| Falling and getting up | The limp-body setup is not checked for mistakes, and its code should be split up (170, 172). Some test figures drift from run to run (190) | For Stage 2 |
| Falling and getting up | A pile-up holding someone down; a character set up wrongly; one falling below the world; bikes and cars waking with old controls (164, 165, 169, 268) | Closed |
| Walking | Turning back is a bit slow to brake; two cones side by side cost a little speed; some checks are narrow (112, 115, 116, 122, 124) | Fine as is |
| Walking | One test proves little (114) | For Stage 2 (tests) |
| Walking | Walking at a slant into a wall with a can against it can hold you for a few seconds. Turning frees you (354) | Fine as is |
| Characters' looks | Walk and run overlap if their speeds are set oddly; small gaps in notes and tests (102, 103, 104) | Fine as is |
| Characters' looks | A missing or misspelled animation gives no clear message (99, 100) | For Stage 2 |
| Pedestrians | The code that steers them should be split up; two cases are untested (231) | For Stage 2 |
| The car | A driven wheel in the air strands it (259); its code is getting long (267) | For Stage 2 |
| The car | Some tests assume today's numbers and will need a look when you change them (260, 261) | For Stage 2 |
| The car | A faint buzz at extreme slider settings, notes in the code, fixed numbers that are not about feel (262 to 266, 269, 273, 274, 275) | Fine as is |
| The car | The plan's car numbers are out of date (276) | Closed: the plan now says so at the top |
| Getting in and out | You can get in through a wall (294) | For Stage 2 |
| Getting in and out | A test that would miss the fault it is named for (291) | For Stage 2 (tests) |
| Getting in and out | Untidy but harmless code (292, 293, 295, 296) | Fine as is |
| Getting in and out | Your own reversing car can floor you if its slider is raised (316) | Fine as is: noted for you |
| Cars and people | A car's side brushing a man throws him as hard as its front; a car already touching a man cannot floor him; code in the wrong place (325 M3 to M6 and M10, 347) | For Stage 2 |
| Cars and people | Gaps in the tests (325 M1, M8 and M9, 337, 355, 356) | For Stage 2 (tests) |
| Cars and people | Fixed numbers and notes in the code (325 M2 and M7, 338) | Fine as is |
| Cars and things | A can trapped against a wall still wedges (310) | Fine as is: noted for you |
| Cars and things | A brushed can flies off faster than it should; a can's blow is sometimes ignored (334, 335, 336) | Fine as is |
| The bike | Shares copied code with the car (369 M5) | For Stage 2 |
| The bike | Tests that claim or check too little (369 M6 and M7, 376) | For Stage 2 (tests) |
| The bike | Extreme slider corners where braking counts as a crash; a fixed number; leftovers after tests (369 M3, M4 and M8) | Fine as is |
| Camera | One slider did nothing at the top of its range (144) | Closed: range shortened |
| Tuning panel and pause | The click that brings the window back may punch (387 M2) | Fine as is: noted for you |
| Tuning panel and pause | Two "window lost focus" guards would share one lock (387 M3) | For Stage 2 |
| Tuning panel and pause | Rare cases: a held key and a pad button for the same thing, and others (387 M1 and M4 to M6, 390) | Fine as is |
| Saving numbers | A crash during Save could damage the file (76). Odd values in the file are not tested (77) | For Stage 2 |
| The test area | Small lips at sidewalk corners, a wrongly painted strip (89, 90) | Fine as is |
| The test area | A ledge at the top of the steps (88) | Closed where pedestrians caught on it. A short stretch they are never sent across is on the Stage 2 list |
| The test area | The area can only be built one way, and changes map settings for good (91, 92) | For Stage 2 |
| Putting things back | Coming back from outside the area, you could be put inside a parked car (402 M1) | Closed |
| Putting things back | A car sent home can land on a pedestrian; a can sent home can land on another (402 M2 and M3) | Fine as is |
| Putting things back | The main file's structure (402 M9) | For Stage 2 |
| Tools | Notes, time limits and odd uses of the test and picture tools (63, 64, 65, 130, 131, 132, 136, 137, 138, 402 M4 to M8) | Fine as is |
| Tools | A failed measuring run left old numbers behind (416 M2) | Closed. One part remains: if the game never starts, only the script's overall time limit stops it |
| Tools | A test whose figures move with what ran before it (416 M6); an overlong note (416 M7) | M6 for Stage 2 (tests); M7 fine as is |
| Final review | Gravity slider moves only people on their feet; two of the engine's numbers are not sliders (427, Minors 6 and 8) | For Stage 2 |
| Final review | The bike uses a slider from the car's group; two different "below the world" heights (427, Minors 7 and 10) | Left as they are; harmless today |
| Final review | Panel lookup, leftovers after tests, two test warnings (427, Minors 9, 12 and 13) | Fine as is |
| Final review | Two tests claim more than they do (427, Minor 11) | For Stage 2 (tests) |
| Last check of the fixes | Wrong wording about jumping down the steps, and two loose figures (437 A and C) | Closed: corrected |
| Last check of the fixes | A test about limp bodies under a car guards less than it says (437 B) | For Stage 2 (tests) |

---

# Appendix A: More lines from the build ledger

These lines are not in the extract in Appendix B. They are copied unedited. Neither appendix is
complete: for everything, see `docs/stage1-build-ledger.md` (record N is on line N + 5 there). The
final review did not judge all of these. The ones most likely to be noticed are on the Stage 2 list.

```
66:Task 1: minor (deferred, plan-mandated test text): test_project_setup.gd checks binding classes not exact keys; only Layers.RAGDOLL asserted; main scene only non-null.
78:Task 2: minor (deferred, plan-mandated): test_tunables resets its local store, not the autoload.
101:Task 4: minor (deferred → carry to Task 8 dispatch): attack clip is stretched evenly over windup+active+recovery, so contact drifts from the hit window when sliders move (character_rig.gd:152-157).
125:Task 5: deferred, FLAG FOR FINAL REVIEW AND PLAYTEST: his real movement stalls briefly on touching a prop although `velocity` does not show it — move_and_slide has already stopped him at the prop before _after_slide restores velocity. Measured from position over 0.1 s: single cone at a walk 0.40 m/s (velocity 1.47); at a run 3.70 (velocity 4.91). May feel like a hitch; all prop tests read `velocity`, not position.
145:Task 6: flagged for playtest: view cuts instantly on mode change and when obstacles appear/clear (no smoothing tunables); LIMP reuses foot_height and foot_fov; camera starts at pitch 0; back-against-wall view not looked at.
152:Task 7: flagged for playtest: face-down get-up is a pose blend (no face-down clip in the CC0 packs); 1800 N.s throws him 24-33 m; limbs may clip a kerb or step during get-up; hands and feet have no ragdoll body.
178:Task 7: minor (deferred, out of scope): rest is judged from the hips alone, so a limb can still be moving against a kerb when the limp ends; _last_floor never fit-checked; 0.020 m shift within 40 ticks of standing beside a kerb.
191:Task 7: flagged for playtest: within ~0.6-0.8 m of a kerb he gets up by the stiff blend, not the clip (160 random hits: 49 clip / 111 blend).
192:Task 7: carry to Task 11: a rider (STANDING with capsule off) still counts as someone to part from — decide there; capsule coming on while standing on a slope shifts 0.0072 m by itself (placement at ray height; same mechanism as the kerb-face pop).
198:Task 8: flagged for playtest: speed drops instantly to walking pace on attack start, also in mid-air (brief-literal); on a lying man the kick lands at 0-1.5 m, the punch passes over, the shove only connects when his hips are 0.6-0.9 m ahead (shove.height slider); kick still shows the punch animation (Task 4 gap); anyone within 0.32 m counts as in the arc.
230:Task 9: minor (deferred, carry to Stage 2 crowds): he paces for ever in front of a spaced row of 3+ obstacles (side re-chosen per obstacle; pedestrian.gd:337-339; fix: keep the side until the way ahead is clear).
```

# Appendix B: Extract from the build ledger

Everything from here to the end of this file is copied unedited.

# Ledger extract (verbatim lines from the build ledger; the numbers are ledger line numbers)

## Rulings
7:Ruling: work on a branch in the main checkout, no separate worktree — the owner runs the game from C:\Claude\JagoffSimulator and nothing else is in progress there — costs nothing unless parallel work starts.
24:| T2 / T6 | camera re-centre delay "1.5 s" is a feel literal | Ruling R1 |
25:| T2 / T13 | bike steer reference "9 m/s" is a feel literal | Ruling R2 |
26:| T3 / T3 test | test expects groups `prop_cone` etc.; interface does not say who adds them | Ruling R3 |
27:| T3 / T5 | T5 test stands the player at (20, 20); plan does not say ground exists between cross street and straight | Ruling R4 |
33:| T6 / T11,T12 | camera mode switching; T12 changes camera_rig.gd but does not list it | Ruling R5 |
37:| T10 / T12 | T12 test setup does not name the car's spawn | Ruling R6 |
39:| T13 / T13 | "roll and pitch held upright" would keep the bike level on the 22% hill | Ruling R7 |
40:| T6,T14 / T15 | T6 adds temporary mouse capture and Esc-quit to main.gd; T14 does not list main.gd | Ruling R8 |
45:Ruling R1: add tunable `camera.recenter_delay = 1.5 [0, 5] 0.1 s` to DEFAULTS and tunables.json in Task 2; Task 6 reads it — Global Constraints forbid feel literals — costs one extra slider.
46:Ruling R2: the bike's steering reference speed is `bike.top_speed`, no new key — same reason — costs nothing.
47:Ruling R3: `LooseProp.make(kind)` adds the node to group `"prop_" + kind` — the Task 3 test needs it — costs nothing.
48:Ruling R4: TestArea has one continuous flat ground plane at y = 0 under the whole area and apron (hill, steps and ramps sit on it) — T5 and T10 tests place bodies between features — costs nothing.
49:Ruling R5: Task 12 may modify camera_rig.gd — its text says to — costs nothing.
50:Ruling R6: Task 12's shared setup spawns the car at `car_straight` — keeps 5 s full-throttle runs inside the world.
51:Ruling R7: the bike locks roll only; pitch is free so it follows slopes — a level bike on a hill would look broken and the spec asks for coasting downhill — if wrong, a wheelie/endo could tip it; then add a pitch limit.
52:Ruling R8: Task 15 replaces Task 6's temporary mouse capture and Esc-quit with FocusGuard and the pause menu; Task 14 leaves main.gd alone.
59:Ruling: accept test.sh without `-d` — with -d any script error hangs at the debug> prompt — costs nothing; later briefs' command table is unchanged because they call tools/test.sh.
60:Ruling: accept test.sh failing when GUT skips an unparseable script and passing -gdir= with -gtest — meets the Commands table.
61:Ruling: commit trailers name whichever model wrote the commit (harness rule), not Fable.
79:Ruling: `changed` stays set_value-only (plan line 218). Gameplay code reads Tunables.f() every tick and never caches on `changed`; the Task 14 panel re-reads every slider after Reset/Load — avoids a Task 2 fix round — if wrong, a signal-driven consumer goes stale after a panel reset. Carry "read every tick" into Tasks 5, 6, 7, 8, 9, 10, 13 dispatches.
80:Ruling: Task 14 changes test_shipped_file (test_tunables.gd) to check the shipped file's keys and that values are within [min,max], not equal to DEFAULTS — otherwise the owner's saved tuning turns the suite red — if wrong, a typo in a shipped default value goes unnoticed (DEFAULTS still holds the plan's values).
86:Task 3: ⚠️ resolved by ruling — Ruling: the 3 m wall is plan-mandated; a car that leaves the area (outside TestArea bounds or below y = -10) is put back at its spawn. Task 15 (assemble) adds this out-of-bounds reset for vehicles in main, with a test — if wrong, a car launched off the hill crest is lost until the owner presses reset. Carry into Task 15 dispatch.
110:Ruling: the brief's flat push rule gives way to the spec's weighty-momentum feel target (B1). New rule: impulse on a prop is capped so the prop leaves no faster than he was moving into it (player.push_impulse stays as the maximum); he keeps his speed less impulse / ragdoll.body_mass, never more than the prop's own speed along the normal (a pinned prop still blocks); floor-like normals are skipped — tuning cannot fix a dead stop — if wrong, props feel too light and the owner raises push_impulse.
111:Ruling: stumbles use a per-player RandomNumberGenerator that tests seed (reviewer Minor 1 promoted) — Task 9's random draws would otherwise change the marginal drunk test — costs one small change now.
121:Ruling: the re-review's Minor in the same function (touching two props side by side speeds him up: 5.58 m/s from a 5.00 run) joins fix round 2 — it is a defect in the code the fix wrote, same function — costs nothing extra.
133:Infra 1: ⚠️ resolved by controller: which lock stalls, and the 2048/32 figures, are labelled as inference in the hook comment (600320c) and the fix does not depend on them — no action. Shipped-game exposure is unproven (source and arithmetic only) — Ruling: carry to final review and Task 16 measurements (watch the game log for the Jolt job warning during the playtest build) — costs nothing now; if wrong, a rare one-off stall warning in the shipped game.
142:Ruling: vehicle chase minimum speed currently reuses player.walk_speed — Task 11 dispatch adds a dedicated tunable camera.chase_min_speed and switches the rig to it — keeps walking and driving tuning independent — if wrong, one extra slider.
143:Ruling: reversing vehicle must not swing the camera to its front — Task 11 dispatch: when velocity opposes the vehicle's forward, chase behind the vehicle's heading — brief's "behind the velocity direction" assumed forward driving — if wrong, a one-line revert.
156:Ruling: impulse shared over the whole body, struck at the nearest bone (not on that bone alone) — accepted — the brief's rule gives 261 m/s on a 1.76 kg forearm and cannot be built — total momentum still equals the capped impulse — if wrong, tumbles are less spinny than intended (tunable later).
157:Ruling: "farther than 3 m from any ground" judged when the limp ends, not every tick — accepted — literal rule would teleport a body in mid-air — out_of_bounds_y and non-finite transforms are still checked every tick.
158:Ruling: can_be_knocked_down_by is asked for vehicles too; a weak hit on a limp or rising character does nothing; on his back he stands at the clip origin 0.35 m from the hips (ground-snapped, fit-checked) — all accepted as the reviewer judged them.
159:Ruling: plan conflict — Task 7 "at least knockdown_impulse" vs Task 5 test staggering at exactly 300 N.s — the Task 7 rule stands; Task 5's test now uses 290 N.s (keeps its meaning).
160:Ruling (I4, plan-mandated part): the brief's unbounded `while state != GETTING_UP` loop is a plan defect — replace with the bounded _wait_for_state like the other four — a hang would be reported as a hook timeout instead of a failing test.
161:Ruling (⚠️ confirmed gap, joins fix round 1): a character in GETTING_UP has no collider on any layer, so Task 8's hit query and Task 12's cars cannot find him — not intended: kicking a man as he gets up is a core slapstick beat and the brief tests it (Review Focus 3) — Task 7 must make a limp or rising character findable by a physics query and resolvable to its CharacterBase without physically pushing anything — if wrong, one unused query volume.
162:Ruling (⚠️): hands and feet have no ragdoll body (twelve-body profile is plan-fixed), toes can sit up to 0.14 m in the road while face-down — accepted for Stage 1, flagged for playtest.
175:Ruling: the stand-tick re-check ignores other characters (WORLD | VEHICLE | PROP only) — two capsules overlapping part softly (0.07 m measured), a 0.5-1.0 m pop whenever the player stands over a man he floored is worse — if wrong, two characters briefly overlap.
181:Ruling (supersedes the round-2 ruling on C): "overlapping capsules part softly" was wrong — it rested on a probe that started tracking after the stand tick and missed the 0.558 m throw. New rule: a riser whose capsule comes on overlapping another character does not collide with that character until the two are clear, and they move apart at a bounded speed, tunable ragdoll.stand_part_speed (m/s, default 1.5, range 0.5-4.0, step 0.1); exactly coincident capsules use a deterministic tie-break direction — Task 8 is "walk up to a rising man", so this blocks — if wrong, two characters overlap for a fraction of a second.
182:Ruling (kerb clipping class): round 3 gets the cause (clip-versus-blend decided from two points; on the clip path a joint may go as low as the animation puts it), not another named layout. If any kerb clipping remains open after round 3's re-review it is parked for the playtest: sub-second cosmetic on placeholder kerbs, first review offered a waiver, not introduced by the fix diffs.
183:Ruling (kerb-face pop, out of scope): stays out of the Task 7 loop. Re-ledgered at its measured size: a character placed with his origin at ray height within a ~0.3 m band along any kerb face pops 0.02-0.08 m on the first tick and ends up to 0.09 m off the ground (no ragdoll needed; _fits is lifted and cannot see it). Carry to Task 11 (exit placement) and the final review.
188:Ruling: hill parting tick of 0.0145 m against the 0.0125 m bound (hill test allows +0.01 m on the first two ticks) — accepted — the excess is the capsule settling on a slope (0.0072 m with nobody near), same family as the kerb-face pop, not the parting — if wrong, a 2 mm step nobody can see.
196:Ruling (plan defect, addressed before review): the brief gives props the full blow impulse, so a kicked 1.5 kg cone leaves at 306 m/s (chair 115, trash can 51) and may tunnel through walls. A prop leaves at min(impulse / prop mass, impulse / ragdoll.body_mass * combat.prop_speed_scale); new tunable combat.prop_speed_scale (unit "-", default 2.5, range 1.0-6.0, step 0.1): kick 14.4 m/s, shove 11.9, punch 8.1 for light props — keeps the three attacks distinct and heavy props slow — if wrong, one slider.
197:Ruling: a blow does not land through solid world geometry — a ray on WORLD from the attacker (at the attack height) to the target point; blocked means a miss — reach is up to 1.4 m, enough to reach through a thin wall or fence — if wrong, an occasional miss beside a wall corner.
203:Ruling (⚠️): prop speed is a feel target, not a strict ceiling — props on the floor leaving up to ~27 % over the ruled speed from the tumble is accepted (the blow lands "at height", plan-mandated) — if wrong, apply prop blows through the centre.
210:Ruling: reach shrinks on steep downhill ground because the query sphere sits at the attacker's own height (kick at a man lying downhill: 1.5 m flat, 1.3 hill road, 0.9 on the 40 % ramp, 0.5 on the steps; punch at a standing man downhill 1.4 flat, 1.3 / 1.2 / 1.0) — accepted for Stage 1, flagged for playtest — the hill road (the realistic street grade) loses 0.1-0.2 m only; a ground-following query is a design change for a later stage — if wrong, kicks feel short on the steepest streets.
216:Ruling (Task 9, plan defects): (a) the brief's "walk to within 1.0 m" before shoving back is a feel distance and becomes tunable npc.shove_back_approach (m, default 1.0, range 0.5-2.0, step 0.05); (b) the unbounded `while ped.knockdown.state != STANDING` loop in the brief's test is replaced by a bounded wait; (c) pedestrians are not added to main.gd in Task 9 (Task 15 assembles) — costs: one slider; none; the owner cannot hit anyone in the real game until Task 15.
217:Ruling (supersedes (c) above): Task 9 does add pedestrians to main.gd, one per route from TestArea.pedestrian_routes(), marked temporary for Task 15 — the owner can then try combat on real targets weeks of work earlier and feed back on feel — costs a few lines Task 15 rewrites.
219:Ruling (Task 9 scope): the sidestep round the player, props, parked cars and other pedestrians is in scope — the dispatch listed those stuck cases and a pedestrian who stands still for good is broken — costs ~100 lines of steering the plan did not describe.
220:Ruling (Task 5 test, order-dependent): test_a_free_prop_behind_the_first_does_not_block_him walk case measured 1.239-1.379 m/s by physics-body order against a 1.32 limit (13 of 80 shuffles fail on the base commit). The test's point is "not blocked" (a blocked row tops out under 0.3 m/s), so the walk limit becomes 1.5 * 0.75, the figure the same test already uses for trash cans — if wrong, a slowdown of up to 25 % past two touching cones goes unnoticed; flagged for playtest.
221:Ruling (Task 9, stuck at a ramp foot): try the root cause in Task 3's bake (lower the climb the navmesh allows to what a capsule can actually walk up); keep it only if the routes stay connected and the suite passes, else revert and park it — the test area's bare ramp sides are fixtures, and city geometry gets its own rule in Stage 2 (carry: a navmesh must never connect over a ledge a capsule cannot climb).
225:Ruling (parked, carry to Task 15): a pedestrian knocked onto or in front of the 30, 35 and 40 % test ramps can stay stuck for good — parked because the ramps are test fixtures off every route and the two candidate fixes (cut the ramps' low sides out of the mesh, or chamfer them like the kerbs) change Task 3's world, not Task 9 — Task 15 picks one when it assembles the scene; Stage 2 rule: a navmesh must never connect over a ledge a capsule cannot climb (0.11 m).
228:Ruling (amends my Task 9 ruling): npc.shove_back_approach max becomes 1.6 (the shove lands up to 1.7 m and misses from 1.8) — costs nothing.
237:Ruling: change two car defaults before review: brake_front_bias 0.65 -> 0.70..0.72 (implementer picks by test) and steer_speed_ref 30 -> 20 — the spec asks for weighty and realistic; a car that spins when braked in a turn and ploughs at full keyboard lock is neither, and the owner's first drive comes after Task 11, before the tuning panel exists (Task 14) — if wrong, the owner moves two sliders.
238:Ruling: open differential, reverse rule, 0.39 m collision floor, sleep-not-freeze parked hold, and raycast_car.gd at 547 lines go to the reviewer as built (observations, not pre-judged).
244:Ruling: take PROP out of the car's mask (props keep VEHICLE in theirs), only if a prop sweep shows no prop fired out, sunk or stuck and a pinned can is safe — the brief's mask `WORLD | VEHICLE | PROP` lets a 9 kg can lift a 1400 kg car, which breaks the task's own rule that a prop cannot launch the car — cost if wrong: props cannot slow or nudge a car; Stage 2 heavy obstacles must be static or on another layer. Interface change from the plan (Task 10 Produces line).
245:Ruling: steer_min 7 -> 12 (steer_speed_ref stays 20), only if lane change and taps at 40 m/s stay tame — the only measured row that pushes wide instead of spinning up to 32 m/s — cost if wrong: twitchier at motorway speed; the owner moves a slider.
246:Ruling: no rear-grip-bias code in Task 10 (advisor): the car is neutral at the limit by construction; carry to the owner's playtest as the lasting cure for spins at full lock above 32 m/s.
248:Task 10: fix round 0b: no commit. Both conditional rulings failed their conditions and were not shipped: PROP out of the mask leaves a pinned can 0.18-0.21 m inside a wall / 0.12 m into the road; steer_min 12 turns the 40 m/s lane change from 7 to 29 deg sideslip. HEAD stays 2038dbf (bias 0.72, steer_speed_ref 20, steer_min 7, mask WORLD|VEHICLE|PROP). Rulings on mask and steer_min 12 withdrawn.
252:Ruling (I1): expose all seven listed constants as [car] tunables (bump_stop_rate, hold_below, slip_above, park_hold_turn, hold_length, hull_friction, park_balance) — the Tunables constraint binds; cheaper than arguing which are feel — cost: seven more sliders in the panel.
253:Ruling (I3): Task 10 fixes the test only (several sweep layouts incl. the worst, real margin, upright and speed kept). The cure for props lifting the car goes to Task 12, with the reviewer's idea: a bumper-only shape at nose and tail reaching below the 0.39 m hull floor, checked against the foot of the hill; same geometry question as the impact sensor reaching below the hull. Correction: "a prop cannot launch the car" is not a plan rule (grep: not in brief or plan); I3 rests on the feel target.
254:Ruling (I4, plan-mandated tyre model): steer_min 7 -> 3 with the slider minimum lowered, only if the brief's 12 tests still pass and taps at 30 and 40 m/s stay tame — measurements show 3 keeps taps and flicks under 8 deg with cornering no worse — cost if wrong: less lock at speed; one slider. Rear-grip bias (`car.rear_grip_bias`, default a little above 1, for terminal understeer) stays deferred to the owner's playtest; held full lock still spins (3.9 s at 25 m/s with steer_min 3).
255:Ruling (⚠️1): reverse needs a fresh press (the brief's own braking test requires it); plan prose is wrong; playtest flag. Task 13 bike copies the fresh-press rule.
256:Ruling (⚠️4): body box reading stands (1.25 m body and cabin together).
257:Ruling (⚠️6/M1): open differential stays; Task 15's vehicle reset covers a stranded car.
280:Ruling: getting in must not release a held car — the car keeps its wheels locked after entry until the driver's first press of accelerate, brake_reverse or handbrake — as built, the hill car rolls back at once (2 m/s after 1 s, too fast to leave) and a quick S selects reverse into 11.9 m/s backwards; that would be the owner's first drive — cost if wrong: one flag and its tests; reverse-on-fresh-press and parked=false on entry both stand.
290:Ruling (I1): the entry hold needs a fresh press of accelerate too — W is also walk forward, so walking up with W down and pressing E released the hold and the hill car rolled away at over 4 m/s — cost: W held through entry does not drive off until pressed again.
306:Ruling: ImpactSensor sits on layer 0, not HURTBOX as the brief says — Attacker.TARGETS includes HURTBOX with collide_with_areas=true (attacker.gd:20,115), so a HURTBOX sensor would be punched 0.1 m early — if wrong, a later system that wants to find the sensor by layer cannot; it can use the node instead.
307:Ruling: Task 12 may touch loose_prop.gd, pedestrian.gd and add 8 tunables plus a new [props] section — the prop cure and "who sent the prop" cannot live anywhere else — cost if wrong: Task 14 panel gains a section (it lists sections itself).
315:Ruling: props glued to the nose is not acceptable for a feel test — one bounded attempt (fix round 0, implementer chooses mechanism) with strict exit: 42-run sweep < 0.03 m and 0 wheel-off; can/chair/off-centre cone clear of the path within ~1 s at 8 and 20 m/s straight; prop-on-nose-into-person and limp-body tables hold; player walking/running into a prop leaves it behind within ~1 s; pinned cases no worse; all existing bounds unchanged; new tests with mutation proof. Else no commit and 191cd63 ships with a top playtest flag — cost if wrong: one more implementer round.
322:Ruling: I1 — nose-riding and on-foot gliding are not accepted; backing the cure out is not accepted either (0.2 m hops in 29 of 42 runs). Fix round 1 resumes the implementer from task-12-fix0-candidate.patch (knock aside) plus its own three "needed to ship" items. Re-ruled exit: sweep worst rise < 0.03 m and 0 wheel-off in two consecutive sweeps; conditions 2 and 4 hold; the chair row (0.120 m) traced and cured or shown to be the pre-existing prop+limp-body hazard at no worse a rate than shipped; no double stagger; wall-pinned, hill-foot and ramp cases no worse than shipped. The kerb-can jolt does NOT gate (both states leave the can under the car ~60 % — pre-existing hazard, deferred). If the exit still cannot be met: the trade ships with an explicit ruling and is the top playtest flag — cost if wrong: one more round.
323:Ruling: the limp-body sliding-off rule and LooseProp.sent_by blame are accepted extras — without the first a man is carried on the bonnet past the limp cap and floored twice (20 of 20 probe cases cured); the second makes a pedestrian react to whoever kicked the can — cost if wrong: remove two small rules.
331:Ruling: I1 rule c is met as written (7 of 144 layouts over 0.03 m against 17; mechanism is the existing prop-plus-limp-body one) — the "ride" stays open as new breakage NEW-2, not as rule c — cost if wrong: none, it is still in the loop.
332:Ruling: I1 rule e "no worse than shipped" is read by rate, not by single worst row — the lying can against a wall already lifts the car in 30 of 30 baseline rows (mean 0.048 m), and counts and means are level or better (29 of 30, 0.049 m; sat on 19 against 21; hill foot and ramp level) — rule e met; the worse single rows (rise 0.115 against 0.075 m, can 0.100 m inside the hull, squeezed out at 1.9x) go to the hazards list for the final review and the playtest — cost if wrong: ramming a can into a wall looks rougher than before in one row in thirty.
333:Ruling: test_prop_friction_is_read_live factor 2.0 -> 1.5 accepted — the test was re-posed for I4 (slider moves mid-slide on an existing prop, so the two distances are necessarily closer: 1.96 against 1.05 m); it is a different measurement, not the old bound loosened; mutation rows N7-N9 still catch a prop that ignores the slider — cost if wrong: a weaker read-live margin.
343:Ruling (NEW-1, 28 m/s turn rate): the 0.6 rad/s bound and the committed layout both stand; no cure is taken — the only lever is turning the side knock off (the cure for nose-riding) or a contact-normal window that leaves a lying can on the car 1.75-3 s (costs rule b); the figure is the car rocking about 1.5 degrees for a moment through a row of twelve props at 100 km/h (one row of 21 at 0.64, a lone prop 0.23), which is in keeping with "weightier and more realistic", not being thrown round — playtest flag; carry: any task adding tests ahead of test_loose_props_in_its_way_do_not_launch_it must re-read the figure, and a reading over 0.6 there is a ruling for the controller, not a bound to edit — cost if wrong: one test bound revisited later.
344:Ruling: Player._is_stuck() change (a wall the prop slides along no longer stops it) is in scope for Task 12 — rule b's wall case cannot pass without it; Task 8's stuck-prop tests are untouched and pass; mutation F23 catches it — cost if wrong: revert seven lines.
345:Ruling: ROOM_LIFT 0.10 m and the along-versus-into split stay constants, not tunables — both are geometry (under the 0.15 m kerb and a lying trunk, over the depth a fast car presses a can), not feel; rule g's "every new number a tunable" is read as every feel number — cost if wrong: two keys added in Task 14.
346:Ruling: the pass-over (a prop a vehicle is driving goes through a limp body, as the hull does) is accepted as the cure for the ride — visible clipping for a fraction of a second and a chair that can be left standing in a man under a stopped car; playtest flag — cost if wrong: the ride returns (44 of 112 rows) or another cure is found in Stage 2.
352:Ruling: part stick beside a wall reads up to 1.77 m walked with the prop before him against "about 1.5 m" — accepted: the prop is sent aside no faster than he walks (the existing 1.5x bound) and has to cross his whole width; it is left behind in every row — playtest flag — cost if wrong: a faster side send for walkers, which needs the 1.5x bound revisited.
353:Ruling: with no room on either side a prop is pushed along (on foot 4.3 m in 5 s between two walls; car between two walls) — accepted and pinned by test_on_foot_between_two_walls_it_is_pushed_along_until_it_stops_him; there is nowhere to send it — cost if wrong: none in the test area (no corridor one prop wide).
361:Ruling: `bike.steer_speed_ref` (9 m/s) stands as its own key; pre-flight R2 (use bike.top_speed, no new key) is superseded — my Task 13 dispatch contradicted R2 and the implementer followed the newer instruction; a separate slider lets the owner tune turning at speed without moving top speed — cost if wrong: one redundant slider.
362:Ruling: the least crash push (never below ragdoll.knockdown_impulse) is accepted — the brief says a crash ejects the rider; a rider who only staggers beside a parked bike after a crash is a worse state than limp — cost if wrong: remove one max().
366:Ruling (I1, plan-mandated): the brief's "speed changes by" is a plan defect — the spec's intent is that a sudden blow throws the rider; a crash is the larger of the speed change and the length of the LEVEL (x, z) velocity change within the window, not the full 3D vector (which misfires on kerbs and the hill at 4.34 and 4.08). A 60-degree glancing wall at 9 m/s (4.41) then throws him: accepted, the slider is the owner's lever. The far kerb below the hill (about 17 m/s) must be measured before the rule is settled — cost if wrong: kerbs throw him at speed and crash_speed_change needs raising.
367:Ruling (Extra): bike.pivot_rate (hauling the bike round at a standstill) is accepted — with no reverse a bike nose to a wall cannot leave it, and every wall crash leaves it there — on two conditions that go into fix round 1: it must not work against a pressed brake (258-degree spin on open ground with brake held), and the key is stored in deg/s per the plan's units rule — cost if wrong: set the slider to 0.
368:Ruling: a car pushes a parked bike along upright on its nose (15-19 m at 10 m/s) — left as built: the plan makes the bike unable to tip, and a cure in the Task 12 manner (knock aside) took three rounds for props; playtest flag, revisit in Stage 2 when a bike can fall — cost if wrong: one odd-looking collision in the feel test.
372:Ruling (I1, amended): a crash is a speed change of crash_speed_change within crash_window (as built), OR a level (x, z) velocity change of that size within the window when something touched the bike's frame in that window (wheel rays do not count) — the frame touched nothing in 288 kerb runs at 12-16 m/s and was touched in every car and wall hit (head-on cars 6.5-17.9, side cars 4.65-11.4, 60-degree wall 4.42); no new tunable. He is thrown with the faster of the bike's velocities before and after the blow — a car that reverses the bike and leaves it faster sends him the car's way, otherwise he carries on the way he was going — cost if wrong: a frame scrape on a kerb at speed throws him; the slider is the lever.
374:Ruling: riding downhill along the house fronts can throw him when the frame catches the next house's corner across the 1 m gaps (level change 5.0-6.1 at 9 m/s, 5-15 degrees) — left as built: clipping a building corner with the bike at 32 km/h is a crash, and the test area's gaps stay (Stage 2 streets will not have them); playtest flag — cost if wrong: raise bike.crash_speed_change or close the gaps in Task 15.
380:Ruling (supersedes the Task 2 ruling that `changed` stays set_value-only): in Task 14 Tunables.reset_to_defaults() and load_from() emit `changed` for every key — a sleeping prop keeps old props.friction/drag after a panel Reset otherwise, and the panel is the first caller of either outside start-up — gameplay code still reads Tunables.f() every tick — cost if wrong: a burst of about 160 signals on Reset.
383:Ruling: car.exit_max_speed max stays 6.0 — two Task 11 tests need it; the default 2.0 is safe; playtest note: above about 2.4 his own reversing car can floor him as he gets out — cost if wrong: none at defaults.
404:Ruling (Task 16 split, on advisor's advice): Task 16 is split at the owner gate. 16a (now): Step 1 measure.gd + metrics.json, Step 2 playtest doc, a draft of Step 5 with the sections that do not depend on tuning, B2 evidence table; must not touch DEFAULTS or tunables.json nor tick a B6 line whose evidence is the owner's verdict. 16b (after the owner answers): Step 4 freeze, final metrics doc, Step 6. The final whole-branch review and its fix wave run after 16a's review and before the owner plays, so the owner plays reviewed code — the plan's order would park the session on the owner with unreviewed code — cost if wrong: 16b's small diff needs its own review after the final review. Workspace is kept until 16b is done.
405:Ruling (Task 16a): `tools/shots.sh measure` runs headless (no window, no pictures; physics is fixed at 120 ticks); measure lives in its own file game/src/tools/measure.gd; the frame-time breakdown (CPU process, physics, GPU render as separate fields; indices of the worst frames; a second pass of the same route) is added to the windowed `perf` scenario. Note for 16b: Step 4's "widen the range" does not apply to the 0.6 turn-rate bound (reported to the controller, never edited); a behavioural test broken by the owner's tuning comes back as a finding, not something to loosen.
408:Ruling (Task 16a, B2 gap): two trash cans are added standing on the hill, with tests (stand still; a can laid across the slope rolls >= 5 m in 5 s; kicked from uphill ends lower; R puts them back) — spec B2 says the owner "watches things roll downhill" and no prop started on the hill (nearest can 30 m away) — costs a small change to Task 3's world; props.friction/drag unchanged (a can lying across rolls at ~2.3 m/s; lying along the slope it stays; cone and chair on their sides do not roll): the pace is the owner's to judge. If wrong: cans in the way on the hill; remove two lines.
409:Ruling (Task 16a, B6 evidence): one main-scene test driven only by simulated gamepad events (walk, run, jump, bike on/ride/off) — B6 requires every B2 item on keyboard and gamepad and walking/jumping/bike were never played through by pad in the full scene — costs one test. Real pads remain untested until the owner plays.
415:Ruling (Task 16a fix round 1 scope): the four doc-text minors that are factual slips in owner-facing or Stage-2-facing docs (M1 "no test covers these", M3 slope limit wording, M4 "walking pace", M5 130 vs 131 mph) ride with the Important doc fix — one-line corrections in the files already being edited; leaving wrong statements in a doc the owner reads tomorrow costs more than the edit — cost if wrong: none beyond a slightly wider doc diff.
423:Ruling (final review I1): the hard fall is added now — height since last grounded >= new tunable ragdoll.hard_fall_height (3.0 m, 2.0-30.0, step 0.5) floors him through the existing knockdown — spec B3 names it and the owner will walk off the hill or steps within minutes; the reviewer tried the rule on a scratch character (floored once from 3.5 m up, never by a 1.5 m jump or running down steps/ramps) — cost if wrong: an unwanted knockdown somewhere a drop exceeds 3 m; the slider reaches 30 m.
424:Ruling (final review I2): the three navmesh cuts the reviewer walked (six of six arrive) go in with a test of the six walks using a strict arrival rule; railings rejected (they change what the owner sees and stop people being knocked off) — cost if wrong: a pedestrian path cut on the test area.
425:Ruling (final review, fix-wave scope): besides I1 and I2 the wave takes Minor 2 (driver put_back after an out-of-bounds vehicle reset), Minor 3 (stale comment), the sheet lines (60 or 120 Hz; "stuck or upside down? press R"; walk off the steps; the new slider), Minor 5 (doc clarifications), ledger 416 M2 (delete metrics.json before measuring), and a re-check of ledger 88 after the cuts. Everything else in the reviewer's triage stands as triaged: "Carry into the Stage 2 plan" and "Fine as is" lists in final-review.md.
426:Ruling (final review, the reviewer's criticism accepted): ruling 225's premise was wrong (the fault was the bake, not the ramps) and nobody read spec B3 line by line against the plan; Stage 2's plan gets a line-by-line spec pass and the two rules (mesh never joins what a capsule cannot climb, checked over the whole map; every pedestrian has a stuck watchdog).
430:Ruling (fix wave, red test): the test asserts over several tries per case, bound 4.0 unchanged on the median, and must be shown by mutation to still fail when the protection it guards is removed — a single draw of a result that exceeds its bound 3 % of the time by simulation history is a coin, not a check (same cure as the fast-car test in Task 16a) — cost if wrong: a rare long drag is no longer caught by this test; it is recorded instead as a Stage 2 item ("a car at 20 m/s sometimes drags a lying man 4 to 7.5 m, about 1 try in 30").
431:Ruling (fix wave, landing corner): the fourth navmesh cut (x 7.2-7.6, z -34.0 to -33.0) goes in with its walk added to the test — same cure, walked in scratch, and it closes ledger 88 — cost if wrong: one more cut on a throwaway area.
432:Ruling (fix wave, hard-fall borderlines): default 3.0 m stands; a running jump down the steps sitting on the line (floored 1 try in 4) is the owner's to judge with the slider (sheet, "want your eyes on"); player.max_slope set below a slope's angle making a slide down it a hard fall is left as built and listed in known issues — a slapstick game may well floor a man who slides down a hill, and it needs a non-default slider — cost if wrong: one conditional.
440:Ruling amended (fix wave, hard-fall borderline): the premise "floored 1 try in 4" was wrong — the re-review measured that at a full run (keyboard always) a jump taken on the flight of the steps floors him every time, by 3-4 cm over the 3.0 m line; 3.5 m stops it. The default still stands at 3.0 m (the reviewer's and the spec's "hard fall"; jumping down a flight of city steps at a run and going down is defensible slapstick) and the owner is told directly before playing — cost if wrong: one notch on a slider.
442:Note for 16b: the Stage 2 carry list exists only in final-review.md (workspace, git-ignored) — it must land in docs/stage1-metrics.md known issues before the workspace is deleted; 16b's diff needs its own task review; fix the doc wording from final-rereview.md Minors A and C; then finishing-a-development-branch with the exhaustive "Rulings I made" and "Deferred minors" lists.
445:Ruling (Task 16b scope): with no tuning saved, Step 4 (freeze) is a no-op — DEFAULTS and tunables.json already agree (test-checked); 16b is docs only: final metrics doc (Tuned values: none; B6 with the owner's words; the gamepad half of B6 stays OPEN — real pads untried — and is not ticked), doc wording from final-rereview Minors A and C, the Stage 2 carry list moved out of the workspace into the metrics doc, a new docs/stage1-decisions.md holding every ruling and deferred minor before the workspace is deleted, and a note at the top of the plan that its car numbers are stale — cost if wrong: none; B6's pad line is reported open to the owner, not claimed.

## Deferred minor findings
63:Task 1: minor (deferred): tools/test.sh header comment says exit code is GUT's but script can override to 1.
64:Task 1: minor (deferred): tools/test.sh ignores --import exit status (controller told implementer to tolerate import noise).
65:Task 1: minor (deferred): `-d` comment in tools/test.sh sits above the -gtest block rather than the GUT invocation.
76:Task 2: minor (deferred): save() is not atomic (truncate then write).
77:Task 2: minor (deferred): no test for wrong-type value / non-dictionary section; sections()/keys() untested.
88:Task 3: minor (deferred): steps landing and hill sidewalk do not line up; unchamfered lip up to 0.18 m at the landing's north end (test_area.gd:276).
89:Task 3: minor (deferred): short vertical lips at the four outer sidewalk corners (test_area.gd:207-209).
90:Task 3: minor (deferred): road skin at the hill foot painted GRAY_WALK (test_area.gd:194).
91:Task 3: minor (deferred): build() outside the tree errors and the retry does nothing; add is_inside_tree() guard (test_area.gd:86-89).
92:Task 3: minor (deferred): build() changes the world navigation-map settings and never restores them.
99:Task 4: minor (deferred): missing/malformed animation_map.json breaks the rig without a clear message (character_rig.gd:55).
100:Task 4: minor (deferred): a mistyped clip name is hidden by its fallback; warn or test every non-empty clip exists (character_rig.gd:165-176).
102:Task 4: minor (deferred): walk/run speed ranges overlap; if walk >= run the run clip never shows (character_rig.gd:107-112).
103:Task 4: minor (deferred): set_locomotion()/height_m() fail before the rig is in the tree; undocumented in class comment.
104:Task 4: minor (deferred): no test of speeds between walk and run or above run.
112:Task 5: minor (deferred): reversing brakes at accel (9) not decel (11) while facing >90° away (character_base.gd:117-119).
114:Task 5: minor (deferred): test at test_player_on_foot.gd:188 proves little (never moves while vehicle is set).
115:Task 5: minor (deferred): absolute heights y = 1.2 and 0.0 asserted at test_player_on_foot.gd:212, 219.
116:Task 5: minor (deferred): air_control, max_slope, walk_turn_rate untested.
122:Task 5: minor (deferred): drift test asserts only the mean over seeds 1-10; also assert each seed (or at least five) passes alone.
124:Task 5: minor (deferred): side-by-side props at a run cost a little more speed and drift than before (order-dependent give-back, player.gd:109-112).
130:Infra 1: minor (deferred): test_error_filter.gd calls add_error directly, so it does not prove the tracker is registered with the engine; add a push_error + assert_push_error test.
131:Infra 1: minor (deferred): assert_engine_error_count(n) still counts the forgiven Jolt warning; no test uses it today (noted in project-notes.md).
132:Infra 1: minor (deferred): replacement error tracker is never deregistered at end of run; no observed effect.
136:Infra 1: minor (deferred): TEST_TIMEOUT=0 disables the limit (coreutils), undocumented in the header comment.
137:Infra 1: minor (deferred): timeout without --foreground — Ctrl-C may leave Godot running until the limit (untested).
138:Infra 1: minor (deferred): import step (test.sh:18) and hook compile check (test.sh:21) have no time limit.
144:Task 6: minor (deferred): camera.collision_margin has no effect above 0.288 m though slider max is 0.6 — Task 14 narrows the range or the rig is changed.
164:Task 7: minor (deferred): no test fails if a hit while LIMP resets the limp timer (pile-up case, Review Focus 3).
165:Task 7: minor (deferred): knock_down silently ignored and follow_node() null when setup has not run (subclass _ready without super()).
166:Task 7: minor (deferred): _fits lifts the capsule 0.16 m so lower obstacles are unseen; _last_floor fallback never fit-checked.
167:Task 7: minor (deferred): lowering get_up_time mid get-up stands him at a partial blend (live tuning only).
169:Task 7: minor (deferred): standing character below out_of_bounds_y is not returned.
170:Task 7: minor (deferred): RagdollBuilder parses the profile per character with no check; spec["shape"] never read; joint limits are constants in code not in the profile; comment at ragdoll_builder.gd:16-19 contradicts HINGE_LIMITS sign.
171:Task 7: minor (deferred): dead branch test_knockdown.gd:381-382; no test for a PROP or CHARACTER blocker or for the ring search falling back to the safe point.
172:Task 7: minor (deferred): knockdown.gd (503 lines) holds four responsibilities; stand-point search and pose blend are the natural pieces to move out (Task 11 will want the fit search).
176:Task 7: minor (deferred): _watch_get_up never disconnects its skeleton_updated lambda (logged toe figures for later layouts unreliable); unpinned ground-search part of the blend (get_up_blend.gd:95-98,108); lift can drop in one tick when a joint's ground goes out of reach (>0.24 m drop); ease speed built from GROUND_REACH / get_up_time should have its own name; `var ease` shadows built-in; test comment at test_knockdown.gd:807 overstates; report line 309 out of date.
184:Task 7: minor (deferred): two characters sent to the same safe point while neither has a capsule get exactly the same spot (knockdown.gd:399-407) — round 3 asked to check; "no pop" limit of 0.08 m lets a whole-body pop through (largest legitimate joint move measured 0.038 m); hill get-up test does not assert the first-frame measure; cross-fade removal not pinned.
189:Task 7: minor (deferred): two characters blocked by something solid on both far sides keep their collision exception and stay overlapping until one walks off; exactly coincident capsules are sent along X only even when Z is open.
190:Task 7: minor (deferred): a bystander up to 0.01 m clear is also slid one step; first parting tick can use the floor normal from before he was knocked down; root bone glides after a long throw (nothing rides on it); long-throw test figures move with run history (limit 0.6 m, seen 0.12-0.23); stale comment at test_knockdown.gd:1249-1251; _is_one_floor casts ~70 rays per get-up on his back and does not see a wall beside him.
205:Task 8: minor (deferred): lowering a phase slider mid-attack carries the overshoot forward (ACTIVE and RECOVERY can last 1 tick each; fix `minf(_phase_time - lasts, delta)`).
207:Task 8: minor (deferred): untested — a person standing in between, the repeat check `target in found`; test_a_rising_man_is_aimed_at_where_his_hips_are needs the stand point >0.25 m from the hips; "has ground under it" in the off-ground prop test cannot fail; a downed man's hips up to 0.32 m BEHIND the attacker are also hit.
213:Task 8: minor (deferred): over a crest a very low kick (height 0.2) can be blocked by the ground when the target stands below the edge; no test covers a man lying on a slope; flat-ground impulse point changed for a prop lying on its side (now lands on it, report wording inexact).
231:Task 9: minor (deferred): broken-file fallback for barks untested (pedestrian.gd:399); pedestrian.gd holds reactions and steering in 409 lines — split steering out before adding to it; swapped yell/shove weights would pass test_pedestrian.gd:541.
259:Task 10: minor (deferred): M1 open differential can strand a car with one driven wheel in the air; a locking share max(min(l,r), k*max(l,r)) with k tunable would keep the cure (raycast_car.gd:394-395, 455-457)
260:Task 10: minor (deferred): M2 tests hard-code defaults (test_raycast_car.gd:238, 248, 714; 444/463 fixed in round 1 if shipped)
261:Task 10: minor (deferred): M3 turning-circle test passes by 0.03 m (test_raycast_car.gd:465); steady 0.2 m offset unexplained
262:Task 10: minor (deferred): M4 waking a sleeping parked car on retune is a side effect of setting center_of_mass (raycast_car.gd:258-260); set sleeping=false explicitly
263:Task 10: minor (deferred): M5 tests reach into TestArea privates _hill_y, _hill_top_z() (test_raycast_car.gd:652, 680-681)
264:Task 10: minor (deferred): M6 _yaw_change_after lifts the throttle while steering; say so in the helper comment (test_raycast_car.gd:74)
265:Task 10: minor (deferred): M7 Drivetrain._ratio builds a StringName per call (drivetrain.gd:74)
266:Task 10: minor (deferred): M8 TireMath.HOLD_DAMPING hard-codes 9.81 (tire_math.gd:8)
267:Task 10: minor (deferred): M9 raycast_car.gd 547 lines, test 980; body building and reverse state lift out cleanly if it grows
268:Task 10: minor (deferred): M10 _reversing and _brake_held_from_speed survive a parked spell (raycast_car.gd:123-126) — Task 11 should know
269:Task 10: minor (deferred): place() force_update_transform has no automated test (headless draws no frame)
273:Task 10: minor (deferred): N1 tire_hold_length at its low end (0.004-0.007) with com_height 0.7-0.9 leaves a steady 0.07-0.1 rad/s buzz on the brake (tunables.gd:144, tire_math.gd:38); extreme-slider test never pairs the two keys
274:Task 10: minor (deferred): N2 doc comment split from _roll_deg by _full_lock_deg (test_raycast_car.gd:58-60)
275:Task 10: minor (deferred): N3 stale worked figures in comment (test_raycast_car.gd:466-467)
276:Task 10: minor (deferred): plan line 295 still lists steer_min 7 and steer_speed_ref 30; plan text no longer matches shipped defaults (also brake_front_bias 0.65) — correct the plan at the final review
291:Task 11: minor (deferred): M1 test_he_is_not_swept_through_... does not fail for a swept body (test_vehicle_entry.gd:549); rename or make it bite
292:Task 11: minor (deferred): M2 two flags track "brake down since before entry" (vehicle.gd:36,164; raycast_car.gd:120,219,254) — offered to fix round 1 if it falls out of the throttle fix
293:Task 11: minor (deferred): M3 place() calls _reset_controls() then undoes _brake_held_from_speed (raycast_car.gd:201-202)
294:Task 11: minor (deferred): M4 nearest_vehicle() has no line-of-sight check; he can get in through a wall (player.gd:88); exit does check
295:Task 11: minor (deferred): M5 one exit runs the exit search twice (vehicle.gd:91-109); matters if Task 14's HUD calls can_exit() every frame — Task 14 carry
296:Task 11: minor (deferred): M6 comment layout (vehicle.gd:126-128, raycast_car.gd:11-15)
310:Task 12: minor (deferred): pinned standing can at 12 m/s dead centre is worse than before (rise 0.036-0.060 m, a wheel off 17-28 ticks vs 0.026 m / 0); pinned lying can still wedges (4 of 4); pinned/kerb figures and frames 6c/6d predate the last commit; impact_rearm_time has no test that varies it; freed-body guard untestable.
316:Task 12: minor (deferred): car.exit_max_speed slider above ~2.4 m/s lets his own reversing car floor him on a rear exit — lower slider max to 2.4 or exempt the car he just left for a moment (Task 14 or final review).
325:Task 12: minor (deferred): M1 camera test bounds neither the hit tick nor the stand tick; M2 AT_REST 0.2 m/s and ON_REACH 0.45 m are behaviour thresholds as literals; M3 "nearer side, else right" written three times with two constants, _give_way repeats _part's tail; M4 _shed (a force rule) lives in the sensor, belongs beside Knockdown; M5 gate is closing speed along the normal but knock-down uses the whole relative velocity (a flank closing at 0.5 m/s on a 10 m/s car is a full throw); M6 a vehicle already in the ledger cannot floor him while it stays in touch, and someone getting up in front of a slow car is neither staggered nor moved (drives through him, by reading); M7 give_way() doc says on-his-feet only but adds unconditionally; M8 freed-body test cannot bite and reads private _spent/_offender, impact_rearm_time never varied, light-prop test lacks a reached-him guard; M9 test_raycast_car comment figures stale and rise bound 0.05 vs ship condition 0.03; M10 test_vehicle_impacts.gd 977 lines in one file.
334:Task 12: minor (deferred): M11 a can the corner only brushes is sent ahead at 1.1x the car's whole speed (loose_prop.gd:147-158; gate uses closing, send-ahead uses vehicle speed).
335:Task 12: minor (deferred): M12 a prop's blow can be swallowed — impact_sensor.gd:125 marks it spent before the vehicle's own gates (:140-149); a can from a car since braked to a crawl neither staggers nor counts as the car, and give_way slides him with the car not there (by reading, not run). With it: no range limit on the car arriving through its prop.
336:Task 12: minor (deferred): M13 in_the_way_of() can be masked by another vehicle already overlapping his sensor (impact_sensor.gd:179-185; untested).
337:Task 12: minor (deferred): M14 test gaps — test_vehicle_impacts.gd:1324 logs the car's rise, never asserts; :797 named reset-or-load never calls load_from(); :1459 reads private _offender and indexes a recorded path; :1506 player at 2 m/s only.
338:Task 12: minor (deferred): M15 two GUT "Float/Int comparison" warnings from the new shed tests (never-faster, send-ahead, slow-car); literals NO_SIDE 0.001 and LooseProp.AT_REST reused as "vehicle standing still" (impact_sensor.gd:170).
347:Task 12: minor (deferred): M16 ROOM_LIFT pinned from one side only (0.05 survives mutation; only the sweep tells it from 0.10); loose_prop.gd now 321 lines (room test and pass-over could move out).
354:Task 12: minor (deferred): M17 walking at full stick into a wall at 50-70 degrees with a can standing against it, he is held at 0.01-0.18 m/s for 3.3 s or more (push and knock go by his speed before the slide, player.gd:197-210); the hold predates Task 12 (Task 8 stuck-prop rule), this diff moved the angles; no committed test walks into a wall at an angle. Final review to decide: block or leave behind. Playtest flag.
355:Task 12: minor (deferred): M18 committed bounds looser than the rulings they stand for — test_vehicle_impacts.gd:2005 2.0 m against "about 1.5 m", :1662 1.5 s against "about 1 s", :2139-2140 lift and slowing allowances the code without the pass-over also meets (the shove bounds :2141-2150 are what catch the ride); the one-arrival test's 0.85 does not pin the pass-over.
356:Task 12: minor (deferred): M19 pass-over edges, by reading only — release query capped at MAX_CONTACTS 32 hits (loose_prop.gd:274); a prop over two people lets go of both only when clear of both; exceptions and can_sleep off last as long as a vehicle keeps driving it; props.shed_rearm_time now sets two things (:170, :268); man getting up with a prop in him: test asserts neither where he stands nor what the chair does; ROOM_LIFT reads a cross slope over about 4-9 degrees as no room uphill; eight of thirteen new tests have only the implementer's mutation table as proof they can fail.
369:Task 13: minor (deferred): M3 crash_window/brake_force/crash_speed_change slider corners where braking is a crash (test name claims too much, test_bike.gd:352); M4 UPRIGHT_RATE 30/s is a timing literal (bike.gd:42); M5 _hold_changed(), _add_shape() and the hold speed are copies of the car's and belong in Vehicle; M6 test_crashing_again_after_getting_back_on never crashes again (test_bike.gd:378); M7 "is held again" not asserted (test_bike.gd:489); M8 GUT "1 Orphans PhysicalBoneSimulator3D" notices after three bike tests and some earlier scripts — trace once for all at final review.
376:Task 13: minor (deferred): M9 test_bike.gd:448 the "crashed carries the velocity before" check sits inside `if before.size() == 1` and is skipped in silence if the signal did not fire; pivot_rate's unit has no test; a prop brushed within 0.1 s of taking the 0.3 m edge at 13 m/s or more could throw him (follows from the ruling; unmeasured).
387:Task 14: minor (deferred): M1 TuningPanel.slider_for()/value_text() with an unknown key call front() on an empty array (engine error; comment promises null) (tuning_panel.gd:150); M2 a click can pass through to a punch (the refocusing click; press+release in the tick a menu closes) — check by hand in Task 16; M3 two FocusGuards: freeing one clears the shared block (focus_guard.gd:35-38); M4 _focused starts true without asking the window (focus_guard.gd:23); M5 test_camera_rig.gd:141 still sets collision_margin 0.6, now clamped to 0.25, so the rig's own MAX_CLEARANCE limit is no longer exercised; panel closed while a slider is dragged is untested.
390:Task 14: minor (deferred): M6 with a key still held from before a block, the gamepad button for the same action does nothing until the key is let go (accepted by the re-reviewer as it stands); the new hold tests cover panel and focus loss, not pause (reviewer's probe did; no committed test).
402:Task 15: minor (deferred): M1 after an out-of-bounds vehicle reset the released driver can stand inside a car parked on the player spawn (main.gd:84,100-102; fix: player.put_back after _empty) ; M2 _free_place() looks only for vehicles — a car sent home can land on a standing pedestrian (main.gd:111-116); M3 LooseProp.is_home_free() ignores other props (loose_prop.gd:132-137); M4 perf scenario stops at 600 frames mid-street, not the street's length; worst frame 33-46 ms unexplained; M5 overview_05 cuts off the 10 % and 40 % ramp labels (shot_runner.gd:126); M6 a scenario can miss its point and still exit 0 (shot_runner.gd:230,253-256); M7 `bash tools/shots.sh ""` starts the normal game with mouse capture until timeout (shots.sh:7, shot_runner.gd:59); M8 _count_presses_that_respawn() returns a bool (test_main_scene.gd:268); M9 structure: main.gd holds resets+bounds (ok under 200 lines), shot_runner.gd 471 lines — split scenarios from helpers if Task 16 adds much.
416:Task 16a: minor (deferred): M2 measure's wait for the main scene has no limit of its own and a failed run leaves the previous metrics.json looking current (measure.gd:9-10,100; shots.sh:32); the "gives up after 100 s" comment is wrong for measure; M6 test_vehicle_impacts.gd:1299-1300 comment blames tick position, the larger effect is simulation history; M7 overlong comment line above _measure_ramps.
427:Final review: minor (deferred): Minor 6 player.gravity reaches only people on their feet (limp bodies, props, vehicles fall at 9.8); Minor 7 car.exit_max_speed also governs the bike; Minor 8 drivetrain FADE_START/FADE_TORQUE literals; Minor 9 tuning_panel _row_for front() on empty; Minor 10 two "below the world" heights; Minor 11 two test names claim more than the tests do (test_bike.gd:507, test_vehicle_entry.gd:606); Minor 12 PhysicalBoneSimulator3D orphan notices untraced; Minor 13 two GUT Float/Int warnings.
437:Final review: minor (deferred): A docs call the running jump on the steps chance — at a full run (keyboard always) a jump taken on the flight itself floors him every time, by 3-4 cm over the 3.0 m line; 3.5 m stops it (playtest.md:142-144, metrics.md:248-250) — owner told directly; wording to fix in 16b; B limp-body test's "launched" bound on the median guards only a gross launch in most tries; hips-under-the-car time at 5 m/s would protect the second guard directly (printed, not asserted); `limps[0] == 1` is inert; C metrics.md:252 "1 to 3.5 m" vs measured 0.9-3.3; :309 measure run was before the fourth cut (harmless); f52de5c message says 1440 tries where 480 is right.

## Parked findings and hazards
36:| T10 / T11 | parked default true; intent used as-is with no driver | agree |
234:Task 9: complete (commits 20660c7..8fb1548, review clean after 1 fix round, 1 parked: stuck at the steep test ramps — carry to Task 15)
240:Task 11 carry: parked hold is `sleeping`, never `freeze`; set parked=false on entry, true on exit; camera follows yaw only (body pitches 2 deg, rolls 3); exit points about x=-1.5 / +1.5 / z=+3.0 in car space; place() takes the surface transform.
258:⚠️3 -> Task 11 carry: test that the player walking into a parked car on the hill does not move it, and that a ragdoll resting on it does not keep it awake for ever. ⚠️5: scratch-script figures unverified by anyone but the implementer; final review may ask for a spot re-run.
283:Task 13 carry: Bike extends Vehicle; _build_seat(...) in _init, _read_driver() first in _physics_process, override _parked_changed/_reset_controls; in a crash release_driver(at) first, receive_hit after.
319:Task 12: hazards on shipped code (found in fix round 0): a prop struck 1.5-6 m before a limp body lifts the car over 0.03 m in 18 of 144 layouts (worst 0.158 m, wheel off 55 ticks; driven-over tests do not cover the combination); a lone lying can at 0.23-0.28 / 0.56-0.60 m off centre goes under the nose corner (0.019 m, 0.44 rad/s at 20 m/s); a standing can between car and kerb at 3-5 m/s ends under the stopped car in ~60 % of cases.
339:Hazard (final review + playtest): lying can pinned against a wall by the car — worst rows worse after the knock (see ruling on rule e); kerb can: 5 m/s jolt mean 6.1 g against 5.7, one can ends 0.108 m in the world.
348:Hazard (final review + playtest): on foot between two walls one prop apart the prop is pushed along (4.3 m in 5 s; pinned by test); a chair lying along the road is skimmed over by the car at 20 m/s (rise 0.010 m; not checked on 53ca74b).
360:Task 13: report DONE_WITH_CONCERNS, commits 0c7367d 4bbaf72 (implementer: bike script 30/30 x3, full suite 475/475; Bike extends Vehicle, vehicle.gd unchanged; mask WORLD|VEHICLE|PROP; parked by sleep; 13 new [bike] keys; unrequested pivot_rate). Review dispatched (opus) on review-7f86766..4bbaf72.diff -> task-13-review.md
375:Task 13: fix round 1/5 (3 addressed, 0 open — crash rule counts direction when the frame was touched; parked bike stands straight; pivot off under brake and in deg/s; no new Critical/Important; commits 4bbaf72..d71bdf2). Re-review: task-13-rereview-1.md.
377:Playtest flags (Task 13): no pedalling animation (sitting pose tipped forward); thrown from above the bars, about 0.5 m higher than he sat; a car pushes a parked bike along upright; clipping a house corner while riding along the fronts throws him; nose to a wall, accelerate + steer hauls it round; a glancing wall at speed now throws him; to judge: crash_speed_change, lean_max, steer_min, pedal_force.
422:Final review (fable) on ddc8d8e..283cf6f: 0 Critical / 2 Important / 13 Minor; ready to merge and for the playtest "with fixes" (final-review.md). I1 a hard fall never makes anyone go limp (spec B3; absent from plan and code; player lands standing from 26 m). I2 a pedestrian knocked off the hill or onto the ground beside it never gets back on his route (navmesh joins over ledges at the hill's toe, both sides, and between the steps and the hill sidewalk; five of six probe walks never arrive) — the same defect as the parked ramp finding (ledger 225), cured in Task 15 at the ramps only.

## Playtest flags and carries
222:Task 9: playtest flags: backing away looks like walking off (characters cannot walk backwards); after a reaction he may turn back to the nearest route point; boxed in on both sides he waits with no limit.
242:Playtest flags (Task 10): kerbs harsh (4.4 g at 8 m/s); little body roll (2.9 deg); no engine braking; no power oversteer; full lock left-right at 40 m/s spins.
270:Playtest flags (Task 10, more): reverse needs a fresh press of brake; no engine braking (1.4 km coast from 60 mph); held full lock at speed spins.
286:Playtest flags (Task 11): camera cuts on getting in/out; reversing camera stays behind the car (cannot see behind without turning the view); entry and exit are instant, no door animation; player can get in from in front of the bumper if the doors are within range.
287:Task 11: fix round 0 (entry hold) commit 133a23a; Vehicle.is_held(); playtest flag: light pad throttle (<0.4) on the 22 % hill releases the hold and rolls back
300:Playtest flag (Task 11): W held through entry does nothing until pressed again, on the flat too.
308:Task 12: concern 1 (props ride the nose after the friction cure) held before review: implementer resumed for measurements only (steering wobble, lane change, lift, brake; on-foot prop feel at friction 1.0 vs 0.35; getting out of a rolling car). Rule after figures: sheds within ~1 s under normal input = accept + top playtest flag; glued through steering = one bounded attempt with strict exit (42-run sweep < 0.03 m and 0 wheel-off, centred can clear of nose within ~1 s at 8 and 20 m/s, prop-on-nose-into-person table holds), else ships as is.
309:Task 12: playtest flags: camera distance pops 1.1 m on hit and on standing; a car between camera and player hides him (impact_6d: only head and shoulders over the roof); jump slider >= 1.0 m lets him be inside the bonnet up to 0.3 s, at 1.5 m and 25 m/s he clears the car; squeezed between a creeping car and a wall the flank overlaps him 0.27 m; car loses no speed to a person; nobody rides the bonnet (slid off by rule); kicked props travel 0.38-0.48 as far as before (props.drag), and a prop the player walks into is pushed along upright instead of falling over.
311:Carry Task 14: props.friction above 0.5 brings the car hop back (0.5 is the edge) — slider max or a note; props.* reach a sleeping prop only when next woken; new [props] section and six new ragdoll keys.
312:Carry Task 15: a person can be thrown 95 m and a pushed can carried as far as the car drives — out-of-bounds reset must cover characters and props; do not place a second car at car_straight.
313:Carry Task 13: see task-12-report.md "For later tasks" (bike on VEHICLE knocks people down at 2.5 m/s; min(source.mass, body_mass); ejected rider needs clearance; sliding-off rule vs a bike's origin; bike mask vs props).
320:Task 12: review dispatched (fable) on e02049e..191cd63. If nose-riding / on-foot gliding comes back Important: fix round 1 resumes from the patch and the implementer's three "needed to ship" items; re-rule the exit first (kerb row compares two states that both leave the can under the car ~60 %). If not: top playtest flag, and the patch is abandoned (Tasks 13-14 touch tunables.json, player.gd, loose_prop.gd).
340:Carry (Task 14): Tunables.reset_to_defaults() and load_from() emit no `changed` — make both emit so sleeping props (and any listener) follow a reset or load; five props.shed_* sliders.
349:Carry (Task 13): LooseProp._shed() takes the vehicle `as Vehicle` (needs half_width()); Vehicle.half_width() sees only BoxShape3D children directly under the body — a bike of capsules or nested shapes must override it; a thrown rider is a limp body a bike-driven prop passes over. Carry (Task 14): props.shed_min_speed is vehicles only — say so in the panel. Carry (Task 15): a prop left in a limp body holds collision exceptions until clear or he is freed.
357:Playtest flags (Task 12, replaces "pending fix round 1"): struck props leave the nose to the side with room (creeping under 1 m/s still pushes); a chair beside someone run down passes through him for a moment and can be left standing in him under a stopped car; walking into a can sends it aside (about 1 s; part stick 1.1-1.8 m of walking); walking diagonally into a wall with a can against it can hold him; the car rocks about 1.5 degrees through a row of cans at 100 km/h; cans against a kerb or wall still end under the car sometimes.
377:Playtest flags (Task 13): no pedalling animation (sitting pose tipped forward); thrown from above the bars, about 0.5 m higher than he sat; a car pushes a parked bike along upright; clipping a house corner while riding along the fronts throws him; nose to a wall, accelerate + steer hauls it round; a glancing wall at speed now throws him; to judge: crash_speed_change, lean_max, steer_min, pedal_force.
384:Carry (Task 15): wiring lines are in task-14-report.md lines 94-115 (CanvasLayer; hud.player; pause menu before panel; guard.watch(panel), guard.watch(pause_menu)); remove main.gd's Input.mouse_mode line and all of _unhandled_key_input(); anything reading `respawn` straight from Input must check FocusGuard.input_blocked; shot runs leave the guard out. Carry (Task 15/16): the click that refocuses the window may throw a punch (untested); measure frame times with vsync off (this display reports 30 Hz).
391:Carry (Task 15): `respawn` has a keyboard binding (R): read it through InputReader._just_pressed() (or an InputReader function), never straight from Input.
392:Playtest flags (Task 14): after closing the panel or pause, or tabbing back, a held key or trigger does nothing until pressed again; the click that brings the window back may throw a punch; Save writes game/data/tunables.json including the drunk level ("save while drunk, start drunk"); display reports 30 Hz (vsync shows 30 FPS).
397:Playtest flags (Task 15): arms swing out sideways as a shove ends (fight_04); the player hides his opponent from the normal camera (fight_07-09); the kick looks like a punch (no kick clip); one kick sends the can above head height (fight_11); rider floats above the bars at the crash (bike_05); he never pedals; readout says "FPS 1" for the first moments; the hill road is too narrow for a U-turn.
398:Carry (Task 16): average frame time (8.9 ms, ~114 fps) is a limit from outside the game (an empty project runs the same); quote p95 and max, find what sets the limit if cheap; single-frame hitches up to 46 ms unexplained; each shot run takes keyboard focus for about 0.7 s at start.
438:Final review: out of scope, for Stage 2: the mesh still joins landing and sidewalk over a 0.2 m ledge at z -33 to -31.3 in one direction (no pedestrian is ever sent there in this build); a general bake-time ledge check, not hand cuts; a man kicked off the east sidewalk takes ~200 s to walk back; driving over a lying man drags him 4-11 m about 1 time in 11 at 20 m/s.
