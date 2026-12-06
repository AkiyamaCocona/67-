extends SceneTree

## 诊断：GodotSteam 初始化 / 当前账号。仅用于 N0。
## 用法：godotsteam --headless --path . -s tests/net/check_steam_init.gd
## 注意：用动态访问，避免标准 Godot 解析时报 "Steam not declared"。

func _init() -> void:
	if not Engine.has_singleton("Steam"):
		printerr("Steam singleton not found; use GodotSteam editor/template")
		quit(1)
		return

	var steam: Object = Engine.get_singleton("Steam")
	var result: Dictionary = steam.call("steamInitEx")
	print("steamInitEx: %s" % result)
	if int(result.get("status", -1)) != 0:
		printerr("Steam init failed")
		quit(1)
		return

	print("SteamID: %s" % steam.call("getSteamID"))
	print("PersonaName: %s" % steam.call("getPersonaName"))
	steam.call("steamShutdown")
	quit(0)
