extends RefCounted

## 宝器外部图片资源（纯表现层）。
## 约定目录：res://assets/art/treasures/<treasure_id>/ground.png（地面宝器令牌立绘）。
## 文件缺失 / 加载失败返回 null，调用方回退矢量立绘。
## 联机不需要新命令或快照字段：treasure_id 由公开快照 ground_treasures[] 下发，
## 客机各自加载本地同一份资源。

const TREASURE_ROOT := "res://assets/art/treasures"
const GROUND_FILE := "ground.png"

## 路径 → Texture2D；失败结果缓存为 null，避免每帧重试 ResourceLoader。
static var _cache: Dictionary = {}


## 地面宝器图片约定路径；treasure_id 为空返回空串。
static func ground_path(treasure_id: String) -> String:
	var id := treasure_id.strip_edges()
	if id == "":
		return ""
	return "%s/%s/%s" % [TREASURE_ROOT, id, GROUND_FILE]


## 读取地面宝器图片纹理；缺失 / 失败返回 null（调用方回退矢量立绘）。
static func ground_texture(treasure_id: String) -> Texture2D:
	var path := ground_path(treasure_id)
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


## 测试或资源热更时清空缓存。
static func clear_cache() -> void:
	_cache.clear()
