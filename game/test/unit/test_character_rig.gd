extends GutTest

const MAP_PATH := "res://data/animation_map.json"
const PROFILE_PATH := "res://data/ragdoll_profile.json"

var rig: CharacterRig

func before_each() -> void:
	Tunables.reset_to_defaults()
	rig = load("res://src/characters/character_rig.tscn").instantiate()
	add_child_autofree(rig)

func after_each() -> void:
	Tunables.reset_to_defaults()

## A bone's position in the rig's own space.
func _bone(bone: String) -> Vector3:
	var in_world: Transform3D = rig.skeleton.global_transform * rig.skeleton.get_bone_global_pose(rig.skeleton.find_bone(bone))
	return rig.global_transform.affine_inverse() * in_world.origin

## Runs `seconds` of ticks, calling set_locomotion each tick like a character controller does.
func _move_for(seconds: float, speed: float) -> void:
	for i in roundi(seconds * Engine.physics_ticks_per_second):
		rig.set_locomotion(speed)
		await get_tree().physics_frame  # wait_physics_frames(1) waits longer than one tick

func _profile_bodies() -> Array:
	return JSON.parse_string(FileAccess.get_file_as_string(PROFILE_PATH))["bodies"]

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
	assert_false(rig.has_clip(&"no_such_key"))
	assert_eq(rig.clip_length(&"no_such_key"), 0.0)

func test_map_names_no_weapon_or_death_clip() -> void:
	var map: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH))
	assert_eq(map.size(), CharacterRig.KEYS.size())
	for key: String in map:
		for word: String in ["Pistol", "Sword", "Spell", "Shield", "Death"]:
			assert_false(map[key]["clip"].contains(word), "%s uses %s" % [key, map[key]["clip"]])

func test_stands_on_the_ground_facing_forward() -> void:
	await _move_for(0.1, 0.0)
	assert_between(_bone("ball_l").y, 0.0, 0.05)
	assert_gt(_bone("Head").y, 1.4)
	assert_lt(_bone("ball_l").z, _bone("foot_l").z - 0.05, "toes point to -Z")
	assert_lt(_bone("hand_r").y, 1.1, "arms hang down, not the T-pose")

func test_faster_locomotion_takes_longer_steps() -> void:
	var spans: Array[float] = []
	for speed: float in [0.0, 1.5, 5.0]:
		await _move_for(0.3, speed)
		var lo := INF
		var hi := -INF
		for i in 150:
			await _move_for(1.0 / 120.0, speed)
			lo = minf(lo, _bone("ball_l").z)
			hi = maxf(hi, _bone("ball_l").z)
		spans.append(hi - lo)
	assert_lt(spans[0], 0.05)
	assert_between(spans[1], 0.6, 0.9)
	assert_gt(spans[2], 1.2)

func test_planted_foot_moves_back_at_the_travel_speed() -> void:
	for speed: float in [1.5, 5.0]:
		await _move_for(0.3, speed)
		var stance: Array[float] = []
		var before := _bone("ball_l")
		for i in 300:
			await _move_for(1.0 / 120.0, speed)
			var now := _bone("ball_l")
			if now.y < 0.03 and before.y < 0.03:
				stance.append((now.z - before.z) * 120.0)
			before = now
		stance.sort()
		assert_almost_eq(stance[stance.size() / 2], speed, speed * 0.1)

func test_locomotion_follows_a_changed_tunable() -> void:
	Tunables.set_value(&"player", &"run_speed", 3.0)
	var top := 0.0
	await _move_for(0.3, 3.0)
	for i in 150:
		await _move_for(1.0 / 120.0, 3.0)
		top = maxf(top, _bone("ball_l").y)
	assert_gt(top, 0.3, "3 m/s is a full run once run_speed is 3")

func test_attack_plays_through_locomotion_calls_then_returns() -> void:
	await _move_for(0.2, 0.0)
	var rest := _bone("hand_r").z
	for key: StringName in [&"punch", &"shove", &"kick"]:
		rig.play(key)
		var reach := INF
		for i in ceili(rig.clip_length(key) * 120.0):
			await _move_for(1.0 / 120.0, 0.0)
			reach = minf(reach, _bone("hand_r").z)
		assert_lt(reach, rest - 0.35, "%s reaches forward" % key)
		await _move_for(0.3, 0.0)
		assert_almost_eq(_bone("hand_r").z, rest, 0.05, "%s returns to idle" % key)

func test_replaying_an_attack_restarts_it() -> void:
	for n in 2:
		rig.play(&"punch")
		var reach := INF
		for i in 40:
			await _move_for(1.0 / 120.0, 0.0)
			reach = minf(reach, _bone("hand_r").z)
		assert_lt(reach, -0.5, "punch %d" % n)

func test_timed_keys_last_as_long_as_their_tunables() -> void:
	assert_almost_eq(rig.clip_length(&"kick"), 0.26 + 0.10 + 0.48, 0.001)
	assert_almost_eq(rig.clip_length(&"punch"), 0.14 + 0.08 + 0.30, 0.001)
	Tunables.set_value(&"punch", &"windup", 0.5)
	assert_almost_eq(rig.clip_length(&"punch"), 0.88, 0.001)

func test_held_keys_stay_until_idle_is_played() -> void:
	await _move_for(0.1, 0.0)
	var standing := _bone("pelvis").y
	rig.play(&"lay")
	await _move_for(3.0, 0.0)
	assert_lt(_bone("Head").y, 0.3, "lying down")
	assert_lt(_bone("pelvis").y, 0.3)
	rig.play(&"get_up")
	await _move_for(rig.clip_length(&"get_up") + 0.3, 0.0)
	assert_almost_eq(_bone("pelvis").y, standing, 0.03)
	for key: StringName in [&"sit", &"ride"]:
		rig.play(key)
		await _move_for(3.0, 0.0)
		assert_lt(_bone("pelvis").y, standing - 0.2, "%s holds" % key)
		rig.play(&"idle")
		await _move_for(0.3, 0.0)
		assert_almost_eq(_bone("pelvis").y, standing, 0.03)

func test_profile_joints_and_parents() -> void:
	var seen: Array[String] = [""]
	for body: Dictionary in _profile_bodies():
		var part: String = body["name"]
		var expected := "cone"
		if part == "hips":
			expected = "none"
		elif part.begins_with("forearm") or part.begins_with("shin"):
			expected = "hinge"
		assert_eq(body["joint"], expected, part)
		assert_has(seen, body["parent"], "%s comes after its parent" % part)
		assert_gte(body["length"], body["radius"] * 2.0, part)
		seen.append(part)

## Capsules run from the bone origin along the bone's +Y; `length` includes both caps.
func test_profile_capsules_do_not_overlap_at_rest() -> void:
	var bodies := _profile_bodies()
	for pose: String in ["bind", "idle"]:
		if pose == "idle":
			await _move_for(0.1, 0.0)
		var ends: Array[PackedVector3Array] = []
		for body: Dictionary in bodies:
			var bone := rig.skeleton.find_bone(body["bone"])
			var at: Transform3D = rig.skeleton.get_bone_global_rest(bone) if pose == "bind" else rig.skeleton.get_bone_global_pose(bone)
			ends.append(PackedVector3Array([
				at * Vector3(0, body["radius"], 0), at * Vector3(0, body["length"] - body["radius"], 0)]))
		for i in bodies.size():
			for j in range(i + 1, bodies.size()):
				if bodies[j]["parent"] == bodies[i]["name"]:
					continue
				var near: PackedVector3Array = Geometry3D.get_closest_points_between_segments(ends[i][0], ends[i][1], ends[j][0], ends[j][1])
				var gap: float = near[0].distance_to(near[1]) - bodies[i]["radius"] - bodies[j]["radius"]
				assert_gt(gap, 0.0, "%s and %s overlap in %s" % [bodies[i]["name"], bodies[j]["name"], pose])
