extends RefCounted

## 联机回合快照：纯数据，不碰节点/RPC/文件。
## v1 只同步回合状态与英雄 HP；棋子的移动/攻击/商店尚未接入，所以不包含棋盘单位。
## 房主生成快照，客机校验后应用；客机不本地执行规则。

const FORMAT_VERSION := 1
const SIDES := ["player", "enemy"]
const PHASES := ["TURN_START", "TURN_ACTIONS", "TURN_END", "ROUND_END", "MATCH_END"]
const WINNERS := ["", "player", "enemy", "draw"]


static func capture(state) -> Dictionary:
	var heroes: Dictionary = {}
	for side in SIDES:
		var hero = state.get_hero(side)
		if hero == null:
			continue
		heroes[side] = {
			"hp": hero.hp,
			"max_hp": hero.max_hp,
			"alive": hero.is_alive(),
		}

	return {
		"format": FORMAT_VERSION,
		"round": state.round,
		"max_rounds": state.max_rounds,
		"active_side": state.active_side,
		"first_side": state.first_side,
		"phase": state.phase,
		"winner": state.winner,
		"heroes": heroes,
	}


static func is_valid(snapshot: Dictionary) -> bool:
	if snapshot.is_empty():
		return false
	if not _is_number(snapshot.get("format", null)) or int(snapshot.get("format", 0)) != FORMAT_VERSION:
		return false
	if not _is_number(snapshot.get("round", null)) or int(snapshot.get("round", 0)) < 1:
		return false
	if not _is_number(snapshot.get("max_rounds", null)) or int(snapshot.get("max_rounds", 0)) < 1:
		return false
	if not SIDES.has(str(snapshot.get("active_side", ""))):
		return false
	if not SIDES.has(str(snapshot.get("first_side", ""))):
		return false
	if not PHASES.has(str(snapshot.get("phase", ""))):
		return false
	if not WINNERS.has(str(snapshot.get("winner", ""))):
		return false

	var heroes = snapshot.get("heroes", {})
	if typeof(heroes) != TYPE_DICTIONARY:
		return false
	for side in SIDES:
		if not heroes.has(side):
			continue
		var info = heroes[side]
		if typeof(info) != TYPE_DICTIONARY:
			return false
		for key in ["hp", "max_hp"]:
			if not _is_number(info.get(key, null)):
				return false
	return true


## 把快照写进本地镜像状态；失败返回 false，状态保持不变。
static func apply(snapshot: Dictionary, state) -> bool:
	if state == null or not is_valid(snapshot):
		return false

	state.round = maxi(1, int(snapshot.get("round", 1)))
	state.max_rounds = maxi(1, int(snapshot.get("max_rounds", 30)))
	state.active_side = str(snapshot.get("active_side", "player"))
	state.first_side = str(snapshot.get("first_side", "player"))
	state.phase = str(snapshot.get("phase", "TURN_ACTIONS"))
	state.winner = str(snapshot.get("winner", ""))

	var heroes: Dictionary = snapshot.get("heroes", {})
	for side in SIDES:
		var hero = state.get_hero(side)
		if hero == null or not heroes.has(side):
			continue
		var info: Dictionary = heroes[side]
		hero.max_hp = maxi(1, int(info.get("max_hp", hero.max_hp)))
		hero.hp = clampi(int(info.get("hp", hero.hp)), 0, hero.max_hp)
		hero.alive = bool(info.get("alive", hero.hp > 0)) and hero.hp > 0
		state.hero_dead[side] = not hero.alive

	return true


static func _is_number(value: Variant) -> bool:
	return typeof(value) == TYPE_INT or typeof(value) == TYPE_FLOAT
