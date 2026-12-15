extends TestCase

## 静态门面守卫：tests/ 下对 main 私有成员（main._xxx）的引用必须在 scripts/main.gd 中声明。
## main.gd 拆分/改名后先跑 test_runner 即可暴露过时集成检查，不必等手动跑某个检查卡死。
## 只扫描代码 token；注释与字符串字面量不参与匹配。

const MAIN_SCRIPT_PATH := "res://scripts/main.gd"
const TESTS_ROOT := "res://tests"
const SELF_PATH := "res://tests/unit/view/test_main_facade_refs.gd"


func test_tests_only_reference_existing_main_facade_members() -> void:
	var main_source := FileAccess.get_file_as_string(MAIN_SCRIPT_PATH)
	assert_true(main_source != "", "main.gd should be readable")
	var members := _main_members(main_source)
	assert_true(members.has("_sync_all"), "main.gd member parser should find _sync_all")

	var files: Array[String] = []
	_collect_gd_files(TESTS_ROOT, files)
	assert_true(files.size() > 0, "should find test scripts under tests/")

	var problems: Array[String] = []
	for path in files:
		if path == SELF_PATH:
			continue
		var source := FileAccess.get_file_as_string(path)
		var seen := {}
		for member_name in _missing_refs(source, members):
			if seen.has(member_name):
				continue
			seen[member_name] = true
			problems.append("%s -> main.%s" % [path, member_name])
	assert_true(
		problems.is_empty(),
		"stale main facade references (update tests or main.gd facade):\n  "
		+ "\n  ".join(problems)
	)


func test_detector_flags_missing_members_and_ignores_noise() -> void:
	var members := {"_ok": true}
	assert_true(_missing_refs("main._ok()\n", members).is_empty(), "known member passes")
	var missing := _missing_refs("main._gone()\n", members)
	assert_eq(missing.size(), 1, "unknown member should be reported once")
	if missing.size() == 1:
		assert_eq(missing[0], "_gone", "reported member name")
	assert_true(_missing_refs("# main._gone()\n", members).is_empty(), "comments ignored")
	assert_true(
		_missing_refs('var msg := "main._gone()"\n', members).is_empty(),
		"string literals ignored"
	)
	assert_true(
		_missing_refs("other.main._gone()\n", members).is_empty(),
		"only the main receiver is scanned"
	)


func _main_members(source: String) -> Dictionary:
	var members := {}
	var regex := RegEx.new()
	if regex.compile(
		"(?m)^(?:static\\s+)?(?:var|func|const|signal)\\s+([A-Za-z_][A-Za-z0-9_]*)"
	) != OK:
		return members
	for found in regex.search_all(source):
		members[found.get_string(1)] = true
	return members


func _missing_refs(source: String, members: Dictionary) -> Array[String]:
	var missing: Array[String] = []
	var regex := RegEx.new()
	if regex.compile("(?<![A-Za-z0-9_.])main\\.(_[A-Za-z0-9_]+)") != OK:
		return missing
	for found in regex.search_all(_strip_comments_and_strings(source)):
		var member_name := found.get_string(1)
		if not members.has(member_name):
			missing.append(member_name)
	return missing


## 去掉 GDScript 注释与字符串字面量，避免注释/提示文本里的旧方法名误报。
func _strip_comments_and_strings(source: String) -> String:
	var out := ""
	var i := 0
	var length := source.length()
	while i < length:
		var ch := source[i]
		if ch == "#":
			while i < length and source[i] != "\n":
				i += 1
		elif ch == "\"" or ch == "'":
			var quote := ch
			i += 1
			while i < length:
				if source[i] == "\\":
					i += 2
					continue
				if source[i] == quote:
					i += 1
					break
				if source[i] == "\n":
					break
				i += 1
			out += " "
		else:
			out += ch
			i += 1
	return out


func _collect_gd_files(path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry.begins_with("."):
			entry = dir.get_next()
			continue
		var full_path := path.path_join(entry)
		if dir.current_is_dir():
			_collect_gd_files(full_path, out)
		elif entry.ends_with(".gd"):
			out.append(full_path)
		entry = dir.get_next()
	dir.list_dir_end()
