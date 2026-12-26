extends Node3D
## The playable scene: builds the test area, puts everyone and everything in it, and puts them
## back when the player asks for it or when they have left the area.

const CAR_SPAWNS: Array[StringName] = [&"car_hill", &"car_cross", &"car_straight"]
const PEDESTRIANS_PER_ROUTE := 3
## How far along its route the first pedestrian starts, as a share of the gap to the next. The
## routes go out and come back beside themselves: from the very first point, two would start
## next to each other.
const FIRST_PEDESTRIAN := 0.25
## A vehicle nearer than this (m) to another's spawn stands in its place. More than a car's length.
const VEHICLE_GAP := 5.0

var area: TestArea
var player: Player
## Parked, one at each of `CAR_SPAWNS`.
var cars: Array[RaycastCar] = []
var bike: Bike
## In the order of the routes, `PEDESTRIANS_PER_ROUTE` on each.
var pedestrians: Array[Pedestrian] = []
var camera_rig: CameraRig
var tuning_panel: TuningPanel
var pause_menu: PauseMenu
var debug_hud: DebugHud

## Where every vehicle is parked, on the surface.
var _vehicle_spawns: Dictionary[Vehicle, Transform3D] = {}
## Where each pedestrian starts and the point of his route he sets off for, in the order of
## `pedestrians`.
var _pedestrian_spawns: Array[Transform3D] = []
var _pedestrian_first_points: Array[int] = []


func _ready() -> void:
	_add_daylight()
	area = TestArea.new()
	add_child(area)
	area.build()
	player = Player.new()
	player.transform = area.spawn_point(&"player")
	add_child(player)
	for spawn in CAR_SPAWNS:
		var car := RaycastCar.new()
		cars.append(car)
		_add_vehicle(car, spawn)
	bike = Bike.new()
	_add_vehicle(bike, &"bike")
	_add_pedestrians()
	camera_rig = CameraRig.new()
	add_child(camera_rig)
	camera_rig.target = player
	_add_ui()


func _physics_process(_delta: float) -> void:
	if player.use_input and InputReader.read_respawn():
		respawn_all()
	_bring_back_what_left()


## Everything as it was at the start: the player standing at his spawn, out of any vehicle, the
## vehicles parked, the loose props and the pedestrians where they began.
func respawn_all() -> void:
	# He is part of the vehicle he is in, so he gets out before it is moved.
	_empty(player.vehicle as Vehicle)
	for vehicle in _vehicle_spawns:
		_park(vehicle, _vehicle_spawns[vehicle])
	for prop in area.props:
		prop.put_back()
	for i in pedestrians.size():
		pedestrians[i].put_back(_pedestrian_spawns[i])
		pedestrians[i].route_index = _pedestrian_first_points[i]
	player.put_back(area.spawn_point(&"player"))


# --- What leaves the area

## Vehicles go back to their spawns, props to where they belong and people to the nearest place to
## stand. Someone limp or getting up is left to his `Knockdown`, which sees to it that he stands
## again wherever he falls: if that is still outside, he is brought back then.
func _bring_back_what_left() -> void:
	for vehicle in _vehicle_spawns:
		if not area.contains(vehicle.global_position):
			var had_driver := _empty(vehicle)
			_park(vehicle, _free_place(vehicle))
			if had_driver:
				# Beside whatever stands on his spawn, not inside it.
				player.put_back(area.spawn_point(&"player"))
	for prop in area.props:
		if not area.contains(prop.global_position) and prop.is_home_free():
			prop.put_back()
	_bring_back(player)
	for ped in pedestrians:
		_bring_back(ped)


func _bring_back(who: CharacterBase) -> void:
	if who.knockdown.state == Knockdown.State.STANDING and not who.is_riding() \
			and not area.contains(who.global_position):
		who.put_back(Transform3D(Basis(Vector3.UP, who.facing_yaw), area.nearest_safe_point(who.global_position)))


## Gets the driver of `vehicle` out and stands him at the player's spawn, whatever is there: put
## him back properly once the vehicles are where they are going. True if there was a driver.
func _empty(vehicle: Vehicle) -> bool:
	if vehicle == null or not is_instance_valid(vehicle.driver):
		return false
	vehicle.release_driver(area.spawn_point(&"player"))
	return true


func _park(vehicle: Vehicle, at: Transform3D) -> void:
	vehicle.parked = true
	vehicle.place(at)


## The spawn of `vehicle`, or behind it if other vehicles stand there.
func _free_place(vehicle: Vehicle) -> Transform3D:
	var at := _vehicle_spawns[vehicle]
	while _vehicle_spawns.keys().any(func(other: Vehicle) -> bool:
			return other != vehicle and other.global_position.distance_to(at.origin) < VEHICLE_GAP):
		at = at.translated_local(Vector3.BACK * VEHICLE_GAP)
	return at


# --- Building the scene

func _add_vehicle(vehicle: Vehicle, spawn: StringName) -> void:
	add_child(vehicle)
	_vehicle_spawns[vehicle] = area.spawn_point(spawn)
	_park(vehicle, _vehicle_spawns[vehicle])


func _add_pedestrians() -> void:
	for route in area.pedestrian_routes():
		var length := 0.0
		for i in route.size():
			length += route[i].distance_to(route[(i + 1) % route.size()])
		for i in PEDESTRIANS_PER_ROUTE:
			var ped := Pedestrian.new()
			ped.route = route
			_start_along(ped, length * (i + FIRST_PEDESTRIAN) / PEDESTRIANS_PER_ROUTE)
			add_child(ped)
			pedestrians.append(ped)
			_pedestrian_spawns.append(Transform3D(Basis(Vector3.UP, ped.facing_yaw), ped.position))
			_pedestrian_first_points.append(ped.route_index)


## Puts `ped` `distance` metres along his route, on his way to the next point of it.
func _start_along(ped: Pedestrian, distance: float) -> void:
	var from := 0
	var to := 1
	while distance > ped.route[from].distance_to(ped.route[to]):
		distance -= ped.route[from].distance_to(ped.route[to])
		from = to
		to = (to + 1) % ped.route.size()
	var way := ped.route[from].direction_to(ped.route[to])
	ped.position = ped.route[from] + way * distance
	ped.facing_yaw = atan2(-way.x, -way.z)
	ped.route_index = to


func _add_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)
	debug_hud = DebugHud.new()
	debug_hud.player = player
	ui.add_child(debug_hud)
	pause_menu = PauseMenu.new()
	ui.add_child(pause_menu)
	tuning_panel = TuningPanel.new()
	ui.add_child(tuning_panel)    # after the pause menu, so its dimming does not cover the panel
	if ShotRunner.is_active():
		return    # its window may be in the background, and must not take the mouse
	var guard := FocusGuard.new()
	ui.add_child(guard)
	guard.watch(tuning_panel)
	guard.watch(pause_menu)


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
