class_name FrameProbe
extends Node
## Where the time of each frame goes, from clock readings at the points the engine announces:
## the first physics tick of the frame, `process_frame`, `frame_pre_draw` and `frame_post_draw`.
##
## The `Performance` monitors for process and physics time are no use for this: the engine
## updates them once a second, with the worst of that second, and its process time contains the
## drawing and any wait for the screen.
##
## Per frame, in ms:
##   total     from the end of the last frame's drawing to the end of this one's
##   physics   all ticks of the frame, scripts and engine (less the first tick's few callbacks
##             that the engine makes before it announces the tick: they count as `outside`)
##   process   the scripts' and nodes' `_process`
##   draw      the drawing call on the CPU, with any wait for the GPU or the screen in it
##   outside   between two frames: input, the window, limits on the frame rate
##   render_cpu, gpu  what the renderer itself measures, without waits. The last frame drawn.
##   work      physics + process + render_cpu: what the CPU had to do

const PARTS: Array[String] = ["total", "physics", "process", "draw", "outside", "render_cpu", "gpu", "work"]
const PIPELINES: Array[Performance.Monitor] = [Performance.PIPELINE_COMPILATIONS_CANVAS,
	Performance.PIPELINE_COMPILATIONS_MESH, Performance.PIPELINE_COMPILATIONS_SURFACE,
	Performance.PIPELINE_COMPILATIONS_DRAW, Performance.PIPELINE_COMPILATIONS_SPECIALIZATION]

var recording := false

var _parts: Dictionary[String, PackedFloat32Array] = {}
var _ticks := PackedInt32Array()
var _pipelines := PackedInt32Array()
var _pipelines_before := 0
var _physics_at := 0
var _process_at := 0
var _draw_at := 0
var _done_at := 0
var _ticks_now := 0


static func stats(ms: PackedFloat32Array) -> Dictionary:
	var sorted := ms.duplicate()
	sorted.sort()
	var total := 0.0
	var over := 0
	for value in sorted:
		total += value
		if value > 1000.0 / 60.0:
			over += 1
	var count := sorted.size()
	return {
		"avg_ms": total / maxi(count, 1),
		"p95_ms": sorted[ceili(count * 0.95) - 1] if count > 0 else 0.0,
		"max_ms": sorted[-1] if count > 0 else 0.0,
		"over_16_7_ms": over}


## The indices of the `count` longest, longest first.
static func worst(ms: PackedFloat32Array, count: int) -> PackedInt32Array:
	var order := range(ms.size())
	order.sort_custom(func(a: int, b: int) -> bool: return ms[a] > ms[b])
	return PackedInt32Array(order.slice(0, count))


func _ready() -> void:
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	get_tree().physics_frame.connect(_on_physics_frame)
	get_tree().process_frame.connect(func() -> void: _process_at = Time.get_ticks_usec())
	RenderingServer.frame_pre_draw.connect(func() -> void: _draw_at = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(_on_drawn)


func start() -> void:
	for part in PARTS:
		_parts[part] = PackedFloat32Array()
	_ticks.clear()
	_pipelines.clear()
	_pipelines_before = _pipeline_count()
	recording = true


func frames() -> int:
	return _ticks.size()


## Of the first `count` frames since `start()`.
func result(count: int) -> Dictionary:
	count = mini(count, frames())
	var out := {"frames": count, "parts": {}}
	for part in PARTS:
		out["parts"][part] = stats(_parts[part].slice(0, count))
	var ticks := 0
	var pipelines := 0
	for i in count:
		ticks += _ticks[i]
		pipelines += _pipelines[i]
	out["physics_ticks"] = ticks
	out["pipelines_compiled"] = pipelines
	var slowest: Array[Dictionary] = []
	for i in worst(_parts["total"].slice(0, count), 5):
		var frame := {"index": i, "physics_ticks": _ticks[i], "pipelines_compiled": _pipelines[i]}
		for part in PARTS:
			frame[part + "_ms"] = _parts[part][i]
		slowest.append(frame)
	out["worst_frames"] = slowest
	return out


func _on_physics_frame() -> void:
	if _ticks_now == 0:
		_physics_at = Time.get_ticks_usec()
	_ticks_now += 1


func _on_drawn() -> void:
	var now := Time.get_ticks_usec()
	if recording:
		var first := _physics_at if _ticks_now > 0 else _process_at
		var viewport := get_viewport().get_viewport_rid()
		var render_cpu := RenderingServer.viewport_get_measured_render_time_cpu(viewport) \
			+ RenderingServer.get_frame_setup_time_cpu()
		var physics := (_process_at - first) / 1000.0
		var process := (_draw_at - _process_at) / 1000.0
		_parts["total"].append((now - _done_at) / 1000.0)
		_parts["physics"].append(physics)
		_parts["process"].append(process)
		_parts["draw"].append((now - _draw_at) / 1000.0)
		_parts["outside"].append((first - _done_at) / 1000.0)
		_parts["render_cpu"].append(render_cpu)
		_parts["gpu"].append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
		_parts["work"].append(physics + process + render_cpu)
		_ticks.append(_ticks_now)
		var pipelines := _pipeline_count()
		_pipelines.append(pipelines - _pipelines_before)
		_pipelines_before = pipelines
	_ticks_now = 0
	_done_at = Time.get_ticks_usec()


static func _pipeline_count() -> int:
	var count := 0
	for monitor in PIPELINES:
		count += int(Performance.get_monitor(monitor))
	return count
