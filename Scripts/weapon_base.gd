extends Node3D
class_name WeaponBase

signal fired
signal ammo_changed(current: int, max_ammo: int)
signal reloaded

@export var weapon_name: String = "Weapon"
@export var max_ammo: int = 12
@export var reserve_ammo: int = 48
@export var damage: float = 20.0
@export var fire_rate: float = 0.15
@export var recoil_pitch: float = 0.02
@export var recoil_yaw: float = 0.01
@export var muzzle_path: NodePath = NodePath("Muzzle")

var current_ammo: int = 0
var _cooldown: float = 0.0

@onready var muzzle: Node3D = get_node_or_null(muzzle_path)

func _ready() -> void:
	current_ammo = max_ammo
	ammo_changed.emit(current_ammo, max_ammo)

func _process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown -= delta

func can_fire() -> bool:
	return _cooldown <= 0.0 and current_ammo > 0

func fire() -> bool:
	if not can_fire():
		return false
	current_ammo -= 1
	_cooldown = fire_rate
	fired.emit()
	ammo_changed.emit(current_ammo, max_ammo)
	_apply_recoil()
	return true

func reload() -> void:
	var needed: int = max_ammo - current_ammo
	var take: int = min(needed, reserve_ammo)
	reserve_ammo -= take
	current_ammo += take
	ammo_changed.emit(current_ammo, max_ammo)
	reloaded.emit()

func _apply_recoil() -> void:
	pass
