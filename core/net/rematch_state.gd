extends RefCounted

## 重赛意愿的纯状态：本地一方是否已点“再来一局”，对手是否已准备。
## 不碰场景树/网络；房主和客机各自持有一份，通过消息同步对手意愿。

var local_want := false
var remote_want := false


func request_local() -> void:
	local_want = true


func set_remote(value: bool) -> void:
	remote_want = value


func both_ready() -> bool:
	return local_want and remote_want


func reset() -> void:
	local_want = false
	remote_want = false
