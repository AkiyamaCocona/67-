extends TestCase

## S19 酒馆经济局域网入口：大厅 5 卡定义 / 参数化 LAN 面板配置 / 经济选择接线。
## 不加载完整主场景，不触发真实网络连接。

const LanPanel := preload("res://scenes/lobby/lan_panel.gd")
const LanBrowse := preload("res://scenes/lobby/lan_browse_view.gd")
const MainBuild := preload("res://scripts/main_build.gd")


## 无 autoload 时的最小 NetSession 替身，供 _net_active_economy_id 动态读取。
class FakeNet extends Node:
	var active_economy_id := ""


func _has_field(obj: Object, field: String) -> bool:
	for prop in obj.get_property_list():
		if str(prop.get("name", "")) == field:
			return true
	return false


func _lobby_source() -> String:
	return FileAccess.get_file_as_string("res://scenes/lobby/lobby.gd")


func test_lobby_has_five_cards_with_locked_fifth_title_and_subtitle() -> void:
	var src := _lobby_source()
	assert_true(src.contains("const BG_LAN_CARD_INDEX := 4"), "bg economy LAN is the fifth card")
	assert_true(src.contains("[\"伍\", \"酒馆联机\", \"3 金起，每回合 +1 至 15\"]"),
		"fifth card title and subtitle locked")
	for seal in ["壹", "贰", "叁", "肆", "伍"]:
		assert_true(src.contains("[\"%s\"," % seal), "card seal %s present" % seal)
	var rows := 0
	for line in src.split("\n"):
		var trimmed := line.strip_edges()
		if trimmed.begins_with("[\"") and trimmed.ends_with("],"):
			rows += 1
	assert_eq(rows, 5, "five mode card definitions")


func test_five_card_focus_loop_wraps_both_ends() -> void:
	var count := 5
	assert_eq(wrapi(count - 1 + 1, 0, count), 0, "down from fifth wraps to first")
	assert_eq(wrapi(0 - 1, 0, count), count - 1, "up from first wraps to fifth")


func test_lan_panel_mode_configs_match_net_contract() -> void:
	var classic: Dictionary = LanPanel.config_for_mode(LanPanel.MODE_STANDARD)
	var bg: Dictionary = LanPanel.config_for_mode(LanPanel.MODE_BG_ECONOMY)
	assert_eq(str(classic["mode_tag"]), "standard_lan", "classic mode tag")
	assert_eq(int(classic["game_port"]), 27015, "classic game port unchanged")
	assert_eq(str(classic["economy_id"]), "", "classic economy id falls back to match data")
	assert_eq(str(bg["mode_tag"]), "bg_economy", "bg economy mode tag")
	assert_eq(int(bg["game_port"]), 27017, "bg economy game port")
	assert_eq(str(bg["economy_id"]), "battlegrounds_economy", "bg economy id")
	assert_eq(str(bg["subtitle"]), "3 金起，每回合 +1 至 15", "panel subtitle matches fifth card")
	# config_for_mode 返回副本，调用方修改不污染静态表。
	bg["game_port"] = 9999
	assert_eq(int(LanPanel.config_for_mode(LanPanel.MODE_BG_ECONOMY)["game_port"]), 27017,
		"mode config table stays immutable")
	assert_eq(str(LanPanel.config_for_mode("unknown")["mode_tag"]), "standard_lan",
		"unknown mode falls back to classic LAN")


func test_browse_view_port_parameterization() -> void:
	var browse = LanBrowse.new()
	browse.configure_for_mode(27017, "酒馆端口 27017")
	assert_eq(browse.game_port, 27017, "browse view game port configured before _ready")
	assert_eq(browse.port_hint, "酒馆端口 27017", "browse view port hint configured")
	browse.reconfigure(27015, "默认端口 27015")
	assert_eq(browse.game_port, 27015, "reconfigure switches back to classic port")
	assert_eq(browse.port_hint, "默认端口 27015", "reconfigure switches hint back")
	browse.free()


func test_main_build_economy_id_prefers_active_session_when_present() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var fake_net := FakeNet.new()
	fake_net.name = "NetSession"
	var temp_main: Node = null
	var temp_net: Node = null
	var net: Node = fake_net
	var before: Variant = null
	var restore_field := false
	var builder := MainBuild.new()
	# 活动场景树中用 tree.root（真实 autoload 或临时 NetSession 子节点）；
	# test_runner 的 _init 阶段无活动 SceneTree，用未入树假 main + 同名子节点走相对路径兜底。
	if tree != null:
		net = tree.root.get_node_or_null("NetSession")
		if net == null:
			temp_net = fake_net
			tree.root.add_child(temp_net)
			net = temp_net
		elif _has_field(net, "active_economy_id"):
			before = net.get("active_economy_id")
			restore_field = true
		builder.setup(tree.root)
	else:
		temp_main = Node.new()
		temp_main.add_child(fake_net)
		builder.setup(temp_main)
	assert_eq(builder._economy_id_for_match({"economy_id": "test_economy"}), "test_economy",
		"empty active economy falls back to match_data")
	net.set("active_economy_id", "battlegrounds_economy")
	assert_eq(builder._economy_id_for_match({"economy_id": "test_economy"}), "battlegrounds_economy",
		"active economy takes priority over match_data")
	net.set("active_economy_id", "")
	assert_eq(builder._economy_id_for_match({"economy_id": "standard_economy"}), "standard_economy",
		"cleared active economy restores match_data")
	# 恢复原值 / 释放临时节点，避免污染后续单测。
	if restore_field:
		net.set("active_economy_id", before)
	if temp_net != null:
		tree.root.remove_child(temp_net)
		temp_net.free()
	if temp_main != null:
		temp_main.free()
	if fake_net != null and fake_net != temp_net:
		fake_net.free()
