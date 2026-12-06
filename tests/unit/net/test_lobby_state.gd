extends TestCase

const LobbyState := preload("res://core/net/lobby_state.gd")
const Protocol := preload("res://core/net/net_protocol.gd")


func test_host_and_guest_fill_room() -> void:
	var state = LobbyState.new()
	state.setup_host(1, "房主")
	assert_eq(state.players.size(), 1, "host only")
	assert_false(state.is_full(), "not full yet")

	var added: Dictionary = state.add_player(2, "客机")
	assert_true(bool(added.get("ok", false)), "guest can join")
	assert_true(state.is_full(), "two players is full")
	assert_eq(state.get_host().get("id", 0), 1, "host id")


func test_third_player_rejected() -> void:
	var state = LobbyState.new()
	state.setup_host(1, "房主")
	state.add_player(2, "客机")
	var third: Dictionary = state.add_player(3, "第三人")
	assert_false(bool(third.get("ok", true)), "third player must fail")
	assert_eq(int(third.get("code", 0)), Protocol.ErrorCode.ROOM_FULL, "room full code")
	assert_eq(state.players.size(), 2, "room size stays two")


func test_ready_and_start_gate() -> void:
	var state = LobbyState.new()
	state.setup_host(1, "房主")
	state.add_player(2, "客机")
	assert_false(state.all_ready(), "fresh room is not ready")

	state.set_ready(1, true)
	assert_false(state.all_ready(), "host alone is not ready")

	state.set_ready(2, true)
	assert_true(state.all_ready(), "both ready")


func test_remove_player_reopens_room() -> void:
	var state = LobbyState.new()
	state.setup_host(1, "房主")
	state.add_player(2, "客机")
	state.set_ready(1, true)
	state.set_ready(2, true)

	state.remove_player(2)
	assert_eq(state.players.size(), 1, "guest removed")
	assert_false(state.is_full(), "room reopens")
	assert_false(state.all_ready(), "ready gate closes")


func test_to_and_from_dict() -> void:
	var state = LobbyState.new()
	state.setup_host(1, "房主")
	state.add_player(2, "客机")
	state.set_ready(1, true)

	var data: Dictionary = state.to_dict()
	var restored = LobbyState.new()
	restored.apply_dict(data)

	assert_eq(restored.players.size(), 2, "players restored")
	assert_eq(restored.host_peer_id, 1, "host restored")
	assert_true(restored.is_ready(1), "ready restored")
	assert_false(restored.is_ready(2), "guest ready restored")


func test_duplicate_player_updates_name() -> void:
	var state = LobbyState.new()
	state.setup_host(1, "旧名")
	state.add_player(1, "新名", true)
	assert_eq(state.players.size(), 1, "no duplicate")
	assert_eq(str(state.get_player(1).get("name", "")), "新名", "name updated")
