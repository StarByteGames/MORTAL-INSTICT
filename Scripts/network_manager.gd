extends Node

signal connected_to_server()
signal connection_failed()
signal server_disconnected()
signal player_spawned(peer_id: int)
signal player_despawned(peer_id: int)

const PORT: int = 7777
const MAX_CLIENTS: int = 16

var peer: MultiplayerPeer = null

func _ready() -> void:
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected_to_server)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)

func host_game() -> void:
	peer = ENetMultiplayerPeer.new()
	var err: int = peer.create_server(PORT, MAX_CLIENTS)
	if err != OK:
		push_error("Failed to create server: %d" % err)
		return
	multiplayer.multiplayer_peer = peer
	# spawn host player
	spawn_player(1)

func join_game(address: String) -> void:
	peer = ENetMultiplayerPeer.new()
	var err: int = peer.create_client(address, PORT)
	if err != OK:
		push_error("Failed to create client: %d" % err)
		return
	multiplayer.multiplayer_peer = peer

func start_session(new_peer: MultiplayerPeer, as_host: bool) -> void:
	if peer:
		peer.close()
	peer = new_peer
	multiplayer.multiplayer_peer = peer
	if as_host:
		spawn_player(1)

func disconnect_game() -> void:
	if peer:
		peer.close()
		peer = null
	multiplayer.multiplayer_peer = null
	var steam = get_node_or_null("/root/SteamManager")
	if steam != null and steam.has_method("leave_lobby"):
		steam.call("leave_lobby")

func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		# send existing players to the new peer
		var container: Node = get_players_container()
		if container:
			for child in container.get_children():
				rpc_spawn_player.rpc_id(id, int(child.name))
		spawn_player(id)

func _on_peer_disconnected(id: int) -> void:
	if multiplayer.is_server():
		despawn_player(id)

func _on_connected_to_server() -> void:
	connected_to_server.emit()

func _on_connection_failed() -> void:
	connection_failed.emit()

func _on_server_disconnected() -> void:
	server_disconnected.emit()

func get_players_container() -> Node:
	var scene: Node = get_tree().current_scene
	if scene:
		return scene.get_node_or_null("Players")
	return null

func spawn_player(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	rpc_spawn_player.rpc(peer_id)

@rpc("authority", "reliable", "call_local")
func rpc_spawn_player(peer_id: int) -> void:
	var container: Node = get_players_container()
	if container == null:
		push_error("No players container found")
		return
	if container.get_node_or_null(str(peer_id)) != null:
		return
	var player_scene: PackedScene = load("res://Scenes/player.tscn")
	var player: Node = player_scene.instantiate()
	player.name = str(peer_id)
	player.player_id = peer_id
	player.set_multiplayer_authority(1)
	container.add_child(player, true)
	player.global_position = Vector3(5.0, 0.0, 5.0)
	player_spawned.emit(peer_id)

func despawn_player(peer_id: int) -> void:
	if not multiplayer.is_server():
		return
	rpc_despawn_player.rpc(peer_id)

@rpc("authority", "reliable", "call_local")
func rpc_despawn_player(peer_id: int) -> void:
	var container: Node = get_players_container()
	if container == null:
		return
	var node: Node = container.get_node_or_null(str(peer_id))
	if node:
		node.queue_free()
		player_despawned.emit(peer_id)
