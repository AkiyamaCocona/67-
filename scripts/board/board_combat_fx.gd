extends RefCounted

## 棋盘的战斗表现：攻击/技能命中、受击强度、阵亡保留与英雄死亡动画。
## 由 board.gd 持有；与它共享单位视图和表现状态字典，只做表现，不改规则。

const UNIT_ATTACK_FX_SCRIPT := preload("res://scripts/board/unit_attack_fx.gd")
const INK_SLASH_FX_SCRIPT := preload("res://scripts/board/ink_slash_fx.gd")
const JADE_SKILL_FX_SCRIPT := preload("res://scripts/board/jade_skill_fx.gd")
const HUOYAN_FX_SCRIPT := preload("res://scripts/board/huoyan_fx.gd")
const HERO_DEATH_FX_SCRIPT := preload("res://scripts/board/hero_death_fx.gd")
const HIT_FEEDBACK := preload("res://scripts/art/hit_feedback.gd")

const HERO_DEATH_DURATION := 0.72
## 技能命中后，阵亡棋子视图在受击表现播完前保留的时长（秒）。
const SKILL_HIT_HOLD := 0.24

var _b = null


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
	bonus_damage := 0
) -> float:
	return UNIT_ATTACK_FX_SCRIPT.play(
		_b, attacker_id, target_id, damage, ranged, target_hp, bonus_damage
	)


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
		return float(jade_fx.duration())

	var fx = INK_SLASH_FX_SCRIPT.new()
	_b.add_fx(fx)
	fx.play(from, target_global, func() -> void:
		_on_skill_impact(target_id, damage, target_hp, target_global)
	)
	return float(fx.duration())


## 墨扫命中帧：HP 徽记、红闪、伤害数字同时发生，然后交还数值锁。
func _on_skill_impact(
	target_id: String, damage: int, target_hp: int, target_global: Vector2
) -> void:
	if target_hp >= 0:
		_b.apply_unit_hp(target_id, target_hp)
	play_unit_hit(target_id, damage, target_hp == 0)
	_b.spawn_damage_number_at(
		target_global, damage, 72.0, hit_intensity(target_id, damage, target_hp == 0)
	)
	_b.release_unit(target_id)


## 火眼金睛：施法者双眼金光 + 金色视线 + 目标金环；显形时烟散。返回时长。
func play_huoyan(caster_id: String, target_id: String, revealed: bool) -> float:
	var caster_global: Vector2 = _b.unit_global_center(caster_id)
	var target_global: Vector2 = _b.unit_global_center(target_id)
	if caster_global == Vector2.ZERO or target_global == Vector2.ZERO:
		return 0.0
	var cell_rect: Rect2 = _b.cell_global_rect(_b.unit_cell(target_id))
	var cell_size := cell_rect.size.x if cell_rect.size.x > 0.0 else 64.0
	var fx = HUOYAN_FX_SCRIPT.new()
	_b.add_fx(fx)
	fx.play(_b, caster_global, target_global, cell_size, revealed)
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
