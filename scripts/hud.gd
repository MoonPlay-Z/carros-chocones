class_name ChoconesHUD
extends CanvasLayer

## Full UI, radar minimap, dynamic reticle, floating combat text, mobile touch controls,
## and garage/build selection menu for CHOCONES.

signal start_pressed
signal resume_pressed
signal restart_pressed
signal menu_pressed
signal model_selected(idx: int)
signal character_selected(idx: int)
signal base_selected(idx: int)
signal build_selected(idx: int)
signal difficulty_selected(diff_key: String)
signal weapon_selected(idx: int)
signal ability_pressed(slot: int)
signal shield_pressed
signal wall_pressed
signal heal_pressed
signal arcane_pressed
signal reload_pressed
signal camera_pressed
signal weather_pressed
signal mute_pressed
signal pause_pressed
signal host_requested(port: int)
signal join_requested(address: String, port: int)
signal disconnect_requested

var debug_visible: bool = false

# Touch driving state read by GameManager on touchscreens
var touch_throttle: float = 0.0
var touch_brake: float = 0.0
var touch_steer: float = 0.0
var touch_boost: bool = false

var _root: Control
var _menu_panel: Control
var _pause_panel: PanelContainer
var _over_panel: PanelContainer
var _play_layer: Control

# Menu controls
var _menu_car_lbl: Label
var _menu_pilot_lbl: Label
var _menu_base_lbl: Label
var _menu_build_lbl: Label
var _menu_build_desc: Label
var _menu_diff_btn: Button
var _menu_best_lbl: Label
var _menu_profile_lbl: Label
var _network_status_lbl: Label
var _network_address_input: LineEdit
var _network_port_input: LineEdit
var _network_host_btn: Button
var _network_join_btn: Button
var _network_disconnect_btn: Button

var _sel_model: int = 0
var _sel_char: int = 0
var _sel_base: int = 0
var _sel_build: int = 0
var _sel_diff: String = "normal"
var _bases_list: Array[Dictionary] = []

# Playing HUD widgets
var _top_round_lbl: Label
var _top_timer_lbl: Label
var _top_score_lbl: Label
var _top_enemies_lbl: Label
var _top_combo_lbl: Label
var _weather_btn: Button
var _cam_btn: Button
var _mute_btn: Button

var _hp_bar: ProgressBar
var _hp_lbl: Label
var _shield_bar: ProgressBar
var _energy_bar: ProgressBar
var _boost_bar: ProgressBar
var _xp_bar: ProgressBar
var _skill_lbl: Label
var _speed_lbl: Label
var _weapon_lbl: Label
var _map_status_lbl: Label

var _slot_btns: Array[Button] = []
var _slot_bars: Array[ProgressBar] = []
var _arcane_btn: Button
var _shield_btn: Button
var _wall_btn: Button
var _heal_btn: Button

var _banner_box: PanelContainer
var _banner_title: Label
var _banner_desc: Label
var _banner_timer: float = 0.0

var _toast_lbl: Label
var _toast_timer: float = 0.0

var _debug_lbl: Label
var _float_layer: Control
var _float_items: Array[Dictionary] = []

var _radar: RadarWidget
var _reticle: ReticleWidget
var _touch_root: Control
var _touch_enabled: bool = false

# Game Over widgets
var _over_reason_lbl: Label
var _over_stats_lbl: Label
var _over_record_lbl: Label


class RadarWidget extends Control:
	var player_pos: Vector3 = Vector3.ZERO
	var player_yaw: float = 0.0
	var enemy_positions: Array[Vector3] = []
	var wall_positions: Array[Vector3] = []
	var base_positions: Array[Dictionary] = []

	func _draw() -> void:
		var r: float = minf(size.x, size.y) * 0.5
		var center := Vector2(size.x * 0.5, size.y * 0.5)
		draw_circle(center, r, Color(0.05, 0.08, 0.13, 0.78))
		draw_arc(center, r - 1.5, 0.0, TAU, 40, Color(0.25, 0.65, 0.95, 0.65), 2.0)
		draw_arc(center, r * 0.5, 0.0, TAU, 32, Color(0.25, 0.45, 0.65, 0.25), 1.0)

		var map_scale: float = (r - 6.0) / 170.0
		var rot_y: float = -player_yaw

		for b in base_positions:
			var bp: Vector2 = b["pos"]
			var rel := Vector2(bp.x - player_pos.x, bp.y - player_pos.z).rotated(rot_y) * map_scale
			if rel.length() <= r - 5.0:
				draw_circle(center + rel, 3.0, b.get("color", Color.GRAY) * Color(1, 1, 1, 0.55))

		for wpos in wall_positions:
			var rel := Vector2(wpos.x - player_pos.x, wpos.z - player_pos.z).rotated(rot_y) * map_scale
			if rel.length() <= r - 4.0:
				draw_rect(Rect2(center + rel - Vector2(2.5, 2.5), Vector2(5.0, 5.0)), Color("#fbbf24"))

		for epos in enemy_positions:
			var rel := Vector2(epos.x - player_pos.x, epos.z - player_pos.z).rotated(rot_y) * map_scale
			if rel.length() > r - 5.0:
				rel = rel.normalized() * (r - 5.0)
			draw_circle(center + rel, 3.8, Color("#f43f5e"))

		# Player triangle at center pointing up
		var pts := PackedVector2Array([
			center + Vector2(0.0, -7.0),
			center + Vector2(-5.0, 5.5),
			center + Vector2(5.0, 5.5),
		])
		draw_colored_polygon(pts, Color("#38bdf8"))


class ReticleWidget extends Control:
	var fire_kick: float = 0.0
	var reticle_color: Color = Color("#38bdf8")

	func _process(delta: float) -> void:
		if fire_kick > 0.0:
			fire_kick = maxf(0.0, fire_kick - delta * 6.0)
			queue_redraw()
		elif visible:
			queue_redraw()

	func _draw() -> void:
		var mp: Vector2 = get_viewport().get_mouse_position()
		var gap: float = 7.0 + fire_kick * 10.0
		var arm: float = 7.0
		draw_line(mp + Vector2(-gap - arm, 0), mp + Vector2(-gap, 0), reticle_color, 2.0)
		draw_line(mp + Vector2(gap, 0), mp + Vector2(gap + arm, 0), reticle_color, 2.0)
		draw_line(mp + Vector2(0, -gap - arm), mp + Vector2(0, -gap), reticle_color, 2.0)
		draw_line(mp + Vector2(0, gap), mp + Vector2(0, gap + arm), reticle_color, 2.0)
		draw_circle(mp, 2.0, Color.WHITE)


func _ready() -> void:
	layer = 10
	_touch_enabled = OS.has_feature("android") or DisplayServer.is_touchscreen_available()
	_build_ui()
	show_menu()


func _process(delta: float) -> void:
	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0 and _banner_box != null:
			_banner_box.visible = false
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _toast_lbl != null:
			_toast_lbl.visible = false

	for i in range(_float_items.size() - 1, -1, -1):
		var item: Dictionary = _float_items[i]
		item["life"] -= delta
		var lbl: Label = item["label"]
		if item["life"] <= 0.0 or not is_instance_valid(lbl):
			if is_instance_valid(lbl):
				lbl.queue_free()
			_float_items.remove_at(i)
			continue
		item["offset_y"] -= 38.0 * delta
		var cam: Camera3D = item["cam"]
		if cam != null and is_instance_valid(cam):
			var wpos: Vector3 = item["world_pos"]
			if cam.is_position_behind(wpos):
				lbl.visible = false
			else:
				lbl.visible = true
				var sp: Vector2 = cam.unproject_position(wpos)
				lbl.position = sp + Vector2(-45.0, item["offset_y"])
		lbl.modulate.a = clampf(item["life"] / 0.85, 0.0, 1.0)


func _make_panel_style(bg: Color, border: Color, radius: int = 10) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	return sb


func _make_button_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(7)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 7
	sb.content_margin_bottom = 7
	return sb


func _style_menu_button(button: Button, primary: bool = false) -> void:
	if primary:
		button.add_theme_stylebox_override("normal", _make_button_style(Color(0.06, 0.32, 0.58, 0.96), Color("#38bdf8")))
		button.add_theme_stylebox_override("hover", _make_button_style(Color(0.10, 0.46, 0.76, 0.98), Color("#7dd3fc")))
		button.add_theme_color_override("font_color", Color.WHITE)
	else:
		button.add_theme_stylebox_override("normal", _make_button_style(Color(0.08, 0.13, 0.21, 0.94), Color(0.22, 0.52, 0.82, 0.52)))
		button.add_theme_stylebox_override("hover", _make_button_style(Color(0.12, 0.24, 0.38, 0.98), Color("#38bdf8")))
		button.add_theme_color_override("font_color", Color("#dbeafe"))


func _build_ui() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	_build_playing_hud()
	_build_menu_panel()
	_build_pause_panel()
	_build_game_over_panel()


func _build_playing_hud() -> void:
	_play_layer = Control.new()
	_play_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_play_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_play_layer)

	_float_layer = Control.new()
	_float_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_float_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_play_layer.add_child(_float_layer)

	_reticle = ReticleWidget.new()
	_reticle.set_anchors_preset(Control.PRESET_FULL_RECT)
	_reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_play_layer.add_child(_reticle)

	# Top bar
	var top_bar := PanelContainer.new()
	top_bar.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.09, 0.14, 0.78), Color(0.22, 0.52, 0.82, 0.55), 8))
	top_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_bar.offset_left = 12
	top_bar.offset_right = -12
	top_bar.offset_top = 10
	top_bar.offset_bottom = 58
	_play_layer.add_child(top_bar)

	var top_hb := HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 14)
	top_bar.add_child(top_hb)

	_top_round_lbl = _make_label("RONDA 1", 16, Color("#38bdf8"))
	_top_timer_lbl = _make_label("01:30", 18, Color.WHITE)
	_top_score_lbl = _make_label("PTS 0 (REC 0)", 15, Color("#facc15"))
	_top_enemies_lbl = _make_label("RIVALES: 0", 15, Color("#fb7185"))
	_top_combo_lbl = _make_label("", 16, Color("#f97316"))

	for lbl in [_top_round_lbl, _top_timer_lbl, _top_score_lbl, _top_enemies_lbl, _top_combo_lbl]:
		top_hb.add_child(lbl)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_hb.add_child(spacer)

	_weather_btn = Button.new()
	_weather_btn.text = "SOLEADO [T]"
	_weather_btn.pressed.connect(func() -> void: weather_pressed.emit())
	top_hb.add_child(_weather_btn)

	_cam_btn = Button.new()
	_cam_btn.text = "CÁMARA [C]"
	_cam_btn.pressed.connect(func() -> void: camera_pressed.emit())
	top_hb.add_child(_cam_btn)

	_mute_btn = Button.new()
	_mute_btn.text = "SONIDO [M]"
	_mute_btn.pressed.connect(func() -> void: mute_pressed.emit())
	top_hb.add_child(_mute_btn)

	var pause_btn := Button.new()
	pause_btn.text = "PAUSA [ESC]"
	pause_btn.pressed.connect(func() -> void: pause_pressed.emit())
	top_hb.add_child(pause_btn)

	# Radar minimap (top-right under top bar)
	_radar = RadarWidget.new()
	_radar.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_radar.offset_left = -162
	_radar.offset_right = -14
	_radar.offset_top = 68
	_radar.offset_bottom = 216
	_radar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_play_layer.add_child(_radar)

	_map_status_lbl = _make_label("ROTURAS: 0", 12, Color("#94a3b8"))
	_map_status_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_map_status_lbl.offset_left = -250
	_map_status_lbl.offset_right = -14
	_map_status_lbl.offset_top = 220
	_map_status_lbl.offset_bottom = 240
	_map_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_play_layer.add_child(_map_status_lbl)

	# Debug label (top-left under top bar)
	_debug_lbl = _make_label("", 12, Color("#a7f3d0"))
	_debug_lbl.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_debug_lbl.offset_left = 14
	_debug_lbl.offset_top = 68
	_debug_lbl.offset_right = 340
	_debug_lbl.offset_bottom = 180
	_debug_lbl.visible = false
	_play_layer.add_child(_debug_lbl)

	# Bottom-left status bars
	var status_panel := PanelContainer.new()
	status_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.09, 0.14, 0.78), Color(0.22, 0.52, 0.82, 0.55), 8))
	status_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	status_panel.offset_left = 14
	status_panel.offset_right = 290
	status_panel.offset_top = -176
	status_panel.offset_bottom = -12
	_play_layer.add_child(status_panel)

	var svb := VBoxContainer.new()
	svb.add_theme_constant_override("separation", 4)
	status_panel.add_child(svb)

	_hp_lbl = _make_label("SALUD 200/200", 13, Color("#69f0ae"))
	svb.add_child(_hp_lbl)
	_hp_bar = _make_bar(Color("#22c55e"))
	svb.add_child(_hp_bar)

	_shield_bar = _make_bar(Color("#38bdf8"))
	svb.add_child(_shield_bar)

	_energy_bar = _make_bar(Color("#c084fc"))
	svb.add_child(_energy_bar)

	_boost_bar = _make_bar(Color("#facc15"))
	svb.add_child(_boost_bar)

	var bot_row := HBoxContainer.new()
	bot_row.add_theme_constant_override("separation", 8)
	svb.add_child(bot_row)
	_skill_lbl = _make_label("NV 1", 12, Color("#f472b6"))
	_speed_lbl = _make_label("0 km/h", 12, Color("#e2e8f0"))
	bot_row.add_child(_skill_lbl)
	var sp2 := Control.new()
	sp2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot_row.add_child(sp2)
	bot_row.add_child(_speed_lbl)

	_xp_bar = _make_bar(Color("#f472b6"))
	_xp_bar.custom_minimum_size = Vector2(0, 8)
	svb.add_child(_xp_bar)

	# Bottom-center weapon + abilities bar
	var ab_panel := PanelContainer.new()
	ab_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.06, 0.09, 0.14, 0.80), Color(0.28, 0.56, 0.86, 0.55), 8))
	ab_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	ab_panel.offset_left = 180
	ab_panel.offset_right = -180
	ab_panel.offset_top = -126
	ab_panel.offset_bottom = -12
	_play_layer.add_child(ab_panel)

	var ab_vb := VBoxContainer.new()
	ab_vb.add_theme_constant_override("separation", 4)
	ab_panel.add_child(ab_vb)

	var wrow := HBoxContainer.new()
	wrow.add_theme_constant_override("separation", 8)
	ab_vb.add_child(wrow)
	_weapon_lbl = _make_label("ARMA: PLASMA 12/12 [TAB/Z]", 13, Color("#38bdf8"))
	wrow.add_child(_weapon_lbl)
	var switch_btn := Button.new()
	switch_btn.text = "ARMA [TAB/Z]"
	switch_btn.pressed.connect(func() -> void: weapon_selected.emit(-1))
	wrow.add_child(switch_btn)
	var reload_btn := Button.new()
	reload_btn.text = "RECARGAR [R]"
	reload_btn.pressed.connect(func() -> void: reload_pressed.emit())
	wrow.add_child(reload_btn)

	var slot_row := HBoxContainer.new()
	slot_row.add_theme_constant_override("separation", 8)
	ab_vb.add_child(slot_row)

	_slot_btns.clear()
	_slot_bars.clear()
	var key_tags: Array[String] = ["[G]", "[2/E/RMB]", "[3/Q]"]
	for s in 3:
		var sv := VBoxContainer.new()
		sv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var btn := Button.new()
		btn.text = "%s Habilidad" % key_tags[s]
		var slot_idx: int = s
		btn.pressed.connect(func() -> void: ability_pressed.emit(slot_idx))
		sv.add_child(btn)
		var bar := _make_bar(Color("#fbbf24") if s == 2 else Color("#38bdf8"))
		bar.custom_minimum_size = Vector2(0, 6)
		sv.add_child(bar)
		slot_row.add_child(sv)
		_slot_btns.append(btn)
		_slot_bars.append(bar)

	_arcane_btn = Button.new()
	_arcane_btn.text = "[4] Orbe"
	_arcane_btn.pressed.connect(func() -> void: arcane_pressed.emit())
	slot_row.add_child(_arcane_btn)

	_heal_btn = Button.new()
	_heal_btn.text = "[5/F] Curar"
	_heal_btn.pressed.connect(func() -> void: heal_pressed.emit())
	slot_row.add_child(_heal_btn)

	var universal_row := HBoxContainer.new()
	universal_row.add_theme_constant_override("separation", 8)
	ab_vb.add_child(universal_row)

	_shield_btn = Button.new()
	_shield_btn.text = "[H] Campo de fuerza"
	_shield_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_shield_btn.pressed.connect(func() -> void: shield_pressed.emit())
	universal_row.add_child(_shield_btn)

	_wall_btn = Button.new()
	_wall_btn.text = "[B] Muro"
	_wall_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wall_btn.pressed.connect(func() -> void: wall_pressed.emit())
	universal_row.add_child(_wall_btn)

	# Center banner & toast
	_banner_box = PanelContainer.new()
	_banner_box.add_theme_stylebox_override("panel", _make_panel_style(Color(0.05, 0.09, 0.16, 0.88), Color("#38bdf8"), 12))
	_banner_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner_box.offset_left = -240
	_banner_box.offset_right = 240
	_banner_box.offset_top = 80
	_banner_box.offset_bottom = 160
	_banner_box.visible = false
	_banner_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_play_layer.add_child(_banner_box)

	var bvb := VBoxContainer.new()
	bvb.alignment = BoxContainer.ALIGNMENT_CENTER
	_banner_box.add_child(bvb)
	_banner_title = _make_label("", 22, Color("#38bdf8"))
	_banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_desc = _make_label("", 14, Color.WHITE)
	_banner_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bvb.add_child(_banner_title)
	bvb.add_child(_banner_desc)

	_toast_lbl = _make_label("", 16, Color("#facc15"))
	_toast_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast_lbl.offset_left = -260
	_toast_lbl.offset_right = 260
	_toast_lbl.offset_top = 170
	_toast_lbl.offset_bottom = 202
	_toast_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_lbl.visible = false
	_play_layer.add_child(_toast_lbl)

	# Touch controls (Android / Touchscreens)
	_build_touch_controls()


func _build_touch_controls() -> void:
	_touch_root = Control.new()
	_touch_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_touch_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_touch_root.visible = _touch_enabled
	_play_layer.add_child(_touch_root)

	var left_btn := _make_hold_button("◀", Vector2(18, -260), Vector2(72, 72))
	left_btn.button_down.connect(func() -> void: touch_steer = -1.0)
	left_btn.button_up.connect(func() -> void: touch_steer = 0.0)
	_touch_root.add_child(left_btn)

	var right_btn := _make_hold_button("▶", Vector2(102, -260), Vector2(72, 72))
	right_btn.button_down.connect(func() -> void: touch_steer = 1.0)
	right_btn.button_up.connect(func() -> void: touch_steer = 0.0)
	_touch_root.add_child(right_btn)

	var gas_btn := _make_hold_button("GAS", Vector2(-94, -190), Vector2(78, 78))
	gas_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	gas_btn.offset_left = -96
	gas_btn.offset_right = -18
	gas_btn.offset_top = -186
	gas_btn.offset_bottom = -108
	gas_btn.button_down.connect(func() -> void: touch_throttle = 1.0)
	gas_btn.button_up.connect(func() -> void: touch_throttle = 0.0)
	_touch_root.add_child(gas_btn)

	var brk_btn := _make_hold_button("FRENO", Vector2(-184, -100), Vector2(78, 72))
	brk_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	brk_btn.offset_left = -186
	brk_btn.offset_right = -108
	brk_btn.offset_top = -96
	brk_btn.offset_bottom = -24
	brk_btn.button_down.connect(func() -> void: touch_brake = 1.0; touch_throttle = -0.6)
	brk_btn.button_up.connect(func() -> void: touch_brake = 0.0; touch_throttle = 0.0)
	_touch_root.add_child(brk_btn)

	var bst_btn := _make_hold_button("NITRO", Vector2(-94, -100), Vector2(78, 72))
	bst_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	bst_btn.offset_left = -96
	bst_btn.offset_right = -18
	bst_btn.offset_top = -96
	bst_btn.offset_bottom = -24
	bst_btn.button_down.connect(func() -> void: touch_boost = true)
	bst_btn.button_up.connect(func() -> void: touch_boost = false)
	_touch_root.add_child(bst_btn)


func _make_hold_button(txt: String, offset_pos: Vector2, btn_size: Vector2) -> Button:
	var b := Button.new()
	b.text = txt
	b.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	b.offset_left = offset_pos.x
	b.offset_top = offset_pos.y
	b.offset_right = offset_pos.x + btn_size.x
	b.offset_bottom = offset_pos.y + btn_size.y
	return b


func _build_menu_panel() -> void:
	_menu_panel = Control.new()
	_menu_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_menu_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_menu_panel)

	# Top-left stylized header matching pantalla menu.jpeg & logo.jpeg
	var header_box := HBoxContainer.new()
	header_box.add_theme_constant_override("separation", 12)
	header_box.position = Vector2(28, 20)
	_menu_panel.add_child(header_box)

	if ResourceLoader.exists("res://assets/publicidad/logo.jpeg"):
		var logo_tex := load("res://assets/publicidad/logo.jpeg") as Texture2D
		if logo_tex != null:
			var logo_rect := TextureRect.new()
			logo_rect.texture = logo_tex
			logo_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			logo_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			logo_rect.custom_minimum_size = Vector2(88, 88)
			header_box.add_child(logo_rect)

	var title_vb := VBoxContainer.new()
	title_vb.add_theme_constant_override("separation", 2)
	header_box.add_child(title_vb)

	var t1 := _make_label("CHOQUE ARCANO", 34, Color("#38bdf8"))
	t1.add_theme_color_override("font_outline_color", Color("#06101f"))
	t1.add_theme_constant_override("outline_size", 6)
	title_vb.add_child(t1)

	var badge_panel := PanelContainer.new()
	badge_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.08, 0.12, 0.20, 0.88), Color("#fbbf24"), 6))
	var t2 := _make_label("MUNDO ABIERTO · TURBO ELEMENTAL", 13, Color("#fbbf24"))
	t2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge_panel.add_child(t2)
	title_vb.add_child(badge_panel)

	# Top-right status badges (EN LÍNEA / CLIMA / SONIDO)
	var top_pills := HBoxContainer.new()
	top_pills.add_theme_constant_override("separation", 8)
	top_pills.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_pills.offset_left = -350
	top_pills.offset_right = -24
	top_pills.offset_top = 22
	top_pills.offset_bottom = 60
	_menu_panel.add_child(top_pills)

	var online_pill := PanelContainer.new()
	online_pill.add_theme_stylebox_override("panel", _make_panel_style(Color(0.05, 0.10, 0.16, 0.84), Color("#22c55e"), 8))
	online_pill.add_child(_make_label("● ARENA ACTIVA", 12, Color("#4ade80")))
	top_pills.add_child(online_pill)

	var menu_weather_btn := Button.new()
	menu_weather_btn.text = "CLIMA [T]"
	menu_weather_btn.pressed.connect(func() -> void: weather_pressed.emit())
	top_pills.add_child(menu_weather_btn)

	var menu_mute_btn := Button.new()
	menu_mute_btn.text = "SONIDO [M]"
	menu_mute_btn.pressed.connect(func() -> void: mute_pressed.emit())
	top_pills.add_child(menu_mute_btn)

	# Left sidebar navigation panel (pantalla menu.jpeg)
	var nav_panel := PanelContainer.new()
	nav_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.035, 0.075, 0.13, 0.92), Color("#38bdf8"), 12))
	nav_panel.position = Vector2(24, 116)
	nav_panel.custom_minimum_size = Vector2(304, 0)
	_menu_panel.add_child(nav_panel)

	var nav_vb := VBoxContainer.new()
	nav_vb.add_theme_constant_override("separation", 8)
	nav_panel.add_child(nav_vb)

	var play_btn := Button.new()
	play_btn.text = "▶  MUNDO ABIERTO (JUGAR)"
	play_btn.custom_minimum_size = Vector2(0, 46)
	_style_menu_button(play_btn, true)
	play_btn.pressed.connect(func() -> void: start_pressed.emit())
	nav_vb.add_child(play_btn)

	var garage_btn := Button.new()
	garage_btn.text = "GARAJE / SIGUIENTE VEHÍCULO"
	garage_btn.custom_minimum_size = Vector2(0, 36)
	_style_menu_button(garage_btn)
	garage_btn.pressed.connect(func() -> void:
		_sel_model = (_sel_model + 1) % ChoconesConfig.CAR_MODELS.size()
		model_selected.emit(_sel_model)
	)
	nav_vb.add_child(garage_btn)

	var skills_btn := Button.new()
	skills_btn.text = "HABILIDADES / CAMBIAR BUILD"
	skills_btn.custom_minimum_size = Vector2(0, 36)
	_style_menu_button(skills_btn)
	skills_btn.pressed.connect(func() -> void:
		_sel_build = (_sel_build + 1) % ChoconesConfig.BUILDS.size()
		build_selected.emit(_sel_build)
	)
	nav_vb.add_child(skills_btn)

	_menu_diff_btn = Button.new()
	_menu_diff_btn.text = "DIFICULTAD: Normal"
	_menu_diff_btn.custom_minimum_size = Vector2(0, 36)
	_style_menu_button(_menu_diff_btn)
	_menu_diff_btn.pressed.connect(func() -> void:
		_sel_diff = "hard" if _sel_diff == "normal" else "normal"
		difficulty_selected.emit(_sel_diff)
	)
	nav_vb.add_child(_menu_diff_btn)

	var network_title := _make_label("MULTIJUGADOR · UDP", 12, Color("#38bdf8"))
	nav_vb.add_child(network_title)

	_network_address_input = LineEdit.new()
	_network_address_input.placeholder_text = "IP del anfitrión"
	_network_address_input.text = "127.0.0.1"
	_network_address_input.custom_minimum_size = Vector2(0, 30)
	nav_vb.add_child(_network_address_input)

	var network_row := HBoxContainer.new()
	network_row.add_theme_constant_override("separation", 6)
	nav_vb.add_child(network_row)

	_network_port_input = LineEdit.new()
	_network_port_input.text = "8910"
	_network_port_input.placeholder_text = "Puerto"
	_network_port_input.custom_minimum_size = Vector2(72, 30)
	_network_port_input.max_length = 5
	_network_port_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	network_row.add_child(_network_port_input)

	_network_host_btn = Button.new()
	_network_host_btn.text = "HOST"
	_network_host_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_network_host_btn.custom_minimum_size = Vector2(0, 30)
	_network_host_btn.pressed.connect(func() -> void:
		var port_value: int = _network_port_input.text.to_int()
		if port_value < 1 or port_value > 65535:
			set_network_status("Puerto inválido (1–65535).", false)
			return
		host_requested.emit(port_value)
	)
	network_row.add_child(_network_host_btn)

	_network_join_btn = Button.new()
	_network_join_btn.text = "UNIRSE"
	_network_join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_network_join_btn.custom_minimum_size = Vector2(0, 30)
	_network_join_btn.pressed.connect(func() -> void:
		var port_value: int = _network_port_input.text.to_int()
		if port_value < 1 or port_value > 65535 or _network_address_input.text.strip_edges().is_empty():
			set_network_status("Revisa la IP y el puerto.", false)
			return
		join_requested.emit(_network_address_input.text.strip_edges(), port_value)
	)
	network_row.add_child(_network_join_btn)

	_network_disconnect_btn = Button.new()
	_network_disconnect_btn.text = "DESCONECTAR"
	_network_disconnect_btn.custom_minimum_size = Vector2(0, 27)
	_network_disconnect_btn.visible = false
	_network_disconnect_btn.pressed.connect(func() -> void: disconnect_requested.emit())
	nav_vb.add_child(_network_disconnect_btn)

	_network_status_lbl = _make_label("Sin conexión · modo local", 11, Color("#94a3b8"))
	_network_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nav_vb.add_child(_network_status_lbl)

	var quit_btn := Button.new()
	quit_btn.text = "SALIR DEL JUEGO"
	quit_btn.custom_minimum_size = Vector2(0, 34)
	_style_menu_button(quit_btn)
	quit_btn.pressed.connect(func() -> void: get_tree().quit())
	nav_vb.add_child(quit_btn)

	# Bottom-left Pilot Profile Card (pantalla menu.jpeg)
	var prof_panel := PanelContainer.new()
	prof_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.04, 0.08, 0.14, 0.86), Color("#38bdf8"), 10))
	prof_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	prof_panel.offset_left = 28
	prof_panel.offset_right = 328
	prof_panel.offset_top = -118
	prof_panel.offset_bottom = -42
	_menu_panel.add_child(prof_panel)

	var prof_vb := VBoxContainer.new()
	prof_vb.add_theme_constant_override("separation", 3)
	prof_panel.add_child(prof_vb)
	_menu_profile_lbl = _make_label("PILOTO: Rayo", 15, Color("#e2e8f0"))
	_menu_best_lbl = _make_label("RÉCORD: 0 PTS", 13, Color("#fbbf24"))
	prof_vb.add_child(_menu_profile_lbl)
	prof_vb.add_child(_menu_best_lbl)

	# Right-side Garage & Build Configurator Card (leaves center 3D arena visible!)
	var cfg_panel := PanelContainer.new()
	cfg_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.035, 0.075, 0.13, 0.92), Color("#38bdf8"), 12))
	cfg_panel.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	var viewport_width: float = get_viewport().get_visible_rect().size.x
	var cfg_width: float = clampf(viewport_width * 0.30, 280.0, 400.0)
	cfg_panel.offset_left = -cfg_width - 24.0
	cfg_panel.offset_right = -24.0
	cfg_panel.offset_top = -155
	cfg_panel.offset_bottom = 170
	_menu_panel.add_child(cfg_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	cfg_panel.add_child(vb)

	var cfg_title := _make_label("EQUIPAMIENTO DE COMBATE", 16, Color("#38bdf8"))
	cfg_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(cfg_title)

	var car_row := _make_selector_row("VEHÍCULO", func() -> void:
		_sel_model = (_sel_model - 1 + ChoconesConfig.CAR_MODELS.size()) % ChoconesConfig.CAR_MODELS.size()
		model_selected.emit(_sel_model)
	, func() -> void:
		_sel_model = (_sel_model + 1) % ChoconesConfig.CAR_MODELS.size()
		model_selected.emit(_sel_model)
	)
	_menu_car_lbl = car_row["label"]
	vb.add_child(car_row["box"])

	var pilot_row := _make_selector_row("PILOTO", func() -> void:
		_sel_char = (_sel_char - 1 + ChoconesConfig.CHARACTERS.size()) % ChoconesConfig.CHARACTERS.size()
		character_selected.emit(_sel_char)
	, func() -> void:
		_sel_char = (_sel_char + 1) % ChoconesConfig.CHARACTERS.size()
		character_selected.emit(_sel_char)
	)
	_menu_pilot_lbl = pilot_row["label"]
	vb.add_child(pilot_row["box"])

	var base_row := _make_selector_row("BASE", func() -> void:
		var count: int = maxi(1, _bases_list.size())
		_sel_base = (_sel_base - 1 + count) % count
		base_selected.emit(_sel_base)
	, func() -> void:
		var count: int = maxi(1, _bases_list.size())
		_sel_base = (_sel_base + 1) % count
		base_selected.emit(_sel_base)
	)
	_menu_base_lbl = base_row["label"]
	vb.add_child(base_row["box"])

	var build_row := _make_selector_row("BUILD", func() -> void:
		_sel_build = (_sel_build - 1 + ChoconesConfig.BUILDS.size()) % ChoconesConfig.BUILDS.size()
		build_selected.emit(_sel_build)
	, func() -> void:
		_sel_build = (_sel_build + 1) % ChoconesConfig.BUILDS.size()
		build_selected.emit(_sel_build)
	)
	_menu_build_lbl = build_row["label"]
	vb.add_child(build_row["box"])

	_menu_build_desc = _make_label("", 13, Color("#cbd5e1"))
	_menu_build_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_menu_build_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_menu_build_desc.custom_minimum_size = Vector2(0, 32)
	_menu_build_desc.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	vb.add_child(_menu_build_desc)

	# Bottom keybind hint strip (pantalla menu.jpeg)
	var bot_bar := PanelContainer.new()
	bot_bar.add_theme_stylebox_override("panel", _make_panel_style(Color(0.03, 0.06, 0.11, 0.85), Color(0.22, 0.45, 0.68, 0.5), 4))
	bot_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bot_bar.offset_left = 20
	bot_bar.offset_right = -20
	bot_bar.offset_top = -38
	bot_bar.offset_bottom = -6
	_menu_panel.add_child(bot_bar)

	var controls_lbl := _make_label(
		"[ENTER] INICIAR  |  [WASD/Flechas] CONDUCIR  |  [MOUSE] APUNTAR AL RETÍCULO  |  [1/LMB] DISPARAR  |  [G/2/E/3/Q] HABILIDADES  |  [H] CAMPO  |  [B] MURO  |  [4] ORBE  |  [5/F] CURAR  |  [C] CÁMARA  |  [T] CLIMA",
		11, Color("#94a3b8")
	)
	controls_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bot_bar.add_child(controls_lbl)


func _make_selector_row(title: String, on_prev: Callable, on_next: Callable) -> Dictionary:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	var t_lbl := _make_label(title, 14, Color("#94a3b8"))
	t_lbl.custom_minimum_size = Vector2(96, 0)
	hb.add_child(t_lbl)

	var prev_btn := Button.new()
	prev_btn.text = "◀"
	prev_btn.custom_minimum_size = Vector2(34, 32)
	_style_menu_button(prev_btn)
	prev_btn.pressed.connect(on_prev)
	hb.add_child(prev_btn)

	var val_lbl := _make_label("-", 15, Color.WHITE)
	val_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val_lbl.clip_text = true
	val_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hb.add_child(val_lbl)

	var next_btn := Button.new()
	next_btn.text = "▶"
	next_btn.custom_minimum_size = Vector2(34, 32)
	_style_menu_button(next_btn)
	next_btn.pressed.connect(on_next)
	hb.add_child(next_btn)

	return {"box": hb, "label": val_lbl}


func _build_pause_panel() -> void:
	_pause_panel = PanelContainer.new()
	_pause_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.05, 0.08, 0.14, 0.90), Color("#facc15"), 14))
	_pause_panel.set_anchors_preset(Control.PRESET_CENTER)
	_pause_panel.offset_left = -180
	_pause_panel.offset_right = 180
	_pause_panel.offset_top = -130
	_pause_panel.offset_bottom = 130
	_root.add_child(_pause_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	_pause_panel.add_child(vb)

	var title := _make_label("PAUSA", 26, Color("#facc15"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)

	var b1 := Button.new()
	b1.text = "CONTINUAR [ESC]"
	b1.pressed.connect(func() -> void: resume_pressed.emit())
	vb.add_child(b1)

	var b2 := Button.new()
	b2.text = "REINICIAR RONDA"
	b2.pressed.connect(func() -> void: restart_pressed.emit())
	vb.add_child(b2)

	var b3 := Button.new()
	b3.text = "MENÚ PRINCIPAL"
	b3.pressed.connect(func() -> void: menu_pressed.emit())
	vb.add_child(b3)


func _build_game_over_panel() -> void:
	_over_panel = PanelContainer.new()
	_over_panel.add_theme_stylebox_override("panel", _make_panel_style(Color(0.08, 0.05, 0.09, 0.92), Color("#f43f5e"), 14))
	_over_panel.set_anchors_preset(Control.PRESET_CENTER)
	_over_panel.offset_left = -220
	_over_panel.offset_right = 220
	_over_panel.offset_top = -155
	_over_panel.offset_bottom = 155
	_root.add_child(_over_panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	_over_panel.add_child(vb)

	_over_reason_lbl = _make_label("FIN DEL COMBATE", 24, Color("#f43f5e"))
	_over_reason_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_over_reason_lbl)

	_over_record_lbl = _make_label("¡NUEVO RÉCORD!", 16, Color("#facc15"))
	_over_record_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_over_record_lbl)

	_over_stats_lbl = _make_label("", 15, Color.WHITE)
	_over_stats_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(_over_stats_lbl)

	var retry_btn := Button.new()
	retry_btn.text = "VOLVER A JUGAR"
	retry_btn.custom_minimum_size = Vector2(0, 42)
	retry_btn.pressed.connect(func() -> void: restart_pressed.emit())
	vb.add_child(retry_btn)

	var m_btn := Button.new()
	m_btn.text = "MENÚ PRINCIPAL"
	m_btn.pressed.connect(func() -> void: menu_pressed.emit())
	vb.add_child(m_btn)


func _make_label(txt: String, font_size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", col)
	return l


func _make_bar(fill_col: Color) -> ProgressBar:
	var pb := ProgressBar.new()
	pb.show_percentage = false
	pb.custom_minimum_size = Vector2(0, 12)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.10, 0.14, 0.20, 0.85)
	bg.set_corner_radius_all(4)
	var fg := StyleBoxFlat.new()
	fg.bg_color = fill_col
	fg.set_corner_radius_all(4)
	pb.add_theme_stylebox_override("background", bg)
	pb.add_theme_stylebox_override("fill", fg)
	return pb


func update_hud(score: int, best: int, round_num: int, timer_sec: float,
	enemies_left: int, combo_mult: float, combo_active: bool,
	boost: float, player: VehicleBody, cam_mode: int,
	all_vehicles: Array[VehicleBody], wall_positions: Array[Vector3],
	weather_name: String, camera: Camera3D) -> void:

	_top_round_lbl.text = "RONDA %d" % round_num
	if timer_sec < 0.0:
		_top_timer_lbl.text = "SIN LÍMITE"
	else:
		var secs: int = maxi(0, int(ceil(timer_sec)))
		_top_timer_lbl.text = "%02d:%02d" % [secs / 60, secs % 60]
	_top_score_lbl.text = "PTS %d (REC %d)" % [score, best]
	_top_enemies_lbl.text = "RIVALES: %d" % enemies_left
	_top_combo_lbl.text = ("COMBO x%.1f" % combo_mult) if combo_active and combo_mult > 1.05 else ""
	_weather_btn.text = "%s [T]" % weather_name

	var cam_names: Array[String] = ["PERSECUCIÓN", "CAPÓ", "ARENA"]
	_cam_btn.text = "%s [C]" % cam_names[clampi(cam_mode, 0, cam_names.size() - 1)]

	if player != null and is_instance_valid(player):
		_hp_bar.max_value = maxf(player.max_health, 1.0)
		_hp_bar.value = player.health
		_hp_lbl.text = "SALUD %d / %d" % [int(ceil(player.health)), int(ceil(player.max_health))]

		_shield_bar.max_value = maxf(player.shield_max_hp, 1.0)
		_shield_bar.value = player.shield_hp
		_energy_bar.max_value = 100.0
		_energy_bar.value = player.energy
		_boost_bar.max_value = 100.0
		_boost_bar.value = boost

		var spd_kmh: int = int(round(Vector2(player.linear_velocity.x, player.linear_velocity.z).length() * 3.6))
		_speed_lbl.text = "%d km/h" % spd_kmh

		var wcfg: Dictionary = ChoconesConfig.WEAPONS[clampi(player.active_weapon, 0, ChoconesConfig.WEAPONS.size() - 1)]
		if player.active_weapon == 1 and player.gatling_lockout > 0.0:
			_weapon_lbl.text = "%s SOBRECALENTADA %.1fs" % [wcfg["short"], player.gatling_lockout]
		elif player.active_weapon == 3 and player.railgun_charge > 0.0:
			_weapon_lbl.text = "%s CARGANDO %.0f%%" % [wcfg["short"], player.railgun_charge / float(wcfg.get("charge", 0.4)) * 100.0]
		elif player.reload_timer > 0.0:
			_weapon_lbl.text = "%s RECARGANDO %.1fs" % [wcfg["short"], player.reload_timer]
		elif player.active_weapon == 1 and player.gatling_heat > 0.0:
			_weapon_lbl.text = "%s %d/%d CALOR %.0f%%" % [wcfg["short"], player.get_current_ammo(), player.get_current_max_ammo(), player.gatling_heat / float(wcfg["overheat_seconds"]) * 100.0]
		else:
			_weapon_lbl.text = "%s %d/%d [TAB/Z]" % [wcfg["short"], player.get_current_ammo(), player.get_current_max_ammo()]
		_weapon_lbl.add_theme_color_override("font_color", wcfg["color"])
		_reticle.reticle_color = wcfg["color"]

		var key_tags: Array[String] = ["[G]", "[2/E]", "[3/Q]"]
		for s in 3:
			if s < player.ability_ids.size():
				var ab: Dictionary = AbilitySystem.data(player.ability_ids[s])
				var ab_name: String = ab.get("name", player.ability_ids[s])
				if s == 2:
					_slot_btns[s].text = "%s %s (%d%%)" % [key_tags[s], ab_name, int(player.ultimate_charge)]
					_slot_bars[s].max_value = ChoconesConfig.ULTIMATE_CHARGE_MAX
					_slot_bars[s].value = player.ultimate_charge
				else:
					var cd: float = player.ability_cd[s]
					if cd > 0.05:
						_slot_btns[s].text = "%s %s (%.1fs)" % [key_tags[s], ab_name, cd]
						_slot_bars[s].max_value = maxf(float(ab.get("cd", 1.0)), 0.1)
						_slot_bars[s].value = maxf(0.0, _slot_bars[s].max_value - cd)
					else:
						_slot_btns[s].text = "%s %s" % [key_tags[s], ab_name]
						_slot_bars[s].max_value = 1.0
						_slot_bars[s].value = 1.0

		_arcane_btn.text = "[4] Orbe" if player.cd_arcane <= 0.05 else "[4] %.1fs" % player.cd_arcane
		_heal_btn.text = "[5/F] Curar" if player.cd_heal <= 0.05 else "[5/F] %.1fs" % player.cd_heal
		if player.shield_timer > 0.05 and player.shield_hp > 0.0:
			_shield_btn.text = "[H] Campo %.1fs / %d HP" % [player.shield_timer, int(ceil(player.shield_hp))]
		elif player.cd_shield > 0.05:
			_shield_btn.text = "[H] Campo %.1fs" % player.cd_shield
		else:
			_shield_btn.text = "[H] Campo de fuerza"
		_shield_btn.disabled = (
			not player.alive
			or player.cd_shield > 0.05
			or player.shield_timer > 0.05
			or player.energy < ChoconesConfig.SHIELD_COST
		)
		_wall_btn.text = "[B] Muro %.1fs" % player.cd_earth if player.cd_earth > 0.05 else "[B] Invocar muro"
		_wall_btn.disabled = (
			not player.alive
			or player.cd_earth > 0.05
			or player.energy < ChoconesConfig.EARTH_WALL_COST
		)

		if _radar != null:
			_radar.player_pos = player.global_position
			_radar.player_yaw = player.rotation.y
			_radar.wall_positions = wall_positions
			var enemies: Array[Vector3] = []
			for v in all_vehicles:
				if v != null and is_instance_valid(v) and v.alive and not v.is_player:
					enemies.append(v.global_position)
			_radar.enemy_positions = enemies
			_radar.queue_redraw()

		if _debug_lbl != null:
			_debug_lbl.visible = debug_visible
			if debug_visible:
				var th: float = 0.0
				if player.terrain != null:
					th = player.terrain.data.get_height(player.global_position)
				_debug_lbl.text = "FPS: %d\nPOS: (%.1f, %.1f, %.1f)\nTERRAIN H: %.2f\nVEL: %.1f m/s\nVEHICLES: %d" % [
					Engine.get_frames_per_second(),
					player.global_position.x, player.global_position.y, player.global_position.z,
					th, player.linear_velocity.length(), all_vehicles.size()
				]


func set_skill_level(level: int, xp: int, needed: int) -> void:
	if _skill_lbl != null:
		_skill_lbl.text = "NV %d" % level
	if _xp_bar != null:
		_xp_bar.max_value = maxf(float(needed), 1.0)
		_xp_bar.value = float(xp)


func set_bases(base_list: Array[Dictionary]) -> void:
	_bases_list = base_list
	if _radar != null:
		_radar.base_positions = base_list


func set_map_status(broken: int, biome: String = "") -> void:
	if _map_status_lbl != null:
		_map_status_lbl.text = "BIOMA %s  |  PROPS ROTOS: %d" % [biome.to_upper(), broken] if not biome.is_empty() else "PROPS ROTOS: %d" % broken


func set_selected_build(build_idx: int) -> void:
	_sel_build = clampi(build_idx, 0, ChoconesConfig.BUILDS.size() - 1)


func set_selected_model(idx: int) -> void:
	_sel_model = clampi(idx, 0, ChoconesConfig.CAR_MODELS.size() - 1)


func set_selected_character(idx: int) -> void:
	_sel_char = clampi(idx, 0, ChoconesConfig.CHARACTERS.size() - 1)


func set_selected_base(idx: int) -> void:
	_sel_base = clampi(idx, 0, maxi(0, _bases_list.size() - 1))


func set_selected_difficulty(diff_key: String) -> void:
	_sel_diff = diff_key
	if _menu_diff_btn != null:
		var lbl: String = ChoconesConfig.DIFFICULTIES.get(diff_key, {}).get("label", diff_key)
		_menu_diff_btn.text = "DIFICULTAD: %s" % lbl


func update_selection_info(car: Dictionary, pilot: Dictionary, base: Dictionary, build: Dictionary) -> void:
	if _menu_car_lbl != null:
		_menu_car_lbl.text = "%s (%d/%d)" % [car.get("name", "?"), _sel_model + 1, ChoconesConfig.CAR_MODELS.size()]
	if _menu_pilot_lbl != null:
		_menu_pilot_lbl.text = "%s · %s" % [pilot.get("name", "?"), pilot.get("desc", "")]
	if _menu_base_lbl != null:
		_menu_base_lbl.text = base.get("name", "BASE")
	if _menu_build_lbl != null:
		_menu_build_lbl.text = build.get("name", "Build")
	if _menu_build_desc != null:
		_menu_build_desc.text = build.get("desc", "")
	if _menu_profile_lbl != null:
		_menu_profile_lbl.text = "PILOTO: %s · %s" % [pilot.get("name", "?"), car.get("name", "?")]


func set_best_score(best: int) -> void:
	if _menu_best_lbl != null:
		_menu_best_lbl.text = "MEJOR PUNTUACIÓN: %d" % best


func set_network_status(message: String, connected: bool) -> void:
	if _network_status_lbl == null:
		return
	_network_status_lbl.text = message
	_network_status_lbl.add_theme_color_override(
		"font_color",
		Color("#4ade80") if connected else Color("#94a3b8")
	)
	if _network_host_btn != null:
		_network_host_btn.disabled = connected
	if _network_join_btn != null:
		_network_join_btn.disabled = connected
	if _network_disconnect_btn != null:
		_network_disconnect_btn.visible = connected


func set_muted(muted: bool) -> void:
	if _mute_btn != null:
		_mute_btn.text = "MUDO [M]" if muted else "SONIDO [M]"


func show_banner(text: String, description: String, duration: float) -> void:
	if _banner_box == null:
		return
	_banner_title.text = text
	_banner_desc.text = description
	_banner_timer = duration
	_banner_box.visible = true


func show_playing() -> void:
	_menu_panel.visible = false
	_pause_panel.visible = false
	_over_panel.visible = false
	_play_layer.visible = true
	_reticle.visible = true


func show_menu() -> void:
	_menu_panel.visible = true
	_pause_panel.visible = false
	_over_panel.visible = false
	_play_layer.visible = false


func show_pause() -> void:
	_menu_panel.visible = false
	_pause_panel.visible = true
	_over_panel.visible = false
	_play_layer.visible = true
	_reticle.visible = false


func show_game_over(reason: String, score: int, best: int, round_num: int, is_record: bool) -> void:
	_menu_panel.visible = false
	_pause_panel.visible = false
	_over_panel.visible = true
	_play_layer.visible = true
	_reticle.visible = false
	_over_reason_lbl.text = reason
	_over_record_lbl.visible = is_record
	_over_stats_lbl.text = "Puntuación: %d\nRécord: %d\nRonda alcanzada: %d" % [score, best, round_num]


func spawn_float_text(text: String, world_pos: Vector3, camera: Camera3D) -> void:
	if _float_layer == null:
		return
	var lbl := _make_label(text, 16, Color("#facc15"))
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.custom_minimum_size = Vector2(90, 24)
	_float_layer.add_child(lbl)
	_float_items.append({
		"label": lbl,
		"world_pos": world_pos,
		"cam": camera,
		"offset_y": -10.0,
		"life": 0.85,
	})


func show_toast(text: String, color: Color) -> void:
	if _toast_lbl == null:
		return
	_toast_lbl.text = text
	_toast_lbl.add_theme_color_override("font_color", color)
	_toast_lbl.visible = true
	_toast_timer = 2.4


func trigger_reticle_fire() -> void:
	if _reticle != null:
		_reticle.fire_kick = 1.0
