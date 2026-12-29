class_name MapStreets
extends RefCounted
## The side streets of the map: a layer of its own, which the roads drawn by hand and the drive times know nothing of.
## lay() fills one piece of ground with streets, outward from the roads and streets that are there already, the
## seeds. MapStreetLaying does that work and says how.
##
## What a line of lay() promises, so that its junctions can be found from the lines alone:
##   - a street that ends on a seed or on another street has its last point on that line, to within a centimetre;
##   - where two laid streets cross, both have a point there; where a street crosses a seed, the street has one;
##   - streets meet and cross nowhere else.
## And what keeps slivers out, among the streets and between them and the seeds:
##   - no street runs beside another line, within MapStreetLaying.NEAR_M of it, for more than a few metres;
##   - junctions on one line are MapStreetLaying.JUNCTION_M apart or more;
##   - an end that meets nothing is MapStreetLaying.FREE_END_M or more from the street's last junction.

## The length and depth of a block for each level of an area.
const BLOCKS: Dictionary = {&"full": Vector2(100.0, 70.0), &"recognizable": Vector2(120.0, 80.0), &"suburb": Vector2(140.0, 100.0)}

## One side street of the built map.
class Street:
	var id: StringName          # "st:<area>:<n>", or the pin's id
	var kind: StringName        # &"local", &"steps", &"path"
	var name: String            # "" for all but a pin
	var area: StringName        # an area, or a ground for a path
	var line: PackedVector2Array
	var heights: PackedFloat32Array   # one for each point of line

## A place where a street meets a road or another street.
class Join:
	var street: int             # index in streets
	var street_m: float
	var with_road: StringName   # a hand-drawn road, or &""
	var with_street: int        # or -1
	var with_m: float

## What one laying needs to know. All lines are in metres of the game.
class Ground:
	## Closed rings. Streets are laid inside any of them.
	var outlines: Array[PackedVector2Array] = []
	## No street enters a closed ring of these, and none crosses a line of them. A ring is closed when it has more
	## than three points and repeats its first point as its last; anything else is an open line.
	var keep_out: Array[PackedVector2Array] = []
	## The roads and streets that are there already, whole or in part, in the order to grow from them. Streets start
	## on them, end on them and keep their distance from them, also where one lies outside the outlines. Only what
	## lies within MapStreetLaying.KNOWN_M of the outlines is looked at.
	var seeds: Array[PackedVector2Array] = []
	## The length and the depth of a block.
	var block := Vector2(100.0, 70.0)
	var field: MapStreetField
	## No street is laid where the ground rises more steeply than this along it, in metres to the hundred, as the
	## field measures the rise, over 40 m.
	var most_pct: float = 25.0

var streets: Array[Street] = []
var joins: Array[Join] = []

## The length and depth of the blocks of an area of the map file: what the file gives, or else what its level has.
static func block_of(area: Dictionary) -> Vector2:
	return area["streets"].get("block_m", BLOCKS[area["level"]])

## The streets of one piece of ground, in the order they were laid. The same ground gives the same streets.
static func lay(ground: Ground) -> Array[PackedVector2Array]:
	return MapStreetLaying.new(ground).run()
