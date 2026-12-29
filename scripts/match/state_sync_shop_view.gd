extends RefCounted

## 商店视图条目组装与阵营色（从 main_state_sync.gd 等价抽出以守行数红线）：
## 只读 state/ConfigDB 公开数据，不建节点、不改规则；由 main_state_sync 同名入口委派。

static func shop_slot_entries(main, player) -> Array:
	var entries: Array = []
	var config = main.get_node_or_null("/root/ConfigDB")
	for slot in player.shop_slots:
		if typeof(slot) != TYPE_DICTIONARY or slot.is_empty():
			entries.append({"empty": true})
			continue
		var piece_id := str(slot.get("piece_id", ""))
		var piece: Dictionary = {}
		if config != null:
			piece = config.get_piece(piece_id)
		var rarity := int(piece.get("rarity", 0))
		var star := int(slot.get("star", 1))
		var cost_value := int(piece.get("cost", 0))
		entries.append({
			"empty": false,
			"piece_id": piece_id,
			"piece": piece,
			"color": faction_color(main, piece),
			"name": main._piece_display_name(piece, piece_id),
			"subtitle": "稀有度 %s · %d 星" % [main.ShopLayoutScript.level_char_for(rarity), star],
			"cost": main.ShopStyleScript.cost_text(cost_value),
			"disc": main.ShopLayoutScript.level_char_for(rarity),
		})
	return entries


static func faction_color(main, piece: Dictionary) -> Color:
	var config = main.get_node_or_null("/root/ConfigDB")
	var faction_id := str(piece.get("faction", ""))
	if config != null and config.factions.has(faction_id):
		var color_text := str(config.factions[faction_id].get("color", ""))
		if Color.html_is_valid(color_text):
			return Color(color_text)
	return Color("#3f493f")
