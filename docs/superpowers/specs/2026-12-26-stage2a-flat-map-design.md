# Jagoff Simulator — Stage 2a design: the map on paper

Date: 2026-12-26
Status: approved by the owner on 2026-12-26; built, and the map approved by the owner on 2026-12-31 (round 5)
Parent: `docs/superpowers/specs/2026-12-24-jagoff-simulator-design.md` (Part A is the direction
for the whole game and still binds this stage)
Stage 1 record: `docs/stage1-metrics.md`

Decisions are marked **[Owner]** where the game's owner made them and **[Call]** where the
designer made a call the owner can overturn.

---

## 1. Intent

Stage 2 is the whole condensed map in gray: rivers, hills, bridges, tunnels, parkways,
neighborhoods and suburbs, with no art. Its purpose is to get the geography right while it is
cheap to change, with the owner, who lives in Pittsburgh, as the judge.

**Stage 2 is built in two halves. [Call]**

- **2a, this document:** one map file, the flat top-down drawing made from it, and rounds of
  the owner marking the drawing up until it reads as Pittsburgh. No 3D.
- **2b, its own design later:** the gray 3D map built from the same file, loaded in pieces as
  the player moves, and the owner driving it.

Why split: the parent design already requires the owner to mark up a flat drawing before any
3D map work (A5), and the details of 2b (how far the map reaches, how it loads) depend on
what the drawing ends up being. 2b is designed when 2a is approved.

## 2. What the owner will see and do

1. Open a page in a browser showing the whole map from above: rivers, shaded hills, roads,
   bridges, tunnels, neighborhood outlines and names, suburbs, and a lettered grid.
2. Pan and zoom, and switch layers on and off.
3. Click two places and read the drive time between them.
4. Click anywhere to drop a numbered note ("Bloomfield is too far north"), then press one
   button that copies all the notes as text to paste back to the builder. Saying it in plain
   words in the chat works just as well.
5. Get a corrected drawing back, with a list of what changed.
6. Repeat until the drawing is right enough to build in 3D.

The builder brings, with each round, a short list of the things only a local can judge.

## 3. Goals, non-goals, anti-goals

**Goals**
- A local looks at the drawing and recognises Pittsburgh: the right places, in the right
  positions relative to each other, with the right hills and river crossings between them.
- Every neighborhood and suburb in the parent design is on the map, and every required link
  (A5) exists and connects.
- The drive-time targets are met on the drawn roads.
- The file holds everything 2b needs to build the 3D map without the owner being asked the
  same questions again.

**Non-goals**
- No 3D map, no art, no pedestrians, no traffic, no missions, no interiors.
- Not every real street. Main roads are real and named; local streets are a pattern.
- Parody names are not finalised here; the three open ones stay open.

**Anti-goals**
- A generic grid city with Pittsburgh labels on it.
- A map that is correct by coordinates but wrong by feel: rivers like creeks, hills like
  bumps, a tunnel that comes out in the wrong place.
- Real street data imported and shrunk. The parent design rules it out: it gives filler.
- A drawing the owner cannot read without help.

## 4. Approaches

How the gray map gets made. The owner chose on 2026-12-26.

- **One map file that makes both the drawing and the 3D map. Chosen. [Owner]** A single
  description of the city; a program draws the flat map from it and, in 2b, builds the 3D map
  from the same file. A correction is made once and both follow. It fits how Stage 1 was
  built (the test area is made entirely by script) and lets automated checks confirm the
  links, the slopes and the drive times. It costs more work up front.
- **Build by hand in Godot's editor with a terrain add-on.** More direct for one-off places,
  but the builder cannot work the editor by hand, so the owner would do much of the
  correcting; the drawing and the 3D map would be separate things that drift apart; and the
  add-on is another download whose support for our Godot version is unconfirmed.
- **Import real street and elevation data and shrink it.** Ruled out by the parent design.

A few set pieces still get individual attention in 2b, such as coming out of the Fort Pitt
Tunnel to the skyline.

## 5. How Pittsburgh is condensed

Places are not put down from memory. **[Call]** Every anchor point (a neighborhood's centre,
each end of a bridge, a tunnel mouth, a hilltop, a landmark) starts from its real coordinates
and real height, taken from the reference data in section 9, and goes through the rules below.
The file keeps the real figures beside the game figures, so the rules can be re-run.

### 5.1 Across the ground

- **Origin.** The Point. East is +x, south is +z, up is +y, in metres.
- **Rule.** Each anchor keeps its real compass bearing from the Point. Its distance from the
  Point is set in three bands, joined so that nothing overlaps or swaps order:
  - **The centre** (Downtown, the North Shore, the lower North Side, the Strip, Station
    Square and the South Side Flats) is shrunk the least. Its factor is chosen so that
    Downtown is at least five blocks from the Point to its inland edge and each full
    neighborhood there has its four-block main street. A centre drawn somewhat large for
    the map is accepted; the alternative is a Downtown three blocks long.
  - **The rest of the city** is shrunk by one factor, chosen so that the drive from Downtown
    to Highland Park takes its target time (5.3).
  - **Suburbs** are not placed by a factor. Each sits on its real bearing, at the distance
    its drive-time target needs. A near suburb sits just past the city's edge.
- **Then by hand.** Any anchor may be moved after the rule has placed it, so that each
  neighborhood has room for what it must hold. Every such move is recorded in the file with
  its reason.
- **When the rules pull against each other, this is the order.** First, places are in the
  right positions relative to each other. Second, each place has room for what it must
  hold. Third, drive times. So if room and the 3 minutes to Highland Park cannot both be
  had, room wins and the target moves, to no more than 4 minutes; the owner has said that
  time may change. The builder reports any target that moved.
- **Limits on moving things** (checked, section 8): an anchor's bearing from the Point stays
  within 15 degrees of the real one; places that touch in reality touch on the map; the
  order of places along each river bank is kept.
- **What is not shrunk.** Lanes, sidewalks, blocks, cars and people are full size (Stage 1
  record: 3.0 m lanes, 1.8 m sidewalks, 100 m blocks). Condensing means fewer blocks, not
  smaller ones.
- **Rivers get a floor. [Call]** Shrunk by the city factor the three rivers would be roughly 70
  to 120 m wide (an estimate, to be replaced by the reference figures) and read as creeks. No river is drawn narrower than 150 m inside the city. The
  owner judges this on the drawing.
- **Reach.** Nothing is farther than 7 km from the origin. Godot's guidance for a
  third-person game on the standard engine build is to stay within 8192 m of the origin
  (checked on 2026-12-26 against the "Large world coordinates" page for 4.7 and for 4.8;
  both give the same figures). Past that would need a custom engine build.

### 5.2 Up and down

Shrinking the ground about three times while keeping full heights would roughly triple every
slope. Shrinking heights to match would flatten the hills. Neither will do, so heights and
streets follow separate rules. **[Call]**

- **Heights.** River level is 0. A place's height above the river is half its real height
  above the river. Mount Washington, for example, stays a wall above the Mon, about half as
  tall as the real one over about a third of the ground.
- **Streets have slope caps by kind**, checked on every stretch of every road:

  | Kind of road | Steepest allowed |
  |---|---|
  | Parkway and its ramps | 8 % |
  | Boulevard | 10 % |
  | Main street | 15 % |
  | Local street | 25 % |
  | Named steep street, each one listed in the file | 35 % |

- **The rest of the height goes where it really goes:** bluffs and hillsides too steep to
  walk, retaining walls, city steps and the two inclines. These may be as steep as they need
  to be.
- **When a street cannot make its height under its cap,** it is lengthened or re-routed, or
  the hilltop is lowered; the choice is recorded.
- 35 % is the Stage 1 proposal and has not been judged by feel (the test hill is 22 %). The
  owner drives one in 2b.

### 5.3 Drive times

Targets, from Downtown, set by the builder at the owner's request (parent design, A5):

| Destination | Target |
|---|---|
| Highland Park, along main streets only | about 3 minutes; sets the city's scale |
| Near suburbs: Dormont, Mt. Lebanon, Green Tree, Homestead, Millvale, Sharpsburg, Aspinwall | 1 to 4 minutes, by the quickest route |
| Far suburbs: Monroeville, Robinson and the airport, McKnight Road, West Mifflin | 4 to 6 minutes, by the quickest route |

- **The targets mean cruising, not racing. [Call]** A drive time is the length of a route
  along the drawn roads, taken at a fixed speed for each kind of road. Corners, stops and
  traffic are not counted.

  | Kind of road | Speed | Examples |
  |---|---|---|
  | Parkway and its ramps | 60 mph (26.8 m/s) | Parkway East and West, Route 28, the interstates |
  | Boulevard | 40 mph (17.9 m/s) | Bigelow Boulevard, McKnight Road, Boulevard of the Allies, Saw Mill Run Boulevard |
  | Main street | 30 mph (13 m/s) | Penn Avenue, Butler Street, Fifth and Forbes, Carson Street |
  | Local street, named steep street | 25 mph (11.2 m/s) | |

  The builder puts each drawn road in a kind by what it is really like to drive; the owner
  corrects any on the drawing.
- **The Highland Park drive that sets the scale** runs from the middle of Downtown to the
  park's entrance along main streets only (Penn Avenue and Butler Street), with no parkway
  and no boulevard. A quicker way round, by Route 28 and the Highland Park Bridge for
  instance, is expected and is shown on the drawing; it does not set the scale.
- **Near suburbs have no least time.** Millvale and Green Tree are really just across a
  bridge or through a tunnel, and may be a minute away.
- The car's top speed is 130 mph, so on empty gray roads a parkway leg driven flat out takes
  well under half its target. The drawing therefore shows two figures for a route: the
  cruising time, and the least possible time (its length at top speed), labelled as such.
- A target given as "about" is met when the cruising time is within 20 % of it; a range is
  met anywhere inside it.
- All targets are starting points, to be corrected after the owner drives the gray map.

## 6. The map file

One description of the city, kept as text in `game/data/map/`, under version control. It may
be several files by kind if one grows unwieldy; to the owner it is "the map file".

**It holds**
- **Anchors:** name, kind, real coordinates and height, their source, game position and
  height, and any hand move with its reason.
- **Rivers:** each bank as a line, with the river level.
- **Heights:** enough hilltops, ridges, valleys and bluff lines to give the height of any
  point on the map.
- **Roads:** name, kind (parkway, ramp, boulevard, main street, local street, named steep
  street), the
  line it follows, lanes each way, and which stretches are bridges or tunnels.
- **Other ways to move:** both inclines and the notable city steps.
- **Neighborhoods and suburbs:** outline, name, level of detail (full, recognizable, suburb)
  and the street pattern used to fill it.
  - **Which neighborhoods. [Call]** Every official City of Pittsburgh neighborhood appears on
    the map by name, in its right place; the owner asked for the whole city. The fourteen
    full neighborhoods and the ones the parent design names as recognizable each get their
    own outline. The remaining small ones may share an outline and a street pattern with
    their neighbors, as a group that shows every name, and each group has a main street and
    at least one landmark. The round 1 list tells the owner which were grouped, and any
    group can be split on request.
- **Landmarks:** a footprint, a rough height and a label, as plain stand-ins. Labels for
  anything that takes a parody name come from the names file, not from the map file.
- **The required links** of the parent design (A5), as a list the checks read.

**Made by hand, line by line:** rivers, heights, parkways and ramps, main streets, bridges,
tunnels, inclines, notable steps, outlines and landmarks.

**Made by a rule:** local streets. Each neighborhood states its pattern (which way its grid
runs, block length and depth, how regular it is) and the program fills the outline, working
around hills, rivers and the hand-drawn roads. A full city of 100 m blocks is likely over a
thousand of them, far too many to draw one at a time. Single local streets a local would miss
may be pinned by hand. Every neighborhood is filled; "full" ones get more hand-pinned streets.

**Names.** Streets, bridges, tunnels, rivers, hills and neighborhoods keep their real names
(parent design, A7). Stage 2a creates the names file the parent design calls for, holding the
parody names approved or proposed so far.

## 7. The flat drawing

- One self-contained page that opens in a browser by double-clicking, with nothing loaded
  from the internet.
- **Shows:** rivers; height as shading and contour lines; roads coloured by kind, with
  bridges and tunnels marked; neighborhood and suburb outlines with names; landmarks;
  inclines and steps; a lettered grid of 500 m squares; a scale bar; the date and round.
- **Does:** pan and zoom; layers on and off; click two places for the route and its two
  drive times; click to drop a numbered note; one button to copy all notes as text.
- Each round's drawing is kept, so rounds can be compared.
- The drawing is generated from the file and never edited by hand.

## 8. Checks the builder runs

Automated, run from the command line, on every change to the file.

- Every neighborhood and suburb named in the parent design (A5) is present, at its level,
  and every official city neighborhood is present by name, alone or in a group.
- Every required link (A5) exists and joins the roads on both sides.
- Every neighborhood and suburb can be reached by road from Downtown.
- Every stretch of every road is within its slope cap (5.2).
- Every drive-time target is met (5.3), or it moved under the order in 5.1 and is reported.
- Nothing is farther than 7 km from the origin.
- No river is narrower than its floor inside the city.
- Each anchor's bearing from the Point is within 15 degrees of real; places that touch in
  reality touch; the order along each river bank is kept (5.1).
- Each full neighborhood's main street is at least four blocks long, and Downtown is at
  least five blocks from the Point to its inland edge.
- No two roads cross without a junction, unless one is marked as a bridge or tunnel there.
- No road, block or landmark sits in a river, unless it is a bridge.
- The file is well formed: no missing or misspelled field, with a message naming the entry.

A check that cannot be met is not loosened quietly: the reason goes in the round's change
list for the owner.

## 9. Reference data

Reference only: used to place and size things, never shipped with the game.

| Purpose | Source | Terms |
|---|---|---|
| Heights | US Geological Survey elevation data, from the copy in Amazon's open "Terrain Tiles" set | Public domain; the Survey asks for credit. Read at the source on 2026-12-26 |
| Roads, rivers, suburb outlines | US Census Bureau TIGER/Line map files | Not under copyright; the Bureau asks to be cited. Read at the source on 2026-12-26 |
| Neighborhood outlines | City of Pittsburgh, through the Western Pennsylvania Regional Data Center | Creative Commons Attribution: credit is required, and it ships with the game because the outlines do. Read at the source on 2026-12-26 |
| Positions of bridges, tunnels and inclines | Wikidata | Public domain (Creative Commons Zero). Read at the source on 2026-12-26 |
| Cross-checking by eye | OpenStreetMap | Viewing is free. None of its data is copied into the map |

- Public-domain sources are preferred. **[Call]**
- **Every download needs the owner's yes at the time,** with the file's name, source and
  size (parent design, A9).
- Downloads are kept out of version control and out of the game.
- Every source used is logged in the credits file with its terms.

## 10. Rounds, and done

- **Round 1, the skeleton:** rivers, heights, bridges, tunnels, inclines, parkways, main
  streets, neighborhood and suburb outlines. The owner is asked: are places in the right
  spots relative to each other; are the rivers wide enough; are the hills in the right
  places and tall enough; do the suburb drives seem right; what is missing.
- **Round 2, the streets:** local street patterns, landmarks, notable steps. The owner is
  asked: does each neighborhood's street pattern look like it; which streets or landmarks
  would a local miss.
- Further rounds as needed. Every round's corrections and what was changed are written in a
  mark-up log in `docs/`.

**Stage 2a is done when**
- the owner says the drawing is right enough to build in 3D;
- every check in section 8 passes, or its exception is listed and accepted by the owner;
- the record for 2b (section 11) is written.

## 11. What 2a hands to 2b

- The approved map file and its last drawing.
- Measured from the file: how far the map reaches, road length by kind, number of blocks,
  the steepest stretch of each kind of road, every drive time.
- The mark-up log.

**Questions the 2b design must settle** (noted now so they are not lost; not decided here)
- How the ground is built from the file's heights. Direction **[Call]**: generated by the
  game's own code, with no terrain add-on and no download.
- Whether that ground works with the Stage 1 car and the physics engine; to be checked
  against the documentation for our Godot version.
- How far ahead the map loads, sized from the car's top speed of 58 m/s.
- Distant stand-ins for Downtown, so the skyline is there when the car leaves the Fort Pitt
  Tunnel.
- Rivers and the edge of the map: the player and any vehicle are put back on the nearest
  road and never harmed (parent design, A3).
- A trip timer on screen, and a way to jump to any neighborhood, so the owner can review a
  map this size.
- Building heights against the halved hills, so the towers do not dwarf Mount Washington
  more than they really do.
- Whether to move to Godot 4.8. Stage 2a stays on 4.7.2. **[Call]**

**Stage 1's list for Stage 2** (`docs/stage1-metrics.md`, "For Stage 2"), sorted

| Item | When |
|---|---|
| Read the design's requirement lists line by line against the plan before accepting it | 2a, and every plan after |
| Characters look for the test area by name; `main.gd` owns that one area's limits and reset; the area can only be built inside the running scene and never puts the map settings back | 2b, before the map is built |
| Splitting the long files and sharing what the bike copied from the car | 2b, for the files 2b touches |
| Menus a gamepad can operate | 2b, for any new menu |
| The walkable map must never join two places a person cannot climb between; every pedestrian needs a way out of standing still; all other items under "People walking" | Stage 3, with pedestrians |
| All items under "Cars, once there is traffic" | Stage 3, with traffic |
| Everything else on the list | Not scheduled |

## 11a. Calls made while planning, after approval (2026-12-26)

Each is the designer's call and was told to the owner with the plan.

- **Hand-drawn lines are stored in real-world coordinates. [Call]** Roads, river banks and
  outlines are kept as points on the real map and pushed through the condensing rule by the
  program, exactly as anchors are. A target or a factor can then change without anything
  being redrawn. A hand move of an anchor carries the lines near it along.
- **Hills start from real elevation data. [Call]** Section 6 says heights are made by hand.
  Instead the starting shape of the ground is the real elevation, pushed through the same
  condensing and halved (5.2), and hand corrections are laid over it (a hilltop lowered, a
  road given its own cut or fill). A local will know a wrong hill at once, and hand-drawn
  hilltops would be wrong more often. The parent design's rule still holds for streets: no
  street network is imported.
- **Main roads start from the real road lines. [Call]** Section 6 says main roads are made by
  hand, line by line, and section 3 lists "real street data imported and shrunk" as something
  to avoid. The parkways, boulevards and main streets, a few dozen named roads chosen one by
  one, are each traced from the Census Bureau's line for that road, pushed through the
  condensing, and then corrected by hand. A divided highway is one line; ramps are left for
  later. Tracing them is more accurate than drawing them from memory, and it is not the
  thing section 3 warns against: no street network is imported, and local streets are still
  a pattern, not real streets.
- **A suburb is placed by its direction's factor, not by a hand move. [Call]** Outside the
  city, how much the map is shrunk depends on the direction, so that each suburb lands at
  the distance its drive time needs (5.1). A hand move is for small corrections and may not
  be longer than 300 m.
- **Bridges named for a modern person or a team go by their street or older name. [Call]**
  The parent design keeps bridge names real and also keeps real people and teams out. So:
  the Sixth, Seventh and Ninth Street Bridges, and the Homestead High Level Bridge. The
  owner judges this in round 1.
- **Drive times are between named places. [Call]** A click on the drawing picks the nearest
  named place, and the page shows the time the map program worked out for that pair. The
  page does not work out routes itself, so there is one routing rule, not two.
- **The 15-degree bearing limit applies to anchors more than 1.5 km (real) from the Point.
  [Call]** Closer in, a few metres of movement swings the bearing by many degrees.
- **Round 1 and round 2 are planned separately. [Call]** The first plan covers the tools and
  the round 1 drawing and ends when the owner has it. Round 2 is planned from the mark-up.

### Calls made while building (2026-12-26)

- **The rivers are one body of water. [Call]** The Census files the three rivers as label
  strips that lie side by side for over a kilometre below the Point, cuts each dam's pool
  out as its own shape, and draws islands as separate shapes on top of the water. So banks
  come from all the water taken together, with the shared edges between shapes dropped and
  the islands taken out. The three river names are labels on that one body, placed by the
  map file.
- **"At least 150 m wide" is measured outer bank to outer bank. [Call]** Islands are ignored
  for the floor, so the back channel behind an island may be narrower than 150 m. The owner
  judges this on the drawing.
- **I-79 and the Turnpike are not in round 1. [Call]** The parent design names neither, and
  every listed suburb is reached by the Parkways, Route 28, the tunnels or McKnight Road.
  Either is one line in the road list if the owner wants it.
- **A road in the reference is one of its two carriageways, whole. [Call]** Ramps have no
  names in the Census file, so roads that meet by a ramp do not touch in the reference; the
  map file declares each such join.
- **Roads are graded into the hills, as real ones are. [Call]** On the condensed ground, with
  heights halved and streets shrunk to about a fifth, 510 of 2,277 measured 25 m stretches of
  the real main roads are steeper than their caps (bridges, tunnels and the shore left out).
  So a road's height does not follow the ground exactly: it cuts into a rise and fills a dip,
  by the least it can, to stay within its cap. The caps of 5.2 are unchanged. A road that
  would need more than 10 m of cut or fill (parkways and ramps) or 6 m (every other kind)
  fails the slope check, with the place named, and is then re-routed, given its own height,
  put on a bridge or in a tunnel, or listed as an exception. Shaping the ground beside a
  graded road belongs to 2b.

### Calls made for round 2 (2026-12-28)

From the owner's eight notes on the round 1 drawing (`docs/stage2a-markup.md`). Told to the owner with the plan.

- **Section 10's round 2 is drawn in two rounds. [Call]** Round 2 puts in the owner's notes and the known gaps. Round 3
  fills in the side streets, city steps and a landmark for every neighborhood. The owner sees the notes answered sooner,
  and the side streets are filled in around main roads the owner has already seen.
- **Bike trails are a kind of way of their own. [Call]** The owner named two. They are for bikes and people on foot.
  Cars cannot use them, and they never count in a drive time. Their slope cap is 10 %.
- **Trails follow the river bank. [Call]** The Census file has the Great Allegheny Passage only from McKeesport on. The
  rest is laid along the real bank, where the owner says it runs, and corrected by the owner's eye. The Passage crosses
  the Monongahela at the Hot Metal Bridge, and a second time on the Riverton Bridge (the McKeesport Connecting Railroad
  Bridge). It changes shore of the Youghiogheny at the place of the Fifteenth Avenue Bridge. The last two places are rows
  of the reference table. The Youghiogheny is not in the table and is not drawn: the trail follows its shore from the
  Census water file. Along the Mon Wharf and on toward the Birmingham Bridge the trail's line lies within 4 m of the
  Parkway East's centre line for 314 m, which is on the parkway's lanes, and within 8 m for 863 m, in metres of the game.
  Where the two are nearest, the bank is for the most part 11 to 18 m (real) from the parkway's line. The trail is given
  room there in 2b.
- **The Passage runs to the edge of the map, not to Cumberland. [Call]**
- **Parks, cemeteries, the zoo and the reservoir are grounds: an outline with a name. [Call]** The reservoir is water on
  a hill, and has nothing to do with the rivers' level.
- **The cemetery gets a few of its real lanes. [Call]** A way through from gate to gate and two loops, out of 122 lanes.
  This is a choice of lanes, as the main roads were, and not an imported street network.
- **The zoo and the children's museum take parody names,** as the parent design's A7 asks. Candidates, first choice
  first. Zoo: The Yinzoo; Picksburg Zoo N'at. Museum: Kids N'at Museum; The Li'l Jagoffs' Museum.

### Calls made for round 3 (2026-12-29)

From the owner's six notes and message on the round 2 drawing (`docs/stage2a-markup.md`). Told to the owner with the plan.

- **Section 10's streets round is split once more. [Call]** Round 3 is the owner's notes, the side streets, and city
  steps and park paths. Round 4 is a landmark for every neighborhood, room between roads that pass over each other, sharp
  parkway curves, the main roads that stop short, and the record for 2b.
- **Note 4 is read as Frick Park. [Call]** Its words say Schenley Park, but it was dropped at Frick Park, and note 3
  already covers Schenley.
- **"Stop the GAP trail where you have it" is read as: it ends where it is drawn to end. [Call]** It is made no longer and
  no shorter, and the Youghiogheny is not drawn. Its name is the owner's: the GASP Trail, Great Allegheny Scenic Passage.
- **Lake Drive's link to North Negley Avenue and the west end of Bunkerhill Street are drawn by hand. [Call]** No Census
  street joins the ends that either has to join: Hill St runs near the link but does not meet Lake Drive, and goes on
  through the zoo's outline. So are the places of the two stadiums and Frick Park's paths, which follow the owner's notes.
- **Trails join streets at trailheads and access paths. [Call]** On the flat map only there; in 2b a player can get on or
  off a trail anywhere the ground allows, on foot or by bike.
- **Each neighborhood's street direction is measured, not stated by hand. [Call]** It is the direction most of its real
  street length runs in, from the Census file. A direction or block size in the map file wins over it. Where the ground is steep the streets turn to follow the hillside.
- **Only pinned side streets have names. [Call]** The rest of the pattern stands for streets that did not fit, so a name
  on one would be wrong to a local.
- **Side streets do not count in drive times. [Call]** The listed times stay those of the roads the owner has approved. A
  player can use the side streets, and may find a quicker way by them.
- **Suburbs get side streets only near their main roads. [Call]** Within 250 m. Beyond that a suburb is wooded hills.
- **Pinned streets are chosen from the longest real ones the map does not have, about a block apart in the game. [Call]** 44th,
  45th and 46th Street would lie 22 m apart, so not all of a run can be drawn. The owner named none; any can be swapped.
- **Stadiums take about half their real footprint, and parody names. [Call]** The football stadium's name is the
  owner's: Accursed Stadium. The ballpark's stays Pay-N-See Park, a candidate.

### Calls made for round 4 (2026-12-30)

From the owner's three notes and message on the round 3 drawing (`docs/stage2a-markup.md`). Told to the owner with the plan.

- **Route 28 goes on to Tarentum. [Owner, 2026-12-30]** It adds nearly 2 min 50 s of highway each way for
  almost no more map. It is a listed exception to the limit of 7,000 m from the Point. No suburb is added there: it is a drive
  through wooded hills, with two exits to turn round at.
- **Jackson Street may lie closer to Stanton Avenue than the rule for side streets allows. [Call]** The owner asked for it.
- **Heberton keeps the climb the condensed ground gives it. [Call]** Its steepest part is about 11 % in reality and comes out
  near 16 % in the game. It is not made steeper by hand.
- **The Panther Hollow Bridge is a road of the map file. [Call]** So its deck is level and is checked like any bridge.
- **"Use your judgment" on city steps is read as: more of them, where they save a long way round. [Call]** 40 or more.
- **Every neighborhood has a landmark, a park or a station. [Call]** Private buildings and churches are labelled by what
  they look like; institutions and businesses have parody names. **[Owner, 2026-12-30: list and names approved]**
- **A parkway bend is 80 m or wider. [Call]** The Stage 1 car can hold that at the parkway's speed, with a little to spare.
- **Highland Park is laid out as it is. [Owner, 2026-12-30]** Tennis courts, Lake Carnegie, the pool, the dog park and the rest
  stand in their real order and on their real side of the road; three tennis courts stand for nine. **[Call]**
- **The side streets are written to a file before stage 2b. [Call]** So that later edits do not shuffle them.

## 12. Left to the builder

- The file's format and layout, and whether it is one file or several.
- How heights between the hand-drawn points are worked out.
- How the local-street rule works, provided section 6's description holds.
- The page's look, provided section 7's list holds.
- How routes are found for drive times.
- The tools and test layout. Direction **[Call]**: written in GDScript and run by Godot from
  the command line, with tests in the existing test framework, so that in 2b the game reads
  the file through the same code the drawing used.

## 13. Open with the owner

None of these holds up Stage 2a.

- The suburb list and the build order are still the designer's calls: the owner has seen
  both and has not objected, but has not confirmed either in words.
- Three parody names are unpicked, and the zoo has no name.
- The river floor of 150 m, the halved heights, the enlarged centre, the grouping of small
  neighborhoods and the slope caps are calls the owner judges on the drawing and, for
  slopes, in 2b.
