extends GutTest
## The pre-run hook forgives one engine warning; anything that differs from it must still fail.

const FILE := "modules/jolt_physics/spaces/jolt_job_system.cpp"
const TEXT := "Jolt Physics job system exceeded the maximum number of jobs. This should not happen. Please report this. Waiting for jobs to become available..."
const WARNING := Logger.ERROR_TYPE_WARNING

func before_each() -> void:
	Tunables.reset_to_defaults()

## Reports an error to GUT as the engine would and returns whether it would fail a test.
func _fails(function: String, file: String, code: String, type: int) -> bool:
	var err: GutTrackedError = gut.error_tracker.add_error(function, file, 123, code, "", false, type, [])
	var fails: bool = gut.error_tracker.should_test_fail_from_errors()
	err.handled = true      # so that this test does not fail from it
	return fails

func test_the_jolt_job_pool_warning_does_not_fail_a_test() -> void:
	assert_false(_fails("CreateJob", FILE, TEXT, WARNING))

func test_any_other_error_still_fails_a_test() -> void:
	assert_true(_fails("CreateJob", FILE, "Something else.", WARNING), "other text")
	assert_true(_fails("QueueJob", FILE, TEXT, WARNING), "other function")
	assert_true(_fails("CreateJob", "modules/other.cpp", TEXT, WARNING), "other file")
	assert_true(_fails("CreateJob", FILE, TEXT, Logger.ERROR_TYPE_ERROR), "an error, not a warning")
	assert_true(_fails("push_error", "core/variant/variant_utility.cpp", TEXT, Logger.ERROR_TYPE_ERROR), "push_error")
