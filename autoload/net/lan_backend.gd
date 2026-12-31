extends RefCounted

## 局域网 ENet 传输。只负责创建/关闭 peer，不碰规则和 UI。

const DEFAULT_PORT := 27015
const DISCOVERY_PORT := 27016
## S19 酒馆经济局域网入口：独立游戏/发现端口 + mode_tag 双保险隔离（decisions/0054）。
const BG_GAME_PORT := 27017
const BG_DISCOVERY_PORT := 27018
const STANDARD_MODE_TAG := "standard_lan"
const BG_MODE_TAG := "bg_economy"
const BG_ECONOMY_ID := "battlegrounds_economy"
const MAX_CLIENTS := 1


static func discovery_port_for(mode_tag: String) -> int:
	return BG_DISCOVERY_PORT if mode_tag == BG_MODE_TAG else DISCOVERY_PORT


static func create_host(api: MultiplayerAPI, port := DEFAULT_PORT) -> Error:
	if api == null:
		return ERR_UNCONFIGURED
	close(api)

	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_server(port, MAX_CLIENTS)
	if error != OK:
		return error
	api.multiplayer_peer = peer
	return OK


static func create_client(api: MultiplayerAPI, ip: String, port := DEFAULT_PORT) -> Error:
	if api == null:
		return ERR_UNCONFIGURED
	close(api)

	var peer := ENetMultiplayerPeer.new()
	var error := peer.create_client(ip, port)
	if error != OK:
		return error
	api.multiplayer_peer = peer
	return OK


static func close(api: MultiplayerAPI) -> void:
	if api == null:
		return
	var peer := api.multiplayer_peer
	if peer != null and peer.has_method("close"):
		peer.close()
	api.multiplayer_peer = null
