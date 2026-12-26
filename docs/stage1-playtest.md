# Playtest: does it feel right?

About ten minutes. Nothing here is final art: it is a gray test street for judging how walking,
fighting, driving and riding feel. You cannot break anything, and **R** puts everything back.

**Stuck, wedged or upside down? Press R (D-pad down).**

## 1. Before you play: check the screen's refresh rate

The game saw your screen running at **30 Hz**. At that setting it shows only 30 pictures a second,
and everything feels slower and stickier than it is.

1. Windows Settings > System > Display > Advanced display.
2. Under "Choose a refresh rate", pick **60 Hz or 120 Hz** if your screen offers it. The game
   works out all movement 120 times a second, and those two rates fit that evenly. Other rates,
   such as 144 Hz, work too, but motion can stutter slightly. If it offers neither, pick the
   highest it has.
3. In the game, look at the box at the top left. **FPS should say about 60 or more.** If it says 30,
   the setting did not take, and your answers below will be about the screen and not the game.

FPS shows 1 or 2 for the first moment after starting. That is normal.

## 2. Start and quit

Open a terminal in the project folder, `C:\Claude\JagoffSimulator`.

- Git Bash: `bash tools/run.sh`
- PowerShell: `& "tools\godot\Godot_v4.7.2-stable_win64_console.exe" --path game --resolution 1280x720`

Click the game window once so it listens to you. To quit: **Esc**, then click **Quit**.

## 3. Controls

| | Keyboard and mouse | Xbox pad | PS5 pad |
|---|---|---|---|
| Move, steer | W A S D | Left stick | Left stick |
| Look around | Mouse, or arrow keys | Right stick | Right stick |
| Run (hold) | Shift | RT | R2 |
| Jump | Space | A | Cross |
| Shove | F | X | Square |
| Punch | Left mouse button | RB | R1 |
| Kick | Right mouse button | B | Circle |
| Get in or out, on or off | E | Y | Triangle |
| Accelerate, pedal | W | RT | R2 |
| Brake; from a stop, reverse (car only) | S | LT | L2 |
| Handbrake | Space | A | Cross |
| Put everything back | R | D-pad down | D-pad down |
| Tuning panel | F1 | View | Create |
| Pause | Esc | Menu | Options |

- **To reverse:** stop, let go of the brake, then press it again.
- **After getting in or on**, nothing moves until you press a pedal afresh.

**Pads: check these first.** The pad controls have only been tested with pretend button presses,
never with a real pad in hand.

- [ ] Xbox pad: walks, looks, jumps, punches, drives
- [ ] PS5 pad: walks, looks, jumps, punches, drives

## 4. Things to try

You start in the middle of a crossing, facing up the hill. Tick each one, once with keys and once
with a pad if you can.

- [ ] **Walk, run, jump.** WASD, Shift, Space / left stick, RT or R2, A or Cross. Try the hill, a
      curb, and the steps to the right of the hill (look for the "Steps" sign).
- [ ] **Fight.** F shove, left click punch, right click kick / X, RB, B on Xbox; Square, R1, Circle
      on PS5. Shove or kick someone: he goes limp, gets up, then yells, backs off or shoves you
      back. A punch only staggers him.
- [ ] **Knock things over.** Run into or kick the cones, cans and parking chairs along the street.
- [ ] **Make something roll downhill.** Two trash cans stand on the left side of the hill as you walk
      up. Right click kick, F shove / B, X on Xbox; Circle, Square on PS5. Try it from different
      sides: a can rolls only if it ends up lying sideways across the road. R (or down on the
      pad's D-pad) stands them up again.
- [ ] **Ride the bike.** It stands ahead and to your left, at the corner. E, then W, S, A, D /
      Y or Triangle, triggers, left stick. Coast down the hill.
- [ ] **Take a car.** One is parked up the hill on the right, one far down the street to your left.
      E, then W, S, A, D / Y or Triangle, triggers, left stick. Go up and down the hill, pull the
      handbrake (Space / A or Cross) in a turn, stop, get out (E / Y or Triangle).
- [ ] **Hit someone with the car.** He tumbles, gets up and yells. Nobody gets hurt.
- [ ] **Get knocked down yourself.** Ride the bike straight into a wall. You go limp and get up.
- [ ] **Fall off something high.** Walk off the side of the hill: off the outer edge of the
      right-hand sidewalk anywhere above the top of the steps, or off the flat top of the hill. Or
      climb the steps and, just below the landing at the top, step off to the right through the gap
      between the houses. He should go limp when he lands, lie there a moment and get up. Nobody
      gets hurt. A jump, a curb or a short drop should not do it.
- [ ] **Drive the long straight and the ramps.** The straight is behind you as you start, past the
      street, with four lanes of different widths and its own parked car by the "0 m" post. The
      ramps are to the right of the houses, marked 10 % to 40 %.
- [ ] **Get drunk.** F1 / View or Create, drag "drunk level" to the right with the mouse, close the
      panel and walk. It only affects you on foot, never the car or bike.
- [ ] **Change some numbers.** Next section.

## 5. The tuning panel

**F1** (View on Xbox, Create on PS5) opens and closes it. Use the mouse. Changes work at once, and
the game keeps running, but your controls are off while it is open. Click a group's name to open it.
For small steps, click a slider and use the arrow keys.

| Group | What it changes |
|---|---|
| player | Walking and running speed, how quickly he gets going, stops and turns, jumping, steepest slope he can walk |
| drunk | How much he sways and stumbles, how late he reacts |
| shove, punch, kick | One group each: how long the wind-up and recovery take, reach, how hard it hits |
| combat | How long a staggered person is off balance, how far kicked things fly |
| ragdoll | How hard a hit must be to floor someone, how far he must fall to go limp ("hard fall height", 3 m to start with), how long he stays down, how far a car throws him |
| npc | Pedestrians: walking speed, how often they yell, back off or shove back |
| camera | How far back and how high the view is on foot and in the car, mouse and stick speed |
| car | Engine, brakes, grip, steering, springs, weight |
| props | How easily cones, cans and chairs slide, and how they get out of a car's way |
| bike | Pedalling, top speed, steering, leaning, how hard a knock throws you off |

- **Save** keeps every number for next time, **the drunk level too**: save while drunk and you start
  drunk.
- **Reset to defaults** puts every number back to the built-in one. Press Save after it if you want
  that to stick.

## 6. Things we already know look wrong

No need to report these.

- The kick looks like a slow punch. We have no kick animation yet.
- On the bike he never pedals, and in a crash he starts out floating above the handlebars.
- Someone who lands on his face gets up stiffly, and hands or feet can dip into the road.
- His arms swing out sideways as a shove ends.
- The view jumps, rather than glides, when you get in or out or get knocked down.
- Getting in and out is instant. No doors open.
- The camera stays behind the car in reverse, so you have to turn the view to see back.
- A parked bike hit by a car slides along upright instead of falling over.
- A car can drive over someone lying down, and a can or chair can pass through him.
- The hill road is too narrow to turn round in one go.
- The car and the bike are plain boxes and tubes, not real models yet.
- There is no sound.

## 7. Things we want your eyes on

- **Rolling.** A trash can or cone lying sideways across the hill rolls down it, but only at a slow
  jog. At a slant it curves off to the side. Pointing up and down the hill, or kicked
  straight down it, it slides and stops. Funny enough, or should things take off down the hill?
- **Kicked cans** fly above head height. Too much?
- **Falling.** A drop of 3 m or more floors him; less and he lands on his feet. Right height?
- **Jumping down the steps** at a full run knocks him down every time if he takes off from the middle
  of the steps (not the first few, or the last 2 m): he lands 3 to 4 cm over the 3 m line. On the keyboard a run is always a full run. On a
  pad, pushing the stick less than all the way can avoid it, and so does walking. Funny, or annoying?
  Moving the "hard fall height" slider (`ragdoll` row of the panel) up one notch, to 3.5 m, stops it.
- **You block your own view** of whoever you are fighting. Annoying?
- **Attacking slows you to a walk at once**, even from a run or in the air.
- **The car leans little** in corners, does not slow by itself when you let go of the gas, and
  spins if you hold the steering hard over at highway speed. Weighty enough?
- **Curbs hit hard** in the car.
- **Running people down does not slow the car** at all.
- **Riding close along the houses** can throw you off the bike where there is a gap.
- **A row of cans at speed** rocks the car a little. A can between the car and a wall can lift it.

## 8. Four quick checks

The first, second and fourth have only been tested with pretend input, never by hand. The third, the
click, has not been tested at all.

- [ ] In the car, hold W (or the trigger), open the panel and close it, still holding. **Nothing
      should move until you let go and press again.**
- [ ] While driving, press Alt+Tab to another window and back. **The car should not drive on by
      itself while you are away.**
- [ ] On foot, click back into the game window. Does that click also throw a punch?
- [ ] While driving with a pad, unplug it or switch it off. **The car should coast, not keep
      accelerating.**

## 9. Three questions

**Does walking feel right?**

What would you change?


**Does fighting feel right?**

What would you change?


**Does driving feel right?** (The bike too.)

What would you change?


**Numbers you changed.** Press **Save** in the panel and we can read them, or write them here:

