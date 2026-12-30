extends CanvasLayer
class_name HUD

@onready var ammo_label: Label = $AmmoLabel
@onready var speed_label: Label = $SpeedLabel
@onready var crosshair: Control = $Crosshair

var weapon_manager: WeaponManager = null

func _ready() -> void:
	add_to_group("hud")
	var mm := get_tree().get_first_node_in_group("menu_manager")
	if mm and mm.has_method("_set_state"):
		mm.call_deferred("_set_state", mm._current_state)
	for child in get_children():
		if child is Control:
			child.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Auto-connect to player's weapon manager
	call_deferred("_connect_weapon_manager")

func _process(_delta: float) -> void:
	if speed_label:
		var players: Array[Node] = get_tree().get_nodes_in_group("player")
		for p in players:
			if p.has_method("is_owner") and p.is_owner():
				var spd: float = Vector2(p.velocity.x, p.velocity.z).length()
				speed_label.text = "%d u/s" % int(spd)
				break

func _connect_weapon_manager() -> void:
	var players: Array[Node] = get_tree().get_nodes_in_group("player")
	# simpler: search by class name
	var root: Node = get_tree().current_scene
	if root:
		var p: Node = _find_by_class(root, "Player")
		if p and p.has_node("WeaponManager"):
			set_weapon_manager(p.get_node("WeaponManager"))

func _find_by_class(node: Node, cname: String) -> Node:
	if node.get_class() == cname or (node.get_script() and node.get_script().get_global_name() == cname):
		return node
	for c in node.get_children():
		var r: Node = _find_by_class(c, cname)
		if r:
			return r
	return null

func set_weapon_manager(wm: WeaponManager) -> void:
	weapon_manager = wm
	if weapon_manager:
		weapon_manager.ammo_changed.connect(_on_ammo_changed)
		weapon_manager.weapon_switched.connect(_on_weapon_switched)

func _on_ammo_changed(current: int, max_ammo: int, reserve: int) -> void:
	if ammo_label:
		ammo_label.text = "%d / %d  (reserve %d)" % [current, max_ammo, reserve]

func _on_weapon_switched(weapon: WeaponBase) -> void:
	if ammo_label and weapon:
		ammo_label.text = "%d / %d" % [weapon.current_ammo, weapon.max_ammo]
