extends RefCounted

## 保安「安检」技能栏/选点的纯文案助手（不写规则 / 不改状态）：
## - 技能行右侧短状态（墙未毁 / 无空位 / 金币不足 / 已行动 …）；
## - 选点提交失败 / 攻击墙失败的错误 toast 文案（语义同规格 §2.10）；
## - 选点提示语与技能描述（zh_CN.csv 的 wall.anjian.prompt / ability.*.desc）。

const AnjianWallRulesScript := preload("res://core/rules/anjian_wall_rules.gd")
const AnjianWallDataScript := preload("res://core/rules/anjian_wall_rules_data.gd")

const KIND := "wall"
const DETAIL_WALL_EXISTS := "墙未毁"
const DETAIL_NO_CELL := "无空位"
const DETAIL_NO_GOLD := "金币不足"
const DETAIL_NOT_TURN := "非我方回合"
const DETAIL_PENDING := "请先处理当前选择"
const DETAIL_UNAVAILABLE := "不可用"

const ERR_WALL_EXISTS := "安检墙尚未被摧毁"
const ERR_BAD_CELL := "此处无法放置安检墙"
const ERR_NO_GOLD := "金币不足"
const ERR_CANNOT_ACT := "本回合已无法行动"
const ERR_ATTACK_WALL := "无法攻击该安检墙"
const PROMPT_KEY := "wall.anjian.prompt"
const PROMPT_FALLBACK := "请选择一个空格"
## 翻译缺失时的中文定稿回退（按 description_key；语义同 zh_CN.csv）。
const DESC_FALLBACKS := {
	"ability.bao_an_anjian.desc": "消耗 1 金与本回合行动：以自身格为中心 4C（切比雪夫）内选择一个完全空格，在该格及左右相邻空格生成一面安检墙（1×3 / 1×2 / 1×1）：每格 30 点生命，整面墙共用一个血池。阻挡对手移动；己方棋子可以穿过但不能停留。只能被敌方普通攻击伤害（技能不能选墙，己方无法攻击）；自己的墙未被摧毁前不能再放。",
	"ability.bao_an_anjian.desc_star3": "消耗 1 金与本回合行动：以自身格为中心 4C（切比雪夫）内选择一个完全空格，从该格向左右连续延伸生成一面安检墙（最多 1×5，每侧遇占用或出界即停）：每格 60 点生命，整面墙共用一个血池。阻挡对手移动；己方棋子可以穿过但不能停留。只能被敌方普通攻击伤害（技能不能选墙，己方无法攻击）；自己的墙未被摧毁前不能再放。",
}


static func detail(code: String) -> String:
	match code:
		"":
			return ""
		AnjianWallRulesScript.ERR_WALL_EXISTS:
			return DETAIL_WALL_EXISTS
		AnjianWallRulesScript.ERR_NO_EMPTY_CELL:
			return DETAIL_NO_CELL
		AnjianWallRulesScript.ERR_NOT_ENOUGH_GOLD:
			return DETAIL_NO_GOLD
		AnjianWallRulesScript.ERR_CANNOT_ACT:
			return "已行动"
		AnjianWallRulesScript.ERR_PENDING_MERGE, AnjianWallRulesScript.ERR_PENDING_CHEST:
			return DETAIL_PENDING
		AnjianWallRulesScript.ERR_NOT_YOUR_TURN, AnjianWallRulesScript.ERR_PHASE:
			return DETAIL_NOT_TURN
		_:
			return DETAIL_UNAVAILABLE


static func error_text(code: String) -> String:
	match code:
		AnjianWallRulesScript.ERR_WALL_EXISTS:
			return ERR_WALL_EXISTS
		AnjianWallRulesScript.ERR_OCCUPIED, AnjianWallRulesScript.ERR_INVALID_CELL, \
		AnjianWallRulesScript.ERR_NO_EMPTY_CELL:
			return ERR_BAD_CELL
		AnjianWallRulesScript.ERR_NOT_ENOUGH_GOLD:
			return ERR_NO_GOLD
		AnjianWallRulesScript.ERR_CANNOT_ACT:
			return ERR_CANNOT_ACT
		AnjianWallRulesScript.ERR_OUT_OF_RANGE, AnjianWallRulesScript.ERR_FRIENDLY_WALL, \
		AnjianWallRulesScript.ERR_WALL_NOT_FOUND:
			return ERR_ATTACK_WALL
		_:
			return "无法使用安检"


static func wall_attack_error_text(_code: String) -> String:
	return ERR_ATTACK_WALL


static func prompt_text() -> String:
	var translated := str(TranslationServer.translate(PROMPT_KEY))
	if translated == "" or translated == PROMPT_KEY:
		return PROMPT_FALLBACK
	return translated


## 翻译缺失（空串 / 返回原始 key）时回退中文定稿；未知键返回空串。
static func resolve_description(desc_key: String, translated: String) -> String:
	if translated == "" or translated == desc_key:
		return str(DESC_FALLBACKS.get(desc_key, ""))
	return translated


## 按星级取描述（description_key_by_star 优先，回退 description_key；数据驱动，不硬编码 id）。
static func description(ability: Dictionary, star := 1) -> String:
	var desc_key: String = AnjianWallDataScript.description_key_for_star(
		ability, clampi(int(star), 1, 3)
	)
	if desc_key == "":
		return ""
	return resolve_description(desc_key, str(TranslationServer.translate(desc_key)))
