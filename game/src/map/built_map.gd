class_name BuiltMap
extends RefCounted
## Everything built from one map file. MapBuild fills it in. When `data.errors` is not empty nothing
## past `data` and `ref` is built. Positions are metres in the game from the origin (x east, y south).

var data: MapData
var ref: MapReference
var warp: MapWarp
var heights: MapHeights    # null when built without them
var roads: MapRoads
var streets: MapStreets    # the side streets: null when built without them
## Why the map has no side streets though it was built with them: their file is missing, or not whole, or out of
## date. "" when it has them. See MapStreetFile.
var streets_fault := ""
var anchors_game: Dictionary = {}    # anchor id -> Vector2
## Area id -> Array[PackedVector2Array]: closed rings. First its main_rings(), and after those the further pieces
## of the members that the reference table has in several. The rings of neighbours do not share exact edges.
var areas_game: Dictionary = {}
var grounds_game: Dictionary = {}      # ground id -> PackedVector2Array, a closed ring
## The open ground of each park, as MapCover.make() gives it: ground id -> Array[PackedVector2Array]. None of it lies
## on another ground. The rest of the park is woods, but for the other grounds in it, as a zoo or a reservoir.
var open_ground: Dictionary = {}
var landmarks_game: Dictionary = {}    # landmark id -> Vector2, the middle of its footprint
var banks_game: Array[PackedVector2Array] = []
var islands_game: Array[PackedVector2Array] = []
## Holds every anchor, area and road, as far as MapBuild.REACH_M from the origin. Grounds and landmarks have no say
## in it: the grid of heights starts at its corner, so a park at the edge would shift the ground everywhere.
var extent := Rect2()
var build_seconds: float = 0.0
## How many of them went to laying the side streets, or to reading them from their file and seeing that it is not
## out of date.
var streets_seconds: float = 0.0

## The main outline of each member of an area, or the one drawn by hand. What touches what is told by these alone,
## and a name is placed by them. `area` is an entry of `data.areas`.
func main_rings(area: Dictionary) -> Array[PackedVector2Array]:
	return areas_game[area["id"]].slice(0, maxi(area["members"].size(), 1))
