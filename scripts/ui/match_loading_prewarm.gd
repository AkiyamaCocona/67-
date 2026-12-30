extends RefCounted

## 分帧预热普通棋子外部图：把 PieceArtAssets 的 5 类路径列表分批（默认每帧 4 条）load，
## 每批之间由调用方让出一帧，让加载页动画与主场景渲染持续进行；进度分数驱动真实加载进度。
## 纯表现层（只写 PieceArtAssets 资源缓存，不改规则 / 状态）。

const PIECE_ART_ASSETS := preload("res://scripts/art/piece_art_assets.gd")
const BATCH_SIZE := 4

var _paths: Array = []
var _index := 0


## 按 ConfigDB.pieces 收集全部非英雄棋子的 head/shop_bg/token/full/fatian 路径（去重、稳定排序）。
func setup(pieces: Dictionary) -> void:
	_paths.clear()
	_index = 0
	var ids: Array = pieces.keys()
	ids.sort()
	for id in ids:
		var raw: Variant = pieces[id]
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var piece: Dictionary = raw
		if bool(piece.get("is_hero", false)):
			continue
		_collect_piece_paths(piece)


func _collect_piece_paths(piece: Dictionary) -> void:
	var candidates := [
		PIECE_ART_ASSETS.shop_head_path(piece),
		PIECE_ART_ASSETS.shop_bg_path(piece),
		PIECE_ART_ASSETS.token_path(piece),
		PIECE_ART_ASSETS.full_path(piece),
		PIECE_ART_ASSETS.fatian_path(piece),
	]
	for raw_path in candidates:
		var path := str(raw_path)
		if path != "" and not _paths.has(path):
			_paths.append(path)


func total() -> int:
	return _paths.size()


func remaining() -> int:
	return maxi(0, _paths.size() - _index)


func fraction() -> float:
	if _paths.is_empty():
		return 1.0
	return clampf(float(_index) / float(_paths.size()), 0.0, 1.0)


## 加载下一批路径到缓存；返回加载后是否还有剩余（false = 已完成整轮到尾）。
func load_next_batch(batch_size: int = BATCH_SIZE) -> bool:
	var step := maxi(1, batch_size)
	var end := mini(_paths.size(), _index + step)
	while _index < end:
		PIECE_ART_ASSETS.texture_for_path(str(_paths[_index]))
		_index += 1
	return _index < _paths.size()


## 分帧预热入口（staged 路径）：每帧加载一批并回报阶段分数；加载层中止/视图失效返回 false。
static func run_staged(view, overlay) -> bool:
	var config = view.get_node_or_null("/root/ConfigDB")
	if config == null:
		return true
	var pieces: Variant = config.get("pieces")
	if typeof(pieces) != TYPE_DICTIONARY:
		return true
	var prewarm = new()
	prewarm.setup(pieces)
	while true:
		if not is_instance_valid(view) or not bool(overlay.call("is_active")):
			return false
		var more: bool = prewarm.load_next_batch()
		overlay.set_stage_fraction(prewarm.fraction())
		if not more:
			return true
		await view.get_tree().process_frame
	return true
