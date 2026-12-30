extends Node
class_name WeaponManager

signal weapon_switched(weapon: WeaponBase)
signal ammo_changed(current: int, max_ammo: int, reserve: int)

@export var weapons: Array[NodePath] = []
@export var start_index: int = 0

var current_index: int = 0
var current_weapon: WeaponBase = null

func _ready() -> void:
	if weapons.is_empty():
		for child in get_children():
			if child is WeaponBase:
				weapons.append(child.get_path())
	if weapons.is_empty():
		return
	current_index = clamp(start_index, 0, weapons.size() - 1)
	_equip(current_index)

func _process(_delta: float) -> void:
	# Number keys switching
	for i in range(min(weapons.size(), 9)):
		if Input.is_key_pressed(KEY_1 + i) and i != current_index:
			switch_to(i)
	if current_weapon:
		ammo_changed.emit(current_weapon.current_ammo, current_weapon.max_ammo, current_weapon.reserve_ammo)

func _is_owner() -> bool:
	var p: Node = get_parent()
	if p != null and p.has_method("is_owner"):
		return p.call("is_owner")
	return false

func switch_to(index: int) -> void:
	if index < 0 or index >= weapons.size():
		return
	if index == current_index:
		return
	# hide current
	if current_weapon:
		current_weapon.visible = false
	current_index = index
	_equip(current_index)

func _equip(index: int) -> void:
	current_weapon = get_node_or_null(weapons[index]) as WeaponBase
	if current_weapon:
		# owner sees only the viewmodel; keep world-space weapon hidden
		current_weapon.visible = not _is_owner()
		if _is_owner():
			current_weapon.position = Vector3(0, -100, 0)
		weapon_switched.emit(current_weapon)

func get_current() -> WeaponBase:
	return current_weapon

func try_fire() -> bool:
	if current_weapon == null:
		return false
	var fired: bool = current_weapon.fire()
	if fired:
		# notify listeners via signal already
		pass
	return fired

func try_reload() -> void:
	if current_weapon:
		current_weapon.reload()
