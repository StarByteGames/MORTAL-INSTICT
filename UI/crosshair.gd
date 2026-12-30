extends Control
class_name Crosshair

var profile: Dictionary = {}

var _spread: float = 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_process(true)
	_load_profile_from_settings()

func _process(_delta: float) -> void:
	if profile.get("dynamic_spread", false):
		var spd := 0.0
		var players := get_tree().get_nodes_in_group("player")
		for p in players:
			if p.has_method("is_owner") and p.is_owner():
				spd = Vector2(p.velocity.x, p.velocity.z).length()
				break
		_spread = clamp(spd * 0.5, 0.0, 8.0)
	else:
		_spread = 0.0
	queue_redraw()

func set_profile(p: Dictionary) -> void:
	profile = p.duplicate(true)
	queue_redraw()

func _load_profile_from_settings() -> void:
	# Load selected profile name from settings
	var cfg := ConfigFile.new()
	cfg.load("user://settings.cfg")
	var selected := "Classic"
	if cfg.has_section_key("crosshair", "selected"):
		selected = cfg.get_value("crosshair", "selected")
	# Load custom profiles
	var profiles := _builtin_profiles()
	if cfg.has_section("crosshair_profiles"):
		for key in cfg.get_section_keys("crosshair_profiles"):
			var json_str: String = cfg.get_value("crosshair_profiles", key)
			var parsed = JSON.parse_string(json_str)
			if parsed is Dictionary:
				parsed["builtin"] = false
				profiles[key] = parsed
	if profiles.has(selected):
		set_profile(profiles[selected])
	else:
		set_profile(profiles["Classic"])

static func _builtin_profiles() -> Dictionary:
	var p := {}
	# Classic
	p["Classic"] = _make_profile("Classic", true, Color(0,1,0,1), false, 1, 1.0, true, 2, 1.0, true, 6, 2, 3, 1.0, true, 6, 2, 3, 1.0, false, 0, 2, false, 0.0, false)
	# Small Cross
	p["Small Cross"] = _make_profile("Small Cross", true, Color(0,1,0,1), false, 1, 1.0, false, 0, 1.0, true, 4, 1, 2, 1.0, true, 4, 1, 2, 1.0, false, 0, 2, false, 0.0, false)
	# Dot
	p["Dot"] = _make_profile("Dot", true, Color(1,0,0,1), false, 1, 1.0, true, 2, 1.0, false, 0, 1, 2, 1.0, false, 0, 1, 2, 1.0, false, 0, 2, false, 0.0, false)
	# Cross with Dot
	p["Cross with Dot"] = _make_profile("Cross with Dot", true, Color(0,1,0,1), true, 1, 0.8, true, 2, 1.0, true, 6, 2, 3, 1.0, true, 6, 2, 3, 1.0, false, 0, 2, false, 0.0, false)
	# Circle
	p["Circle"] = _make_profile("Circle", true, Color(0,1,0,1), true, 1, 0.8, false, 0, 1.0, false, 0, 1, 2, 1.0, false, 0, 1, 2, 1.0, true, 10, 2, false, 0.0, false)
	# T-Shape
	p["T-Shape"] = _make_profile("T-Shape", true, Color(0,1,0,1), false, 1, 1.0, false, 0, 1.0, true, 6, 2, 3, 1.0, true, 6, 2, 3, 1.0, false, 0, 2, true, 0.0, false)
	return p

static func _make_profile(name: String, builtin: bool, color: Color,
	outline: bool, ot: int, oo: float,
	dot: bool, ds: int, do_: float,
	inner: bool, il: int, it: int, ig: int, io: float,
	outer: bool, ol: int, ot2: int, og: int, oo2: float,
	circle: bool, cr: int, ct: int,
	tshape: bool, rot: float, dyn: bool) -> Dictionary:
	return {
		"name": name,
		"builtin": builtin,
		"color": color,
		"outline": outline,
		"outline_thickness": ot,
		"outline_opacity": oo,
		"dot": dot,
		"dot_size": ds,
		"dot_opacity": do_,
		"inner": inner,
		"inner_length": il,
		"inner_thickness": it,
		"inner_gap": ig,
		"inner_opacity": io,
		"outer": outer,
		"outer_length": ol,
		"outer_thickness": ot2,
		"outer_gap": og,
		"outer_opacity": oo2,
		"circle": circle,
		"circle_radius": cr,
		"circle_thickness": ct,
		"t_style": tshape,
		"rotation": rot,
		"dynamic_spread": dyn,
	}

func _draw() -> void:
	if profile.is_empty():
		return
	var center := size * 0.5
	var color: Color = profile.get("color", Color.WHITE)
	var rot: float = deg_to_rad(profile.get("rotation", 0.0))
	# outline helper
	var outline_on: bool = profile.get("outline", false)
	var ot: int = int(profile.get("outline_thickness", 1))
	var oo: float = float(profile.get("outline_opacity", 1.0))
	var outline_color := Color(0, 0, 0, oo)

	# Dynamic spread increases gaps
	var spread := _spread

	# Draw circle
	if profile.get("circle", false):
		var cr := float(profile.get("circle_radius", 10))
		var ct := float(profile.get("circle_thickness", 2))
		if outline_on:
			draw_arc(center, cr + ot, 0, TAU, 64, outline_color, ct + ot * 2, true)
		draw_arc(center, cr, 0, TAU, 64, color, ct, true)

	# Helper to draw a line with outline
	var draw_line_seg := func(a: Vector2, b: Vector2, thick: float, op: float, is_outer: bool):
		var c := Color(color.r, color.g, color.b, op)
		if outline_on:
			draw_line(a, b, Color(0,0,0,oo), thick + ot * 2, true)
		draw_line(a, b, c, thick, true)

	# Inner lines
	if profile.get("inner", false):
		var il := float(profile.get("inner_length", 6))
		var it := float(profile.get("inner_thickness", 2))
		var ig := float(profile.get("inner_gap", 3)) + spread
		var io := float(profile.get("inner_opacity", 1.0))
		var dirs: Array[Vector2] = [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]
		if profile.get("t_style", false):
			dirs = [Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]  # hide top
		for d in dirs:
			var rd: Vector2 = d.rotated(rot)
			var start: Vector2 = center + rd * ig
			var end: Vector2 = center + rd * (ig + il)
			draw_line_seg.call(start, end, it, io, false)

	# Outer lines
	if profile.get("outer", false):
		var ol := float(profile.get("outer_length", 6))
		var oth := float(profile.get("outer_thickness", 2))
		var og: float = float(profile.get("outer_gap", 3)) + spread
		var io2 := float(profile.get("outer_opacity", 1.0))
		var dirs2: Array[Vector2] = [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]
		if profile.get("t_style", false):
			dirs2 = [Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)]
		for d in dirs2:
			var rd: Vector2 = d.rotated(rot)
			var start: Vector2 = center + rd * og
			var end: Vector2 = center + rd * (og + ol)
			draw_line_seg.call(start, end, oth, io2, true)

	# Center dot
	if profile.get("dot", false):
		var ds := float(profile.get("dot_size", 2))
		var do_ := float(profile.get("dot_opacity", 1.0))
		var dc := Color(color.r, color.g, color.b, do_)
		if outline_on:
			draw_circle(center, ds + ot, Color(0,0,0,oo))
		draw_circle(center, ds, dc)