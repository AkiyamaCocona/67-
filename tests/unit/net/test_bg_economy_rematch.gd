extends TestCase

## S19 联机重赛经济一致性（reviewer S1）：MatchDirector.active_economy_id 在 setup 记录、
## restart 复用，避免联机房主重赛回落 test_economy=100 而与客机酒馆经济分叉。

const EconomyRules := preload("res://core/rules/economy_rules.gd")
const ConfigDBScript := preload("res://autoload/config_db.gd")
const BG_ECONOMY_ID := "battlegrounds_economy"


## 夹具不在活动场景树内：用同一份 match_director.gd 源码，仅把 /root 查找改为测试注入字段，
## 避免绝对路径查找噪声，同时保持真实 setup / restart 逻辑。
func _make_director(db) -> Object:
	var source := FileAccess.get_file_as_string("res://scripts/match/match_director.gd")
	var body := source.substr(source.find("\n") + 1)
	body = body.replace('get_node_or_null("/root/ConfigDB")', "_test_config_db")
	body = body.replace('get_node_or_null("/root/NetSession")', "_test_net_session")
	var patched := GDScript.new()
	patched.set_source_code(
		"extends Node\nvar _test_config_db = null\nvar _test_net_session = null\n" + body
	)
	patched.reload()
	var director = patched.new()
	director._test_config_db = db
	director._test_net_session = null
	return director


func _new_db():
	var db = ConfigDBScript.new()
	assert_true(bool(db.load_all()), "ConfigDB.load_all() ok")
	return db


func test_bg_economy_setup_and_restart_keep_three_gold() -> void:
	var db = _new_db()
	var director = _make_director(db)
	assert_true(bool(director.setup(123, true, "standard", BG_ECONOMY_ID)), "bg setup ok")
	assert_eq(str(director.active_economy_id), BG_ECONOMY_ID, "active_economy_id recorded")
	assert_eq(str(director.economy.get("id", "")), BG_ECONOMY_ID, "economy is bg")
	assert_eq(int(EconomyRules.grant_for_turn(director.economy, 1, 0)), 3, "T1 grant is 3")
	assert_eq(int(director.state.get_player("player").gold), 3, "setup T1 gold is 3")
	assert_true(bool(director.restart(456)), "bg restart ok")
	assert_eq(str(director.active_economy_id), BG_ECONOMY_ID, "restart keeps economy id")
	assert_eq(str(director.economy.get("id", "")), BG_ECONOMY_ID, "restart economy is bg")
	var turn_index := int(director.state.get_player("player").own_turn_index)
	assert_eq(int(EconomyRules.grant_for_turn(director.economy, turn_index, 0)), 3,
		"restart first own-turn grant is 3 (not 100)")
	assert_eq(int(director.state.get_player("player").gold), 3, "restart T1 gold is 3")
	director.free()
	db.free()


func test_classic_setup_empty_economy_restart_falls_back_to_match_data() -> void:
	var db = _new_db()
	var director = _make_director(db)
	assert_true(bool(director.setup(123, true, "standard", "")), "classic setup ok")
	assert_eq(str(director.active_economy_id), "test_economy", "falls back to match_data")
	assert_eq(int(director.state.get_player("player").gold), 100, "classic test gold is 100")
	assert_true(bool(director.restart(789)), "classic restart ok")
	assert_eq(str(director.active_economy_id), "test_economy", "restart stays classic")
	assert_eq(int(director.state.get_player("player").gold), 100, "restart keeps 100")
	director.free()
	db.free()


func test_invalid_explicit_economy_does_not_pollute_active_id() -> void:
	var db = _new_db()
	var director = _make_director(db)
	assert_true(bool(director.setup(123, true, "standard", BG_ECONOMY_ID)), "bg setup ok")
	assert_false(bool(director.setup(456, true, "standard", "no_such_economy")),
		"unknown economy rejected")
	assert_eq(str(director.active_economy_id), BG_ECONOMY_ID, "active id not polluted")
	director.free()
	db.free()
