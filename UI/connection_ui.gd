extends CanvasLayer
class_name ConnectionUI

@onready var host_button: Button = $Panel/VBox/HostButton
@onready var join_button: Button = $Panel/VBox/JoinButton
@onready var address_input: LineEdit = $Panel/VBox/AddressInput
@onready var status_label: Label = $Panel/VBox/StatusLabel

func _ready() -> void:
	host_button.pressed.connect(_on_host)
	join_button.pressed.connect(_on_join)
	NetworkManager.connected_to_server.connect(_on_connected)
	NetworkManager.connection_failed.connect(_on_failed)
	NetworkManager.server_disconnected.connect(_on_disconnected)

func _on_host() -> void:
	NetworkManager.host_game()
	visible = false

func _on_join() -> void:
	var addr: String = address_input.text.strip_edges()
	if addr == "":
		addr = "127.0.0.1"
	NetworkManager.join_game(addr)
	status_label.text = "Connecting..."

func _on_connected() -> void:
	visible = false

func _on_failed() -> void:
	status_label.text = "Connection failed"

func _on_disconnected() -> void:
	visible = true
	status_label.text = "Disconnected"
