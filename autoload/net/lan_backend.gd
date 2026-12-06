extends RefCounted

## 局域网 ENet 传输。只负责创建/关闭 peer，不碰规则和 UI。

const DEFAULT_PORT := 27015
const DISCOVERY_PORT := 27016
const MAX_CLIENTS := 1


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
