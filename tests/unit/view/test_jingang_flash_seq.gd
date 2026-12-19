extends TestCase

## 金刚不坏受击亮字时序单测（纯表现，假棋盘/假调度器，不加载主场景）：
## - 命中帧先亮「金」印，0.12s 后才落数值包（HP → 红闪 → 飘字 → 解锁）；
## - 救命毫毛 / 护罩免疫 / 伤害<=0 都不亮字、不延迟；
## - 减半后的数字用普通墨色，即使本次是普攻真伤也不白字；
## - 三处落点共用 board_combat_fx 的 helper（此处覆盖普攻 _impact 与 helper 本身）。

const ATTACK := preload("res://scripts/board/unit_attack_fx.gd")
const COMBAT_FX := preload("res://scripts/board/board_combat_fx.gd")
const PIECE_VIEW := preload("res://scripts/art/piece_view.gd")


class FakeTween extends RefCounted:
	var callbacks: Array = []

	func tween_interval(_duration: float):
		return self

	func tween_callback(callback: Callable):
		callbacks.append(callback)
		return self

	func flush() -> void:
		var pending: Array = callbacks.duplicate()
		callbacks.clear()
		for callback in pending:
			callback.call()


class FakeBoard extends RefCounted:
	var view = null
	var events: Array = []
	var numbers: Array = []
	var tween := FakeTween.new()
	var suppressed := false
	var immune: Array = []

	func setup() -> void:
		view = PIECE_VIEW.new()
		view.setup({"stats": {"hp": 20, "atk": 3}}, Color.WHITE, "jingang_target")
		view.set_jingang(true)
		view.set_hp(20, 20)

	func unit_view(_unit_id: String):
		return view

	func is_haomao_suppressed(_unit_id: String) -> bool:
		return suppressed

	func jingang_hit_delayed(target_id: String, damage: int, shield_immune: Array = []) -> bool:
		if damage <= 0 or suppressed or shield_immune.has(target_id):
			return false
		return is_instance_valid(view) and view.get("jingang") == true

	func run_jingang_impact(
		_target_id: String, _damage: int, _shield_immune: Array, settle: Callable
	) -> void:
		events.append("flash")
		view.play_jingang_flash()
		tween.tween_callback(settle)

	func create_tween():
		return tween

	func apply_unit_hp(_unit_id: String, value: int) -> void:
		events.append("hp")
		view.set_hp(value, 20)

	func hit_intensity(_unit_id: String, _damage: int, _lethal := false) -> float:
		return 1.0

	func spawn_damage_number_at(
		_pos: Vector2, amount: int, _size := 72.0, _intensity := 1.0,
		color := Color("#ff6a55"), _outline := Color(0.16, 0.02, 0.01, 0.95)
	) -> void:
		events.append("number")
		numbers.append({"amount": amount, "color": color})

	func release_unit(_unit_id: String) -> void:
		events.append("release")


func _impact(board, damage := 12, true_damage := false, shield_immune: Array = []) -> void:
	ATTACK._impact(
		board, "jingang_target", Vector2.ZERO, damage, 72.0, 20 - damage,
		false, 0, true_damage, shield_immune
	)


func test_flash_precedes_hp_hit_number_and_release() -> void:
	var board := FakeBoard.new()
	board.setup()
	_impact(board)
	assert_eq(board.events, ["flash"], "hit frame only lights the gold seal")
	assert_eq(int(board.view.get("hp")), 20, "HP unchanged until the delayed package")
	assert_true(board.view.jingang_flash_progress() >= 0.0, "gold seal flash started")
	board.tween.flush()
	assert_eq(
		board.events, ["flash", "hp", "number", "release"],
		"numeric package lands only after the flash delay"
	)
	assert_eq(int(board.view.get("hp")), 8, "HP written at the delayed package")
	assert_eq(board.numbers[0]["amount"], 12, "halved damage number is shown")
	board.view.free()


func test_number_uses_ink_color_even_for_true_damage() -> void:
	var board := FakeBoard.new()
	board.setup()
	_impact(board, 12, true)
	board.tween.flush()
	var color: Color = board.numbers[0]["color"]
	assert_ne(color, Color("#ffffff"), "jingang never shows the white true-damage number")
	assert_almost_eq(color.r, Color("#ff6a55").r, 0.001, "regular ink damage color")
	board.view.free()


func test_suppressed_hits_play_no_flash_and_no_delay() -> void:
	for case in ["haomao", "shield", "zero"]:
		var board := FakeBoard.new()
		board.setup()
		if case == "haomao":
			board.suppressed = true
		var immune: Array = []
		if case == "shield":
			immune.append("jingang_target")
		var damage := 0 if case == "zero" else 12
		_impact(board, damage, false, immune)
		assert_false(board.events.has("flash"), "%s suppresses the gold flash" % case)
		if case == "shield":
			assert_true(board.events.has("number"), "shield-immune hit keeps its own frame")
		if case == "haomao":
			assert_false(board.events.has("number"), "haomao suppression hides the damage number")
		assert_eq(board.tween.callbacks.size(), 0, "%s does not schedule a delay" % case)
		board.view.free()


func test_board_helper_defers_settle_and_starts_flash() -> void:
	var board := FakeBoard.new()
	board.setup()
	var fx := COMBAT_FX.new()
	fx.setup(board)
	var settle_calls: Array = []
	fx.run_jingang_impact(
		"jingang_target", 9, [], func() -> void: settle_calls.append("settle")
	)
	assert_true(board.view.jingang_flash_progress() >= 0.0, "helper lights the gold seal")
	assert_eq(settle_calls, [], "helper defers the settle callback")
	board.tween.flush()
	assert_eq(settle_calls, ["settle"], "helper runs settle after the tween interval")
	board.view.free()
