# Jagoff Simulator — Design

Date: 2026-12-24
Status: approved by the owner on 2026-12-24 (Part A direction and Part B Stage 1)

This document has two parts. Part A is the direction for the whole game. Part B is the full
specification for Stage 1, the only stage that goes to an implementation plan now. Each later
stage gets its own design before it is built.

Decisions are marked **[Owner]** where the game's owner made them and **[Call]** where the
designer made a call the owner can overturn.

---

## Part A — Whole-game direction

### A1. Intent

An open-world, third-person game set in Pittsburgh in which the player is "the Jagoff": a
public nuisance who shoves, punches and kicks people, steals cars, bikes and other rides, and
generally irritates the city. It is slapstick played with a straight face. **[Owner]**

- It is the owner's first big game, and they live in Pittsburgh. They will judge authenticity
  immediately and are the authority on whether something feels like Pittsburgh.
- It is meant to be a professional-quality game, not a joke project. **[Owner]**
- It is freeware. It will not be sold. **[Owner]**

### A2. Goals, non-goals, anti-goals

**Goals**
- The whole city is represented, plus surrounding suburbs, and driving out to them feels like
  a real drive. **[Owner]**
- A local recognises where they are without a map.
- Moving, shoving and driving feel good on their own, before any missions exist.
- Each build stage ends with something playable.

**Non-goals**
- No guns. No killing. **[Owner]**
- Not a true-scale reproduction of Pittsburgh. **[Owner]**
- No multiplayer.
- No console or mobile release in scope; Windows first. **[Call]**

**Anti-goals** (the game fails if these happen, even if it works)
- It feels like a generic city with Pittsburgh signs on it.
- Jokes target the residents of a real neighborhood instead of jagoff behavior. **[Call]**
- It copies another game's interface, mission cards, fonts or "wanted" presentation.
- Real brands, team marks or real people appear in it.

### A3. Harm rules

These hold in every system and every stage.

- Nobody dies or is visibly injured. A person hit by a fist, a car or a zoo animal goes limp,
  falls over, gets up and yells.
- There are no child pedestrians. **[Call]**
- Drunkenness is an on-foot state only and never affects a vehicle. In the story the Jagoff
  has sobered up before he first drives. **[Call]**
- The player is never killed. The fail state is being fined and sent home.

### A4. Story

Still to be workshopped; this is the current shape.

**Opening** **[Owner, "still TBD"]**
The Jagoff watches the baseball team lose, as usual. He leaves the ballpark with the rest of
the irritated crowd, goes for a sandwich and a beer, drinks too much, gets in a fight, is
thrown out, and cannot find his car. The open world starts there.

The opening teaches the game in order: walking with the crowd teaches movement, the bar fight
teaches shoving and punching, the missing car opens the world. **[Call]**

**Long-term goals** **[Owner approved all three, stacked]**
1. **Find the car** — the story. Each lead sends him to a new neighborhood and the car keeps
   slipping away (towed, impounded, auctioned, resold). He treats a rusty sedan like a
   kidnapped child.
2. **Biggest jagoff in Pittsburgh** — the open-world layer. Each neighborhood has a reigning
   local jagoff to outdo, neighborhoods remember what the player did there, and reputation
   unlocks things.
3. **The real jagoff** — the finale. The trail leads to someone worse (a towing magnate or an
   out-of-town developer), and the city's biggest nuisance ends up its folk hero.

### A5. The map

**Form: condensed Pittsburgh.** **[Owner]** Real neighborhoods, rivers, bridges, hills and
landmarks in their correct relative positions, shrunk so that every block can hold content.
The layout is hand-authored. Real map and elevation data (OpenStreetMap, USGS) are reference
for shapes, street patterns and slopes; they are not imported as the map.

**Two levels of detail.** **[Call]** Any neighborhood can be promoted later.
- **Full:** its own look, landmarks, street life and activities.
- **Recognizable:** correct position, its main street, the right house style, one or two
  landmarks, pedestrians and traffic.

**Full neighborhoods (first set).** **[Owner]**
Downtown / Golden Triangle, Strip District, Lawrenceville, Oakland, Shadyside, Squirrel Hill,
Bloomfield, East Liberty, North Shore, Mexican War Streets, Deutschtown (East Allegheny),
Mount Washington, South Side Flats, Highland Park (including the zoo).

**Recognizable neighborhoods.** **[Owner: the whole city is represented]**
Every other city neighborhood, including the ones between the full set: the Hill District,
Uptown, Polish Hill, Garfield, Friendship, Troy Hill, Greenfield, Hazelwood, Beechview,
Station Square and the rest.

**Suburbs (first set).** **[Call — the owner asked for a recommendation and has not yet
confirmed it]** One per direction, so every parkway and tunnel leads somewhere.
- South: Dormont and Mt. Lebanon, via the Liberty Tunnel and West Liberty Avenue.
- West: Green Tree, Robinson and the airport, via the Fort Pitt Tunnel and the Parkway West.
- East: Monroeville, via the Parkway East and the Squirrel Hill Tunnel.
- Southeast: Homestead and West Mifflin, across the Monongahela from Squirrel Hill.
- North: McKnight Road.
- Northeast: Millvale, Sharpsburg and Aspinwall along Route 28.

Later candidates: Sewickley, Braddock, Fox Chapel, Cranberry, the South Park area. Roads that
reach the edge of the map end in stubs that can be extended.

**Links that must exist.** The Fort Pitt and Liberty tunnels, both inclines, the Three
Sisters, Smithfield, Birmingham, Hot Metal and Highland Park bridges, the Point and its
fountain, the Parkway East, Route 28, Bigelow Boulevard, Fifth and Forbes, Penn Avenue and
Butler Street, and Carson Street. Emerging from the Fort Pitt Tunnel to the skyline is a
required moment.

**Making it feel like a drive.** **[Call]** Suburbs are reached along stretches of parkway
or river road through wooded hills, long enough to feel like leaving town. Target drive
times are tuned after Stage 1: roughly a couple of minutes from Downtown to Highland Park and
several minutes to a suburb.

**Scale. [Owner, 2026-12-26]** The owner first chose about 3 minutes from Downtown to
Highland Park, then handed all drive times to the builder: "Pick the appropriate drive time.
I have no problem with Highland Park time being changed."

**Drive-time targets. [Call, delegated by the owner]** From Downtown on a clear road:
- Highland Park: about 3 minutes along main streets.
- Near suburbs, a bridge or tunnel away (Dormont, Mt. Lebanon, Green Tree, Homestead,
  Millvale, Sharpsburg, Aspinwall): 1 to 4 minutes.
- Far suburbs, a parkway drive (Monroeville, Robinson and the airport, McKnight Road, West
  Mifflin): 4 to 6 minutes, two to three of them on the parkway at 60 mph. The farthest
  point, the airport, is about 6 km from Downtown.
All of these are starting targets, to be corrected after the owner drives the gray map. The
Stage 2a design (section 5) says how they are measured and which gives way when they pull
against room or position.

**[Call]** What 3 minutes works out to: about 2.3 to 2.8 km of game road at 29 to 35 mph on a
clear road (Stage 1 record, drive-time table), so four to five 100 m blocks for each of the
six or so neighborhoods on the way. The time is the fixed part. The road length is
provisional until the gray map is driven, because the arithmetic leaves out corners, hills
and stops. This is not a uniform scale for the map: each place is sized by its drive time
and by what it has to hold.

**Constraints**
- Map scale is not chosen until Stage 1 has fixed movement and driving speeds.
- Before any 3D map work, the owner reviews and marks up a top-down 2D drawing of the
  condensed layout.
- The map is large. It must load in pieces as the player moves, and the plan for Stage 2
  must check Godot's guidance on very large worlds once the scale is known.
  - Checked on 2026-12-26 against the Godot 4.8 "Large world coordinates" page: on the
    standard build, the largest recommended distance from the map's origin for a third-person
    3D game is the 4096 to 8192 m band, and an open world whose on-foot area fits 8192 x
    8192 m centred on the origin needs nothing special. Past that the choices are a custom
    double-precision engine build or shifting the origin.
  - Consequence: the origin sits near the middle of the map and nothing is farther than
    about 6 km from it, so the standard build is kept. The city itself fits well inside the
    4 km box; the far suburbs are in the 4 to 8 km band, where steps are about half a
    millimetre. Whether that is visible on foot at the airport is to be checked in the gray
    map.

### A6. Mechanics to build toward

Candidates for later stage designs, not commitments.

- **Jagoff Meter** in place of a wanted level: nebby neighbors yell, then a yinzer mob forms,
  then police arrive and write citations.
- **Parking chair wars:** move a chair to take a spot and the owner retaliates.
- **Road rules as mechanics:** the Pittsburgh left as a risk-and-reward move, potholes that
  launch the car, endless cone detours, everyone braking at the tunnel mouth.
- **Hills:** runaway buggies and anything round rolling down steep streets and city steps.
- **Rides:** car, bike, shopping buggy, incline car, riverboat, ice resurfacer, light rail.
- **Zoo:** escaped animals chase the player.
- **Deadpan news:** a straight-faced anchor reports chair theft as a major crime.
- **Game day:** the city fills with fans in black and gold.

### A7. Names

**Rule.** **[Owner]** Parody names, close enough that everyone knows what is meant, witty,
leaning into the pun.

- **Stay real:** neighborhoods, streets, bridges, tunnels, rivers, hills and yinzer slang.
- **Get parody names:** sports teams and venues, restaurants, stores, beer, gas and
  convenience chains, universities, hospitals and insurers, museums, the zoo, the amusement
  park, the transit agency, media outlets, and any company name on a skyline building.
- **Never appear:** real logos, uniforms, mascots, slogans, or real people.
- Real landmark buildings may be depicted by their shape; their signage follows the rule
  above.
- All parody names live in one data file so any of them can be changed in one place.
- Real brand names are never put into prompts for generated art or audio.

**Candidates for the owner to workshop.** **[Call]**

| Real-world thing | Candidate |
|---|---|
| Baseball team | Pittsburgh Pyrites (fool's gold) |
| Ballpark | Pay-N-See Park |
| Sandwich shop with fries on it | Frymanti Bros. |
| Football team | The Stillers |
| The towel | The Dreadful Dishrag |
| Hockey team | Pittsburgh Puffins |
| Local beer | Arn City |
| Grocery chain | Gigantic Iggle |
| Amusement park | Kennywouldn't |
| Hospital system | UPayMC |
| University (Oakland, the tall one) | University of Picksburg **[Owner]** |
| University (the tech one) | Carnegie Melon — alternates under review |
| Bank tower on the skyline | Bony Melon **[Owner]** |
| Transit agency | Port Atrocity |
| Diner chain | Eat'n Dash |
| Convenience chain | Sheesh |
| TV news | KDOA-TV |
| Zoo | to be named |

### A8. Look

**Grounded stylized.** **[Owner]** Real materials (worn brick, cracked asphalt, rust), river
fog, lit windows and strong lighting, on slightly simplified shapes, with a muted palette and
black-and-gold accents. People are a little caricatured: big torsos, big hands, readable
silhouettes. It must not look cheap. The reference image is
`docs/concepts/look/b-grounded-stylized.jpg`; it is a concept painting, not an engine render,
and the game is expected to start a notch simpler and reach it through lighting and
consistency.

Rejected: flat low-poly (reads as cheap and fights the realistic handling) and photoreal
(realistic people and whole-city coverage are beyond free assets).

**Look test.** **[Call]** Before the first finished neighborhood, one street corner is built
in the engine in this look for the owner to approve.

### A9. Tools

All free. Versions are pinned in each stage's plan.

| Purpose | Tool | Notes |
|---|---|---|
| Engine | Godot 4 **[Owner chose Godot]** | Stage 1 uses 4.7.x: 4.8 became stable on 2026-12-10, but the test framework has no release stated for it yet. Move to 4.8 when the tools catch up. |
| Language | GDScript **[Call]** | Fastest loop in Godot; no separate build step. |
| Physics | Godot's built-in Jolt physics **[Call]** | The car is custom-built on top of it. Godot's own vehicle node is documented as not designed for realistic vehicle physics, and the owner chose weighty and realistic. |
| Model cleanup | Blender | Scripted from the command line; the owner need not learn it. |
| Base 3D art | Modular building, street and prop pieces made in Blender, with CC0 realistic materials (Poly Haven, ambientCG) | Flat-colored low-poly kits do not fit the chosen look; CC0 models are used only where they match it. |
| Character animation | Quaternius Universal Animation Library 1 and 2 (CC0) **[Call]** | Must be checked for shove, punch, kick, fall and get-up clips. |
| Animation fallback | Mixamo | Needs the owner's Adobe account; raw files may not be redistributed, so they stay out of any public repository. Terms to be read at the source before use. |
| Generated 2D, audio, voice | Leonardo (owner's account) | Signs, billboards, textures, menus, concept art, music, sound effects, voiced lines. |
| Generated 3D | Leonardo, sparingly | One-off landmark props and unique characters only, cleaned up in Blender. |
| Map reference | OpenStreetMap, USGS elevation | Reference only. |
| Version control | Git with large-file storage | |
| Terrain | undecided | Chosen in the Stage 2 design; the leading plugin's support for the newest Godot is unconfirmed. |

**Asset rules**
- Every asset is logged in a credits file with its source and licence.
- Generated content is disclosed wherever the game is distributed.
- Downloading any tool or asset pack needs the owner's yes at the time.

### A10. Performance target

The owner's machine (RTX 4090, 64 GB memory) is far above what players will have. Target:
60 frames per second at 1080p on a mid-range graphics card of the GTX 1660 / RTX 3050 class.
**[Call]**

### A11. How the work is checked

- **The builder (Claude) checks:** scripts through command-line test runs, scenes through
  scripted runs that save screenshots and logs, and frame times through logged measurements.
- **Only the owner can judge:** whether movement, fighting and driving feel good, and whether
  a place feels like Pittsburgh. Every stage ends with the owner playing it.

### A12. Build order **[Call — awaiting the owner's confirmation]**

1. **Feel test** — Part B of this document.
2. **Whole-map gray version** — a 2D layout the owner marks up, then the full condensed map
   in plain blocks with rivers, hills, bridges, tunnels, parkways and suburbs. The owner
   drives it and corrects it.
3. **One finished neighborhood** — starts with the look test (A8), then full art,
   pedestrians, traffic and the Jagoff Meter. Sets the quality bar.
4. **Roll-out** — one neighborhood at a time, plus police, reputation and missions.
5. **Polish and release** — voices, radio, news broadcasts, distribution.

Stage 2 is built in two halves, each with its own design: 2a, the map file and the flat
drawing (`docs/superpowers/specs/2026-12-26-stage2a-flat-map-design.md`), then 2b, the gray 3D
map. **[Call, 2026-12-26]**

A whole-city game at this quality is many months of work. Each stage is a project with its
own design and plan.

### A13. Approaches considered

**Engine**
- *Browser (Three.js with a physics library):* plays from a link and is the easiest for the
  builder to test, but offers a smaller world and no editor, and would need a rewrite to grow.
- *Godot 4 desktop:* built-in vehicles, ragdolls, pathfinding and animation sharing, a bigger
  world, and a visual editor; slower for the builder to test and needs more owner playtesting.
- *Unity or Unreal:* heavier, cannot be driven by the builder, and more than the game needs.
- **Chosen: Godot 4**, because the owner wants the whole city at professional quality and
  starting there avoids a rewrite.

**Map**
- *Condensed:* every block has content; needs hand-authoring and a local's eye.
- *Real streets at about one-third scale:* findable streets, but mostly filler blocks.
- *True scale:* mostly empty driving and years of content.
- **Chosen: condensed**, provided it feels like Pittsburgh and the suburbs feel like a drive.

**Order of work**
- *Build the whole city first:* tempting, but the map's size depends on movement and driving
  speeds, so it would be rebuilt.
- *Feel test, then gray map, then one finished neighborhood:* each step fixes what the next
  depends on.
- **Chosen: the second.**

### A14. Open items

- The opening and the story beats are still to be workshopped.
- The Jagoff's name, look and voice are undecided.
- Calls awaiting the owner's confirmation, most build-changing first: the two levels of detail, which put the in-between neighborhoods at the lighter
  level (A5); the build order, which puts the feel test before any city work (A12); the
  suburb list (A5); and the parody name candidates (A7).
- Three name candidates are respellings of the real names. Proposed replacements, not yet
  chosen by the owner: Pittsburgh Stealers (for The Stillers), Irony City (for Arn City) and
  Carnegie Felon (for Carnegie Melon). Names live in one data file and do not affect Stage 1.
- Where the game will be distributed is undecided.

---

## Part B — Stage 1: the feel test

### B1. Purpose

Settle how walking, fighting and driving feel, and record the numbers the map will be built
around. Nothing here is final art. It is a test area, not part of the real map.

**Feel target.** **[Owner]** Weighty and realistic. The car has real mass: it leans in
corners, takes distance to stop, can lose grip and spin, and reacts to hills and potholes
through its suspension. The character has momentum: he takes a moment to get up to speed, to
stop and to turn while running, and his hits land with weight. It is grounded, not a
simulator: automatic transmission, no damage model that disables the car, and no fuel.
Collisions and falls stay exaggerated enough to be funny.

### B2. What the owner will see and do

A gray test street on a steep hill, crossed by a flat street, with plain block houses, a set
of city steps, parked cars and a few loose props. The owner:

- walks, runs and jumps as the Jagoff with the camera behind him;
- shoves, punches and kicks pedestrians, who go limp, fall, get up, and either yell, back
  away or shove back;
- knocks over cones, trash cans and parking chairs, and watches things roll downhill;
- gets into a parked car, drives it up and down the hill, uses the handbrake, and gets out;
- rides a bike;
- hits a pedestrian with the car and sees them tumble, get up and yell;
- gets knocked down himself by a car or a bike crash, goes limp, and gets back up;
- turns a "drunk" slider up and down to feel the wobble on foot;
- opens a tuning panel and changes speeds and forces while playing;
- drives a long flat straight and a row of ramps at different slopes beside the street.

### B3. Requirements

**Player on foot**
- Third-person camera that orbits with the mouse or right stick and does not clip through
  walls.
- Walk, run, jump, and handling of slopes, curbs and stairs.
- Three attacks: shove, punch, kick. Each has a wind-up, a hit moment and a recovery, and
  pushes the target with a different force and direction.
- A drunkenness value from 0 to 1 that adds sway and stumble to movement on foot only. It has
  no effect in or on a vehicle, and Stage 1 has no rule blocking vehicle entry; the "sober
  before driving" rule in A3 is enforced by the story in a later stage. **[Call]**
- The Jagoff can be knocked down. A pedestrian's shove-back makes him stagger. Being hit by a
  vehicle, crashing the bike or a hard fall makes him go limp, come to rest and get up, using
  the same system as pedestrians, with controls locked and the camera following until he
  stands. He cannot be hurt or killed. **[Call]**

**Pedestrians**
- About six pedestrians walking simple routes along the sidewalks.
- When hit hard enough they go limp under physics, come to rest, then stand up.
- After standing they react: yell (placeholder text above the head), back away, or shove
  back. They never stay down and have no health that can reach zero.

**Vehicles**
- One car: enter and exit, accelerate, brake, steer, reverse, handbrake. There are no gears
  or park state for the player to manage. A car the player gets out of holds where it is,
  including on the hill. Runaway cars are a later-stage gag, not part of Stage 1. **[Call]**
  The car reacts to potholes and curbs.
- One bike: mount, dismount, pedal, steer, coast downhill.
- A parked car can be taken. There is no owner reaction yet.
- A vehicle that hits a pedestrian triggers the same limp-fall-get-up response.
- A chase camera for vehicles.

**The test area** **[Call]**
- The street: a slope in the range of Pittsburgh's steep streets, a flat cross street,
  sidewalks and curbs, one flight of city steps, a few potholes, and loose props (cones,
  trash cans, parking chairs) that react to being hit. This is what the owner judges feel on.
- A long flat straight beside it, for top speed and for trying a few lane widths.
- A row of ramps at stepped slopes, for finding the steepest grade the car and the character
  handle well.
- The builder uses the straight and the ramps to derive the numbers in B5; the owner is not
  asked to judge them one by one.

**Controls**
- Keyboard and mouse, and a gamepad, both working.

**Tuning**
- Every speed, force, camera distance and timing lives in one settings file.
- An on-screen panel changes those values while the game runs and can save them. The panel
  and the drunk slider are operated with the mouse and keyboard; a gamepad button opens and
  closes the panel. **[Call]**

**Placeholder art and sound**
- Plain blocks for the street and buildings.
- One CC0 character model with CC0 animations for the player and pedestrians.
- One CC0 car and one CC0 bike.
- Minimal placeholder sounds or none. No generated assets are needed in this stage.

### B4. Out of scope for Stage 1

The Jagoff Meter, police, traffic, pedestrian crowds, missions, story, the real map, parody
names in the world, saving the game, menus beyond a pause screen, music and voice.

### B5. What Stage 1 hands to Stage 2

A short written record of the settled numbers: walking and running speed, car top speed and
acceleration, lane and street width, the steepest slope the car and the character handle
well, and camera distances. Sidewalk width and block length are not judged by feel in this
stage; the builder derives recommended values from the settled speeds (for example, how many
seconds a block should take on foot and by car) and records them as proposals for Stage 2.

### B6. Done when

- The owner plays for ten minutes and says walking, fighting and driving feel good.
- Every gameplay item in B2 works with both keyboard and gamepad. The tuning panel and the
  drunk slider need only mouse and keyboard.
- No pedestrian stays down, and nothing in the scene can die.
- Automated checks pass and a scripted run produces screenshots with no errors in the log.
- The game holds 60 frames per second on the owner's machine, with frame times logged so the
  mid-range target in A10 can be estimated.
- The record in B5 is written.

### B7. Left to the builder

Project and folder layout, the test framework, how limp-body physics and stand-up are
implemented, how vehicles are modelled, which specific CC0 models are used, how the tuning
panel is built, and the exact pinned versions. If the CC0 animation library lacks a needed
clip, the builder says so and proposes the fallback before using it.

### B8. Setup that needs the owner

- Approving the download and installation of Godot, and of Blender if a model needs cleanup.
- Approving each CC0 asset pack download.
