extends WeaponBase
class_name HitscanWeapon

@export var range_m: float = 100.0
@export var tracer_color: Color = Color(1.0, 0.8, 0.3, 1.0)
@export var skin_material: Material = null

var _player_camera: Camera3D = null

var _fire_player: AudioStreamPlayer3D = null
var _reload_player: AudioStreamPlayer3D = null
var _empty_player: AudioStreamPlayer3D = null

func _ready() -> void:
	super._ready()
	_apply_skin()
	# audio players
	_fire_player = AudioStreamPlayer3D.new()
	_fire_player.stream = load("res://Audio/gunshot.wav")
	_fire_player.unit_size = 4.0
	add_child(_fire_player)
	_reload_player = AudioStreamPlayer3D.new()
	_reload_player.stream = load("res://Audio/reload.wav")
	add_child(_reload_player)
	_empty_player = AudioStreamPlayer3D.new()
	_empty_player.stream = load("res://Audio/empty.wav")
	add_child(_empty_player)
	# find camera in parent chain
	var node: Node = self
	while node != null:
		if node is Player:
			_player_camera = (node as Player).camera
			break
		node = node.get_parent()

func _apply_skin() -> void:
	if skin_material == null:
		return
	var default_mat: Material = load("res://Materials/weapon_mat.tres")
	for child in get_children():
		if child is MeshInstance3D:
			var mi: MeshInstance3D = child as MeshInstance3D
			var cur: Material = mi.get_surface_override_material(0)
			if cur == null or cur == default_mat:
				mi.set_surface_override_material(0, skin_material)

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
	if current_ammo <= 0:
		if _empty_player:
			_empty_player.play()
		return false
	var ok: bool = super.fire()
	if not ok:
		return false
	if _fire_player:
		_fire_player.play()
	_do_raycast()
	_play_fire_anim()
	return true

func reload() -> void:
	super.reload()
	if _reload_player:
		_reload_player.play()
	_play_reload_anim()

func _play_fire_anim() -> void:
	# recoil kick on the whole weapon
	var start_pos: Vector3 = position
	var start_rot: Vector3 = rotation
	var tw := create_tween()
	tw.tween_property(self, "position", start_pos + Vector3(0, 0, 0.05), 0.05) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "position", start_pos, 0.12) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	# slide / bolt rack
	var slide: Node3D = get_node_or_null("Slide") as Node3D
	if slide:
		var s0: Vector3 = slide.position
		var st := create_tween()
		st.tween_property(slide, "position", s0 + Vector3(0, 0, 0.04), 0.06)
		st.tween_property(slide, "position", s0, 0.1)

func _play_reload_anim() -> void:
	var mag: Node3D = get_node_or_null("Magazine") as Node3D
	if mag:
		var m0: Vector3 = mag.position
		var mt := create_tween()
		mt.tween_property(mag, "position", m0 + Vector3(0, -0.12, 0), 0.18) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		mt.tween_property(mag, "position", m0, 0.22) \
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var slide: Node3D = get_node_or_null("Slide") as Node3D
	if slide:
		var s0: Vector3 = slide.position
		var st := create_tween()
		st.tween_interval(0.2)
		st.tween_property(slide, "position", s0 + Vector3(0, 0, 0.05), 0.08)
		st.tween_property(slide, "position", s0, 0.1)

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
		player.rpc_spawn_impact.rpc(from, result.position, result.normal)
	# damage hook (if target has take_damage)
	var collider: Object = result.collider
	if collider != null and collider.has_method("take_damage"):
		collider.call("take_damage", damage, player.player_id if player else 0)
