class_name BuiltMap
extends RefCounted
## Everything built from one map file. MapBuild fills it in. When `data.errors` is not empty nothing
## past `data` and `ref` is built. Positions are metres in the game from the origin (x east, y south).

var data: MapData
var ref: MapReference
var warp: MapWarp
var heights: MapHeights    # null when built without them
var roads: MapRoads
var anchors_game: Dictionary = {}    # anchor id -> Vector2
## Area id -> Array[PackedVector2Array]: a closed ring for each member, or the one drawn by hand. The
## rings of neighbours do not share exact edges.
var areas_game: Dictionary = {}
var banks_game: Array[PackedVector2Array] = []
var islands_game: Array[PackedVector2Array] = []
## Holds every anchor, area and road, as far as MapBuild.REACH_M from the origin.
var extent := Rect2()
var build_seconds: float = 0.0
