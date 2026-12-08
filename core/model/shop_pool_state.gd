class_name ShopPoolState
extends RefCounted

## 共享商店池（纯数据）。
## 每枚 shop_eligible 棋子按 rarity 获得固定份数；双方共用一个池，整局不重置。
## 只存数据与派生查询，不碰场景树、输入、文件 IO。

var slots := 5
var initial: Dictionary = {}    # piece_id -> 初始份数
var remaining: Dictionary = {}  # piece_id -> 池中可用份数
var rarity: Dictionary = {}     # piece_id -> rarity 1–5
var order: Array[String] = []   # 确定性抽取顺序（来自 shop_pool.entries）
var seed_value := 0


## 用 shop_pool 数据与 ConfigDB.pieces 建立池；失败返回 false。
func setup(pool_data: Dictionary, pieces: Dictionary) -> bool:
	# 当前只实现全池按份数加权 + 同店允许重复；其他模式未实现前直接拒绝。
	if str(pool_data.get("draw_mode", "flat_copies")) != "flat_copies":
		return false
	if not bool(pool_data.get("allow_duplicates", true)):
		return false
	slots = maxi(1, int(pool_data.get("slots", 5)))
	initial.clear()
	remaining.clear()
	rarity.clear()
	order.clear()

	var copies_by_rarity: Dictionary = pool_data.get("copies_by_rarity", {})
	var entries: Array = pool_data.get("entries", [])
	for entry in entries:
		if typeof(entry) != TYPE_DICTIONARY:
			return false
		var piece_id := str(entry.get("piece_id", ""))
		if piece_id == "" or not pieces.has(piece_id):
			return false
		var piece: Dictionary = pieces[piece_id]
		if bool(piece.get("is_hero", false)):
			return false
		var flags: Dictionary = piece.get("flags", {})
		if not bool(flags.get("shop_eligible", true)):
			return false

		var piece_rarity := int(piece.get("rarity", 0))
		if piece_rarity < 1 or piece_rarity > 5:
			return false

		var copies := int(entry.get("copies", copies_by_rarity.get(str(piece_rarity), 0)))
		if copies <= 0:
			return false

		if initial.has(piece_id):
			return false
		initial[piece_id] = copies
		remaining[piece_id] = copies
		rarity[piece_id] = piece_rarity
		order.append(piece_id)

	return not order.is_empty()


func total_remaining() -> int:
	var total := 0
	for piece_id in order:
		total += int(remaining.get(piece_id, 0))
	return total


## 供联机公开信息使用：每枚棋子是否已经无货（含被双方商店占用的份数）。
func sold_out_flags() -> Dictionary:
	var flags: Dictionary = {}
	for piece_id in order:
		flags[piece_id] = int(remaining.get(piece_id, 0)) <= 0
	return flags


func duplicate_remaining() -> Dictionary:
	return remaining.duplicate(true)
