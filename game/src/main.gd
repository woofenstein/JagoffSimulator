extends Node3D
## Builds the test area and puts the player, the camera and the daylight in it.

var area: TestArea
var player: Player
var camera_rig: CameraRig


func _ready() -> void:
	_add_daylight()
	area = TestArea.new()
	add_child(area)
	area.build()
	player = Player.new()
	player.transform = area.spawn_point(&"player")
	add_child(player)
	camera_rig = CameraRig.new()
	add_child(camera_rig)
	camera_rig.target = player
	# TEMPORARY, with _unhandled_key_input() below: Task 15 replaces both with the focus guard
	# and the pause menu.
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


## TEMPORARY, see _ready(). Esc only: the `pause` action would also quit on a gamepad's Start.
func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_pressed() and (event as InputEventKey).keycode == KEY_ESCAPE:
		get_tree().quit()


func _add_daylight() -> void:
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.shadow_enabled = true
	add_child(sun)
	var sky := Sky.new()
	sky.sky_material = ProceduralSkyMaterial.new()
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
