extends Control
## Front end: profile, match settings, loadout and options.

var _details: Label


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.stop_all()
	var background := ColorRect.new()
	background.color = Color(0.07, 0.085, 0.11)
	add_child(background)
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 56)
	for side: String in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 28)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 14)
	margin.add_child(page)

	var header := HBoxContainer.new()
	page.add_child(header)
	var title := _label("PROJECT STRIKE", 44, Color(1.0, 0.6, 0.2))
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(title)
	var ratio := Game.total_kills / float(maxi(Game.total_deaths, 1))
	header.add_child(_label("LEVEL %d    XP %d / %d    K/D %.2f    WINS %d" % [Game.level(), Game.xp,
		Game.xp_for_level(Game.level() + 1), ratio, Game.matches_won], 18, Color(0.75, 0.8, 0.88)))
	var credits := Button.new()
	credits.text = "CREDITS"
	credits.custom_minimum_size = Vector2(130, 48)
	credits.pressed.connect(_show_credits)
	header.add_theme_constant_override("separation", 24)
	header.add_child(credits)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 40)
	columns.size_flags_vertical = SIZE_EXPAND_FILL
	page.add_child(columns)
	var left := _column(columns, "MATCH")
	_option(left, "Mode", Game.MODE_NAMES, Game.mode, func(i: int) -> void: Game.mode = i as Game.Mode)
	_option(left, "Bot difficulty", Game.DIFFICULTY_NAMES, Game.difficulty, func(i: int) -> void: Game.difficulty = i)
	_slider(left, "Bots", 1, 11, 1, Game.bot_count, func(v: float) -> void: Game.bot_count = int(v))
	_slider(left, "Sensitivity", 0.2, 3.0, 0.05, Game.sensitivity, func(v: float) -> void: Game.sensitivity = v)
	_slider(left, "Volume", 0.0, 1.0, 0.05, Game.volume, func(v: float) -> void:
		Game.volume = v
		Game.apply_volume())

	var right := _column(columns, "LOADOUT")
	_weapon_option(right, "Primary", WeaponData.Slot.PRIMARY)
	_weapon_option(right, "Secondary", WeaponData.Slot.SECONDARY)
	_option(right, "Perk", Game.PERK_NAMES, Game.perk, func(i: int) -> void: Game.perk = i as Game.Perk)
	_details = _label("", 16, Color(0.7, 0.76, 0.84))
	right.add_child(_details)
	_refresh_details()

	var play := Button.new()
	play.text = "PLAY"
	play.custom_minimum_size.y = 76
	play.add_theme_font_size_override("font_size", 32)
	play.pressed.connect(_on_play_pressed)
	page.add_child(play)
	play.grab_focus()


func _show_credits() -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "Credits"
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(900, 440)
	var label := _label(Credits.text(), 17, Color(0.85, 0.88, 0.92))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = SIZE_EXPAND_FILL
	label.mouse_filter = MOUSE_FILTER_PASS
	scroll.add_child(label)
	dialog.add_child(scroll)
	add_child(dialog)
	dialog.popup_centered()
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free())


func _on_play_pressed() -> void:
	Sfx.play(&"dry", 1.4, -8.0)
	Game.save_profile()
	get_tree().change_scene_to_file(Game.MATCH_SCENE)


func _weapon_option(parent: Control, text: String, slot: WeaponData.Slot) -> void:
	var list := Game.weapons_in_slot(slot)
	var names: Array[String] = []
	var selected := 0
	for i in list.size():
		names.append(list[i].display_name)
		if list[i].id == (Game.primary if slot == WeaponData.Slot.PRIMARY else Game.secondary):
			selected = i
	_option(parent, text, names, selected, func(i: int) -> void:
		if slot == WeaponData.Slot.PRIMARY:
			Game.primary = list[i].id
		else:
			Game.secondary = list[i].id
		_refresh_details())


func _refresh_details() -> void:
	var lines: Array[String] = []
	for id: StringName in [Game.primary, Game.secondary]:
		var data := Game.weapon(id)
		var damage := "%d" % int(data.damage) if data.pellets == 1 else "%dx%d" % [data.pellets, int(data.damage)]
		lines.append("%s:  damage %s   %d rpm   mag %d   reload %.1fs" % [data.display_name, damage,
			int(data.rounds_per_minute), data.magazine, data.reload_time])
	_details.text = "\n".join(lines)


func _column(parent: Control, heading: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 14)
	parent.add_child(box)
	box.add_child(_label(heading, 22, Color.WHITE))
	return box


func _row(parent: Control, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 54
	parent.add_child(row)
	var label := _label(text, 20, Color(0.8, 0.85, 0.92))
	label.custom_minimum_size.x = 150
	label.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(label)
	return row


func _option(parent: Control, text: String, items: Array[String], selected: int, changed: Callable) -> void:
	var button := OptionButton.new()
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 20)
	button.get_popup().add_theme_font_size_override("font_size", 24)
	button.get_popup().add_theme_constant_override("v_separation", 18)
	for item in items:
		button.add_item(item)
	button.select(selected)
	button.item_selected.connect(changed)
	_row(parent, text).add_child(button)


func _slider(parent: Control, text: String, low: float, high: float, step: float, value: float, changed: Callable) -> void:
	var row := _row(parent, text)
	var slider := HSlider.new()
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.value = value
	slider.size_flags_horizontal = SIZE_EXPAND_FILL
	slider.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(slider)
	var pattern := "%d" if step >= 1.0 else "%.2f"
	var number := _label(pattern % value, 20, Color.WHITE)
	number.custom_minimum_size.x = 60
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	number.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(number)
	slider.value_changed.connect(func(v: float) -> void:
		number.text = pattern % v
		changed.call(v))


func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
