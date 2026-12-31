class_name MapGraph
extends RefCounted
## The quickest way through a network of roads, for MapRoads.
## Each junction is two stops, one on each of its roads: stop 2k and stop 2k + 1, with no time between
## them. The stops of one road are a chain. Every search from one place is kept, so that asking for the
## times from it to other places costs little. MapCitySteps.Walk holds the other search for a shortest way: that one
## is by metres, over everything a walker can use, and gives the length alone.

const NONE := -2      # no way there
const DIRECT := -1    # from the start, by no stop

## Somewhere a route starts or ends. A search is kept for each Place object: use the same one again.
class Place:
	var road: MapRoads.Road
	var m: float
	var kinds: int    # the roads a route from here may use, as kind_bits() gives them

## A piece of a route, on one road.
class Leg:
	var road: MapRoads.Road
	var from_m: float
	var to_m: float

class Search:
	var time: PackedFloat64Array    # seconds to each stop
	var came_from: PackedInt32Array    # the stop before it, or DIRECT, or NONE

var _road: Array[MapRoads.Road] = []    # of each stop
var _m := PackedFloat64Array()          # of each stop, metres along its road
var _bits := PackedInt32Array()         # of each stop's road
var _speed := PackedFloat64Array()      # on each stop's road
var _before := PackedInt32Array()       # the stops next to each on its road, or NONE
var _after := PackedInt32Array()
var _stops: Array[PackedInt32Array] = []       # of each road, in order along it
var _stops_m: Array[PackedFloat64Array] = []
var _searches: Dictionary = {}    # Place -> Search

static func make(roads: Array[MapRoads.Road], junctions: Array[MapRoads.Junction]) -> MapGraph:
	var graph := MapGraph.new()
	for junction in junctions:
		graph._add_stop(junction.a, junction.a_m)
		graph._add_stop(junction.b, junction.b_m)
	var on_road: Array[Array] = []
	on_road.resize(roads.size())
	for stop in graph._m.size():
		on_road[graph._road[stop].index].append(stop)
	for stops in on_road:
		stops.sort_custom(func(s: int, t: int) -> bool: return graph._m[s] < graph._m[t])
		var metres := PackedFloat64Array()
		for i in stops.size():
			metres.append(graph._m[stops[i]])
			if i > 0:
				graph._before[stops[i]] = stops[i - 1]
				graph._after[stops[i - 1]] = stops[i]
		graph._stops.append(PackedInt32Array(stops))
		graph._stops_m.append(metres)
	return graph

## A set of road kinds as one number. No kinds means those a car may use.
static func kind_bits(kinds: Array[StringName]) -> int:
	var bits := 0
	for kind in MapRoads.CAR_KINDS if kinds.is_empty() else kinds:
		if MapData.ROAD_KINDS.has(kind):
			bits |= 1 << MapData.ROAD_KINDS.find(kind)
	return bits

## Seconds from one place to another, or INF.
func time(from: Place, to: Place) -> float:
	return _time_by(from, to, _last_stop(from, to))

## The route itself: at least one leg, or none when there is no way.
func legs(from: Place, to: Place) -> Array[Leg]:
	var out: Array[Leg] = []
	var stop := _last_stop(from, to)
	if stop == NONE:
		return out
	var came_from := _search(from).came_from
	var stops := PackedInt32Array()
	while stop != DIRECT:
		stops.append(stop)
		stop = came_from[stop]
	stops.reverse()
	var leg := _start_leg(from.road, from.m)
	out.append(leg)
	for s in stops:
		if _road[s] != leg.road:
			leg = _start_leg(_road[s], _m[s])
			out.append(leg)
		leg.to_m = _m[s]
	leg.to_m = to.m
	return out

func _start_leg(road: MapRoads.Road, m: float) -> Leg:
	var leg := Leg.new()
	leg.road = road
	leg.from_m = m
	leg.to_m = m
	return leg

func _add_stop(road: MapRoads.Road, m: float) -> void:
	_road.append(road)
	_m.append(m)
	_bits.append(kind_bits([road.kind]))
	_speed.append(MapRoads.SPEED[road.kind])
	_before.append(NONE)
	_after.append(NONE)

## The stop the quickest way to `to` passes last, DIRECT when it passes none, or NONE.
func _last_stop(from: Place, to: Place) -> int:
	var best := DIRECT if from.road == to.road else NONE
	for stop in _beside(to):
		if _time_by(from, to, stop) < _time_by(from, to, best):
			best = stop
	return best

func _time_by(from: Place, to: Place, last: int) -> float:
	var speed: float = MapRoads.SPEED[to.road.kind]
	if last == NONE:
		return INF
	if last == DIRECT:
		return absf(to.m - from.m) / speed
	return _search(from).time[last] + absf(to.m - _m[last]) / speed

## The stops next to a place on its own road, one on each side of it if there are.
func _beside(place: Place) -> PackedInt32Array:
	var stops := _stops[place.road.index]
	var i := _stops_m[place.road.index].bsearch(place.m)
	return stops.slice(maxi(i - 1, 0), i + 1)

## Dijkstra's method. Few stops wait at any time, so the next one is found by looking at them all.
func _search(from: Place) -> Search:
	if _searches.has(from):
		return _searches[from]
	var time := PackedFloat64Array()
	time.resize(_m.size())
	time.fill(INF)
	var came_from := PackedInt32Array()
	came_from.resize(_m.size())
	came_from.fill(NONE)
	var waiting := _beside(from)
	for stop in waiting:
		time[stop] = absf(_m[stop] - from.m) / _speed[stop]
		came_from[stop] = DIRECT
	while not waiting.is_empty():
		var first := 0
		for i in range(1, waiting.size()):
			if time[waiting[i]] < time[waiting[first]]:
				first = i
		var stop := waiting[first]
		waiting[first] = waiting[waiting.size() - 1]
		waiting.resize(waiting.size() - 1)
		for next: int in [_before[stop], _after[stop], stop ^ 1]:
			if next == NONE or _bits[next] & from.kinds == 0:
				continue
			var then := time[stop]
			if next != stop ^ 1:
				then += absf(_m[next] - _m[stop]) / _speed[stop]
			if then < time[next]:
				if time[next] == INF:
					waiting.append(next)
				time[next] = then
				came_from[next] = stop
	var search := Search.new()
	search.time = time
	search.came_from = came_from
	_searches[from] = search
	return search
