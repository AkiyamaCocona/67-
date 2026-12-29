extends RefCounted

## 拖拽控制器：商店/备战席/沙盒棋子拖到棋盘或备战席的引导、落点与提交。
## 由 main.gd 持有；拖拽状态与各视图节点仍挂在 main 上。

const StarRulesScript := preload("res://core/rules/star_rules.gd")
const KeywordRulesScript := preload("res://core/rules/keyword_rules.gd")
const STATUS_SEAL_VIEW := preload("res://scripts/art/status_seal_view.gd")

var _m = null


## main 是 main.gd 实例。
func setup(main) -> void:
	_m = main


func on_shop_drag_started(index: int) -> void:
	if not _m._can_place_now():
		return
	_m._hide_piece_info()
	_m._hide_ground_treasure_info(true)
	_m._cancel_attack_gesture()
	var state = _m._current_match_state()
	var player = state.get_player(_m._display_side())
	if player == null or index < 0 or index >= player.shop_slots.size():
		return
	var slot = player.shop_slots[index]
	if typeof(slot) != TYPE_DICTIONARY or slot.is_empty():
		return
	var piece_id := str(slot.get("piece_id", ""))
	var piece: Dictionary = {}
	var config = _m.get_node_or_null("/root/ConfigDB")
	if config != null:
		piece = config.get_piece(piece_id)
	if piece.is_empty():
		return
	if int(player.gold) < maxi(0, int(piece.get("cost", 0))):
		_m._show_toast("金 币 不 足")
		return
	_m._clear_board_selection()
	var star: int = clampi(int(slot.get("star", 1)), 1, 3)
	var stats := StarRulesScript.stats_for(piece, star, state.star_scaling)
	begin_piece_drag(
		"shop", index, piece_id, piece, star,
		int(stats.get("hp", 0)), int(stats.get("atk", 0)),
		KeywordRulesScript.innate_keywords(piece, star)
	)


## 点击锁格：按顺序花金币解锁；成功后棋盘普通棋子上限 +1。
func on_bench_locked_pressed(index: int) -> void:
	if not _m._can_place_now():
		_m._show_toast("现 在 不 能 解 锁")
		return
	var player = _m._current_match_state().get_player(_m._display_side())
	if player == null:
		return
	var cost: int = player.next_bench_unlock_cost()
	if _m._online:
		if not is_instance_valid(_m._online_turn_flow):
			return
		if _m._online_turn_flow.request_unlock_bench_slot(index):
			if _m._net != null and _m._net.is_host():
				_m._show_toast("解 锁 成 功 · -%d 金 · 棋 盘 上 限 +1" % cost)
			else:
				_m._show_toast("已 提 交 · 等 待 房 主")
		_m._sync_all()
		return
	if not is_instance_valid(_m._local_turn_flow):
		return
	var result: Dictionary = _m._local_turn_flow.unlock_bench_slot(index)
	if not bool(result.get("ok", false)):
		_m._show_toast(bench_unlock_error_text(str(result.get("error_code", ""))))
		_m._sync_all()
		return
	_m._show_toast("解 锁 成 功 · -%d 金 · 棋 盘 上 限 +1" % cost)
	_m._sync_all()


func bench_unlock_error_text(code: String) -> String:
	match code:
		"ERR_NOT_ENOUGH_GOLD":
			return "金 币 不 足"
		"ERR_BENCH_UNLOCK_ORDER":
			return "请 先 解 锁 前 一 个 格 子"
		"ERR_ALREADY_UNLOCKED":
			return "该 格 已 解 锁"
		"ERR_ALL_UNLOCKED":
			return "备 战 席 已 全 部 解 锁"
		"ERR_PENDING_MERGE":
			return "请 先 放 置 合 成 棋 子"
		"ERR_PENDING_CHEST":
			return "请 先 选 择 宝 箱 奖 励"
		"ERR_NOT_YOUR_TURN", "ERR_PHASE":
			return "现 在 不 是 你 的 回 合"
		_:
			return "此 时 不 能 解 锁"


func on_bench_drag_started(index: int, piece_id: String) -> void:
	if not _m._can_place_now():
		return
	_m._hide_piece_info()
	_m._hide_ground_treasure_info(true)
	_m._cancel_attack_gesture()
	var state = _m._current_match_state()
	var player = state.get_player(_m._display_side())
	if player == null or player.bench_piece(index) != piece_id:
		return
	var piece: Dictionary = {}
	var config = _m.get_node_or_null("/root/ConfigDB")
	if config != null:
		piece = config.get_piece(piece_id)
	if piece.is_empty():
		return
	_m._clear_board_selection()
	var star: int = player.bench_star(index)
	var bonuses: Dictionary = player.bench_bonuses(index)
	var stats := StarRulesScript.stats_for(
		piece, star, state.star_scaling, bonuses
	)
	var keywords: Dictionary = KeywordRulesScript.innate_keywords(piece, star)
	var stored_keywords: Dictionary = player.bench_keywords(index)
	for key in stored_keywords:
		keywords[str(key)] = int(stored_keywords[key])
	begin_piece_drag(
		"bench", index, piece_id, piece, star,
		int(stats.get("hp", 0)), int(stats.get("atk", 0)), keywords,
		player.bench_enhancements(index).has(STATUS_SEAL_VIEW.JINGANG_ID)
	)


func on_bench_chest_drag_started(index: int) -> void:
	if not _m._can_place_now():
		return
	_m._hide_piece_info()
	_m._hide_ground_treasure_info(true)
	_m._cancel_attack_gesture()
	var state = _m._current_match_state()
	var player = state.get_player(_m._display_side())
	if player == null or not player.bench_is_chest(index):
		return
	_m._clear_board_selection()
	restore_bench_dim(_m._drag_source, _m._drag_slot)
	_m._drag_source = "bench_chest"
	_m._drag_slot = index
	_m._drag_piece_id = ""
	_m._drag_piece = {}
	if is_instance_valid(_m._drag_layer):
		_m._drag_layer.begin_chest(
			player.bench_chest_rarity(index), _m._piece_token_size()
		)
		_m._drag_layer.set_valid(false, "")
	if is_instance_valid(_m._bench):
		_m._bench.set_occupant_dimmed(index, true)
	refresh_drag_guides()


func begin_piece_drag(
	source: String,
	index: int,
	piece_id: String,
	piece: Dictionary,
	star := 1,
	hp := -1,
	atk := -1,
	keywords: Dictionary = {},
	jingang := false
) -> void:
	restore_bench_dim(_m._drag_source, _m._drag_slot)
	_m._drag_source = source
	_m._drag_slot = index
	_m._drag_piece_id = piece_id
	_m._drag_star = clampi(star, 1, 3)
	_m._drag_piece = piece
	if is_instance_valid(_m._drag_layer):
		var base_hp := -1
		var base_atk := -1
		var state = _m._current_match_state()
		if state != null:
			var base_stats := StarRulesScript.base_stats_for(
				piece, star, state.star_scaling
			)
			base_hp = int(base_stats.get("hp", -1))
			base_atk = int(base_stats.get("atk", -1))
		_m._drag_layer.begin(
			piece, _m._faction_color(piece), _m._piece_token_size(), star, hp, atk,
			base_hp, base_atk, keywords, jingang
		)
		_m._drag_layer.set_valid(false, "")
	if source == "bench" and is_instance_valid(_m._bench):
		_m._bench.set_occupant_dimmed(index, true)
	refresh_drag_guides()


func restore_bench_dim(source: String, slot: int) -> void:
	if (source == "bench" or source == "bench_chest") and slot >= 0 \
		and is_instance_valid(_m._bench):
		_m._bench.set_occupant_dimmed(slot, false)


func refresh_drag_guides() -> void:
	var state = _m._current_match_state()
	if state == null:
		return
	var side = _m._display_side()
	var player = state.get_player(side)
	var chest_drag = _m._drag_source == "bench_chest"
	var sandbox_drag = _m._drag_source == "sandbox"
	if is_instance_valid(_m._board):
		var cells: Array = []
		if sandbox_drag:
			for row in state.board.rows:
				for col in state.board.cols:
					var free_cell := Vector2i(col, row)
					if not state.board.is_occupied(free_cell):
						cells.append(free_cell)
		elif not chest_drag and player != null \
			and player.board_piece_count() < player.board_piece_cap():
			for cell in state.friendly_cells(side):
				if not state.board.is_occupied(cell):
					cells.append(cell)
		_m._board.set_place_targets(cells)

	if is_instance_valid(_m._bench):
		if player != null:
			var from_bench = _m._drag_source == "bench" or chest_drag
			var drop_slots: Array = []
			var swap_slots: Array = []
			player.ensure_bench()
			for i in player.bench.size():
				if player.is_bench_locked(i):
					continue
				if from_bench:
					if i == _m._drag_slot:
						continue
					if player.is_bench_empty(i):
						drop_slots.append(i)
					else:
						swap_slots.append(i)
				elif _m._drag_source == "shop" and player.is_bench_free(i):
					drop_slots.append(i)
			if from_bench or _m._drag_source == "shop":
				_m._bench.set_drag_highlights(drop_slots, swap_slots)
			else:
				_m._bench.clear_drop_highlights()
		else:
			_m._bench.clear_drop_highlights()


