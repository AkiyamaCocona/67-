extends SceneTree

## 透明插画深色底预览：把 head.png / token.png / full.png 的透明底叠到深墨绿上并导出 PNG，
## 专门用来肉眼检查「被翎子/头冠/肢体围住的封闭白底没扣干净」这类问题。
## 用法（可 headless）：
##   godot --headless --path . -s tests/visual/piece_art_cutout_preview.gd
## 输出：user://piece_art_cutout_preview/<faction>/<piece>/<file>.png
## 验收时逐张打开确认：白色块只应出现在云、眼白、高光、牙齿等刻意保留的白色填充内。

const ART_ROOT := "res://assets/art/pieces"
const SLOT_FILES := ["head.png", "token.png", "full.png"]
const OUT_ROOT := "user://piece_art_cutout_preview"
const DARK_BG := Color8(40, 90, 60, 255)


func _init() -> void:
	call_deferred("_run")


func _run() -> void:
	var rel_paths: Array[String] = []
	_collect_slot_files(ART_ROOT, "", rel_paths)
	var abs_out := ProjectSettings.globalize_path(OUT_ROOT)
	for rel in rel_paths:
		var abs_src := ProjectSettings.globalize_path(ART_ROOT.path_join(rel))
		var image := _preview(abs_src)
		if image == null:
			printerr("CUTOUT PREVIEW FAILED %s" % rel)
			continue
		var out_path := abs_out.path_join(rel)
		DirAccess.make_dir_recursive_absolute(out_path.get_base_dir())
		var error := image.save_png(out_path)
		print("CUTOUT PREVIEW %s -> %s error=%s" % [rel, out_path, str(error)])
	print("CUTOUT PREVIEW DONE %d files" % rel_paths.size())
	quit(0)


func _preview(path: String) -> Image:
	if not FileAccess.file_exists(path):
		return null
	var src := Image.load_from_file(path)
	if src == null:
		return null
	src.convert(Image.FORMAT_RGBA8)
	var dst := Image.create(src.get_width(), src.get_height(), false, Image.FORMAT_RGBA8)
	dst.fill(DARK_BG)
	dst.blend_rect(src, Rect2i(Vector2i.ZERO, src.get_size()), Vector2i.ZERO)
	return dst


func _collect_slot_files(dir_path: String, rel_dir: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry.begins_with("."):
			entry = dir.get_next()
			continue
		var full_path := dir_path.path_join(entry)
		var rel_path := entry if rel_dir == "" else rel_dir.path_join(entry)
		if dir.current_is_dir():
			_collect_slot_files(full_path, rel_path, out)
		elif SLOT_FILES.has(entry):
			out.append(rel_path)
		entry = dir.get_next()
	dir.list_dir_end()
