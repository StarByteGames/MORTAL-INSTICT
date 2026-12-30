extends WeaponBase
class_name HitscanWeapon

@export var range_m: float = 100.0
@export var tracer_color: Color = Color(1.0, 0.8, 0.3, 1.0)

var _player_camera: Camera3D = null

func _ready() -> void:
	super._ready()
	# find camera in parent chain
	var node: Node = self
	while node != null:
		if node is Player:
			_player_camera = (node as Player).camera
			break
		node = node.get_parent()

func _apply_recoil() -> void:
	if _player_camera == null:
		return
	var p: Player = _find_player()
	_player_camera.rotation.x -= recoil_pitch
	if p:
		p._pitch = _player_camera.rotation.x
	# small yaw kick
	if p:
		p._yaw += randf_range(-recoil_yaw, recoil_yaw)
		p.rotation.y = p._yaw

func _find_player() -> Player:
	var node: Node = self
	while node != null:
		if node is Player:
			return node as Player
		node = node.get_parent()
	return null

func fire() -> bool:
	var ok: bool = super.fire()
	if not ok:
		return false
	_do_raycast()
	return true

func _do_raycast() -> void:
	if _player_camera == null:
		return
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	if space == null:
		return
	var from: Vector3 = _player_camera.global_position
	var to: Vector3 = from + (-_player_camera.global_transform.basis.z) * range_m
	var query := PhysicsRayQueryParameters3D.create(from, to)
	# exclude player body
	var player: Player = _find_player()
	if player:
		query.exclude = [player.get_rid()]
	var result: Dictionary = space.intersect_ray(query)
	if result.is_empty():
		return
	# broadcast impact to all peers
	if player:
		player.rpc_spawn_impact.rpc(result.position)
	# damage hook (if target has take_damage)
	var collider: Object = result.collider
	if collider != null and collider.has_method("take_damage"):
		collider.call("take_damage", damage, player.player_id if player else 0)
