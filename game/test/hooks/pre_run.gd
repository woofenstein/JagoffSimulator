extends GutHookScript
## Runs once before the suite (see .gutconfig.json). Swaps GUT's error tracker for one that
## lets a single harmless engine warning through; every other error still fails its test.

func run() -> void:
	var old: GutErrorTracker = gut.error_tracker
	var tracker := Tracker.new()
	tracker.treat_gut_errors_as = old.treat_gut_errors_as
	tracker.treat_engine_errors_as = old.treat_engine_errors_as
	tracker.treat_push_error_as = old.treat_push_error_as
	GutErrorTracker.deregister_logger(old)
	GutErrorTracker.register_logger(tracker)
	gut.error_tracker = tracker


class Tracker extends GutErrorTracker:
	## The debug engine (4.7.2) times every Jolt job under a spin lock. When its workers stall,
	## most likely because Windows paused the thread holding that lock, finished jobs are not
	## returned, and stepping faster than real time empties the 2048-job pool (32 steps with 24
	## threads). The engine then warns once, waits for the jobs and carries on. Recheck this on
	## an engine or GUT upgrade.
	func _auto_handle_error(err: GutTrackedError) -> void:
		super(err)
		if (err.error_type == Logger.ERROR_TYPE_WARNING
				and err.function == "CreateJob"
				and err.file.ends_with("modules/jolt_physics/spaces/jolt_job_system.cpp")
				and err.code.begins_with("Jolt Physics job system exceeded the maximum number of jobs.")):
			err.handled = true
