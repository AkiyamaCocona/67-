class_name ShopRules
extends RefCounted

## 商店星级升级规则（纯逻辑）。
## 1→2 / 2→3 / 3→4 / 4→5 星费用来自 shop_pool.upgrade_costs；
## 每方回合结束时，当前星级升级价减 1，最低 0，但升级后新星级重新按原价计算。
## 不碰场景树、输入、文件 IO。

const ERR_NOT_ENOUGH_GOLD := "ERR_NOT_ENOUGH_GOLD"
const ERR_MAX_LEVEL := "ERR_MAX_LEVEL"
const ERR_NO_PLAYER := "ERR_NO_PLAYER"


static func max_level(pool: Dictionary) -> int:
	var costs: Array = pool.get("upgrade_costs", [])
	return 1 + costs.size()


static func base_upgrade_cost(pool: Dictionary, level: int) -> int:
	var costs: Array = pool.get("upgrade_costs", [])
	var index := level - 1
	if index < 0 or index >= costs.size():
		return 0
	return maxi(0, int(costs[index]))


## 当前星级升下一星实际要付的金币（已扣掉回合结束折扣）。
static func current_upgrade_cost(player, pool: Dictionary) -> int:
	if player == null:
		return 0
	var base := base_upgrade_cost(pool, int(player.shop_level))
	if base <= 0:
		return 0
	return maxi(0, base - int(player.shop_upgrade_discount))


static func is_max_level(player, pool: Dictionary) -> bool:
	if player == null:
		return true
	return int(player.shop_level) >= max_level(pool)


static func can_upgrade(player, pool: Dictionary) -> bool:
	if player == null or is_max_level(player, pool):
		return false
	return int(player.gold) >= current_upgrade_cost(player, pool)


## 升级商店：扣金币、星级 +1、清空当前星级折扣。
static func upgrade(player, pool: Dictionary) -> Dictionary:
	if player == null:
		return _fail(ERR_NO_PLAYER)
	if is_max_level(player, pool):
		return _fail(ERR_MAX_LEVEL)
	var cost := current_upgrade_cost(player, pool)
	if int(player.gold) < cost:
		return _fail(ERR_NOT_ENOUGH_GOLD)

	player.gold -= cost
	player.shop_level += 1
	player.shop_upgrade_discount = 0
	return {
		"ok": true,
		"error_code": "",
		"cost": cost,
		"level": int(player.shop_level),
	}


## 该方自己的回合结束：当前星级升级价 -1，最低 0。
## 折扣只作用当前星级；升星时由 upgrade() 清零，不会带到下一星级。
static func apply_turn_end(player, pool: Dictionary) -> int:
	if player == null or pool.is_empty():
		return 0
	var base := base_upgrade_cost(pool, int(player.shop_level))
	if base <= 0:
		player.shop_upgrade_discount = 0
		return 0
	player.shop_upgrade_discount = mini(base, int(player.shop_upgrade_discount) + 1)
	return int(player.shop_upgrade_discount)


static func _fail(error_code: String) -> Dictionary:
	return {"ok": false, "error_code": error_code}
