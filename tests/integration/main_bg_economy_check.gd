extends SceneTree

## Headless check: S19 酒馆经济局域网入口对应的主场景经济接线（format 36 不变，纯表现 + 既有经济数据）。
## 覆盖：
## - 加载 battlegrounds_economy 时金币牌开局 3/3，第 1..13 个自己回合上限 3..15；
## - cap > 12 走金色进度线（非方孔钱）；
## - 肾王 gold_cap_bonus=1 叠加：10+1=11、14+1=15 → 下一自己回合 15+1=16；总封顶 999；
## - 胖子回合开始临时金币不占上限，金币牌只显示「当前 / 上限」、不显示「临时」文字；
## - 经典经济（test_economy / standard_economy）零回归；
## - scripts/main_build.gd::configure_shop 读取 NetSession.active_economy_id（存在时优先）。
## 用法：godot --headless --path . -s tests/integration/main_bg_economy_check.gd

const SCREEN := Vector2(1600, 1000)
const BattleUnitScript := preload("res://core/model/battle_unit.gd")
const StarRulesScript := preload("res://core/rules/star_rules.gd")
const EconomyRulesScript := preload("res://core/rules/economy_rules.gd")
const GoldPurseLayout := preload("res://scripts/shop/gold_purse_layout.gd")

var _config = null
var _net = null
var _host: Control
var _main = null
var _flow = null
var _state = null


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	_config = root.get_node_or_null("/root/ConfigDB")
	_net = root.get_node_or_null("/root/NetSession")
	if _config == null or _config.get_economy("battlegrounds_economy").is_empty():
		_fail("ConfigDB missing battlegrounds_economy")
		return
	_host = Control.new()
	_host.size = SCREEN
	root.add_child(_host)

	_set_net_active_economy("battlegrounds_economy")
	await _spawn_main("battlegrounds_economy")
	if not await _check_base_track():
		return
	if not await _check_bonus_track():
		return
	if not await _check_temp_gold():
		return
	if not await _check_classic_regression():
		return
	_set_net_active_economy("")
	print("main bg economy check: OK")
	quit(0)


func _set_net_active_economy(economy_id: String) -> void:
	if _net == null:
		return
	for prop in _net.get_property_list():
		if str(prop.get("name", "")) == "active_economy_id":
			_net.set("active_economy_id", economy_id)
			return


func _spawn_main(economy_id: String) -> void:
	if is_instance_valid(_main):
		_host.remove_child(_main)
		_main.free()
	_main = load("res://scripts/main.gd").new()
	_main.size = SCREEN
	_host.add_child(_main)
	await process_frame
	await process_frame
	_flow = _main._local_turn_flow
	_state = _flow.director.state
	_flow.director.economy = _config.get_economy(economy_id)
	if str(_main._economy.get("id", "")) != economy_id:
		_fail("configure_shop should load economy '%s', got '%s'" % [
			economy_id, str(_main._economy.get("id", "")),
		])
		return
	_main._sync_gold()
	await process_frame


func _purse_text() -> String:
	return "%s %s" % [str(_main._gold_purse._value.text), str(_main._gold_purse._cap_label.text)]


func _check_purse(gold: int, cap: int, expect_pips: bool) -> bool:
	var expected := "%d / %d" % [gold, cap]
	if _purse_text() != expected:
		var p = _state.get_player("player")
		_fail("gold purse expected '%s', got '%s' (g=%d cap=%d bonus=%d turn=%d active=%s econ=%s cap_rule=%d)" % [
			expected, _purse_text(), int(p.gold), gold,
			int(p.gold_cap_bonus), int(p.own_turn_index), str(_state.active_side),
			str(_main._economy.get("id", "")),
			EconomyRulesScript.gold_cap_for_player(_main._economy, p),
		])
		return false
	var pips := bool(_main._gold_purse._uses_pips)
	if pips != expect_pips or pips != GoldPurseLayout.uses_pips(cap):
		_fail("cap %d should use pips=%s, got %s" % [cap, str(expect_pips), str(pips)])
		return false
	return true


func _advance_own_turn() -> bool:
	var result: Dictionary = _flow.director.end_turn()
	if not bool(result.get("ok", false)):
		_fail("player end_turn failed: %s" % str(result))
		return false
	result = _flow.director.end_turn()
	if not bool(result.get("ok", false)):
		_fail("enemy end_turn failed: %s" % str(result))
		return false
	await process_frame
	_main._sync_gold()
	await process_frame
	if str(_state.active_side) != "player":
		_fail("active_side should return to player, got %s" % str(_state.active_side))
		return false
	return true


func _check_base_track() -> bool:
	var player = _state.get_player("player")
	var bg: Dictionary = _config.get_economy("battlegrounds_economy")
	if int(player.gold) != 3 or not _check_purse(3, 3, true):
		return false
	for t in range(2, 14):
		if not await _advance_own_turn():
			return false
		var expected := mini(3 + (t - 1), 15)
		if int(player.own_turn_index) != t:
			_fail("expected own_turn_index %d, got %d" % [t, int(player.own_turn_index)])
			return false
		if int(player.gold) != expected:
			_fail("turn %d should grant %d gold, got %d" % [t, expected, int(player.gold)])
			return false
		if not _check_purse(expected, expected, expected <= 12):
			return false
	if EconomyRulesScript.grant_for_turn(bg, 1, 0) != 3 \
			or EconomyRulesScript.grant_for_turn(bg, 8, 0) != 10 \
			or EconomyRulesScript.grant_for_turn(bg, 12, 0) != 14 \
			or EconomyRulesScript.grant_for_turn(bg, 13, 0) != 15 \
			or EconomyRulesScript.grant_for_turn(bg, 30, 0) != 15 \
			or EconomyRulesScript.grant_for_turn(bg, 30, 999) != 999:
		_fail("battlegrounds_economy formula / 999 cap mismatch")
		return false
	return true


func _check_bonus_track() -> bool:
	await _spawn_main("battlegrounds_economy")
	var player = _state.get_player("player")
	player.gold_cap_bonus = 1
	_main._sync_gold()
	await process_frame
	# 首回合金币已在回合开始按基础 3 发放；设置 bonus 后上限即时变为 4（下回合起按 4 发放）。
	if not _check_purse(3, 4, true):
		return false
	# t=8：基础 10 + 1 = 11；t=12：基础 14 + 1 = 15；t=13：基础 15 + 1 = 16。
	for target_turn in [8, 12, 13]:
		while int(player.own_turn_index) < target_turn:
			if not await _advance_own_turn():
				return false
		var base := mini(3 + (target_turn - 1), 15)
		var expected := base + 1
		if int(player.gold) != expected or not _check_purse(expected, expected, expected <= 12):
			_fail("bonus=1 at turn %d expected %d, got gold=%d purse=%s own_turn=%d bonus=%d econ=%s" % [
				target_turn, expected, int(player.gold), _purse_text(),
				int(player.own_turn_index), int(player.gold_cap_bonus),
				str(_main._economy.get("id", "")),
			])
			return false
		if EconomyRulesScript.gold_cap_for_player(_main._economy, player) != expected:
			_fail("gold_cap_for_player mismatch at turn %d" % target_turn)
			return false
	return true


func _add_pang_zi(cell: Vector2i):
	var piece: Dictionary = _config.get_piece("pang_zi")
	var unit = BattleUnitScript.new()
	unit.setup_from_data("p_pang_bg", "pang_zi", piece, "player", cell, 1)
	StarRulesScript.apply_to_unit(unit, piece, _state.star_scaling)
	unit.entered_board_this_turn = false
	unit.summoned_this_turn = false
	unit.has_acted_this_turn = false
	unit.entry_seq = _state.next_entry_seq()
	if not _state.board.place("p_pang_bg", cell):
		_fail("failed to place pang_zi at %s" % str(cell))
		return null
	_state.get_player("player").add_unit(unit)
	return unit


func _check_temp_gold() -> bool:
	var player = _state.get_player("player")
	var cap_before := EconomyRulesScript.gold_cap_for_player(_main._economy, player)
	if cap_before != 16:
		_fail("expected cap 16 before pang_zi turn, got %d" % cap_before)
		return false
	if _add_pang_zi(Vector2i(2, 5)) == null:
		return false
	if not await _advance_own_turn():
		return false
	if int(player.temp_turn_gold) != 1 or int(player.gold) != cap_before + 1:
		_fail("pang_zi should grant 1 temp gold on top of cap %d, got gold=%d temp=%d" % [
			cap_before, int(player.gold), int(player.temp_turn_gold),
		])
		return false
	if not _check_purse(cap_before + 1, cap_before, false):
		return false
	if _purse_has_temp_text():
		_fail("gold purse must not display temporary gold text")
		return false
	var saw_event := false
	for event in _state.turn_start_events:
		if str(event.get("type", "")) == "self_damage_gold" \
				and int(event.get("gold_gain", 0)) == 1 \
				and int(event.get("temp_gold_after", 0)) == 1:
			saw_event = true
	if not saw_event:
		_fail("expected self_damage_gold event for pang_zi")
		return false
	# 回合结束清临时金币：上限与发放不结转。
	var result: Dictionary = _flow.director.end_turn()
	if not bool(result.get("ok", false)) or int(player.temp_turn_gold) != 0 \
			or int(player.gold) != cap_before:
		_fail("temp gold should clear on end_turn: %s gold=%d" % [str(result), int(player.gold)])
		return false
	return true


func _purse_has_temp_text() -> bool:
	for child in _main._gold_purse.find_children("*", "Label", true, false):
		var label := child as Label
		if label != null and (label.text.contains("临时") or label.text.contains("临 时")):
			return true
	return false


func _check_classic_regression() -> bool:
	_set_net_active_economy("")
	await _spawn_main("test_economy")
	if not _check_purse(100, 100, false):
		return false
	var standard: Dictionary = _config.get_economy("standard_economy")
	if EconomyRulesScript.grant_for_turn(standard, 1, 0) != 3 \
			or EconomyRulesScript.grant_for_turn(standard, 8, 0) != 10 \
			or EconomyRulesScript.grant_for_turn(standard, 13, 0) != 10:
		_fail("classic standard_economy ramp 3->10 changed")
		return false
	return true


func _fail(message: String) -> void:
	printerr("main bg economy check FAIL: " + message)
	quit(1)
