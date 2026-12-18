class_name Hud
extends CanvasLayer
## In-match interface. HUD's _ready runs before the match's, so it waits for
## the controller's "ready" signal before touching the player.

var controller: MatchController
var player: Player

var _overlay: HudOverlay
var _minimap: Minimap
var _touch: TouchControls
var _health_bar: ProgressBar
var _health_label: Label
var _ammo: Label
var _weapon_name: Label
var _score: Label
var _points: Label
var _centre: Label
var _streak: Label
var _status: HBoxContainer
var _kill_banner: Label
var _kill_tween: Tween
var _feed: VBoxContainer
var _rewards: VBoxContainer
var _board: PanelContainer
var _board_grid: GridContainer
var _menu: PanelContainer
var _menu_title: Label
var _resume: Button
var _board_refresh := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	controller = get_parent() as MatchController
	controller.ready.connect(_bind, CONNECT_ONE_SHOT)


func _bind() -> void:
	player = controller.player
	_build()
	controller.kill_logged.connect(_on_kill)
	controller.reward.connect(_on_reward)
	controller.finished.connect(_on_finished)
	player.landed_hit.connect(_overlay.show_hitmarker)
	player.was_hit.connect(_overlay.show_damage)
	player.shot_fired.connect(_overlay.kick)
	controller.player_killed.connect(_on_player_kill)
	_capture_mouse(true)


func _process(delta: float) -> void:
	if player == null:
		return
	if Input.is_action_just_pressed("pause") and controller.phase != MatchController.Phase.OVER:
		set_paused(not get_tree().paused)
	_update_status()
	var show_board := Input.is_action_pressed("scoreboard") or controller.phase == MatchController.Phase.OVER
	_board.visible = show_board and not get_tree().paused
	_board_refresh -= delta
	if _board.visible and _board_refresh <= 0.0:
		_board_refresh = 0.3
		_fill_board()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if player != null and controller.phase != MatchController.Phase.OVER:
			set_paused(true)


func set_paused(value: bool) -> void:
	get_tree().paused = value
	_menu.visible = value
	_capture_mouse(not value)


func _capture_mouse(value: bool) -> void:
	if not Game.uses_touch():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if value else Input.MOUSE_MODE_VISIBLE


func _update_status() -> void:
	_health_bar.value = player.health
	_health_label.text = str(ceili(player.health))
	var state := player.weapon()
	_weapon_name.text = state.data.display_name
	_ammo.text = "RELOADING" if state.is_reloading() else "%d / %d" % [state.ammo, state.reserve]
	_ammo.modulate = Color(1.0, 0.4, 0.3) if state.ammo <= state.data.magazine * 0.25 else Color.WHITE
	var seconds := ceili(controller.time_left)
	var clock := "%d:%02d" % [seconds / 60, seconds % 60]
	if Game.is_team_mode():
		_score.text = "BLUE %d   %s   %d RED" % [int(controller.team_scores[0]), clock, int(controller.team_scores[1])]
	elif Game.mode == Game.Mode.GUN_GAME:
		_score.text = "LEVEL %d/%d   %s" % [mini(player.gun_level + 1, controller.score_limit()), controller.score_limit(), clock]
	else:
		_score.text = "%d KILLS   %s   LEADER %d" % [player.kills, clock, controller.standings()[0].kills]
	_points.visible = Game.mode == Game.Mode.CONQUEST
	if _points.visible:
		var parts: Array[String] = []
		for i in 3:
			var who := controller.point_owner[i]
			parts.append("%s: %s" % ["ABC"[i], MatchController.TEAM_NAMES[who] if who >= 0 else "%d%%" % int(absf(controller.capture[i]) * 100)])
		_points.text = "   ".join(parts)
	_centre.text = ""
	if controller.phase == MatchController.Phase.COUNTDOWN:
		_centre.text = "%s\n%d" % [Game.MODE_NAMES[Game.mode].to_upper(), ceili(controller.countdown_left)]
	elif controller.phase == MatchController.Phase.LIVE and not player.alive:
		_centre.text = "RESPAWN IN %d" % ceili(controller.respawn_time(player))
	var extras := "GRENADES %d" % player.grenades
	if not controller.pending_streaks.is_empty():
		extras += "   [F] %s" % String(controller.pending_streaks.back()).to_upper()
	if controller.uav_left > 0.0:
		extras += "   UAV %d" % ceili(controller.uav_left)
	_streak.text = extras


func _on_kill(killer: Combatant, victim: Combatant, weapon_name: String, headshot: bool) -> void:
	var label := _label(16)
	var source := killer.display_name if killer != null and killer != victim else ""
	label.text = "%s  [%s%s]  %s" % [source, weapon_name, " HS" if headshot else "", victim.display_name]
	if killer == player:
		label.modulate = Color(1.0, 0.72, 0.3)
	elif victim == player:
		label.modulate = Color(1.0, 0.45, 0.4)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_push_line(_feed, label, 5, 5.0)


func _on_player_kill(victim: Combatant, headshot: bool) -> void:
	_kill_banner.text = ("HEADSHOT  " if headshot else "ELIMINATED  ") + victim.display_name.to_upper()
	_kill_banner.modulate = Color(1.0, 0.82, 0.3) if headshot else Color(1.0, 0.42, 0.35)
	if _kill_tween != null:
		_kill_tween.kill()
	_kill_banner.pivot_offset = _kill_banner.size * 0.5
	_kill_banner.scale = Vector2.ONE * 1.35
	_kill_tween = create_tween()
	_kill_tween.tween_property(_kill_banner, "scale", Vector2.ONE, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_kill_tween.tween_interval(1.3)
	_kill_tween.tween_property(_kill_banner, "modulate:a", 0.0, 0.3)


func _on_reward(text: String, points: int) -> void:
	var label := _label(20)
	label.text = "%s  +%d" % [text, points] if points > 0 else text
	label.modulate = Color(1.0, 0.8, 0.4)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_push_line(_rewards, label, 4, 2.0)
	if points == 0 or points >= MatchController.KILL_POINTS:
		Sfx.play(&"marker_head", 0.75, -12.0)


func _push_line(box: VBoxContainer, label: Label, limit: int, seconds: float) -> void:
	box.add_child(label)
	while box.get_child_count() > limit:
		var oldest := box.get_child(0)
		box.remove_child(oldest)
		oldest.queue_free()
	var tween := label.create_tween()
	tween.tween_interval(seconds)
	tween.tween_property(label, "modulate:a", 0.0, 0.4)
	tween.tween_callback(label.queue_free)


func _on_finished(won: bool, headline: String) -> void:
	_menu_title.text = headline
	_menu_title.modulate = Color(0.5, 1.0, 0.6) if won else Color(1.0, 0.7, 0.5)
	_resume.text = "Play again"
	_menu.visible = true
	_menu.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 16)
	_touch.visible = false
	_status.visible = false
	_streak.visible = false
	_capture_mouse(false)


func _on_resume_pressed() -> void:
	Sfx.play(&"dry", 1.4, -8.0)
	if controller.phase == MatchController.Phase.OVER:
		get_tree().reload_current_scene()
	else:
		set_paused(false)


func _on_leave_pressed() -> void:
	Sfx.play(&"dry", 1.4, -8.0)
	get_tree().paused = false
	get_tree().change_scene_to_file(Game.MENU_SCENE)


func _fill_board() -> void:
	for child in _board_grid.get_children():
		_board_grid.remove_child(child)
		child.queue_free()
	var rows: Array = [["PLAYER", "SCORE", "K", "D", "A"]]
	for entry in controller.standings():
		rows.append([entry.display_name, str(entry.score), str(entry.kills), str(entry.deaths), str(entry.assists), entry])
	for row: Array in rows:
		for column in 5:
			var label := _label(18)
			label.text = row[column]
			label.custom_minimum_size.x = 190 if column == 0 else 70
			if row.size() == 5:
				label.modulate = Color(0.65, 0.7, 0.78)
			elif row[5] == player:
				label.modulate = Color(1.0, 0.8, 0.4)
			elif row[5].team >= 0:
				label.modulate = MatchController.TEAM_COLORS[row[5].team].lightened(0.4)
			_board_grid.add_child(label)


func _build() -> void:
	_overlay = HudOverlay.new()
	_overlay.player = player
	_full(_overlay)
	_minimap = Minimap.new()
	_minimap.controller = controller
	add_child(_minimap)
	_minimap.position = Vector2(16, 16)
	_minimap.size = Vector2(170, 170)

	_score = _label(24)
	_score.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_score, Control.PRESET_TOP_WIDE, Vector2(0, 12))
	_points = _label(18)
	_points.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_points, Control.PRESET_TOP_WIDE, Vector2(0, 46))
	_centre = _label(38)
	_centre.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_centre, Control.PRESET_HCENTER_WIDE, Vector2(0, -190))

	_kill_banner = _label(30)
	_kill_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_kill_banner.modulate.a = 0.0
	_place(_kill_banner, Control.PRESET_HCENTER_WIDE, Vector2(0, 112))
	_rewards = VBoxContainer.new()
	_rewards.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_place(_rewards, Control.PRESET_HCENTER_WIDE, Vector2(0, 160))
	_feed = VBoxContainer.new()
	_feed.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_feed.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_place(_feed, Control.PRESET_TOP_RIGHT, Vector2(-16, 64))

	# Bottom centre stays clear of the thumbs on a phone.
	var status := HBoxContainer.new()
	_status = status
	status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status.alignment = BoxContainer.ALIGNMENT_CENTER
	status.add_theme_constant_override("separation", 18)
	status.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_place(status, Control.PRESET_BOTTOM_WIDE, Vector2(0, -14))
	_health_label = _label(26)
	_health_label.custom_minimum_size.x = 48
	_health_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status.add_child(_health_label)
	_health_bar = ProgressBar.new()
	_health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_health_bar.show_percentage = false
	_health_bar.custom_minimum_size = Vector2(170, 12)
	_health_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.4, 0.85, 0.5)
	_health_bar.add_theme_stylebox_override("fill", fill)
	status.add_child(_health_bar)
	_weapon_name = _label(18)
	status.add_child(_weapon_name)
	_ammo = _label(26)
	_ammo.custom_minimum_size.x = 130
	status.add_child(_ammo)
	_streak = _label(16)
	_streak.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_streak.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_place(_streak, Control.PRESET_BOTTOM_WIDE, Vector2(0, -56))

	_touch = TouchControls.new()
	_touch.player = player
	_touch.visible = Game.uses_touch()
	_full(_touch)

	_board = _panel()
	_board_grid = GridContainer.new()
	_board_grid.columns = 5
	_board.add_child(_board_grid)
	_place(_board, Control.PRESET_CENTER, Vector2(0, -75))
	_board.visible = false

	_menu = _panel()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_menu.add_child(box)
	_menu_title = _label(30)
	_menu_title.text = "PAUSED"
	_menu_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_menu_title)
	_resume = _button("Resume", _on_resume_pressed)
	box.add_child(_resume)
	box.add_child(_button("Main menu", _on_leave_pressed))
	_place(_menu, Control.PRESET_CENTER, Vector2.ZERO)
	_menu.visible = false


func _full(control: Control) -> void:
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(control)
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _place(control: Control, preset: Control.LayoutPreset, offset: Vector2) -> void:
	if preset == Control.PRESET_CENTER:
		control.grow_horizontal = Control.GROW_DIRECTION_BOTH
		control.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(control)
	control.set_anchors_and_offsets_preset(preset)
	control.offset_left += offset.x
	control.offset_right += offset.x
	control.offset_top += offset.y
	control.offset_bottom += offset.y


func _label(font_size: int) -> Label:
	var label := Label.new()
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	label.add_theme_constant_override("outline_size", 5)
	return label


func _button(text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(260, 54)
	button.add_theme_font_size_override("font_size", 22)
	button.pressed.connect(action)
	return button


func _panel() -> PanelContainer:
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.08, 0.11, 0.88)
	style.set_corner_radius_all(8)
	style.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", style)
	return panel
