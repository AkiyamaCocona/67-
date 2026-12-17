extends RefCounted

## 火眼金睛双眼位置：从棋子令牌外部插画自动识别双眼中心（纯视图，无规则/状态）。
## 识别：在面部 ROI 找成对的低饱和白色眼白块（忽略透明背景），
## 再在每只眼睛朝鼻梁内侧取虹膜/瞳孔暗区质心；结果按纹理缓存。
## 识别失败时回退到当前猴哥 token.png 的实测归一化双眼坐标。

const ART_ASSETS := preload("res://scripts/art/piece_art_assets.gd")
const PIECE_ART := preload("res://scripts/art/piece_art.gd")

const FALLBACK_UV := {
	"left": Vector2(255.4 / 512.0, 222.3 / 512.0),
	"right": Vector2(283.4 / 512.0, 221.9 / 512.0),
}
const ROI_X_MIN := 0.34
const ROI_X_MAX := 0.68
const ROI_Y_MIN := 0.34
const ROI_Y_MAX := 0.54
const MIN_WHITE_AREA := 6
const MIN_DARK_ADJACENT := 6
const MAX_BLOB_SPAN := 0.08
const DARK_SEARCH_RADIUS := 0.035
const IRIS_INWARD_REACH := 0.025
const PAIR_MIN_GAP := 0.035
const PAIR_MAX_GAP := 0.115
const PAIR_MAX_DY := 0.03
const PAIR_IDEAL_GAP := 0.075

static var _cache: Dictionary = {}


## 返回相对棋子视图中心、以令牌边长 s 为单位的双眼偏移：{left: Vector2, right: Vector2}。
static func view_offsets(piece: Dictionary) -> Dictionary:
	return view_offsets_from_uv(eye_uv_for_piece(piece))


static func eye_uv_for_piece(piece: Dictionary) -> Dictionary:
	return eye_uv(ART_ASSETS.token_texture(piece))


static func eye_uv(texture: Texture2D) -> Dictionary:
	if texture == null:
		return FALLBACK_UV.duplicate()
	var key := texture.resource_path
	if key == "":
		key = "id:%d" % texture.get_instance_id()
	if _cache.has(key):
		return _cache[key]
	var detected := _detect_from_texture(texture)
	var result: Dictionary = detected if not detected.is_empty() else FALLBACK_UV.duplicate()
	_cache[key] = result
	return result


static func view_offsets_from_uv(uv: Dictionary) -> Dictionary:
	var ratio: float = PIECE_ART.TOKEN_ART_RATIO
	var shift: float = PIECE_ART.TOKEN_ART_Y_SHIFT
	var out := {}
	for key in ["left", "right"]:
		var p: Vector2 = uv.get(key, FALLBACK_UV[key])
		out[key] = Vector2((p.x - 0.5) * ratio, shift + (p.y - 0.5) * ratio)
	return out


static func clear_cache() -> void:
	_cache.clear()


static func _detect_from_texture(texture: Texture2D) -> Dictionary:
	var img := texture.get_image()
	if img == null or img.is_empty():
		return {}
	if img.is_compressed() and img.decompress() != OK:
		return {}
	var w := img.get_width()
	var h := img.get_height()
	var s := float(mini(w, h))
	var pair := _pick_eye_pair(_find_white_blobs(img, s), s)
	if pair.is_empty():
		return {}
	var result := {}
	for key in ["left", "right"]:
		var inward := 1.0 if key == "left" else -1.0
		var center := _iris_center(img, s, pair[key], inward)
		result[key] = Vector2(center.x / float(w), center.y / float(h))
	return result


static func _find_white_blobs(img: Image, s: float) -> Array:
	var w := img.get_width()
	var h := img.get_height()
	var whites := {}
	for y in range(int(h * ROI_Y_MIN), int(h * ROI_Y_MAX)):
		for x in range(int(w * ROI_X_MIN), int(w * ROI_X_MAX)):
			if _is_white(img.get_pixel(x, y)):
				whites[Vector2i(x, y)] = true
	var seen := {}
	var blobs: Array = []
	for p in whites.keys():
		if seen.has(p):
			continue
		var comp := _flood_component(p, whites, seen)
		var blob := _blob_from_component(img, comp, s)
		if not blob.is_empty():
			blobs.append(blob)
	return blobs


static func _flood_component(start: Vector2i, whites: Dictionary, seen: Dictionary) -> Array:
	var stack: Array = [start]
	seen[start] = true
	var comp: Array = []
	while not stack.is_empty():
		var q: Vector2i = stack.pop_back()
		comp.append(q)
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = q + d
			if whites.has(n) and not seen.has(n):
				seen[n] = true
				stack.append(n)
	return comp


static func _blob_from_component(img: Image, comp: Array, s: float) -> Dictionary:
	if comp.size() < MIN_WHITE_AREA:
		return {}
	var sum := Vector2.ZERO
	var min_p := Vector2(1e9, 1e9)
	var max_p := Vector2(-1e9, -1e9)
	for q in comp:
		var v := Vector2(q.x, q.y)
		sum += v
		min_p = Vector2(minf(min_p.x, v.x), minf(min_p.y, v.y))
		max_p = Vector2(maxf(max_p.x, v.x), maxf(max_p.y, v.y))
	var bw := max_p.x - min_p.x + 1.0
	var bh := max_p.y - min_p.y + 1.0
	if bw > s * MAX_BLOB_SPAN or bh > s * MAX_BLOB_SPAN:
		return {}
	return {
		"center": sum / float(comp.size()),
		"box": Rect2(min_p, Vector2(bw, bh)),
		"dark_near": _count_dark_adjacent(img, min_p, max_p, s),
	}


## 白色眼白左右两侧紧邻的暗像素数量（虹膜/瞳孔/眼眶），用于排除零散高光。
static func _count_dark_adjacent(
	img: Image, min_p: Vector2, max_p: Vector2, s: float
) -> int:
	var w := img.get_width()
	var h := img.get_height()
	var radius := int(maxf(3.0, s * DARK_SEARCH_RADIUS))
	var count := 0
	for y in range(int(min_p.y), int(max_p.y) + 1):
		for x in range(int(min_p.x) - radius, int(max_p.x) + radius + 1):
			if x < 0 or x >= w or y < 0 or y >= h:
				continue
			if x >= int(min_p.x) and x <= int(max_p.x):
				continue
			var c := img.get_pixel(x, y)
			if c.a > 0.5 and _lum(c) < 0.30:
				count += 1
	return count


static func _pick_eye_pair(blobs: Array, s: float) -> Dictionary:
	var best := {}
	var best_score := -1e9
	for i in blobs.size():
		for j in range(i + 1, blobs.size()):
			var score := _pair_score(blobs[i], blobs[j], s)
			if score <= best_score:
				continue
			best_score = score
			var left: Dictionary = blobs[i]
			var right: Dictionary = blobs[j]
			if right["center"].x < left["center"].x:
				var tmp := left
				left = right
				right = tmp
			best = {"left": left, "right": right}
	return best


static func _pair_score(a: Dictionary, b: Dictionary, s: float) -> float:
	if int(a["dark_near"]) < MIN_DARK_ADJACENT or int(b["dark_near"]) < MIN_DARK_ADJACENT:
		return -1e9
	var ca: Vector2 = a["center"]
	var cb: Vector2 = b["center"]
	var dx := absf(cb.x - ca.x)
	var dy := absf(cb.y - ca.y)
	if dx < s * PAIR_MIN_GAP or dx > s * PAIR_MAX_GAP or dy > s * PAIR_MAX_DY:
		return -1e9
	return float(mini(int(a["dark_near"]), int(b["dark_near"]))) \
		- dy * 8.0 - absf(dx - s * PAIR_IDEAL_GAP) * 4.0


## 眼睛中心：白色眼白朝鼻梁内侧展开的条带里，虹膜/瞳孔暗区质心。
static func _iris_center(img: Image, s: float, blob: Dictionary, inward: float) -> Vector2:
	var box: Rect2 = blob["box"]
	var reach := s * IRIS_INWARD_REACH
	var x0 := int(box.position.x) if inward > 0.0 else int(box.position.x - reach)
	var x1 := int(box.end.x + reach) if inward > 0.0 else int(box.end.x)
	var w := img.get_width()
	var h := img.get_height()
	var sum := Vector2.ZERO
	var count := 0
	for y in range(maxi(0, int(box.position.y)), mini(h - 1, int(box.end.y)) + 1):
		for x in range(maxi(0, x0), mini(w - 1, x1) + 1):
			if not _is_iris_pixel(img.get_pixel(x, y)):
				continue
			sum += Vector2(x, y)
			count += 1
	if count == 0:
		return blob["center"]
	return sum / float(count)


static func _is_white(c: Color) -> bool:
	if c.a <= 0.5:
		return false
	return _lum(c) > 0.78 and _chroma(c) < 0.16


static func _is_iris_pixel(c: Color) -> bool:
	if c.a <= 0.5:
		return false
	var lum := _lum(c)
	if lum < 0.28:
		return true
	return lum < 0.44 and c.r > c.g and c.g >= c.b and c.r - c.b > 0.16


static func _lum(c: Color) -> float:
	return c.r * 0.3 + c.g * 0.6 + c.b * 0.1


static func _chroma(c: Color) -> float:
	return maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))
