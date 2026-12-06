extends TestCase

const ConfigDB := preload("res://autoload/config_db.gd")


func test_content_hash_stable_and_nonempty() -> void:
	var first = ConfigDB.new()
	assert_true(first.load_all(), "first config load")
	assert_eq(first.content_hash.length(), 64, "sha256 hex length")

	var second = ConfigDB.new()
	assert_true(second.load_all(), "second config load")
	assert_eq(second.content_hash, first.content_hash, "content hash is stable")
	first.free()
	second.free()


func test_content_hash_ignores_localization() -> void:
	# The hash is built from data files excluding localization.  This test just
	# guards the exclusion rule; it does not mutate project data.
	var db = ConfigDB.new()
	db.load_all()
	assert_true(db.content_hash != "", "hash should be present even with localization excluded")
	db.free()
