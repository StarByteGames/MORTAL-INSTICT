extends Node3D

func _ready() -> void:
	var spawner: MultiplayerSpawner = get_node_or_null("MultiplayerSpawner")
	if spawner:
		spawner.add_spawnable_scene("res://Scenes/player.tscn")
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.has("--host"):
		NetworkManager.host_game()
		var ui: Node = get_node_or_null("MenuManager")
		if ui:
			ui._set_state("in_game")
	elif args.has("--join"):
		NetworkManager.join_game("127.0.0.1")
		var ui: Node = get_node_or_null("MenuManager")
		if ui:
			ui._set_state("in_game")
	elif args.has("--steam-host"):
		var steam = get_node_or_null("/root/SteamManager")
		if steam:
			steam.call("host_lobby")
		var ui: Node = get_node_or_null("MenuManager")
		if ui:
			ui._set_state("in_game")
	elif args.has("--steam-join"):
		var steam = get_node_or_null("/root/SteamManager")
		if steam:
			steam.call("join_first_lobby")
		var ui: Node = get_node_or_null("MenuManager")
		if ui:
			ui._set_state("in_game")
	# else: show ConnectionUI for manual host/join
