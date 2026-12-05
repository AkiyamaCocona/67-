class_name MatchState
extends RefCounted

## 对局级状态：双方玩家、棋盘、英雄、当前回合方、轮次、胜负。
## 纯逻辑，不依赖场景树。

const BattleUnitScript = preload("res://core/model/battle_unit.gd")
const BoardStateScript = preload("res://core/model/board_state.gd")
const PlayerStateScript = preload("res://core/model/player_state.gd")

var board
var players: Dictionary = {}      # "player" / "enemy" -> PlayerState
var hero_dead: Dictionary = {}    # side -> bool
var round := 1
var active_side := "player"
var phase := "TURN_START"
var winner := ""


func setup(match_data: Dictionary, hero_defs: Dictionary, board_data: Dictionary) -> bool:
	var cols := int(board_data.get("cols", 8))
	var rows := int(board_data.get("rows", 8))
	board = BoardStateScript.new()
	board.setup(cols, rows)

	players.clear()
	hero_dead = {"player": false, "enemy": false}
	round = 1
	active_side = str(match_data.get("first_side", "player"))
	phase = "TURN_START"
	winner = ""

	var hero_map: Dictionary = match_data.get("heroes", {})
	var starts: Dictionary = board_data.get("hero_start", {})

	for side in ["player", "enemy"]:
		var hero_id := str(hero_map.get(side, ""))
		if not hero_defs.has(hero_id):
			return false

		var start: Dictionary = starts.get(side, {})
		var pos := Vector2i(int(start.get("col", -1)), int(start.get("row", -1)))
		if not board.is_inside(pos):
			return false

		var unit_id := "%s_hero" % side
		var unit = BattleUnitScript.new()
		unit.setup_from_data(unit_id, hero_id, hero_defs[hero_id], side, pos)
		if not board.place(unit_id, pos):
			return false

		var player = PlayerStateScript.new()
		player.setup(side, hero_id, unit_id)
		player.add_unit(unit)
		players[side] = player

	return true


func get_player(side: String):
	return players.get(side, null)


func get_hero(side: String):
	var player = get_player(side)
	if player == null:
		return null
	return player.get_hero()


func set_hero_dead(side: String) -> void:
	hero_dead[side] = true


func both_heroes_alive() -> bool:
	return not bool(hero_dead.get("player", false)) and not bool(hero_dead.get("enemy", false))


func check_hero_winner() -> String:
	var player_dead := bool(hero_dead.get("player", false))
	var enemy_dead := bool(hero_dead.get("enemy", false))
	if player_dead and enemy_dead:
		return "draw"
	if player_dead:
		return "enemy"
	if enemy_dead:
		return "player"
	return ""
