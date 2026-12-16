extends TestCase

## 定海神针普攻表现的纯几何/时序：时长、棋子腾空、棒子从天上（远端更粗、投影更短）
## 砸到目标格后水平变长，收势淡出归零。

const FxScript := preload("res://scripts/board/dinghai_strike_fx.gd")
const GroundScript := preload("res://scripts/board/dinghai_strike_ground_fx.gd")

const TOKEN := 64.0
const BASE_CENTER := Vector2(100.0, 300.0)
const TARGET_ADJACENT := Vector2(172.0, 300.0)
const TARGET_DISTANT := Vector2(244.0, 300.0)
const DIR := Vector2.RIGHT


func test_timeline_constants_are_snappy_and_synced() -> void:
	assert_almost_eq(FxScript.HIT_TIME, 0.32, 0.0001, "hit frame at 0.32s")
	assert_ge(FxScript.TOTAL_TIME, 0.58, "total duration in confirmed 0.58-0.62 range")
	assert_le(FxScript.TOTAL_TIME, 0.62, "total duration in confirmed 0.58-0.62 range")
	assert_true(FxScript.CHARGE_TIME < FxScript.RISE_END, "charge then rise")
	assert_true(FxScript.RISE_END < FxScript.HIT_TIME, "rise then slam")
	assert_true(FxScript.HIT_TIME < FxScript.RECOVER_START, "hit then recover")
	assert_true(FxScript.RECOVER_START < FxScript.RETRACT_END, "recover then retract")
	assert_true(FxScript.RETRACT_END <= FxScript.TOTAL_TIME, "retract ends before total")
	assert_almost_eq(GroundScript.HIT_TIME, FxScript.HIT_TIME, 0.0001,
		"ground layer shares the hit frame")


func test_piece_lifts_slightly_and_returns_to_cell() -> void:
	assert_eq(FxScript.piece_offset(0.0, TOKEN, DIR), Vector2.ZERO, "starts on cell")
	var peak: Vector2 = FxScript.piece_offset(FxScript.RISE_END, TOKEN, DIR)
	assert_gt(peak.length(), TOKEN * 0.40, "piece rises visibly")
	assert_lt(peak.y, -TOKEN * 0.35, "lift is upward on screen")
	assert_eq(FxScript.piece_offset(FxScript.HIT_TIME, TOKEN, DIR), Vector2.ZERO,
		"piece is back on its cell at hit frame")
	assert_eq(FxScript.piece_offset(FxScript.TOTAL_TIME, TOKEN, DIR), Vector2.ZERO,
		"piece stays on cell after recover")


func test_rod_is_foreshortened_and_thick_aloft_then_longer_and_horizontal() -> void:
	var aloft: Dictionary = FxScript.rod_pose(
		FxScript.RISE_END - 0.01, BASE_CENTER, TARGET_ADJACENT, TOKEN, DIR)
	var hit: Dictionary = FxScript.rod_pose(
		FxScript.HIT_TIME, BASE_CENTER, TARGET_ADJACENT, TOKEN, DIR)
	var aloft_len: float = (aloft["base"] as Vector2).distance_to(aloft["tip"] as Vector2)
	var hit_len: float = (hit["base"] as Vector2).distance_to(hit["tip"] as Vector2)
	assert_gt(float(aloft["w_tip"]), float(hit["w_tip"]),
		"sky end is thicker (closer to viewer) than ground end")
	assert_gt(aloft_len, 0.0, "rod visible while aloft")
	assert_gt(hit_len, aloft_len,
		"horizontal slam increases projected rod length for adjacent target")
	assert_almost_eq((hit["tip"] as Vector2).distance_to(TARGET_ADJACENT), 0.0, 0.001,
		"rod tip lands exactly on target cell center")
	var hit_far: Dictionary = FxScript.rod_pose(
		FxScript.HIT_TIME, BASE_CENTER, TARGET_DISTANT, TOKEN, DIR)
	var hit_far_len: float = (hit_far["base"] as Vector2).distance_to(
		hit_far["tip"] as Vector2)
	assert_gt(hit_far_len, hit_len, "2-cell target gets a longer horizontal rod")


func test_rod_fades_in_and_out_without_lingering() -> void:
	assert_almost_eq(float(FxScript.rod_pose(0.0, BASE_CENTER, TARGET_ADJACENT, TOKEN, DIR)
		.get("alpha", 1.0)), 0.0, 0.001, "rod hidden at start")
	var mid: float = float(FxScript.rod_pose(
		FxScript.CHARGE_TIME, BASE_CENTER, TARGET_ADJACENT, TOKEN, DIR).get("alpha", 0.0))
	assert_gt(mid, 0.0, "rod fades in during charge")
	var hit_alpha: float = float(FxScript.rod_pose(
		FxScript.HIT_TIME, BASE_CENTER, TARGET_ADJACENT, TOKEN, DIR).get("alpha", 0.0))
	assert_almost_eq(hit_alpha, 1.0, 0.001, "rod fully visible at hit")
	var end_pose: Dictionary = FxScript.rod_pose(
		FxScript.TOTAL_TIME, BASE_CENTER, TARGET_ADJACENT, TOKEN, DIR)
	assert_almost_eq(float(end_pose.get("alpha", 1.0)), 0.0, 0.001,
		"rod faded out at total duration")
