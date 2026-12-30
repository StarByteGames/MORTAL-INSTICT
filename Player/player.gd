extends CharacterBody3D
class_name Player

@export var walk_speed: float = 4.0
@export var sprint_speed: float = 6.0
@export var sprint_ramp_time: float = 0.6
@export var ground_accel: float = 10.0
@export var friction: float = 5.0
@export var stop_speed: float = 1.5
@export var gravity: float = 15.0
@export var jump_velocity: float = 5.2
@export var air_accel: float = 12.0
@export var air_wish_cap: float = 0.55
@export var max_bhop_speed: float = 15.0
@export var jump_buffer: float = 0.1
var fov_horizontal: float = 90.0
@export var fov_speed_scale: float = 3.0
@export var crouch_height: float = 1.2
@export var crouch_speed: float = 3.0
@export var slide_duration: float = 1.5
@export var slide_min_speed: float = 5.0
@export var slide_boost: float = 1.5
@export var slide_friction: float = 2.0
@export var slide_cooldown: float = 0.8
@export var slide_camera_drop: float = 0.6
var mouse_sensitivity: float = 0.0022
var mouse_smoothing: bool = false
var smoothing_strength: float = 30.0
var _target_yaw: float = 0.0
var _target_pitch: float = 0.0
var _viewmodel_weapon: Node3D = null

var player_id: int = 0
var health: int = 100
var max_health: int = 100

# Replicated server state
var server_position: Vector3 = Vector3.ZERO
var server_rotation_y: float = 0.0
var server_pitch: float = 0.0

@onready var camera: Camera3D = $Camera3D
@onready var weapon_manager: Node = $WeaponManager

var _yaw: float = 0.0
var _pitch: float = 0.0
var _head_bob_time: float = 0.0
var _head_bob_offset: float = 0.0
var _jump_buffer_timer: float = 0.0
var _sprint_speed_current: float = 3.8
var _jumped_this_frame: bool = false
var _landing_offset: float = 0.0
var _camera_base_height: float = 1.6
var _target_fov: float = 70.0
var _viewmodel_recoil_cd: float = 0.0
var _aiming: bool = false
var _fire_audio: AudioStreamPlayer = null
var _was_on_floor: bool = true
var _sliding: bool = false
var _slide_timer: float = 0.0
var _slide_cooldown_timer: float = 0.0
var _slide_pending_landing: bool = false
var _slide_dir: Vector3 = Vector3.ZERO
var _slide_held: bool = false
var _slide_trigger: bool = false
var _blocked_stand: bool = false

# Input state (client predicted / server applied)
var _input_dir: Vector2 = Vector2.ZERO
var _sprint: bool = false
var _crouch: bool = false
var _jump_requested: bool = false

# Reconciliation
var _last_server_pos: Vector3 = Vector3.ZERO
var _has_server_state: bool = false

func _ready() -> void:
	add_to_group("player")
	server_position = global_position
	_yaw = rotation.y
	_pitch = camera.rotation.x
	_target_yaw = _yaw
	_target_pitch = _pitch
	server_rotation_y = _yaw
	server_pitch = _pitch
	var _fov_horizontal := 90.0
	if is_owner():
		var cfg := ConfigFile.new()
		cfg.load("user://settings.cfg")
		if cfg.has_section_key("settings", "mouse_sensitivity"):
			mouse_sensitivity = cfg.get_value("settings", "mouse_sensitivity")
		if mouse_sensitivity <= 0.0:
			mouse_sensitivity = 0.0022
		if cfg.has_section_key("settings", "fov"):
			_fov_horizontal = cfg.get_value("settings", "fov")
		if cfg.has_section_key("settings", "mouse_smoothing"):
			mouse_smoothing = cfg.get_value("settings", "mouse_smoothing")
		if cfg.has_section_key("settings", "smoothing_strength"):
			smoothing_strength = cfg.get_value("settings", "smoothing_strength")
	fov_horizontal = _fov_horizontal
	camera.fov = _horizontal_fov_to_camera(fov_horizontal)
	_target_fov = camera.fov
	if is_owner():
		print("PLAYER_FOV_READY horizontal=", fov_horizontal, " camera.fov=", camera.fov)
	if is_owner():
		camera.current = true
		_setup_viewmodel()
		_fire_audio = AudioStreamPlayer.new()
		_fire_audio.stream = load("res://Audio/gunshot.wav")
		add_child(_fire_audio)
		if weapon_manager:
			weapon_manager.weapon_switched.connect(_on_weapon_switched)
			if weapon_manager.get_current():
				weapon_manager.get_current().visible = false
			for w in weapon_manager.get_children():
				if w is Node3D:
					(w as Node3D).visible = false

func is_owner() -> bool:
	return multiplayer.get_unique_id() == player_id

func apply_fov_horizontal(horizontal_fov: float) -> void:
	fov_horizontal = horizontal_fov

func _horizontal_fov_to_camera(horizontal_fov: float) -> float:
	var aspect := _current_aspect_ratio()
	if camera.keep_aspect == Camera3D.KEEP_WIDTH:
		return horizontal_fov
	# KEEP_HEIGHT: camera.fov is vertical
	return rad_to_deg(2.0 * atan(tan(deg_to_rad(horizontal_fov * 0.5)) / aspect))

func _current_aspect_ratio() -> float:
	var vp := get_viewport()
	if vp:
		var sz := vp.get_visible_rect().size
		if sz.y > 0.0:
			return sz.x / sz.y
	return 16.0 / 9.0

func _add_csg_box(parent: Node3D, pos: Vector3, size: Vector3, rot: Vector3, mat: Material) -> void:
	var b := CSGBox3D.new()
	b.position = pos
	b.size = size
	b.rotation_degrees = rot
	b.material = mat
	parent.add_child(b)

func _add_csg_cyl(parent: Node3D, pos: Vector3, radius: float, height: float, rot: Vector3, mat: Material) -> void:
	var c := CSGCylinder3D.new()
	c.position = pos
	c.radius = radius
	c.height = height
	c.rotation_degrees = rot
	c.material = mat
	c.sides = 24
	parent.add_child(c)

func _add_csg_sphere(parent: Node3D, pos: Vector3, radius: float, mat: Material) -> void:
	var s := CSGSphere3D.new()
	s.position = pos
	s.radius = radius
	s.radial_segments = 24
	s.rings = 12
	s.material = mat
	parent.add_child(s)

func _setup_viewmodel() -> void:
	var vm := Node3D.new()
	vm.name = "Viewmodel"
	camera.add_child(vm)
	vm.position = Vector3(0.22, -0.22, -0.32)
	vm.rotation_degrees = Vector3(0, -12, 0)

	# Lighting for viewmodel
	var key := OmniLight3D.new()
	key.light_color = Color(1.0, 0.95, 0.9, 1)
	key.light_energy = 2.5
	key.omni_range = 2.0
	key.position = Vector3(0.4, 0.6, 0.2)
	camera.add_child(key)
	var rim := OmniLight3D.new()
	rim.light_color = Color(0.6, 0.7, 1.0, 1)
	rim.light_energy = 1.5
	rim.omni_range = 2.0
	rim.position = Vector3(-0.4, 0.2, -0.3)
	camera.add_child(rim)

	# Materials
	var sleeve_mat: StandardMaterial3D = StandardMaterial3D.new()
	sleeve_mat.albedo_color = Color(0.15, 0.17, 0.2, 1)
	sleeve_mat.roughness = 0.7
	sleeve_mat.metallic = 0.2
	var glove_mat: StandardMaterial3D = StandardMaterial3D.new()
	glove_mat.albedo_color = Color(0.08, 0.09, 0.11, 1)
	glove_mat.roughness = 0.4
	glove_mat.metallic = 0.15
	var skin_mat: StandardMaterial3D = StandardMaterial3D.new()
	skin_mat.albedo_color = Color(0.8, 0.66, 0.56, 1)
	skin_mat.roughness = 0.5

	# Viewmodel weapon (instances the equipped weapon scene)
	var weapon_view := Node3D.new()
	weapon_view.name = "WeaponView"
	vm.add_child(weapon_view)
	weapon_view.position = Vector3(0.05, -0.05, -0.18)
	_viewmodel_weapon = weapon_view
	_update_viewmodel_weapon()
	# (arms removed; only the weapon is shown)

func _update_viewmodel_weapon() -> void:
	if _viewmodel_weapon == null:
		return
	for c in _viewmodel_weapon.get_children():
		c.queue_free()
	if weapon_manager == null or weapon_manager.get_current() == null:
		return
	var cur: Node = weapon_manager.get_current()
	var path: String = cur.scene_file_path
	if path == "":
		return
	var packed: PackedScene = load(path) as PackedScene
	if packed == null:
		return
	var inst: Node = packed.instantiate()
	_viewmodel_weapon.add_child(inst)
	# scale down to viewmodel size and orient
	if inst is Node3D:
		(inst as Node3D).scale = Vector3(1.4, 1.4, 1.4)
		(inst as Node3D).rotation_degrees = Vector3(0, 180, 0)

func _on_weapon_switched(weapon: WeaponBase) -> void:
	_update_viewmodel_weapon()
	# owner sees only the viewmodel; hide world-space weapon
	if is_owner():
		if weapon:
			weapon.visible = false
		if weapon_manager:
			for w in weapon_manager.get_children():
				if w is Node3D:
					(w as Node3D).visible = false

func _viewmodel_recoil() -> void:
	if _viewmodel_weapon == null:
		return
	var start_pos: Vector3 = _viewmodel_weapon.position
	var start_rot: Vector3 = _viewmodel_weapon.rotation
	var tw := _viewmodel_weapon.create_tween()
	tw.tween_property(_viewmodel_weapon, "position", start_pos + Vector3(0, 0, 0.06), 0.05) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(_viewmodel_weapon, "position", start_pos, 0.12) \
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

func _viewmodel_reload() -> void:
	if _viewmodel_weapon == null or _viewmodel_weapon.get_child_count() == 0:
		return
	var w: Node = _viewmodel_weapon.get_child(0)
	var slide: Node3D = w.get_node_or_null("Slide") as Node3D
	if slide:
		var s0: Vector3 = slide.position
		var st := slide.create_tween()
		st.tween_property(slide, "position", s0 + Vector3(0, 0, 0.06), 0.1)
		st.tween_property(slide, "position", s0 + Vector3(0, 0, 0.06), 0.15)
		st.tween_property(slide, "position", s0, 0.1)
	var mag: Node3D = w.get_node_or_null("Magazine") as Node3D
	if mag:
		var m0: Vector3 = mag.position
		var mt := mag.create_tween()
		mt.tween_property(mag, "position", m0 + Vector3(0, -0.15, 0), 0.2)
		mt.tween_property(mag, "position", m0, 0.25)

func _setup_body_model() -> void:
	var body: MeshInstance3D = MeshInstance3D.new()
	body.name = "Body"
	var cap: CapsuleMesh = CapsuleMesh.new()
	cap.radius = 0.4
	cap.height = 1.8
	cap.radial_segments = 24
	cap.rings = 12
	body.mesh = cap
	body.position = Vector3(0, 0.9, 0)
	var body_mat: StandardMaterial3D = StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.18, 0.2, 0.26, 1)
	body_mat.roughness = 0.5
	body_mat.metallic = 0.25
	body.material_override = body_mat
	add_child(body)
	body.visible = not is_owner()

func _unhandled_input(event: InputEvent) -> void:
	if not is_owner():
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_target_yaw -= event.relative.x * mouse_sensitivity
		_target_pitch -= event.relative.y * mouse_sensitivity
		_target_pitch = clamp(_target_pitch, deg_to_rad(-85.0), deg_to_rad(85.0))
	elif event.is_action_pressed("jump"):
		_jump_requested = true
	elif event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN):
		_jump_requested = true
	elif event.is_action_pressed("slide") and event.pressed:
		_slide_trigger = true
	elif event.is_action_pressed("pause") and event.pressed:
		pass

func _gather_input() -> void:
	_input_dir = Vector2.ZERO
	if Input.is_action_pressed("move_forward"):
		_input_dir.y += 1.0
	if Input.is_action_pressed("move_back"):
		_input_dir.y -= 1.0
	if Input.is_action_pressed("move_left"):
		_input_dir.x -= 1.0
	if Input.is_action_pressed("move_right"):
		_input_dir.x += 1.0
	if _input_dir.length() > 0.0:
		_input_dir = _input_dir.normalized()
	_sprint = Input.is_action_pressed("sprint")
	_crouch = Input.is_action_pressed("crouch")
	_slide_held = Input.is_action_pressed("slide")
	if Input.is_key_pressed(KEY_SPACE):
		_jump_buffer_timer = jump_buffer

func _physics_process(delta: float) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	_jump_buffer_timer = max(_jump_buffer_timer - delta, 0.0)
	if multiplayer.is_server():
		# Host-owned player gathers input locally; remote players use RPC input
		if is_owner():
			_gather_input()
			_update_smoothed_view(delta)
		# Server applies last received input (stored via RPC)
		_apply_movement(delta, _input_dir, _sprint, _jump_requested)
		_jump_requested = false
		if global_position.y < -20.0:
			global_position = Vector3(0.0, 1.0, 0.0)
			velocity = Vector3.ZERO
		server_position = global_position
		server_rotation_y = rotation.y
		server_pitch = camera.rotation.x
		# broadcast state to clients
		rpc_update_state.rpc(global_position, rotation.y, camera.rotation.x, health, _crouch)
		return

	if is_owner():
		_gather_input()
		_update_smoothed_view(delta)
		# send input to server
		rpc_submit_input.rpc_id(1, _input_dir, _sprint, _crouch, _jump_requested, _yaw, _pitch)
		# predict locally
		_apply_movement(delta, _input_dir, _sprint, _jump_requested)
		_jump_requested = false
		# reconciliation with server state
		if _has_server_state:
			var diff: float = global_position.distance_to(server_position)
			if diff > 3.0:
				global_position = server_position
				rotation.y = server_rotation_y
				camera.rotation.x = server_pitch
				_yaw = server_rotation_y
				_pitch = server_pitch
			elif diff > 0.1:
				global_position = global_position.lerp(server_position, 0.2)
		return

	# Remote player: interpolate toward server state
	if _has_server_state:
		global_position = global_position.lerp(server_position, 10.0 * delta)
		rotation.y = lerp_angle(rotation.y, server_rotation_y, 10.0 * delta)
		camera.rotation.x = lerp(camera.rotation.x, server_pitch, 10.0 * delta)

func _air_accelerate(wish_dir: Vector3, wish_speed: float, delta: float) -> void:
	var current_speed: float = velocity.dot(wish_dir)
	var add_speed: float = wish_speed - current_speed
	if add_speed <= 0.0:
		return
	var accel_speed: float = air_accel * delta * wish_speed
	if accel_speed > add_speed:
		accel_speed = add_speed
	velocity.x += wish_dir.x * accel_speed
	velocity.z += wish_dir.z * accel_speed

func _update_smoothed_view(delta: float) -> void:
	if not mouse_smoothing:
		_yaw = _target_yaw
		_pitch = _target_pitch
	else:
		var t: float = clamp(smoothing_strength / 100.0, 0.0, 1.0)
		# higher strength = slower follow; frame-rate independent
		var speed: float = lerp(60.0, 12.5, t)
		var factor: float = 1.0 - exp(-speed * delta)
		_yaw = lerp_angle(_yaw, _target_yaw, factor)
		_pitch = lerp(_pitch, _target_pitch, factor)
	rotation.y = _yaw
	camera.rotation.x = _pitch

func _apply_movement(delta: float, input_dir: Vector2, sprinting: bool, jump: bool) -> void:
	_slide_cooldown_timer = max(0.0, _slide_cooldown_timer - delta)
	# crouch / slide camera + collision
	var low: bool = _crouch or _sliding or _blocked_stand
	var target_cam_height: float = crouch_height if low else 1.6
	if _sliding:
		target_cam_height -= slide_camera_drop
	_camera_base_height = move_toward(_camera_base_height, target_cam_height, 8.0 * delta)
	var col: CollisionShape3D = get_node_or_null("CollisionShape3D")
	if col and col.shape is CapsuleShape3D:
		var cap: CapsuleShape3D = col.shape
		cap.height = 1.2 if low else 1.8
		col.position.y = cap.height * 0.5
	# sprint speed ramp (gradual)
	var target_speed: float = walk_speed
	if _crouch:
		target_speed = crouch_speed
	elif sprinting:
		_sprint_speed_current = move_toward(_sprint_speed_current, sprint_speed, (sprint_speed - walk_speed) / sprint_ramp_time * delta)
		target_speed = _sprint_speed_current
	# wish direction (horizontal only)
	var forward: Vector3 = -transform.basis.z
	var right: Vector3 = transform.basis.x
	var wish_dir: Vector3 = (right * input_dir.x + forward * input_dir.y)
	wish_dir.y = 0.0
	if wish_dir.length() > 0.0:
		wish_dir = wish_dir.normalized()
	var on_floor: bool = is_on_floor()
	# pending slide from air
	if not on_floor and _slide_held:
		_slide_pending_landing = true
	# jump buffer
	var do_jump: bool = on_floor and (jump or _jump_buffer_timer > 0.0)
	if do_jump:
		# cancel slide, keep momentum
		_sliding = false
		_slide_timer = 0.0
		velocity.y = jump_velocity
		_jump_buffer_timer = 0.0
	# apply gravity
	if not on_floor:
		velocity.y -= gravity * delta
	else:
		if velocity.y < 0.0:
			velocity.y = 0.0
	var horizontal: Vector3 = Vector3(velocity.x, 0.0, velocity.z)
	# slide timer
	if _sliding:
		_slide_timer -= delta
		if _slide_timer <= 0.0 or not on_floor:
			_sliding = false
			_slide_timer = 0.0
	# start slide
	var can_start: bool = false
	if on_floor and not _sliding and _slide_cooldown_timer <= 0.0:
		if (_slide_held or _slide_trigger) and horizontal.length() >= slide_min_speed:
			can_start = true
	if _slide_pending_landing and on_floor:
		_slide_pending_landing = false
		if not _sliding and _slide_cooldown_timer <= 0.0 and horizontal.length() >= slide_min_speed:
			can_start = true
	if can_start:
		_sliding = true
		_slide_timer = slide_duration
		_slide_dir = horizontal.normalized() if horizontal.length() > 0.0 else Vector3.ZERO
		horizontal += _slide_dir * slide_boost
		var nhb: float = horizontal.length()
		if nhb > max_bhop_speed:
			horizontal = horizontal.normalized() * max_bhop_speed
		_slide_cooldown_timer = slide_cooldown
	_slide_trigger = false
	# movement
	if on_floor and not do_jump:
		if _sliding:
			# slide friction
			var ss: float = horizontal.length()
			if ss > 0.0:
				var drop: float = ss * slide_friction * delta
				var ns: float = max(ss - drop, 0.0)
				horizontal = horizontal * (ns / ss)
		else:
			# friction
			var speed: float = horizontal.length()
			if speed > 0.0:
				var control: float = max(speed, stop_speed)
				var drop: float = control * friction * delta
				var new_speed: float = max(speed - drop, 0.0)
				horizontal = horizontal * (new_speed / speed)
			# accelerate toward wish_dir
			if wish_dir.length() > 0.0:
				var current: float = horizontal.dot(wish_dir)
				var add: float = target_speed - current
				if add > 0.0:
					var accel_speed: float = ground_accel * delta * target_speed
					if accel_speed > add:
						accel_speed = add
					horizontal += wish_dir * accel_speed
	# air (and jump tick): quake air accel
	if (not on_floor) or do_jump:
		if wish_dir.length() > 0.0:
			var current: float = horizontal.dot(wish_dir)
			var add: float = air_wish_cap - current
			if add > 0.0:
				var accel_speed: float = min(add, air_accel * target_speed * delta)
				horizontal += wish_dir * accel_speed
	# cap horizontal speed
	var hspeed: float = horizontal.length()
	if hspeed > max_bhop_speed:
		horizontal = horizontal.normalized() * max_bhop_speed
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	move_and_slide()
	# stand up obstacle check after slide ends
	if not _sliding and not _crouch and _blocked_stand:
		if _can_stand():
			_blocked_stand = false
	if not _sliding and low and not _crouch and not _can_stand() and not _blocked_stand:
		# if slide just ended and cannot stand, stay low
		pass
	var landed: bool = (not _was_on_floor) and is_on_floor()
	_was_on_floor = is_on_floor()
	_update_head_bob(delta, input_dir, on_floor, sprinting)
	var cur_speed: float = Vector2(velocity.x, velocity.z).length()
	_target_fov = _horizontal_fov_to_camera(fov_horizontal) + clamp((cur_speed / sprint_speed) * fov_speed_scale, 0.0, 3.0)
	if _sprint and not _crouch:
		_target_fov += 5.0
	if _sliding:
		_target_fov += 3.0
	if _aiming:
		_target_fov -= 20.0
	if landed and is_owner():
		_landing_offset = -0.08
	# blocked stand handling
	if not _sliding and not _crouch:
		if not _can_stand():
			_blocked_stand = true
		else:
			_blocked_stand = false

func _can_stand() -> bool:
	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var from: Vector3 = global_position + Vector3(0.0, 1.0, 0.0)
	var to: Vector3 = global_position + Vector3(0.0, 1.8, 0.0)
	var params: PhysicsRayQueryParameters3D = PhysicsRayQueryParameters3D.create(from, to)
	params.exclude = [self]
	var hit: Dictionary = space.intersect_ray(params)
	return hit.is_empty()

func _update_head_bob(delta: float, input_dir: Vector2, on_floor: bool, sprinting: bool) -> void:
	if not is_owner():
		return
	var speed: float = Vector2(velocity.x, velocity.z).length()
	if on_floor and speed > 0.5 and input_dir != Vector2.ZERO:
		var freq: float = 7.5
		var amp: float = 0.03
		_head_bob_time += delta * freq
		_head_bob_offset = lerp(_head_bob_offset, sin(_head_bob_time) * amp, 12.0 * delta)
	else:
		_head_bob_time = 0.0
		_head_bob_offset = lerp(_head_bob_offset, 0.0, 8.0 * delta)
	_landing_offset = lerp(_landing_offset, 0.0, 10.0 * delta)
	camera.position.y = _camera_base_height + _head_bob_offset + _landing_offset

func _process(_delta: float) -> void:
	if not is_owner():
		return
	_viewmodel_recoil_cd = max(_viewmodel_recoil_cd - _delta, 0.0)
	_aiming = Input.is_action_pressed("aim")
	# keep world-space weapons hidden for the owner (and push them out of view)
	if is_owner() and weapon_manager:
		for w in weapon_manager.get_children():
			if w is Node3D:
				var wn: Node3D = w as Node3D
				wn.visible = false
				wn.position = Vector3(0, -100, 0)
	if _viewmodel_weapon:
		var aim_pos: Vector3 = Vector3(0.02, -0.03, -0.16) if _aiming else Vector3(0.05, -0.05, -0.18)
		_viewmodel_weapon.position = _viewmodel_weapon.position.lerp(aim_pos, 10.0 * _delta)
	camera.fov = lerp(camera.fov, _target_fov, 8.0 * _delta)
	var roll_target: float = -_input_dir.x * 0.05
	if _sliding:
		roll_target += 0.08
	camera.rotation.z = lerp(camera.rotation.z, roll_target, 8.0 * _delta)
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if Input.is_action_pressed("fire"):
		rpc_request_fire.rpc_id(1)
		if _viewmodel_recoil_cd <= 0.0:
			_viewmodel_recoil()
			_viewmodel_recoil_cd = 0.12
			if _fire_audio:
				_fire_audio.play()
	if Input.is_action_just_pressed("reload"):
		if weapon_manager:
			weapon_manager.try_reload()
		_viewmodel_reload()

@rpc("any_peer", "unreliable", "call_local")
func rpc_submit_input(input_dir: Vector2, sprint: bool, crouch: bool, jump: bool, yaw: float, pitch: float) -> void:
	if not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if sender != player_id:
		return
	_input_dir = input_dir
	_sprint = sprint
	_crouch = crouch
	_jump_requested = jump
	_yaw = yaw
	_pitch = pitch
	rotation.y = _yaw
	camera.rotation.x = _pitch

@rpc("any_peer", "reliable", "call_local")
func rpc_request_fire() -> void:
	if not multiplayer.is_server():
		return
	var sender: int = multiplayer.get_remote_sender_id()
	if sender != player_id:
		return
	if weapon_manager:
		weapon_manager.try_fire()

func take_damage(amount: float, from_peer: int) -> void:
	if not multiplayer.is_server():
		return
	health -= int(amount)
	if health <= 0:
		health = max_health
		global_position = Vector3(0, 1, 0)
		server_position = global_position

@rpc("authority", "unreliable")
func rpc_update_state(pos: Vector3, rot_y: float, pitch: float, hp: int, crouch: bool) -> void:
	server_position = pos
	server_rotation_y = rot_y
	server_pitch = pitch
	health = hp
	_crouch = crouch
	_camera_base_height = crouch_height if _crouch else 1.6
	var col: CollisionShape3D = get_node_or_null("CollisionShape3D")
	if col and col.shape is CapsuleShape3D:
		var cap: CapsuleShape3D = col.shape
		cap.height = 1.2 if _crouch else 1.8
		col.position.y = cap.height * 0.5
	_has_server_state = true
	if not is_owner() and not multiplayer.is_server():
		# remote: snap/interp handled in physics, but set target
		pass
	elif is_owner() and not multiplayer.is_server():
		# reconciliation
		var diff: float = global_position.distance_to(server_position)
		if diff > 3.0:
			global_position = server_position
			rotation.y = server_rotation_y
			camera.rotation.x = server_pitch
			_yaw = server_rotation_y
			_pitch = server_pitch
		elif diff > 0.1:
			global_position = global_position.lerp(server_position, 0.2)

@rpc("authority", "reliable", "call_local")
func rpc_spawn_impact(from: Vector3, pos: Vector3, normal: Vector3) -> void:
	# tracer (visible bullet)
	var tracer: MeshInstance3D = MeshInstance3D.new()
	var box: BoxMesh = BoxMesh.new()
	var length: float = from.distance_to(pos)
	box.size = Vector3(0.02, 0.02, length if length > 0.001 else 0.001)
	tracer.mesh = box
	var tmat: StandardMaterial3D = StandardMaterial3D.new()
	tmat.albedo_color = Color(1.0, 0.9, 0.3, 1.0)
	tmat.emission_enabled = true
	tmat.emission = Color(1.0, 0.9, 0.3, 1.0)
	tmat.emission_energy_multiplier = 4.0
	tracer.material_override = tmat
	get_tree().current_scene.add_child(tracer)
	tracer.global_position = (from + pos) * 0.5
	if length > 0.001:
		tracer.look_at(pos, Vector3.UP)
	var tt: Tween = tracer.create_tween()
	tt.tween_property(tracer, "scale", Vector3(0.0, 0.0, 1.0), 0.08)
	tt.tween_callback(tracer.queue_free)

	# dent (bullet hole) on the surface
	var dent: MeshInstance3D = MeshInstance3D.new()
	var disk: CylinderMesh = CylinderMesh.new()
	disk.top_radius = 0.05
	disk.bottom_radius = 0.05
	disk.height = 0.01
	dent.mesh = disk
	var dmat: StandardMaterial3D = StandardMaterial3D.new()
	dmat.albedo_color = Color(0.05, 0.05, 0.05, 1)
	dmat.roughness = 1.0
	dent.material_override = dmat
	get_tree().current_scene.add_child(dent)
	dent.global_position = pos + normal * 0.005
	if normal.length() > 0.001:
		dent.look_at(pos + normal, Vector3.UP)
		dent.rotate_object_local(Vector3.RIGHT, deg_to_rad(90.0))

	# impact flash
	var impact: MeshInstance3D = MeshInstance3D.new()
	var sphere: SphereMesh = SphereMesh.new()
	sphere.radius = 0.06
	sphere.height = 0.12
	impact.mesh = sphere
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.8, 0.3, 1.0)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.8, 0.3, 1.0)
	mat.emission_energy_multiplier = 3.0
	impact.material_override = mat
	get_tree().current_scene.add_child(impact)
	impact.global_position = pos
	var tween: Tween = impact.create_tween()
	tween.tween_property(impact, "scale", Vector3.ZERO, 0.25)
	tween.tween_callback(impact.queue_free)

	# hit sound
	var hit_audio: AudioStreamPlayer3D = AudioStreamPlayer3D.new()
	hit_audio.stream = load("res://Audio/hit.wav")
	hit_audio.global_position = pos
	get_tree().current_scene.add_child(hit_audio)
	hit_audio.play()
	var _t: SceneTreeTimer = get_tree().create_timer(1.0)
	_t.timeout.connect(hit_audio.queue_free)
