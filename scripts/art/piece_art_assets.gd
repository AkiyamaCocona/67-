extends RefCounted

## 棋子外观图片资源
## 纯表现层：路径为空、文件不存在或加载失败都返回 null，调用方回退原矢量徽记/现状。
## 联机不需要新命令或快照字段：棋子 def_id 本身公开，客机各自加载本地同一份资源。
##
## 每枚普通棋子 4 个用图位置（均位于 res://assets/art/pieces/<faction>/<piece_id>/）：
##   head.png     商店宽卡圆牌内的头部特写（visual.shop_head 可覆盖）
##   shop_bg.png  商店宽卡整卡背景图（visual.shop_bg 可覆盖）
##   token.png    棋盘/备战席令牌图，不超出边框（visual.token 可覆盖，旧 visual.icon 回退）
##   full.png     介绍框完整大图，不裁剪可压过预览边框（visual.full 可覆盖；缺省回退 token）

## 依次尝试的 visual 字段：优先专用令牌插画 token，其次沿用的 icon。
const TOKEN_KEYS := ["token", "icon"]
const SHOP_HEAD_KEYS := ["shop_head"]
const SHOP_BG_KEYS := ["shop_bg"]
const FULL_KEYS := ["full"]
## 法天象地整块法相大图（仅猴哥强化使用；缺图回退 showcase_texture）。
const FATIAN_KEYS := ["fatian"]

## 4 个用图位置的约定文件名与中文标签（缺图提醒用）。
const ART_SLOTS := [
	{"key": "head", "file": "head.png", "label": "商店头像"},
	{"key": "shop_bg", "file": "shop_bg.png", "label": "商店背景"},
	{"key": "token", "file": "token.png", "label": "棋盘令牌"},
	{"key": "full", "file": "full.png", "label": "介绍框大图"},
]

## 路径 → Texture2D；失败结果缓存为 null，避免每帧重试 ResourceLoader。
static var _cache: Dictionary = {}


## 解析棋盘令牌图路径；缺省或非法返回空串。
static func token_path(piece: Dictionary) -> String:
	return _resolve_path(piece, TOKEN_KEYS, "token.png")


## 解析商店圆牌头像路径；缺省或非法返回空串。
static func shop_head_path(piece: Dictionary) -> String:
	return _resolve_path(piece, SHOP_HEAD_KEYS, "head.png")


## 解析商店整卡背景图路径；缺省或非法返回空串。
static func shop_bg_path(piece: Dictionary) -> String:
	return _resolve_path(piece, SHOP_BG_KEYS, "shop_bg.png")


## 解析介绍框完整大图路径；缺省或非法返回空串。
static func full_path(piece: Dictionary) -> String:
	return _resolve_path(piece, FULL_KEYS, "full.png")


## 读取棋盘令牌纹理；缺失/失败返回 null。
static func token_texture(piece: Dictionary) -> Texture2D:
	return texture_for_path(token_path(piece))


## 读取商店圆牌头像纹理；缺失/失败返回 null。
static func shop_head_texture(piece: Dictionary) -> Texture2D:
	return texture_for_path(shop_head_path(piece))


## 读取商店整卡背景纹理；缺失/失败返回 null。
static func shop_bg_texture(piece: Dictionary) -> Texture2D:
	return texture_for_path(shop_bg_path(piece))


## 读取介绍框独立完整大图纹理；缺失/失败返回 null。
static func full_texture(piece: Dictionary) -> Texture2D:
	return texture_for_path(full_path(piece))


## 介绍框实际使用的大图：优先独立 full.png，缺省沿用不裁剪的 token.png；都没有返回 null。
static func showcase_texture(piece: Dictionary) -> Texture2D:
	var full := full_texture(piece)
	if full != null:
		return full
	return token_texture(piece)


## 法天象地整块法相大图路径：visual.fatian 可覆盖，缺省约定 fatian.png。
static func fatian_path(piece: Dictionary) -> String:
	return _resolve_path(piece, FATIAN_KEYS, "fatian.png")


## 法天象地法相纹理：缺图回退复用猴哥现有 full.png / token.png（不程序绘制虚影）。
static func fatian_texture(piece: Dictionary) -> Texture2D:
	var dedicated := texture_for_path(fatian_path(piece))
	if dedicated != null:
		return dedicated
	return showcase_texture(piece)


## 按 4 个用图位置之一解析路径；key 见 ART_SLOTS（head / shop_bg / token / full）。
static func slot_path(piece: Dictionary, slot_key: String) -> String:
	match slot_key:
		"head":
			return shop_head_path(piece)
		"shop_bg":
			return shop_bg_path(piece)
		"token":
			return token_path(piece)
		"full":
			return full_path(piece)
	return ""


## 普通棋子 4 个位置里缺失的 key 列表（按 ART_SLOTS 顺序）；英雄不纳入外部图计划。
static func missing_slots(piece: Dictionary) -> Array:
	var result: Array = []
	if bool(piece.get("is_hero", false)):
		return result
	for slot in ART_SLOTS:
		var key := str(slot["key"])
		var path := slot_path(piece, key)
		if path == "" or not ResourceLoader.exists(path):
			result.append(key)
	return result


## 全部普通棋子的缺图清单：快照式列表 [{id, slots, labels}]，无缺图返回 []。
static func missing_report(pieces: Dictionary) -> Array:
	var out: Array = []
	var ids: Array = pieces.keys()
	ids.sort()
	for id in ids:
		var raw: Variant = pieces[id]
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var piece: Dictionary = raw
		if bool(piece.get("is_hero", false)):
			continue
		var missing := missing_slots(piece)
		if missing.is_empty():
			continue
		var labels: Array = []
		for slot in ART_SLOTS:
			var key := str(slot["key"])
			if missing.has(key):
				labels.append("%s(%s)" % [str(slot["label"]), str(slot["file"])])
		out.append({"id": str(id), "slots": missing, "labels": labels})
	return out


## 启动时主动提醒缺图（开发期）：列出每枚普通棋子缺哪几张；全部齐全则安静。
static func warn_missing_pieces(pieces: Dictionary) -> void:
	var report := missing_report(pieces)
	if report.is_empty():
		return
	var lines := PackedStringArray()
	for row in report:
		var labels: Array = row["labels"]
		var parts := PackedStringArray()
		for label in labels:
			parts.append(str(label))
		lines.append("  - %s：%s" % [str(row["id"]), "、".join(parts)])
	push_warning("[PieceArt] 外部图片缺省（对应位置已回退现状）：\n" + "\n".join(lines))


## 加载页遮罩下预热：把全部普通棋子的 4 个用图位置 + 法天象地大图碰一遍缓存。
## 纯资源缓存预热，不改规则 / 状态；缺图同样缓存为 null（与首次绘制回退一致）。
static func prewarm(pieces: Dictionary) -> void:
	var ids: Array = pieces.keys()
	ids.sort()
	for id in ids:
		var raw: Variant = pieces[id]
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var piece: Dictionary = raw
		if bool(piece.get("is_hero", false)):
			continue
		texture_for_path(shop_head_path(piece))
		texture_for_path(shop_bg_path(piece))
		texture_for_path(token_path(piece))
		texture_for_path(full_path(piece))
		texture_for_path(fatian_path(piece))


## 路径 → 纹理；空路径、文件不存在、非纹理资源均返回 null。
static func texture_for_path(path: String) -> Texture2D:
	if path == "":
		return null
	if _cache.has(path):
		return _cache.get(path) as Texture2D
	var texture: Texture2D = null
	if ResourceLoader.exists(path):
		var loaded: Resource = load(path)
		if loaded is Texture2D:
			texture = loaded as Texture2D
	_cache[path] = texture
	return texture


## 令牌底色覆盖（visual.token_bg，如 "#ffffff"）；缺省或解析失败沿用矢量调色板底色。
static func token_bg_color(piece: Dictionary, fallback: Color) -> Color:
	var raw_visual: Variant = piece.get("visual", {})
	if typeof(raw_visual) != TYPE_DICTIONARY:
		return fallback
	var raw: Variant = (raw_visual as Dictionary).get("token_bg", "")
	if raw == null:
		return fallback
	var text := str(raw).strip_edges()
	if text == "":
		return fallback
	return Color.from_string(text, fallback)


## 商店圆牌头像特写放大倍数（visual.shop_head_zoom，仅该棋子生效；默认 1.0 = 原圆形 cover）。
static func shop_head_zoom(piece: Dictionary) -> float:
	var raw_visual: Variant = piece.get("visual", {})
	if typeof(raw_visual) != TYPE_DICTIONARY:
		return 1.0
	var raw: Variant = (raw_visual as Dictionary).get("shop_head_zoom", 1.0)
	if typeof(raw) != TYPE_INT and typeof(raw) != TYPE_FLOAT:
		return 1.0
	return clampf(float(raw), 1.0, 4.0)


## 商店圆牌头像特写焦点（visual.shop_head_focus = [x, y] UV，仅该棋子生效；默认正中）。
static func shop_head_focus(piece: Dictionary) -> Vector2:
	var center := Vector2(0.5, 0.5)
	var raw_visual: Variant = piece.get("visual", {})
	if typeof(raw_visual) != TYPE_DICTIONARY:
		return center
	var raw: Variant = (raw_visual as Dictionary).get("shop_head_focus", null)
	if typeof(raw) != TYPE_ARRAY:
		return center
	var arr: Array = raw
	if arr.size() < 2:
		return center
	if typeof(arr[0]) != TYPE_INT and typeof(arr[0]) != TYPE_FLOAT:
		return center
	if typeof(arr[1]) != TYPE_INT and typeof(arr[1]) != TYPE_FLOAT:
		return center
	return Vector2(clampf(float(arr[0]), 0.0, 1.0), clampf(float(arr[1]), 0.0, 1.0))


## 商店圆牌头像最终采样 UV：该棋子未配置特写参数时保持原 cover UV 不变。
static func shop_head_uv(piece: Dictionary, uv_full: Vector2) -> Vector2:
	var focus := shop_head_focus(piece)
	var zoom := shop_head_zoom(piece)
	if zoom <= 1.0 and focus.is_equal_approx(Vector2(0.5, 0.5)):
		return uv_full
	return (focus + (uv_full - Vector2(0.5, 0.5)) / zoom).clamp(Vector2.ZERO, Vector2.ONE)


## 测试或资源热更时清空缓存。
static func clear_cache() -> void:
	_cache.clear()


## 显式 visual 字段优先，其次按 faction / id 拼约定路径。
static func _resolve_path(
	piece: Dictionary, explicit_keys: Array, default_file: String
) -> String:
	for key in explicit_keys:
		var explicit := _explicit_res_path(piece, str(key))
		if explicit != "":
			return explicit
	return _convention_path(piece, default_file)


## 取 visual.<key> 的 res:// 路径；空值/非 res:// 一概视为未填。
static func _explicit_res_path(piece: Dictionary, key: String) -> String:
	var raw_visual: Variant = piece.get("visual", {})
	if typeof(raw_visual) != TYPE_DICTIONARY:
		return ""
	var raw_path: Variant = (raw_visual as Dictionary).get(key, "")
	if raw_path == null:
		return ""
	var path := str(raw_path).strip_edges()
	if path.begins_with("res://"):
		return path
	return ""


## 约定目录：res://assets/art/pieces/<faction>/<piece_id>/<file>；缺字段返回空串。
static func _convention_path(piece: Dictionary, file_name: String) -> String:
	var faction := str(piece.get("faction", "")).strip_edges()
	var piece_id := str(piece.get("id", "")).strip_edges()
	if faction == "" or piece_id == "":
		return ""
	return "res://assets/art/pieces/%s/%s/%s" % [faction, piece_id, file_name]
