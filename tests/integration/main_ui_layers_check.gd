extends SceneTree

## Headless check: main 的屏幕级 UI 层都从 scripts/ui/ui_layers.gd 取层级，
## 且实际节点的绘制顺序符合层级表（新增 UI 时在这里补一行）。
## 用法：godot --headless --path . -s tests/integration/main_ui_layers_check.gd

const UiLayers := preload("res://scripts/ui/ui_layers.gd")


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	await process_frame
	var host := Control.new()
	host.size = Vector2(1600, 1000)
	root.add_child(host)

	var main = load("res://scripts/main.gd").new()
	main.size = Vector2(1600, 1000)
	host.add_child(main)
	await process_frame
	await process_frame

	var hud = main._current_hud()
	if not is_instance_valid(hud):
		_fail("main did not build the turn HUD")
		return

	var layers := [
		["attack arrow", main._attack_arrow, UiLayers.ATTACK_ARROW],
		["bench", main._bench, UiLayers.BENCH],
		["shop", main._shop, UiLayers.SHOP],
		["gold purse", main._gold_purse, UiLayers.GOLD_PURSE],
		["right column", main._right_group, UiLayers.RIGHT_COLUMN],
		["turn HUD", hud, UiLayers.TURN_HUD],
		["merge prompt", main._merge_prompt, UiLayers.MERGE_PROMPT],
		["merge animation", main._merge_animation, UiLayers.MERGE_ANIMATION],
		["bench swap", main._bench_swap_animation, UiLayers.BENCH_SWAP],
		["drag shadow", main._drag_layer, UiLayers.DRAG_SHADOW],
		["match result", main._result_view, UiLayers.MATCH_RESULT],
		["sell shovel", main._sell_shovel, UiLayers.SELL_SHOVEL],
		["hover hint", main._piece_info, UiLayers.HOVER_HINT],
		["ground treasure info", main._ground_treasure_info_tip, UiLayers.HOVER_HINT],
		["skill menu", main._skill_menu, UiLayers.SKILL_MENU],
		["treasure menu", main._treasure_menu, UiLayers.SKILL_MENU],
		["sandbox stat menu", main._sandbox_stat_menu, UiLayers.SKILL_MENU],
		["chest animation", main._chest_animation, UiLayers.CHEST_ANIMATION],
		["chest overlay", main._chest_reward, UiLayers.CHEST_OVERLAY],
		["targeting focus", main._targeting_focus, UiLayers.TARGETING_FOCUS],
		["toast", main._toast, UiLayers.TOAST],
		["settings", main._settings, UiLayers.SETTINGS],
	]
	# 「仓」页签只在单机沙盒模式创建。
	if is_instance_valid(main._warehouse_tab):
		layers.insert(5, ["warehouse tab", main._warehouse_tab, UiLayers.WAREHOUSE_TAB])

	var previous := -1
	for entry in layers:
		var label := str(entry[0])
		var node = entry[1]
		var expected := int(entry[2])
		if not is_instance_valid(node):
			_fail("missing layer node: " + label)
			return
		if node.z_index != expected:
			_fail("%s z_index=%d, expected %d from UiLayers" % [
				label, node.z_index, expected
			])
			return
		if node.z_index < previous:
			_fail("%s (%d) renders below the previous layer (%d)" % [
				label, node.z_index, previous
			])
			return
		previous = node.z_index

	print("main ui layers check: OK")
	quit(0)


func _fail(message: String) -> void:
	printerr("main ui layers check FAIL: " + message)
	quit(1)
