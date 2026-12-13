extends RefCounted

## 联机对局快照：纯数据，不碰节点/RPC/文件。
## 房主生成完整快照（回合 + 全部棋盘单位），客机校验后应用；客机不本地执行规则。
## 单位字段自包含，客机不依赖 ConfigDB 也能重建/更新棋子，便于后续所有棋子类型。
##
## 本文件只保留公开入口；格式、捕获、校验、应用分别在
## match_snapshot_format / _capture / _validate / _apply.gd。

const CAPTURE_SCRIPT := preload("res://core/net/match_snapshot_capture.gd")
const VALIDATE_SCRIPT := preload("res://core/net/match_snapshot_validate.gd")
const APPLY_SCRIPT := preload("res://core/net/match_snapshot_apply.gd")


## viewer_side 非空时，只带该方自己的商店格/锁定状态（私有信息）。
## 不传 viewer_side 时带上双方商店格与池余量，供单机测试/调试使用。
static func capture(state, viewer_side := "") -> Dictionary:
	return CAPTURE_SCRIPT.capture(state, viewer_side)


static func is_valid(snapshot: Dictionary) -> bool:
	return VALIDATE_SCRIPT.is_valid(snapshot)


## 把快照写进本地镜像状态；失败返回 false，状态保持不变。
static func apply(snapshot: Dictionary, state) -> bool:
	return APPLY_SCRIPT.apply(snapshot, state)
