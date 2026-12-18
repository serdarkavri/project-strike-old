extends Control
## Tactical front end: Play, Inventory (three loadout presets), Agents and Settings.

const NAV_TABS: Array[String] = ["PLAY", "INVENTORY", "AGENTS", "SETTINGS"]

var _nav_buttons: Array[Button] = []
var _pages: Array[Control] = []
var _active_tab := 0

# Play tab refs
var _mode_desc: Label
var _hardcore_chk: CheckButton
var _map_option: OptionButton
var _map_sub: Label
var _maps_list: Array[Dictionary] = []
var _fallback_dialog: FileDialog
var _deploy_summary: Label

# Inventory tab refs
var _editing_slot := 0  # 0 = Primary, 1 = Secondary
var _slot_btns: Array[Button] = []
var _preset_btns: Array[Button] = []
var _preset_cards: Array[Label] = []
var _primary_opt: OptionButton
var _secondary_opt: OptionButton
var _perk_opt: OptionButton
var _attach_options: Dictionary[String, OptionButton] = {}
var _perk_desc: Label
var _stat_bars: Dictionary[String, ProgressBar] = {}
var _stat_vals: Dictionary[String, Label] = {}
var _loadout_title: Label
var _spec_label: Label

# Agents tab refs
var _agent_card_styles: Array[StyleBoxFlat] = []
var _agent_buttons: Array[Button] = []
var _dossier_title: Label
var _dossier_role: Label
var _dossier_specialty: Label
var _dossier_bio: Label

var _settings_menu: SettingsMenu


func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	Sfx.stop_all()
	Game.ensure_loadouts()

	var background := ColorRect.new()
	background.color = UiTheme.PAPER
	add_child(background)
	background.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	var margin := MarginContainer.new()
	for side: String in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 36)
	for side: String in ["top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	var shell := VBoxContainer.new()
	shell.add_theme_constant_override("separation", 14)
	margin.add_child(shell)

	_build_header(shell)
	_build_nav(shell)

	var stack := Control.new()
	stack.size_flags_vertical = SIZE_EXPAND_FILL
	shell.add_child(stack)

	var play_page := _build_play_page()
	var inventory_page := _build_inventory_page()
	var agents_page := _build_agents_page()
	_settings_menu = SettingsMenu.new()
	_settings_menu.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	_pages = [play_page, inventory_page, agents_page, _settings_menu]
	for page in _pages:
		stack.add_child(page)
		page.set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	_select_tab(0)


func _build_header(parent: VBoxContainer) -> void:
	var bar := UiTheme.panel_box(UiTheme.BAND, UiTheme.HAIR, 6, 12)
	parent.add_child(bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	bar.add_child(row)

	var title_box := HBoxContainer.new()
	title_box.size_flags_horizontal = SIZE_EXPAND_FILL
	title_box.add_theme_constant_override("separation", 12)
	row.add_child(title_box)

	var title := UiTheme.label("PROJECT STRIKE", 30, UiTheme.INK)
	title_box.add_child(title)
	var ver_badge := UiTheme.badge("TAC-OPS v0.1", UiTheme.EMERALD)
	ver_badge.size_flags_vertical = SIZE_SHRINK_CENTER
	title_box.add_child(ver_badge)

	var ratio := Game.total_kills / float(maxi(Game.total_deaths, 1))
	var stats_text := "LVL %d   |   XP %d / %d   |   K/D %.2f   |   WINS %d" % [
		Game.level(), Game.xp, Game.xp_for_level(Game.level() + 1), ratio, Game.matches_won
	]
	var stats := UiTheme.label(stats_text, 15, UiTheme.BLUE)
	stats.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(stats)

	var credits_btn := UiTheme.button("CREDITS", 14, false, UiTheme.BLUE)
	credits_btn.custom_minimum_size = Vector2(110, 38)
	credits_btn.pressed.connect(_show_credits)
	row.add_child(credits_btn)


func _build_nav(parent: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	for i in NAV_TABS.size():
		var btn := UiTheme.button(NAV_TABS[i], 16, false, UiTheme.EMERALD)
		btn.custom_minimum_size.y = 44
		btn.size_flags_horizontal = SIZE_EXPAND_FILL
		btn.pressed.connect(_select_tab.bind(i))
		row.add_child(btn)
		_nav_buttons.append(btn)


func _select_tab(index: int) -> void:
	_active_tab = index
	for i in _nav_buttons.size():
		UiTheme.apply_button_style(_nav_buttons[i], UiTheme.EMERALD, i == index)
		_pages[i].visible = (i == index)


# --- Play page --------------------------------------------------------------------

func _build_play_page() -> Control:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 12)

	# The two cards scroll when the screen is short; DEPLOY stays pinned at the bottom.
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	var cols := HBoxContainer.new()
	cols.size_flags_horizontal = SIZE_EXPAND_FILL
	cols.size_flags_vertical = SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 18)
	scroll.add_child(cols)

	# Left card: Match setup
	var match_card := UiTheme.panel_box(UiTheme.BAND, UiTheme.HAIR, 6, 18)
	match_card.size_flags_horizontal = SIZE_EXPAND_FILL
	cols.add_child(match_card)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 12)
	match_card.add_child(left)

	left.add_child(UiTheme.label("MATCH CONFIGURATION", 18, UiTheme.EMERALD))
	_option(left, "Game Mode", Game.MODE_NAMES, Game.mode, func(i: int) -> void:
		Game.mode = i as Game.Mode
		_mode_desc.text = Game.MODE_DESCS[i])
	_mode_desc = UiTheme.label(Game.MODE_DESCS[Game.mode], 14, UiTheme.MUTED)
	_mode_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_mode_desc)

	_option(left, "Bot Difficulty", Game.DIFFICULTY_NAMES, Game.difficulty, func(i: int) -> void:
		Game.difficulty = i)
	_slider(left, "Bots (Total Players - 1)", 1, 19, 1, Game.bot_count, func(v: float) -> void:
		Game.bot_count = int(v))

	var hc_row := HBoxContainer.new()
	left.add_child(hc_row)
	var hc_lbl := UiTheme.label("Hardcore Mode (60 HP, No Crosshair/Radar)", 15, UiTheme.AMBER)
	hc_lbl.size_flags_horizontal = SIZE_EXPAND_FILL
	hc_row.add_child(hc_lbl)
	_hardcore_chk = CheckButton.new()
	_hardcore_chk.button_pressed = Settings.hardcore_mode
	_hardcore_chk.toggled.connect(func(v: bool) -> void:
		Settings.set_value(&"hardcore_mode", v)
		Settings.save_settings())
	hc_row.add_child(_hardcore_chk)

	# Right card: deployment summary, map select and killstreak intel
	var intel_card := UiTheme.panel_box(UiTheme.BAND, UiTheme.HAIR, 6, 18)
	intel_card.size_flags_horizontal = SIZE_EXPAND_FILL
	cols.add_child(intel_card)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	intel_card.add_child(right)

	right.add_child(UiTheme.label("DEPLOYMENT", 18, UiTheme.BLUE))
	var deploy_box := UiTheme.panel_box(UiTheme.CARD, UiTheme.HAIR, 5, 10)
	right.add_child(deploy_box)
	_deploy_summary = UiTheme.label("", 14, UiTheme.INK2)
	_deploy_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	deploy_box.add_child(_deploy_summary)
	_refresh_deploy_summary()

	var map_title := UiTheme.label("MAP & CS:SOURCE (.BSP) SELECT", 16, UiTheme.BLUE)
	right.add_child(map_title)
	var map_box := UiTheme.panel_box(UiTheme.CARD, UiTheme.HAIR, 5, 10)
	right.add_child(map_box)
	var map_v := VBoxContainer.new()
	map_v.add_theme_constant_override("separation", 6)
	map_box.add_child(map_v)
	var map_row := HBoxContainer.new()
	map_row.add_theme_constant_override("separation", 8)
	map_v.add_child(map_row)
	_map_option = OptionButton.new()
	_map_option.size_flags_horizontal = SIZE_EXPAND_FILL
	_map_option.add_theme_font_size_override("font_size", 15)
	_map_option.item_selected.connect(_on_map_selected)
	map_row.add_child(_map_option)
	var action_row := HBoxContainer.new()
	action_row.add_theme_constant_override("separation", 8)
	map_v.add_child(action_row)
	var add_btn := UiTheme.button("ADD .BSP FROM STORAGE", 14, true, UiTheme.EMERALD)
	add_btn.size_flags_horizontal = SIZE_EXPAND_FILL
	add_btn.custom_minimum_size.y = 40
	add_btn.pressed.connect(_on_add_bsp_pressed)
	action_row.add_child(add_btn)
	var refresh_btn := UiTheme.button("RESCAN", 13, false, UiTheme.BLUE)
	refresh_btn.custom_minimum_size = Vector2(96, 40)
	refresh_btn.pressed.connect(_populate_maps)
	action_row.add_child(refresh_btn)
	_map_sub = UiTheme.label("", 12, UiTheme.MUTED)
	_map_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	map_v.add_child(_map_sub)
	_populate_maps()

	right.add_child(UiTheme.label("6-TIER KILLSTREAK LADDER", 15, UiTheme.INK2))
	var streaks_txt := UiTheme.label(
		"4 Kills: UAV Sweep (18s)\n" +
		"5 Kills: Counter-UAV Jammer (18s)\n" +
		"6 Kills: Haste (+Speed / +Reload / +ROF)\n" +
		"8 Kills: Precision Airstrike\n" +
		"10 Kills: Super Soldier (150 HP + Armor)\n" +
		"25 Kills: Tactical Nuke (Instant Victory)",
		13, UiTheme.INK2
	)
	right.add_child(streaks_txt)

	var controls_hint := UiTheme.label("Controls: WASD Move · Shift Sprint · C Crouch/Slide · R Reload · Q/1/2 Swap · E Pickup · F Streak · Hold G Grenade Arc · V Knife · I Inspect", 12, UiTheme.MUTED)
	controls_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	right.add_child(controls_hint)

	# Bottom Play Bar
	var play := UiTheme.button("DEPLOY TO MATCH", 26, true, UiTheme.EMERALD)
	play.custom_minimum_size.y = 66
	play.pressed.connect(_on_play_pressed)
	root.add_child(play)
	play.grab_focus.call_deferred()
	return root


func _refresh_deploy_summary() -> void:
	if _deploy_summary == null:
		return
	var agent := Game.selected_agent()
	var kit := clampi(Game.active_loadout, 0, Game.LOADOUT_NAMES.size() - 1)
	_deploy_summary.text = "OPERATOR    %s  ·  %s\nSPAWN KIT   %s  ·  %s + %s  ·  %s" % [
		agent.callsign.to_upper(), agent.role, Game.LOADOUT_NAMES[kit],
		Game.weapon(Game.primary).display_name, Game.weapon(Game.secondary).display_name,
		Game.PERK_NAMES[int(Game.perk)],
	]
	_deploy_summary.add_theme_color_override("font_color", agent.color)


# --- Inventory page ---------------------------------------------------------------

func _build_inventory_page() -> Control:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)

	# Spawn kit selector: one of three persistent inventory presets.
	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 8)
	root.add_child(preset_row)
	var kit_lbl := UiTheme.label("SPAWN KIT", 15, UiTheme.EMERALD)
	kit_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	kit_lbl.custom_minimum_size.x = 110
	preset_row.add_child(kit_lbl)
	for i in Game.LOADOUT_COUNT:
		var pbtn := UiTheme.button(Game.LOADOUT_NAMES[i], 15, i == Game.active_loadout, UiTheme.EMERALD)
		pbtn.size_flags_horizontal = SIZE_EXPAND_FILL
		pbtn.custom_minimum_size.y = 42
		pbtn.pressed.connect(_on_loadout_preset.bind(i))
		preset_row.add_child(pbtn)
		_preset_btns.append(pbtn)

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 18)
	root.add_child(cols)

	# Left card: kit contents + summary of all three kits.
	var left_card := UiTheme.panel_box(UiTheme.BAND, UiTheme.HAIR, 6, 16)
	left_card.size_flags_horizontal = SIZE_EXPAND_FILL
	cols.add_child(left_card)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	left_card.add_child(left)

	left.add_child(UiTheme.label("KIT CONTENTS", 17, UiTheme.EMERALD))
	_primary_opt = _weapon_option(left, "Primary", WeaponData.Slot.PRIMARY)
	_secondary_opt = _weapon_option(left, "Secondary", WeaponData.Slot.SECONDARY)
	_perk_opt = _option(left, "Combat Perk", Game.PERK_NAMES, int(Game.perk), func(i: int) -> void:
		Game.perk = i as Game.Perk
		Game.sync_active_loadout()
		_refresh_inventory_ui())
	_perk_desc = UiTheme.label("", 13, UiTheme.MUTED)
	_perk_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_perk_desc)

	left.add_child(UiTheme.label("ALL KITS", 15, UiTheme.BLUE))
	for i in Game.LOADOUT_COUNT:
		var card := UiTheme.label("", 13, UiTheme.MUTED)
		card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		left.add_child(card)
		_preset_cards.append(card)

	# Right card: attachments + live stat bars.
	var right_card := UiTheme.panel_box(UiTheme.BAND, UiTheme.HAIR, 6, 16)
	right_card.size_flags_horizontal = SIZE_EXPAND_FILL
	cols.add_child(right_card)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 6)
	right_card.add_child(right)

	_loadout_title = UiTheme.label("", 17, UiTheme.BLUE)
	right.add_child(_loadout_title)

	var slot_row := HBoxContainer.new()
	slot_row.add_theme_constant_override("separation", 8)
	right.add_child(slot_row)
	for s in ["CUSTOMIZE PRIMARY", "CUSTOMIZE SECONDARY"]:
		var idx := _slot_btns.size()
		var sbtn := UiTheme.button(s, 13, idx == 0, UiTheme.BLUE)
		sbtn.size_flags_horizontal = SIZE_EXPAND_FILL
		sbtn.pressed.connect(_select_custom_slot.bind(idx))
		slot_row.add_child(sbtn)
		_slot_btns.append(sbtn)

	_attach_selector(right, "Optic", "optic", AttachmentData.Slot.OPTIC)
	_attach_selector(right, "Barrel", "barrel", AttachmentData.Slot.BARREL)
	_attach_selector(right, "Rail", "rail", AttachmentData.Slot.RAIL)
	_attach_selector(right, "Camo", "camo", AttachmentData.Slot.CAMO)

	right.add_child(UiTheme.label("EFFECTIVE STATS", 15, UiTheme.INK))
	for stat_key: String in ["Damage", "Fire Rate", "Accuracy", "Control", "Range"]:
		_build_stat_row(right, stat_key)
	_spec_label = UiTheme.label("", 12, UiTheme.MUTED)
	right.add_child(_spec_label)

	_refresh_inventory_ui()
	return root


func _on_loadout_preset(index: int) -> void:
	Sfx.play(&"ui_click", 1.0, -5.0, &"UI")
	Game.apply_loadout(index)
	_refresh_inventory_ui()


func _select_custom_slot(slot_idx: int) -> void:
	_editing_slot = slot_idx
	for i in _slot_btns.size():
		UiTheme.apply_button_style(_slot_btns[i], UiTheme.BLUE, i == slot_idx)
	_refresh_inventory_ui()


func _attach_selector(parent: Control, title: String, map_key: String, slot: AttachmentData.Slot) -> void:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 36
	parent.add_child(row)
	var lbl := UiTheme.label(title, 15, UiTheme.INK2)
	lbl.custom_minimum_size.x = 110
	row.add_child(lbl)
	var list := Game.attachments_for_slot(slot)
	var opt := OptionButton.new()
	opt.size_flags_horizontal = SIZE_EXPAND_FILL
	opt.add_theme_font_size_override("font_size", 15)
	for item in list:
		opt.add_item(item.display_name)
	opt.item_selected.connect(func(idx: int) -> void:
		var target_map := Game.primary_attachments if _editing_slot == 0 else Game.secondary_attachments
		target_map[map_key] = list[idx].id
		Game.sync_active_loadout()
		_refresh_inventory_ui())
	row.add_child(opt)
	_attach_options[map_key] = opt


func _build_stat_row(parent: Control, stat_name: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	parent.add_child(row)
	var lbl := UiTheme.label(stat_name, 14, UiTheme.MUTED)
	lbl.custom_minimum_size.x = 90
	row.add_child(lbl)

	var bar := ProgressBar.new()
	bar.max_value = 100.0
	bar.show_percentage = false
	bar.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.custom_minimum_size.y = 10
	bar.size_flags_vertical = SIZE_SHRINK_CENTER
	var fill := StyleBoxFlat.new()
	fill.bg_color = UiTheme.EMERALD
	fill.set_corner_radius_all(3)
	bar.add_theme_stylebox_override("fill", fill)
	row.add_child(bar)

	var val := UiTheme.label("0", 14, UiTheme.INK)
	val.custom_minimum_size.x = 58
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(val)
	_stat_bars[stat_name] = bar
	_stat_vals[stat_name] = val


func _select_weapon_option(opt: OptionButton, slot: WeaponData.Slot, id: StringName) -> void:
	var list := Game.weapons_in_slot(slot)
	for i in list.size():
		if list[i].id == id:
			opt.select(i)
			return


func _refresh_inventory_ui() -> void:
	if _loadout_title == null:
		return
	var kit := clampi(Game.active_loadout, 0, Game.LOADOUT_NAMES.size() - 1)
	var weapon_id := Game.primary if _editing_slot == 0 else Game.secondary
	var attach_map := Game.primary_attachments if _editing_slot == 0 else Game.secondary_attachments
	var data := Game.weapon(weapon_id)
	var state := WeaponState.new(data, attach_map, Game.perk == Game.Perk.EXTENDED_MAG)
	_loadout_title.text = "KIT %s  ·  %s  ·  %s" % [Game.LOADOUT_NAMES[kit],
		"PRIMARY" if _editing_slot == 0 else "SECONDARY", data.display_name.to_upper()]

	for i in _preset_btns.size():
		UiTheme.apply_button_style(_preset_btns[i], UiTheme.EMERALD, i == kit)
	if _primary_opt != null:
		_select_weapon_option(_primary_opt, WeaponData.Slot.PRIMARY, Game.primary)
	if _secondary_opt != null:
		_select_weapon_option(_secondary_opt, WeaponData.Slot.SECONDARY, Game.secondary)
	if _perk_opt != null:
		_perk_opt.select(clampi(int(Game.perk), 0, Game.PERK_NAMES.size() - 1))
	if _perk_desc != null:
		_perk_desc.text = Game.PERK_DESCS[int(Game.perk)]

	# Summary of every inventory kit, active one highlighted.
	for i in _preset_cards.size():
		if i >= Game.loadouts.size():
			continue
		var preset: Dictionary = Game.loadouts[i]
		var p_primary := Game.weapon(preset["primary"] as StringName).display_name
		var p_secondary := Game.weapon(preset["secondary"] as StringName).display_name
		var p_perk := Game.PERK_NAMES[clampi(int(preset["perk"]), 0, Game.PERK_NAMES.size() - 1)]
		var suffix := "   [SPAWN]" if i == kit else ""
		_preset_cards[i].text = "%s  ·  %s + %s  ·  %s%s" % [Game.LOADOUT_NAMES[i], p_primary, p_secondary, p_perk, suffix]
		_preset_cards[i].add_theme_color_override("font_color", UiTheme.EMERALD if i == kit else UiTheme.MUTED)

	var slots := {
		"optic": AttachmentData.Slot.OPTIC,
		"barrel": AttachmentData.Slot.BARREL,
		"rail": AttachmentData.Slot.RAIL,
		"camo": AttachmentData.Slot.CAMO,
	}
	for key: String in slots:
		if not _attach_options.has(key):
			continue
		var list := Game.attachments_for_slot(slots[key] as AttachmentData.Slot)
		var cur_id: StringName = attach_map.get(key, list[0].id)
		for i in list.size():
			if list[i].id == cur_id:
				_attach_options[key].select(i)
				break

	var dmg_total := state.effective_damage() * float(data.pellets)
	_set_stat("Damage", clampf(dmg_total, 0.0, 130.0) / 130.0 * 100.0, "%d" % int(round(dmg_total)))
	_set_stat("Fire Rate", clampf(data.rounds_per_minute, 0.0, 1000.0) / 1000.0 * 100.0, "%d" % int(data.rounds_per_minute))
	var acc := clampf(100.0 - state.effective_aim_spread() * 28.0, 12.0, 100.0)
	_set_stat("Accuracy", acc, "%d%%" % int(round(acc)))
	var ctrl := clampf(100.0 - state.effective_recoil() * 24.0, 12.0, 100.0)
	_set_stat("Control", ctrl, "%d%%" % int(round(ctrl)))
	_set_stat("Range", clampf(state.effective_range(), 0.0, 200.0) / 200.0 * 100.0, "%dm" % int(round(state.effective_range())))
	_spec_label.text = "DMG %d  ·  RPM %d  ·  MAG %d  ·  RELOAD %.1fs  ·  PELLETS %d" % [
		int(round(dmg_total)), int(data.rounds_per_minute), state.max_magazine(), data.reload_time, data.pellets]

	_refresh_deploy_summary()


func _set_stat(key: String, pct: float, txt: String) -> void:
	if _stat_bars.has(key):
		_stat_bars[key].value = pct
		_stat_vals[key].text = txt


# --- Agents page ------------------------------------------------------------------

func _build_agents_page() -> Control:
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 18)

	var grid_card := UiTheme.panel_box(UiTheme.BAND, UiTheme.HAIR, 6, 16)
	grid_card.size_flags_horizontal = SIZE_EXPAND_FILL
	cols.add_child(grid_card)
	var grid_col := VBoxContainer.new()
	grid_col.add_theme_constant_override("separation", 10)
	grid_card.add_child(grid_col)
	grid_col.add_child(UiTheme.label("SELECT AGENT", 18, UiTheme.EMERALD))
	var sub := UiTheme.label("Your operator sets your callsign, accent colour and killfeed identity.", 12, UiTheme.MUTED)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	grid_col.add_child(sub)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_vertical = SIZE_EXPAND_FILL
	grid.size_flags_horizontal = SIZE_EXPAND_FILL
	grid_col.add_child(grid)
	for agent in Game.AGENTS:
		grid.add_child(_build_agent_card(agent))

	var dossier_card := UiTheme.panel_box(UiTheme.BAND, UiTheme.HAIR, 6, 16)
	dossier_card.custom_minimum_size.x = 310
	cols.add_child(dossier_card)
	var dossier := VBoxContainer.new()
	dossier.add_theme_constant_override("separation", 8)
	dossier_card.add_child(dossier)
	dossier.add_child(UiTheme.label("DOSSIER", 18, UiTheme.BLUE))
	_dossier_title = UiTheme.label("", 30, UiTheme.INK)
	dossier.add_child(_dossier_title)
	_dossier_role = UiTheme.label("", 14, UiTheme.EMERALD)
	dossier.add_child(_dossier_role)
	_dossier_specialty = UiTheme.label("", 14, UiTheme.AMBER)
	dossier.add_child(_dossier_specialty)
	_dossier_bio = UiTheme.label("", 14, UiTheme.INK2)
	_dossier_bio.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dossier.add_child(_dossier_bio)
	var dossier_note := UiTheme.label("Identity is cosmetic: no stat changes. The selected operator is saved with your profile when you deploy.", 12, UiTheme.MUTED)
	dossier_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dossier.add_child(dossier_note)

	_refresh_agent_ui()
	return cols


func _build_agent_card(agent: AgentData) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	panel.size_flags_vertical = SIZE_EXPAND_FILL
	var style := StyleBoxFlat.new()
	style.bg_color = UiTheme.CARD
	style.border_color = UiTheme.HAIR
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", style)
	_agent_card_styles.append(style)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	panel.add_child(col)
	var strip := ColorRect.new()
	strip.color = agent.color
	strip.custom_minimum_size = Vector2(0, 4)
	col.add_child(strip)
	col.add_child(UiTheme.label(agent.callsign.to_upper(), 20, UiTheme.INK))
	col.add_child(UiTheme.label(agent.role, 12, agent.color))
	var spec := UiTheme.label(agent.specialty, 12, UiTheme.INK2)
	spec.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	col.add_child(spec)
	var filler := Control.new()
	filler.size_flags_vertical = SIZE_EXPAND_FILL
	col.add_child(filler)
	var btn := UiTheme.button("SELECT", 13, false, agent.color)
	btn.pressed.connect(_on_agent_selected.bind(agent.id))
	col.add_child(btn)
	_agent_buttons.append(btn)
	return panel


func _on_agent_selected(id: StringName) -> void:
	Sfx.play(&"ui_click", 1.05, -5.0, &"UI")
	Game.set_agent(id)
	_refresh_agent_ui()
	_refresh_deploy_summary()


func _refresh_agent_ui() -> void:
	if _dossier_title == null:
		return
	var selected := Game.selected_agent()
	for i in Game.AGENTS.size():
		var a := Game.AGENTS[i]
		var active := a.id == selected.id
		var style := _agent_card_styles[i]
		style.border_color = a.color if active else UiTheme.HAIR
		style.set_border_width_all(2 if active else 1)
		if active:
			style.bg_color = Color(0.09 + a.color.r * 0.10, 0.11 + a.color.g * 0.10, 0.14 + a.color.b * 0.10, 0.96)
		else:
			style.bg_color = UiTheme.CARD
		_agent_buttons[i].text = "ACTIVE" if active else "SELECT"
		UiTheme.apply_button_style(_agent_buttons[i], a.color, active)
	_dossier_title.text = selected.callsign.to_upper()
	_dossier_title.add_theme_color_override("font_color", selected.color)
	_dossier_role.text = selected.role
	_dossier_role.add_theme_color_override("font_color", selected.color)
	_dossier_specialty.text = selected.specialty.to_upper()
	_dossier_bio.text = selected.bio


# --- Shared -----------------------------------------------------------------------

func _show_credits() -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "Credits & Licenses"
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(880, 420)
	var lbl := UiTheme.label(Credits.text(), 16, UiTheme.INK2)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.size_flags_horizontal = SIZE_EXPAND_FILL
	lbl.mouse_filter = MOUSE_FILTER_PASS
	scroll.add_child(lbl)
	dialog.add_child(scroll)
	add_child(dialog)
	dialog.popup_centered()
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free())


func _populate_maps() -> void:
	_maps_list = Game.list_maps()
	_map_option.clear()
	var selected := 0
	for i in _maps_list.size():
		_map_option.add_item(_maps_list[i].name as String)
		if (_maps_list[i].id as String) == Game.map_id:
			selected = i
	_map_option.select(selected)
	_on_map_selected(selected)


func _on_map_selected(index: int) -> void:
	if index < 0 or index >= _maps_list.size():
		return
	var item := _maps_list[index]
	Game.map_id = item.id as String
	if (item.kind as String) == "builtin":
		_set_map_status("BUILT-IN ARENA · 60x60m symmetric shipping depot. Use ADD .BSP FROM STORAGE to import a CS:Source map from your device.", UiTheme.MUTED)
	else:
		_set_map_status("CS:SOURCE VBSP · %s (stored in user://maps, loads with its displacements, textures and CT/T spawns)." % (item.path as String), UiTheme.MUTED)


func _set_map_status(text: String, color: Color) -> void:
	if _map_sub == null:
		return
	_map_sub.text = text
	_map_sub.add_theme_color_override("font_color", color)


## Adds a map from anywhere on the device: native picker on desktop/Android SAF,
## embedded FileDialog fallback where no native dialog exists.
func _on_add_bsp_pressed() -> void:
	Sfx.play(&"ui_click", 1.0, -5.0, &"UI")
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		_show_native_bsp_picker()
	else:
		_show_fallback_bsp_picker()


func _show_native_bsp_picker() -> void:
	var filters := PackedStringArray(["*.bsp,*.BSP;BSP Map Files"])
	if OS.has_feature("android"):
		# SAF hides files whose MIME type is not listed; .bsp is often unknown,
		# so show all files and validate the VBSP header after the pick.
		filters = PackedStringArray(["*.bsp,*.BSP;BSP Map Files;*/*"])
	var start_dir := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if start_dir == "":
		start_dir = OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	var error := DisplayServer.file_dialog_show("Select a .bsp map", start_dir, "", false,
		DisplayServer.FILE_DIALOG_MODE_OPEN_FILE, filters, _on_bsp_picked)
	if error != OK:
		_show_fallback_bsp_picker()


func _show_fallback_bsp_picker() -> void:
	if _fallback_dialog != null and is_instance_valid(_fallback_dialog):
		_fallback_dialog.queue_free()
	var dialog := FileDialog.new()
	dialog.title = "Select a .bsp map"
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.use_native_dialog = false
	dialog.filters = PackedStringArray(["*.bsp;BSP Map Files"])
	var start_dir := OS.get_system_dir(OS.SYSTEM_DIR_DOWNLOADS)
	if start_dir != "" and DirAccess.dir_exists_absolute(start_dir):
		dialog.current_dir = start_dir
	dialog.size = Vector2i(900, 560)
	dialog.file_selected.connect(func(path: String) -> void:
		_on_bsp_picked(true, PackedStringArray([path]), 0))
	add_child(dialog)
	dialog.popup_centered_ratio(0.75)
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free())
	_fallback_dialog = dialog


## Native picker callback: status, selected paths (file path or Android content URI), filter index.
func _on_bsp_picked(status: bool, paths: PackedStringArray, _filter_index: int) -> void:
	if not status or paths.is_empty():
		_set_map_status("Map selection cancelled.", UiTheme.MUTED)
		return
	var result: Dictionary = Game.import_bsp(paths[0])
	if not (result.get("ok", false) as bool):
		Sfx.play(&"dry", 0.9, -8.0, &"UI")
		_set_map_status("ADD FAILED: %s" % str(result.get("error", "Unknown error")), UiTheme.RED)
		return
	Game.map_id = str(result.get("id", ""))
	_populate_maps()
	Sfx.play(&"ui_click", 1.1, -4.0, &"UI")
	if result.get("already", false) as bool:
		_set_map_status("ALREADY IN MAP LIBRARY  ·  %s  ·  SELECTED" % str(result.get("name", "")), UiTheme.EMERALD)
	else:
		_set_map_status("ADDED  ·  %s  ·  SELECTED FOR DEPLOY" % str(result.get("name", "")), UiTheme.EMERALD)


func _on_play_pressed() -> void:
	Sfx.play(&"ui_click", 1.1, -4.0, &"UI")
	Game.sync_active_loadout()
	Game.save_profile()
	get_tree().change_scene_to_file(Game.MATCH_SCENE)


func _weapon_option(parent: Control, text: String, slot: WeaponData.Slot) -> OptionButton:
	var list := Game.weapons_in_slot(slot)
	var names: Array[String] = []
	var selected := 0
	var current := Game.primary if slot == WeaponData.Slot.PRIMARY else Game.secondary
	for i in list.size():
		names.append(list[i].display_name)
		if list[i].id == current:
			selected = i
	return _option(parent, text, names, selected, func(i: int) -> void:
		if slot == WeaponData.Slot.PRIMARY:
			Game.primary = list[i].id
		else:
			Game.secondary = list[i].id
		Game.sync_active_loadout()
		_refresh_inventory_ui())


func _row(parent: Control, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.custom_minimum_size.y = 42
	parent.add_child(row)
	var lbl := UiTheme.label(text, 15, UiTheme.INK2)
	lbl.custom_minimum_size.x = 175
	lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(lbl)
	return row


func _option(parent: Control, text: String, items: Array[String], selected: int, changed: Callable) -> OptionButton:
	var button := OptionButton.new()
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size", 16)
	button.get_popup().add_theme_font_size_override("font_size", 18)
	for item in items:
		button.add_item(item)
	button.select(clampi(selected, 0, maxi(items.size() - 1, 0)))
	button.item_selected.connect(changed)
	_row(parent, text).add_child(button)
	return button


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
	var number := UiTheme.label(pattern % value, 16, UiTheme.EMERALD)
	number.custom_minimum_size.x = 48
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	number.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(number)
	slider.value_changed.connect(func(v: float) -> void:
		number.text = pattern % v
		changed.call(v))
