extends RefCounted

## 哲宇·炎之男（zhe_yu）技能栏 / 提示助手（纯 UI 表现，不写规则 / 不改状态）：
## 数据驱动识别 three_point_shot / three_point_chase / 3★ 免费主动（next_shot_buff），
## 不按棋子 id 分支；命中率档位与落后条件只读公开单位与能力数据，不掷骰、不消耗 buff。
## 冻结 Q13 B：FROZEN_DETAIL 供技能栏所有行灰置提示共用。

const Rules := preload("res://core/rules/three_point_rules.gd")
const Data := preload("res://core/rules/three_point_rules_data.gd")

const KIND_SHOT := "zheyu_shot"
const KIND_CHASE := "zheyu_chase"
const KIND_ACTIVE := "zheyu_active"
const FROZEN_DETAIL := "已 被 冰 封"
const DETAIL_SHOT := "被动 · 三分出手"
const DETAIL_CHASE_ON := "被动 · 落后生效"
const DETAIL_CHASE_OFF := "被动 · 未落后"
const TOAST_FALLBACK := "无 法 释 放 炎 之 三 分"

## 3★ 覆盖效果的防御性默认（仅在能力数据缺字段的非法 / 最小夹具下使用）。
## 正常路径一律读 zheyu_yanzhisanfen.json 的 next_shot_buff.chance /
## damage_multiplier —— 与核心 ThreePointRules 同一 JSON 权威源，UI 不再硬编码 90% / ×3。
const DEFAULT_BUFF_CHANCE := 0.9
const DEFAULT_BUFF_MULTIPLIER := 3.0

const DESC_FALLBACKS := {
	"ability.zheyu_sanfen.desc": "普通攻击有命中率：自身生命高于 50% 时 40%，25% < 生命 ≤ 50% 时 50%，生命 ≤ 25% 时 60%。未命中算一次攻击尝试（打铁），不造成伤害与联动。",
	"ability.zheyu_zhuifen.desc": "己方英雄当前生命低于对方英雄当前生命时，自己的普通攻击命中率 +10%、伤害 ×1.5（对英雄按稀有度点数结算也有效）。",
	"ability.zheyu_yanzhisanfen.desc": "3 金、免费释放（不消耗行动）、每己方回合 1 次：己方英雄当前生命 ≤ 15 或自身当前生命 ≤ 25% 时可用；本回合的下一次普攻改为固定 90% 命中、伤害 ×3.0，覆盖「落后追分」的命中与伤害加成；若该次普攻造成敌方棋盘存活单位实际进入待死亡，则自身被冻结 2 个自己回合。",
}


static func shot_effect(ability: Dictionary) -> Dictionary:
	return Data.find_effect(ability, Data.EFFECT_SHOT)


static func chase_effect(ability: Dictionary) -> Dictionary:
	return Data.find_effect(ability, Data.EFFECT_CHASE)


static func is_shot_passive(ability: Dictionary) -> bool:
	return not shot_effect(ability).is_empty()


static func is_chase_passive(ability: Dictionary) -> bool:
	return not chase_effect(ability).is_empty()


static func is_active(ability: Dictionary) -> bool:
	return Rules.is_active_ability(ability)


static func description(ability: Dictionary) -> String:
	var key := str(ability.get("description_key", ""))
	if key == "":
		return ""
	var translated := str(TranslationServer.translate(key))
	if translated == "" or translated == key:
		return str(DESC_FALLBACKS.get(key, ""))
	return translated


## 被动「三分出手」行右侧短标：按当前自身 HP 档读命中率（含落后追分的 +10%）。
static func shot_detail(state, unit, ability: Dictionary) -> String:
	var effect := shot_effect(ability)
	if effect.is_empty() or unit == null:
		return DETAIL_SHOT
	var chance := _band_chance_percent(unit, effect)
	if _hero_behind(state, unit):
		chance += float(effect.get("extra_chance_when_hero_behind", 0.0)) * 100.0
	return "被动 · 命中 %d%%" % clampi(int(round(chance)), 0, 100)


## 被动「落后追分」行右侧短标：按当前双方英雄 HP 现算状态（不掷骰）。
static func chase_detail(state, unit, ability: Dictionary) -> String:
	if not is_chase_passive(ability):
		return DETAIL_CHASE_OFF
	return DETAIL_CHASE_ON if _hero_behind(state, unit) else DETAIL_CHASE_OFF


## 只读展示：按 ability 的 chance_bands 取当前 HP 档命中率（不掷骰、不消耗 buff）。
static func _band_chance_percent(unit, effect: Dictionary) -> float:
	var bands = effect.get("chance_bands", [])
	if typeof(bands) != TYPE_ARRAY:
		return 0.0
	var hp_scaled := float(maxi(0, int(unit.hp))) * 100.0
	var max_scaled := float(maxi(1, int(unit.max_hp)))
	var fallback := 0.0
	for raw in bands:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var band: Dictionary = raw
		fallback = clampf(float(band.get("chance", 0.0)) * 100.0, 0.0, 100.0)
		if hp_scaled > float(band.get("hp_gt_percent", 0)) * max_scaled:
			return fallback
	return fallback


## 只读展示：己方英雄当前 HP < 对方英雄当前 HP（当前双方各 1 英雄）。
static func _hero_behind(state, unit) -> bool:
	if state == null or unit == null:
		return false
	var own_hp := -1
	var enemy_hp := -1
	for other in state.get_units():
		if other == null or not other.is_hero or not other.is_alive():
			continue
		if str(other.side) == str(unit.side):
			own_hp = maxi(own_hp, int(other.hp))
		else:
			enemy_hp = maxi(enemy_hp, int(other.hp))
	return own_hp >= 0 and enemy_hp >= 0 and own_hp < enemy_hp


## 3★ 主动「炎之三分」行右侧短标：已挂本回合增益时显示覆盖效果，否则显示核心 can_cast 短标。
static func active_detail(state, unit, ability: Dictionary) -> String:
	if Rules.next_shot_buff(unit):
		return buff_ready_detail(ability)
	var code := Rules.can_cast(state, unit, ability)
	if code == "":
		return "3 金 · 免费释放"
	return error_text(code)


## 已挂增益时的短标：命中率 / 倍率从主动技能 next_shot_buff 效果数据读取
## （chance 为 0..1 分数、damage_multiplier 为倍率），与核心读同一份 JSON；
## 数据缺失时回退定稿默认 0.9 / 3.0，保证最小夹具不报错。
static func buff_ready_detail(ability: Dictionary) -> String:
	var buff := Data.find_effect(ability, Data.EFFECT_NEXT_SHOT_BUFF)
	var chance := float(buff.get("chance", DEFAULT_BUFF_CHANCE))
	var multiplier := float(buff.get("damage_multiplier", DEFAULT_BUFF_MULTIPLIER))
	return "下 一 普 攻 · %d%% / ×%s" % [
		clampi(int(round(chance * 100.0)), 0, 100),
		_format_multiplier(multiplier),
	]


## 倍率展示：整数值去掉无意义的 .0（3.0 → "3"），非整数保留紧凑文本（1.5 → "1.5"）。
static func _format_multiplier(value: float) -> String:
	var rounded := roundf(value)
	if absf(value - rounded) < 0.0001:
		return str(int(rounded))
	return str(value)


static func error_text(code: String) -> String:
	match code:
		Rules.ERR_CONDITION_NOT_MET:
			return "需英雄 ≤15 或自身 ≤25%"
		Rules.ERR_NOT_ENOUGH_GOLD:
			return "金 币 不 足"
		Rules.ERR_ALREADY_USED:
			return "本 回 合 已 用"
		Rules.ERR_CANNOT_ACT:
			return "已 被 冰 封"
		Rules.ERR_NOT_YOUR_TURN:
			return "非 我 方 回 合"
		Rules.ERR_NO_EFFECT:
			return "条 件 不 满 足"
		_:
			return "暂 不 可 用"
