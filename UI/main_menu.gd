extends CanvasLayer
class_name MainMenu

const SETTINGS_PATH := "user://settings.cfg"

var _settings: ConfigFile = ConfigFile.new()
var _pending: ConfigFile = ConfigFile.new()
var _dirty: bool = false

var _root: Control
var _bg: ColorRect
var _screens: Dictionary = {}
var _current_state: String = "main"
var _opened_from: String = "main"
var _menu_camera: Camera3D

var _defaults := {
	"mouse_sensitivity": 0.0022,
	"fov": 90.0,
	"show_speed": true,
	"mouse_smoothing": false,
	"smoothing_strength": 30,
	"display_mode": 2,
	"monitor": 0,
	"aspect_ratio": 0,
	"resolution": Vector2i(1920, 1080),
	"scaling_mode": 0,
	"render_scale": 1.0,
	"vsync": true,
	"fps_limit": 0,
	"shadow_quality": 2,
	"master_vol": 1.0,
	"music_vol": 0.8,
	"sfx_vol": 1.0,
}

var _resolutions := [Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440)]

var _keybind_buttons: Dictionary = {}
var _crosshair_profiles: Dictionary = {}
var _crosshair_selected: String = "Classic"
var _crosshair_editing: Dictionary = {}
var _crosshair_preview: Control

func _ready() -> void:
	add_to_group("menu_manager")
	_load_settings()
	_pending = _copy_config(_settings)
	_load_crosshair_profiles()
	_apply_all_settings()
	_build_ui()
	call_deferred("_set_state", "main")

	NetworkManager.connected_to_server.connect(_on_connected)
	NetworkManager.connection_failed.connect(_on_failed)
	NetworkManager.server_disconnected.connect(_on_disconnected)
	var steam = get_node_or_null("/root/SteamManager")
	if steam:
		steam.steam_host_ready.connect(_on_steam_host_ready)
		steam.steam_join_ready.connect(_on_steam_join_ready)
		steam.steam_error.connect(_on_steam_error)

func _build_ui() -> void:
	_menu_camera = Camera3D.new()
	_menu_camera.name = "MenuCamera"
	add_child(_menu_camera)
	_menu_camera.position = Vector3(0, 12, 12)
	_menu_camera.look_at(Vector3(0, 0, 0), Vector3.UP)
	_menu_camera.current = true

	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	_root = root

	var bg := ColorRect.new()
	bg.name = "BG"
	bg.color = Color(0, 0, 0, 0.55)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bg)
	_bg = bg

	_screens["main"] = _build_main_screen(root)
	_screens["play"] = _build_play_screen(root)
	_screens["settings"] = _build_settings_screen(root)
	_screens["paused"] = _build_paused_screen(root)

	for s in _screens.values():
		s.visible = false

func _set_state(state: String) -> void:
	_current_state = state
	for k in _screens:
		_screens[k].visible = (k == state and state in ["main", "play", "settings", "paused"])
	if _bg:
		_bg.visible = (state in ["main", "play", "settings", "paused"])
	# mouse mode controlled only here
	if state in ["main", "play", "settings", "paused"]:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# HUD visibility
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		hud.visible = (state == "in_game" or state == "paused")
		var ch := hud.get_node_or_null("Crosshair")
		if ch:
			ch.visible = (state == "in_game")
	# menu camera
	if _menu_camera:
		_menu_camera.current = (state in ["main", "play", "settings", "paused"])

func _build_main_screen(parent: Control) -> Control:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var c := VBoxContainer.new()
	c.custom_minimum_size = Vector2(400, 0)
	center.add_child(c)

	var title := Label.new()
	title.text = "MORTAL INSTINCT"
	title.add_theme_font_size_override("font_size", 48)
	c.add_child(title)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 40)
	c.add_child(spacer)

	var play := Button.new()
	play.text = "Play"
	play.custom_minimum_size = Vector2(300, 50)
	play.pressed.connect(func(): _opened_from = "main"; _set_state("play"))
	c.add_child(play)

	var settings := Button.new()
	settings.text = "Settings"
	settings.custom_minimum_size = Vector2(300, 50)
	settings.pressed.connect(func(): _opened_from = "main"; _show_settings())
	c.add_child(settings)

	var quit := Button.new()
	quit.text = "Quit"
	quit.custom_minimum_size = Vector2(300, 50)
	quit.pressed.connect(func(): get_tree().quit())
	c.add_child(quit)
	return center

func _build_play_screen(parent: Control) -> Control:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var c := VBoxContainer.new()
	c.custom_minimum_size = Vector2(400, 0)
	center.add_child(c)

	var title := Label.new()
	title.text = "Play"
	title.add_theme_font_size_override("font_size", 32)
	c.add_child(title)

	var host := Button.new()
	host.text = "Host Game"
	host.custom_minimum_size = Vector2(300, 45)
	host.pressed.connect(_on_host)
	c.add_child(host)

	var join := Button.new()
	join.text = "Join Game"
	join.custom_minimum_size = Vector2(300, 45)
	join.pressed.connect(_on_join)
	c.add_child(join)

	var host_steam := Button.new()
	host_steam.text = "Host via Steam"
	host_steam.custom_minimum_size = Vector2(300, 45)
	host_steam.pressed.connect(_on_host_steam)
	c.add_child(host_steam)

	var join_steam := Button.new()
	join_steam.text = "Join via Steam"
	join_steam.custom_minimum_size = Vector2(300, 45)
	join_steam.pressed.connect(_on_join_steam)
	c.add_child(join_steam)

	var addr := LineEdit.new()
	addr.name = "AddressInput"
	addr.placeholder_text = "IP address (default 127.0.0.1)"
	addr.custom_minimum_size = Vector2(300, 35)
	c.add_child(addr)

	var status := Label.new()
	status.name = "StatusLabel"
	status.text = ""
	c.add_child(status)

	var back := Button.new()
	back.text = "Back"
	back.custom_minimum_size = Vector2(300, 45)
	back.pressed.connect(_on_back_from_sub)
	c.add_child(back)
	return center

func _on_host() -> void:
	NetworkManager.host_game()
	var status: Label = _screens["play"].find_child("StatusLabel", true, false)
	status.text = "Hosting..."
	_set_state("in_game")

func _on_join() -> void:
	var play: Control = _screens["play"]
	var addr_edit: LineEdit = play.find_child("AddressInput", true, false)
	var addr: String = addr_edit.text.strip_edges()
	if addr == "":
		addr = "127.0.0.1"
	NetworkManager.join_game(addr)
	var status: Label = play.find_child("StatusLabel", true, false)
	status.text = "Connecting..."

func _on_host_steam() -> void:
	var steam = get_node_or_null("/root/SteamManager")
	var status: Label = _screens["play"].find_child("StatusLabel", true, false)
	if steam == null or not steam.get("available"):
		if status: status.text = "Steam not available"
		return
	var ok: bool = steam.call("host_lobby")
	if not ok:
		if status: status.text = "Steam not ready"
		return
	if status: status.text = "Hosting via Steam..."

func _on_join_steam() -> void:
	var steam = get_node_or_null("/root/SteamManager")
	var status: Label = _screens["play"].find_child("StatusLabel", true, false)
	if steam == null or not steam.get("available"):
		if status: status.text = "Steam not available"
		return
	var ok: bool = steam.call("join_first_lobby")
	if not ok:
		if status: status.text = "Steam not ready"
		return
	if status: status.text = "Searching Steam lobbies..."

func _on_steam_host_ready(_lobby_id: int) -> void:
	_set_state("in_game")

func _on_steam_join_ready(_host_steam_id: int) -> void:
	pass

func _on_steam_error(reason: String) -> void:
	var status: Label = _screens["play"].find_child("StatusLabel", true, false)
	if status: status.text = reason

func _build_paused_screen(parent: Control) -> Control:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(center)
	var c := VBoxContainer.new()
	c.custom_minimum_size = Vector2(400, 0)
	center.add_child(c)

	var title := Label.new()
	title.text = "Paused"
	title.add_theme_font_size_override("font_size", 32)
	c.add_child(title)

	var resume := Button.new()
	resume.text = "Resume"
	resume.custom_minimum_size = Vector2(300, 45)
	resume.pressed.connect(_resume)
	c.add_child(resume)

	var settings := Button.new()
	settings.text = "Settings"
	settings.custom_minimum_size = Vector2(300, 45)
	settings.pressed.connect(func(): _opened_from = "paused"; _show_settings())
	c.add_child(settings)

	var disc := Button.new()
	disc.text = "Disconnect"
	disc.custom_minimum_size = Vector2(300, 45)
	disc.pressed.connect(_disconnect)
	c.add_child(disc)

	var quit := Button.new()
	quit.text = "Quit"
	quit.custom_minimum_size = Vector2(300, 45)
	quit.pressed.connect(func(): get_tree().quit())
	c.add_child(quit)
	return center

func _resume() -> void:
	_set_state("in_game")

func _disconnect() -> void:
	NetworkManager.disconnect_game()
	_set_state("main")

func _show_settings() -> void:
	_pending = _copy_config(_settings)
	_dirty = false
	if _screens.has("settings") and is_instance_valid(_screens["settings"]):
		_screens["settings"].queue_free()
	_screens["settings"] = _build_settings_screen(_root)
	_set_state("settings")

func _on_back_from_sub() -> void:
	_set_state(_opened_from if _opened_from in ["main", "paused"] else "main")

func _build_settings_screen(parent: Control) -> Control:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	parent.add_child(root)

	var panel := PanelContainer.new()
	panel.anchor_left = 0.1
	panel.anchor_top = 0.1
	panel.anchor_right = 0.9
	panel.anchor_bottom = 0.9
	panel.offset_left = 0
	panel.offset_top = 0
	panel.offset_right = 0
	panel.offset_bottom = 0
	panel.custom_minimum_size = Vector2(800, 500)
	root.add_child(panel)

	var c := VBoxContainer.new()
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(c)

	var title := Label.new()
	title.text = "Settings"
	title.add_theme_font_size_override("font_size", 32)
	c.add_child(title)

	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c.add_child(scroll)

	var tabs := TabContainer.new()
	tabs.clip_tabs = false
	tabs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.add_child(tabs)

	tabs.add_child(_build_game_tab())
	tabs.get_child(tabs.get_child_count() - 1).name = "Game"
	tabs.add_child(_build_video_tab())
	tabs.get_child(tabs.get_child_count() - 1).name = "Video"
	tabs.add_child(_build_audio_tab())
	tabs.get_child(tabs.get_child_count() - 1).name = "Audio"
	tabs.add_child(_build_controls_tab())
	tabs.get_child(tabs.get_child_count() - 1).name = "Controls"
	tabs.add_child(_build_crosshair_tab())
	tabs.get_child(tabs.get_child_count() - 1).name = "Crosshair"

	var bar := HBoxContainer.new()
	c.add_child(bar)

	var back := Button.new()
	back.text = "Back"
	back.custom_minimum_size = Vector2(120, 40)
	back.pressed.connect(_on_settings_back)
	bar.add_child(back)

	var apply := Button.new()
	apply.text = "Apply"
	apply.custom_minimum_size = Vector2(120, 40)
	apply.pressed.connect(_on_settings_apply)
	bar.add_child(apply)

	var reset := Button.new()
	reset.text = "Reset to Default"
	reset.custom_minimum_size = Vector2(180, 40)
	reset.pressed.connect(_on_settings_reset)
	bar.add_child(reset)
	return root

func _on_settings_back() -> void:
	if _dirty:
		var dlg := AcceptDialog.new()
		dlg.dialog_text = "Discard changes?"
		dlg.confirmed.connect(func():
			_pending = _copy_config(_settings)
			_dirty = false
			_set_state(_opened_from if _opened_from in ["main", "paused"] else "main")
			dlg.queue_free())
		dlg.canceled.connect(func(): dlg.queue_free())
		add_child(dlg)
		dlg.popup_centered()
	else:
		_set_state(_opened_from if _opened_from in ["main", "paused"] else "main")

func _on_settings_apply() -> void:
	var prev := _copy_config(_settings)
	_settings = _copy_config(_pending)
	# save crosshair profiles
	for pname in _crosshair_profiles:
		if _crosshair_profiles[pname].get("builtin", false):
			continue
		_settings.set_value("crosshair_profiles", pname, JSON.stringify(_crosshair_profiles[pname]))
	# remove deleted custom profiles
	if _settings.has_section("crosshair_profiles"):
		for key in _settings.get_section_keys("crosshair_profiles"):
			if not _crosshair_profiles.has(key) or _crosshair_profiles[key].get("builtin", false):
				_settings.erase_section_key("crosshair_profiles", key)
	_settings.set_value("crosshair", "selected", _crosshair_selected)
	# update editing profile name
	_crosshair_editing["name"] = _crosshair_selected
	_crosshair_profiles[_crosshair_selected] = _crosshair_editing.duplicate(true)
	_settings.save(SETTINGS_PATH)
	_apply_all_settings()
	# update HUD crosshair
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		var ch = hud.get_node_or_null("Crosshair")
		if ch and ch.has_method("set_profile"):
			ch.set_profile(_crosshair_editing)
	_dirty = false
	_show_keep_dialog(prev)

func _on_settings_reset() -> void:
	_pending = ConfigFile.new()
	for k in _defaults:
		_pending.set_value("settings", k, _defaults[k])
	_crosshair_selected = "Classic"
	_crosshair_editing = _crosshair_profiles["Classic"].duplicate(true)
	var default_keys := {"move_forward":87, "move_back":83, "move_left":65, "move_right":68, "sprint":4194325, "jump":32, "slide":67, "crouch":4194326, "fire":-1, "aim":-2, "reload":82, "pause":4194305}
	for a in default_keys:
		_pending.set_value("keys", a, default_keys[a])
	_dirty = true
	_show_settings()

func _build_game_tab() -> Control:
	var v := VBoxContainer.new()
	v.name = "Game"

	var ms_label := Label.new()
	ms_label.text = "Mouse sensitivity"
	v.add_child(ms_label)
	var ms := HSlider.new()
	ms.min_value = 0.0005
	ms.max_value = 0.005
	ms.step = 0.0001
	ms.value = _get_setting("mouse_sensitivity")
	ms.value_changed.connect(func(val): _set_setting("mouse_sensitivity", val))
	v.add_child(ms)

	var fov_label := Label.new()
	fov_label.text = "FOV"
	v.add_child(fov_label)
	var fov_row := HBoxContainer.new()
	v.add_child(fov_row)
	var fov := HSlider.new()
	fov.min_value = 70
	fov.max_value = 120
	fov.step = 1
	fov.value = _get_setting("fov")
	fov.custom_minimum_size = Vector2(180, 0)
	fov_row.add_child(fov)
	var fov_value := Label.new()
	fov_value.text = str(int(_get_setting("fov")))
	fov_row.add_child(fov_value)
	fov.value_changed.connect(func(val):
		_set_setting("fov", val)
		fov_value.text = str(int(val)))

	var ss := CheckBox.new()
	ss.text = "Show speed display"
	ss.button_pressed = _get_setting("show_speed")
	ss.toggled.connect(func(on): _set_setting("show_speed", on))
	v.add_child(ss)

	var sm := CheckBox.new()
	sm.text = "Mouse Smoothing"
	sm.button_pressed = _get_setting("mouse_smoothing")
	v.add_child(sm)

	var sm_row := HBoxContainer.new()
	v.add_child(sm_row)
	var sm_label := Label.new()
	sm_label.text = "Smoothing Strength"
	sm_row.add_child(sm_label)
	var sm_slider := HSlider.new()
	sm_slider.min_value = 0
	sm_slider.max_value = 100
	sm_slider.step = 1
	sm_slider.value = _get_setting("smoothing_strength")
	sm_slider.custom_minimum_size = Vector2(180, 0)
	sm_slider.editable = _get_setting("mouse_smoothing")
	sm_row.add_child(sm_slider)
	var sm_value := Label.new()
	sm_value.text = str(int(_get_setting("smoothing_strength")))
	sm_row.add_child(sm_value)

	sm.toggled.connect(func(on):
		_set_setting("mouse_smoothing", on)
		sm_slider.editable = on)
	sm_slider.value_changed.connect(func(val):
		_set_setting("smoothing_strength", int(val))
		sm_value.text = str(int(val)))

	return v

func _build_video_tab() -> Control:
	var v := VBoxContainer.new()
	v.name = "Video"

	var dm_label := Label.new()
	dm_label.text = "Display Mode"
	v.add_child(dm_label)
	var dm := OptionButton.new()
	for t in ["Fullscreen (exclusive)", "Windowed Fullscreen (borderless)", "Windowed"]:
		dm.add_item(t)
	dm.selected = _get_setting("display_mode")
	dm.item_selected.connect(func(i): _set_setting("display_mode", i))
	v.add_child(dm)

	var screen_count := DisplayServer.get_screen_count()
	if screen_count > 1:
		var mon_label := Label.new()
		mon_label.text = "Monitor"
		v.add_child(mon_label)
		var mon := OptionButton.new()
		for i in range(screen_count):
			mon.add_item("Screen %d" % (i + 1))
		mon.selected = _get_setting("monitor")
		mon.item_selected.connect(func(i): _set_setting("monitor", i); _set_state("settings"))
		v.add_child(mon)

	var ar_label := Label.new()
	ar_label.text = "Aspect Ratio"
	v.add_child(ar_label)
	var ar := OptionButton.new()
	for t in ["Auto (native)", "16:9", "16:10", "4:3", "5:4", "21:9", "32:9"]:
		ar.add_item(t)
	ar.selected = _get_setting("aspect_ratio")
	ar.item_selected.connect(func(i): _set_setting("aspect_ratio", i); _set_state("settings"))
	v.add_child(ar)

	var monitor_idx := int(_get_setting("monitor"))
	var monitor_size := DisplayServer.screen_get_size(monitor_idx)
	var monitor_aspect := float(monitor_size.x) / float(monitor_size.y)
	var selected_ar := int(_get_setting("aspect_ratio"))
	var ratio_val := _aspect_ratio_value(selected_ar, monitor_size)
	var differs: bool = abs(ratio_val - monitor_aspect) > 0.01
	if differs:
		var sc_label := Label.new()
		sc_label.text = "Scaling Mode"
		v.add_child(sc_label)
		var sc := OptionButton.new()
		for t in ["Stretched", "Black Bars"]:
			sc.add_item(t)
		sc.selected = _get_setting("scaling_mode")
		sc.item_selected.connect(func(i): _set_setting("scaling_mode", i))
		v.add_child(sc)

	var res_label := Label.new()
	res_label.text = "Resolution"
	v.add_child(res_label)
	var res := OptionButton.new()
	var res_list := _resolutions_for_aspect(selected_ar, monitor_size)
	var cur_res: Vector2i = _get_setting("resolution")
	var sel_idx := 0
	for i in range(res_list.size()):
		var r: Vector2i = res_list[i]
		var label := "%dx%d" % [r.x, r.y]
		if r == monitor_size:
			label += " (Native)"
		res.add_item(label)
		if r == cur_res:
			sel_idx = i
	res.selected = sel_idx
	res.item_selected.connect(func(i):
		_set_setting("resolution", res_list[i])
	)
	v.add_child(res)

	var rs_label := Label.new()
	rs_label.text = "Render Scale"
	v.add_child(rs_label)
	var rs := HSlider.new()
	rs.min_value = 0.5
	rs.max_value = 1.0
	rs.step = 0.01
	rs.value = _get_setting("render_scale")
	rs.value_changed.connect(func(val): _set_setting("render_scale", val))
	v.add_child(rs)

	var vs := CheckBox.new()
	vs.text = "VSync"
	vs.button_pressed = _get_setting("vsync")
	vs.toggled.connect(func(on): _set_setting("vsync", on))
	v.add_child(vs)

	var fps_label := Label.new()
	fps_label.text = "FPS limit (0 = unlimited)"
	v.add_child(fps_label)
	var fps := HSlider.new()
	fps.min_value = 0
	fps.max_value = 240
	fps.step = 10
	fps.value = _get_setting("fps_limit")
	fps.value_changed.connect(func(val): _set_setting("fps_limit", int(val)))
	v.add_child(fps)

	var sq_label := Label.new()
	sq_label.text = "Shadow quality"
	v.add_child(sq_label)
	var sq := OptionButton.new()
	for t in ["Off", "Low", "Medium", "High"]:
		sq.add_item(t)
	sq.selected = _get_setting("shadow_quality")
	sq.item_selected.connect(func(i): _set_setting("shadow_quality", i))
	v.add_child(sq)
	return v
func _build_audio_tab() -> Control:
	var v := VBoxContainer.new()
	v.name = "Audio"

	var master_label := Label.new()
	master_label.text = "Master volume"
	v.add_child(master_label)
	var master := HSlider.new()
	master.min_value = 0
	master.max_value = 1
	master.step = 0.01
	master.value = _get_setting("master_vol")
	master.value_changed.connect(func(val): _set_setting("master_vol", val))
	v.add_child(master)

	var music_label := Label.new()
	music_label.text = "Music volume"
	v.add_child(music_label)
	var music := HSlider.new()
	music.min_value = 0
	music.max_value = 1
	music.step = 0.01
	music.value = _get_setting("music_vol")
	music.value_changed.connect(func(val): _set_setting("music_vol", val))
	v.add_child(music)

	var sfx_label := Label.new()
	sfx_label.text = "Effects volume"
	v.add_child(sfx_label)
	var sfx := HSlider.new()
	sfx.min_value = 0
	sfx.max_value = 1
	sfx.step = 0.01
	sfx.value = _get_setting("sfx_vol")
	sfx.value_changed.connect(func(val): _set_setting("sfx_vol", val))
	v.add_child(sfx)
	return v

func _build_crosshair_tab() -> Control:
	var root := HBoxContainer.new()
	root.name = "Crosshair"
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL

	# Left column (scrollable)
	var left_scroll := ScrollContainer.new()
	left_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_scroll.custom_minimum_size = Vector2(0, 0)
	root.add_child(left_scroll)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.custom_minimum_size = Vector2(360, 0)
	left_scroll.add_child(left)

	# Right column (fixed preview)
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(260, 0)
	right.size_flags_horizontal = Control.SIZE_SHRINK_END
	root.add_child(right)

	# Profile row
	var prof_row := HBoxContainer.new()
	left.add_child(prof_row)
	var prof_label := Label.new()
	prof_label.text = "Profile"
	prof_row.add_child(prof_label)
	var prof_select := OptionButton.new()
	prof_select.custom_minimum_size = Vector2(160, 0)
	prof_row.add_child(prof_select)
	var create_btn := Button.new()
	create_btn.text = "Create"
	prof_row.add_child(create_btn)
	var dup_btn := Button.new()
	dup_btn.text = "Duplicate"
	prof_row.add_child(dup_btn)
	var rename_btn := Button.new()
	rename_btn.text = "Rename"
	prof_row.add_child(rename_btn)
	var del_btn := Button.new()
	del_btn.text = "Delete"
	prof_row.add_child(del_btn)

	var name_edit := LineEdit.new()
	name_edit.placeholder_text = "Profile name"
	left.add_child(name_edit)

	# Background switcher below preview (right column)
	var bg_row := HBoxContainer.new()
	right.add_child(bg_row)
	var bg_label := Label.new()
	bg_label.text = "Background"
	bg_row.add_child(bg_label)
	var bg_select := OptionButton.new()
	for t in ["Dark", "Bright", "Map"]:
		bg_select.add_item(t)
	bg_row.add_child(bg_select)

	var preview := Control.new()
	preview.custom_minimum_size = Vector2(240, 240)
	right.add_child(preview)
	var preview_bg := ColorRect.new()
	preview_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	preview_bg.color = Color(0.1, 0.1, 0.1)
	preview.add_child(preview_bg)
	var preview_ch := Crosshair.new()
	preview_ch.set_anchors_preset(Control.PRESET_FULL_RECT)
	preview.add_child(preview_ch)
	_crosshair_preview = preview_ch

	# Export/Import below preview
	var code_row := HBoxContainer.new()
	right.add_child(code_row)
	var code_edit := LineEdit.new()
	code_edit.placeholder_text = "Export/Import code"
	code_edit.custom_minimum_size = Vector2(180, 0)
	code_row.add_child(code_edit)
	var export_btn := Button.new()
	export_btn.text = "Export"
	code_row.add_child(export_btn)
	var import_btn := Button.new()
	import_btn.text = "Import"
	code_row.add_child(import_btn)

	export_btn.pressed.connect(func():
		var json := JSON.stringify(_crosshair_editing)
		code_edit.text = Marshalls.utf8_to_base64(json)
	)
	import_btn.pressed.connect(func():
		var decoded := Marshalls.base64_to_utf8(code_edit.text)
		var parsed = JSON.parse_string(decoded)
		if parsed is Dictionary:
			_crosshair_editing = parsed
			_crosshair_editing["builtin"] = false
			_set_state("settings")
	)

	# Customization on left
	var color_row := HBoxContainer.new()
	left.add_child(color_row)
	var color_label := Label.new()
	color_label.text = "Color"
	color_row.add_child(color_label)
	var color_picker := ColorPickerButton.new()
	color_picker.color = _crosshair_editing.get("color", Color.WHITE)
	color_row.add_child(color_picker)
	color_picker.color_changed.connect(func(c): _crosshair_editing["color"] = c; _crosshair_preview.set_profile(_crosshair_editing))

	# Outline
	var ol_cb := CheckBox.new()
	ol_cb.text = "Outline"
	ol_cb.button_pressed = _crosshair_editing.get("outline", false)
	ol_cb.toggled.connect(func(on): _crosshair_editing["outline"] = on; _crosshair_preview.set_profile(_crosshair_editing))
	left.add_child(ol_cb)
	_add_ch_slider(left, "Outline Thickness", "outline_thickness", 0, 5, 1)
	_add_ch_slider(left, "Outline Opacity", "outline_opacity", 0, 1, 0.01)

	# Center dot
	var dot_cb := CheckBox.new()
	dot_cb.text = "Center Dot"
	dot_cb.button_pressed = _crosshair_editing.get("dot", false)
	dot_cb.toggled.connect(func(on): _crosshair_editing["dot"] = on; _crosshair_preview.set_profile(_crosshair_editing))
	left.add_child(dot_cb)
	_add_ch_slider(left, "Dot Size", "dot_size", 0, 10, 1)
	_add_ch_slider(left, "Dot Opacity", "dot_opacity", 0, 1, 0.01)

	# Inner lines
	var inner_cb := CheckBox.new()
	inner_cb.text = "Inner Lines"
	inner_cb.button_pressed = _crosshair_editing.get("inner", false)
	inner_cb.toggled.connect(func(on): _crosshair_editing["inner"] = on; _crosshair_preview.set_profile(_crosshair_editing))
	left.add_child(inner_cb)
	_add_ch_slider(left, "Inner Length", "inner_length", 0, 20, 1)
	_add_ch_slider(left, "Inner Thickness", "inner_thickness", 0, 5, 1)
	_add_ch_slider(left, "Inner Gap", "inner_gap", 0, 20, 1)
	_add_ch_slider(left, "Inner Opacity", "inner_opacity", 0, 1, 0.01)

	# Outer lines
	var outer_cb := CheckBox.new()
	outer_cb.text = "Outer Lines"
	outer_cb.button_pressed = _crosshair_editing.get("outer", false)
	outer_cb.toggled.connect(func(on): _crosshair_editing["outer"] = on; _crosshair_preview.set_profile(_crosshair_editing))
	left.add_child(outer_cb)
	_add_ch_slider(left, "Outer Length", "outer_length", 0, 20, 1)
	_add_ch_slider(left, "Outer Thickness", "outer_thickness", 0, 5, 1)
	_add_ch_slider(left, "Outer Gap", "outer_gap", 0, 20, 1)
	_add_ch_slider(left, "Outer Opacity", "outer_opacity", 0, 1, 0.01)

	# Circle
	var circ_cb := CheckBox.new()
	circ_cb.text = "Circle"
	circ_cb.button_pressed = _crosshair_editing.get("circle", false)
	circ_cb.toggled.connect(func(on): _crosshair_editing["circle"] = on; _crosshair_preview.set_profile(_crosshair_editing))
	left.add_child(circ_cb)
	_add_ch_slider(left, "Circle Radius", "circle_radius", 0, 30, 1)
	_add_ch_slider(left, "Circle Thickness", "circle_thickness", 0, 5, 1)

	# T-style and rotation
	var t_cb := CheckBox.new()
	t_cb.text = "T-Style (hide top)"
	t_cb.button_pressed = _crosshair_editing.get("t_style", false)
	t_cb.toggled.connect(func(on): _crosshair_editing["t_style"] = on; _crosshair_preview.set_profile(_crosshair_editing))
	left.add_child(t_cb)
	_add_ch_slider(left, "Rotation", "rotation", 0, 360, 1)

	var dyn_cb := CheckBox.new()
	dyn_cb.text = "Dynamic Spread"
	dyn_cb.button_pressed = _crosshair_editing.get("dynamic_spread", false)
	dyn_cb.toggled.connect(func(on): _crosshair_editing["dynamic_spread"] = on; _crosshair_preview.set_profile(_crosshair_editing))
	left.add_child(dyn_cb)

	bg_select.item_selected.connect(func(i):
		var bg_color := Color(0.1, 0.1, 0.1)
		if i == 1:
			bg_color = Color(0.9, 0.9, 0.9)
		elif i == 2:
			bg_color = Color(0.2, 0.3, 0.2)
		preview_bg.color = bg_color)

	# Profile switching logic
	prof_select.clear()
	for pname in _crosshair_profiles:
		prof_select.add_item(pname)
	for i in range(prof_select.item_count):
		if prof_select.get_item_text(i) == _crosshair_selected:
			prof_select.selected = i
			break

	prof_select.item_selected.connect(func(i):
		_crosshair_selected = prof_select.get_item_text(i)
		_crosshair_editing = _crosshair_profiles[_crosshair_selected].duplicate(true)
		_set_state("settings")
	)

	create_btn.pressed.connect(func():
		var n := name_edit.text.strip_edges()
		if n == "" or _crosshair_profiles.has(n):
			return
		_crosshair_editing["name"] = n
		_crosshair_editing["builtin"] = false
		_crosshair_profiles[n] = _crosshair_editing.duplicate(true)
		_crosshair_selected = n
		_set_state("settings")
	)
	dup_btn.pressed.connect(func():
		var n := name_edit.text.strip_edges()
		if n == "" or _crosshair_profiles.has(n):
			return
		var copy := _crosshair_editing.duplicate(true)
		copy["name"] = n
		copy["builtin"] = false
		_crosshair_profiles[n] = copy
		_crosshair_selected = n
		_set_state("settings")
	)
	rename_btn.pressed.connect(func():
		var n := name_edit.text.strip_edges()
		if n == "" or _crosshair_profiles.has(n):
			return
		if _crosshair_profiles[_crosshair_selected].get("builtin", false):
			return
		var data: Dictionary = _crosshair_profiles[_crosshair_selected]
		_crosshair_profiles.erase(_crosshair_selected)
		data["name"] = n
		_crosshair_profiles[n] = data
		_crosshair_selected = n
		_set_state("settings")
	)
	del_btn.pressed.connect(func():
		if _crosshair_profiles[_crosshair_selected].get("builtin", false):
			return
		_crosshair_profiles.erase(_crosshair_selected)
		_crosshair_selected = "Classic"
		_crosshair_editing = _crosshair_profiles[_crosshair_selected].duplicate(true)
		_set_state("settings")
	)

	# Save profiles on apply handled in _on_settings_apply
	return root

func _build_controls_tab() -> Control:
	var v := VBoxContainer.new()
	v.name = "Controls"

	var actions := ["move_forward", "move_back", "move_left", "move_right", "sprint", "jump", "slide", "crouch", "fire", "aim", "reload", "pause"]
	for a in actions:
		var row := HBoxContainer.new()
		var lbl := Label.new()
		lbl.text = a
		lbl.custom_minimum_size = Vector2(160, 0)
		row.add_child(lbl)
		var btn := Button.new()
		btn.text = _action_key_name(a)
		btn.custom_minimum_size = Vector2(180, 30)
		btn.pressed.connect(func(): _start_rebind(a, btn))
		row.add_child(btn)
		_keybind_buttons[a] = btn
		v.add_child(row)
	return v

func _start_rebind(action: String, btn: Button) -> void:
	btn.text = "Press a key..."
	var cb := func(event: InputEvent):
		if event is InputEventKey or event is InputEventMouseButton:
			InputMap.action_erase_events(action)
			InputMap.action_add_event(action, event)
			_save_keybind(action, event)
			btn.text = _action_key_name(action)
			_dirty = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var waiter := _WaitInput.new()
	add_child(waiter)
	waiter.setup(cb)

class _WaitInput extends Node:
	var _cb: Callable
	func setup(cb: Callable) -> void:
		_cb = cb
		set_process_input(true)
	func _input(event: InputEvent) -> void:
		if event is InputEventKey or event is InputEventMouseButton:
			if event.pressed:
				_cb.call(event)
				queue_free()

func _action_key_name(action: String) -> String:
	var events := InputMap.action_get_events(action)
	if events.size() == 0:
		return "Unbound"
	var e = events[0]
	if e is InputEventKey:
		return OS.get_keycode_string(e.keycode)
	elif e is InputEventMouseButton:
		return "Mouse %d" % e.button_index
	return "Unknown"

func _save_keybind(action: String, event: InputEvent) -> void:
	if event is InputEventKey:
		_pending.set_value("keys", action, event.keycode)
	elif event is InputEventMouseButton:
		_pending.set_value("keys", action, -event.button_index)

func _get_setting(key: String) -> Variant:
	if _pending.has_section_key("settings", key):
		return _pending.get_value("settings", key)
	if _settings.has_section_key("settings", key):
		return _settings.get_value("settings", key)
	return _defaults[key]

func _set_setting(key: String, val: Variant) -> void:
	_pending.set_value("settings", key, val)
	_dirty = true

func _load_settings() -> void:
	var err := _settings.load(SETTINGS_PATH)
	if err != OK:
		_settings = ConfigFile.new()
	for k in _defaults:
		if not _settings.has_section_key("settings", k):
			_settings.set_value("settings", k, _defaults[k])
	var res_val = _settings.get_value("settings", "resolution", Vector2i(0,0))
	if not (res_val is Vector2i) or res_val == Vector2i(0,0):
		_settings.set_value("settings", "resolution", DisplayServer.screen_get_size(0))

	var default_keys := {"move_forward":87, "move_back":83, "move_left":65, "move_right":68, "sprint":4194325, "jump":32, "slide":67, "crouch":4194326, "fire":-1, "aim":-2, "reload":82, "pause":4194305}
	for a in default_keys:
		if not InputMap.has_action(a):
			InputMap.add_action(a)
	if _settings.has_section("keys"):
		for key in _settings.get_section_keys("keys"):
			var val = _settings.get_value("keys", key)
			if not (val is int):
				continue
			if not InputMap.has_action(key):
				continue
			InputMap.action_erase_events(key)
			if val > 0:
				var ev := InputEventKey.new()
				ev.keycode = val
				InputMap.action_add_event(key, ev)
			elif val < 0:
				var ev := InputEventMouseButton.new()
				ev.button_index = -val
				InputMap.action_add_event(key, ev)
	for a in default_keys:
		if InputMap.action_get_events(a).size() == 0:
			InputMap.action_erase_events(a)
			var v: int = default_keys[a]
			if v > 0:
				var ev := InputEventKey.new()
				ev.keycode = v
				InputMap.action_add_event(a, ev)
			elif v == -1:
				var ev := InputEventMouseButton.new()
				ev.button_index = 1
				InputMap.action_add_event(a, ev)
			elif v == -2:
				var ev := InputEventMouseButton.new()
				ev.button_index = 2
				InputMap.action_add_event(a, ev)

func _load_crosshair_profiles() -> void:
	_crosshair_profiles = Crosshair._builtin_profiles()
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS_PATH)
	if cfg.has_section("crosshair_profiles"):
		for key in cfg.get_section_keys("crosshair_profiles"):
			var parsed = JSON.parse_string(cfg.get_value("crosshair_profiles", key))
			if parsed is Dictionary:
				parsed["builtin"] = false
				_crosshair_profiles[key] = parsed
	if cfg.has_section_key("crosshair", "selected"):
		_crosshair_selected = cfg.get_value("crosshair", "selected")
	if not _crosshair_profiles.has(_crosshair_selected):
		_crosshair_selected = "Classic"
	_crosshair_editing = _crosshair_profiles[_crosshair_selected].duplicate(true)

func _toggle_fullscreen() -> void:
	var current := int(_get_setting("display_mode"))
	var new_mode := 2 if current != 2 else 0
	_set_setting("display_mode", new_mode)
	_apply_display_mode()
	_apply_resolution()
	_settings.set_value("settings", "display_mode", new_mode)
	_pending.set_value("settings", "display_mode", new_mode)
	_settings.save(SETTINGS_PATH)
	if _current_state == "settings":
		_set_state("settings")

func _show_keep_dialog(prev: ConfigFile) -> void:
	var dlg := ConfirmationDialog.new()
	dlg.title = "Keep these settings?"
	dlg.dialog_text = "Keep these settings? (10)"
	dlg.ok_button_text = "Keep"
	dlg.cancel_button_text = "Revert"
	add_child(dlg)
	dlg.popup_centered()
	var remaining := 10
	var timer := Timer.new()
	timer.wait_time = 1.0
	timer.autostart = true
	dlg.add_child(timer)
	timer.timeout.connect(func():
		remaining -= 1
		dlg.dialog_text = "Keep these settings? (%d)" % remaining
		if remaining <= 0:
			timer.stop()
			dlg.hide()
			_revert_settings(prev)
			dlg.queue_free()
	)
	dlg.confirmed.connect(func():
		timer.stop()
		dlg.queue_free()
	)
	dlg.canceled.connect(func():
		timer.stop()
		dlg.queue_free()
		_revert_settings(prev)
	)

func _revert_settings(prev: ConfigFile) -> void:
	_settings = _copy_config(prev)
	_pending = _copy_config(prev)
	_settings.save(SETTINGS_PATH)
	_apply_all_settings()
	_set_state("settings")

func _aspect_ratio_value(idx: int, monitor_size: Vector2i) -> float:
	match idx:
		0:
			return float(monitor_size.x) / float(monitor_size.y)
		1:
			return 16.0 / 9.0
		2:
			return 16.0 / 10.0
		3:
			return 4.0 / 3.0
		4:
			return 5.0 / 4.0
		5:
			return 21.0 / 9.0
		6:
			return 32.0 / 9.0
		_:
			return float(monitor_size.x) / float(monitor_size.y)

func _resolutions_for_aspect(idx: int, monitor_size: Vector2i) -> Array[Vector2i]:
	var lists := {
		1: [Vector2i(1280,720), Vector2i(1366,768), Vector2i(1600,900), Vector2i(1920,1080), Vector2i(2560,1440), Vector2i(3840,2160)],
		2: [Vector2i(1280,800), Vector2i(1440,900), Vector2i(1680,1050), Vector2i(1920,1200), Vector2i(2560,1600)],
		3: [Vector2i(800,600), Vector2i(1024,768), Vector2i(1152,864), Vector2i(1280,960), Vector2i(1440,1080), Vector2i(1600,1200)],
		4: [Vector2i(1280,1024)],
		5: [Vector2i(2560,1080), Vector2i(3440,1440)],
		6: [Vector2i(3840,1080), Vector2i(5120,1440)],
	}
	var result: Array[Vector2i] = []
	if idx == 0:
		result.append(monitor_size)
		return result
	if lists.has(idx):
		for r in lists[idx]:
			if r.x <= monitor_size.x and r.y <= monitor_size.y:
				result.append(r)
	if result.is_empty():
		result.append(monitor_size)
	return result

func _add_ch_slider(parent: Control, text: String, key: String, minv: float, maxv: float, stepv: float) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var lbl := Label.new()
	lbl.text = text
	lbl.custom_minimum_size = Vector2(140, 0)
	row.add_child(lbl)
	var sl := HSlider.new()
	sl.min_value = minv
	sl.max_value = maxv
	sl.step = stepv
	sl.value = float(_crosshair_editing.get(key, 0))
	sl.custom_minimum_size = Vector2(180, 0)
	row.add_child(sl)
	var val := Label.new()
	val.text = str(_crosshair_editing.get(key, 0))
	row.add_child(val)
	sl.value_changed.connect(func(x):
		_crosshair_editing[key] = x
		val.text = str(x)
		if _crosshair_preview:
			_crosshair_preview.set_profile(_crosshair_editing))

func _copy_config(src: ConfigFile) -> ConfigFile:
	var dst := ConfigFile.new()
	for section in src.get_sections():
		for key in src.get_section_keys(section):
			dst.set_value(section, key, src.get_value(section, key))
	return dst

func _apply_all_settings() -> void:
	_apply_mouse_sensitivity()
	_apply_mouse_smoothing()
	_apply_crosshair()
	_apply_show_speed()
	_apply_display_mode()
	_apply_resolution()
	_apply_fov()
	_apply_vsync()
	_apply_fps_limit()
	_apply_shadow_quality()
	_apply_audio()

func _apply_mouse_sensitivity() -> void:
	for p in get_tree().get_nodes_in_group("player"):
		if "mouse_sensitivity" in p:
			p.mouse_sensitivity = _get_setting("mouse_sensitivity")

func _apply_mouse_smoothing() -> void:
	for p in get_tree().get_nodes_in_group("player"):
		if "mouse_smoothing" in p:
			p.mouse_smoothing = _get_setting("mouse_smoothing")
			p.smoothing_strength = _get_setting("smoothing_strength")

func _apply_crosshair() -> void:
	var hud := get_tree().get_first_node_in_group("hud")
	if hud:
		var ch = hud.get_node_or_null("Crosshair")
		if ch and ch.has_method("set_profile"):
			ch.set_profile(_crosshair_editing)

func _apply_fov() -> void:
	var h := float(_get_setting("fov"))
	Engine.set_meta("fov", h)
	for p in get_tree().get_nodes_in_group("player"):
		if p.has_method("apply_fov_horizontal"):
			p.apply_fov_horizontal(h)

func _apply_show_speed() -> void:
	var hud = get_tree().get_first_node_in_group("hud")
	if hud:
		var speed_label = hud.get_node_or_null("SpeedLabel")
		if speed_label:
			speed_label.visible = _get_setting("show_speed")

func _apply_display_mode() -> void:
	var mode := int(_get_setting("display_mode"))
	var monitor := int(_get_setting("monitor"))
	DisplayServer.window_set_current_screen(monitor)
	match mode:
		0:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		1:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		2:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)

func _apply_resolution() -> void:
	var mode := int(_get_setting("display_mode"))
	var r: Vector2i = _get_setting("resolution")
	var monitor := int(_get_setting("monitor"))
	var monitor_size := DisplayServer.screen_get_size(monitor)
	var scaling_mode := int(_get_setting("scaling_mode"))
	var window := get_window()
	if scaling_mode == 1:
		window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_KEEP
	else:
		window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	if mode == 2:
		DisplayServer.window_set_size(r)
		var pos := (monitor_size - r) / 2
		DisplayServer.window_set_position(pos)
	else:
		var vp := get_viewport()
		if vp:
			vp.size = r
	var rs := float(_get_setting("render_scale"))
	var vp2 := get_viewport()
	if vp2:
		vp2.scaling_3d_scale = rs

func _apply_vsync() -> void:
	if _get_setting("vsync"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	else:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)

func _apply_fps_limit() -> void:
	Engine.max_fps = int(_get_setting("fps_limit"))

func _apply_shadow_quality() -> void:
	var q: int = int(_get_setting("shadow_quality"))
	var root := get_tree().current_scene
	if root:
		for child in root.get_children():
			if child is DirectionalLight3D:
				child.shadow_enabled = q > 0
				child.shadow_blur = 0.5 + float(q) * 0.5

func _apply_audio() -> void:
	var master_idx := AudioServer.get_bus_index("Master")
	AudioServer.set_bus_volume_db(master_idx, linear_to_db(_get_setting("master_vol")))
	for bus_name in ["Music", "SFX"]:
		var idx := AudioServer.get_bus_index(bus_name)
		if idx == -1:
			AudioServer.add_bus()
			idx = AudioServer.get_bus_count() - 1
			AudioServer.set_bus_name(idx, bus_name)
	if AudioServer.get_bus_index("Music") != -1:
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Music"), linear_to_db(_get_setting("music_vol")))
	if AudioServer.get_bus_index("SFX") != -1:
		AudioServer.set_bus_volume_db(AudioServer.get_bus_index("SFX"), linear_to_db(_get_setting("sfx_vol")))

func _process(delta: float) -> void:
	if _menu_camera and _menu_camera.current:
		_menu_camera.position = Vector3(sin(Time.get_ticks_msec() * 0.0002) * 8, 12, cos(Time.get_ticks_msec() * 0.0002) * 8)
		_menu_camera.look_at(Vector3(0, 0, 0), Vector3.UP)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.alt_pressed and event.keycode == KEY_ENTER:
		_toggle_fullscreen()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("pause"):
		match _current_state:
			"in_game":
				_set_state("paused")
			"paused":
				_set_state("in_game")
			"play", "settings":
				_on_back_from_sub() if _current_state == "play" else _on_settings_back()
			_:
				pass
	# connection signals handled in _ready

func _on_connected() -> void:
	_set_state("in_game")

func _on_failed() -> void:
	var status: Label = _screens["play"].find_child("StatusLabel", true, false)
	status.text = "Connection failed"
	_set_state("main")

func _on_disconnected() -> void:
	_set_state("main")
	var status: Label = _screens["play"].find_child("StatusLabel", true, false)
	status.text = "Disconnected"