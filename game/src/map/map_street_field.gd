class_name MapStreetField
extends RefCounted
## Which way side streets run at a place of the game. Streets run along a direction or across it, so a direction
## turned by a quarter is the same one. Three things pull at it, each with a weight:
##   - the bearing of the neighborhood the place is in, with the share of its streets that keep to it as weight;
##   - the nearest road drawn by hand, with `road_weight` at its line, falling to nothing at ROAD_REACH_M;
##   - the line along the hillside, with nothing up to FLAT_PCT and `hill_weight` from STEEP_PCT. It does not pull
##     in a neighborhood whose bearing the map file gives by hand: that is the owner's word on how its grid runs.
## The pulls are added as arrows at four times their angle, which is what makes a quarter turn count for nothing.

## A road pulls no farther than this.
const ROAD_REACH_M := 80.0
## Ground no steeper than this does not pull.
const FLAT_PCT := 13.0
## From here up the hillside pulls with all its weight.
const STEEP_PCT := 25.0
## Roads that no side street lines up with.
const NOT_FOLLOWED: Array[StringName] = [&"parkway", &"ramp", &"trail"]
## The fall of the ground is measured between places this far to either side.
const FALL_OVER_M := 20.0
## A bearing of the real ground is turned by the warp between two real places this far to either side.
const PROBE_REAL_M := 10.0
## It is turned once for each square of this size in the game, at the square's middle.
const TURN_CELL_M := 20.0
## The real place behind a place of the game is looked for from the nearest of the real places kept for the
## neighborhood, which are this far apart, in this many steps.
const KNOWN_EVERY_REAL_M := 200.0
const SEARCH_STEPS := 3
const CELL_M := 80.0

## A neighborhood, or a piece of one, and which way its streets run at some places in it.
class Place:
	var ring: PackedVector2Array
	var box: Rect2
	var share: float
	var by_hand := false    # its bearing is given by hand: no hillside pulls in it
	var arrow: Vector2    # a unit arrow at four times the angle of its streets, when they run one way all over
	# For a bearing of the real ground: the bearing, some real places in it with where the warp puts them, and
	# the arrow of each square of the game that was asked for.
	var bearing_deg: float
	var known_real: PackedVector2Array
	var known_game: PackedVector2Array
	var turned: Dictionary = {}

var road_weight: float = 2.0
var hill_weight: float = 2.0
## The ground. Without it the ground is level.
var heights: MapHeights

var _warp: MapWarp
var _places: Array[Place] = []
var _place_cells: Dictionary = {}    # Vector2i -> PackedInt32Array of indices in _places
var _road_from := PackedVector2Array()    # every stretch of every road
var _road_to := PackedVector2Array()
var _road_cells: Dictionary = {}    # Vector2i -> PackedInt32Array of stretches

## The field of a built map: every area's members with the bearing the area gives by hand or else the one measured
## for the member, turned as the warp turns it at each place, and every road that side streets line up with.
static func make(map: BuiltMap) -> MapStreetField:
	var field := MapStreetField.new()
	field.heights = map.heights
	field._warp = map.warp
	for area in map.data.areas:
		var by_hand: bool = area["streets"].has("bearing_deg")
		var rings: Array[PackedVector2Array] = map.areas_game[area["id"]]
		var members: Array[StringName] = area["members"]
		if members.is_empty():
			if by_hand:
				field._add_turned(rings[0], area["outline_real"], area["streets"]["bearing_deg"], 1.0).by_hand = true
			continue
		var next_piece := members.size()    # the rings are in the order MapBuild gives them
		for i in members.size():
			var measured := map.ref.pattern(members[i])
			var pieces: Array[PackedVector2Array] = [map.ref.line_real(members[i])]
			pieces.append_array(map.ref.more_real(members[i]))
			for k in pieces.size():
				var ring := rings[i] if k == 0 else rings[next_piece + k - 1]
				if by_hand:
					field._add_turned(ring, pieces[k], area["streets"]["bearing_deg"], 1.0).by_hand = true
				elif not measured.is_empty():
					field._add_turned(ring, pieces[k], measured["bearing_deg"], measured["share"])
			next_piece += pieces.size() - 1
	for road in map.roads.roads:
		if not NOT_FOLLOWED.has(road.kind):
			field.add_road(road.line)
	return field

## A neighborhood whose streets run on one compass bearing of the game all over. `ring` is its outline. `by_hand`
## when the bearing is the owner's: no hillside pulls in it then.
func add_place(ring: PackedVector2Array, bearing_deg: float, share: float, by_hand: bool = false) -> void:
	var place := _add_place(ring, share)
	place.arrow = _arrow(_along(bearing_deg))
	place.by_hand = by_hand

## A road that streets line up with.
func add_road(line: PackedVector2Array) -> void:
	for i in range(1, line.size()):
		if line[i] == line[i - 1]:
			continue
		var stretch := _road_from.size()
		_road_from.append(line[i - 1])
		_road_to.append(line[i])
		var box := Rect2(line[i - 1], Vector2.ZERO).expand(line[i]).grow(ROAD_REACH_M)
		for cell_x in range(floori(box.position.x / CELL_M), floori(box.end.x / CELL_M) + 1):
			for cell_y in range(floori(box.position.y / CELL_M), floori(box.end.y / CELL_M) + 1):
				var cell := Vector2i(cell_x, cell_y)
				if not _road_cells.has(cell):
					_road_cells[cell] = PackedInt32Array()
				_road_cells[cell].append(stretch)

## A unit arrow along the streets at `p`, or across them: any of the four may come. Vector2.ZERO where nothing pulls.
func direction(p: Vector2) -> Vector2:
	var sum := _place_pull(p) + _road_pull(p) + (Vector2.ZERO if is_by_hand(p) else _hill_pull(p))
	if sum.length_squared() < 0.000001:
		return Vector2.ZERO
	return Vector2.from_angle(sum.angle() / 4.0)

## Whether `p` is in a neighborhood whose bearing is given by hand. Streets are laid there as on level ground.
func is_by_hand(p: Vector2) -> bool:
	var place := _place_at(p)
	return place != null and place.by_hand

## How the ground rises at `p`: metres up for each metre east and each metre south.
func rise(p: Vector2) -> Vector2:
	if heights == null:
		return Vector2.ZERO
	return Vector2(
		heights.height_at(p + Vector2(FALL_OVER_M, 0.0)) - heights.height_at(p - Vector2(FALL_OVER_M, 0.0)),
		heights.height_at(p + Vector2(0.0, FALL_OVER_M)) - heights.height_at(p - Vector2(0.0, FALL_OVER_M))) / (2.0 * FALL_OVER_M)

## Metres above the river, 0 without the ground.
func height_at(p: Vector2) -> float:
	return heights.height_at(p) if heights != null else 0.0

## A unit arrow on a compass bearing: x east, y south.
static func _along(bearing_deg: float) -> Vector2:
	return Vector2(sin(deg_to_rad(bearing_deg)), -cos(deg_to_rad(bearing_deg)))

static func _arrow(along: Vector2) -> Vector2:
	return Vector2.from_angle(4.0 * along.angle())

func _add_place(ring: PackedVector2Array, share: float) -> Place:
	var place := Place.new()
	place.ring = ring
	place.share = share
	place.box = Rect2(ring[0], Vector2.ZERO)
	for p in ring:
		place.box = place.box.expand(p)
	for cell_x in range(floori(place.box.position.x / CELL_M), floori(place.box.end.x / CELL_M) + 1):
		for cell_y in range(floori(place.box.position.y / CELL_M), floori(place.box.end.y / CELL_M) + 1):
			var cell := Vector2i(cell_x, cell_y)
			if not _place_cells.has(cell):
				_place_cells[cell] = PackedInt32Array()
			_place_cells[cell].append(_places.size())
	_places.append(place)
	return place

## A place whose bearing is measured on the real ground. The warp turns it, and not everywhere alike, so real
## places all over its outline are kept to find the real place behind any place of the game.
func _add_turned(ring: PackedVector2Array, ring_real: PackedVector2Array, bearing_deg: float, share: float) -> Place:
	var place := _add_place(ring, share)
	place.bearing_deg = bearing_deg
	var box := Rect2(ring_real[0], Vector2.ZERO)
	var middle := Vector2.ZERO
	for p in ring_real:
		box = box.expand(p)
		middle += p / ring_real.size()
	var across := maxi(ceili(box.size.x / KNOWN_EVERY_REAL_M), 1)
	var down := maxi(ceili(box.size.y / KNOWN_EVERY_REAL_M), 1)
	for i in across:
		for j in down:
			var real := box.position + Vector2((i + 0.5) * box.size.x / across, (j + 0.5) * box.size.y / down)
			if Geometry2D.is_point_in_polygon(real, ring_real):
				place.known_real.append(real)
	if place.known_real.is_empty():
		place.known_real.append(middle)
	for real in place.known_real:
		place.known_game.append(_warp.to_game(real))
	return place

func _place_pull(p: Vector2) -> Vector2:
	var place := _place_at(p)
	if place == null:
		return Vector2.ZERO
	if place.known_real.is_empty():
		return place.arrow * place.share
	var square := Vector2i(floori(p.x / TURN_CELL_M), floori(p.y / TURN_CELL_M))
	if not place.turned.has(square):
		place.turned[square] = _turned(place, (Vector2(square) + Vector2(0.5, 0.5)) * TURN_CELL_M)
	return place.turned[square] * place.share

## The arrow of a place's real bearing as the warp turns it at `game`. The real place behind `game` is found by
## Newton's method from the nearest real place kept, which is near enough for a few steps to do.
func _turned(place: Place, game: Vector2) -> Vector2:
	var nearest := 0
	for i in range(1, place.known_game.size()):
		if game.distance_squared_to(place.known_game[i]) < game.distance_squared_to(place.known_game[nearest]):
			nearest = i
	var real := place.known_real[nearest]
	for step in SEARCH_STEPS:
		var at := _warp.to_game(real)
		var per_east := (_warp.to_game(real + Vector2(PROBE_REAL_M, 0.0)) - at) / PROBE_REAL_M
		var per_south := (_warp.to_game(real + Vector2(0.0, PROBE_REAL_M)) - at) / PROBE_REAL_M
		var turn := per_east.x * per_south.y - per_east.y * per_south.x
		if is_zero_approx(turn):
			break
		var off := game - at
		real += Vector2(off.x * per_south.y - off.y * per_south.x, per_east.x * off.y - per_east.y * off.x) / turn
	var probe := _along(place.bearing_deg) * PROBE_REAL_M
	return _arrow(_warp.to_game(real + probe) - _warp.to_game(real - probe))

## The first place in the order they were added that holds `p`, or null. Outlines of neighbours overlap by a little.
func _place_at(p: Vector2) -> Place:
	var near: PackedInt32Array = _place_cells.get(Vector2i(floori(p.x / CELL_M), floori(p.y / CELL_M)), PackedInt32Array())
	for i in near:
		if _places[i].box.has_point(p) and Geometry2D.is_point_in_polygon(p, _places[i].ring):
			return _places[i]
	return null

func _road_pull(p: Vector2) -> Vector2:
	var near: PackedInt32Array = _road_cells.get(Vector2i(floori(p.x / CELL_M), floori(p.y / CELL_M)), PackedInt32Array())
	var least := ROAD_REACH_M * ROAD_REACH_M
	var nearest := -1
	for stretch in near:
		var apart := p.distance_squared_to(Geometry2D.get_closest_point_to_segment(p, _road_from[stretch], _road_to[stretch]))
		if apart < least:
			least = apart
			nearest = stretch
	if nearest < 0:
		return Vector2.ZERO
	return _arrow(_road_to[nearest] - _road_from[nearest]) * road_weight * (1.0 - sqrt(least) / ROAD_REACH_M)

func _hill_pull(p: Vector2) -> Vector2:
	var up := rise(p)
	var pct := up.length() * 100.0
	if pct <= FLAT_PCT:
		return Vector2.ZERO
	return _arrow(up.orthogonal()) * hill_weight * minf((pct - FLAT_PCT) / (STEEP_PCT - FLAT_PCT), 1.0)
