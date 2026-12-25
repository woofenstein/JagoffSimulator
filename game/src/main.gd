extends Node3D
## Builds the test area and puts the player, the cars, the pedestrians, the camera and the
## daylight in it.

## The route point the pedestrians start at: on both routes, one near the player.
const PEDESTRIAN_START := 3
const CAR_SPAWNS: Array[StringName] = [&"car_hill", &"car_cross", &"car_straight"]

var area: TestArea
var player: Player
## Parked, one at each of `CAR_SPAWNS`.
var cars: Array[RaycastCar] = []
var pedestrians: Array[Pedestrian] = []
var camera_rig: CameraRig


func _ready() -> void:
	_add_daylight()
	area = TestArea.new()
	add_child(area)
	area.build()
	player = Player.new()
	player.transform = area.spawn_point(&"player")
	add_child(player)
	_add_cars()
	_add_pedestrians()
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


func _add_cars() -> void:
	for spawn in CAR_SPAWNS:
		var car := RaycastCar.new()
		add_child(car)
		car.place(area.spawn_point(spawn))
		cars.append(car)


## TEMPORARY: one on each route, until Task 15 assembles the scene.
func _add_pedestrians() -> void:
	for route in area.pedestrian_routes():
		var ped := Pedestrian.new()
		ped.route = route
		ped.route_index = PEDESTRIAN_START
		ped.position = route[PEDESTRIAN_START]
		add_child(ped)
		pedestrians.append(ped)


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
