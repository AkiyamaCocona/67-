extends RefCounted

## 棋盘的战斗表现：攻击/技能命中、受击强度、阵亡保留与英雄死亡动画。
## 由 board.gd 持有；与它共享单位视图和表现状态字典，只做表现，不改规则。

const UNIT_ATTACK_FX_SCRIPT := preload("res://scripts/board/unit_attack_fx.gd")
const INK_SLASH_FX_SCRIPT := preload("res://scripts/board/ink_slash_fx.gd")
const JADE_SKILL_FX_SCRIPT := preload("res://scripts/board/jade_skill_fx.gd")
const HUOYAN_FX_SCRIPT := preload("res://scripts/board/huoyan_fx.gd")
const IMMOBILIZE_FX_SCRIPT := preload("res://scripts/board/immobilize_fx.gd")
const HERO_DEATH_FX_SCRIPT := preload("res://scripts/board/hero_death_fx.gd")
const TRANSFORM_REVERT_FX_SCRIPT := preload("res://scripts/board/transform_revert_fx.gd")
const HAOMAO_RESCUE_FX_SCRIPT := preload("res://scripts/board/haomao_rescue_fx.gd")
const HIT_FEEDBACK := preload("res://scripts/art/hit_feedback.gd")
const IMMOBILIZE_EXPIRE_TIME := 0.25
## 金刚不坏受击：金印先亮 0.18s，其中前 0.12s 后才落数值包（HP/红闪/飘字/解锁）。
const JINGANG_FLASH_DELAY := 0.12

const HERO_DEATH_DURATION := 0.72
## 技能命中后，阵亡棋子视图在受击表现播完前保留的时长（秒）。
const SKILL_HIT_HOLD := 0.24
## 七十二变到期：翻转回原身时长 + 变回后显示 HP 的停顿 + 普通棋子阵亡时长。
const TRANSFORM_REVERT_FLIP_OUT := 0.20
const TRANSFORM_REVERT_FLIP_IN := 0.16
const TRANSFORM_REVERT_POP := 0.08
const TRANSFORM_REVERT_HP_HOLD := 0.38
const TRANSFORM_REVERT_ALIVE_TAIL := 0.12
const PIECE_DEATH_DURATION := 0.56
const TRANSFORM_REVERT_FINISH_PAD := 0.02

var _b = null
var _revert_tweens: Dictionary = {}


## board 是 board.gd 实例；单位视图、特效层与表现状态都由它持有。
func setup(board) -> void:
	_b = board


## 播放一次攻击动画：近战前冲/远程弹道，并在命中时闪红 + 伤害数字。
## target_hp < 0 表示未知；== 0 且目标是英雄时，先标记为阵亡，避免同步提前移除视图。
## 返回攻击表现总时长（含阵亡动画），供结算层延迟使用。
func play_attack(
	attacker_id: String,
	target_id: String,
	damage: int,
	ranged: bool,
	target_hp := -1,
	bonus_damage := 0,
	true_damage := false,
	attack_fx := "",
	shield_immune: Array = [],
	target_cell := Vector2i(-1, -1)
) -> float:
	# 命中格由表现层经 board meta 传入（不改 board.play_attack 签名）；读后立即清除，
	# 避免未指定格的下一次攻击吃到上一次的残留。哨兵时仍沿用单位中心（1×1 零回归）。
	if _b != null and _b.has_meta("attack_target_cell"):
		var raw = _b.get_meta("attack_target_cell")
		if target_cell == Vector2i(-1, -1) and raw is Vector2i:
			target_cell = raw
		_b.remove_meta("attack_target_cell")
	return UNIT_ATTACK_FX_SCRIPT.play(
		_b, attacker_id, target_id, damage, ranged, target_hp, bonus_damage,
		true_damage, attack_fx, shield_immune, target_cell
	)


## 定身术施放：结印 → 朱砂墨绳单弧飞行 → 命中缠绕；返回表现总时长。
func play_immobilize(caster_id: String, target_id: String, target_cell := Vector2i(-1, -1)) -> float:
	var caster_global: Vector2 = _b.unit_global_center(caster_id)
	var target_global: Vector2 = _b.cell_global_center(target_cell)
	if target_cell == Vector2i(-1, -1):
		target_global = _b.unit_global_center(target_id)
	if caster_global == Vector2.ZERO or target_global == Vector2.ZERO:
		return 0.0
	var cell_rect: Rect2 = _b.cell_global_rect(target_cell)
	var cell_size := cell_rect.size.x if cell_rect.size.x > 0.0 else 64.0
	var fx = IMMOBILIZE_FX_SCRIPT.new()
	_b.add_fx(fx)
	fx.play_cast(_b, caster_global, target_global, cell_size)
	return float(fx.duration())


## 救命毫毛救回：三段 0.9s（拦截 → 金毛单弧 → 落席回血）。
## 落席帧静默把 HP 徽记刷成 full_hp（不飘字/不红闪），并交还数值锁、清除抑制标记。
func play_haomao_rescue(
	unit_id: String, from_cell: Vector2i, full_hp: int, bench_center_global: Vector2
) -> float:
	var from_global: Vector2 = _b.cell_global_center(from_cell)
	var rect: Rect2 = _b.cell_global_rect(from_cell)
	var cell_size := rect.size.x if rect.size.x > 0.0 else 64.0
	var fx = HAOMAO_RESCUE_FX_SCRIPT.new()
	_b.add_fx(fx)
	fx.play(_b, from_global, bench_center_global, cell_size, func() -> void:
		_b.apply_unit_hp(unit_id, full_hp)
		_b.release_unit(unit_id)
		_b.clear_haomao_suppressed(unit_id)
	)
	return float(fx.duration())


## 定身到期：锁链断成墨屑淡出；目标视图的黄框由 play_immobilize_clear 淡出。
func play_immobilize_end(unit_id: String, cell := Vector2i(-1, -1)) -> float:
	var target_global: Vector2 = _b.cell_global_center(cell)
	if cell == Vector2i(-1, -1):
		target_global = _b.unit_global_center(unit_id)
	if target_global == Vector2.ZERO:
		return 0.0
	var cell_rect: Rect2 = _b.cell_global_rect(cell)
	var cell_size := cell_rect.size.x if cell_rect.size.x > 0.0 else 64.0
	var view = _b.unit_view(unit_id)
	if is_instance_valid(view) and view.has_method("play_immobilize_clear"):
		view.play_immobilize_clear(IMMOBILIZE_EXPIRE_TIME)
	var fx = IMMOBILIZE_FX_SCRIPT.new()
	_b.add_fx(fx)
	fx.play_expire(_b, target_global, cell_size)
	return float(fx.duration())


## 播放一次技能表现。visual_id 来自技能数据（ink_slash / jade_chime）。
## target_cell 由权威事件给出，目标已被移除时仍能在正确位置显示。
## target_hp == 0 时暂时保留阵亡棋子视图，等受击表现播完再移除。
## 返回表现时长。
func play_skill(
	caster_id: String,
	target_id: String,
	damage: int,
	target_cell: Vector2i,
	visual_id := "ink_slash",
	honorable := false,
	bonus_after := 0,
	bonus_delta := 0,
	target_hp := -1
) -> float:
	var target_global: Vector2 = _b.cell_global_center(target_cell)
	var delayed := jingang_hit_delayed(target_id, damage, [])
	var extra := JINGANG_FLASH_DELAY if delayed else 0.0
	var from: Vector2 = _b.unit_global_center(caster_id)
	if is_instance_valid(_b.unit_view(caster_id)):
		from = _b.unit_edge_point(caster_id, target_global - from)

	var target_view = _b.unit_view(target_id)
	if target_hp == 0 and is_instance_valid(target_view) \
		and not target_view.has_method("play_death"):
		_b._dying_units[target_id] = true
		_b.begin_unit_animation(target_id)

	if visual_id == "jade_chime":
		var cell_rect: Rect2 = _b.cell_global_rect(target_cell)
		var cell_size := cell_rect.size.x if cell_rect.size.x > 0.0 else 64.0
		var jade_fx = JADE_SKILL_FX_SCRIPT.new()
		_b.add_fx(jade_fx)
		jade_fx.play(
			_b, from, target_global, cell_size, target_id,
			damage, honorable, bonus_after, bonus_delta, target_hp
		)
		return float(jade_fx.duration()) + extra

	var fx = INK_SLASH_FX_SCRIPT.new()
	_b.add_fx(fx)
	fx.play(from, target_global, func() -> void:
		_on_skill_impact(target_id, damage, target_hp, target_global)
	)
	return float(fx.duration()) + extra


## 本次命中是否需要金刚不坏亮字延迟（纯表现查询，不改规则）。
## 抑制条件：伤害<=0、救命毫毛拦截、护罩免疫、目标不持有金刚不坏。
func jingang_hit_delayed(target_id: String, damage: int, shield_immune: Array = []) -> bool:
	if damage <= 0 or target_id == "":
		return false
	if shield_immune.has(target_id):
		return false
	if _b.has_method("is_haomao_suppressed") and _b.is_haomao_suppressed(target_id):
		return false
	var view = _b.unit_view(target_id)
	return is_instance_valid(view) and view.get("jingang") == true


## 金刚不坏亮字延迟的统一落点：先亮金印，再在 DELAY 后执行「数值落帧包」。
## 无金刚不坏 / 被抑制时立即同步执行，保持原时序不变。
func run_jingang_impact(
	target_id: String,
	damage: int,
	shield_immune: Array,
	settle: Callable
) -> void:
	if not jingang_hit_delayed(target_id, damage, shield_immune):
		settle.call()
		return
	var view = _b.unit_view(target_id)
	if is_instance_valid(view) and view.has_method("play_jingang_flash"):
		view.play_jingang_flash()
	# 不写死 Tween 类型：单测可注入立即/手动触发的假调度器。
	var tween = _b.create_tween()
	tween.tween_interval(JINGANG_FLASH_DELAY)
	tween.tween_callback(settle)


## 墨扫命中帧：HP 徽记、红闪、伤害数字同时发生，然后交还数值锁。
func _on_skill_impact(
	target_id: String, damage: int, target_hp: int, target_global: Vector2
) -> void:
	# 救命毫毛致命拦截：本次伤害被抹掉，命中帧不出伤害数字、不红闪、不写 HP。
	var rescued: bool = _b.has_method("is_haomao_suppressed") \
		and _b.is_haomao_suppressed(target_id)
	var settle := func() -> void:
		if target_hp >= 0 and not rescued:
			_b.apply_unit_hp(target_id, target_hp)
		if not rescued:
			play_unit_hit(target_id, damage, target_hp == 0)
			_b.spawn_damage_number_at(
				target_global, damage, 72.0, hit_intensity(target_id, damage, target_hp == 0)
			)
		_b.release_unit(target_id)
	run_jingang_impact(target_id, damage, [], settle)


## 火眼金睛：施法者双眼金光 + 金色视线 + 目标金环；显形时烟散。返回时长。
func play_huoyan(caster_id: String, target_id: String, revealed: bool) -> float:
	var caster_global: Vector2 = _b.unit_global_center(caster_id)
	var target_global: Vector2 = _b.unit_global_center(target_id)
	if caster_global == Vector2.ZERO or target_global == Vector2.ZERO:
		return 0.0
	var cell_rect: Rect2 = _b.cell_global_rect(_b.unit_cell(target_id))
	var cell_size := cell_rect.size.x if cell_rect.size.x > 0.0 else 64.0
	var caster_view = _b.unit_view(caster_id)
	var piece: Dictionary = {}
	if is_instance_valid(caster_view):
		var raw_piece: Variant = caster_view.get("piece")
		if typeof(raw_piece) == TYPE_DICTIONARY:
			piece = raw_piece
	var fx = HUOYAN_FX_SCRIPT.new()
	_b.add_fx(fx)
	fx.play(_b, caster_global, target_global, cell_size, revealed, piece)
	return float(fx.duration())


## 受击强度：伤害占目标最大生命的比例；lethal 时至少进入最高档。
func hit_intensity(unit_id: String, damage: int, lethal := false) -> float:
	var target_view = _b.unit_view(unit_id)
	var max_hp := 0
	if is_instance_valid(target_view):
		max_hp = int(target_view.get("max_hp"))
	return HIT_FEEDBACK.intensity_for(damage, max_hp, lethal)


## 受击表现：红闪 + 短促抖动，强度按伤害占最大生命的比例；若目标正被保留（阵亡），等表现播完再释放。
func play_unit_hit(unit_id: String, damage := 0, lethal := false) -> void:
	var target_view = _b.unit_view(unit_id)
	if not is_instance_valid(target_view):
		return
	if target_view.has_method("play_hit"):
		target_view.play_hit(hit_intensity(unit_id, damage, lethal))
	# 英雄阵亡走自己的死亡动画，不在这里提前释放。
	if _b._dying_units.has(unit_id) and not target_view.has_method("play_death"):
		_release_held_unit_later(unit_id)


## 受击表现结束后再移除被保留的阵亡视图，避免命中帧同帧消失。
func _release_held_unit_later(unit_id: String) -> void:
	var tween: Tween = _b.create_tween()
	tween.tween_interval(SKILL_HIT_HOLD)
	tween.tween_callback(func() -> void: release_held_unit(unit_id))


## 技能动画结束时释放被暂时保留的阵亡棋子视图。
func release_held_unit(unit_id: String) -> void:
	if unit_id == "" or not _b._dying_units.has(unit_id):
		return
	_b._dying_units.erase(unit_id)
	_b._animated_units.erase(unit_id)
	_b.remove_unit_view(unit_id)


## 目标若是英雄且即将死亡，先锁住视图；真正的死亡动画在命中时播放。
func mark_hero_dying(unit_id: String) -> bool:
	var view = _b.unit_view(unit_id)
	if not is_instance_valid(view) or not view.has_method("play_death"):
		return false
	_b._dying_units[unit_id] = true
	_b.begin_unit_animation(unit_id)
	return true


func hero_death_duration() -> float:
	return HERO_DEATH_DURATION


## 命中时播放英雄阵亡动画，并在 duration 后移除视图。
func play_hero_death(
	unit_id: String,
	global_pos: Vector2,
	target_hp: int,
	base_size: float
) -> float:
	var view = _b.unit_view(unit_id)
	if not is_instance_valid(view) or not view.has_method("play_death"):
		return 0.0
	if not _b._dying_units.has(unit_id):
		_b._dying_units[unit_id] = true
		_b.begin_unit_animation(unit_id)
	if view.has_method("set_hp"):
		view.set_hp(maxi(0, target_hp), int(view.max_hp))
	if view.has_method("play_death"):
		view.play_death()

	var fx = HERO_DEATH_FX_SCRIPT.new()
	fx.name = "HeroDeathFX"
	fx.setup(HERO_DEATH_DURATION, base_size)
	fx.position = _b.get_global_transform().affine_inverse() * global_pos
	_b.add_fx(fx)

	var tween: Tween = _b.create_tween()
	tween.tween_interval(HERO_DEATH_DURATION)
	tween.tween_callback(func() -> void: _finish_hero_death(unit_id, view))
	return HERO_DEATH_DURATION


func is_unit_dying(unit_id: String) -> bool:
	return _b._dying_units.has(unit_id)


func _finish_hero_death(unit_id: String, view) -> void:
	_b._dying_units.erase(unit_id)
	if _b.unit_view(unit_id) != view:
		return
	_b.remove_unit_view(unit_id)


## 七十二变变回动画总时长（不含队列收尾缓冲）。
func transform_revert_duration(event: Dictionary) -> float:
	var morph := TRANSFORM_REVERT_FLIP_OUT + TRANSFORM_REVERT_FLIP_IN + TRANSFORM_REVERT_POP
	var died: bool = bool(event.get("died", false)) or int(event.get("hp", 0)) <= 0
	if died:
		return morph + TRANSFORM_REVERT_HP_HOLD + PIECE_DEATH_DURATION
	return morph + TRANSFORM_REVERT_ALIVE_TAIL


## 播放七十二变到期动画：变身棋子翻转回原猴哥 → 显示变回后的 HP（可负）→
## 若 HP <= 0 再播放阵亡动画并移除；存活则保留原身视图交给队列收尾同步。
## 返回动画总时长（带一点收尾缓冲，确保清理先于队列空闲 sync）。
func play_transform_revert(unit_id: String) -> float:
	var event: Dictionary = _b._transform_reverts.get(unit_id, {})
	var view = _b.unit_view(unit_id)
	if event.is_empty() or not is_instance_valid(view):
		_b._transform_reverts.erase(unit_id)
		return 0.0
	var died: bool = bool(event.get("died", false)) or int(event.get("hp", 0)) <= 0
	if view.has_method("set_active"):
		view.set_active(false)
	if view.has_method("set_highlighted"):
		view.set_highlighted(false)
	if view.has_method("set_hoverable"):
		view.set_hoverable(false)
	if view.has_method("cancel_press"):
		view.cancel_press()
	view.modulate.a = 1.0
	view.rotation = 0.0
	view.scale = Vector2.ONE
	view.pivot_offset = view.size * 0.5

	var center_global: Vector2 = view.get_global_transform() * (view.size * 0.5)
	var fx = TRANSFORM_REVERT_FX_SCRIPT.new()
	_b.add_fx(fx)
	fx.play(_b, center_global, maxf(view.size.x, view.size.y))

	var morph := TRANSFORM_REVERT_FLIP_OUT + TRANSFORM_REVERT_FLIP_IN + TRANSFORM_REVERT_POP
	var total := morph + TRANSFORM_REVERT_ALIVE_TAIL
	if died:
		total = morph + TRANSFORM_REVERT_HP_HOLD + PIECE_DEATH_DURATION
	var tween: Tween = _b.create_tween()
	_revert_tweens[unit_id] = tween
	tween.tween_property(view, "scale", Vector2(0.06, 1.05), TRANSFORM_REVERT_FLIP_OUT) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(func() -> void: _apply_restored_visual(view, event))
	tween.tween_property(view, "scale", Vector2(1.08, 1.08), TRANSFORM_REVERT_FLIP_IN) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(view, "scale", Vector2.ONE, TRANSFORM_REVERT_POP) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if died:
		tween.tween_interval(TRANSFORM_REVERT_HP_HOLD)
		tween.tween_callback(func() -> void: _start_piece_death(view))
		tween.tween_interval(PIECE_DEATH_DURATION)
		tween.tween_callback(
			func() -> void: _finish_transform_revert(unit_id, view, true)
		)
	else:
		tween.tween_interval(TRANSFORM_REVERT_ALIVE_TAIL)
		tween.tween_callback(
			func() -> void: _finish_transform_revert(unit_id, view, false)
		)
	return total + TRANSFORM_REVERT_FINISH_PAD


## 翻转到中点：把令牌替换为原猴哥形态、显示变回后的原始 HP（允许 0 或负）。
func _apply_restored_visual(view, event: Dictionary) -> void:
	if not is_instance_valid(view):
		return
	var def_id := str(event.get("restored_def_id", ""))
	var piece: Dictionary = {}
	var config = _b.get_node_or_null("/root/ConfigDB")
	if config != null and def_id != "":
		piece = config.get_piece(def_id)
	if not piece.is_empty() and view.has_method("set_piece"):
		var color := Color("#3f493f")
		var faction_id := str(piece.get("faction", ""))
		if config != null and config.factions.has(faction_id):
			var color_text := str(config.factions[faction_id].get("color", ""))
			if Color.html_is_valid(color_text):
				color = Color(color_text)
		view.set_piece(piece, color)
	if view.has_method("set_star"):
		view.set_star(clampi(int(event.get("restored_star", 1)), 1, 3))
	if view.has_method("set_transform"):
		view.set_transform(false, 0)
	if view.has_method("set_sick"):
		view.set_sick(false)
	if view.has_method("set_stealth"):
		view.set_stealth(false, 0)
	if view.has_method("set_keywords"):
		var keywords = event.get("restored_keywords", {})
		view.set_keywords(keywords if typeof(keywords) == TYPE_DICTIONARY else {})
	if view.has_method("set_stat_baseline"):
		# 原身星级下的真实 baseline 交给队列收尾的同步；动画期间不做加成绿色误判。
		view.set_stat_baseline(-1, -1)
	if view.has_method("set_hp"):
		var max_hp := maxi(1, int(event.get("max_hp", 1)))
		view.set_hp(int(event.get("hp", 0)), max_hp, true)
	if view.has_method("set_atk") and event.has("restored_atk"):
		view.set_atk(int(event.get("restored_atk", 0)))
	view.queue_redraw()


func _start_piece_death(view) -> void:
	if is_instance_valid(view) and view.has_method("play_death"):
		view.play_death()


func _finish_transform_revert(unit_id: String, view, died: bool) -> void:
	_revert_tweens.erase(unit_id)
	_b._transform_reverts.erase(unit_id)
	if not is_instance_valid(view):
		return
	if died:
		if _b.unit_view(unit_id) == view:
			_b.remove_unit_view(unit_id)
		return
	view.scale = Vector2.ONE
	view.rotation = 0.0
	view.modulate.a = 1.0


## 重赛/返回大厅：取消尚未播完的变回动画并清理保留状态。
func cancel_transform_reverts() -> void:
	for unit_id in _revert_tweens.keys():
		forget_transform_revert_tween(str(unit_id))
	_revert_tweens.clear()
	for unit_id in _b._transform_reverts.keys():
		var view = _b.unit_view(str(unit_id))
		if is_instance_valid(view):
			view.scale = Vector2.ONE
			view.rotation = 0.0
			view.modulate.a = 1.0
	_b._transform_reverts.clear()


func forget_transform_revert_tween(unit_id: String) -> void:
	var tween = _revert_tweens.get(unit_id, null)
	if tween != null and is_instance_valid(tween) and tween.is_valid():
		tween.kill()
	_revert_tweens.erase(unit_id)
