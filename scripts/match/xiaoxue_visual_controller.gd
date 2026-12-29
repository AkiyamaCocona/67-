extends RefCounted

## 小雪表现总控（从 main_combat_visuals.gd 等价抽出，控制主文件行数）：
## 持有误打准星 / 闪避 / 雪中迷途三个公开事件切片控制器 + 本地/房主实际目标解析。
## 只读公开状态/事件，不判规则、不掷骰、不改状态、不碰网络；客机按公开事件回放。
## - check_events(state)：confusion → misdirect（必须先于动作表现入队；net 预检入口）
## - check(state)：events + dodge（sync_all 兜底，排在攻击表现之后）
## - sync(state)：check + 迷途「迷」印状态对账（sync_all 单行调用）
## - consume_actions(actor_id, actions)：本地/房主消费新事件并返回实际目标 id/cell
## - reset()：清空三控制器游标与持续「迷」印

const MISDIRECT_PRESENTATION := preload("res://scripts/match/misdirect_presentation.gd")
const DODGE_PRESENTATION := preload("res://scripts/match/dodge_presentation.gd")
const CONFUSION_PRESENTATION := preload("res://scripts/match/confusion_presentation.gd")
const XIAOXUE_REDIRECT := preload("res://scripts/match/xiaoxue_redirect_target.gd")

var _m = null
var _misdirect_presentation = null
var _dodge_presentation = null
var _confusion_presentation = null


func setup(main, enqueue: Callable) -> void:
	_m = main
	_misdirect_presentation = MISDIRECT_PRESENTATION.new()
	_misdirect_presentation.setup(main, enqueue)
	_dodge_presentation = DODGE_PRESENTATION.new()
	_dodge_presentation.setup(main, enqueue)
	_confusion_presentation = CONFUSION_PRESENTATION.new()
	_confusion_presentation.setup(main, enqueue)


func reset() -> void:
	if _misdirect_presentation != null:
		_misdirect_presentation.reset()
	if _dodge_presentation != null:
		_dodge_presentation.reset()
	if _confusion_presentation != null:
		_confusion_presentation.reset()


## 迷途/误打（须先于动作表现入队）：confusion → misdirect。
func check_events(state) -> void:
	if _confusion_presentation != null:
		_confusion_presentation.check(state)
	if _misdirect_presentation != null:
		_misdirect_presentation.check(state)


## 公开事件切片：events + dodge（sync_all 兜底；dodge 排在攻击表现之后）。
func check(state) -> void:
	check_events(state)
	if _dodge_presentation != null:
		_dodge_presentation.check(state)


## sync_all 单行入口：公开事件切片（幂等）+ 雪中迷途持续「迷」印状态对账。
func sync(state) -> void:
	check(state)
	sync_status(state)


## 雪中迷途持续标识（「迷」印）：按公开 confusion_turns 对账。
func sync_status(state) -> void:
	if _confusion_presentation != null:
		_confusion_presentation.sync_status(state)


## 当前状态：先消费迷途/误打事件（幂等），不做任何本地判定/掷骰。
func check_current_events() -> void:
	if _m == null or not _m.has_method("_current_match_state"):
		return
	check_events(_m._current_match_state())


## 本地/房主：消费动作新增的迷途/误打事件（入队准星），返回公开事件里的实际目标。
func consume_actions(actor_id: String, actions: Array) -> Dictionary:
	if _m == null or not _m.has_method("_current_match_state"):
		return {}
	var state = _m._current_match_state()
	if state == null:
		return {}
	var marks: Dictionary = {
		"confusion": _confusion_presentation.consumed_count(state) \
			if _confusion_presentation != null else 0,
		"misdirect": _misdirect_presentation.consumed_count(state) \
			if _misdirect_presentation != null else 0,
	}
	check_events(state)
	return XIAOXUE_REDIRECT.consume(state, marks, actor_id, actions)
