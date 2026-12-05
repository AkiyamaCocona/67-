extends SceneTree

## 最小测试运行器：扫描 tests/unit/**/*.gd，实例化并运行 test_* 方法。
## 用法：godot --headless --path . -s tests/test_runner.gd [-- --filter=子串]
## 退出码：0 全部通过；1 有失败；2 测试目录不存在。

const TEST_ROOT := "res://tests/unit"

var _passed := 0
var _failed := 0
var _failures: Array[String] = []


func _init() -> void:
	var filter := _parse_filter()
	print("== 67战棋 test runner ==")
	print("root: %s" % TEST_ROOT)
	if filter != "":
		print("filter: %s" % filter)

	var root_dir := DirAccess.open(TEST_ROOT)
	if root_dir == null:
		printerr("test root not found: %s" % TEST_ROOT)
		quit(2)
		return
	root_dir.list_dir_end()

	_scan(TEST_ROOT, filter)

	print("\n== summary: %d passed, %d failed ==" % [_passed, _failed])
	if _failed > 0:
		printerr("\nFailures:")
		for failure in _failures:
			printerr("  - %s" % failure)
		quit(1)
	else:
		quit(0)


func _parse_filter() -> String:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--filter="):
			return arg.substr("--filter=".length())
	return ""


func _scan(path: String, filter: String) -> void:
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
			_scan(full_path, filter)
		elif entry.ends_with(".gd"):
			if filter == "" or full_path.find(filter) >= 0:
				_run_file(full_path)
		entry = dir.get_next()
	dir.list_dir_end()


func _run_file(path: String) -> void:
	var script: Script = load(path)
	if script == null or not script.can_instantiate():
		_record_failure(path, "<load>", "failed to load script (parse error?)")
		return

	var instance: Object = script.new()
	if instance == null:
		_record_failure(path, "<new>", "failed to instantiate script")
		return

	if not instance.has_method("reset"):
		_record_failure(path, "<reset>", "test script must extend TestCase")
		return

	var methods: Array[Dictionary] = instance.get_method_list()
	var ran_any := false
	for method in methods:
		var method_name: String = method.get("name", "")
		if not method_name.begins_with("test_"):
			continue

		ran_any = true
		instance.call("reset")
		instance.call(method_name)
		var test_failures: Array = instance.get("failures")
		if test_failures.is_empty():
			_passed += 1
			print("PASS %s::%s" % [path.get_file(), method_name])
		else:
			for message in test_failures:
				_record_failure(path, method_name, str(message))

	if not ran_any:
		_record_failure(path, "<none>", "no test_* methods found")


func _record_failure(path: String, method_name: String, message: String) -> void:
	_failed += 1
	var text := "%s::%s: %s" % [path.get_file(), method_name, message]
	_failures.append(text)
	printerr("FAIL %s" % text)
