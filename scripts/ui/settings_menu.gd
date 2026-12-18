class_name SettingsMenu
extends PanelContainer
## Tabbed settings panel: crosshair, camera, graphics, audio, controls, gameplay and HUD.
## Can be embedded inside MainMenu or popped up inside the in-match Pause Menu.

signal closed

const TABS: Array[String] = ["CROSSHAIR", "CAMERA", "GRAPHICS", "AUDIO", "CONTROLS", "GAMEPLAY", "HUD"]
const TAB_HINTS: Array[String] = [
	"Live preview: every change redraws the preview immediately.",
	"Field of view, viewmodel projection and camera feel.",
	"Renderer quality and the performance budget.",
	"Volume buses, hit confirmation audio and acoustics.",
	"Mouse, touch and aim behaviour.",
	"Grenade trajectory preview and combat feedback.",
	"HUD elements, radar, layout and opacity.",
]

var _active_tab := 0
var _tab_buttons: Array[Button] = []
var _content_box: VBoxContainer
var _close_btn: Button
var _preview: CrosshairPreview
var _notice: Label
var _hint: Label
var _notice_timer: Timer
var _sliders: Dictionary[StringName, HSlider] = {}
var _toggles: Dictionary[StringName, CheckButton] = {}


func _ready() -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = UiTheme.BAND
	style.border_color = UiTheme.HAIR
	style.set_border_width_all(1)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(16)
	add_theme_stylebox_override("panel", style)
	_build_shell()
	if not Settings.changed.is_connected(_on_setting_changed):
		Settings.changed.connect(_on_setting_changed)
	_select_tab(0)


func _exit_tree() -> void:
	if Settings.changed.is_connected(_on_setting_changed):
		Settings.changed.disconnect(_on_setting_changed)


func set_show_close(show_btn: bool) -> void:
	if _close_btn != null:
		_close_btn.visible = show_btn


func _build_shell() -> void:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	add_child(root)

	# Header: title + live save status.
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	root.add_child(header)
	header.add_child(UiTheme.label("SETTINGS", 22, UiTheme.INK))
	_notice = UiTheme.label("", 13, UiTheme.EMERALD)
	_notice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_notice.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_notice.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	header.add_child(_notice)

	# Body: vertical tab rail + content card.
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	root.add_child(body)

	var rail := VBoxContainer.new()
	rail.add_theme_constant_override("separation", 6)
	rail.custom_minimum_size.x = 162
	body.add_child(rail)
	for i in TABS.size():
		var btn := UiTheme.button(TABS[i], 13, false, UiTheme.EMERALD)
		btn.custom_minimum_size.y = 40
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.pressed.connect(_select_tab.bind(i))
		rail.add_child(btn)
		_tab_buttons.append(btn)
	var rail_spacer := Control.new()
	rail_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rail.add_child(rail_spacer)
	var reset_tab := UiTheme.button("RESET TAB", 12, false, UiTheme.AMBER)
	reset_tab.custom_minimum_size.y = 36
	reset_tab.pressed.connect(_on_reset_tab_pressed)
	rail.add_child(reset_tab)

	var content_panel := UiTheme.panel_box(UiTheme.CARD, UiTheme.HAIR, 6, 12)
	content_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(content_panel)
	var content_col := VBoxContainer.new()
	content_col.add_theme_constant_override("separation", 8)
	content_panel.add_child(content_col)
	_hint = UiTheme.label("", 12, UiTheme.MUTED)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content_col.add_child(_hint)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content_col.add_child(scroll)
	_content_box = VBoxContainer.new()
	_content_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_content_box)

	# Footer: persistence controls.
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 10)
	root.add_child(footer)
	var footer_hint := UiTheme.label("Changes apply live. Apply & Save writes them to disk.", 12, UiTheme.MUTED)
	footer_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer_hint.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	footer.add_child(footer_hint)
	var reset_btn := UiTheme.button("RESET ALL", 14, false, UiTheme.RED)
	reset_btn.pressed.connect(_on_reset_pressed)
	footer.add_child(reset_btn)
	var save_btn := UiTheme.button("APPLY & SAVE", 15, true, UiTheme.EMERALD)
	save_btn.custom_minimum_size.x = 160
	save_btn.pressed.connect(_on_save_pressed)
	footer.add_child(save_btn)
	_close_btn = UiTheme.button("CLOSE", 15, false, UiTheme.BLUE)
	_close_btn.custom_minimum_size.x = 120
	_close_btn.pressed.connect(_on_close_pressed)
	_close_btn.visible = false
	footer.add_child(_close_btn)

	_notice_timer = Timer.new()
	_notice_timer.one_shot = true
	_notice_timer.wait_time = 1.8
	_notice_timer.timeout.connect(_on_notice_timeout)
	add_child(_notice_timer)


func _on_notice_timeout() -> void:
	if _notice != null and _notice.text == "APPLIED & SAVED":
		_notice.text = ""


func _show_notice(text: String, color: Color) -> void:
	if _notice == null:
		return
	_notice.text = text
	_notice.add_theme_color_override("font_color", color)
	if _notice_timer != null:
		_notice_timer.start()


func _on_setting_changed(_key: StringName) -> void:
	if _notice != null and _notice.text != "APPLIED & SAVED":
		_notice.text = "UNSAVED CHANGES"
		_notice.add_theme_color_override("font_color", UiTheme.AMBER)


func _select_tab(index: int) -> void:
	_active_tab = clampi(index, 0, TABS.size() - 1)
	for i in _tab_buttons.size():
		UiTheme.apply_button_style(_tab_buttons[i], UiTheme.EMERALD, i == _active_tab)
	for child in _content_box.get_children():
		_content_box.remove_child(child)
		child.queue_free()
	_preview = null
	_sliders.clear()
	_toggles.clear()
	if _hint != null:
		_hint.text = TAB_HINTS[_active_tab]
	match _active_tab:
		0: _build_crosshair_tab()
		1: _build_camera_tab()
		2: _build_graphics_tab()
		3: _build_audio_tab()
		4: _build_controls_tab()
		5: _build_gameplay_tab()
		6: _build_hud_tab()


# --- Tabs -------------------------------------------------------------------------

func _build_crosshair_tab() -> void:
	var split := HBoxContainer.new()
	split.add_theme_constant_override("separation", 18)
	_content_box.add_child(split)

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	split.add_child(left)

	_preview = CrosshairPreview.new()
	left.add_child(_preview)

	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 6)
	left.add_child(preset_row)
	for i in Settings.CROSSHAIR_PRESETS.size():
		var pbtn := UiTheme.button(Settings.CROSSHAIR_PRESETS[i], 12, false, UiTheme.BLUE)
		pbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pbtn.pressed.connect(_on_crosshair_preset.bind(i))
		preset_row.add_child(pbtn)

	var color_row := HBoxContainer.new()
	color_row.add_theme_constant_override("separation", 6)
	left.add_child(color_row)
	for i in Settings.CROSSHAIR_COLORS.size():
		var cbtn := UiTheme.button(Settings.CROSSHAIR_COLOR_NAMES[i], 11, Settings.crosshair_color_index == i, Settings.CROSSHAIR_COLORS[i])
		cbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cbtn.pressed.connect(_on_crosshair_color.bind(i))
		color_row.add_child(cbtn)
	var custom_btn := UiTheme.button("Custom", 11, Settings.crosshair_color_index < 0, Settings.crosshair_custom_color)
	custom_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	custom_btn.pressed.connect(_on_crosshair_color.bind(-1))
	color_row.add_child(custom_btn)

	var custom_row := HBoxContainer.new()
	custom_row.add_theme_constant_override("separation", 6)
	left.add_child(custom_row)
	var custom_label := UiTheme.label("Custom Colour", 13, UiTheme.MUTED)
	custom_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	custom_row.add_child(custom_label)
	var picker := ColorPickerButton.new()
	picker.color = Settings.crosshair_custom_color
	picker.custom_minimum_size.x = 48.0
	picker.edit_alpha = false
	picker.color_changed.connect(_on_crosshair_custom_color)
	custom_row.add_child(picker)

	var spray_toggle := CheckBox.new()
	spray_toggle.text = "Animate Spray & Recoil in Preview"
	spray_toggle.button_pressed = true
	spray_toggle.toggled.connect(func(v: bool) -> void:
		if _preview != null:
			_preview.simulate_spray = v)
	left.add_child(spray_toggle)

	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	split.add_child(right)

	_section(right, "SHAPE")
	_add_option(right, "Style", Settings.CROSSHAIR_STYLES, Settings.crosshair_style, &"crosshair_style")
	_add_slider(right, "Length", 2.0, 24.0, 0.5, Settings.crosshair_length, &"crosshair_length")
	_add_slider(right, "Thickness", 1.0, 6.0, 0.5, Settings.crosshair_thickness, &"crosshair_thickness")
	_add_slider(right, "Center Gap", -4.0, 20.0, 0.5, Settings.crosshair_gap, &"crosshair_gap")
	_section(right, "OUTLINE & DOT")
	_add_slider(right, "Alpha", 0.2, 1.0, 0.05, Settings.crosshair_alpha, &"crosshair_alpha")
	_add_slider(right, "Outline Size", 0.5, 3.0, 0.25, Settings.crosshair_outline_thickness, &"crosshair_outline_thickness")
	_add_toggle(right, "Center Dot", Settings.crosshair_dot, &"crosshair_dot")
	_add_toggle(right, "Outline", Settings.crosshair_outline, &"crosshair_outline")
	_section(right, "BEHAVIOUR")
	_add_toggle(right, "T-Style (No Top Bar)", Settings.crosshair_t_style, &"crosshair_t_style")
	_add_toggle(right, "CS2 Follow Recoil", Settings.crosshair_recoil_follow, &"crosshair_recoil_follow")
	_add_toggle(right, "Show While ADS", Settings.crosshair_show_in_ads, &"crosshair_show_in_ads")


func _build_camera_tab() -> void:
	_section(_content_box, "FIELD OF VIEW")
	_add_slider(_content_box, "World FOV", 60.0, 120.0, 1.0, Settings.fov, &"fov", "°")
	_add_slider(_content_box, "ADS FOV Scale", 0.6, 1.2, 0.05, Settings.ads_fov_scale, &"ads_fov_scale")
	_add_slider(_content_box, "Viewmodel FOV", 55.0, 85.0, 1.0, Settings.viewmodel_fov, &"viewmodel_fov", "°")
	_section(_content_box, "VIEWMODEL")
	_add_slider(_content_box, "Viewmodel Offset X", -0.06, 0.06, 0.005, Settings.viewmodel_offset_x, &"viewmodel_offset_x")
	_add_slider(_content_box, "Viewmodel Offset Y", -0.06, 0.06, 0.005, Settings.viewmodel_offset_y, &"viewmodel_offset_y")
	_add_slider(_content_box, "Viewmodel Offset Z", -0.06, 0.06, 0.005, Settings.viewmodel_offset_z, &"viewmodel_offset_z")
	_add_slider(_content_box, "Weapon Bobbing", 0.0, 1.5, 0.05, Settings.viewmodel_bob, &"viewmodel_bob")
	_section(_content_box, "CAMERA FEEL")
	_add_slider(_content_box, "Camera Shake", 0.0, 1.5, 0.05, Settings.camera_shake, &"camera_shake")
	_add_toggle(_content_box, "3D Physics Interpolation (240Hz Smoothness)", Settings.physics_interpolation, &"physics_interpolation")


func _build_graphics_tab() -> void:
	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 8)
	_content_box.add_child(preset_row)
	preset_row.add_child(UiTheme.label("Quick Preset:", 15, UiTheme.INK2))
	for i in Settings.GRAPHICS_PRESETS.size():
		var pbtn := UiTheme.button(Settings.GRAPHICS_PRESETS[i], 12, Settings.graphics_preset == i, UiTheme.EMERALD)
		pbtn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pbtn.pressed.connect(_on_graphics_preset.bind(i))
		preset_row.add_child(pbtn)
	_section(_content_box, "QUALITY")
	_add_slider(_content_box, "3D Resolution Scale", 0.5, 1.0, 0.05, Settings.resolution_scale, &"resolution_scale")
	_add_option(_content_box, "Anti-Aliasing (MSAA)", Settings.MSAA_NAMES, Settings.msaa, &"msaa")
	_add_toggle(_content_box, "Dynamic Sun Shadows", Settings.shadows_enabled, &"shadows_enabled")
	_add_option(_content_box, "Shadow Distance", Settings.SHADOW_QUALITY_NAMES, Settings.shadow_quality, &"shadow_quality")
	_add_option(_content_box, "Particle Quality", Settings.PARTICLE_QUALITY_NAMES, Settings.particles_quality, &"particles_quality")
	_add_toggle(_content_box, "Bullet Holes & Blood Decals", Settings.decals_enabled, &"decals_enabled")
	_add_toggle(_content_box, "CS2 Physical Ragdolls", Settings.ragdoll_enabled, &"ragdoll_enabled")
	_add_toggle(_content_box, "Atmospheric Fog", Settings.fog_enabled, &"fog_enabled")
	_section(_content_box, "PERFORMANCE")
	var fps_idx := Settings.MAX_FPS_VALUES.find(Settings.max_fps)
	_add_option(_content_box, "FPS Limit", Settings.MAX_FPS_NAMES, maxi(fps_idx, 0), &"max_fps_index")
	_add_toggle(_content_box, "V-Sync", Settings.vsync, &"vsync")


func _build_audio_tab() -> void:
	_section(_content_box, "MIXER")
	_add_slider(_content_box, "Master Volume", 0.0, 1.0, 0.05, Settings.master_volume, &"master_volume")
	_add_slider(_content_box, "Combat & Weapons SFX", 0.0, 1.0, 0.05, Settings.sfx_volume, &"sfx_volume")
	_add_slider(_content_box, "UI & Hitmarker Audio", 0.0, 1.0, 0.05, Settings.ui_volume, &"ui_volume")
	_section(_content_box, "FEEDBACK")
	_add_option(_content_box, "Hit Confirmation Style", Settings.HIT_SOUND_NAMES, Settings.hit_sound_style, &"hit_sound_style")
	_add_toggle(_content_box, "Arena Reverb Acoustics", Settings.reverb_enabled, &"reverb_enabled")


func _build_controls_tab() -> void:
	_section(_content_box, "MOUSE & INPUT")
	_add_slider(_content_box, "Mouse Sensitivity", 0.2, 4.0, 0.05, Settings.sensitivity, &"sensitivity")
	_add_slider(_content_box, "ADS Sensitivity Multiplier", 0.2, 1.5, 0.05, Settings.ads_sensitivity, &"ads_sensitivity")
	_add_toggle(_content_box, "Invert Mouse Y", Settings.invert_y, &"invert_y")
	_add_toggle(_content_box, "Toggle Aim (ADS)", Settings.toggle_ads, &"toggle_ads")
	_add_toggle(_content_box, "Toggle Crouch", Settings.toggle_crouch, &"toggle_crouch")
	_section(_content_box, "TOUCH INPUT")
	_add_slider(_content_box, "Touch Look Sensitivity", 0.2, 4.0, 0.05, Settings.touch_sensitivity, &"touch_sensitivity")
	_add_slider(_content_box, "Touch Button Scale", 0.7, 1.4, 0.05, Settings.touch_button_scale, &"touch_button_scale")
	_add_slider(_content_box, "Touch Controls Opacity", 0.25, 1.0, 0.05, Settings.touch_opacity, &"touch_opacity")


func _build_gameplay_tab() -> void:
	_section(_content_box, "GRENADE TRAJECTORY PREVIEW")
	_add_toggle(_content_box, "Enable Trajectory Preview", Settings.grenade_preview_enabled, &"grenade_preview_enabled")
	_add_slider(_content_box, "Preview Distance", Settings.GRENADE_PREVIEW_MIN, Settings.GRENADE_PREVIEW_MAX, 1.0,
		Settings.grenade_preview_distance, &"grenade_preview_distance", " m")
	_add_note(_content_box, "Hold G (or the on-screen NADE button) to draw the flight arc, bounce markers, blast ring and distance readout. Release to throw. Hold AIM for a short underhand lob. The slider limits how many metres of the arc are previewed: past that point the landing spot stays hidden and the badge reads PREVIEW LIMIT.")
	_section(_content_box, "COMBAT FEEDBACK")
	_add_toggle(_content_box, "Auto Reload When Empty", Settings.auto_reload, &"auto_reload")
	_add_toggle(_content_box, "Hitmarker Flash", Settings.show_hitmarker, &"show_hitmarker")
	_add_toggle(_content_box, "Low-Health Heartbeat", Settings.low_health_heartbeat, &"low_health_heartbeat")
	_section(_content_box, "IMPACT FEEL")
	_add_slider(_content_box, "Hit-Stop Intensity", 0.0, 100.0, 5.0, Settings.hit_stop, &"hit_stop", "%")
	_add_slider(_content_box, "Hit Feedback Intensity", 0.0, 1.0, 0.05, Settings.hit_feedback, &"hit_feedback")
	_add_toggle(_content_box, "Haptic Feedback (Vibration)", Settings.vibrate, &"vibrate",
		func(_on: bool) -> void: _apply_haptic_slider_state())
	_add_slider(_content_box, "Vibration Strength", 0.0, 1.0, 0.05, Settings.vibrate_strength, &"vibrate_strength")
	_apply_haptic_slider_state()
	_add_note(_content_box, "Turn Haptic Feedback off to disable every gameplay vibration pulse (fire, hit, headshot, kill, damage and explosions). The strength slider only applies while haptics are on.")


## Greys out the strength slider while haptics are switched off.
func _apply_haptic_slider_state() -> void:
	var strength_slider := _sliders.get(&"vibrate_strength") as HSlider
	if strength_slider == null:
		return
	strength_slider.editable = Settings.vibrate
	strength_slider.modulate.a = 1.0 if Settings.vibrate else 0.45


func _build_hud_tab() -> void:
	_section(_content_box, "HUD ELEMENTS")
	_add_toggle(_content_box, "Hardcore Mode (60 HP, Minimal HUD)", Settings.hardcore_mode, &"hardcore_mode")
	_add_toggle(_content_box, "Show FPS Counter", Settings.show_fps, &"show_fps")
	_add_toggle(_content_box, "Show Frame & Tick Telemetry", Settings.show_telemetry, &"show_telemetry")
	_add_toggle(_content_box, "Show Killfeed", Settings.show_killfeed, &"show_killfeed")
	_add_toggle(_content_box, "Show Floating Damage Numbers", Settings.show_damage_numbers, &"show_damage_numbers")
	_section(_content_box, "RADAR")
	_add_toggle(_content_box, "Show Radar Minimap", Settings.show_minimap, &"show_minimap")
	_add_toggle(_content_box, "Rotate Minimap with View", Settings.minimap_rotate, &"minimap_rotate")
	_add_slider(_content_box, "Minimap Range", 16.0, 40.0, 2.0, Settings.minimap_zoom, &"minimap_zoom", " m")
	_section(_content_box, "LAYOUT")
	_add_slider(_content_box, "HUD Scale", 0.8, 1.25, 0.05, Settings.hud_scale, &"hud_scale")
	_add_slider(_content_box, "HUD Opacity", 0.35, 1.0, 0.05, Settings.hud_opacity, &"hud_opacity")


# --- Row builders ---------------------------------------------------------------

func _section(parent: Control, title: String) -> void:
	var lbl := UiTheme.label(title, 12, UiTheme.EMERALD)
	lbl.custom_minimum_size.y = 26
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	parent.add_child(lbl)


func _add_note(parent: Control, text: String) -> void:
	var lbl := UiTheme.label(text, 12, UiTheme.MUTED)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.custom_minimum_size.y = 46
	parent.add_child(lbl)


func _add_slider(parent: Control, label_text: String, low: float, high: float, step: float, value: float,
		key: StringName, unit := "") -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 36
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)

	var lbl := UiTheme.label(label_text, 15, UiTheme.INK2)
	lbl.custom_minimum_size.x = 220
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(lbl)

	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = value
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	_sliders[key] = slider

	var pattern := "%.3f" if step < 0.01 else ("%.2f" if step < 0.5 else ("%.1f" if step < 1.0 else "%d"))
	var num := UiTheme.label(pattern % value + unit, 15, UiTheme.EMERALD)
	num.custom_minimum_size.x = 68
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	num.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(num)

	slider.value_changed.connect(func(v: float) -> void:
		num.text = pattern % v + unit
		Settings.set_value(key, v))


func _add_toggle(parent: Control, label_text: String, value: bool, key: StringName, after: Callable = Callable()) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 34
	parent.add_child(row)

	var lbl := UiTheme.label(label_text, 15, UiTheme.INK2)
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(lbl)

	var toggle := CheckButton.new()
	toggle.button_pressed = value
	toggle.toggled.connect(func(v: bool) -> void:
		Settings.set_value(key, v)
		if after.is_valid():
			after.call(v))
	row.add_child(toggle)
	_toggles[key] = toggle


func _add_option(parent: Control, label_text: String, items: Array[String], selected: int, key: StringName) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 38
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)

	var lbl := UiTheme.label(label_text, 15, UiTheme.INK2)
	lbl.custom_minimum_size.x = 220
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(lbl)

	var btn := OptionButton.new()
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.add_theme_font_size_override("font_size", 15)
	for item in items:
		btn.add_item(item)
	btn.select(clampi(selected, 0, items.size() - 1))
	btn.item_selected.connect(func(idx: int) -> void:
		if key == &"max_fps_index":
			Settings.set_value(&"max_fps", Settings.MAX_FPS_VALUES[idx])
		else:
			Settings.set_value(key, idx))
	row.add_child(btn)


# --- Actions ----------------------------------------------------------------------

## Keys reset by the RESET TAB button, indexed like TABS.
func _tab_keys(index: int) -> Array[StringName]:
	match index:
		0:
			return [&"crosshair_style", &"crosshair_color_index", &"crosshair_custom_color",
				&"crosshair_length", &"crosshair_thickness", &"crosshair_gap", &"crosshair_dot",
				&"crosshair_outline", &"crosshair_outline_thickness", &"crosshair_alpha",
				&"crosshair_t_style", &"crosshair_recoil_follow", &"crosshair_show_in_ads"]
		1:
			return [&"fov", &"ads_fov_scale", &"viewmodel_fov", &"viewmodel_offset_x",
				&"viewmodel_offset_y", &"viewmodel_offset_z", &"viewmodel_bob", &"camera_shake",
				&"physics_interpolation"]
		2:
			return [&"graphics_preset", &"resolution_scale", &"msaa", &"shadows_enabled",
				&"shadow_quality", &"max_fps", &"vsync", &"particles_quality", &"decals_enabled",
				&"ragdoll_enabled", &"fog_enabled"]
		3:
			return [&"master_volume", &"sfx_volume", &"ui_volume", &"hit_sound_style", &"reverb_enabled"]
		4:
			return [&"sensitivity", &"ads_sensitivity", &"invert_y", &"toggle_ads", &"toggle_crouch",
				&"touch_sensitivity", &"touch_button_scale", &"touch_opacity"]
		5:
			return [&"grenade_preview_enabled", &"grenade_preview_distance", &"auto_reload", &"show_hitmarker",
				&"low_health_heartbeat", &"hit_stop", &"hit_feedback", &"vibrate", &"vibrate_strength"]
		6:
			return [&"hardcore_mode", &"show_fps", &"show_telemetry", &"show_minimap",
				&"minimap_rotate", &"minimap_zoom", &"show_killfeed", &"show_damage_numbers",
				&"hud_scale", &"hud_opacity"]
	return []


func _on_crosshair_preset(preset_idx: int) -> void:
	Sfx.play(&"ui_click", 1.0, -6.0, &"UI")
	Settings.apply_crosshair_preset(preset_idx)
	_select_tab(0)


func _on_crosshair_color(color_idx: int) -> void:
	Sfx.play(&"ui_click", 1.1, -6.0, &"UI")
	Settings.set_value(&"crosshair_color_index", color_idx)
	_select_tab(0)


func _on_crosshair_custom_color(color: Color) -> void:
	Settings.set_value(&"crosshair_custom_color", color)
	Settings.set_value(&"crosshair_color_index", -1)


func _on_graphics_preset(preset_idx: int) -> void:
	Sfx.play(&"ui_click", 1.0, -6.0, &"UI")
	Settings.apply_graphics_preset(preset_idx)
	_select_tab(2)


func _on_reset_tab_pressed() -> void:
	Sfx.play(&"ui_click", 0.85, -4.0, &"UI")
	Settings.reset_keys(_tab_keys(_active_tab))
	_select_tab(_active_tab)
	_show_notice("TAB RESET TO DEFAULTS", UiTheme.AMBER)


func _on_reset_pressed() -> void:
	Sfx.play(&"ui_click", 0.85, -4.0, &"UI")
	Settings.reset_defaults()
	_select_tab(_active_tab)
	_show_notice("DEFAULTS RESTORED", UiTheme.AMBER)


func _on_save_pressed() -> void:
	Sfx.play(&"ui_click", 1.15, -4.0, &"UI")
	Settings.apply_all()
	Settings.save_settings()
	_show_notice("APPLIED & SAVED", UiTheme.EMERALD)


func _on_close_pressed() -> void:
	Sfx.play(&"ui_click", 0.95, -5.0, &"UI")
	Settings.save_settings()
	closed.emit()
