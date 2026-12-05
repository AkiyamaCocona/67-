class_name TestCase
extends RefCounted

## 最小断言基类。测试脚本继承它，方法名以 test_ 开头。
## 运行器会调用 reset()，执行每个 test_*，再读取 failures。

var failures: Array[String] = []


func reset() -> void:
	failures.clear()


func fail(message: String) -> void:
	failures.append(message)


func assert_true(condition: bool, message := "") -> void:
	if not condition:
		fail(message if message != "" else "expected true")


func assert_false(condition: bool, message := "") -> void:
	if condition:
		fail(message if message != "" else "expected false")


func assert_eq(actual: Variant, expected: Variant, message := "") -> void:
	if actual != expected:
		fail("%s: expected %s, got %s" % [
			message if message != "" else "assert_eq",
			str(expected),
			str(actual),
		])


func assert_ne(actual: Variant, unexpected: Variant, message := "") -> void:
	if actual == unexpected:
		fail("%s: did not expect %s" % [
			message if message != "" else "assert_ne",
			str(unexpected),
		])


func assert_almost_eq(actual: float, expected: float, tolerance := 0.0001, message := "") -> void:
	if absf(actual - expected) > tolerance:
		fail("%s: expected %f ± %f, got %f" % [
			message if message != "" else "assert_almost_eq",
			expected,
			tolerance,
			actual,
		])


func assert_gt(actual: float, threshold: float, message := "") -> void:
	if not actual > threshold:
		fail("%s: expected > %f, got %f" % [
			message if message != "" else "assert_gt",
			threshold,
			actual,
		])


func assert_ge(actual: float, threshold: float, message := "") -> void:
	if not actual >= threshold:
		fail("%s: expected >= %f, got %f" % [
			message if message != "" else "assert_ge",
			threshold,
			actual,
		])


func assert_lt(actual: float, threshold: float, message := "") -> void:
	if not actual < threshold:
		fail("%s: expected < %f, got %f" % [
			message if message != "" else "assert_lt",
			threshold,
			actual,
		])


func assert_le(actual: float, threshold: float, message := "") -> void:
	if not actual <= threshold:
		fail("%s: expected <= %f, got %f" % [
			message if message != "" else "assert_le",
			threshold,
			actual,
		])
