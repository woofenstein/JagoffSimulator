# Stage 1 metrics

The record Stage 1 hands to Stage 2.

**Final, 2026-12-26: the owner has played and saved no slider change.** Three things are still open: real
gamepads have not been tried, and the owner has not said whether jumping down the steps should floor
him, or what to do about the missing animations. The decisions made along the way are in `docs/stage1-decisions.md`,
and the complete build ledger is `docs/stage1-build-ledger.md`.

**Update, later on 2026-12-26.** Asked to try the Xbox and PS5 pads and say what worked and what did
not, and for a call on the steps jump, the owner replied: "All good. Proceed". The builder reads that
as: the pads worked. The owner gave no detail on which pad or which actions, so that is a reading, not
an itemised result. The steps jump was not answered and stays at 3.0 m; the animation decision is
still open. Stage 1 was merged into `main` on that word. Where this document says below that pads are
untried, this paragraph is the later state.

Sources: `artifacts/metrics.json` (`bash tools/shots.sh measure`), `artifacts/perf_perf.json`
(`bash tools/shots.sh perf`), unless a line names another source. `artifacts/` is not in Git, so the numbers are copied here.

## Settled speeds

| What | Value | | How it was measured |
|---|---|---|---|
| Walking | 1.50 m/s | 3.4 mph | Distance covered in 3 s on the flat, after 2 s to get going |
| Running | 5.00 m/s | 11.2 mph | The same |
| Car, top speed | 58.34 m/s | 130.5 mph | The speed at which full throttle in top gear neither gains nor loses, found by trying speeds and halving the gap |
| Car, reached 2300 m from a standstill | 54.7 m/s | 122 mph | Full throttle along the straight. The straight is too short to reach the top speed from rest |
| Car, 0 to 60 mph | 7.33 s | | First tick of throttle to the first tick at 60 mph |
| Car, 60 mph to 0 | 36.8 m | 121 ft | Full brake on the flat |
| Bike, top speed on the flat | 9.0 m/s | 20 mph | Pedalling until 2 s gain less than 0.01 m/s |
| Car width | 1.85 m | 6.1 ft | The body that collides |

Slopes, on the test ramps (10 to 40 % in steps of 5):

| What | Steepest | How it was decided |
|---|---|---|
| Car climbs | **at least 40 %** | From a standstill, twice, each within 20 s: with all four wheels on the slope, 18 m further up (5.3 s on 40 %), and from the flat 4 m before the foot to the same height (4.3 s on 40 %) |
| Parked car holds | **at least 40 %** | Moved no more than 2 cm in 10 s after being put down. It moved 0.5 cm on 40 % |
| He walks up | **at least 40 %** | From a standstill, 18 m further up in at most twice the time the flat takes, then stands without sliding. 13.5 s on 40 % |

All three passed the steepest ramp there is. 40 % is where the ramps end, not where the car or the
man does. The car's real limit is not known. The man's nominal limit is the setting
`player.max_slope`, 46 degrees (about 104 %); nothing above 40 % has been tested.

Room left on each side when the car drives the middle of a lane at 30 m/s (67 mph) for 500 m:

| Lane | 2.7 m | 3.0 m | 3.3 m | 3.6 m |
|---|---|---|---|---|
| Room each side | 0.42 m | 0.57 m | 0.72 m | 0.87 m |

The car was steered by the program, which holds the line to within a millimetre. So this is lane
width less car width, halved; it says nothing about how much a person wanders.

These agree with the Task 10 probes: 0 to 60 mph 7.33 s and braking 36.76 m, both the same; top
speed between 56.6 and 59.7 m/s.

## Tuned values

**None.** The owner played on 2026-12-26 and saved no slider change. The values in
`game/data/tunables.json` at this commit are the settled ones, and the built-in defaults are the same.

The plan's list had 115 numbers; the game has 155, because 40 were added during the build. Of the
plan's own, these were changed before the owner played:

| Number | Plan | Now |
|---|---|---|
| `car.brake_front_bias` | 0.65 | 0.72 |
| `car.steer_min` | 7 degrees | 3 degrees (slider now starts at 1) |
| `car.steer_speed_ref` | 30 m/s | 20 m/s |
| `camera.collision_margin` | 0.2 m, slider to 0.6 | 0.2 m, slider to 0.25 |

## Street proposals for Stage 2

Worked out from the numbers above, not judged by feel. They change if the speeds
are tuned later.

| What | Proposal | Rule |
|---|---|---|
| Lane width | 3.0 m | Narrowest lane with at least 0.5 m each side at 30 m/s |
| Sidewalk width | 1.8 m | 1.8 m unless two people side by side (2 x 0.64 m + 0.5 m = 1.78 m) do not fit. They fit, with 2 cm over |
| Block length, on foot | 100 m | Running speed x 20 s |
| Block length, by car | 78 to 104 m | 6 to 8 s at 13 m/s (29 mph) |
| Steepest street | 35 % | 5 points below the lower of what the car climbs and he walks |

- One block length of 100 m satisfies both rules (7.7 s by car).
- 35 % rests on the 40 % ceiling of the ramps, so it is on the safe side for what the car and he can
  do. Whether so steep a street *feels* good has not been judged: the test hill is 22 %.
- Consider wider lanes if the owner finds 3.0 m tight. The rule was met by a program driving.

## Drive-time arithmetic

Road covered per minute at a steady speed. Corners, hills and stops are not counted, so real drives
cover less.

| Speed | Road per minute |
|---|---|
| 13 m/s (the plan's "30 mph" figure) | 780 m |
| 25 mph (11.2 m/s) | 671 m |
| 35 mph (15.6 m/s) | 939 m |
| 45 mph (20.1 m/s) | 1207 m |
| 60 mph (26.8 m/s) | 1609 m |

The car has no cruising speed of its own; these are road speeds chosen for the table.

- **Downtown to Highland Park in "a couple of minutes"** (design, A5): 2 minutes is about 1.6 km of
  game road at 13 m/s, or 1.9 km at 35 mph.
- **A suburb in "several minutes"**: taking that as 4 to 6 minutes, mostly parkway at 60 mph, it is
  about 6.4 to 9.7 km of road. At 45 mph it is 4.8 to 7.2 km.

## Camera distances

From `game/data/tunables.json`. The owner played and saved no slider change.

| | Distance | Height | Field of view |
|---|---|---|---|
| On foot | 3.4 m | 1.6 m | 70 degrees |
| Car and bike | 6.5 m | 2.2 m | 75 degrees |
| Knocked down | 4.5 m | as on foot | as on foot |

The view swings behind a vehicle with a lag of 0.35 s, 1.5 s after he last moved it himself, once
the vehicle does 1.5 m/s. It keeps 0.2 m off walls.

## Frame times

1920 x 1080 in a window, vsync off, RTX 4090 and Core Ultra 9 285K. A drive down the street with
all six pedestrians in view: 600 frames, then everything reset and the same 600 again. In ms:

| | First drive: average | 95 % are under | Worst | Second drive: average | 95 % are under | Worst |
|---|---|---|---|---|---|---|
| Whole frame | 8.86 | 10.2 | 47.0 | 8.86 | 10.1 | 42.8 |
| Physics | 1.36 | 2.1 | 5.9 | 1.35 | 2.2 | 5.1 |
| Scripts, per frame | 0.13 | 0.2 | 0.5 | 0.13 | 0.2 | 0.5 |
| Renderer on the CPU | 0.57 | 0.8 | 1.9 | 0.57 | 0.8 | 2.0 |
| Those three together | 2.06 | 2.9 | 7.0 | 2.05 | 2.9 | 5.9 |
| Graphics card | 1.89 | 4.4 | 6.0 | 1.87 | 4.4 | 5.0 |

Read from the clock at the start of the frame's physics, at the start of its scripts and at the
start and end of its drawing; the renderer's two rows are Godot's own measurement. Godot's built-in
process and physics times were not used: they are renewed once a second with that second's worst.

**60 frames a second here:** the average and the 95 % figure hold it with room to spare. 7 frames of
the first 600 and 5 of the second took longer than 16.7 ms.

The same file's top lines (`avg_ms`, `p95_ms`, `max_ms`), the ones quoted before this task, time the
first drive from script start to script start instead of from drawing end to drawing end: 8.88 on
average, 95 % under 11.0, worst 52.0, 8 frames over 16.7. Both are right; compare like with like.

**What caps the average: something outside the game.** The processor's part is about 2 ms and the
card's about 2 ms; the other 7 ms or so are spent waiting inside the drawing call. An empty Godot
project at the same size waits the same way: 8.7 and 8.9 ms on average. Whether it is the graphics
driver, Windows or the screen is open. Godot's own frame limit and vsync were both off. Both windows
were in the background, as all scripted runs are, so a limit on background windows is not ruled out.

**The hitches are not the game loading things for the first time.** They come back in the second
drive, at different frames each time (slowest first: 196, 81, 411, 189, 302; then 353, 122, 457,
595, 594), and no shader was compiled in either. In the slowest three of each drive nearly all the
time is that same wait: the game's own work was 1.7 to 3.4 ms. The empty project has hitches of up
to 27 ms too. So most of them look like the same outside cause; that is inferred, not proven.

**What it means for a GTX 1660 / RTX 3050 at 1080p.** On an average frame, *this test area*
should hold 60 frames a second. On its heavier frames the graphics card probably still does
(moderate confidence), but the processor may only just manage and could miss some (low confidence).
This is an estimate, not a measurement, and it covers ordinary driving only: nobody was limp and
nothing was piled up in the drive it rests on.

- 95 % of frames need at most 4.4 ms of the card, 3.8 times less than the 16.7 allowed, and the 4090
  did that nearly asleep. During a separate `perf` run (same results to within a few percent)
  `nvidia-smi` showed its core at about 240 to 330 MHz of 3120 and its memory mostly at 405 of
  10501. Its card times are those of a much slower card.
- The one outside assumption: at about 300 MHz a 4090 has roughly twice the computing power of a GTX 1660 and about that of an
  RTX 3050, and far less memory speed than either. (From the cards' published specifications, as
  remembered, not looked up or measured here.)
- Doubling the card's times gives about 4 ms on average and 9 ms for 95 % of frames, under 16.7.
- The processor is the tighter of the two. At 60 frames a second every frame has two physics ticks;
  here most had one, so the physics is counted twice below. One tick took 1.28 ms on average: the
  1.36 ms in the table above is per frame, and the 600 frames held 640 ticks (1.36 x 600 / 640).
  "Slower" means a processor two to three times slower than this one, against the same 16.7 ms:

  | Processor's work per frame | Here | Slower |
  |---|---|---|
  | Average: 2 ticks x 1.28 physics + 0.13 scripts + 0.57 renderer | 3.3 ms | 6.5 to 10 ms |
  | Heavy frame, from the 95 % figures: 2 x 2.17 + 0.2 + 0.8 | 5.3 ms | 11 to 16 ms |
  | Slowest frame recorded, as it was | 7.0 ms | 14 to 21 ms |

  The heavy-frame line is on the high side: some measured frames already held two ticks, and the
  three parts need not peak together. The average fits easily, the heavy frame barely, the slowest
  perhaps not.
- Limp bodies and pile-ups were not measured. They add physics work, the part with the least room.
- What could make this wrong: the clocks jumped about and were sampled four times a second; cards of
  different generations do not compare by clock alone; the slower processor is assumed.
- It says nothing about the real map, which will have far more to draw and more people. Only a run
  of `bash tools/shots.sh perf` on such a card settles it.

The owner's screen was running at 30 Hz. With vsync on, as in normal play, the game then shows 30
frames a second whatever the machine can do.

## Animation gaps

The free Quaternius packs have no clip, or only a near match, for these moves. Stage 1 uses the
substitute.

| Key | Substitute | How it looks |
|---|---|---|
| `kick` | The right-hand punch (`Punch_Cross`), slowed to the kick's timing | A slow punch; no leg moves |
| `shove` | The pushing-a-heavy-object loop (`Push_Loop`), cut to the shove's timing | Both palms out in a deep forward lean; reads as a shove, but the arms arrive by blending, with no wind-up |
| `lay` | First frame of the getting-up clip (`LayToIdle`) | Flat on the back, completely still |
| `get_up` | `LayToIdle`, a real clip, but only from lying on the back | Sits up, then stands. Someone who lands face down has to be blended into it |
| `ride` | The driving pose used for `sit` (`Driving_Loop`) | Sitting upright with hands forward; the legs do not pedal |

Ways to get real clips later: the paid full Quaternius packs (also CC0), or Mixamo with the
owner's Adobe account.

**Owner's decision: still open** on 2026-12-26. The owner has been told about these gaps and stand-ins
and has played with them, but has not said whether to get real clips.

## Known issues and follow-ups

**Rolling downhill.** Two trash cans stand on the hill for it, in the empty parking lane on the left
going up, 20 and 28 m from the middle of the crossing. Measured with one run of each case on clean
road, 22 % slope (headless probe, not in the repository):

| Trash can | What it does |
|---|---|
| Standing, or lying along the slope | Stays |
| Lying across the slope | Rolls. 8.7 m in 5 s, at most 2.8 m/s, to the bottom of the hill |
| Lying 20 or 45 degrees off that | Rolls 12 to 29 m downhill, curving, and falls off the east side of the hill |
| Lying 70 degrees off | Creeps 3 m, curving to the curb |
| Kicked or shoved straight downhill | Flies and slides 18 to 21 m, does not roll, stops |
| Kicked or shoved to the side or at a slant | From 2 m uphill to 30 m downhill, depending on how it lands |

- A cone lying across the slope rolls at the same pace. A chair on its side stays.
- With `props.drag` at 0 the can covers 14.7 m in 5 s instead of 8.7 m. The drag is what holds it to
  a slow jog (2.8 m/s at most; he walks at 1.5). `props.friction` at 1.0 instead of 0.35 made no
  difference to a rolling can.
- The pace is the owner's to judge; nothing was tuned.

**Vehicles**
- The car and the bike are plain boxes and cylinders built in code. The design asked for downloaded
  free (CC0) models; this needed no download and suits a gray test area.
- Full lock held above 25 m/s (56 mph) spins the car within seconds; short taps do not. The lasting
  cure would be more grip at the rear (`car.rear_grip_bias`, not built).
- No engine braking (about 1.4 km to coast to a stop from 60 mph), no power slides, 2.8 degrees of
  lean at most, and curbs reach 4.4 g at 8 m/s.
- A light trigger press on the hill (under about 0.4) lets the car roll back.
- A can or chair against a wall or curb can end up under the car and lift it a little. A row of
  props at 28 m/s rocks it for a moment (turn rate up to 0.64 rad/s against a test bound of 0.6).
- The car loses no speed to people. Props pass through a limp body when a car drives them.
- Driving over someone lying in the road (for Stage 2: cars and limp bodies). At 20 m/s (45 mph)
  the car usually passes over him and he ends about half a metre from where he lay. Now and then
  it catches him and drags him 4 to 11 m down the road: between 1 try in 30 and 1 in 11 with him
  lying along the car's path, depending on how it is counted, and about 1 in 30 with him lying
  across it. At 5 m/s (11 mph) it did not happen in 720 tries. Which way it goes turns on a few
  centimetres, and in the automated checks on what was simulated earlier in the same run. That
  check used to drive each case once, and failed in the full run when this wave's new checks were
  added ahead of it (4.2 m against 4 m), with no change to the game. It now drives each case 15
  times and holds the 4 m to the middle result.
- `car.exit_max_speed` above about 2.4 m/s lets his own reversing car knock him down as he gets out.
- A car pushes a parked bike along upright. Riding along the house fronts can throw the rider at
  the gaps between houses.

**People**
- Landing face down uses a stiff blend (no clip). Hands and feet have no body of their own when limp.
- On a downhill slope attacks reach less far, by 0.1 to 0.2 m on the hill road.
- Attacks drop his speed to a walk at once. The shove rarely connects with a man on the ground.
- Walking at a slant into a wall with a can against it can hold him for three seconds or more.
- A pedestrian boxed in on both sides waits without limit.
- Falling. A drop of `ragdoll.hard_fall_height` (3.0 m) or more floors whoever lands from it; it
  goes by height, not speed. A man who lands at a run is thrown on 0.9 to 3.3 m.
- Jumping down the steps sits just over that line. At a full run, which the keyboard always is, a
  jump taken from the flight itself floors him every time: he lands 3.03 to 3.04 m below the top of
  the jump, 3 to 4 cm over. A jump from the landing, its first steps or the last 2 m above the foot
  does not. At four fifths of the stick, or walking, it never does. With the slider at 3.5 m it did
  not happen in 15 tries. The default stays 3.0 m. **The owner has been asked and has not answered.**
- The far end of the 10 % ramp is 2.99 m high, just under the line.
- With `player.max_slope` set lower than a slope is steep (below 30 degrees for the steps, 22 for
  the steepest ramp), he slides down that slope instead of walking, and a slide of 3 m or more
  down counts as a fall: he goes limp at the bottom. Left as built.
- Closed: a pedestrian knocked off the hill used to walk into its side and stand there for good.
  The navigation mesh no longer leads over the hill's low sides at its toe, or from the steps
  onto the sidewalk where they are not level (below the landing, and at its north end, where one
  could be caught in the corner of the railing). In the full scene one kicked off the east
  sidewalk where it is 8.6 m high was back on his route after 173 s (round the houses and up the
  steps): slow, not stuck.

**Camera and controls**
- Views cut instantly between on foot, vehicle and knocked down. On foot the player hides his
  opponent.
- Real gamepads have never been tried, only simulated presses. The owner: "Keyboard only so far".
- The click that brings the window back may throw a punch.

**Test runs and tools**
- `artifacts/perf_perf.json` was measured before the two cans were put on the hill. They stand asleep
  there, out of the drive it measures.
- The rare Jolt "exceeded the maximum number of jobs" warning did not appear in the unfiltered logs of
  `measure` (twice) or `perf` (twice). The scripted runs do not fail on it, so it has to be looked for.
  The game's own logs from 2026-12-26 (three windowed starts, the last of them the latest start
  recorded) hold no warning or error line at all.
- What caps the frame rate at about 114 a second, and what causes the hitches, is open.
- Closed: leaving the area in a vehicle while a car stood on the player's start used to put him
  inside that car. He now stands beside it.
- `bash tools/shots.sh measure` deletes the last `artifacts/metrics.json` when it starts, so a run
  that fails leaves no numbers behind.
- The `overview` picture of the ramps cuts off the 10 % and 40 % labels.
- The windowed test runs take the keyboard for about 0.7 s when they start.

## For Stage 2

What the final review handed on. Numbers in brackets, such as "(221)", are records in the build
ledger, `docs/stage1-build-ledger.md`: record N is on line N + 5 there. Most are also in the
appendixes of `docs/stage1-decisions.md`, where each line starts with its number.

**Two rules this stage paid for, to open the Stage 2 plan with**
1. **The walkable map must never join two places a person cannot climb between** (a ledge over
   0.11 m). Check it by a test over the whole map when it is built. Here it was cured with hand-placed
   cuts, and a city will have more such ledges than anyone finds by hand. (221, 225, 426)
2. **Every pedestrian needs a way out of standing still:** if he wants to walk, nothing blocks him and
   he has not moved for some seconds, something must act. (426)

**And one for the plan itself:** read the spec's requirement lists line by line against the plan before
accepting it. The missing hard fall and the stuck pedestrians were both things the spec or the
project's own notes already said.

**People walking**
- One short ledge is still joined, in one direction: from the hill sidewalk to the landing of the
  steps, up to 0.2 m high. No pedestrian here is ever sent across it. It needs the general rule
  above, not a fifth cut.
- Knocked off the hill's east sidewalk, a man takes about 200 s to walk back. Slow, not stuck.
- They wait without limit when boxed in, cannot walk backwards (backing away looks like walking off),
  and can pace for ever in front of a row of three or more spaced obstacles. (222, 230)
- Someone placed within 0.3 m of a curb face pops up 0.02 to 0.08 m. Fit people from the ground up once
  there are real curbs. (183)

**Cars, once there is traffic**
- A car with one driven wheel in the air is stranded. (241, 257, 259; record 241 is a note: "a car hung
  on a ramp or kerb can be stuck")
- The side of a car brushing a man at 0.5 m/s, while the car does 10 m/s, throws him as hard as a
  head-on hit. (325 M5)
- A car already touching a man cannot knock him down while it stays in touch, and it drives through
  someone getting up in front of it. (325 M6)
- Driving over a man lying in the road at 20 m/s drags him 4 to 11 m, up to about 1 time in 11.
- Cans and chairs against cars, walls and limp bodies: rough cases remain. (319, 339, 346, 348)
- More grip at the rear, if spins at full steering bother the owner. (246, 254)

**Player and bike**
- He can get into a car through a wall. (294)
- Attacks reach less far on slopes. (210)
- A bike that can fall over. (368)
- `player.gravity` moves only people on their feet. Limp bodies, cans and vehicles fall at 9.8 m/s2
  while a jump falls at 16. Say so in the panel, or decide otherwise. (427)

**Menus and saving**
- Menus that a gamepad can operate; today the panel and pause menu need a mouse.
- Save should not be able to leave a half-written file. (76)
- Two focus guards at once share one block, so removing one frees both. (387 M3)

**Tidy the code before building on it**
- Split up the long files: `knockdown.gd` (543 lines at the final review), `raycast_car.gd` (567),
  steering out of `pedestrian.gd`, `loose_prop.gd`, `main.gd`, and `test_vehicle_impacts.gd`.
  (172, 231, 267, 325 M10, 347, 402 M9)
- Move what the bike copied from the car into `Vehicle`, and the limp-body push beside the knockdown
  code; one shared rule for which side to give way to. (325 M3 and M4, 369 M5)
- `CharacterBase` looks for `TestArea` by name, and `main.gd` owns the limits and the reset of that one
  area. Both must go before there is a second place.
- The test area can only be built inside the running scene, and never puts the map settings back.
  (91, 92)
- Check the limp-body data and the animation list when they load, with a clear message for a missing
  file or a misspelled clip. (99, 100, 170)
- The engine's `FADE_START` and `FADE_TORQUE` become data when there is a second car. (427)

**Checks to improve; none holds anything up**
- Tests that cannot fail, claim too much or miss a case: 77, 114, 207, 291 M1, 325 M1, M8 and M9, 337,
  355, 356, 369 M6 and M7, 376 M9, 427 (Minor 11).
- Tests whose figures shift with what ran before them need margins that say so. (190, 343, 416 M6)
- The limp-body test in `test_vehicle_impacts.gd` allows one extreme launch in a minority of tries. A
  cap on each try, well above the largest seen on the real code (38.5 m/s at 20 m/s), would close that;
  so would a check on how long his hips are under the car at 5 m/s. Its check that he goes limp only
  once cannot fail. (437)
- When car numbers are next changed, tests that assume today's defaults will move, and the
  turning-circle test passes by only 0.03 m. (260, 261)
- Watch the game's log for the Jolt job warning. (133)

**Noted during the build and not checked again since; not on the final review's list** (Appendix A of
the decisions file)
- He stalls for a moment when he touches a can, although his speed says otherwise. (125)
- An attack's animation can drift from the moment it lands when its sliders are moved. (101)
- Near a curb he usually gets up by the stiff blend, not the clip. (191)

## What the owner will see and do: the evidence (spec B2)

Tests are in `game/test/integration/`; pictures are `artifacts/<name>.png`, from
`bash tools/shots.sh <scenario>`.

| B2 line | Tests | Pictures |
|---|---|---|
| Walks, runs, jumps, camera behind | `test_player_on_foot.gd`: `test_walks_at_walk_speed_on_the_flat`, `test_runs_at_run_speed_and_takes_time_to_get_there`, `test_jump_apex_matches_jump_height`; `test_camera_rig.gd`: `test_orbits_at_configured_distance_in_the_open` | walk_01 to walk_08 |
| Shoves, punches, kicks; they fall, get up, react | `test_combat.gd`: `test_shove_and_kick_knock_down_but_punch_staggers`; `test_pedestrian.gd`: `test_reacts_after_getting_up_from_a_knockdown`, `test_yell_shows_a_bark_then_resumes`, `test_back_away_increases_distance`, `test_shove_back_staggers_the_player_but_never_knocks_him_down` | fight_01 to fight_09 |
| Knocks over cones, cans, chairs | `test_combat.gd`: `test_hits_props`, `test_a_kick_gives_every_prop_the_ruled_speed`; `test_vehicle_impacts.gd`: `test_car_scatters_props` | fight_10, fight_11 |
| ...and watches things roll downhill | `test_main_scene.gd`: `test_a_can_laid_across_the_hill_rolls_down_it`, `test_a_can_kicked_from_above_ends_lower_down_and_the_reset_key_stands_both_up_again`, `test_the_cans_on_the_hill_stand_still_until_touched` | roll_01 |
| Parked car: in, up and down the hill, handbrake, out | `test_vehicle_entry.gd`: `test_enters_a_parked_car_within_range`, `test_on_the_hill_accelerating_drives_off_without_rolling_back`, `test_exits_on_the_drivers_side_and_car_holds`; `test_raycast_car.gd`: `test_climbs_the_22_percent_hill`, `test_handbrake_makes_it_rotate_more` | drive_01 to drive_10 (down the hill: drive_05) |
| Rides a bike | `test_bike.gd`: `test_mount_pedal_and_reach_top_speed`, `test_steers`, `test_coasts_downhill_faster_than_pedalling_speed`, `test_dismount_leaves_the_player_standing_beside_it` | bike_01 to bike_04 |
| Hits a pedestrian with the car | `test_vehicle_impacts.gd`: `test_car_knocks_a_pedestrian_down_and_they_get_up` | impact_01 to impact_06 |
| Is knocked down by a car or bike crash, gets up | `test_vehicle_impacts.gd`: `test_car_knocks_the_player_down_and_he_gets_up`; `test_bike.gd`: `test_crash_throws_the_rider_who_gets_up` | bike_05 to bike_07. By a car: impact_5b_thrown to impact_5d_up_again (Task 12) |
| ...and by a hard fall (B3): limp, at rest, up again, camera on him | `test_hard_fall.gd`: `test_a_drop_past_the_line_floors_him_once_and_he_gets_up`, `test_a_drop_shorter_than_the_line_lands_on_his_feet`, `test_the_highest_jump_the_slider_allows_does_not_floor_him`, `test_running_down_the_steps_the_steepest_ramp_the_hill_and_off_a_kerb_does_not_floor_him`, `test_the_line_is_read_from_the_slider_as_he_lands`, `test_the_same_drop_floors_a_pedestrian_and_he_goes_back_to_his_route`; `test_main_scene.gd`: `test_stepping_off_the_steps_or_the_side_of_the_hill_he_goes_limp_and_gets_up`, `test_the_reset_key_in_mid_fall_leaves_him_standing_at_his_spawn` | None: no picture was made of it |
| Drunk slider, on foot only | `test_player_on_foot.gd`: `test_drunk_level_changes_the_path_on_foot`; `test_raycast_car.gd`: `test_drunk_level_does_not_change_the_car`; `test_bike.gd`: `test_drink_does_not_change_the_ride` | drunk_01 to drunk_04 |
| Tuning panel while playing | `test_ui.gd`: `test_slider_changes_take_effect_live`, `test_toggle_action_opens_and_closes`, `test_save_writes_to_the_save_path_and_reset_leaves_the_file_alone` | ui_1_panel_folded, ui_2_panel_bike_group (Task 14) |
| The long straight and the ramps | `test_test_area.gd`: `test_cross_street_and_straight_are_flat`, `test_each_ramp_has_its_grade`; the measurements above drive both | overview_04, overview_05 |

## Done when (spec B6)

| Line | Evidence now | State |
|---|---|---|
| The owner plays for ten minutes and says walking, fighting and driving feel good | Played on 2026-12-26 with keyboard and mouse. Walking: "Feels good". Fighting: "Feels good". Driving: "Feels good". No error lines; no slider change saved. How long they played was not written down | **Met** |
| Every B2 item works with keyboard... | The owner played it on keyboard and mouse. The tests in the table above cover each item; no item-by-item ticks came back from the owner | **Met** |
| ...and with gamepad | **Owner's word, later on 2026-12-26: "All good. Proceed"**, in reply to being asked to try both pads; read as the pads worked, with no item-by-item detail. Before that: "Keyboard only so far". Simulated presses in the tests. Every action has both bindings (`test_every_action_has_keyboard_or_mouse_and_gamepad`); `test_he_can_get_in_drive_and_get_out_with_the_keyboard_and_with_a_pad`, `test_keys_mouse_and_gamepad_start_every_attack`, `test_keys_and_pad_buttons_open_and_close_both`, `test_he_can_walk_run_jump_and_ride_the_bike_with_a_pad_alone` | **OPEN** |
| No pedestrian stays down, nothing can die | `test_never_stays_down_under_random_hits`, `test_hits_that_keep_coming_do_not_keep_him_down_past_the_cap`; no character has health. A hard fall is a knockdown like any other: `test_a_drop_past_the_line_floors_him_once_and_he_gets_up`. Nor does one stand still for good beside the hill or the ramps: `test_put_down_beside_the_hill_he_reaches_the_route_point_he_is_sent_to`, `test_a_pedestrian_put_down_at_the_steep_ramps_finds_his_way_back` | **Met**, by tests |
| Automated checks pass; a scripted run makes pictures with no errors | Full suite 587 of 587 (`bash tools/test.sh`, commit 9608e7e). All eight picture runs ended with 0 errors in Task 15; `perf`, `drive`, `bike`, `impact` and the new `roll` were run in Task 16, 0 errors. After the hard fall and the first three pedestrian cuts, `measure` was run again (same numbers); no picture run was. The fourth cut came later and cannot change its numbers: `measure` switches the pedestrians off | **Met** |
| 60 frames a second on the owner's machine, times logged | 95 % of frames within 10.2 ms with vsync off, 5 to 7 frames in 600 over 16.7 ms; logged in `artifacts/perf_perf.json` | **Met**, apart from those hitches. The screen must be set above 30 Hz to see it |
| The record in B5 is written | This document | **Met**. The animation decision is still the owner's, and open |
