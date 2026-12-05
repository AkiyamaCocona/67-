extends "res://tests/test_case.gd"

## 冒烟测试：验证测试运行器本身可用。
## 不依赖游戏逻辑，先保证 CI/headless 能跑。


func test_math() -> void:
	assert_eq(1 + 1, 2)


func test_string() -> void:
	assert_true("67".is_valid_int())
	assert_false("abc".is_valid_int())


func test_float_tolerance() -> void:
	assert_almost_eq(0.1 + 0.2, 0.3, 0.0001)


func test_collections() -> void:
	var values: Array[int] = [1, 2, 3]
	assert_eq(values.size(), 3)
	assert_eq(values[1], 2)
