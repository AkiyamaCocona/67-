extends TestCase

const RematchStateScript := preload("res://core/net/rematch_state.gd")


func test_initial_state_is_not_ready() -> void:
	var state = RematchStateScript.new()
	assert_false(state.local_want, "local starts false")
	assert_false(state.remote_want, "remote starts false")
	assert_false(state.both_ready(), "not ready initially")


func test_both_sides_must_request() -> void:
	var state = RematchStateScript.new()
	state.request_local()
	assert_true(state.local_want, "local requested")
	assert_false(state.both_ready(), "one side is not enough")

	state.set_remote(true)
	assert_true(state.both_ready(), "both sides ready")


func test_reset_clears_both_sides() -> void:
	var state = RematchStateScript.new()
	state.request_local()
	state.set_remote(true)
	state.reset()
	assert_false(state.local_want, "local cleared")
	assert_false(state.remote_want, "remote cleared")
	assert_false(state.both_ready(), "not ready after reset")
