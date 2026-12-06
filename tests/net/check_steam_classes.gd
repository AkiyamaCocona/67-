extends SceneTree

## 诊断：检查 GodotSteam 扩展是否在当前项目/编辑器环境中可用。
## 用法：godot --headless --path . -s tests/net/check_steam_classes.gd

func _init() -> void:
	print("Steam class: %s" % ClassDB.class_exists("Steam"))
	print("SteamMultiplayerPeer class: %s" % ClassDB.class_exists("SteamMultiplayerPeer"))
	print("Steam singleton: %s" % Engine.has_singleton("Steam"))
	print("SteamMultiplayerPeer singleton: %s" % Engine.has_singleton("SteamMultiplayerPeer"))
	quit(0)
