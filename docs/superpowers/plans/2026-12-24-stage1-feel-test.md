# Stage 1 Feel Test Implementation Plan

> **This plan is complete (2026-12-26).** Some numbers in it were changed during the build, the car's
> defaults among them. The record is `game/data/tunables.json`, `docs/stage1-metrics.md`,
> `docs/stage1-decisions.md` and the complete build ledger, `docs/stage1-build-ledger.md`, not the
> numbers below.

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A playable gray test area in Godot where the Jagoff walks, fights, gets knocked down, drives a weighty car and rides a bike, with every number tunable live, ending in a written record of the settled numbers.

**Architecture:** One Godot project in `game/`. Scenes are minimal `.tscn` files (a root node plus a script); every child node is created in code, because the builder cannot drive the Godot editor. Controllers read an *intent* object (`PlayerIntent`, `DriveIntent`) that real input or a test fills in, so everything runs headless under test. All tunable numbers live in `game/data/tunables.json` behind the `Tunables` autoload. The car is a custom raycast-suspension `RigidBody3D`: Godot's own `VehicleBody3D` documentation says it "isn't designed to provide realistic 3D vehicle physics", and the owner chose weighty and realistic.

**Tech Stack:** Godot 4.7.x standard build (GDScript), built-in Jolt physics, GUT 9.7.1 for tests, Quaternius Universal Animation Library 1 and 2 Standard (CC0) for the placeholder character, Git with LFS.

**Spec:** `docs/superpowers/specs/2026-12-24-jagoff-simulator-design.md` (Part B is this plan's scope; Part A sections A3, A9, A10, A11 constrain it).

## Global Constraints

- **Engine version:** Godot 4.7.x, newest patch available at download time, standard (non-.NET) Windows x86_64 build. Not 4.8: GUT's newest release (9.7.1) is stated for Godot 4.7.x and nothing found states 4.8 support. The engine lives in `tools/godot/` and is gitignored.
- **Physics:** Jolt (`physics/3d/physics_engine="Jolt Physics"`), 120 physics ticks per second, physics interpolation off. Under Jolt, leave joint `bias`, `softness`, `relaxation` and `damping` properties at their defaults (unsupported; non-default values emit warnings).
- **Language:** GDScript only, statically typed (`var x: float`, typed function signatures).
- **Nobody dies or is injured.** No character has health. Every knocked-down character stands up again within `ragdoll.max_limp_time` plus `ragdoll.get_up_time`.
- **Drunkenness is on-foot only.** `drunk.level` must never change vehicle behaviour.
- **No names from the real world** appear anywhere in the test area. Barks are generic placeholder lines.
- **Assets:** every downloaded asset gets a line in `CREDITS.md` (name, author, source URL, licence, date). Only CC0 assets in this stage. No generated assets.
- **Downloads need the owner's explicit yes** at the time, stating file name, source and size.
- **Scenes:** `.tscn` files contain only a root node with a script. Geometry, bodies, UI and cameras are built in code.
- **Tunables:** no speed, force, distance or timing that affects feel may be a literal in a script. It is a key in `game/data/tunables.json`. Geometry of the test area and of the car body are constants, not tunables.
- **Controls:** every gameplay action has a keyboard/mouse binding and a gamepad binding. The tuning panel and drunk slider need only mouse and keyboard; a gamepad button opens and closes the panel.
- **Performance:** 60 frames per second on the owner's machine; frame times are logged so the mid-range target (GTX 1660 / RTX 3050 class at 1080p) can be estimated.
- **Commits:** one commit per task at minimum, by path. End commit messages with the attribution line the harness supplies.
- **Live tuning:** controllers read `Tunables.f()` every tick, or update on the `changed` signal. Nothing caches a tunable at start-up, so a slider change takes effect while playing.
- **Test isolation:** every test script calls `Tunables.reset_to_defaults()` in `before_each`.
- **No audio** in this stage.
- **Deviation from spec B3:** the car and the bike are built from plain boxes and cylinders in code instead of downloaded CC0 models. It needs no download and suits a gray test area; the owner is told at hand-off.
- **Units:** metres, seconds, kilograms, newtons, degrees in data files; radians only inside maths.

## Commands

Defined in Task 1 and used by every task. Run from the repository root in Git Bash.

| Command | What it does |
|---|---|
| `bash tools/test.sh` | Imports the project, then runs every GUT test headless at a fixed 120 fps. Exit code 0 means all passed. |
| `bash tools/test.sh -gtest=res://test/unit/test_x.gd` | Runs one test script. |
| `bash tools/run.sh` | Opens the game in a 1280x720 window. |
| `bash tools/shots.sh <scenario>` | Runs a scripted scenario in a window and writes PNGs and `perf.json` to `artifacts/`. |

Headless mode uses the headless display driver and does not render. Anything that needs pixels (screenshots, frame times) runs through `tools/shots.sh` in a real window.

## File Structure

```
tools/
  godot/                         engine binaries (gitignored)
  test.sh  run.sh  shots.sh      wrappers
artifacts/                       screenshots, perf and metrics output (gitignored)
CREDITS.md
docs/stage1-metrics.md           the record Stage 1 hands to Stage 2
docs/stage1-playtest.md          the owner's playtest checklist
game/
  project.godot
  .gutconfig.json
  main.tscn                      root Node3D + src/main.gd
  addons/gut/                    vendored GUT
  assets/characters/ual/         CC0 mannequin and animation GLBs
  data/
    tunables.json                every tunable: value, min, max, step, unit
    animation_map.json           logical clip key -> clip name in the GLBs
    ragdoll_profile.json         bone names, shapes, joints, mass fractions
    barks.json                   placeholder pedestrian lines
  src/
    main.gd                      builds the area and spawns everything
    core/tunables.gd             Tunables autoload
    core/layers.gd               physics layer constants
    core/input_reader.gd         InputMap -> intents
    core/focus_guard.gd          releases input and mouse on focus loss
    world/test_area.gd           procedural street, straight, ramps, steps, navmesh
    world/loose_prop.gd          cones, trash cans, parking chairs
    characters/character_rig.gd  model + animation playback by logical key
    characters/character_base.gd shared CharacterBody3D for player and pedestrians
    characters/ragdoll_builder.gd builds PhysicalBone3D nodes from the profile
    characters/knockdown.gd      limp -> rest -> get up state machine
    characters/impact_sensor.gd  detects vehicles and props hitting a character
    combat/attacker.gd           wind-up / active / recovery and the hit query
    player/player_intent.gd  player/player_motion.gd  player/drunk_sway.gd  player/player.gd
    camera/camera_rig.gd         orbit, chase and limp camera
    npc/reaction_picker.gd  npc/pedestrian.gd
    vehicles/drive_intent.gd
    vehicles/car/suspension_math.gd  tire_math.gd  drivetrain.gd  raycast_car.gd
    vehicles/bike/bike.gd
    ui/tuning_panel.gd  ui/pause_menu.gd  ui/debug_hud.gd
    tools/shot_runner.gd         autoload; active only with `-- --shots=<scenario>`
    tools/measure.gd             scripted measurements for the Stage 2 record
  test/
    unit/                        pure logic, no scene tree physics
    integration/                 physics scenes stepped headless
```

## Review Focus

Conditions the spec implies but does not spell out. Each has a test in the task named.

1. **A character leaves the test area** (knocked off an edge, falls below the ground): it is returned standing to the nearest safe point, never left falling. Test in Task 7.
2. **A limp body comes to rest under or inside a car or prop:** it gets up in a free spot beside the obstacle, never stuck inside it and never launched. Test in Task 7.
3. **A character is hit again while limp or while getting up** (repeated car hits, pile-ups): the state stays valid and it still stands within the time cap. Test in Task 7.
4. **`tunables.json` is missing, corrupt, lacks a key, or holds an out-of-range value** (hand edits, an interrupted save): the game starts on defaults for the bad parts and logs a warning. Test in Task 2.
5. **Input focus changes mid-action** (the window loses focus while accelerating, the panel or pause menu opens mid-drive, a gamepad disconnects): no input stays stuck, the car does not keep accelerating, and mouse capture is restored on return. Test in Task 14.

---

### Task 1: Toolchain and project skeleton

**Files:**
- Create: `tools/test.sh`, `tools/run.sh`, `.gitignore`, `.gitattributes`, `CREDITS.md`
- Create: `game/project.godot`, `game/.gutconfig.json`, `game/main.tscn`, `game/src/main.gd`, `game/src/core/layers.gd`
- Create: `game/addons/gut/` (vendored)
- Test: `game/test/unit/test_project_setup.gd`

**Interfaces:**
- Produces: the commands in the Commands table; `class_name Layers` with bit constants `WORLD := 1`, `CHARACTER := 2`, `VEHICLE := 4`, `PROP := 8`, `RAGDOLL := 16`, `HURTBOX := 32`, `INTERACT := 64`; the input actions listed below.

- [ ] **Step 1: Owner approval gate.** Ask the owner to approve these downloads, stating the exact file name and size shown at the source at that moment: (a) Godot 4.7.x standard Windows x86_64 zip from the official Godot GitHub releases page; (b) GUT v9.7.1 source zip from `github.com/bitwes/Gut`. Do not download before a yes.

- [ ] **Step 2: Install the engine.** Extract the zip into `tools/godot/`. Record the exact console executable name. Verify:

Run: `tools/godot/<console exe> --version`
Expected: a line starting `4.7.` and containing `stable`.

- [ ] **Step 3: Write `tools/test.sh` and `tools/run.sh`.** Both resolve the console executable by glob (`tools/godot/Godot_v4.7*_console.exe`) and fail with a clear message if it is missing. `test.sh` runs `--headless --path game --import` first, then `--headless --fixed-fps 120 -d -s --path game addons/gut/gut_cmdln.gd -gexit "$@"` and exits with GUT's exit code. `run.sh` runs `--path game --resolution 1280x720`.

- [ ] **Step 4: Vendor GUT.** Copy the release's `addons/gut` directory to `game/addons/gut`. Add GUT to `CREDITS.md` (MIT).

- [ ] **Step 5: Write the failing test** `game/test/unit/test_project_setup.gd`:

```gdscript
extends GutTest

const GAMEPLAY_ACTIONS := [
	&"move_forward", &"move_back", &"move_left", &"move_right",
	&"look_left", &"look_right", &"look_up", &"look_down",
	&"run", &"jump", &"attack_shove", &"attack_punch", &"attack_kick",
	&"interact", &"accelerate", &"brake_reverse", &"steer_left", &"steer_right",
	&"handbrake", &"pause", &"toggle_tuning_panel", &"respawn"]

func test_uses_jolt_at_120_ticks() -> void:
	assert_eq(ProjectSettings.get_setting("physics/3d/physics_engine"), "Jolt Physics")
	assert_eq(ProjectSettings.get_setting("physics/common/physics_ticks_per_second"), 120)

func test_layers_are_named() -> void:
	var names := ["world", "character", "vehicle", "prop", "ragdoll", "hurtbox", "interact"]
	for i in names.size():
		assert_eq(ProjectSettings.get_setting("layer_names/3d_physics/layer_%d" % (i + 1)), names[i])
	assert_eq(Layers.RAGDOLL, 16)

func test_every_action_has_keyboard_or_mouse_and_gamepad() -> void:
	for action in GAMEPLAY_ACTIONS:
		assert_true(InputMap.has_action(action), "missing action %s" % action)
		var has_kbm := false
		var has_pad := false
		for ev in InputMap.action_get_events(action):
			if ev is InputEventKey or ev is InputEventMouseButton: has_kbm = true
			if ev is InputEventJoypadButton or ev is InputEventJoypadMotion: has_pad = true
		assert_true(has_kbm, "%s has no keyboard/mouse binding" % action)
		assert_true(has_pad, "%s has no gamepad binding" % action)

func test_main_scene_loads() -> void:
	var scene: PackedScene = load("res://main.tscn")
	assert_not_null(scene)
```

- [ ] **Step 6: Run it to make sure it fails**

Run: `bash tools/test.sh -gtest=res://test/unit/test_project_setup.gd`
Expected: FAIL (no `project.godot` settings, no `Layers`).

- [ ] **Step 7: Create the project.** `game/project.godot` with: application name "Jagoff Simulator", main scene `res://main.tscn`, the physics settings above, the seven layer names in order, window 1280x720 resizable, and these input actions. Mouse look is read from mouse motion in code, so the four `look_*` actions carry arrow keys as their keyboard binding.

| Action | Keyboard / mouse | Gamepad |
|---|---|---|
| move_forward / back / left / right | W / S / A / D | left stick |
| look_left / right / up / down | arrow keys | right stick |
| run | Shift | right trigger |
| jump | Space | A (bottom) |
| attack_shove | F | X (left) |
| attack_punch | left mouse button | right shoulder |
| attack_kick | right mouse button | B (right) |
| interact | E | Y (top) |
| accelerate | W | right trigger |
| brake_reverse | S | left trigger |
| steer_left / right | A / D | left stick X |
| handbrake | Space | A (bottom) |
| pause | Esc | Start |
| toggle_tuning_panel | F1 | Back / Select |
| respawn | R | D-pad down |

Stick actions use a deadzone of 0.2. `game/.gutconfig.json` sets `dirs` to `["res://test/unit", "res://test/integration"]`, `include_subdirs` true, `prefix` `"test_"`, `should_exit` true, `log_level` 1. `main.tscn` is a `Node3D` named `Main` with `src/main.gd` (empty `_ready` for now).

- [ ] **Step 8: Repository hygiene.** `.gitignore`: `tools/godot/`, `artifacts/`, `game/.godot/`, `*.tmp`. `.gitattributes`: LFS for `*.glb`, `*.fbx`, `*.png`, `*.zip` under `game/assets/`; `* text=auto eol=lf` for `.gd`, `.tscn`, `.godot`, `.json`, `.md`, `.sh`. Run `git lfs install --local`.

- [ ] **Step 9: Run the tests**

Run: `bash tools/test.sh`
Expected: PASS, 4 tests, exit code 0.

- [ ] **Step 10: Commit** the files above (not `tools/godot/`).

---

### Task 2: Tunables

**Files:**
- Create: `game/data/tunables.json`, `game/src/core/tunables.gd`
- Modify: `game/project.godot` (autoload `Tunables`)
- Test: `game/test/unit/test_tunables.gd`

**Interfaces:**
- Produces: autoload `Tunables` (script `class_name TunablesStore`, extends `Node`):
  - `const DEFAULT_PATH := "res://data/tunables.json"`
  - `signal changed(section: StringName, key: StringName, value: float)`
  - `func f(section: StringName, key: StringName) -> float`
  - `func set_value(section: StringName, key: StringName, value: float) -> void` (clamps to min/max, emits `changed`)
  - `func spec(section: StringName, key: StringName) -> Dictionary` (`value`, `min`, `max`, `step`, `unit`)
  - `func sections() -> PackedStringArray`, `func keys(section: StringName) -> PackedStringArray`
  - `func load_from(path: String) -> void`, `func save(path: String = DEFAULT_PATH) -> Error`, `func reset_to_defaults() -> void`
- The built-in defaults live in a `const DEFAULTS: Dictionary` in `tunables.gd`, identical in content to the shipped `tunables.json`. A unit test keeps the two in step. `f()` on an unknown key pushes an error and returns `0.0`.

**Default values.** Format: `key = default [min, max] step unit`.

```
[player]
walk_speed = 1.5 [0.5, 3] 0.05 m/s          run_speed = 5.0 [2, 9] 0.1 m/s
accel = 9.0 [2, 40] 0.5 m/s2                decel = 11.0 [2, 40] 0.5 m/s2
walk_turn_rate = 540 [90, 1080] 10 deg/s    run_turn_rate = 220 [60, 720] 10 deg/s
jump_height = 0.55 [0.2, 1.5] 0.05 m        gravity = 16.0 [9.8, 30] 0.2 m/s2
air_control = 0.2 [0, 1] 0.05 -             max_slope = 46 [20, 60] 1 deg
push_impulse = 25 [0, 200] 5 N.s            interact_range = 2.0 [1, 4] 0.1 m

[drunk]
level = 0 [0, 1] 0.01 -                     sway_amplitude = 28 [0, 60] 1 deg
sway_period = 2.4 [0.5, 6] 0.1 s            stumble_chance = 0.35 [0, 2] 0.05 1/s
stumble_speed = 2.5 [0, 6] 0.1 m/s          input_lag = 0.25 [0, 1] 0.05 s

[shove]
windup = 0.18 [0.05, 1] 0.01 s    active = 0.10 [0.03, 0.5] 0.01 s   recovery = 0.35 [0.05, 1.5] 0.01 s
reach = 1.3 [0.5, 3] 0.05 m       arc = 70 [10, 180] 5 deg           impulse = 380 [50, 1500] 10 N.s
lift = 0.10 [0, 1] 0.05 -         height = 1.2 [0.2, 1.9] 0.05 m

[punch]
windup = 0.14 [0.05, 1] 0.01 s    active = 0.08 [0.03, 0.5] 0.01 s   recovery = 0.30 [0.05, 1.5] 0.01 s
reach = 1.1 [0.5, 3] 0.05 m       arc = 50 [10, 180] 5 deg           impulse = 260 [50, 1500] 10 N.s
lift = 0.05 [0, 1] 0.05 -         height = 1.55 [0.2, 1.9] 0.05 m

[kick]
windup = 0.26 [0.05, 1] 0.01 s    active = 0.10 [0.03, 0.5] 0.01 s   recovery = 0.48 [0.05, 1.5] 0.01 s
reach = 1.4 [0.5, 3] 0.05 m       arc = 45 [10, 180] 5 deg           impulse = 460 [50, 1500] 10 N.s
lift = 0.35 [0, 1] 0.05 -         height = 0.8 [0.2, 1.9] 0.05 m

[combat]
stagger_time = 0.6 [0.1, 2] 0.05 s          stagger_speed_per_impulse = 0.012 [0, 0.05] 0.001 m/s per N.s

[ragdoll]
knockdown_impulse = 300 [50, 1500] 10 N.s   body_mass = 80 [40, 140] 1 kg
rest_speed = 0.25 [0.05, 1] 0.05 m/s        rest_time = 0.8 [0.2, 3] 0.1 s
min_limp_time = 1.2 [0.2, 5] 0.1 s          max_limp_time = 6.0 [2, 15] 0.5 s
get_up_time = 1.4 [0.3, 4] 0.1 s            vehicle_knockdown_speed = 2.5 [0.5, 10] 0.1 m/s
vehicle_impulse_scale = 0.6 [0.1, 2] 0.05 - max_impulse = 1800 [300, 5000] 50 N.s
out_of_bounds_y = -30 [-200, -5] 1 m

[npc]
walk_speed = 1.3 [0.5, 3] 0.05 m/s          bark_time = 2.5 [0.5, 6] 0.1 s
react_yell_weight = 0.5 [0, 1] 0.05 -       react_back_away_weight = 0.3 [0, 1] 0.05 -
react_shove_back_weight = 0.2 [0, 1] 0.05 - back_away_distance = 6 [1, 20] 0.5 m
shove_back_range = 8 [1, 20] 0.5 m          shove_back_scale = 0.7 [0.1, 1.5] 0.05 -

[camera]
foot_distance = 3.4 [1.5, 8] 0.1 m          foot_height = 1.6 [0.8, 2.5] 0.05 m
foot_fov = 70 [50, 100] 1 deg               pitch_min = -60 [-85, 0] 1 deg
pitch_max = 35 [0, 85] 1 deg                mouse_sens = 0.12 [0.02, 0.5] 0.01 deg/px
stick_sens = 150 [30, 400] 5 deg/s          collision_margin = 0.2 [0.05, 0.6] 0.05 m
car_distance = 6.5 [3, 14] 0.1 m            car_height = 2.2 [1, 5] 0.1 m
car_fov = 75 [50, 110] 1 deg                chase_lag = 0.35 [0, 1.5] 0.05 s
limp_distance = 4.5 [2, 10] 0.1 m

[car]
mass = 1450 [800, 2600] 10 kg               com_height = 0.45 [0.2, 0.9] 0.01 m
wheel_radius = 0.32 [0.25, 0.45] 0.01 m     suspension_travel = 0.18 [0.08, 0.35] 0.01 m
spring_rate = 32000 [10000, 90000] 500 N/m  damper = 3200 [500, 12000] 100 N.s/m
anti_roll = 9000 [0, 40000] 500 N/m         tire_grip = 1.0 [0.4, 1.6] 0.02 -
tire_peak_slip = 8 [3, 20] 0.5 deg          tire_slide_grip_fraction = 0.72 [0.3, 1] 0.02 -
handbrake_rear_grip = 0.35 [0.05, 1] 0.05 - engine_peak_torque = 240 [100, 700] 10 N.m
engine_idle_rpm = 800 [500, 1200] 50 rpm    engine_redline_rpm = 5800 [4000, 8000] 100 rpm
gear_1 = 3.06 [2, 4.5] 0.01 -   gear_2 = 1.63 [1.2, 2.6] 0.01 -   gear_3 = 1.00 [0.8, 1.6] 0.01 -
gear_4 = 0.70 [0.5, 1] 0.01 -   reverse_ratio = 2.9 [2, 4] 0.05 - final_drive = 3.4 [2.5, 4.5] 0.05 -
shift_up_rpm = 5000 [3000, 7000] 100 rpm    shift_down_rpm = 1900 [1000, 3500] 100 rpm
drive_bias = 1.0 [0, 1] 0.05 -              brake_force = 14000 [4000, 30000] 500 N
brake_front_bias = 0.65 [0.4, 0.85] 0.01 -  drag = 0.46 [0.2, 1.2] 0.02 N.s2/m2
rolling_resistance = 220 [50, 800] 10 N     steer_max = 34 [20, 45] 1 deg
steer_min = 7 [3, 20] 0.5 deg               steer_speed_ref = 30 [10, 60] 1 m/s
steer_rate = 140 [40, 400] 5 deg/s          exit_max_speed = 2.0 [0.5, 6] 0.1 m/s

[bike]
mass = 14 [8, 30] 0.5 kg                    pedal_force = 320 [100, 800] 10 N
top_speed = 9 [4, 16] 0.2 m/s               brake_force = 600 [200, 2000] 20 N
steer_max = 30 [15, 50] 1 deg               lean_max = 28 [0, 45] 1 deg
crash_speed_change = 4.0 [1, 12] 0.2 m/s
```

`drive_bias` 1.0 means rear-wheel drive; 0.0 front-wheel drive.

- [ ] **Step 1: Write the failing test** `game/test/unit/test_tunables.gd`:

```gdscript
extends GutTest

var t: TunablesStore

func before_each() -> void:
	t = TunablesStore.new()
	add_child_autofree(t)
	t.reset_to_defaults()

func test_autoload_is_present() -> void:
	assert_true(get_tree().root.has_node("Tunables"))

func test_reads_spec_values() -> void:
	assert_almost_eq(t.f(&"player", &"run_speed"), 5.0, 0.0001)
	assert_almost_eq(t.f(&"car", &"mass"), 1450.0, 0.0001)
	assert_eq(t.spec(&"kick", &"impulse")["unit"], "N.s")

func test_shipped_file_matches_built_in_defaults() -> void:
	t.load_from(TunablesStore.DEFAULT_PATH)
	for s in TunablesStore.DEFAULTS:
		for k in TunablesStore.DEFAULTS[s]:
			assert_eq(t.spec(s, k), TunablesStore.DEFAULTS[s][k], "%s.%s" % [s, k])

func test_set_value_clamps_and_signals() -> void:
	watch_signals(t)
	t.set_value(&"player", &"run_speed", 99.0)
	assert_almost_eq(t.f(&"player", &"run_speed"), 9.0, 0.0001)
	assert_signal_emitted_with_parameters(t, "changed", [&"player", &"run_speed", 9.0])

func test_save_and_reload_round_trip() -> void:
	var path := "user://tunables_test.json"
	t.set_value(&"car", &"mass", 1600.0)
	assert_eq(t.save(path), OK)
	t.reset_to_defaults()
	t.load_from(path)
	assert_almost_eq(t.f(&"car", &"mass"), 1600.0, 0.0001)

func test_missing_file_falls_back_to_defaults() -> void:
	t.load_from("user://does_not_exist.json")
	assert_almost_eq(t.f(&"player", &"walk_speed"), 1.5, 0.0001)

func test_corrupt_file_falls_back_to_defaults() -> void:
	var f := FileAccess.open("user://corrupt.json", FileAccess.WRITE)
	f.store_string("{ \"player\": { \"walk_speed\": ")
	f.close()
	t.load_from("user://corrupt.json")
	assert_almost_eq(t.f(&"player", &"walk_speed"), 1.5, 0.0001)

func test_missing_key_and_out_of_range_value_are_repaired() -> void:
	var f := FileAccess.open("user://partial.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"player": {"walk_speed": {"value": 500.0}}}))
	f.close()
	t.load_from("user://partial.json")
	assert_almost_eq(t.f(&"player", &"walk_speed"), 3.0, 0.0001)   # clamped to max
	assert_almost_eq(t.f(&"player", &"run_speed"), 5.0, 0.0001)    # missing -> default
	assert_almost_eq(t.f(&"car", &"mass"), 1450.0, 0.0001)         # missing section -> default
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `bash tools/test.sh -gtest=res://test/unit/test_tunables.gd`
Expected: FAIL, `TunablesStore` not found.

- [ ] **Step 3: Implement `tunables.gd`, write `tunables.json`, register the autoload.** A loaded file only ever overrides `value`; `min`, `max`, `step` and `unit` always come from `DEFAULTS`. Any repair logs one `push_warning` naming the file and the key. `_ready` calls `load_from(DEFAULT_PATH)`.

- [ ] **Step 4: Run the tests**

Run: `bash tools/test.sh -gtest=res://test/unit/test_tunables.gd`
Expected: PASS, 8 tests.

- [ ] **Step 5: Commit.**

---

### Task 3: Test area

**Files:**
- Create: `game/src/world/test_area.gd`, `game/src/world/loose_prop.gd`
- Test: `game/test/integration/test_test_area.gd`

**Interfaces:**
- Consumes: `Layers`.
- Produces: `class_name TestArea extends Node3D`:
  - `func build() -> void` (idempotent; creates all geometry, collision, labels, navmesh)
  - `func spawn_point(name: StringName) -> Transform3D` for `&"player"` (the intersection), `&"car_hill"` (parking lane on the hill at z = -40, facing uphill), `&"car_cross"` (cross street at x = -65, facing +X), `&"car_straight"` (at `straight_start`, in the 3.3 m lane, facing +X), `&"bike"` (cross-street sidewalk near the intersection), `&"straight_start"`
  - `func ramp_base(grade_pct: int) -> Transform3D`
  - `func pedestrian_routes() -> Array[PackedVector3Array]` (two closed loops on sidewalks)
  - `func nearest_safe_point(pos: Vector3) -> Vector3` (closest point on the navmesh)
  - `var nav_region: NavigationRegion3D`
  - constants below
- Produces: `class_name LooseProp extends RigidBody3D`, group `"hittable"`: `static func make(kind: StringName) -> LooseProp` for `&"cone"` (1.5 kg), `&"trash_can"` (9 kg), `&"chair"` (4 kg); `func receive_hit(impulse: Vector3, at: Vector3, source: Node) -> void`. Layer `PROP`; mask `WORLD | CHARACTER | VEHICLE | PROP | RAGDOLL`.

**Geometry (constants in `TestArea`).** Origin is the centre of the intersection. +X runs east along the cross street, -Z runs north up the hill.

| Constant | Value |
|---|---|
| `LANE_W` | 3.0 m travel lane, two lanes |
| `PARK_W` | 2.4 m parking lane, both sides |
| `SIDEWALK_W` | 1.8 m |
| `CURB_H` | 0.15 m, collision is a 45-degree chamfer |
| `CROSS_LEN` | 150 m flat, centred on the origin |
| `HILL_LEN` | 120 m of road surface, starting at z = -7.2 (the north edge of the cross street's sidewalk) and climbing toward -Z |
| `HILL_GRADE` | 0.22 (22 percent) |
| `TOP_LANDING` | 20 m flat at the top |
| `STEPS` | one flight climbing 6.0 m toward -Z, 1.8 m wide, risers 0.17 m, treads 0.30 m, east of the hill's east sidewalk. The node is named `Steps` and carries meta `rise_m: float` and `foot: Vector3` (a standing point at the bottom) |
| `STRAIGHT_LEN` | 2500 m flat, parallel to the cross street, 40 m south of it, running toward +X from `straight_start` |
| `STRAIGHT_LANES` | four lanes side by side: 2.7, 3.0, 3.3, 3.6 m, each labelled |
| `RAMP_GRADES` | 10, 15, 20, 25, 30, 35, 40 percent; each ramp 30 m long, 8 m wide, labelled |
| apron and wall | a flat ground apron extends 60 m beyond every edge of the area, ringed by a static wall 3 m high, so nothing can leave the world by driving or rolling |
| houses | plain boxes 5 x 9 x 10 m in stepped rows on both sides of the hill |
| potholes | 4 on the cross street, 2 on the hill; 0.6 to 1.2 m across, 0.08 to 0.15 m deep |
| props | 8 cones, 4 trash cans, 3 parking chairs |

The straight has a marker post with a `Label3D` every 100 m. Stairs and curbs have ramp-shaped collision under stepped visuals, so characters need no step-up logic. All static collision is on layer `WORLD`. Materials are flat grays with a darker road and painted lane lines.

- [ ] **Step 1: Write the failing test** `game/test/integration/test_test_area.gd`:

```gdscript
extends GutTest

var area: TestArea

func before_each() -> void:
	area = TestArea.new()
	add_child_autofree(area)
	area.build()
	await wait_physics_frames(2)

func _ground_y(x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 200, z), Vector3(x, -50, z), Layers.WORLD)
	var hit := area.get_world_3d().direct_space_state.intersect_ray(q)
	assert_false(hit.is_empty(), "no ground at %s,%s" % [x, z])
	return hit.position.y

func test_hill_has_the_specified_grade() -> void:
	var y0 := _ground_y(0.0, -20.0)
	var y1 := _ground_y(0.0, -70.0)
	assert_almost_eq((y1 - y0) / 50.0, 0.22, 0.01)

func test_cross_street_and_straight_are_flat() -> void:
	assert_almost_eq(_ground_y(-60.0, 0.0), _ground_y(60.0, 0.0), 0.02)
	var s := area.spawn_point(&"straight_start").origin
	assert_almost_eq(_ground_y(s.x + 10.0, s.z), _ground_y(s.x + 900.0, s.z), 0.02)

func test_each_ramp_has_its_grade() -> void:
	for g in TestArea.RAMP_GRADES:
		var base := area.ramp_base(g)
		var up := -base.basis.z
		var a := base.origin + up * 5.0
		var b := base.origin + up * 25.0
		var rise := _ground_y(b.x, b.z) - _ground_y(a.x, a.z)
		var run := Vector2(b.x - a.x, b.z - a.z).length()
		assert_almost_eq(rise / run, g / 100.0, 0.01, "ramp %d" % g)

func test_steps_climb_six_metres() -> void:
	assert_true(area.has_node("Steps"))
	var steps: Node3D = area.get_node("Steps")
	assert_almost_eq(steps.get_meta("rise_m"), 6.0, 0.01)

func test_prop_counts() -> void:
	assert_eq(get_tree().get_nodes_in_group("prop_cone").size(), 8)
	assert_eq(get_tree().get_nodes_in_group("prop_trash_can").size(), 4)
	assert_eq(get_tree().get_nodes_in_group("prop_chair").size(), 3)

func test_props_rest_and_react() -> void:
	var cone: LooseProp = get_tree().get_first_node_in_group("prop_cone")
	await wait_physics_frames(240)
	assert_lt(cone.linear_velocity.length(), 0.05)
	cone.receive_hit(Vector3(20, 4, 0), cone.global_position, self)
	await wait_physics_frames(30)
	assert_gt(cone.linear_velocity.length(), 1.0)

func test_navmesh_and_routes() -> void:
	assert_gt(area.nav_region.navigation_mesh.get_polygon_count(), 0)
	var routes := area.pedestrian_routes()
	assert_eq(routes.size(), 2)
	for r in routes:
		assert_gt(r.size(), 3)
	var p := area.nearest_safe_point(Vector3(0, -80, 0))
	assert_almost_eq(p.y, _ground_y(p.x, p.z), 0.3)

func test_area_is_walled_in() -> void:
	var s := area.spawn_point(&"straight_start").origin
	var q := PhysicsRayQueryParameters3D.create(Vector3(s.x + 100, 1.5, s.z), Vector3(s.x + 4000, 1.5, s.z), Layers.WORLD)
	assert_false(area.get_world_3d().direct_space_state.intersect_ray(q).is_empty())
	q = PhysicsRayQueryParameters3D.create(Vector3(0, 1.5, 20), Vector3(-4000, 1.5, 20), Layers.WORLD)
	assert_false(area.get_world_3d().direct_space_state.intersect_ray(q).is_empty())

func test_build_is_idempotent() -> void:
	var n := area.get_child_count()
	area.build()
	assert_eq(area.get_child_count(), n)
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `bash tools/test.sh -gtest=res://test/integration/test_test_area.gd`
Expected: FAIL, `TestArea` not found.

- [ ] **Step 3: Implement `LooseProp` and `TestArea.build()`.** Slopes are rotated box bodies. The navmesh is baked at runtime from static colliders (`geometry_parsed_geometry_type` set to static colliders) with agent radius 0.4 m, covering sidewalks, the steps and the road.

- [ ] **Step 4: Run the tests**

Run: `bash tools/test.sh -gtest=res://test/integration/test_test_area.gd`
Expected: PASS, 9 tests.

- [ ] **Step 5: Commit.**

---

### Task 4: Character assets and rig

**Files:**
- Create: `game/assets/characters/ual/` (GLBs), `game/data/animation_map.json`, `game/data/ragdoll_profile.json`
- Create: `game/src/characters/character_rig.gd`, `game/src/characters/character_rig.tscn`
- Modify: `CREDITS.md`
- Test: `game/test/unit/test_character_rig.gd`

**Interfaces:**
- Produces: `class_name CharacterRig extends Node3D` (scene `res://src/characters/character_rig.tscn`):
  - `const KEYS: Array[StringName] = [&"idle", &"walk", &"run", &"jump", &"shove", &"punch", &"kick", &"stagger", &"lay", &"get_up", &"sit", &"ride"]`
  - `var skeleton: Skeleton3D`
  - `func play(key: StringName, blend_s: float = 0.15) -> void`
  - `func set_locomotion(speed_m_s: float) -> void` (blends idle, walk and run by speed; walk at `player.walk_speed`, run at `player.run_speed`)
  - `func has_clip(key: StringName) -> bool`, `func clip_length(key: StringName) -> float`
  - `func height_m() -> float` (the mannequin is scaled to 1.78 m)
- Produces: `animation_map.json` as `{ "<key>": {"clip": "<name in GLB>", "loop": bool, "fallback": "<key or empty>"} }`.
- Produces: `ragdoll_profile.json` as `{ "bodies": [ {"name": "hips", "bone": "<bone>", "shape": "capsule", "radius": m, "length": m, "mass_fraction": f, "joint": "none|cone|hinge", "parent": "<body name>"} ... ] }` with these bodies and mass fractions: hips 0.15, spine 0.15, chest 0.20, head 0.07, upper_arm_l/r 0.03 each, forearm_l/r 0.022 each, thigh_l/r 0.10 each, shin_l/r 0.06 each. Shoulders, hips, spine and neck are `cone`; elbows and knees are `hinge`.

- [ ] **Step 1: Owner approval gate.** Ask the owner to approve downloading `Universal Animation Library[Standard].zip` (about 15 MB) and `Universal Animation Library 2[Standard].zip` (about 17 MB) from `quaternius.itch.io` (CC0). The itch.io page needs a click-through; either the owner downloads the two zips into a folder they name, or approves the builder doing it in the browser pane.

- [ ] **Step 2: Unpack and import.** Extract each zip into its own new empty folder outside `game/`. Copy only the Godot or GLB exports with root motion disabled into `game/assets/characters/ual/`. Add both packs to `CREDITS.md`. Run `bash tools/test.sh` once so Godot imports them.

- [ ] **Step 3: Inventory.** Write a throwaway `SceneTree` script under the scratchpad that loads each GLB and prints every animation name with its length and every bone name of the skeleton. Save its output to `artifacts/ual_inventory.txt`.

- [ ] **Step 4: Map the clips.** Fill `animation_map.json` from the inventory. Known from the pack listings: UAL2 Standard contains `KNOCKBACK`, `LAYFACEUP`, `MELEE_HOOK` and `WALK_IDLE`; UAL1 lists jog, sprint, push and sitting, but its free clip names were not published. For each of the twelve keys, pick the closest free clip. Where no clip fits, set `"clip": ""` and a `fallback` key.

- [ ] **Step 5: Gap gate.** List to the owner every key that has no real clip (likely candidates: `kick`, `get_up`, `ride`). For each, the fallback used in this stage is: `get_up` is a pose blend from the limp pose into `idle` over `ragdoll.get_up_time`; `kick` and `shove` reuse the nearest melee clip at a different playback speed; `ride` reuses `sit`. Offer the two ways to get real clips later (the paid full Quaternius packs, which are also CC0, or Mixamo with the owner's Adobe account) and record the owner's answer in `docs/stage1-metrics.md` under "Animation gaps". Do not block on this: fallbacks are enough to judge feel.

- [ ] **Step 6: Write the ragdoll profile** from the bone names in the inventory, with capsule sizes measured from bone lengths at 1.78 m height.

- [ ] **Step 7: Write the failing test** `game/test/unit/test_character_rig.gd`:

```gdscript
extends GutTest

var rig: CharacterRig

func before_each() -> void:
	rig = load("res://src/characters/character_rig.tscn").instantiate()
	add_child_autofree(rig)

func test_every_key_resolves_to_a_clip_or_fallback() -> void:
	for key in CharacterRig.KEYS:
		assert_true(rig.has_clip(key), "no clip or fallback for %s" % key)
		assert_gt(rig.clip_length(key), 0.0)

func test_height_is_normalised() -> void:
	assert_almost_eq(rig.height_m(), 1.78, 0.03)

func test_profile_bones_exist_and_masses_sum_to_one() -> void:
	var profile: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/ragdoll_profile.json"))
	var total := 0.0
	for body in profile["bodies"]:
		assert_ne(rig.skeleton.find_bone(body["bone"]), -1, "missing bone %s" % body["bone"])
		total += float(body["mass_fraction"])
	assert_eq(profile["bodies"].size(), 12)
	assert_almost_eq(total, 1.0, 0.02)

func test_play_unknown_key_does_not_crash() -> void:
	rig.play(&"no_such_key")
	assert_true(is_instance_valid(rig))
```

- [ ] **Step 8: Run it to make sure it fails**

Run: `bash tools/test.sh -gtest=res://test/unit/test_character_rig.gd`
Expected: FAIL, scene not found.

- [ ] **Step 9: Implement `CharacterRig`.** It instantiates the mannequin GLB, merges the animation libraries from both packs into one `AnimationPlayer`, and resolves keys through `animation_map.json`.

- [ ] **Step 10: Run the tests**

Run: `bash tools/test.sh -gtest=res://test/unit/test_character_rig.gd`
Expected: PASS, 4 tests.

- [ ] **Step 11: Commit** (GLBs go through LFS).

---

### Task 5: Player on foot

**Files:**
- Create: `game/src/player/player_intent.gd`, `player_motion.gd`, `drunk_sway.gd`, `player.gd`
- Create: `game/src/characters/character_base.gd`, `game/src/core/input_reader.gd`
- Test: `game/test/unit/test_player_motion.gd`, `game/test/integration/test_player_on_foot.gd`

**Interfaces:**
- Consumes: `Tunables`, `Layers`, `CharacterRig`, `TestArea`.
- Produces:
  - `class_name PlayerIntent extends RefCounted`: `var move: Vector2` (x right, y forward, length at most 1), `var look: Vector2` (degrees this frame), `var run: bool`, `var jump: bool`, `var attack: StringName` (`&""` for none), `var interact: bool`.
  - `class_name PlayerMotion` (static): `step_velocity(current: Vector3, wish_dir: Vector3, target_speed: float, accel: float, decel: float, delta: float) -> Vector3` (horizontal only; moves the velocity toward `wish_dir * target_speed` at `accel`, or toward zero at `decel` when `wish_dir` is zero); `step_heading(current_yaw: float, target_yaw: float, max_rate_deg_s: float, delta: float) -> float` (radians, shortest way round); `jump_velocity(height: float, gravity: float) -> float`.
  - `class_name DrunkSway` (static): `heading_offset_deg(t: float, level: float, amplitude_deg: float, period_s: float) -> float`, a smooth function bounded by `level * amplitude_deg`, zero when `level` is 0.
  - `class_name CharacterBase extends CharacterBody3D`, group `"hittable"`: `var rig: CharacterRig`; `var facing_yaw: float`; `func is_controllable() -> bool`; `func stagger(impulse: Vector3) -> void`; `func receive_hit(impulse: Vector3, at: Vector3, source: Node) -> void`; `func receive_impact(rel_velocity: Vector3, at: Vector3, source: Node) -> void`; `func can_be_knocked_down_by(source: Node) -> bool` (default true); `signal staggered`. Capsule radius 0.32 m, height 1.78 m. Layer `CHARACTER`; mask `WORLD | CHARACTER | VEHICLE | PROP`. In this task `receive_hit` always staggers; Task 7 adds knockdown.
  - `class_name Player extends CharacterBase`: `var intent: PlayerIntent`; `var use_input: bool = true`; `var camera_yaw: float` (set by the camera rig; movement is relative to it); `var vehicle: Node3D = null`.
  - `class_name InputReader` (static): `read_player() -> PlayerIntent`, `read_drive() -> DriveIntent` (the second is added in Task 10).

Behaviour: while `intent.run` is false the target speed is `player.walk_speed`, otherwise `player.run_speed`; an analog stick below full tilt scales the target speed. Turning uses `walk_turn_rate` or `run_turn_rate`. Drunk level adds `DrunkSway` to the wish direction, delays input by `drunk.input_lag * level`, and makes random sideways stumbles at `drunk.stumble_chance * level` per second of `drunk.stumble_speed`. After `move_and_slide`, each slide collision with a `RigidBody3D` on layer `PROP` receives `player.push_impulse` along the negative collision normal.

- [ ] **Step 1: Write the failing unit test** `game/test/unit/test_player_motion.gd`:

```gdscript
extends GutTest

func test_accelerates_at_accel_until_target() -> void:
	var v := Vector3.ZERO
	for i in 60:   # 0.5 s at 120 Hz
		v = PlayerMotion.step_velocity(v, Vector3.FORWARD, 5.0, 9.0, 11.0, 1.0 / 120.0)
	assert_almost_eq(v.length(), 4.5, 0.05)
	for i in 120:
		v = PlayerMotion.step_velocity(v, Vector3.FORWARD, 5.0, 9.0, 11.0, 1.0 / 120.0)
	assert_almost_eq(v.length(), 5.0, 0.001)

func test_decelerates_to_rest_without_reversing() -> void:
	var v := Vector3(0, 0, -5.0)
	for i in 240:
		v = PlayerMotion.step_velocity(v, Vector3.ZERO, 5.0, 9.0, 11.0, 1.0 / 120.0)
	assert_eq(v, Vector3.ZERO)

func test_vertical_velocity_is_untouched() -> void:
	var v := PlayerMotion.step_velocity(Vector3(0, -3, 0), Vector3.FORWARD, 5.0, 9.0, 11.0, 0.1)
	assert_almost_eq(v.y, -3.0, 0.0001)

func test_heading_turns_the_short_way_at_limited_rate() -> void:
	var yaw := PlayerMotion.step_heading(deg_to_rad(170.0), deg_to_rad(-170.0), 220.0, 0.05)
	# 11 degrees, through 180: 181 degrees, which is the same heading as -179
	assert_lt(absf(angle_difference(yaw, deg_to_rad(-179.0))), 0.001)

func test_jump_velocity_reaches_height() -> void:
	var v0 := PlayerMotion.jump_velocity(0.55, 16.0)
	assert_almost_eq(v0 * v0 / (2.0 * 16.0), 0.55, 0.0001)

func test_drunk_sway_is_zero_when_sober_and_bounded_when_drunk() -> void:
	for i in 200:
		var t := i * 0.05
		assert_eq(DrunkSway.heading_offset_deg(t, 0.0, 28.0, 2.4), 0.0)
		assert_lte(absf(DrunkSway.heading_offset_deg(t, 1.0, 28.0, 2.4)), 28.0)
		assert_lte(absf(DrunkSway.heading_offset_deg(t, 0.5, 28.0, 2.4)), 14.0)
```

- [ ] **Step 2: Run it to make sure it fails**

Run: `bash tools/test.sh -gtest=res://test/unit/test_player_motion.gd`
Expected: FAIL, `PlayerMotion` not found.

- [ ] **Step 3: Implement `PlayerIntent`, `PlayerMotion`, `DrunkSway`.**

- [ ] **Step 4: Run the unit test.** Expected: PASS, 6 tests.

- [ ] **Step 5: Write the failing integration test** `game/test/integration/test_player_on_foot.gd`. Shared setup: build a `TestArea`, add a `Player` at a given point with `use_input = false`, call `Tunables.reset_to_defaults()`, and provide `_run(intent_move: Vector2, run: bool, seconds: float)` which sets the intent and awaits `seconds * 120` physics frames, `_place(pos: Vector3)` which stands the player on the ground at that x and z, and `_flat_speed() -> float` (horizontal speed). The player's `camera_yaw` is 0, so forward is -Z.

```gdscript
func test_walks_at_walk_speed_on_the_flat() -> void:
	await _run(Vector2(0, 1), false, 3.0)
	assert_almost_eq(_flat_speed(), 1.5, 0.08)

func test_runs_at_run_speed_and_takes_time_to_get_there() -> void:
	await _run(Vector2(0, 1), true, 0.25)
	assert_lt(_flat_speed(), 3.0)            # momentum: not instant
	await _run(Vector2(0, 1), true, 2.0)
	assert_almost_eq(_flat_speed(), 5.0, 0.25)

func test_takes_time_to_stop() -> void:
	await _run(Vector2(0, 1), true, 2.0)
	await _run(Vector2.ZERO, false, 0.2)
	assert_gt(_flat_speed(), 1.0)
	await _run(Vector2.ZERO, false, 1.0)
	assert_lt(_flat_speed(), 0.05)

func test_climbs_the_hill_and_the_steps() -> void:
	_place(Vector3(TestArea.LANE_W + TestArea.PARK_W + 0.9, 0, -5))   # hill sidewalk
	var y0 := player.global_position.y
	await _run(Vector2(0, 1), true, 6.0)
	assert_gt(player.global_position.y - y0, 4.0)
	_place(area.get_node("Steps").get_meta("foot"))
	y0 = player.global_position.y
	await _run(Vector2(0, 1), true, 8.0)
	assert_gt(player.global_position.y - y0, 5.5)

func test_jump_apex_matches_jump_height() -> void:
	var y0 := player.global_position.y
	player.intent.jump = true
	var apex := y0
	for i in 120:
		await wait_physics_frames(1)
		player.intent.jump = false
		apex = maxf(apex, player.global_position.y)
	assert_almost_eq(apex - y0, 0.55, 0.06)

func test_pushes_loose_props() -> void:
	var cone := LooseProp.make(&"cone")
	area.add_child(cone)
	cone.global_position = player.global_position + Vector3(0, 0.3, -1.5)
	var start := cone.global_position
	await _run(Vector2(0, 1), false, 2.5)
	assert_gt(Vector2(cone.global_position.x - start.x, cone.global_position.z - start.z).length(), 0.5)

func test_drunk_level_changes_the_path_on_foot() -> void:
	seed(7)
	Tunables.set_value(&"drunk", &"level", 1.0)
	var x0 := player.global_position.x
	var max_dev := 0.0
	for i in 600:
		player.intent.move = Vector2(0, 1)
		await wait_physics_frames(1)
		max_dev = maxf(max_dev, absf(player.global_position.x - x0))
	assert_gt(max_dev, 0.4)

func test_run_speed_change_applies_while_running() -> void:
	await _run(Vector2(0, 1), true, 2.0)
	Tunables.set_value(&"player", &"run_speed", 7.0)
	await _run(Vector2(0, 1), true, 2.0)
	assert_almost_eq(_flat_speed(), 7.0, 0.35)

# One-way collision under Jolt: Task 12 depends on this.
func test_vehicle_layer_body_blocks_the_player_but_is_not_blocked_by_him() -> void:
	var parked := _rigid_box(Vector3(2, 1.2, 4.5), 1450.0, Layers.VEHICLE, Layers.WORLD | Layers.VEHICLE | Layers.PROP)
	parked.global_position = player.global_position + Vector3(0, 0.7, -3.0)
	parked.freeze = true
	await _run(Vector2(0, 1), false, 4.0)
	assert_gt(player.global_position.z, parked.global_position.z + 2.0)     # stopped by it
	_place(Vector3(20, 0, 20))
	var mover := _rigid_box(Vector3(2, 1.2, 4.5), 1450.0, Layers.VEHICLE, Layers.WORLD | Layers.VEHICLE | Layers.PROP)
	mover.global_position = player.global_position + Vector3(0, 0.7, 12.0)
	mover.linear_velocity = Vector3(0, 0, -10.0)
	await wait_physics_frames(180)
	assert_lt(mover.global_position.z, player.global_position.z - 2.0)       # went through him
	assert_lt(mover.linear_velocity.z, -6.0)                                 # and was not stopped

func test_stagger_removes_control_for_stagger_time() -> void:
	player.stagger(Vector3(300, 0, 0))
	assert_false(player.is_controllable())
	await wait_physics_frames(int(0.6 * 120) + 12)
	assert_true(player.is_controllable())
```

- [ ] **Step 6: Run it to make sure it fails.** Expected: FAIL, `Player` not found.

- [ ] **Step 7: Implement `CharacterBase`, `Player`, `InputReader.read_player()`.** `Player` reads `InputReader` only when `use_input` is true. Mouse motion adds to `intent.look` scaled by `camera.mouse_sens`; the `look_*` actions add `camera.stick_sens * delta`.

- [ ] **Step 8: Run both test files.** Expected: PASS, 6 + 10 tests. If `test_vehicle_layer_body_blocks_the_player_but_is_not_blocked_by_him` fails because Jolt does not treat the masks one-way, use the fallback: remove `VEHICLE` from the character capsule's mask, and before each move have `CharacterBase` shape-cast its capsule along the intended motion against layer `VEHICLE` and stop at the hit. Keep the test as written.

- [ ] **Step 9: Commit.**

---

### Task 6: Camera rig

**Files:**
- Create: `game/src/camera/camera_rig.gd`
- Test: `game/test/integration/test_camera_rig.gd`

**Interfaces:**
- Consumes: `Tunables`, `Layers`, `Player` (`camera_yaw`, `intent.look`).
- Produces: `class_name CameraRig extends Node3D`: `enum Mode { FOOT, VEHICLE, LIMP }`; `var target: Node3D`; `var mode: Mode`; `var yaw_deg: float`; `var pitch_deg: float`; `var camera: Camera3D`; `func apply_look(delta_deg: Vector2) -> void`; `func forward_flat() -> Vector3`; `func current_distance() -> float`.

Behaviour: a `SpringArm3D` on mask `WORLD | VEHICLE` with margin `camera.collision_margin` keeps the camera from passing through walls. FOOT uses `foot_distance`, `foot_height`, `foot_fov`. VEHICLE uses `car_distance`, `car_height`, `car_fov`, and swings behind the vehicle's velocity direction with lag `chase_lag` whenever the player has not moved the look input for 1.5 s. LIMP follows a `Node3D` the knockdown component supplies, at `limp_distance`. Pitch is clamped to `pitch_min`..`pitch_max`. Each frame the rig writes `yaw_deg` into the player's `camera_yaw`.

- [ ] **Step 1: Write the failing test** `game/test/integration/test_camera_rig.gd`:

```gdscript
func test_orbits_at_configured_distance_in_the_open() -> void:
	await wait_physics_frames(30)
	assert_almost_eq(rig.current_distance(), 3.4, 0.1)

func test_pitch_is_clamped() -> void:
	rig.apply_look(Vector2(0, 500))
	assert_almost_eq(rig.pitch_deg, 35.0, 0.01)
	rig.apply_look(Vector2(0, -900))
	assert_almost_eq(rig.pitch_deg, -60.0, 0.01)

func test_does_not_pass_through_a_wall_behind_the_player() -> void:
	var wall := _static_box(Vector3(6, 4, 0.3))
	wall.global_position = target.global_position + Vector3(0, 2, 1.2)   # camera sits at +Z
	await wait_physics_frames(30)
	assert_lt(rig.current_distance(), 1.3)
	assert_lt(rig.camera.global_position.z, wall.global_position.z)

func test_distance_change_applies_live() -> void:
	Tunables.set_value(&"camera", &"foot_distance", 6.0)
	await wait_physics_frames(60)
	assert_almost_eq(rig.current_distance(), 6.0, 0.15)

func test_yaw_drives_player_movement_direction() -> void:
	rig.apply_look(Vector2(90, 0))
	await wait_physics_frames(2)
	assert_almost_eq(target.camera_yaw, rig.yaw_deg, 0.01)
	assert_almost_eq(rig.forward_flat().dot(Vector3.UP), 0.0, 0.0001)

func test_vehicle_mode_uses_car_distance_and_swings_behind_velocity() -> void:
	var body := _moving_body(Vector3(10, 0, 0))
	rig.target = body
	rig.mode = CameraRig.Mode.VEHICLE
	await wait_physics_frames(480)
	assert_almost_eq(rig.current_distance(), 6.5, 0.2)
	assert_gt(rig.forward_flat().dot(Vector3.RIGHT), 0.9)
```

- [ ] **Step 2: Run it to make sure it fails.** Expected: FAIL, `CameraRig` not found.
- [ ] **Step 3: Implement `CameraRig`.**
- [ ] **Step 4: Run the test.** Expected: PASS, 6 tests.
- [ ] **Step 5: First playable.** Extend `game/src/main.gd` to build the `TestArea`, spawn the `Player` at `&"player"`, add the `CameraRig`, a light and a sky, capture the mouse, and quit on Esc (Task 14 replaces the last two). Tell the owner they can try walking with `bash tools/run.sh`; their comments on movement feed the tunables early. This is a courtesy checkpoint, not a gate.
- [ ] **Step 6: Commit.**

---

### Task 7: Knockdown

**Files:**
- Create: `game/src/characters/ragdoll_builder.gd`, `game/src/characters/knockdown.gd`
- Modify: `game/src/characters/character_base.gd`
- Test: `game/test/integration/test_knockdown.gd`

**Interfaces:**
- Consumes: `CharacterRig.skeleton`, `ragdoll_profile.json`, `TestArea.nearest_safe_point`, `Tunables` `[ragdoll]`, `[combat]`.
- Produces:
  - `class_name RagdollBuilder` (static): `build(rig: CharacterRig, total_mass: float) -> PhysicalBoneSimulator3D` (creates one `PhysicalBone3D` per profile body with its shape and joint; bones on layer `RAGDOLL`, mask `WORLD | VEHICLE | PROP | RAGDOLL`).
  - `class_name Knockdown extends Node`: `enum State { STANDING, LIMP, GETTING_UP }`; `var state: State`; `signal went_limp`; `signal got_up`; `func setup(body: CharacterBase, area: TestArea) -> void`; `func knock_down(impulse: Vector3, at: Vector3) -> void`; `func hips_position() -> Vector3`; `func follow_node() -> Node3D` (tracks the hips; the camera's LIMP target).
  - `CharacterBase` gains `var knockdown: Knockdown` and this rule in `receive_hit` and `receive_impact`: if the impulse magnitude is at least `ragdoll.knockdown_impulse` and `can_be_knocked_down_by(source)` is true, call `knockdown.knock_down`; otherwise `stagger`. `receive_impact` converts relative velocity to impulse as `min(source mass, body_mass) * speed * vehicle_impulse_scale`, capped at `max_impulse`. If the source is in group `"vehicle"` it knocks down whenever the relative speed is at least `vehicle_knockdown_speed` and staggers below it; any other source follows the `knockdown_impulse` rule. `is_controllable()` is false unless the state is `STANDING` and no stagger is running.

State rules:
- `knock_down` while `STANDING` or `GETTING_UP`: disable the capsule, stop animation, start bone simulation, apply the impulse (capped at `max_impulse`) at the nearest bone, state `LIMP`, emit `went_limp`.
- `knock_down` while already `LIMP`: apply the impulse; do not reset the limp timer.
- `LIMP` ends when the hips have moved slower than `rest_speed` for `rest_time` and at least `min_limp_time` has passed, or when `max_limp_time` has passed regardless.
- Getting up: choose a stand point (the hips position dropped to the ground; if a capsule does not fit there, search outward in 0.5 m rings up to 4 m; if nothing fits, `area.nearest_safe_point`); move the body there; stop simulation; blend to the `get_up` clip or the pose blend over `get_up_time`; re-enable the capsule; state `STANDING`; emit `got_up`.
- If the hips fall below `out_of_bounds_y`, or the hips are farther than 3 m from any ground, skip to getting up at `area.nearest_safe_point`.

- [ ] **Step 1: Write the failing test** `game/test/integration/test_knockdown.gd`. Shared setup builds a `TestArea`, spawns a `CharacterBase` at the intersection, and offers `_wait_for_standing(max_s) -> float` returning the seconds waited (fails the test on timeout).

```gdscript
func test_ragdoll_has_twelve_bodies_with_total_mass() -> void:
	var bones := ch.rig.find_children("*", "PhysicalBone3D", true, false)
	assert_eq(bones.size(), 12)
	var m := 0.0
	for b in bones: m += b.mass
	assert_almost_eq(m, 80.0, 1.5)

func test_strong_hit_goes_limp_then_stands_within_cap() -> void:
	watch_signals(ch.knockdown)
	ch.receive_hit(Vector3(460, 0, 0), ch.global_position + Vector3.UP, self)
	assert_eq(ch.knockdown.state, Knockdown.State.LIMP)
	assert_signal_emitted(ch.knockdown, "went_limp")
	var waited := await _wait_for_standing(6.0 + 1.4 + 0.5)
	assert_gt(waited, 1.2)
	assert_signal_emitted(ch.knockdown, "got_up")
	assert_true(ch.is_controllable())

func test_weak_hit_only_staggers() -> void:
	ch.receive_hit(Vector3(260, 0, 0), ch.global_position + Vector3.UP, self)
	assert_eq(ch.knockdown.state, Knockdown.State.STANDING)
	assert_false(ch.is_controllable())

func test_impulse_moves_the_body() -> void:
	var start := ch.global_position
	ch.receive_hit(Vector3(900, 100, 0), start + Vector3.UP, self)
	await wait_physics_frames(120)
	assert_gt(ch.knockdown.hips_position().x - start.x, 0.8)

func test_stands_up_on_the_hill() -> void:
	ch.global_position = Vector3(0, _ground_y(0, -60) + 0.1, -60)
	ch.receive_hit(Vector3(0, 0, 600), ch.global_position + Vector3.UP, self)
	await _wait_for_standing(8.0)
	assert_almost_eq(ch.global_position.y, _ground_y(ch.global_position.x, ch.global_position.z), 0.25)

# Review Focus 3
func test_hit_again_while_limp_and_while_getting_up_still_stands() -> void:
	ch.receive_hit(Vector3(500, 0, 0), ch.global_position + Vector3.UP, self)
	await wait_physics_frames(60)
	ch.receive_hit(Vector3(0, 0, 500), ch.knockdown.hips_position(), self)
	assert_eq(ch.knockdown.state, Knockdown.State.LIMP)
	while ch.knockdown.state != Knockdown.State.GETTING_UP:
		await wait_physics_frames(1)
	ch.receive_hit(Vector3(-500, 0, 0), ch.knockdown.hips_position(), self)
	assert_eq(ch.knockdown.state, Knockdown.State.LIMP)
	await _wait_for_standing(8.0)

# Review Focus 2
func test_gets_up_beside_an_obstacle_not_inside_it() -> void:
	ch.receive_hit(Vector3(400, 0, 0), ch.global_position + Vector3.UP, self)
	await wait_physics_frames(180)
	var box := _static_box(Vector3(2.0, 1.2, 4.5))          # car-sized
	box.global_position = ch.knockdown.hips_position() + Vector3(0, 0.9, 0)
	await _wait_for_standing(8.0)
	assert_false(_capsule_overlaps(ch, box))
	assert_lt(ch.velocity.length(), 1.0)                    # not launched

# Review Focus 1
func test_out_of_bounds_returns_to_a_safe_point() -> void:
	ch.global_position = Vector3(5000, 10, 5000)            # no ground
	ch.receive_hit(Vector3(400, 0, 0), ch.global_position, self)
	await _wait_for_standing(8.0)
	var safe := area.nearest_safe_point(ch.global_position)
	assert_lt(ch.global_position.distance_to(safe), 1.0)

func test_never_stays_down_under_random_hits() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 20:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(0, 0.6), rng.randf_range(-1, 1)).normalized()
		ch.receive_hit(dir * rng.randf_range(300, 1800), ch.global_position + Vector3.UP, self)
		await _wait_for_standing(8.0)
	assert_eq(ch.knockdown.state, Knockdown.State.STANDING)
```

- [ ] **Step 2: Run it to make sure it fails.** Expected: FAIL, `Knockdown` not found.
- [ ] **Step 3: Implement `RagdollBuilder` and `Knockdown`, and wire them into `CharacterBase`.**
- [ ] **Step 4: Run the test.** Expected: PASS, 9 tests. Also re-run Task 5's files; expected PASS.
- [ ] **Step 5: Commit.**

---

### Task 8: Combat

**Files:**
- Create: `game/src/combat/attacker.gd`
- Modify: `game/src/characters/character_base.gd`, `game/src/player/player.gd`
- Test: `game/test/integration/test_combat.gd`

**Interfaces:**
- Consumes: `Tunables` sections `[shove]`, `[punch]`, `[kick]`; `receive_hit` on group `"hittable"`; `CharacterRig.play`.
- Produces: `class_name Attacker extends Node`: `enum Phase { IDLE, WINDUP, ACTIVE, RECOVERY }`; `var phase: Phase`; `var kind: StringName`; `var impulse_scale: float = 1.0`; `signal hit_landed(target: Node, impulse: Vector3)`; `func setup(owner_body: CharacterBase) -> void`; `func start(kind: StringName) -> bool` (false unless phase is `IDLE` and the owner is controllable); `func cancel() -> void`. `CharacterBase` gains `var attacker: Attacker`. `Player` calls `attacker.start(intent.attack)` when `intent.attack` is set.

Rules: at the first tick of `ACTIVE`, query a sphere of radius `reach / 2` centred `reach / 2` in front of the owner at `height`; keep bodies in group `"hittable"` within `arc / 2` of the facing direction, excluding the owner; each is hit once per attack. The impulse is `impulse * impulse_scale` along the horizontal facing direction blended toward up by `lift` (direction `normalize(forward * (1 - lift) + up * lift)`), applied at the target's position at `height` by calling `receive_hit(impulse, at, owner_body)`. The owner cannot move faster than `player.walk_speed` during `WINDUP` and `ACTIVE`. Going limp or staggering cancels the attack.

- [ ] **Step 1: Write the failing test** `game/test/integration/test_combat.gd` (setup: attacker character `a` facing -Z, victim `v` 1.0 m in front, both on flat ground):

```gdscript
func test_phases_follow_tunable_timings() -> void:
	assert_true(a.attacker.start(&"kick"))
	assert_eq(a.attacker.phase, Attacker.Phase.WINDUP)
	await wait_physics_frames(int(0.26 * 120) + 2)
	assert_eq(a.attacker.phase, Attacker.Phase.ACTIVE)
	await wait_physics_frames(int(0.10 * 120) + 2)
	assert_eq(a.attacker.phase, Attacker.Phase.RECOVERY)
	await wait_physics_frames(int(0.48 * 120) + 2)
	assert_eq(a.attacker.phase, Attacker.Phase.IDLE)

func test_cannot_start_while_busy() -> void:
	assert_true(a.attacker.start(&"punch"))
	assert_false(a.attacker.start(&"shove"))

func test_each_attack_delivers_its_impulse_and_direction() -> void:
	for spec in [[&"shove", 380.0, 0.10], [&"punch", 260.0, 0.05], [&"kick", 460.0, 0.35]]:
		_reset()
		watch_signals(a.attacker)
		a.attacker.start(spec[0])
		await wait_physics_frames(120)
		var p: Array = get_signal_parameters(a.attacker, "hit_landed")
		assert_eq(p[0], v)
		var imp: Vector3 = p[1]
		assert_almost_eq(imp.length(), spec[1], 1.0, str(spec[0]))
		assert_almost_eq(imp.normalized().y, spec[2] / Vector2(1.0 - spec[2], spec[2]).length(), 0.02)
		assert_lt(imp.z, 0.0)

func test_shove_and_kick_knock_down_but_punch_staggers() -> void:
	for spec in [[&"shove", true], [&"punch", false], [&"kick", true]]:
		_reset()
		a.attacker.start(spec[0])
		await wait_physics_frames(60)
		assert_eq(v.knockdown.state == Knockdown.State.LIMP, spec[1], str(spec[0]))

func test_misses_out_of_reach_and_out_of_arc() -> void:
	v.global_position = a.global_position + Vector3(0, 0, -3.0)
	watch_signals(a.attacker)
	a.attacker.start(&"punch")
	await wait_physics_frames(120)
	assert_signal_not_emitted(a.attacker, "hit_landed")
	v.global_position = a.global_position + Vector3(1.0, 0, 0.2)     # beside, behind the arc
	a.attacker.start(&"punch")
	await wait_physics_frames(120)
	assert_signal_not_emitted(a.attacker, "hit_landed")

func test_hits_props() -> void:
	v.queue_free()
	var can := LooseProp.make(&"trash_can")
	add_child_autofree(can)
	can.global_position = a.global_position + Vector3(0, 0.5, -1.0)
	a.attacker.start(&"kick")
	await wait_physics_frames(90)
	assert_gt(can.linear_velocity.length(), 2.0)

func test_cannot_attack_while_limp_and_limp_cancels_attack() -> void:
	a.attacker.start(&"kick")
	a.receive_hit(Vector3(600, 0, 0), a.global_position + Vector3.UP, self)
	assert_eq(a.attacker.phase, Attacker.Phase.IDLE)
	assert_false(a.attacker.start(&"punch"))
```

- [ ] **Step 2: Run it to make sure it fails.** Expected: FAIL, `Attacker` not found.
- [ ] **Step 3: Implement `Attacker` and the wiring.**
- [ ] **Step 4: Run the test.** Expected: PASS, 7 tests.
- [ ] **Step 5: Commit.**

---

### Task 9: Pedestrians

**Files:**
- Create: `game/src/npc/reaction_picker.gd`, `game/src/npc/pedestrian.gd`, `game/data/barks.json`
- Modify: `game/src/player/player.gd` (`can_be_knocked_down_by`)
- Test: `game/test/unit/test_reaction_picker.gd`, `game/test/integration/test_pedestrian.gd`

**Interfaces:**
- Consumes: `CharacterBase`, `Knockdown`, `Attacker`, `TestArea.nav_region`, `Tunables` `[npc]`.
- Produces:
  - `class_name ReactionPicker` (static): `pick(rng: RandomNumberGenerator, w_yell: float, w_back: float, w_shove: float) -> int` returning a `Pedestrian.Reaction`; all-zero weights return `YELL`.
  - `class_name Pedestrian extends CharacterBase`: `enum Reaction { YELL, BACK_AWAY, SHOVE_BACK }`; `enum Mode { ROUTE, YELLING, BACKING_AWAY, SHOVING_BACK }`; `var mode: Mode`; `var route: PackedVector3Array`; `var route_index: int`; `var rng: RandomNumberGenerator`; `var forced_reaction: int = -1` (tests set it); `var bark_label: Label3D`; `func react_to(offender: Node3D) -> void`.
  - `Player.can_be_knocked_down_by(source)` returns false when `source` is a `Pedestrian`.

Behaviour: walks its route with a `NavigationAgent3D` at `npc.walk_speed`. Whenever it is staggered, or after `got_up`, it calls `react_to(the source of the hit)`. `YELL`: face the offender, show a random line from `barks.json` on the label for `npc.bark_time`, then resume. `BACK_AWAY`: yell, move `npc.back_away_distance` directly away, then resume. `SHOVE_BACK`: if the offender is within `npc.shove_back_range`, walk to within 1.0 m, face it, and `attacker.start(&"shove")` with `impulse_scale = npc.shove_back_scale`; otherwise yell. Resuming means heading for the nearest route point. `barks.json` holds at least twelve generic placeholder lines with no real names (for example "Hey! Watch it!", "What is wrong with you?").

- [ ] **Step 1: Write the failing unit test** `game/test/unit/test_reaction_picker.gd`:

```gdscript
extends GutTest

func test_distribution_follows_weights() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var counts := [0, 0, 0]
	for i in 4000:
		counts[ReactionPicker.pick(rng, 0.5, 0.3, 0.2)] += 1
	assert_almost_eq(counts[0] / 4000.0, 0.5, 0.03)
	assert_almost_eq(counts[1] / 4000.0, 0.3, 0.03)
	assert_almost_eq(counts[2] / 4000.0, 0.2, 0.03)

func test_zero_weights_yell_and_single_weight_wins() -> void:
	var rng := RandomNumberGenerator.new()
	assert_eq(ReactionPicker.pick(rng, 0, 0, 0), Pedestrian.Reaction.YELL)
	for i in 50:
		assert_eq(ReactionPicker.pick(rng, 0, 0, 1), Pedestrian.Reaction.SHOVE_BACK)
```

- [ ] **Step 2: Run it; expected FAIL.** Then implement `ReactionPicker`; expected PASS, 2 tests.

- [ ] **Step 3: Write the failing integration test** `game/test/integration/test_pedestrian.gd`:

```gdscript
func test_follows_its_route_in_order() -> void:
	var seen := {}
	for i in 120 * 40:
		await wait_physics_frames(1)
		seen[ped.route_index] = true
		if seen.size() >= 3: break
	assert_gte(seen.size(), 3)
	assert_almost_eq(_flat_speed(ped), 1.3, 0.25)

func test_returns_to_route_after_being_moved() -> void:
	ped.global_position += Vector3(6, 0.2, 4)
	await wait_physics_frames(120 * 15)
	assert_lt(_distance_to_route(ped), 1.5)

func test_yell_shows_a_bark_then_resumes() -> void:
	ped.forced_reaction = Pedestrian.Reaction.YELL
	ped.receive_hit(Vector3(200, 0, 0), ped.global_position + Vector3.UP, player)
	await wait_physics_frames(int(0.6 * 120) + 10)
	assert_eq(ped.mode, Pedestrian.Mode.YELLING)
	assert_true(ped.bark_label.visible)
	assert_gt(ped.bark_label.text.length(), 0)
	await wait_physics_frames(int(2.5 * 120) + 30)
	assert_eq(ped.mode, Pedestrian.Mode.ROUTE)
	assert_false(ped.bark_label.visible)

func test_back_away_increases_distance() -> void:
	ped.forced_reaction = Pedestrian.Reaction.BACK_AWAY
	var d0 := ped.global_position.distance_to(player.global_position)
	ped.receive_hit(Vector3(200, 0, 0), ped.global_position + Vector3.UP, player)
	await wait_physics_frames(120 * 6)
	assert_gt(ped.global_position.distance_to(player.global_position), d0 + 3.0)

func test_shove_back_staggers_the_player_but_never_knocks_him_down() -> void:
	ped.forced_reaction = Pedestrian.Reaction.SHOVE_BACK
	Tunables.set_value(&"npc", &"shove_back_scale", 1.5)      # 570 N.s, above the knockdown line
	watch_signals(player)
	ped.receive_hit(Vector3(200, 0, 0), ped.global_position + Vector3.UP, player)
	await wait_physics_frames(120 * 8)
	assert_signal_emitted(player, "staggered")
	assert_eq(player.knockdown.state, Knockdown.State.STANDING)

func test_reacts_after_getting_up_from_a_knockdown() -> void:
	ped.forced_reaction = Pedestrian.Reaction.YELL
	ped.receive_hit(Vector3(460, 0, 0), ped.global_position + Vector3.UP, player)
	while ped.knockdown.state != Knockdown.State.STANDING:
		await wait_physics_frames(1)
	await wait_physics_frames(10)
	assert_eq(ped.mode, Pedestrian.Mode.YELLING)

func test_barks_contain_enough_lines() -> void:
	var lines: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/barks.json"))
	assert_gte(lines.size(), 12)
```

- [ ] **Step 4: Run it; expected FAIL.**
- [ ] **Step 5: Implement `Pedestrian`, `barks.json`, and the `Player` override.**
- [ ] **Step 6: Run both files.** Expected: PASS, 2 + 7 tests.
- [ ] **Step 7: Commit.**

---

### Task 10: Car physics

**Files:**
- Create: `game/src/vehicles/drive_intent.gd`, `game/src/vehicles/car/suspension_math.gd`, `tire_math.gd`, `drivetrain.gd`, `raycast_car.gd`
- Modify: `game/src/core/input_reader.gd`
- Test: `game/test/unit/test_car_math.gd`, `game/test/integration/test_raycast_car.gd`

**Interfaces:**
- Consumes: `Tunables` `[car]`, `Layers`.
- Produces:
  - `class_name DriveIntent extends RefCounted`: `var throttle: float` (0..1), `var brake: float` (0..1), `var steer: float` (-1 left .. +1 right), `var handbrake: bool`.
  - `class_name SuspensionMath` (static): `force(compression_m: float, compression_speed: float, spring: float, damper: float) -> float`, never negative.
  - `class_name TireMath` (static): `lateral(slip_rad: float, load_n: float, grip: float, peak_rad: float, slide_fraction: float) -> float` (sign opposes slip; magnitude rises linearly to `grip * load` at `peak_rad`, then falls linearly to `slide_fraction * grip * load` at `3 * peak_rad` and stays there); `clamp_circle(long_n: float, lat_n: float, max_n: float) -> Vector2`.
  - `class_name Drivetrain extends RefCounted`: `var gear: int` (-1 reverse, 1..4); `func rpm(wheel_speed: float) -> float`; `func drive_force(throttle: float, wheel_speed: float) -> float` (force at the driven wheels' contact, both wheels together); `func update_gear(wheel_speed: float, wants_reverse: bool) -> void`. Engine torque is `engine_peak_torque` from idle to 75 percent of redline, falling linearly to 60 percent of peak at redline, and zero above redline.
  - `class_name RaycastCar extends RigidBody3D`, group `"vehicle"`: `var intent: DriveIntent`; `var parked: bool = true`; `func forward_speed() -> float`; `func speed() -> float`; `func wheels_on_ground() -> int`; `func ride_height() -> float`. Layer `VEHICLE`; mask `WORLD | VEHICLE | PROP`.
  - `InputReader.read_drive() -> DriveIntent`.

Car constants (in `raycast_car.gd`): wheelbase 2.70 m, track 1.55 m, body box 4.6 x 1.25 x 1.85 m, cabin box on top, four visual cylinder wheels that spin and steer. The body is plain boxes: no downloaded car model.

Behaviour: each wheel casts a ray down from its mount by `suspension_travel + wheel_radius`. Suspension force uses `SuspensionMath` along the ground normal, plus an anti-roll force of `anti_roll * (left compression - right compression)` per axle. The front wheels steer toward `steer * lerp(steer_max, steer_min, clamp(speed / steer_speed_ref, 0, 1))` at `steer_rate`. Drive force is split by `drive_bias`. Brake force `brake_force * brake` is split by `brake_front_bias` and opposes wheel travel. `brake_reverse` held at under 1 m/s forward selects reverse and acts as throttle. Per wheel, longitudinal and lateral forces are limited to `tire_grip * load` by `clamp_circle`. The handbrake locks the rear wheels (sliding friction opposing motion) and multiplies rear lateral grip by `handbrake_rear_grip`. Drag is `drag * speed^2` and rolling resistance `rolling_resistance`, both opposing motion. The centre of mass is set `com_height` above the ground at rest. When `parked` is true all four wheels are locked, and below 0.2 m/s the body is frozen in place; setting `parked` false unfreezes it. `drunk.level` is never read here.

- [ ] **Step 1: Write the failing unit test** `game/test/unit/test_car_math.gd`:

```gdscript
extends GutTest

func test_suspension_force() -> void:
	assert_almost_eq(SuspensionMath.force(0.05, 0.0, 32000.0, 3200.0), 1600.0, 0.01)
	assert_almost_eq(SuspensionMath.force(0.05, 0.5, 32000.0, 3200.0), 3200.0, 0.01)
	assert_eq(SuspensionMath.force(0.01, -2.0, 32000.0, 3200.0), 0.0)     # never pulls down
	assert_eq(SuspensionMath.force(0.0, 0.0, 32000.0, 3200.0), 0.0)

func test_tire_lateral_curve() -> void:
	var peak := deg_to_rad(8.0)
	assert_almost_eq(TireMath.lateral(peak * 0.5, 4000.0, 1.0, peak, 0.72), -2000.0, 1.0)
	assert_almost_eq(TireMath.lateral(peak, 4000.0, 1.0, peak, 0.72), -4000.0, 1.0)
	assert_almost_eq(TireMath.lateral(peak * 3.0, 4000.0, 1.0, peak, 0.72), -2880.0, 1.0)
	assert_almost_eq(TireMath.lateral(peak * 9.0, 4000.0, 1.0, peak, 0.72), -2880.0, 1.0)
	assert_almost_eq(TireMath.lateral(-peak, 4000.0, 1.0, peak, 0.72), 4000.0, 1.0)
	assert_eq(TireMath.lateral(0.0, 4000.0, 1.0, peak, 0.72), 0.0)

func test_friction_circle() -> void:
	var f := TireMath.clamp_circle(3000.0, 4000.0, 2500.0)
	assert_almost_eq(f.length(), 2500.0, 0.01)
	assert_almost_eq(f.x / f.y, 0.75, 0.0001)
	assert_eq(TireMath.clamp_circle(300.0, 400.0, 2500.0), Vector2(300.0, 400.0))

func test_drivetrain_force_and_shifts() -> void:
	Tunables.reset_to_defaults()
	var d := Drivetrain.new()
	assert_eq(d.gear, 1)
	# first gear at low speed: 240 N.m * 3.06 * 3.4 / 0.32 m
	assert_almost_eq(d.drive_force(1.0, 3.0), 240.0 * 3.06 * 3.4 / 0.32, 5.0)
	assert_eq(d.drive_force(0.0, 3.0), 0.0)
	var speed := 0.0
	var gears := [1]
	while speed < 60.0:
		speed += 0.25
		d.update_gear(speed, false)
		if d.gear != gears[-1]: gears.append(d.gear)
	assert_eq(gears, [1, 2, 3, 4])
	assert_lte(d.rpm(60.0), 5800.0 * 1.05)
	d.update_gear(0.0, true)
	assert_eq(d.gear, -1)
	assert_lt(d.drive_force(1.0, 0.0), 0.0)
```

- [ ] **Step 2: Run it; expected FAIL.** Implement the three maths classes and `DriveIntent`. Run again; expected PASS, 4 tests.

- [ ] **Step 3: Write the failing integration test** `game/test/integration/test_raycast_car.gd`. Shared setup builds a `TestArea`, spawns a `RaycastCar` at `&"car_straight"` with `parked = false`, and offers `_drive(throttle, brake, steer, handbrake, seconds)`, `_place(t: Transform3D)` and `_respawn()` (back to `&"car_straight"`, at rest).

```gdscript
func test_settles_at_ride_height_and_stays_still() -> void:
	await wait_physics_frames(360)
	assert_eq(car.wheels_on_ground(), 4)
	var p := car.global_position
	await wait_physics_frames(600)
	assert_lt(car.global_position.distance_to(p), 0.05)
	assert_lt(car.angular_velocity.length(), 0.02)

func test_accelerates_with_weight() -> void:
	await _drive(1, 0, 0, false, 2.0)
	assert_between(car.forward_speed(), 4.0, 14.0)         # not instant
	await _drive(1, 0, 0, false, 8.0)
	assert_between(car.forward_speed(), 22.0, 45.0)

func test_top_speed_is_in_a_plausible_range() -> void:
	_place(area.spawn_point(&"car_straight"))
	await _drive(1, 0, 0, false, 40.0)                     # stays inside the 2500 m straight
	assert_between(car.forward_speed(), 35.0, 65.0)

func test_braking_takes_distance() -> void:
	await _drive(1, 0, 0, false, 6.0)
	var v0 := car.forward_speed()
	var x0 := car.global_position
	await _drive(0, 1, 0, false, 8.0)
	assert_lt(car.speed(), 0.3)
	var d := car.global_position.distance_to(x0)
	assert_between(d, v0 * v0 / (2.0 * 11.0), v0 * v0 / (2.0 * 5.0))   # 0.5 g to 1.1 g

func test_steering_turns_and_the_body_leans_outward() -> void:
	await _drive(1, 0, 0, false, 4.0)
	var yaw0 := car.rotation.y
	await _drive(0.4, 0, 1, false, 1.5)
	assert_lt(car.rotation.y, yaw0 - 0.15)                 # right turn is negative yaw
	assert_gt(absf(car.rotation.z), deg_to_rad(1.0))       # visible body roll

func test_handbrake_makes_it_rotate_more() -> void:
	var plain := await _yaw_change_after(false)
	_respawn()
	var slid := await _yaw_change_after(true)
	assert_gt(absf(slid), absf(plain) * 1.3)

func test_reverses() -> void:
	await _drive(0, 1, 0, false, 3.0)
	assert_lt(car.forward_speed(), -1.5)

func test_parked_car_holds_on_the_hill() -> void:
	_place(area.spawn_point(&"car_hill"))
	car.parked = true
	await wait_physics_frames(240)
	var p := car.global_position
	await wait_physics_frames(1200)
	assert_lt(car.global_position.distance_to(p), 0.1)

func test_climbs_the_22_percent_hill() -> void:
	_place(area.spawn_point(&"car_hill"))
	var y0 := car.global_position.y
	await _drive(1, 0, 0, false, 6.0)
	assert_gt(car.global_position.y - y0, 5.0)

func test_survives_potholes_and_curbs_at_speed() -> void:
	_place(area.spawn_point(&"car_cross"))
	for i in 120 * 5:                                       # about 60 m of the 130 m ahead
		car.intent.throttle = 0.8
		car.intent.steer = sin(i * 0.02) * 0.3
		await wait_physics_frames(1)
		assert_lt(car.angular_velocity.length(), 12.0)
		assert_lt(absf(car.linear_velocity.y), 15.0)
	assert_gt(car.global_transform.basis.y.dot(Vector3.UP), 0.3)    # not on its roof

func test_tunable_changes_apply_while_driving() -> void:
	await _drive(1, 0, 0, false, 3.0)
	var v1 := car.forward_speed()
	Tunables.set_value(&"car", &"mass", 2600.0)
	Tunables.set_value(&"car", &"engine_peak_torque", 100.0)
	await wait_physics_frames(2)
	assert_almost_eq(car.mass, 2600.0, 0.1)
	await _drive(1, 0, 0, false, 3.0)
	assert_lt(car.forward_speed() - v1, v1 * 0.5)          # gains far less than the first 3 s

func test_drunk_level_does_not_change_the_car() -> void:
	await _drive(1, 0, 0.3, false, 3.0)
	var a := car.global_position
	_respawn()
	Tunables.set_value(&"drunk", &"level", 1.0)
	await _drive(1, 0, 0.3, false, 3.0)
	assert_lt(car.global_position.distance_to(a), 0.05)
```

`_yaw_change_after(handbrake)` drives to 4 s at full throttle, then steers fully right for 1.5 s with or without the handbrake, and returns the yaw change.

- [ ] **Step 4: Run it; expected FAIL.**
- [ ] **Step 5: Implement `RaycastCar` and `InputReader.read_drive()`.** If a range in a test cannot be met with the default tunables, change the default in both `DEFAULTS` and `tunables.json`, not the test, unless the range itself contradicts "weighty and realistic"; in that case stop and report.
- [ ] **Step 6: Run both files.** Expected: PASS, 4 + 12 tests.
- [ ] **Step 7: Commit.**

---

### Task 11: Entering, leaving and following vehicles

**Files:**
- Modify: `game/src/vehicles/car/raycast_car.gd`, `game/src/player/player.gd`, `game/src/camera/camera_rig.gd`
- Test: `game/test/integration/test_vehicle_entry.gd`

**Interfaces:**
- Consumes: `Player.intent.interact`, `RaycastCar`, `CameraRig.Mode`, `Tunables` `player.interact_range`, `car.exit_max_speed`.
- Produces on `RaycastCar` (and on `Bike` in Task 13, same names): `var driver: Player = null`; `func can_enter(p: Player) -> bool`; `func enter(p: Player) -> bool`; `func can_exit() -> bool`; `func exit() -> bool`; `func exit_transform() -> Transform3D`. On `Player`: `func nearest_vehicle() -> Node3D`; `signal entered_vehicle(v: Node3D)`; `signal left_vehicle(v: Node3D)`. Each vehicle has an `Area3D` on layer `INTERACT` around its doors.

Rules: `interact` on foot enters the nearest free vehicle within `interact_range`, if the player is controllable. On entry the player's capsule and collisions are disabled, the player is parented to the seat and plays `sit`, `parked` becomes false, and the camera switches to `VEHICLE`. `interact` in a vehicle exits when `speed() <= exit_max_speed`. The exit point is the driver's side (left); if a capsule does not fit there it tries the right side, then the rear; if none fit, exit is refused. On exit the player stands at the exit point facing the car's forward, `parked` becomes true, the intent is zeroed, and the camera returns to `FOOT`. While a driver is aboard the vehicle reads `InputReader.read_drive()` unless the player's `use_input` is false.

- [ ] **Step 1: Write the failing test** `game/test/integration/test_vehicle_entry.gd`:

```gdscript
func test_enters_a_parked_car_within_range() -> void:
	_stand_beside_car(1.5)
	watch_signals(player)
	await _press_interact()
	assert_eq(player.vehicle, car)
	assert_eq(car.driver, player)
	assert_false(car.parked)
	assert_eq(rig.mode, CameraRig.Mode.VEHICLE)
	assert_signal_emitted(player, "entered_vehicle")

func test_does_not_enter_from_too_far() -> void:
	_stand_beside_car(4.0)
	await _press_interact()
	assert_null(player.vehicle)

func test_cannot_exit_above_exit_speed() -> void:
	await _enter()
	car.intent.throttle = 1.0
	await wait_physics_frames(360)
	await _press_interact()
	assert_eq(player.vehicle, car)

func test_exits_on_the_drivers_side_and_car_holds() -> void:
	await _enter()
	await _press_interact()
	assert_null(player.vehicle)
	assert_true(car.parked)
	assert_eq(rig.mode, CameraRig.Mode.FOOT)
	var local := car.to_local(player.global_position)
	assert_lt(local.x, -0.9)                                  # left of the car
	assert_true(player.is_controllable())

func test_exits_on_the_other_side_when_the_door_is_blocked() -> void:
	await _enter()
	var wall := _static_box(Vector3(0.4, 3, 8))
	wall.global_position = car.to_global(Vector3(-1.4, 1.0, 0))
	await _press_interact()
	assert_null(player.vehicle)
	assert_gt(car.to_local(player.global_position).x, 0.9)

func test_exit_on_the_hill_leaves_the_car_in_place() -> void:
	_place_car(area.spawn_point(&"car_hill"))
	await _enter()
	await _press_interact()
	var p := car.global_position
	await wait_physics_frames(1200)
	assert_lt(car.global_position.distance_to(p), 0.1)

func test_cannot_enter_while_limp() -> void:
	_stand_beside_car(1.5)
	player.receive_hit(Vector3(600, 0, 0), player.global_position, self)
	await _press_interact()
	assert_null(player.vehicle)

func test_occupied_car_refuses_a_second_driver() -> void:
	await _enter()
	var other := _spawn_second_player_beside_car(1.5)
	assert_false(car.can_enter(other))
	assert_false(car.enter(other))
	assert_eq(car.driver, player)
```

- [ ] **Step 2: Run it; expected FAIL.**
- [ ] **Step 3: Implement.**
- [ ] **Step 4: Run it.** Expected: PASS, 8 tests. Re-run Tasks 6 and 10; expected PASS.
- [ ] **Step 5: Second playable.** Extend `main.gd` to spawn the three parked cars. Tell the owner they can try driving with `bash tools/run.sh`. This is where the weighty, realistic handling first reaches them; their comments feed the `[car]` tunables before the rest is built. A courtesy checkpoint, not a gate.
- [ ] **Step 6: Commit.**

---

### Task 12: Vehicles hitting characters and props

**Files:**
- Create: `game/src/characters/impact_sensor.gd`
- Modify: `game/src/characters/character_base.gd`
- Test: `game/test/integration/test_vehicle_impacts.gd`

**Interfaces:**
- Consumes: `CharacterBase.receive_impact`, `Knockdown`, groups `"vehicle"` and `"hittable"`.
- Produces: `class_name ImpactSensor extends Area3D` (child of every `CharacterBase`; layer `HURTBOX`; mask `VEHICLE | PROP`; capsule 0.1 m larger than the body capsule). Each physics tick, for every overlapping `RigidBody3D`, it computes the body's velocity at the contact point relative to the character and calls `receive_impact(rel_velocity, at, body)` when the closing speed is at least 0.5 m/s. A vehicle's own driver is ignored. A vehicle below `ragdoll.vehicle_knockdown_speed` staggers the character and moves it out of the vehicle's path; at or above it the character is knocked down (the rule lives in `receive_impact`, Task 7). Props count only when heavier than 5 kg.

Because vehicles do not collide with character capsules (layer masks in Tasks 5 and 10), the car is not stopped by a standing person; once limp, the ragdoll bones do collide with the car.

- [ ] **Step 1: Write the failing test** `game/test/integration/test_vehicle_impacts.gd`:

```gdscript
func test_car_knocks_a_pedestrian_down_and_they_get_up() -> void:
	_put_pedestrian_ahead(20.0)
	await _drive_until_contact(1.0)
	assert_eq(ped.knockdown.state, Knockdown.State.LIMP)
	assert_gt(car.forward_speed(), 4.0)
	await _wait_for_standing(ped, 9.0)
	assert_true(ped.is_controllable())

func test_car_is_not_stopped_dead_by_a_person() -> void:
	_put_pedestrian_ahead(25.0)
	await _drive_until_contact(1.0)
	var v := car.forward_speed()
	await wait_physics_frames(60)
	assert_gt(car.forward_speed(), v * 0.7)

func test_creeping_car_only_nudges() -> void:
	_put_pedestrian_ahead(3.0)
	for i in 480:
		car.intent.throttle = 0.12 if car.forward_speed() < 1.5 else 0.0
		await wait_physics_frames(1)
	assert_eq(ped.knockdown.state, Knockdown.State.STANDING)
	assert_gt(absf(car.to_local(ped.global_position).x), 0.9)    # pushed aside

func test_car_knocks_the_player_down_and_he_gets_up() -> void:
	player.global_position = car.global_position + (-car.global_transform.basis.z) * 20.0
	await _drive_until_contact(1.0)
	assert_eq(player.knockdown.state, Knockdown.State.LIMP)
	assert_false(player.is_controllable())
	assert_eq(rig.mode, CameraRig.Mode.LIMP)
	await _wait_for_standing(player, 9.0)
	assert_eq(rig.mode, CameraRig.Mode.FOOT)

func test_driver_is_not_hit_by_his_own_car() -> void:
	await _enter()
	car.intent.throttle = 1.0
	await wait_physics_frames(600)
	assert_eq(player.knockdown.state, Knockdown.State.STANDING)
	assert_eq(player.vehicle, car)

func test_car_scatters_props() -> void:
	var cones := _line_of_cones_ahead(5, 15.0)
	await _drive(1, 0, 0, false, 5.0)
	var moved := 0
	for c in cones:
		if c.global_position.distance_to(c.get_meta("start")) > 1.0: moved += 1
	assert_gte(moved, 4)

func test_rolling_trash_can_staggers_a_pedestrian_without_knockdown() -> void:
	var can := LooseProp.make(&"trash_can")
	area.add_child(can)
	can.global_position = ped.global_position + Vector3(3, 0.6, 0)
	can.linear_velocity = Vector3(-6, 0, 0)
	watch_signals(ped)
	await wait_physics_frames(120)
	assert_signal_emitted(ped, "staggered")
	assert_eq(ped.knockdown.state, Knockdown.State.STANDING)
```

- [ ] **Step 2: Run it; expected FAIL.**
- [ ] **Step 3: Implement `ImpactSensor`, add it in `CharacterBase`, and have the camera rig switch to `LIMP` on the player's `went_limp` and back on `got_up`.**
- [ ] **Step 4: Run it.** Expected: PASS, 7 tests. Re-run Tasks 7 to 11; expected PASS.
- [ ] **Step 5: Commit.**

---

### Task 13: Bike

**Files:**
- Create: `game/src/vehicles/bike/bike.gd`
- Test: `game/test/integration/test_bike.gd`

**Interfaces:**
- Consumes: `DriveIntent`, `SuspensionMath`, the enter/exit names from Task 11, `Player.receive_hit`, `Tunables` `[bike]`.
- Produces: `class_name Bike extends RigidBody3D`, group `"vehicle"`: the same `intent`, `driver`, `parked`, `can_enter`, `enter`, `can_exit`, `exit`, `exit_transform`, `forward_speed`, `speed` as `RaycastCar`; `signal crashed(velocity: Vector3)`.

Behaviour: two raycast wheels (radius 0.34 m, wheelbase 1.05 m). The body's roll and pitch are held upright by an angular constraint, so it cannot tip physically; lean is visual only, up to `lean_max` in proportion to lateral acceleration. `throttle` applies `pedal_force` at the rear wheel until `top_speed`; gravity does the rest downhill, with no cap when coasting. `brake` applies `brake_force`. Steering angle is `steer * steer_max`, reduced with speed the same way as the car using `steer_speed_ref` of 9 m/s. While ridden its mass is `bike.mass + ragdoll.body_mass`. Parked, it stands frozen upright. The rider plays `ride`. A crash happens when the bike's speed changes by at least `crash_speed_change` within 0.1 s: emit `crashed`, eject the rider with `receive_hit` carrying `body_mass * (velocity before the crash)`, from a source that is not a pedestrian, then park the bike. Exit is allowed at any speed up to `car.exit_max_speed`, like the car.

- [ ] **Step 1: Write the failing test** `game/test/integration/test_bike.gd`:

```gdscript
func test_mount_pedal_and_reach_top_speed() -> void:
	await _mount()
	assert_eq(player.vehicle, bike)
	await _ride(1, 0, 0, 8.0)
	assert_almost_eq(bike.forward_speed(), 9.0, 0.8)

func test_steers() -> void:
	await _mount()
	await _ride(1, 0, 0, 3.0)
	var yaw0 := bike.rotation.y
	await _ride(1, 0, 1, 1.5)
	assert_lt(bike.rotation.y, yaw0 - 0.3)

func test_stays_upright_while_ridden_and_while_parked() -> void:
	await _mount()
	await _ride(1, 0, 0.6, 4.0)
	assert_gt(bike.global_transform.basis.y.dot(Vector3.UP), 0.98)
	await _dismount_when_slow()
	await wait_physics_frames(600)
	assert_gt(bike.global_transform.basis.y.dot(Vector3.UP), 0.98)

func test_coasts_downhill_faster_than_pedalling_speed() -> void:
	_place_bike_at_hill_top_facing_down()
	await _mount()
	await _ride(0, 0, 0, 9.0)
	assert_gt(bike.forward_speed(), 9.5)

func test_brakes_to_a_stop() -> void:
	await _mount()
	await _ride(1, 0, 0, 5.0)
	await _ride(0, 1, 0, 5.0)
	assert_lt(bike.speed(), 0.3)

func test_crash_throws_the_rider_who_gets_up() -> void:
	await _mount()
	var wall := _static_box(Vector3(8, 3, 0.5))
	wall.global_position = bike.global_position + (-bike.global_transform.basis.z) * 25.0 + Vector3.UP
	watch_signals(bike)
	await _ride(1, 0, 0, 6.0)
	assert_signal_emitted(bike, "crashed")
	assert_null(player.vehicle)
	assert_eq(player.knockdown.state, Knockdown.State.LIMP)
	await _wait_for_standing(player, 9.0)

func test_dismount_leaves_the_player_standing_beside_it() -> void:
	await _mount()
	await _dismount_when_slow()
	assert_null(player.vehicle)
	assert_true(player.is_controllable())
	assert_between(player.global_position.distance_to(bike.global_position), 0.5, 2.0)
```

- [ ] **Step 2: Run it; expected FAIL.**
- [ ] **Step 3: Implement `Bike`.** The frame is plain boxes and cylinders; no downloaded model.
- [ ] **Step 4: Run it.** Expected: PASS, 7 tests.
- [ ] **Step 5: Commit.**

---

### Task 14: Tuning panel, pause, debug readout, focus guard

**Files:**
- Create: `game/src/ui/tuning_panel.gd`, `game/src/ui/pause_menu.gd`, `game/src/ui/debug_hud.gd`, `game/src/core/focus_guard.gd`
- Modify: `game/src/core/input_reader.gd`
- Test: `game/test/integration/test_ui.gd`

**Interfaces:**
- Consumes: `Tunables` (`sections`, `keys`, `spec`, `set_value`, `save`, `reset_to_defaults`, `changed`), the `pause` and `toggle_tuning_panel` actions.
- Produces:
  - `class_name TuningPanel extends Control`: `func open() -> void`, `func close() -> void`, `func is_open() -> bool`, `func slider_for(section: StringName, key: StringName) -> Range`, `var save_button: Button`, `var reset_button: Button`, `var drunk_slider: Range`.
  - `class_name PauseMenu extends Control`: `func open()`, `func close()`, `func is_open() -> bool`, `var resume_button: Button`, `var quit_button: Button`.
  - `class_name DebugHud extends Control`: `var text: String` showing speed in mph, frames per second, ground slope in percent, gear, and drunk level.
  - `class_name FocusGuard extends Node`: `static var input_blocked: bool`; `func refresh() -> void`. `InputReader.read_player()` and `read_drive()` return empty intents while `input_blocked` is true.

Rules: the panel is a right-hand column, one collapsible group per section, one labelled slider per key showing the value and unit, built from `Tunables` at open. The drunk slider is pinned at the top. Moving a slider calls `Tunables.set_value` immediately. Save writes the file; Reset restores defaults and refreshes every slider. The game keeps running while the panel is open. The pause menu stops the tree. The mouse is captured during play and visible whenever the panel or the pause menu is open. `FocusGuard.input_blocked` is true while the panel or pause menu is open or the window is unfocused; on becoming true it calls `Input.action_release` for every gameplay action. A joypad disconnect also triggers that release.

- [ ] **Step 1: Write the failing test** `game/test/integration/test_ui.gd`:

```gdscript
func test_panel_has_a_slider_for_every_tunable() -> void:
	panel.open()
	for s in Tunables.sections():
		for k in Tunables.keys(s):
			var sl := panel.slider_for(s, k)
			assert_not_null(sl, "%s.%s" % [s, k])
			var sp := Tunables.spec(s, k)
			assert_almost_eq(sl.min_value, sp["min"], 0.0001)
			assert_almost_eq(sl.max_value, sp["max"], 0.0001)
			assert_almost_eq(sl.value, sp["value"], 0.0001)

func test_slider_changes_take_effect_live() -> void:
	panel.open()
	panel.slider_for(&"player", &"run_speed").value = 7.0
	assert_almost_eq(Tunables.f(&"player", &"run_speed"), 7.0, 0.0001)
	panel.drunk_slider.value = 0.8
	assert_almost_eq(Tunables.f(&"drunk", &"level"), 0.8, 0.0001)

func test_reset_restores_defaults_and_refreshes_sliders() -> void:
	panel.open()
	panel.slider_for(&"car", &"mass").value = 2000.0
	panel.reset_button.pressed.emit()
	assert_almost_eq(Tunables.f(&"car", &"mass"), 1450.0, 0.0001)
	assert_almost_eq(panel.slider_for(&"car", &"mass").value, 1450.0, 0.0001)

func test_toggle_action_opens_and_closes() -> void:
	_tap(&"toggle_tuning_panel")
	await wait_process_frames(2)
	assert_true(panel.is_open())
	_tap(&"toggle_tuning_panel")
	await wait_process_frames(2)
	assert_false(panel.is_open())

func test_pause_stops_and_resume_restarts_the_tree() -> void:
	_tap(&"pause")
	await wait_process_frames(2)
	assert_true(get_tree().paused)
	pause_menu.resume_button.pressed.emit()
	assert_false(get_tree().paused)

# Review Focus 5
func test_opening_the_panel_releases_held_input() -> void:
	Input.action_press(&"accelerate")
	Input.action_press(&"move_forward")
	panel.open()
	guard.refresh()
	assert_true(FocusGuard.input_blocked)
	assert_false(Input.is_action_pressed(&"accelerate"))
	assert_eq(InputReader.read_drive().throttle, 0.0)
	assert_eq(InputReader.read_player().move, Vector2.ZERO)

func test_focus_loss_blocks_input_and_focus_return_restores_mouse_capture() -> void:
	Input.action_press(&"accelerate")
	guard.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	assert_true(FocusGuard.input_blocked)
	assert_false(Input.is_action_pressed(&"accelerate"))
	guard.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	assert_false(FocusGuard.input_blocked)
	assert_eq(guard.wanted_mouse_mode(), Input.MOUSE_MODE_CAPTURED)

func test_gamepad_disconnect_releases_input() -> void:
	Input.action_press(&"accelerate")
	guard._on_joy_connection_changed(0, false)
	assert_false(Input.is_action_pressed(&"accelerate"))
```

`FocusGuard.wanted_mouse_mode() -> Input.MouseMode` is part of its interface (the mode it would set; headless runs cannot capture a real mouse).

- [ ] **Step 2: Run it; expected FAIL.**
- [ ] **Step 3: Implement the four scripts and the `InputReader` gate.**
- [ ] **Step 4: Run it.** Expected: PASS, 8 tests.
- [ ] **Step 5: Commit.**

---

### Task 15: Assemble the game and see it

**Files:**
- Modify: `game/src/main.gd`, `game/project.godot` (autoload `ShotRunner`)
- Create: `game/src/tools/shot_runner.gd`, `tools/shots.sh`
- Test: `game/test/integration/test_main_scene.gd`

**Interfaces:**
- Consumes: everything above.
- Produces: `main.gd` members `area: TestArea`, `player: Player`, `camera_rig: CameraRig`, `cars: Array[RaycastCar]`, `bike: Bike`, `pedestrians: Array[Pedestrian]`, `tuning_panel`, `pause_menu`, `debug_hud`; `func respawn_all() -> void` (bound to the `respawn` action: stands the player at the player spawn, out of any vehicle, and returns the three cars and the bike to their spawn points, upright and parked). `ShotRunner` autoload: does nothing unless the command line has `--shots=<scenario>` after `--`; then it sets `player.use_input = false`, drives intents on a timeline, never captures the mouse (these windows open on the owner's desktop), saves PNGs named `<scenario>_<nn>.png` and `perf_<scenario>.json` (`avg_ms`, `p95_ms`, `max_ms`, `frames`, `adapter` from `RenderingServer.get_video_adapter_name()`) into `<repo>/artifacts/`, and quits with exit code 0, or 1 if any error was logged.

`main.gd` spawns: the player at `&"player"`; three cars at `&"car_hill"`, `&"car_cross"`, `&"car_straight"`, all parked; the bike at `&"bike"`; six pedestrians, three per route, evenly spaced; a directional light, sky and ambient light; the camera rig; the three UI nodes; the focus guard.

Scenarios: `overview` (four fixed cameras: intersection, hill from below, straight, ramps); `walk` (walk, run, jump, climb the steps); `fight` (approach a pedestrian, shove; frames at 0, 0.5, 1.5 and 5 s; then punch another and kick a trash can); `drive` (enter the hill car, drive down, turn onto the cross street, handbrake turn, park, exit); `impact` (drive into a pedestrian at about 10 m/s; frames before, at, and 6 s after); `bike` (mount, ride down the hill, crash into a house); `drunk` (drunk level 1, walk 8 s); `perf` (drive the length of the cross street with all six pedestrians visible for 600 frames, vsync off). `tools/shots.sh <scenario>` runs the windowed executable with `--path game --resolution 1920x1080 --disable-vsync -- --shots=<scenario>`.

- [ ] **Step 1: Write the failing test** `game/test/integration/test_main_scene.gd`:

```gdscript
func test_main_scene_spawns_everything() -> void:
	var main = load("res://main.tscn").instantiate()
	add_child_autofree(main)
	await wait_physics_frames(240)
	assert_not_null(main.player)
	assert_eq(main.cars.size(), 3)
	assert_not_null(main.bike)
	assert_eq(main.pedestrians.size(), 6)
	for c in main.cars: assert_true(c.parked)
	assert_eq(main.camera_rig.target, main.player)

func test_ten_simulated_seconds_log_no_errors_and_nobody_is_down() -> void:
	var main = load("res://main.tscn").instantiate()
	add_child_autofree(main)
	await wait_physics_frames(1200)
	# no engine errors during these ten seconds: see the note under this block
	for p in main.pedestrians:
		assert_eq(p.knockdown.state, Knockdown.State.STANDING)
	assert_true(main.player.is_on_floor())

func test_respawn_returns_the_player_and_vehicles() -> void:
	var main = load("res://main.tscn").instantiate()
	add_child_autofree(main)
	await wait_physics_frames(60)
	main.player.global_position += Vector3(40, 0, 0)
	main.cars[0].global_position += Vector3(0, 30, 0)
	main.cars[0].rotate_z(PI)
	main.respawn_all()
	await wait_physics_frames(240)
	assert_lt(main.player.global_position.distance_to(main.area.spawn_point(&"player").origin), 0.5)
	assert_lt(main.cars[0].global_position.distance_to(main.area.spawn_point(&"car_hill").origin), 1.0)
	assert_gt(main.cars[0].global_transform.basis.y.dot(Vector3.UP), 0.9)
	assert_true(main.cars[0].parked)
```

Engine errors: read GUT 9.7.1's documentation on error tracking in `addons/gut` and use its mechanism so that any `push_error` or engine error logged during this test fails it. If the version fails tests on unexpected errors by default, the comment line needs no code.

- [ ] **Step 2: Run it; expected FAIL.** Implement `main.gd`. Run it; expected PASS, 3 tests.

- [ ] **Step 3: Full suite.**

Run: `bash tools/test.sh`
Expected: PASS, all tests from Tasks 1 to 15, exit code 0.

- [ ] **Step 4: Implement `ShotRunner` and `tools/shots.sh`.**

- [ ] **Step 5: Look at it.** Run each scenario and read the PNGs:

Run: `for s in overview walk fight drive impact bike drunk perf; do bash tools/shots.sh $s || echo "FAILED $s"; done`
Expected: no `FAILED` line; PNGs and `perf_*.json` in `artifacts/`.

Check by eye, and fix what fails before going on: the street, hill, steps, straight and ramps are visible and labelled; the character stands on the ground with its feet on the surface and animates; a shoved pedestrian is visibly limp on the ground and standing again in the 5 s frame; the car sits level on its wheels on the hill; the camera is never inside a wall or a body; nothing is black, pink or missing.

- [ ] **Step 6: Frame time.** Read `artifacts/perf_perf.json`.
Expected: `adapter` names the NVIDIA card, not the Intel one (the machine has both; a number from the Intel adapter is meaningless), and `p95_ms` is at or below 16.7. Record the numbers for Task 16. If it is above, profile and fix before continuing.

- [ ] **Step 7: Commit.**

---

### Task 16: Measurements, the Stage 2 record, and the owner's playtest

**Files:**
- Create: `game/src/tools/measure.gd`, `docs/stage1-metrics.md`, `docs/stage1-playtest.md`
- Modify: `game/data/tunables.json` and `DEFAULTS` (only after the owner's tuning)

**Interfaces:**
- Consumes: `TestArea.ramp_base`, `RAMP_GRADES`, `STRAIGHT_LANES`, the car, the bike, the player, `ShotRunner`'s command-line convention.
- Produces: `measure.gd`, run through `tools/shots.sh measure`, writing `artifacts/metrics.json` with: `walk_speed`, `run_speed`, `car_top_speed`, `car_0_to_60mph_s`, `car_60mph_to_0_m`, `car_max_grade_climb_pct` (steepest ramp climbed from a standing start), `car_max_grade_hold_pct` (steepest ramp held when parked), `player_max_grade_walk_pct`, `bike_top_speed_flat`, `car_width_m`, and for each lane width in `STRAIGHT_LANES` the lateral clearance left when the car drives its centre line at 30 m/s.

- [ ] **Step 1: Implement `measure.gd`** and run it.

Run: `bash tools/shots.sh measure`
Expected: `artifacts/metrics.json` exists with every key above holding a finite number.

- [ ] **Step 2: Write `docs/stage1-playtest.md`.** A checklist the owner follows, one line per item in spec B2, each with the keyboard and gamepad control, plus: how to start the game (`bash tools/run.sh`), how to open the tuning panel, what each section of the panel changes in plain words, and how to save. End with three questions: does walking feel right, does fighting feel right, does driving feel right, each with room for "what would you change".

- [ ] **Step 3: Owner playtest.** Ask the owner to play for ten minutes with keyboard and with a gamepad and answer the checklist. This is the gate for spec B6. Apply their tuning changes through the panel or `tunables.json`; anything the tunables cannot reach becomes a named follow-up task. Repeat until the owner says walking, fighting and driving feel good.

- [ ] **Step 4: Freeze the numbers.** Copy the tuned values into `DEFAULTS`, re-run `bash tools/shots.sh measure` and `bash tools/test.sh`. If a test range from Task 10 or 13 no longer holds because the owner tuned past it, widen the range in the test to include the owner's value and say so in the commit message.

- [ ] **Step 5: Write `docs/stage1-metrics.md`** with these sections:
  - **Settled speeds:** every value from `metrics.json`, in m/s and mph.
  - **Tuned values:** every tunable that differs from this plan's defaults, old and new.
  - **Street proposals for Stage 2** (derived, not judged by feel): lane width, the narrowest of `STRAIGHT_LANES` that leaves at least 0.5 m clearance each side at 30 m/s; sidewalk width, 1.8 m unless two characters side by side (0.64 m each plus 0.5 m) do not fit; block length on foot, `run_speed * 20 s`; block length by car, a length driven in 6 to 8 s at 13 m/s (30 mph); steepest street grade, 5 points below the lower of `car_max_grade_climb_pct` and `player_max_grade_walk_pct`.
  - **Drive-time arithmetic:** metres of road per minute at the car's cruising speeds, for Stage 2's Downtown-to-Highland-Park and suburb targets.
  - **Camera distances** as tuned.
  - **Frame times** from Task 15 and what they imply for the mid-range target.
  - **Animation gaps** and the owner's decision from Task 4.
  - **Known issues and follow-ups.**

- [ ] **Step 6: Final check against spec B6.** Tick each "Done when" line with its evidence (test name, screenshot file, or the owner's words).

- [ ] **Step 7: Commit.**
